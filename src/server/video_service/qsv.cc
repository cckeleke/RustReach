// Windows H.264/H.265. DXGI copies into leased textures. The D3D11
// video processor and QSV share a device; no CPU readback or frame FIFO.
#include <d3d11_1.h>
#include <d3d10.h>
#include <wrl/client.h>
#include <new>
#include <initializer_list>
#include <mutex>
#include <chrono>
#include <memory>
extern "C" {
#include <libavcodec/avcodec.h>
#include <libavutil/hwcontext_d3d11va.h>
#include <libavutil/opt.h>
}
#ifdef RR_SINGLE_MEDIA
#include "single_mfx.h"
#endif
using Microsoft::WRL::ComPtr;
namespace {
struct GpuOwnedTexture {
    ComPtr<ID3D11Texture2D> texture;
    bool busy = false;
};

#ifdef RR_PERF_TEST
struct MediaEngine;
#endif
struct GpuPool {
#ifdef RR_PERF_TEST
    std::shared_ptr<MediaEngine> media;
#endif
    ComPtr<ID3D11Device> device;
    ComPtr<ID3D11DeviceContext> immediate;
    std::mutex mutex;
    GpuOwnedTexture slots[3];
    UINT width = 0, height = 0;
};

struct Stream {
#ifdef RR_SINGLE_MEDIA
    External external;
    int applied_rate = 0;
#endif
#ifdef RR_PERF_TEST
    uint64_t submit_us = 0, packet_us = 0, blit_us = 0;
#endif
    AVCodecContext *codec = nullptr;
    AVFrame *frame = nullptr, *mapped = nullptr;
    AVPacket *packet = nullptr;
    ComPtr<ID3D11DeviceContext> immediate;
    ComPtr<ID3D11VideoDevice> video;
    ComPtr<ID3D11VideoContext1> context;
    ComPtr<ID3D11VideoProcessorEnumerator> modes;
    ComPtr<ID3D11VideoProcessor> processor;
    ComPtr<ID3D11VideoProcessorOutputView> output;
    ComPtr<ID3D11Texture2D> compatible;
    ComPtr<ID3D11VideoProcessorInputView> cached;
    // Only the three owned mailbox textures can be cached. Their views
    // hold a COM reference, so a pointer cannot be recycled underneath us.
    ComPtr<ID3D11VideoProcessorInputView> views[3];
    ID3D11Texture2D *sources[3]{};
    UINT width = 0, height = 0;
    bool first = true;
    bool ready = false;
    bool fast = false;

    ~Stream() {
        output.Reset();
        av_packet_free(&packet);
        av_frame_free(&mapped);
        av_frame_free(&frame);
        avcodec_free_context(&codec);
    }

    void rate(int kbps, int fps) {
        codec->rc_max_rate = int64_t(kbps) * 1000;
        codec->bit_rate = codec->rc_max_rate - 1;
        codec->framerate = {fps, 1};
    }

