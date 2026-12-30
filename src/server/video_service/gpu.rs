//! Only unencoded inputs may be replaced. The worker sends each encoded
//! packet in order through the existing connection, including the last one
//! before an idle desktop. Transport feedback never blocks DXGI acquisition.
use super::parallel::LatestFrameSlot;
use super::*;
use scrap::{codec::EncoderApi, AdapterDevice, Frame};
use std::{
    ffi::c_void,
    thread::{Builder, JoinHandle},
};

extern "C" {
    #[cfg(feature = "perf-diagnostics")]
    fn rr_media_active(pool: *mut c_void) -> i32;
    fn rr_gpu_pool_open(device: *mut c_void, width: u32, height: u32) -> *mut c_void;
    fn rr_gpu_pool_device(pool: *mut c_void) -> *mut c_void;
    fn rr_gpu_pool_copy(pool: *mut c_void, source: *mut c_void) -> i32;
    fn rr_gpu_pool_texture(pool: *mut c_void, slot: i32) -> *mut c_void;
    fn rr_gpu_pool_release(pool: *mut c_void, slot: i32);
    fn rr_gpu_pool_close(pool: *mut c_void);
}

struct Pool(*mut c_void);
// SAFETY: native code rejects single-thread devices, verifies D3D multithread
// protection and synchronizes leases. The pool owns all COM references
// (device and textures), and Arc keeps it alive until the last lease drops.
unsafe impl Send for Pool {}
unsafe impl Sync for Pool {}
impl Drop for Pool {
    fn drop(&mut self) {
        unsafe { rr_gpu_pool_close(self.0) }
    }
}

struct Lease(Arc<Pool>, i32);
impl Drop for Lease {
    fn drop(&mut self) {
        unsafe { rr_gpu_pool_release(self.0 .0, self.1) }
    }
}
impl Pool {
    unsafe fn copy(self: &Arc<Self>, frame: &Frame<'_>) -> Option<Lease> {
        let Frame::Texture((input, 0)) = frame else {
            return None;
        };
        let slot = rr_gpu_pool_copy(self.0, *input);
        (slot >= 0).then(|| Lease(self.clone(), slot))
    }
}

pub(super) fn failure_key(format: CodecFormat) -> &'static str {
    if format == CodecFormat::H265 {
        "gpu-thread-hevc-failed"
    } else {
        "gpu-thread-avc-failed"
    }
}

struct Job {
    input: Option<Lease>,
    ms: i64,
    period: Duration,
    quality: f32,
    background: bool,
    submitted: Instant,
    prepare: Duration,
}

struct Engine {
    encoder: Encoder,
    direct: Option<std::rc::Rc<qsv::Surface>>,
    quality: f32,
    fps: u32,
}

impl Engine {
    // The caller holds the multithread-protected pool throughout this session.
    unsafe fn new(
        cfg: &EncoderCfg,
        native: (usize, usize),
        format: CodecFormat,
        pool: &Pool,
    ) -> Option<Self> {
        let EncoderCfg::VRAM(v) = cfg else {
            return None;
        };
        let fps = v.initial_fps;
        let quality = v.quality;
        let (encoder, direct) = if v.device.vendor_id == 0x8086 {
            let rate = VRamEncoder::bitrate(v.feature.data_format, v.width, v.height, quality);
            let (encoder, surface) = qsv::open_worker(cfg, format, native, fps, rate, pool.0)?;
            (encoder, Some(surface))
        } else {
            let codec = VRamEncoder::new(cfg.clone(), false).ok()?;
            (
                Encoder {
                    codec: Box::new(codec),
                },
                None,
            )
        };
        Some(Self {
            encoder,
            direct,
            quality,
            fps,
        })
    }

    fn configure(&mut self, quality: f32, period: Duration) -> ResultType<()> {
        // Background capture can run at 1 Hz. QSV rejects rate-control
        // resets at that nominal rate (EINVAL). Pacing still uses period.
        let fps = (1.0 / period.as_secs_f64()).round().clamp(30., 120.) as u32;
        if fps != self.fps {
            if !self.encoder.set_fps_hint(fps) {
                log::trace!("GPU encoder does not support dynamic FPS hints");
            }
            self.fps = fps;
        }
        if quality != self.quality {
            self.encoder.set_quality(quality)?;
            self.quality = quality;
        }
        Ok(())
    }

