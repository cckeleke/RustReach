#include "display_fx.h"
#include <cassert>
#include <fstream>
#include <iostream>
#include <atomic>
#pragma comment(lib,"d3d11.lib")
#pragma comment(lib,"dxgi.lib")
using namespace rrfx;
int main(int argc,char** argv) {
  assert(argc==2);
  assert(Pipeline::scaleSteps(1920,1080,1600,900)==4);
  assert(Pipeline::scaleSteps(1920,1080,2400,1350)==5);
  assert(Pipeline::scaleSteps(1920,1080,3840,2160)==6);
  std::ifstream in(argv[1],std::ios::binary);
  Bytes bytes((std::istreambuf_iterator<char>(in)),{});
  assert(!bytes.empty());
  ComPtr<IDXGIFactory1> factory;
  assert(SUCCEEDED(CreateDXGIFactory1(IID_PPV_ARGS(&factory))));
  int tested=0;
  for(UINT index=0;;index++) {
    ComPtr<IDXGIAdapter1> adapter;
    if(factory->EnumAdapters1(index,&adapter)!=S_OK) break;
    DXGI_ADAPTER_DESC1 info{};
    adapter->GetDesc1(&info);
    if(info.Flags&DXGI_ADAPTER_FLAG_SOFTWARE) continue;
    ComPtr<ID3D11Device> dev;
    ComPtr<ID3D11DeviceContext> ctx;
    if(FAILED(D3D11CreateDevice(adapter.Get(),D3D_DRIVER_TYPE_UNKNOWN,nullptr,D3D11_CREATE_DEVICE_BGRA_SUPPORT,
      nullptr,0,D3D11_SDK_VERSION,&dev,nullptr,&ctx))) continue;
    ++tested;
    constexpr UINT w=320,h=176;
    Surface frame;
    assert(frame.create(dev.Get(),w,h,0));
    auto fill=[&](UINT k) {
      std::vector<uint32_t> img;
      for(UINT y=0;y<h;y++) for(UINT x=0;x<w;x++){
        UINT v=(((x-k)*17+((x-k)*7)%23+y*3)&255);
        img.push_back(0xff000000u+0x010101u*v);
      }
      ctx->UpdateSubresource(frame.texture.Get(),0,nullptr,img.data(),w*4,0);
    };
    auto read=[&](Surface& surface) {
      D3D11_TEXTURE2D_DESC d{};
      surface.texture->GetDesc(&d);
      d.MiscFlags=d.BindFlags=0; d.Usage=D3D11_USAGE_STAGING; d.CPUAccessFlags=D3D11_CPU_ACCESS_READ;
      ComPtr<ID3D11Texture2D> tmp;
      assert(SUCCEEDED(dev->CreateTexture2D(&d,nullptr,&tmp)));
      ctx->CopyResource(tmp.Get(),surface.texture.Get());
      D3D11_MAPPED_SUBRESOURCE m{};
      assert(SUCCEEDED(ctx->Map(tmp.Get(),0,D3D11_MAP_READ,0,&m)));
      std::vector<int> pixels;
      for(UINT y=0;y<d.Height;y++) for(UINT x=0;x<d.Width;x++)
        pixels.push_back(static_cast<uint8_t*>(m.pData)[y*m.RowPitch+x*4]);
      ctx->Unmap(tmp.Get(),0);
      return pixels;
    };
    Pipeline broken;
    assert(!broken.init(dev.Get(),w,h,{1,{1,2,3}}));
    {
      Pipeline limited;
      assert(limited.init(dev.Get(),w,h,{2,bytes,2,true}));
      assert(!limited.real.texture);
      auto t=Clock::now();
      int delay=0;
      for(int i=0;i<6;i++){
        fill(i*4);
        assert(limited.process(ctx.Get(),frame.texture.Get(),t+std::chrono::milliseconds(i*24),delay));
        assert(delay==(i%2?8000:0));
        assert(limited.output().handle);
        read(limited.output());
      }
      limited.cooldown=2;
      assert(!limited.process(ctx.Get(),frame.texture.Get(),t+std::chrono::milliseconds(144),delay));
      assert(!delay);
      assert(!limited.process(ctx.Get(),frame.texture.Get(),t+std::chrono::milliseconds(168),delay));
      assert(limited.process(ctx.Get(),frame.texture.Get(),t+std::chrono::milliseconds(192),delay));
      assert(!delay);
    }
    for(int mode:{1,2,3}) {
      Pipeline p;
      assert(p.init(dev.Get(),w,h,{mode,bytes},480,264));
      assert(p.outW==((mode&1)?480u:320u) && p.outH==((mode&1)?264u:176u));
      auto t=Clock::now();
      int delay=0;
      fill(0);
      assert(p.process(ctx.Get(),frame.texture.Get(),t,delay)&&delay==0);
      auto first=read(p.output());
      fill(4);
      assert(p.process(ctx.Get(),frame.texture.Get(),t+std::chrono::milliseconds(16),delay));
      auto second=read(p.output());
      assert(first!=second);
      std::cout<<"vendor "<<info.VendorId<<" mode "<<mode<<" "<<p.outW<<"x"<<p.outH<<" delay "<<delay;
      if(mode&2) {
        assert(delay==8000);
        auto between=read(p.mid);
        int changed=0,closer=0;
        for(size_t i=40;i<second.size()-40;i++) {
          if(between[i]!=second[i] && between[i]!=first[i]) ++changed;
          int target=second[i+((mode&1)?3:2)];
          if(abs(between[i]-target)<abs(second[i]-target)) ++closer;
        }
        std::cout<<" distinct "<<changed<<" closer "<<closer<<"/"<<second.size()<<std::endl;
        assert(changed>int(second.size()*9/10) && closer>int(second.size()*9/10));
      }
      std::cout<<std::endl;
      if(mode&2) {
        assert(p.process(ctx.Get(),frame.texture.Get(),t+std::chrono::milliseconds(60),delay));
        assert(delay==8000);
        read(p.output());
        assert(p.process(ctx.Get(),frame.texture.Get(),t+std::chrono::milliseconds(80),delay,true));
        assert(!delay);
        read(p.output());
      }
      for(int gap:{150,158,260}) {
        assert(p.process(ctx.Get(),frame.texture.Get(),t+std::chrono::milliseconds(gap),delay)&&!delay);
        read(p.output());
      }
    }
  }
  assert(tested);
  std::atomic_int calls{0};
  Deadline timer;
  timer.schedule(100000,[&]{calls+=100;});
  timer.schedule(3000,[&]{++calls;});
  std::this_thread::sleep_for(std::chrono::milliseconds(80));
  timer.shutdown();
  assert(calls==1);
  std::cout<<"passed "<<tested<<" adapters"<<std::endl;
}