    bool open(ID3D11Device *device, int sw, int sh, int w, int h, int kbps, int fps, bool low_power, bool hevc, bool high_rate = false, bool pipeline = false) {
        fast = low_power;
        width = sw;
        height = sh;
        device->GetImmediateContext(&immediate);
        if (!immediate || FAILED(immediate.As(&context)) ||
            FAILED(device->QueryInterface(IID_PPV_ARGS(&video)))) return false;
        ComPtr<ID3D10Multithread> protection;
        if (FAILED(device->QueryInterface(IID_PPV_ARGS(&protection)))) return false;
        protection->SetMultithreadProtected(TRUE);
        if (!protection->GetMultithreadProtected()) return false;
        const AVCodec *av = avcodec_find_encoder_by_name(hevc ? "hevc_qsv" : "h264_qsv");
        if (!av || !(codec = avcodec_alloc_context3(av))) return false;
        auto base = av_hwdevice_ctx_alloc(AV_HWDEVICE_TYPE_D3D11VA);
        if (!base) return false;
        auto hw = static_cast<AVHWDeviceContext*>(static_cast<void*>(base->data));
        auto dx = static_cast<AVD3D11VADeviceContext*>(hw->hwctx);
        device->AddRef();
        dx->device = device;
        immediate.CopyTo(&dx->device_context);
        bool ok = av_hwdevice_ctx_init(base) >= 0 &&
            av_hwdevice_ctx_create_derived(&codec->hw_device_ctx, AV_HWDEVICE_TYPE_QSV, base, 0) >= 0;
        av_buffer_unref(&base);
        if (!ok) return false;
        codec->hw_frames_ctx = av_hwframe_ctx_alloc(codec->hw_device_ctx);
        if (!codec->hw_frames_ctx) return false;
        auto pool = reinterpret_cast<AVHWFramesContext*>(codec->hw_frames_ctx->data);
        pool->format = codec->pix_fmt = AV_PIX_FMT_QSV;
        pool->sw_format = codec->sw_pix_fmt = AV_PIX_FMT_NV12;
        pool->width = codec->width = w;
        pool->height = codec->height = h;
        pool->initial_pool_size = 1;
#ifdef RR_PERF_TEST
        if (pipeline) pool->initial_pool_size = 3;
#endif
        if (av_hwframe_ctx_init(codec->hw_frames_ctx) < 0) return false;
#ifdef RR_SINGLE_MEDIA
        if (!external.bind(codec)) return false;
        applied_rate = kbps;
#endif
        rate(kbps, fps);
        codec->time_base = {1, 1000};
        codec->gop_size = 65535;
        codec->max_b_frames = 0;
        if (high_rate) {
            if (hevc) codec->refs = 1;
            else codec->slices = 4;
        }
        codec->flags |= AV_CODEC_FLAG_LOW_DELAY;
        codec->flags2 |= AV_CODEC_FLAG2_LOCAL_HEADER;
        codec->profile = hevc ? FF_PROFILE_HEVC_MAIN : FF_PROFILE_H264_HIGH;
        codec->color_range = AVCOL_RANGE_MPEG;
        codec->colorspace = AVCOL_SPC_SMPTE170M;
        codec->color_primaries = AVCOL_PRI_SMPTE170M;
        codec->color_trc = AVCOL_TRC_SMPTE170M;
        if (low_power && av_opt_set_int(codec->priv_data, "low_power", 1, 0) < 0)
            return false;
        if (av_opt_set(codec->priv_data, "preset", "veryfast", 0) < 0 ||
            av_opt_set_int(codec->priv_data, "async_depth", 1, 0) < 0 ||
            (!hevc && av_opt_set_int(codec->priv_data, "look_ahead", 0, 0) < 0) ||
            avcodec_open2(codec, av, nullptr) < 0) return false;

#ifdef RR_SINGLE_MEDIA
        if (!external.start()) return false;
#endif
        frame = av_frame_alloc();
        mapped = av_frame_alloc();
        packet = av_packet_alloc();
        if (!frame || !mapped || !packet ||
            av_hwframe_get_buffer(codec->hw_frames_ctx, frame, 0) < 0) return false;
        mapped->format = AV_PIX_FMT_D3D11;
        if (av_hwframe_map(mapped, frame, AV_HWFRAME_MAP_WRITE | AV_HWFRAME_MAP_OVERWRITE) < 0 ||
            !mapped->data[0] || mapped->data[1]) return false;
        auto dst = reinterpret_cast<ID3D11Texture2D*>(mapped->data[0]);
        D3D11_TEXTURE2D_DESC desc{};
        dst->GetDesc(&desc);
        if (desc.Format != DXGI_FORMAT_NV12 || desc.Width < UINT(w) || desc.Height < UINT(h))
            return false;
        D3D11_VIDEO_PROCESSOR_CONTENT_DESC spec{};
        spec.InputFrameFormat = D3D11_VIDEO_FRAME_FORMAT_PROGRESSIVE;
        spec.InputFrameRate = spec.OutputFrameRate = {UINT(fps), 1};
        spec.InputWidth = sw;
        spec.InputHeight = sh;
        spec.OutputWidth = w;
        spec.OutputHeight = h;
        spec.Usage = D3D11_VIDEO_USAGE_OPTIMAL_SPEED;
        D3D11_VIDEO_PROCESSOR_OUTPUT_VIEW_DESC out{};
        out.ViewDimension = D3D11_VPOV_DIMENSION_TEXTURE2D;
        if (FAILED(video->CreateVideoProcessorEnumerator(&spec, &modes)) ||
            FAILED(video->CreateVideoProcessor(modes.Get(), 0, &processor)) ||
            FAILED(video->CreateVideoProcessorOutputView(dst, modes.Get(), &out, &output)))
            return false;
        auto p = processor.Get();
        RECT src{0, 0, sw, sh}, target{0, 0, w, h};
        context->VideoProcessorSetStreamAutoProcessingMode(p, 0, FALSE);
        context->VideoProcessorSetStreamFrameFormat(p, 0, spec.InputFrameFormat);
        context->VideoProcessorSetStreamColorSpace1(p, 0, DXGI_COLOR_SPACE_RGB_FULL_G22_NONE_P709);
        context->VideoProcessorSetOutputColorSpace1(p, DXGI_COLOR_SPACE_YCBCR_STUDIO_G22_LEFT_P601);
        context->VideoProcessorSetStreamSourceRect(p, 0, TRUE, &src);
        context->VideoProcessorSetStreamDestRect(p, 0, TRUE, &target);
        context->VideoProcessorSetOutputTargetRect(p, TRUE, &target);
        return true;
    }
};
}

