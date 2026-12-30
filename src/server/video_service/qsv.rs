//! The direct QSV session and all mapped frames stay on the encoding thread.
use super::*;
use scrap::{codec::EncoderApi, EncodeYuvFormat, Frame, Pixfmt};
use std::{cell::Cell, ffi::c_void, rc::Rc};

pub(super) fn failure_key(codec: CodecFormat) -> &'static str {
    if codec == CodecFormat::H265 {
        "qsv-hevc-direct-failed"
    } else {
        "qsv-direct-failed"
    }
}

pub(super) fn fallback(sp: &GenericService, codec: CodecFormat) {
    sp.set_option_bool(failure_key(codec), true);
    crate::video_timing::metric(format_args!("pacing qsv_direct=failed"));
}

extern "C" {
    #[cfg(not(feature = "single-media"))]
    fn rr_qsv_open(
        dev: *mut c_void,
        sw: i32,
        sh: i32,
        w: i32,
        h: i32,
        kbps: i32,
        fps: i32,
        hevc: i32,
    ) -> *mut c_void;
    #[cfg(feature = "perf-diagnostics")]
    fn rr_media_open(
        pool: *mut c_void,
        w: i32,
        h: i32,
        kbps: i32,
        fps: i32,
        hevc: i32,
    ) -> *mut c_void;
    #[cfg(feature = "perf-diagnostics")]
    fn rr_media_blit_us(s: *mut c_void) -> u64;
    #[cfg(feature = "perf-diagnostics")]
    fn rr_qsv_cost(s: *mut c_void, submit: *mut u64, packet: *mut u64);
    fn rr_qsv_mode(s: *mut c_void) -> i32;
    fn rr_qsv_close(s: *mut c_void);
    fn rr_qsv_prepare(s: *mut c_void, texture: *mut c_void) -> *mut c_void;
    fn rr_qsv_prepare_pool(s: *mut c_void, pool: *mut c_void, slot: i32) -> *mut c_void;
    fn rr_qsv_rate(s: *mut c_void, kbps: i32, fps: i32);
    fn rr_qsv_encode(s: *mut c_void, ms: i64, data: *mut *const u8, key: *mut i32) -> i32;
}

pub(super) struct Surface {
    handle: *mut c_void,
    failed: Cell<bool>,
    prepared: Cell<*mut c_void>,
}

impl Drop for Surface {
    fn drop(&mut self) {
        unsafe { rr_qsv_close(self.handle) }
    }
}

impl Surface {
    #[cfg(feature = "perf-diagnostics")]
    pub(super) fn cost(&self) -> (u64, u64) {
        let (mut submit, mut packet) = (0, 0);
        unsafe { rr_qsv_cost(self.handle, &mut submit, &mut packet) };
        (submit, packet)
    }
    #[cfg(feature = "perf-diagnostics")]
    pub(super) fn capture_blit(&self) -> Duration {
        Duration::from_micros(unsafe { rr_media_blit_us(self.handle) })
    }

    pub(super) fn mode(&self) -> i32 {
        unsafe { rr_qsv_mode(self.handle) }
    }
    pub(super) fn failed(&self) -> bool {
        self.failed.get()
    }

    pub(super) fn prepared_frame(&self) -> Option<Frame<'_>> {
        let out = self.prepared.get();
        (!out.is_null()).then_some(Frame::Texture((out, 0)))
    }

    // SAFETY: caller holds this slot's lease through encode.
    pub(super) unsafe fn prepare_pool(&self, pool: *mut c_void, slot: i32) -> Option<Frame<'_>> {
        if self.failed() {
            return None;
        }
        self.prepared.set(rr_qsv_prepare_pool(self.handle, pool, slot));
        self.prepared_frame()
    }

    // Input must be a live D3D11 texture from the same capture device.
    pub(super) unsafe fn prepare(&self, input: &Frame<'_>) -> Option<Frame<'_>> {
        let Frame::Texture((texture, 0)) = input else {
            return None;
        };
        if texture.is_null() || self.failed() {
            return None;
        }
        self.prepared.set(rr_qsv_prepare(self.handle, *texture));
        self.prepared_frame()
    }
}

struct Direct {
    hevc: bool,
    surface: Rc<Surface>,
    cfg: VRamEncoderConfig,
    rate: u32,
    fps: u32,
}

fn eligible(vendor: u32, source: (usize, usize), size: (usize, usize), fps: u32) -> bool {
    vendor == 0x8086
        && fps >= 60
        && source.0 <= 16384
        && source.1 <= 16384
        && size.0 >= 64
        && size.1 >= 64
        && size.0 % 2 == 0
        && size.1 % 2 == 0
        && size.0 <= source.0
        && size.1 <= source.1
        && source.0 <= size.0 * 2
        && source.1 <= size.1 * 2
}

// SAFETY: cfg.device must belong to the live capture worker.
pub(super) unsafe fn open(
    cfg: &EncoderCfg,
    format: CodecFormat,
    native: (usize, usize),
    fps: u32,
    rate: u32,
) -> Option<(Encoder, Rc<Surface>)> {
    open_worker(cfg, format, native, fps, rate, std::ptr::null_mut())
}

