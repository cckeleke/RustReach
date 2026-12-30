"""Adapt the locked Flutter renderer in the build tree only. Fail on upstream drift."""
import pathlib,sys
src,out=map(pathlib.Path,sys.argv[1:])
out.mkdir(exist_ok=True, parents=True)
def adapt(name,*edits):
    text=(src/name).read_text(encoding='utf8')
    for before,after in edits:
        if text.count(before)!=1: raise RuntimeError(f'Check renderer source {name}: {before}')
        text=text.replace(before,after)
    target=out/name
    if not target.exists() or target.read_text(encoding='utf8')!=text:
        target.write_text(text,encoding='utf8')

adapt('d3d11_output.h',
      ('#include <atomic>','#include <atomic>\n#include "display_fx.h"'),
      ('bool rendering_ = false;', '''std::atomic_bool rendering_{false};
  std::shared_ptr<const rrfx::Options> options_;
  std::unique_ptr<rrfx::Pipeline> fx_;
  rrfx::Deadline timer_;
  uint64_t epoch_=0;
  UINT viewW_=0, viewH_=0;
  rrfx::Clock::time_point interactUntil_{};
  int delayUs_=0;
  std::deque<std::pair<rrfx::Clock::time_point,bool>> submitted_;
  void Count(bool mid) {
    if(submitted_.size()>=512) submitted_.pop_front();
    submitted_.emplace_back(rrfx::Clock::now(),mid);
  }
  bool enhanced_=false, middle_=false, dirty_=false;
  FlutterDesktopGpuSurfaceDescriptor actual_{}, interpolated_{};
public:
  void View(UINT w, UINT h) {
    std::lock_guard<std::mutex> guard(mutex_);
    if(!w || !h) {
      interactUntil_=rrfx::Clock::now()+std::chrono::milliseconds(140);
      return;
    }
    if(fx_ && fx_->ready && (fx_->mode&1) &&
      rrfx::Pipeline::scaleSteps(fx_->w,fx_->h,w,h)!=rrfx::Pipeline::scaleSteps(fx_->w,fx_->h,viewW_,viewH_))
        dirty_=true;
    viewW_=w; viewH_=h;
  }
  std::vector<int64_t> Stats() {
    std::lock_guard<std::mutex> guard(mutex_);
    auto cutoff=rrfx::Clock::now()-std::chrono::seconds(1);
    while(!submitted_.empty() && submitted_.front().first<cutoff) submitted_.pop_front();
    int64_t mid=0;
    for(auto& sample:submitted_) mid+=sample.second;
    return {int64_t(submitted_.size())-mid,mid,mid?delayUs_:0};
  }
  void Configure(std::shared_ptr<const rrfx::Options> value) {
    std::lock_guard<std::mutex> guard(mutex_);
    options_=std::move(value);
    dirty_=true;
  }'''))
adapt('d3d11_output.cpp',
      ('return surface_desc_.get();','''if(enhanced_) return middle_ ? &interpolated_ : &actual_;
                                   return surface_desc_.get();'''),
      ('D3D11Output::~D3D11Output() {','D3D11Output::~D3D11Output() {\n  timer_.shutdown();'),
      ('  if (rendering_) {\n    std::cout << __FILE__ << " rendering: " << rendering_ << std::endl;\n  }',''),
      ('  if (!desc_ready_ ||','''  ++epoch_;
  if(middle_) timer_.schedule(0);
  middle_=enhanced_=false;
  if(dirty_) {fx_.reset(); dirty_=false;}
  if(options_ && options_->flags && desc.Format==DXGI_FORMAT_B8G8R8A8_UNORM &&
     desc.SampleDesc.Count==1 && desc.ArraySize==1 && desc.MipLevels==1) {
    if(!fx_ || fx_->device!=dev_ || fx_->w!=desc.Width || fx_->h!=desc.Height) {
      fx_=std::make_unique<rrfx::Pipeline>();
      fx_->init(dev_.Get(),desc.Width,desc.Height,*options_,viewW_,viewH_);
    }
    int delay=0;
    auto now=rrfx::Clock::now();
    if(fx_->process(ctx_.Get(),texture,now,delay,now<interactUntil_)) {
      Count(delay!=0);
      delayUs_=delay;
      actual_.struct_size=sizeof(actual_);
      actual_.format=kFlutterDesktopPixelFormatBGRA8888;
      actual_.width=actual_.visible_width=fx_->outW;
      actual_.height=actual_.visible_height=fx_->outH;
      actual_.handle=fx_->output().handle;
      enhanced_=true;
      if(delay) {
        interpolated_=actual_;
        interpolated_.handle=fx_->mid.handle;
        middle_=true;
        timer_.schedule(delay,[this,id=epoch_] {
          {
            std::lock_guard<std::mutex> guard(mutex_);
            if(id!=epoch_) return;
            middle_=false;
            Count(false);
          }
          Present();
        });
      }
      return true;
    }
  }
  if(options_ && options_->flags) { Count(false); delayUs_=0; }
  if (!desc_ready_ ||'''),
      ('                                   rendering_ = true;', ''))
adapt('flutter_gpu_texture_renderer_plugin.h',
      ('  std::mutex mutex_;','  std::shared_ptr<const rrfx::Options> options_;\n  std::mutex mutex_;'))
adapt('flutter_gpu_texture_renderer_plugin.cpp',
      ('    if (method_call.method_name().compare("registerTexture") == 0) {','''    if(method_call.method_name()=="displayFxView" || method_call.method_name()=="displayFxStats") {
      const auto* data=std::get_if<std::vector<int64_t>>(method_call.arguments());
      if(!data || data->size()!=3) return result->Error("display_fx","Invalid view");
      for(auto& output:outputs_) if(output->TextureId()==data->front()) {
        if(method_call.method_name()=="displayFxStats")
          return result->Success(flutter::EncodableValue(output->Stats()));
        if((*data)[1]>=0 && (*data)[1]<=65536 && (*data)[2]>=0 && (*data)[2]<=65536)
          output->View(UINT((*data)[1]),UINT((*data)[2]));
        break;
      }
      return result->Success();
    }
    if (method_call.method_name()=="configureDisplayFx") {
      const auto* data = std::get_if<std::vector<uint8_t>>(method_call.arguments());
      if(!data || data->empty() || data->size()>65536 || (data->front()&0xe0)!=0)
        return result->Error("display_fx","Invalid settings");
      auto opts=std::make_shared<rrfx::Options>();
      opts->flags=data->front()&3;
      opts->strength=(data->front()>>2)&3;
      if(!opts->strength) opts->strength=2;
      opts->halfRate=(data->front()&16)!=0;
      opts->code.assign(data->begin()+1,data->end());
      options_=opts;
      for(auto& output:outputs_) output->Configure(opts);
      return result->Success();
    }
    if (method_call.method_name().compare("registerTexture") == 0) {'''),
      ('      auto id = output->TextureId();','      output->Configure(options_);\n      auto id = output->TextureId();'))
adapt('flutter_gpu_texture_renderer_plugin_c_api.cpp')