#ifndef RR_SINGLE_MEDIA
extern "C" void *rr_qsv_open(ID3D11Device *dev, int sw, int sh, int w, int h, int kbps, int fps, int hevc) {
    if (!dev) return nullptr;
    // Retry the previous driver defaults if the low-latency profile fails.
    const int first = fps > 60 && (hevc || (w >= 2304 && h >= 1440)) ? 0 : 1;
    for (int attempt = first; attempt < 3; ++attempt) {
        Stream *s = new(std::nothrow) Stream;
        if (s && s->open(dev, sw, sh, w, h, kbps, fps, attempt < 2, hevc != 0, attempt == 0)) return s;
        delete s;
    }
    return nullptr;
}
#endif
#ifdef RR_PERF_TEST
extern "C" void rr_qsv_cost(Stream *s, uint64_t *submit, uint64_t *packet) {
    *submit = s->submit_us;
    *packet = s->packet_us;
}
#endif
extern "C" int rr_qsv_mode(Stream *s) {
    return (s->fast ? 1 : 0) | (s->cached ? 2 : 0);
}
extern "C" void rr_qsv_close(Stream *s) { delete s; }
extern "C" void rr_qsv_rate(Stream *s, int kbps, int fps) { s->rate(kbps, fps); }

// One writer, one pending frame and one in-flight frame. Capture and encode
// submit to the same protected immediate context, in that order. A lease is
// not returned until the encoder has consumed the input or the job is replaced.
extern "C" void *rr_gpu_pool_open(ID3D11Device *device, UINT width, UINT height) {
    if (!device || !width || !height ||
        (device->GetCreationFlags() & D3D11_CREATE_DEVICE_SINGLETHREADED)) return nullptr;
    ComPtr<ID3D10Multithread> protection;
    if (FAILED(device->QueryInterface(IID_PPV_ARGS(&protection)))) return nullptr;
    protection->SetMultithreadProtected(TRUE);
    if (!protection->GetMultithreadProtected()) return nullptr;
    std::unique_ptr<GpuPool> pool(new(std::nothrow) GpuPool);
    if (!pool) return nullptr;
    pool->device = device;
    device->GetImmediateContext(&pool->immediate);
    if (!pool->immediate) return nullptr;
    pool->width = width;
    pool->height = height;
#ifdef RR_SINGLE_MEDIA
    // The Intel worker installs its own NV12 slots. Other adapters need BGRA leases.
    ComPtr<IDXGIDevice> dxgi;
    ComPtr<IDXGIAdapter> adapter;
    DXGI_ADAPTER_DESC hardware{};
    if (FAILED(device->QueryInterface(IID_PPV_ARGS(&dxgi))) ||
        FAILED(dxgi->GetAdapter(&adapter)) || FAILED(adapter->GetDesc(&hardware))) return nullptr;
    if (hardware.VendorId == 0x8086) return pool.release();
#endif
    D3D11_TEXTURE2D_DESC desc{};
    desc.Width = width;
    desc.Height = height;
    desc.MipLevels = desc.ArraySize = desc.SampleDesc.Count = 1;
    desc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
    desc.BindFlags = D3D11_BIND_SHADER_RESOURCE | D3D11_BIND_RENDER_TARGET;
    for (auto &slot : pool->slots) {
        if (FAILED(device->CreateTexture2D(&desc, nullptr, &slot.texture))) return nullptr;
    }
    return pool.release();
}

