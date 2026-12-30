use super::*;
use scrap::Frame;

const LIMITS: &str = "独立测试版仅支持单人单屏桌面，请关闭录制并断开其他观看者。";

fn reject(sp: &GenericService, reason: &str) -> ResultType<()> {
    let mut misc = Misc::new();
    misc.set_close_reason(reason.to_string());
    let mut msg = Message::new();
    msg.set_misc(misc);
    let msg = Arc::new(msg);
    sp.send_shared(msg.clone());
    sp.snapshot(|new| {
        new.send_shared(msg.clone());
        Ok(())
    })?;
    bail!("single-media: {reason}")
}

pub(super) fn run(vs: VideoService) -> ResultType<()> {
    match stream(&vs, false) {
        Err(err) if err.to_string() == "RETRY_CPU" && vs.sp.ok() => {
            log::warn!("Hardware video unavailable, retrying with VP9");
            stream(&vs, true)
        }
        other => other,
    }
}

// Correct only timer overshoot. Never race to repay slow capture or idle time.
fn paced_period(spf: Duration, overshoot: Duration) -> Duration {
    spf - overshoot.min(spf / 8)
}

// Bound speculative GPU copies when the encoder is consistently slower than capture.
// Keep headroom for the latest frame and reset on idle, background or target changes.
#[derive(Default)]
struct CaptureBudget {
    samples: u8,
    average: Duration,
    target: Duration,
}

impl CaptureBudget {
    fn observe(&mut self, cost: Duration, target: Duration) {
        if self.target != target {
            *self = Self { target, ..Self::default() };
        }
        let cost = cost.min(target * 3);
        self.average = if self.samples == 0 { cost } else { (self.average * 7 + cost) / 8 };
        self.samples = self.samples.saturating_add(1);
    }

    fn period(&self, target: Duration) -> Duration {
        if target != self.target || self.samples < 8 || target > Duration::from_millis(17) {
            return target;
        }
        (self.average * 4 / 5).clamp(target, target * 2)
    }
}

