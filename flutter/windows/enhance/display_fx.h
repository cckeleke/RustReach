#pragma once
#include <d3d11.h>
#include <wrl/client.h>
#include <chrono>
#include <algorithm>
#include <condition_variable>
#include <functional>
#include <memory>
#include <mutex>
#include <thread>
#include <deque>
#include <vector>

namespace rrfx {
using Microsoft::WRL::ComPtr;
using Clock = std::chrono::steady_clock;
using Bytes = std::vector<uint8_t>;
struct Options {
  int flags = 0;
  Bytes code;
  int strength=2;
  bool halfRate=false;
};
struct Surface {
  ComPtr<ID3D11Texture2D> texture;
  ComPtr<ID3D11ShaderResourceView> read;
  ComPtr<ID3D11RenderTargetView> write;
  HANDLE handle = nullptr;
  bool create(ID3D11Device* dev, UINT w, UINT h, int kind) {
    D3D11_TEXTURE2D_DESC d{};
    d.Width=w; d.Height=h; d.MipLevels=d.ArraySize=d.SampleDesc.Count=1;
    d.Format=kind==1 ? DXGI_FORMAT_R16G16B16A16_FLOAT : DXGI_FORMAT_B8G8R8A8_UNORM;
    d.BindFlags=D3D11_BIND_SHADER_RESOURCE;
    if(kind) d.BindFlags |= D3D11_BIND_RENDER_TARGET;
    if(kind>=2) d.MiscFlags=D3D11_RESOURCE_MISC_SHARED;
    if(FAILED(dev->CreateTexture2D(&d,nullptr,&texture))) return false;
    if(kind!=2 && FAILED(dev->CreateShaderResourceView(texture.Get(),nullptr,&read))) return false;
    if(kind && FAILED(dev->CreateRenderTargetView(texture.Get(),nullptr,&write))) return false;
    ComPtr<IDXGIResource> shared;
    return kind<2 || (SUCCEEDED(texture.As(&shared)) && SUCCEEDED(shared->GetSharedHandle(&handle)) && handle);
  }
};

// Record draws on a private deferred context; leave the decoder's state intact.
struct Pipeline {
  ComPtr<ID3D11Device> device;
  ComPtr<ID3D11DeviceContext> commands;
  ComPtr<ID3D11VertexShader> vs;
  ComPtr<ID3D11PixelShader> ps[5];
  ComPtr<ID3D11SamplerState> sampler;
  Surface input, history, vectors, real, mid;
  // Interpolation alone shares the latest unmodified history surface with Flutter.
  Surface& output() { return mode==2 ? history : real; }
  ComPtr<ID3D11Buffer> tuning;
  unsigned cooldown=0, pressure=0;
  bool alternate=false, halfRate=false;
  static UINT scaleSteps(UINT w, UINT h, UINT viewW, UINT viewH) {
    if(!viewW || !viewH) return 4;
    // Quarter steps avoid frequent allocations while resizing.
    return (std::clamp)((std::min)(viewW*4/w,viewH*4/h),4u,6u);
  }
  UINT w=0,h=0,outW=0,outH=0;
  int mode=0;
  bool ready=false;
  ComPtr<ID3D11Query> completed;
  bool submitted=false;
  Clock::time_point last{};
  bool init(ID3D11Device* dev, UINT width, UINT height, const Options& options, UINT viewW=0, UINT viewH=0) {
    device=dev; w=width; h=height; mode=options.flags;
    if(!w || !h || w>4096 || h>2560 || dev->GetFeatureLevel()<D3D_FEATURE_LEVEL_11_0 ||
       FAILED(dev->CreateDeferredContext(0,&commands))) return false;
    if(w>2560 || h>1600) mode &= ~1;
    if(!mode) return false;
    halfRate=options.halfRate;
    UINT steps=(mode&1)?scaleSteps(w,h,viewW,viewH):4;
    outW=w*steps/4; outH=h*steps/4;
    if(mode&1) {
      float values[4]={.275f*(std::clamp)(options.strength,1,3),0,0,0};
      D3D11_BUFFER_DESC desc{};
      desc.ByteWidth=sizeof(values); desc.Usage=D3D11_USAGE_IMMUTABLE;
      desc.BindFlags=D3D11_BIND_CONSTANT_BUFFER;
      D3D11_SUBRESOURCE_DATA init{values,0,0};
      if(FAILED(dev->CreateBuffer(&desc,&init,&tuning))) return false;
    }
    const auto& bytes=options.code;
    size_t pos=0;
    for(int i=0;i<6;i++) {
      if(bytes.size()-pos<4) return false;
      uint32_t n=0; memcpy(&n,bytes.data()+pos,4); pos+=4;
      if(!n || n>bytes.size()-pos) return false;
      auto code=bytes.data()+pos;
      if(FAILED(i==0 ? dev->CreateVertexShader(code,n,nullptr,&vs)
                     : dev->CreatePixelShader(code,n,nullptr,&ps[i-1]))) return false;
      pos+=n;
    }
    D3D11_SAMPLER_DESC s{};
    s.Filter=D3D11_FILTER_MIN_MAG_MIP_LINEAR;
    s.AddressU=s.AddressV=s.AddressW=D3D11_TEXTURE_ADDRESS_CLAMP;
    s.ComparisonFunc=D3D11_COMPARISON_NEVER; s.MaxLOD=D3D11_FLOAT32_MAX;
    D3D11_QUERY_DESC query{D3D11_QUERY_EVENT,0};
    if(FAILED(dev->CreateQuery(&query,&completed))) return false;
    ready=pos==bytes.size() && SUCCEEDED(dev->CreateSamplerState(&s,&sampler)) &&
          input.create(dev,w,h,mode==2?3:0) && (mode==2 || real.create(dev,outW,outH,2)) &&
          (!(mode&2) || (history.create(dev,w,h,mode==2?3:0) && vectors.create(dev,(w+7)/8,(h+7)/8,1) &&
                          mid.create(dev,outW,outH,2)));
    return ready;
  }
  void draw(Surface& target, int shader, UINT width, UINT height) {
    D3D11_VIEWPORT viewport{0,0,float(width),float(height),0,1};
    commands->RSSetViewports(1,&viewport);
    commands->OMSetRenderTargets(1,target.write.GetAddressOf(),nullptr);
    commands->PSSetShader(ps[shader].Get(),nullptr,0);
    commands->Draw(3,0);
    commands->OMSetRenderTargets(0,nullptr,nullptr);
  }
  bool process(ID3D11DeviceContext* ctx,ID3D11Texture2D* frame,Clock::time_point now,int& delayUs,bool interactive=false) {
    delayUs=0;
    if(!ready) return false;
    // Never block decoding on expensive effects. Re-seed motion after a missed frame.
    if(submitted && ctx->GetData(completed.Get(),nullptr,0,D3D11_ASYNC_GETDATA_DONOTFLUSH)!=S_OK) {
      last={};
      pressure=(std::min)(pressure+1,5u);
      cooldown=4u<<pressure;
      return false;
    }
    if(cooldown) {
      --cooldown;
      if(!(mode&1)) {last={}; return false;}
    } else if(pressure) --pressure;
    auto gap=std::chrono::duration_cast<std::chrono::microseconds>(now-last).count();
    // Irregular arrivals, still desktops and high input rates stay on real frames.
    bool interpolate=(mode&2) && !interactive && !cooldown &&
        last!=Clock::time_point{} && gap>=13000 && gap<=50000;
    if(interpolate && halfRate) {
      alternate=!alternate;
      interpolate=alternate;
    }
    auto c=commands.Get();
    // Sharpen-only can sample a compatible decoder surface directly.
    ComPtr<ID3D11ShaderResourceView> direct;
    D3D11_TEXTURE2D_DESC desc{};
    frame->GetDesc(&desc);
    if(mode==1 && (desc.BindFlags&D3D11_BIND_SHADER_RESOURCE))
      device->CreateShaderResourceView(frame,nullptr,&direct);
    if(!direct) c->CopyResource(input.texture.Get(),frame);
    if(tuning) c->PSSetConstantBuffers(0,1,tuning.GetAddressOf());
    c->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    c->VSSetShader(vs.Get(),nullptr,0);
    c->PSSetSamplers(0,1,sampler.GetAddressOf());
    c->PSSetShaderResources(0,1,direct?direct.GetAddressOf():input.read.GetAddressOf());
    if(interpolate) {
      c->PSSetShaderResources(1,1,history.read.GetAddressOf());
      draw(vectors,0,(w+7)/8,(h+7)/8);
      c->PSSetShaderResources(2,1,vectors.read.GetAddressOf());
      draw(mid,3+(mode&1),outW,outH);
    }
    if(mode&1) draw(real,2,outW,outH);

    ComPtr<ID3D11CommandList> list;
    if(FAILED(c->FinishCommandList(FALSE,&list))) {ready=false; return false;}
    ctx->ExecuteCommandList(list.Get(),TRUE);
    ctx->End(completed.Get());
    submitted=true;
    ctx->Flush();
    if(mode&2) std::swap(input,history);
    last=now;
    delayUs=interpolate?(std::min)(int(gap/2),8000):0;
    return true;
  }
};

// One replaceable deadline per output. No texture or decoder operations on timer thread.
class Deadline {
  std::mutex lock;
  std::condition_variable cv;
  std::thread worker;
  bool stop=false;
  uint64_t revision=0;
  Clock::time_point due{};
  std::function<void()> notify;
public:
  ~Deadline() { shutdown(); }
  void shutdown() {
    { std::lock_guard<std::mutex> g(lock); stop=true; cv.notify_one(); }
    if(worker.joinable()) worker.join();
  }
  void schedule(int us,std::function<void()> cb={}) {
    std::lock_guard<std::mutex> g(lock);
    ++revision;
    notify=std::move(cb);
    due=Clock::now()+std::chrono::microseconds(us);
    if(us && !worker.joinable()) worker=std::thread([this] {
      std::unique_lock<std::mutex> guard(lock);
      while(!stop) {
        if(!notify) {cv.wait(guard); continue;}
        auto id=revision;
        auto deadline=due;
        if(cv.wait_until(guard,deadline,[&]{return stop||revision!=id;})) continue;
        auto fire=std::move(notify);
        notify={};
        guard.unlock(); fire(); guard.lock();
      }
    });
    cv.notify_one();
  }
};
}