extern "C" void rr_gpu_pool_close(GpuPool *pool) { delete pool; }
extern "C" ID3D11Device *rr_gpu_pool_device(GpuPool *pool) { return pool->device.Get(); }
extern "C" ID3D11Texture2D *rr_gpu_pool_texture(GpuPool *pool, int slot) {
    return slot >= 0 && slot < 3 ? pool->slots[slot].texture.Get() : nullptr;
}

#ifdef RR_PERF_TEST
static void *prepare_input(Stream *, ID3D11Texture2D *, int);
#include "media_engine.h"
#endif

extern "C" int rr_gpu_pool_copy(GpuPool *pool, ID3D11Texture2D *input) {
    if (!pool || !input) return -1;
    D3D11_TEXTURE2D_DESC desc{};
    input->GetDesc(&desc);
    ComPtr<ID3D11Device> source;
    input->GetDevice(&source);
    if (source.Get() != pool->device.Get() || desc.Width != pool->width ||
        desc.Height != pool->height || desc.Format != DXGI_FORMAT_B8G8R8A8_UNORM ||
        desc.ArraySize != 1 || desc.MipLevels != 1 || desc.SampleDesc.Count != 1 ||
        desc.SampleDesc.Quality != 0) return -1;
#ifdef RR_PERF_TEST
    if (pool->media) {
        if (pool->media->admit(*pool, input)) return pool->media->submit(*pool, input);
        // No job published yet. The codec still owns its original single output.
#ifdef RR_SINGLE_MEDIA
        return -1;
#else
        pool->media.reset();
#endif
    }
#endif
    std::lock_guard<std::mutex> lock(pool->mutex);
    for (int i = 0; i < 3; ++i) {
        auto &slot = pool->slots[i];
        if (slot.busy || !slot.texture) continue;
        pool->immediate->CopyResource(slot.texture.Get(), input);
        slot.busy = true;
        return i;
    }
    return -1;
}

extern "C" void rr_gpu_pool_release(GpuPool *pool, int slot) {
    std::lock_guard<std::mutex> lock(pool->mutex);
    if (slot >= 0 && slot < 3) pool->slots[slot].busy = false;
}

// Never retain a duplication view beyond ReleaseFrame.
static void *prepare_input(Stream *s, ID3D11Texture2D *input, int slot) {
    s->ready = false;
    D3D11_TEXTURE2D_DESC desc{};
    input->GetDesc(&desc);
    if (desc.Width != s->width || desc.Height != s->height ||
        desc.Format != DXGI_FORMAT_B8G8R8A8_UNORM) return nullptr;
    D3D11_VIDEO_PROCESSOR_INPUT_VIEW_DESC spec{};
    spec.ViewDimension = D3D11_VPIV_DIMENSION_TEXTURE2D;
    ComPtr<ID3D11VideoProcessorInputView> view;
    // Some duplication surfaces only allow shader reads. Prefer a direct
    // view; on E_INVALIDARG reuse one GPU-local video-compatible texture.
    if (slot >= 0 && s->sources[slot] == input) {
        view = s->views[slot];
    } else if (!s->cached) {
        HRESULT hr = s->video->CreateVideoProcessorInputView(input, s->modes.Get(), &spec, &view);
        if (hr == E_INVALIDARG) {
            ComPtr<ID3D11Device> dev;
            input->GetDevice(&dev);
            desc.Usage = D3D11_USAGE_DEFAULT;
            desc.BindFlags = D3D11_BIND_RENDER_TARGET;
            desc.CPUAccessFlags = desc.MiscFlags = 0;
            if (FAILED(dev->CreateTexture2D(&desc, nullptr, &s->compatible)) ||
                FAILED(s->video->CreateVideoProcessorInputView(s->compatible.Get(),
                    s->modes.Get(), &spec, &s->cached))) return nullptr;
        } else if (FAILED(hr)) return nullptr;
        else if (slot >= 0) {
            s->views[slot] = view;
            s->sources[slot] = input;
        }
    }
    if (s->cached) {
        s->immediate->CopyResource(s->compatible.Get(), input);
        view = s->cached;
    }
    D3D11_VIDEO_PROCESSOR_STREAM stream{};
    stream.Enable = TRUE;
    stream.pInputSurface = view.Get();
    if (FAILED(s->context->VideoProcessorBlt(s->processor.Get(), s->output.Get(), 0, 1, &stream)))
        return nullptr;
    s->ready = true;
    return s->mapped->data[0];
}