fn stream(vs: &VideoService, force_cpu: bool) -> ResultType<()> {
    let idx = vs.idx;
    let sp = vs.sp.clone();
    let portable = crate::portable_service::client::running();
    let _guard = Raii::new(idx, sp.name());
    if !vs.source.is_monitor()
        || config::option2bool(
            "allow-auto-record-incoming",
            &Config::get_option("allow-auto-record-incoming"),
        )
    {
        return reject(&sp, LIMITS);
    }
    let mut c = match get_capturer(vs.source, idx, portable) {
        Ok(c) => c,
        Err(_) => return reject(&sp, "无法采集此桌面，请检查显示器和屏幕采集权限。"),
    };
    if !portable && !c.is_gdi() && (!scrap::codec::enable_directx_capture()
        || vs.dxgi_recovery_state.lock().unwrap().take_fallback_pending()) {
        c.set_gdi();
    }
    let native = (c.width, c.height);
    let size_for = |q: &VideoQoS| scrap::stream_size(native, q.stream_edge());
    let (single, size, mut quality, mut spf, fps) = {
        let mut q = VIDEO_QOS.lock().unwrap();
        (
            q.single_desktop_viewer(),
            size_for(&q),
            q.ratio(),
            q.spf(),
            q.highest_fps(),
        )
    };
    if !single {
        return reject(&sp, LIMITS);
    }
    let cfg = get_encoder_config(&c, size, sp.name(), quality, false, portable, vs.source);
    let format = Encoder::negotiated_codec();
    announce_privacy_mode_display(&sp, idx, &c)?;
    let hardware = !force_cpu
        && !portable
        && !c.is_gdi()
        && matches!(&cfg, EncoderCfg::VRAM(_))
        && matches!(format, CodecFormat::H264 | CodecFormat::H265);
    c.set_output_texture(hardware);
    let mut scaler = if hardware && native != size && c.device().vendor_id != 0x8086 {
        match unsafe { scrap::dxgi::scale::TextureScaler::new(c.device(), native, size) } {
            Ok(v) => Some(v),
            Err(_) => bail!("RETRY_CPU"),
        }
    } else {
        None
    };
    let worker = if hardware {
        let Some(w) =
            (unsafe { gpu::Worker::start(&cfg, format, native, fps.max(60), quality, &sp, idx) })
        else {
            bail!("RETRY_CPU")
        };
        Some(w)
    } else {
        None
    };
    let mut cpu = if worker.is_none() {
        if !Encoder::peer_accepts_vp9() {
            return reject(
                &sp,
                "没有共同的硬件编码，主控端也未启用 VP9 兼容解码。请更新主控端。",
            );
        }
        match Cpu::new(size, quality, idx) {
            Ok(v) => Some(v),
            Err(_) => return reject(&sp, "VP9 兼容编码初始化失败，请降低传输分辨率。"),
        }
    } else {
        None
    };
    let active = if hardware { format } else { CodecFormat::VP9 };
    let backend = if hardware { "gpu_vram" } else { "cpu_vp9" };
    {
        let mut q = VIDEO_QOS.lock().unwrap();
        let bitrate = match (&cfg, &cpu) {
            (_, Some(v)) => v.encoder.bitrate(),
            (EncoderCfg::VRAM(v), None) => {
                VRamEncoder::bitrate(v.feature.data_format, size.0, size.1, quality)
            }
            _ => unreachable!(),
        };
        q.store_bitrate(bitrate);
        q.set_support_changing_quality(&sp.name(), true);
    }
    sp.set_option_bool(OPTION_REFRESH, false);
    start_uac_elevation_check();
    let mut motion = motion::Motion::default();
    let mut pressure = (format == CodecFormat::H264).then(motion::DragPressure::default);
    let mut report = crate::video_timing::session::Sender::default();
    report.heading = format!("发送端，独立引擎 {active:?} {}x{}", size.0, size.1);
    crate::video_timing::metric(format_args!("encoder display={idx} codec={active:?} backend={backend} native={}x{} stream={}x{} engine={}",native.0,native.1,size.0,size.1,if !hardware {"single_vp9"} else if c.device().vendor_id == 0x8086 {"single_mfx"} else {"single_gpu"}));
    let start = Instant::now();
    let mut check = start;
    let mut second = start;
    let mut count = 0;
    let mut latest = None;
    let mut overshoot = Duration::ZERO;
    let mut idle_check = start;
    let mut last_period = spf;
    let mut budget = CaptureBudget::default();
    while sp.ok() {
        let screenshot = SCREENSHOTS.lock().unwrap().remove(&(vs.source, idx));
        if let Some(request) = screenshot {
            handle_screenshot(
                request,
                "独立显存引擎暂不支持远端截图，请使用旧版。".to_owned(),
                0,
                0,
                vec![],
            );
        }
        if let Some(worker) = &worker {
            if worker.check(&sp, format).is_err() {
                if sp.is_option_true(gpu::failure_key(format)) {
                    sp.set_option_bool(gpu::failure_key(format), false);
                    bail!("RETRY_CPU");
                }
                bail!("SWITCH");
            }
            if let Some(cost) = worker.collect(
                &mut count,
                Some(&mut report),
                &mut motion,
                &mut pressure,
                start,
                spf,
            ) {
                budget.observe(cost, spf);
            }
        }
        let tick = Instant::now();
        check_uac_switch(c.privacy_mode_id, c._capturer_privacy_mode_id)?;
        check_privacy_mode_changed(&sp, idx, &c)?;
        if crate::platform::windows::desktop_changed()
            || portable != crate::portable_service::client::running()
            || Encoder::negotiated_codec() != format
            || !VIDEO_QOS.lock().unwrap().single_desktop_viewer()
            || sp.is_option_true(OPTION_REFRESH)
        {
            try_broadcast_display_changed(&sp, idx, &c, true)?;
            bail!("SWITCH");
        }
        if check.elapsed() >= Duration::from_secs(1) {
            check = tick;
            try_broadcast_display_changed(&sp, idx, &c, false)?;
        }
        let background = check_qos(
            cpu.as_mut().map(|v| &mut v.encoder),
            &cfg,
            &mut quality,
            &mut spf,
            false,
            &mut count,
            &mut second,
            motion.busy(start.elapsed()),
            Some(if pressure.is_some() {
                lan_h264_ratio(size)
            } else {
                1.0
            }),
            true,
            |q| size_for(q) != size,
            &sp.name(),
        )?;
        if !hardware {
            spf = spf.max(Duration::from_millis(33));
        }
        report.tick(spf, hardware, background);
        let ms = start.elapsed().as_millis() as i64;
        let began = Instant::now();
        let can_retry_gdi = !portable && !c.is_gdi();
        let idle = latest.map_or(true, |t: Instant| t.elapsed() >= Duration::from_millis(80));
        if background || idle {
            budget = CaptureBudget::default();
        }
        // DXGI wakes on a new desktop image. Avoid a blind 4 ms sleep after idle.
        let wait_for_change = hardware && idle && !background;
        let timeout = if wait_for_change { Duration::from_millis(4) } else { Duration::ZERO };
        let mut acquired = began;
        let fresh = match c.frame(timeout) {
            Ok(frame) if frame.valid() => {
                if wait_for_change { acquired = Instant::now(); }
                report.wait += began.elapsed();
                report.captures += 1;
                if let Some(worker) = &worker {
                    let scaled;
                    let input = if let Some(gpu) = &mut scaler {
                        let Ok(output) = (unsafe { gpu.scale(&frame) }) else {
                            bail!("RETRY_CPU")
                        };
                        scaled = output;
                        &scaled
                    } else {
                        &frame
                    };
                    if !unsafe { worker.submit(input, ms + (acquired - began).as_millis() as i64, spf, quality, background, acquired) } {
                        bail!("RETRY_CPU");
                    }
                } else if let Some(soft) = &mut cpu {
                    soft.encode(&frame, (size != native).then_some(size), ms, began)?;
                }
                true
            }
            Ok(_) => false,
            Err(e) if e.kind() == WouldBlock => false,
            Err(e)
                if e.kind() == ConnectionReset
                    && vs
                        .dxgi_recovery_state
                        .lock()
                        .unwrap()
                        .next_attempt()
                        .is_some() =>
            {
                bail!("SWITCH")
            }
            Err(_) if can_retry_gdi => {
                vs.dxgi_recovery_state.lock().unwrap().fallback_pending = true;
                bail!("SWITCH")
            }
            Err(_) => return reject(&sp, "桌面采集失败，请检查屏幕权限或使用旧包。"),
        };
        let period = if fresh {
            if !portable && !c.is_gdi() {
                c.release_scaled_source()?;
            }
            if let Some(soft) = &mut cpu {
                soft.send(&sp, &mut report)?;
                count += 1;
            }
            latest = Some(Instant::now());
            budget.period(spf) + (acquired - began).min(timeout)
        } else {
            report.empty += 1;
            if latest.is_none() && start.elapsed() > Duration::from_secs(5) {
                if !portable && !c.is_gdi() {
                    vs.dxgi_recovery_state.lock().unwrap().fallback_pending = true;
                    bail!("SWITCH")
                }
                return reject(&sp, "未收到桌面帧，请检查显示器或使用旧包。");
            }
            // Empty DXGI polls can run at >1 kHz. Refinements are capped at
            // 30 Hz, so avoid waking the encoder for every empty poll.
            if let Some(w) = &worker {
                if background || tick >= idle_check {
                    w.idle(ms, spf, quality, background);
                    idle_check = tick + Duration::from_millis(8);
                }
            }
            if background {
                spf
            } else if wait_for_change {
                timeout
            } else if !hardware { Duration::from_millis(10) } else if latest.is_some_and(|t| t.elapsed() < Duration::from_millis(80)) {
                Duration::from_micros(700)
            } else {
                Duration::from_millis(4)
            }
        };
        let paced = fresh && hardware && !background && spf <= Duration::from_millis(17);
        let period = if paced && last_period == spf {
            paced_period(period, overshoot)
        } else {
            period
        };
        last_period = spf;
        overshoot = Duration::ZERO;
        while sp.ok() && tick.elapsed() < period {
            let wait = period.saturating_sub(tick.elapsed());
            std::thread::sleep(wait.min(Duration::from_millis(40)));
            if paced && !wait.is_zero() {
                overshoot = tick.elapsed().saturating_sub(period);
            }
            if !background || VIDEO_QOS.lock().unwrap().background_limits().is_none() {
                break;
            }
        }
    }
    Ok(())
}

