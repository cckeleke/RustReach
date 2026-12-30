// Included by qsv.cc only in diagnostic builds. One capture producer,
// one codec consumer. The mailbox owns one pending lease and can replace it.
// No borrowed duplication texture crosses the thread boundary.
#pragma once
namespace {
struct MediaEngine {
    Stream surfaces[3];
    // Keep the last NV12 surface pinned after the lease is returned. Static
    // refresh can encode it again even as the producer writes a newer image.
    int active = -1;

    bool init(Stream &codec) {
        for (int i = 0; i < 3; ++i) {
            Stream &dst = surfaces[i];
            dst.width = codec.width;
            dst.height = codec.height;
            dst.video = codec.video;
            dst.immediate = codec.immediate;
            dst.processor = codec.processor;
            dst.modes = codec.modes;
            dst.context = codec.context;
            if (!i) {
                dst.frame = av_frame_clone(codec.frame);
                dst.mapped = av_frame_clone(codec.mapped);
                dst.output = codec.output;
                if (!dst.frame || !dst.mapped) return false;
                continue;
            }
            dst.frame = av_frame_alloc();
            dst.mapped = av_frame_alloc();
            if (!dst.frame || !dst.mapped ||
                av_hwframe_get_buffer(codec.codec->hw_frames_ctx, dst.frame, 0) < 0)
                return false;
            dst.mapped->format = AV_PIX_FMT_D3D11;
            if (av_hwframe_map(dst.mapped, dst.frame,
                    AV_HWFRAME_MAP_WRITE | AV_HWFRAME_MAP_OVERWRITE) < 0) return false;
            auto texture = reinterpret_cast<ID3D11Texture2D*>(dst.mapped->data[0]);
            const auto slice = reinterpret_cast<uintptr_t>(dst.mapped->data[1]);
            if (!texture) return false;
            D3D11_TEXTURE2D_DESC desc{};
            texture->GetDesc(&desc);
            if (desc.Format != DXGI_FORMAT_NV12 || slice >= desc.ArraySize) return false;
            for (int j = 0; j < i; ++j) {
                const auto other = surfaces[j].mapped;
                if (other->data[0] == dst.mapped->data[0] &&
                    other->data[1] == dst.mapped->data[1]) return false;
            }
            D3D11_VIDEO_PROCESSOR_OUTPUT_VIEW_DESC view{};
            view.ViewDimension = D3D11_VPOV_DIMENSION_TEXTURE2D;
            if (desc.ArraySize > 1) {
                view.ViewDimension = D3D11_VPOV_DIMENSION_TEXTURE2DARRAY;
                view.Texture2DArray.FirstArraySlice = UINT(slice);
                view.Texture2DArray.ArraySize = 1;
            }
            if (FAILED(dst.video->CreateVideoProcessorOutputView(texture, dst.modes.Get(),
                    &view, &dst.output))) return false;
        }
        return true;
    }

    // Producer only, before any lease can reach the encoder. Keep the
    // original BGRA pool when the driver would need an intermediate copy.
    bool published = false;
    bool admit(GpuPool &pool, ID3D11Texture2D *source) {
        if (published) return true;
        D3D11_VIDEO_PROCESSOR_INPUT_VIEW_DESC spec{};
        spec.ViewDimension = D3D11_VPIV_DIMENSION_TEXTURE2D;
        ComPtr<ID3D11VideoProcessorInputView> probe;
        auto &s = surfaces[0];
        auto status = s.video->CreateVideoProcessorInputView(source, s.modes.Get(), &spec, &probe);
#ifdef RR_SINGLE_MEDIA
        // Shader-only duplication surfaces need the same processor's local
        // input texture. prepare_input owns it and still outputs NV12.
        if (FAILED(status) && status != E_INVALIDARG) return false;
#else
        if (FAILED(status)) return false;
#endif
        for (int i = 0; i < 3; ++i)
            pool.slots[i].texture = reinterpret_cast<ID3D11Texture2D*>(surfaces[i].mapped->data[0]);
        published = true;
        return true;
    }

    int submit(GpuPool &pool, ID3D11Texture2D *source) {
        int slot = -1;
        {
            std::lock_guard<std::mutex> lock(pool.mutex);
            for (int i = 0; i < 3; ++i) {
                if (i != active && !pool.slots[i].busy) {
                    pool.slots[i].busy = true;
                    slot = i;
                    break;
                }
            }
        }
        if (slot < 0) return -1;
        // Queue the blit on the protected D3D context before releasing DXGI.
        // Drivers rejecting direct input views use the existing local GPU copy.
        auto start = std::chrono::steady_clock::now();
        if (prepare_input(&surfaces[slot], source, -1)) {
            surfaces[slot].blit_us = std::chrono::duration_cast<std::chrono::microseconds>(
                std::chrono::steady_clock::now() - start).count();
            return slot;
        }
        std::lock_guard<std::mutex> lock(pool.mutex);
        pool.slots[slot].busy = false;
        return -1;
    }

    void *select(GpuPool &pool, Stream &codec, int slot) {
        auto &src = surfaces[slot];
        if (!src.ready) return nullptr;
        {
            std::lock_guard<std::mutex> lock(pool.mutex);
            // Return the previous frame to its own surface before unpinning
            // it. The codec owns the active frame through any idle refresh.
            if (active >= 0) std::swap(codec.frame, surfaces[active].frame);
            std::swap(codec.frame, src.frame);
            active = slot;
        }
        codec.cached = src.cached;
        codec.blit_us = src.blit_us;
        codec.ready = true;
        return src.mapped->data[0];
    }
};
}

extern "C" uint64_t rr_media_blit_us(Stream *codec) { return codec->blit_us; }

extern "C" int rr_media_active(GpuPool *pool) { return pool && pool->media ? 1 : 0; }

// Called on the codec thread before the capture worker is signalled.
// Publish the pool only after all surfaces are valid. On failure the original
// BGRA slots and the legacy encoder path remain usable.
extern "C" Stream *rr_media_open(GpuPool *pool, int w, int h, int kbps, int fps, int hevc) {
    if (!pool || pool->media || !pool->device) return nullptr;
    std::unique_ptr<Stream> codec;
    const bool high = fps > 60 && (hevc || (w >= 2304 && h >= 1440));
    // Older Intel drivers can reject power-saving mode or explicit slices.
    // Retry within the same NV12 engine before falling back to software.
    for (int attempt = high ? 0 : 1; attempt < 3; ++attempt) {
        codec.reset(new(std::nothrow) Stream);
        if (!codec) return nullptr;
        if (codec->open(pool->device.Get(), pool->width, pool->height, w, h,
                kbps, fps, attempt < 2, hevc != 0, attempt == 0, true)) break;
        codec.reset();
    }
    if (!codec) return nullptr;
    try {
        auto engine = std::make_shared<MediaEngine>();
        if (!engine->init(*codec)) return nullptr;
        pool->media = std::move(engine);
    } catch (const std::bad_alloc &) {
        return nullptr;
    }
    return codec.release();
}