extern "C" void *rr_qsv_prepare(Stream *s, ID3D11Texture2D *input) {
    return prepare_input(s, input, -1);
}

extern "C" void *rr_qsv_prepare_pool(Stream *s, GpuPool *pool, int slot) {
    if (!pool || slot < 0 || slot >= 3) return nullptr;
#ifdef RR_PERF_TEST
    if (pool->media) return pool->media->select(*pool, *s, slot);
#endif
    return prepare_input(s, pool->slots[slot].texture.Get(), slot);
}

// The caller copies the packet before making another call. Require synchronous
// output: never overwrite an in-flight surface if the driver buffers a frame.
extern "C" int rr_qsv_encode(Stream *s, int64_t pts, const uint8_t **data, int *key) {
    if (!s->ready) return -1;
    s->ready = false;
    av_packet_unref(s->packet);
    s->frame->pts = pts;
#ifdef RR_PERF_TEST
    auto start = std::chrono::steady_clock::now();
#endif
#ifdef RR_SINGLE_MEDIA
    auto &x = s->external;
    const int rate = int(s->codec->rc_max_rate / 1000);
    if (rate != s->applied_rate) {
        if (!x.reset(rate)) return -1;
        s->applied_rate = rate;
    }
    auto surface = *reinterpret_cast<mfxFrameSurface1*>(s->frame->data[3]);
    surface.Info = x.param.mfx.FrameInfo;
    surface.Data.TimeStamp = pts * 90;
    auto packet = s->packet;
    if (!(packet->buf = av_buffer_pool_get(x.buffers))) return -1;
    mfxBitstream bits{};
    bits.Data = packet->buf->data;
    bits.MaxLength = mfxU32(packet->buf->size) - AV_INPUT_BUFFER_PADDING_SIZE;
    mfxEncodeCtrl ctrl{};
    if (s->first) ctrl.FrameType = MFX_FRAMETYPE_I | MFX_FRAMETYPE_REF | MFX_FRAMETYPE_IDR;
    mfxSyncPoint point = nullptr;
    auto session = x.context.session;
    for (;;) {
        auto rc = MFXVideoENCODE_EncodeFrameAsync(session, &ctrl, &surface, &bits, &point);
        if (rc == MFX_WRN_DEVICE_BUSY && !point &&
            std::chrono::steady_clock::now() - start < std::chrono::milliseconds(500)) {
            std::this_thread::sleep_for(std::chrono::milliseconds(1));
            continue;
        }
        if (rc < 0 || !point) { MFXVideoENCODE_Close(session); return -1; }
        break;
    }
    auto sent = std::chrono::steady_clock::now();
    int ret = MFXVideoCORE_SyncOperation(session, point, 2000);
    if (ret || surface.Data.Locked || !bits.DataLength || bits.DataOffset > bits.MaxLength ||
        bits.DataLength > bits.MaxLength - bits.DataOffset || bits.TimeStamp != surface.Data.TimeStamp) {
        MFXVideoENCODE_Close(session);
        return -1;
    }
    packet->data = bits.Data + bits.DataOffset;
    packet->size = bits.DataLength;
    packet->pts = pts;
    if (bits.FrameType & MFX_FRAMETYPE_IDR) packet->flags |= AV_PKT_FLAG_KEY;
#else
    int ret = avcodec_send_frame(s->codec, s->frame);
    if (ret < 0) return ret;
#ifdef RR_PERF_TEST
    auto sent = std::chrono::steady_clock::now();
#endif
    ret = avcodec_receive_packet(s->codec, s->packet);
#endif
#ifdef RR_PERF_TEST
    auto done = std::chrono::steady_clock::now();
    s->submit_us = std::chrono::duration_cast<std::chrono::microseconds>(sent - start).count();
    s->packet_us = std::chrono::duration_cast<std::chrono::microseconds>(done - sent).count();
#endif
    if (ret < 0) return ret;
    if (!s->packet->data || s->packet->size <= 0 || s->packet->pts != pts) return -1;
    // A live switch must begin with an independent reference.
    if (s->first && !(s->packet->flags & AV_PKT_FLAG_KEY)) return -1;
    s->first = false;
    *data = s->packet->data;
    *key = !!(s->packet->flags & AV_PKT_FLAG_KEY);
    s->ready = true;
    return s->packet->size;
}