struct Cpu {
    encoder: Encoder,
    pixels: Vec<u8>,
    yuv: Vec<u8>,
    scratch: Vec<u8>,
    display: usize,
    packet: Option<(VideoFrame, Duration)>,
    controller: VideoFrameController,
    runtime: tokio::runtime::Runtime,
}

impl Cpu {
    fn new(size: (usize, usize), quality: f32, display: usize) -> ResultType<Self> {
        let encoder = Encoder::new(
            EncoderCfg::VPX(VpxEncoderConfig {
                width: size.0 as _,
                height: size.1 as _,
                quality,
                codec: VpxVideoCodecId::VP9,
                keyframe_interval: None,
            }),
            false,
        )?;
        Ok(Self {
            encoder,
            pixels: vec![],
            yuv: vec![],
            scratch: vec![],
            display,
            packet: None,
            controller: VideoFrameController::new(display),
            runtime: tokio::runtime::Builder::new_current_thread()
                .enable_time()
                .build()?,
        })
    }

    fn encode(
        &mut self,
        frame: &Frame<'_>,
        scale: Option<(usize, usize)>,
        ms: i64,
        began: Instant,
    ) -> ResultType<()> {
        let scaled;
        let frame = if let Some(size) = scale {
            scaled = frame.downsample(size, &mut self.pixels)?;
            &scaled
        } else {
            frame
        };
        let input = frame.to(self.encoder.yuvfmt(), &mut self.yuv, &mut self.scratch)?;
        let started = Instant::now();
        let mut vf = self.encoder.encode_to_message(input, ms)?;
        vf.display = self.display as _;
        vf.sender_pipeline_us = began.elapsed().as_micros().min(u32::MAX as u128) as _;
        self.packet = Some((vf, started.elapsed()));
        Ok(())
    }

