#pragma once
#include <thread>
#include <mfxvideo.h>
extern "C" {
#include <libavcodec/avcodec.h>
#include <libavcodec/qsv.h>
#include <libavutil/hwcontext_qsv.h>
}

// Use the hardware device's session for this encoder only. Keep FFmpeg's
// original codec parameters, but retain explicit access to sync points.
struct External {
    AVQSVContext context{};
    mfxVideoParam param{};
    AVBufferPool *buffers = nullptr;
    ~External(){ av_buffer_pool_uninit(&buffers); }
    size_t capacity = 0;
    bool start(){
        if (MFXVideoENCODE_GetVideoParam(context.session, &param) < 0 || param.AsyncDepth != 1)
            return false;
        // QSV can raise the requested bitrate at high frame rates. Honor the
        // driver's minimum bitstream capacity even for a tiny first IDR.
        const size_t multiplier = param.mfx.BRCParamMultiplier ? param.mfx.BRCParamMultiplier : 1;
        const size_t bytes = size_t(param.mfx.BufferSizeInKB) * multiplier * 1024;
        if (bytes > 64u * 1024 * 1024) return false;
        if (buffers && bytes <= capacity) return true;
        capacity = bytes < 2u * 1024 * 1024 ? 2u * 1024 * 1024 : bytes;
        av_buffer_pool_uninit(&buffers);
        buffers = av_buffer_pool_init(capacity + AV_INPUT_BUFFER_PADDING_SIZE, nullptr);
        return buffers != nullptr;
    }
    bool reset(unsigned kbps){
        auto next=param;
        const unsigned factor=next.mfx.BRCParamMultiplier ? next.mfx.BRCParamMultiplier : 1;
        if(!kbps || kbps/factor>65535 || kbps<factor)return false;
        next.mfx.MaxKbps=next.mfx.TargetKbps=mfxU16(kbps/factor);
        if(MFXVideoENCODE_Reset(context.session,&next)<0)return false;
        return start();
    }
    mfxFrameAllocator allocator{};
    bool bind(AVCodecContext *codec){
        auto dev=reinterpret_cast<AVHWDeviceContext*>(codec->hw_device_ctx->data);
        context.session=static_cast<AVQSVDeviceContext*>(dev->hwctx)->session;
        context.iopattern=MFX_IOPATTERN_IN_VIDEO_MEMORY;
        allocator.GetHDL=[](mfxHDL,mfxMemId id,mfxHDL *out)->mfxStatus{
            auto src=static_cast<mfxHDLPair*>(id);
            auto dst=reinterpret_cast<mfxHDLPair*>(out);
            dst->first=src->first;
            if(src->second!=(mfxHDL)(uintptr_t)MFX_INFINITE)dst->second=src->second;
            return MFX_ERR_NONE;
        };
        allocator.Alloc=[](mfxHDL,mfxFrameAllocRequest*,mfxFrameAllocResponse*)->mfxStatus{return MFX_ERR_UNSUPPORTED;};
        allocator.Free=[](mfxHDL,mfxFrameAllocResponse*)->mfxStatus{return MFX_ERR_UNSUPPORTED;};
        allocator.Lock=allocator.Unlock=[](mfxHDL,mfxMemId,mfxFrameData*)->mfxStatus{return MFX_ERR_UNSUPPORTED;};
        auto status=MFXVideoCORE_SetFrameAllocator(context.session,&allocator);
        if(status<0)return false;
        codec->hwaccel_context=&context;
        return true;
    }
};