    fn encode(&mut self, lease: &Lease, ms: i64) -> ResultType<(VideoFrame, Duration)> {
        #[cfg(feature = "perf-diagnostics")]
        let start = Instant::now();
        let texture = unsafe { rr_gpu_pool_texture(lease.0 .0, lease.1) };
        if let Some(surface) = &self.direct {
            // No borrowed DXGI resource reaches this worker.
            unsafe { surface.prepare_pool(lease.0 .0, lease.1) }
                .ok_or_else(|| anyhow!("GPU blit failed"))?;
        }
        #[cfg(feature = "perf-diagnostics")]
        let prepare = start.elapsed();
        #[cfg(not(feature = "perf-diagnostics"))]
        let prepare = Duration::ZERO;
        let frame = self.encoder.encode_to_message(EncodeInput::Texture((texture, 0)), ms)?;
        Ok((frame, prepare))
    }
}

#[derive(Default)]
struct Output {
    #[cfg(feature = "perf-diagnostics")]
    qsv: Option<(Duration, u64, u64, i32)>,
    count: usize,
    feedback: Duration,
    queue: Duration,
    total: Duration,
    peak: Duration,
    latest: Option<(Instant, Duration, Duration, Option<i32>)>,
}

pub(super) struct Worker {
    pool: Arc<Pool>,
    queue: Arc<LatestFrameSlot<Job>>,
    output: Arc<Mutex<Output>>,
    thread: Option<JoinHandle<()>>,
    scaled_input: bool,
}

impl Worker {
    // SAFETY: v.device must be the current capture device.
    pub(super) unsafe fn start(
        cfg: &EncoderCfg,
        format: CodecFormat,
        native: (usize, usize),
        fps: u32,
        quality: f32,
        sp: &GenericService,
        display: usize,
    ) -> Option<Self> {
        let EncoderCfg::VRAM(v) = cfg else {
            return None;
        };
        if fps < 60
            || v.keyframe_interval.is_some()
            || v.codec_format() != format
            || !matches!(format, CodecFormat::H264 | CodecFormat::H265)
        {
            return None;
        }
        let (width, height) = (v.width, v.height);
        let AdapterDevice {
            device,
            vendor_id,
            luid,
        } = v.device;
        // QSV scales in its own video processor. Other vendors must receive
        // the already scaled image, never a native-size texture by mistake.
        let scaled_input = vendor_id != 0x8086 && native != (width, height);
        let (w, h) = if scaled_input {
            (width, height)
        } else {
            native
        };
        let raw = rr_gpu_pool_open(device, w as _, h as _);
        if raw.is_null() {
            return None;
        }
        let pool = Arc::new(Pool(raw));
        let queue = Arc::new(LatestFrameSlot::new());
        let output = Arc::new(Mutex::new(Output::default()));
        let (owner, jobs, stats) = (pool.clone(), queue.clone(), output.clone());
        let feature = v.feature.clone();
        let sp = sp.clone();
        let (ready, started) = std::sync::mpsc::sync_channel(1);
        let thread = Builder::new()
            .name("rustreach-gpu-encode".into())
            .spawn(move || {
                let cfg = EncoderCfg::VRAM(VRamEncoderConfig {
                    initial_fps: fps.min(120),
                    quality,
                    width,
                    height,
                    feature,
                    keyframe_interval: None,
                    device: AdapterDevice {
                        device: rr_gpu_pool_device(owner.0),
                        vendor_id,
                        luid,
                    },
                });
                let Some(engine) = Engine::new(&cfg, native, format, &owner) else {
                    return;
                };
                let Ok(runtime) = tokio::runtime::Builder::new_current_thread()
                    .enable_time()
                    .build()
                else {
                    return;
                };
                if ready.send(()).is_err() {
                    return;
                }
                let result = consume(engine, &cfg, &sp, display, &jobs, &stats, runtime);
                if let Err(err) = result {
                    if err.to_string() != "SWITCH" {
                        log::warn!("GPU worker stopped: {err}");
                        #[cfg(test)]
                        eprintln!("GPU worker stopped: {err:?}");
                        crate::video_timing::metric(format_args!("pacing gpu_thread=failed"));
                        sp.set_option_bool(failure_key(format), true);
                    }
                }
                jobs.close();
            })
            .ok()?;
        let worker = Self {
            pool,
            queue,
            output,
            thread: Some(thread),
            scaled_input,
        };
        started.recv().ok()?;
        Some(worker)
    }

    pub(super) fn scaled_input(&self) -> bool {
        self.scaled_input
    }