    fn send(
        &mut self,
        sp: &GenericService,
        report: &mut crate::video_timing::session::Sender,
    ) -> ResultType<()> {
        sp.snapshot(|subs| {
            if subs.has_subscribes() {
                bail!("SWITCH");
            }
            Ok(())
        })?;
        let (vf, cost) = self
            .packet
            .take()
            .ok_or_else(|| anyhow!("missing VP9 packet"))?;
        report.encoded(1, cost, cost);
        let mut msg = Message::new();
        msg.set_video_frame(vf);
        self.controller.reset();
        let start = Instant::now();
        self.controller.set_send(start, sp.send_video_frame(msg));
        let mut fetched = HashSet::new();
        while sp.ok()
            && !self.controller.send_conn_ids.is_subset(&fetched)
            && start.elapsed() < Duration::from_secs(3)
        {
            self.runtime
                .block_on(self.controller.try_wait_next(&mut fetched, 30));
        }
        DISPLAY_CONN_IDS.lock().unwrap().remove(&self.display);
        report.feedback = report.feedback.max(start.elapsed());
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pacing_corrects_drift_without_catchup_bursts() {
        let us = Duration::from_micros;
        assert_eq!(paced_period(us(8333), us(0)), us(8333));
        assert_eq!(paced_period(us(8333), us(350)), us(7983));
        assert_eq!(paced_period(us(8000), us(90000)), us(7000));
    }

    #[test]
    fn capture_budget_ignores_spikes_and_recovers() {
        let ms = Duration::from_millis;
        let mut b = CaptureBudget::default();
        for _ in 0..10 { b.observe(ms(6), ms(8)); }
        b.observe(ms(90), ms(8));
        assert_eq!(b.period(ms(8)), ms(8));
        for _ in 0..30 { b.observe(ms(18), ms(8)); }
        assert!((ms(13)..=ms(16)).contains(&b.period(ms(8))));
        assert_eq!(b.period(ms(10)), ms(10));
        for _ in 0..20 { b.observe(ms(6), ms(8)); }
        assert_eq!(b.period(ms(8)), ms(8));
    }

    #[test]
    fn unsupported_session_notifies_new_and_active_viewers() {
        let sp = GenericService::new("solo-unavailable".into(), true);
        let (tx, mut rx) = unbounded_channel();
        sp.on_subscribe(ConnInner::new(17, Some(tx), None));
        for _ in 0..2 {
            assert!(reject(&sp, LIMITS).is_err());
            let (_, msg) = rx.try_recv().unwrap();
            assert_eq!(msg.misc().close_reason(), LIMITS);
            assert!(rx.try_recv().is_err());
        }
    }

    #[test]
    fn compatibility_round_trip() {
        use scrap::vpxcodec::{VpxDecoder, VpxDecoderConfig};
        let mut cpu = Cpu::new((320, 180), 0.5, 0).unwrap();
        let mut decoder = VpxDecoder::new(VpxDecoderConfig {
            codec: VpxVideoCodecId::VP9,
        })
        .unwrap();
        for i in 0..4 {
            let pixels = vec![40 + i * 40; 640 * 360 * 4];
            let frame = Frame::PixelBuffer(scrap::PixelBuffer::new(
                &pixels,
                scrap::Pixfmt::BGRA,
                640,
                360,
            ));
            cpu.encode(&frame, Some((320, 180)), i as i64 * 33, Instant::now())
                .unwrap();
            let (vf, _) = cpu.packet.take().unwrap();
            assert!(vf.sender_pipeline_us > 0);
            let Some(video_frame::Union::Vp9s(p)) = vf.union else {
                panic!()
            };
            assert!(decoder.decode(&p.frames[0].data).unwrap().next().is_some());
        }
    }

    #[test]
    fn memory_render_without_texture_and_failed_codec_exclusion() {
        use scrap::codec::Decoder;
        let info = Decoder::supported_decodings(None, false, None, &vec![]);
        assert_eq!((info.ability_vp8, info.ability_vp9, info.ability_av1), (0, 1, 0));
        assert!(info.ability_h264 > 0 || info.ability_h265 > 0);
        for format in [CodecFormat::H264, CodecFormat::H265] {
            let decoder = Decoder::new(format, None);
            assert!(decoder.valid());
            assert!(matches!(decoder.diagnostic_backend(), "gpu_ram" | "cpu"));
        }
        let blocked = vec![CodecFormat::H264, CodecFormat::H265];
        let info = Decoder::supported_decodings(None, false, None, &blocked);
        assert_eq!((info.ability_h264, info.ability_h265, info.ability_vp9), (0, 0, 1));
        assert!(Decoder::new(CodecFormat::VP9, None).valid());
        for format in [CodecFormat::VP8, CodecFormat::AV1] {
            assert!(!Decoder::new(format, None).valid());
        }
    }
}