// SAFETY: a non-null pool belongs to this capture device. The worker
// publishes it to the producer only after codec initialization completes.
pub(super) unsafe fn open_worker(
    cfg: &EncoderCfg,
    format: CodecFormat,
    native: (usize, usize),
    fps: u32,
    rate: u32,
    _pool: *mut c_void,
) -> Option<(Encoder, Rc<Surface>)> {
    let EncoderCfg::VRAM(cfg) = cfg else {
        return None;
    };
    // Negotiation may change while the display worker creates its encoder.
    if cfg.codec_format() != format {
        return None;
    }
    let hevc = match format {
        CodecFormat::H264 => false,
        CodecFormat::H265 => true,
        _ => return None,
    };
    let (w, h) = (cfg.width, cfg.height);
    if !eligible(cfg.device.vendor_id, native, (w, h), fps)
        || cfg.device.device.is_null()
        || rate == 0
        || cfg.keyframe_interval.is_some()
    {
        return None;
    }
    let fps = fps.min(120);
    #[cfg(feature = "perf-diagnostics")]
    #[cfg(feature = "single-media")]
    let experimental = !_pool.is_null();
    #[cfg(all(feature = "perf-diagnostics", not(feature = "single-media")))]
    let experimental = !_pool.is_null()
        && std::env::var("RUSTREACH_MEDIA_ENGINE").as_deref() == Ok("experimental");
    #[cfg(feature = "perf-diagnostics")]
    let candidate = if experimental {
        let handle = rr_media_open(_pool, w as _, h as _, rate as _, fps as _, hevc as _);
        let path = if handle.is_null() { "fallback" } else { "nv12" };
        crate::video_timing::metric(format_args!("pacing media_engine={path} codec={format:?}"));
        handle
    } else {
        std::ptr::null_mut()
    };
    #[cfg(not(feature = "perf-diagnostics"))]
    let candidate = std::ptr::null_mut::<c_void>();
    #[cfg(feature = "single-media")]
    let handle = candidate;
    #[cfg(not(feature = "single-media"))]
    let handle = if candidate.is_null() {
        rr_qsv_open(
            cfg.device.device,
            native.0 as _,
            native.1 as _,
            w as _,
            h as _,
            rate as _,
            fps as _,
            hevc as i32,
        )
    } else {
        candidate
    };
    if handle.is_null() {
        return None;
    }
    let surface = Rc::new(Surface {
        handle,
        failed: Cell::new(false),
        prepared: Cell::new(std::ptr::null_mut()),
    });
    let codec = Direct {
        hevc,
        surface: surface.clone(),
        cfg: cfg.clone(),
        rate,
        fps,
    };
    Some((
        Encoder {
            codec: Box::new(codec),
        },
        surface,
    ))
}

impl EncoderApi for Direct {
    fn new(_: EncoderCfg, _: bool) -> ResultType<Self> {
        bail!("requires desktop device")
    }

    fn encode_to_message(&mut self, _: EncodeInput, ms: i64) -> ResultType<VideoFrame> {
        let mut data = std::ptr::null();
        let mut key = 0;
        let size = unsafe { rr_qsv_encode(self.surface.handle, ms, &mut data, &mut key) };
        if size <= 0 || data.is_null() {
            self.disable();
            bail!("QSV did not return a synchronous packet ({size})");
        }
        // Copy before the next native call reuses the AVPacket.
        let bytes = unsafe { std::slice::from_raw_parts(data, size as usize) };
        let mut vf = VideoFrame::new();
        let frames = EncodedVideoFrames {
            frames: vec![EncodedVideoFrame {
                data: hbb_common::bytes::Bytes::copy_from_slice(bytes),
                pts: ms,
                key: key != 0,
                ..Default::default()
            }]
            .into(),
            ..Default::default()
        };
        if self.hevc {
            vf.set_h265s(frames);
        } else {
            vf.set_h264s(frames);
        }
        Ok(vf)
    }

    fn yuvfmt(&self) -> EncodeYuvFormat {
        EncodeYuvFormat {
            pixfmt: Pixfmt::BGRA,
            w: self.cfg.width as _,
            h: self.cfg.height as _,
            stride: Vec::new(),
            u: 0,
            v: 0,
        }
    }
    fn set_quality(&mut self, ratio: f32) -> ResultType<()> {
        let rate = VRamEncoder::bitrate(
            self.cfg.feature.data_format,
            self.cfg.width,
            self.cfg.height,
            ratio,
        );
        if rate > 0 && rate != self.rate {
            self.rate = rate;
            unsafe { rr_qsv_rate(self.surface.handle, self.rate as _, self.fps as _) };
        }
        Ok(())
    }
    fn set_fps_hint(&mut self, fps: u32) -> bool {
        self.fps = fps.clamp(1, 120);
        unsafe { rr_qsv_rate(self.surface.handle, self.rate as _, self.fps as _) };
        true
    }
    fn bitrate(&self) -> u32 {
        self.rate
    }
    fn input_texture(&self) -> bool {
        true
    }
    fn support_changing_quality(&self) -> bool {
        true
    }
    fn latency_free(&self) -> bool {
        true
    }
    fn is_hardware(&self) -> bool {
        true
    }
    fn disable(&self) {
        self.surface.failed.set(true);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn failure_is_local_to_the_display_service() {
        let first = GenericService::new("direct-first".into(), false);
        let other = GenericService::new("direct-other".into(), false);
        fallback(&first, CodecFormat::H265);
        assert!(first.is_option_true(failure_key(CodecFormat::H265)));
        assert!(!first.is_option_true(failure_key(CodecFormat::H264)));
        assert!(!other.is_option_true(failure_key(CodecFormat::H265)));
    }

    #[test]
    fn high_rate_intel_native_or_downscaled() {
        let native = (2560, 1600);
        let size = (1728, 1080);
        assert!(eligible(0x8086, native, native, 120));
        assert!(eligible(0x8086, native, size, 120));
        assert!(eligible(0x8086, native, size, 60));
        assert!(!eligible(0x8086, native, size, 45));
        assert!(!eligible(0x10de, native, size, 120));
        for invalid in [(1727, 1080), (0, 0), (960, 600), (3000, 1080)] {
            assert!(!eligible(0x8086, native, invalid, 120));
        }
    }
}