    pub(super) fn check(&self, sp: &GenericService, format: CodecFormat) -> ResultType<()> {
        if self.thread.as_ref().is_some_and(|t| t.is_finished()) && !self.queue.closed() {
            sp.set_option_bool(failure_key(format), true);
            bail!("SWITCH");
        }
        if self.queue.closed() {
            bail!("SWITCH");
        }
        Ok(())
    }

    pub(super) fn collect(
        &self,
        count: &mut usize,
        #[cfg(feature = "perf-diagnostics")]
        report: Option<&mut crate::video_timing::session::Sender>,
        motion: &mut motion::Motion,
        pressure: &mut Option<motion::DragPressure>,
        start: Instant,
        period: Duration,
    ) -> Option<Duration> {
        let stats = std::mem::take(&mut *self.output.lock().unwrap());
        *count += stats.count;
        #[cfg(feature = "perf-diagnostics")]
        if let Some(report) = report {
            report.encoded(stats.count, stats.total, stats.peak);
            if let Some((prepare, submit, packet, mode)) = stats.qsv {
                report.qsv_cost(stats.count, prepare, submit, packet, mode);
            }
            report.feedback = report.feedback.max(stats.feedback);
            report.queue = report.queue.max(stats.queue);
        }
        if let Some((emitted, cost, prepare, peer)) = stats.latest {
            let elapsed = emitted.duration_since(start);
            if let Some(p) = pressure {
                p.observe(peer, elapsed, cost, prepare, period);
            }
            if let Some(median) = motion.frame(elapsed, cost, period) {
                crate::video_timing::metric(format_args!(
                    "motion gpu_thread=1 median_us={median} gap_us={} target_us={}",
                    motion.mean_gap_us(),
                    period.as_micros()
                ));
            }
            return Some(cost);
        }
        None
    }

    // SAFETY: the source belongs to this capture device and remains live until return.
    pub(super) unsafe fn submit(
        &self,
        frame: &Frame<'_>,
        ms: i64,
        period: Duration,
        quality: f32,
        background: bool,
        began: Instant,
    ) -> bool {
        let Some(input) = self.pool.copy(frame) else {
            return false;
        };
        self.queue.submit(Job {
            input: Some(input),
            ms,
            period,
            quality,
            background,
            submitted: Instant::now(),
            prepare: began.elapsed(),
        })
    }

    pub(super) fn idle(&self, ms: i64, period: Duration, quality: f32, background: bool) {
        self.queue.submit_idle(Job {
            input: None,
            ms,
            period,
            quality,
            background,
            submitted: Instant::now(),
            prepare: Duration::ZERO,
        });
    }
}

impl Drop for Worker {
    fn drop(&mut self) {
        self.queue.close();
        if let Some(thread) = self.thread.take() {
            if thread.join().is_err() {
                log::warn!("GPU worker panicked");
            }
        }
    }
}

fn consume(
    mut engine: Engine,
    cfg: &EncoderCfg,
    sp: &GenericService,
    display: usize,
    jobs: &LatestFrameSlot<Job>,
    stats: &Mutex<Output>,
    runtime: tokio::runtime::Runtime,
) -> ResultType<()> {
    let EncoderCfg::VRAM(v) = cfg else {
        bail!("Expected VRAM encoder");
    };
    let format = v.codec_format();
    let recorder = Arc::new(Mutex::new(None));
    let mut refresh = static_refresh::StaticRefresh::new(
        VideoSource::Monitor,
        format,
        cfg,
        sp,
        &recorder,
        display,
        v.width,
        v.height,
    );
    let mut controller = VideoFrameController::new(display);
    let mut fetched = HashSet::new();
    use crate::video_timing::{self as timing, Samples};
    let mut codec = Samples::new("encode_only");
    let mut gap = Samples::new("fresh_frame_gap");
    let mut feedback = Samples::new("fetch_wait");
    let mut queue = Samples::new("gpu_queue");
    let mut prepare = Samples::new("prepare");
    let mut last = None;
    let mut background = false;
    while let Some(job) = jobs.take() {
        if jobs.closed() || !sp.ok() {
            break;
        }
        if background && !job.background {
            refresh.resume_foreground();
        }
        background = job.background;
        engine.configure(job.quality, job.period)?;
        controller.reset();
        let began = Instant::now();
        if let Some(input) = job.input {
            let raw = unsafe { rr_gpu_pool_texture(input.0 .0, input.1) };
            refresh.on_frame(&EncodeInput::Texture((raw, 0)));
            #[cfg(feature = "perf-diagnostics")]
            let experimental = last.is_none() && unsafe { rr_media_active(input.0 .0) != 0 };
            let (mut vf, _conversion) = engine.encode(&input, job.ms)?;
            let cost = began.elapsed();
            drop(input);
            if jobs.closed() || !sp.ok() {
                break;
            }
            if last.is_none() {
                let frames = match &vf.union {
                    Some(video_frame::Union::H264s(f)) if format == CodecFormat::H264 => f,
                    Some(video_frame::Union::H265s(f)) if format == CodecFormat::H265 => f,
                    _ => bail!("Unexpected GPU codec"),
                };
                if !frames.frames.first().is_some_and(|f| f.key) {
                    bail!("Missing initial GPU keyframe");
                }
                if let Some(surface) = &engine.direct {
                    #[cfg(feature = "perf-diagnostics")]
                    if experimental {
                        timing::metric(format_args!(
                            "pacing media_output=nv12 codec={format:?} input_copy={}",
                            (surface.mode() >> 1) & 1
                        ));
                    }
                    #[cfg(all(feature = "perf-diagnostics", not(feature = "single-media")))]
                    if !experimental && std::env::var("RUSTREACH_MEDIA_ENGINE").as_deref()
                        == Ok("experimental")
                    {
                        timing::metric(format_args!("pacing media_output=legacy codec={format:?}"));
                    }
                    timing::metric(format_args!(
                        "pacing scale_path=qsv_direct mode={} codec={format:?} gpu_thread=1",
                        surface.mode()
                    ));
                } else {
                    timing::metric(format_args!(
                        "pacing scale_path=vram codec={format:?} gpu_thread=1"
                    ));
                }
            }
            sp.snapshot(|sps| {
                if sps.has_subscribes() {
                    bail!("SWITCH");
                }
                Ok(())
            })?;
            vf.display = display as _;
            #[cfg(feature = "single-media")]
            { vf.sender_pipeline_us = (job.prepare + job.submitted.elapsed()).as_micros().min(u32::MAX as u128) as u32; }
            let mut msg = Message::new();
            msg.set_video_frame(vf);
            let now = Instant::now();
            let ids = sp.send_video_frame(msg);
            if ids.is_empty() {
                break;
            }
            if timing::enabled() {
                queue.record(began.duration_since(job.submitted));
                prepare.record(job.prepare);
                codec.record(cost);
                if let Some(prev) = last {
                    gap.record(now.duration_since(prev));
                }
            }
            last = Some(now);
            let peer = if ids.len() == 1 {
                ids.iter().next().copied()
            } else {
                None
            };
            {
                let mut out = stats.lock().unwrap();
                out.count += 1;
                out.queue = out.queue.max(began.duration_since(job.submitted));
                out.total += cost;
                #[cfg(feature = "perf-diagnostics")]
                if let Some(surface) = &engine.direct {
                    let (submit, packet) = surface.cost();
                    let q = out.qsv.get_or_insert((Duration::ZERO, 0, 0, surface.mode()));
                    q.0 += _conversion + surface.capture_blit();
                    q.1 += submit;
                    q.2 += packet;
                }
                out.peak = out.peak.max(cost);
                out.latest = Some((now, cost, job.prepare, peer));
            }
            refresh.on_encoded(true);
            controller.set_send(now, ids);
        } else {
            refresh.try_encode(
                &[],
                job.period,
                job.quality,
                began,
                job.ms,
                &mut engine.encoder,
                &mut controller,
            )?;
            if engine.direct.as_ref().is_some_and(|s| s.failed()) {
                bail!("GPU repeat failed");
            }
        }
        if controller.send_conn_ids.is_empty() {
            continue;
        }
        let wait = Instant::now();
        fetched.clear();
        while !jobs.closed() && sp.ok() && wait.elapsed() < Duration::from_secs(3) {
            runtime.block_on(controller.try_wait_next(&mut fetched, 30));
            if controller.send_conn_ids.is_subset(&fetched) {
                break;
            }
        }
        DISPLAY_CONN_IDS.lock().unwrap().remove(&display);
        let waited = wait.elapsed();
        {
            let mut out = stats.lock().unwrap();
            out.feedback = out.feedback.max(waited);
        }
        if timing::enabled() {
            feedback.record(waited);
        }
    }
    Ok(())
}

#[cfg(test)]
#[path = "gpu_tests.rs"]
mod tests;
