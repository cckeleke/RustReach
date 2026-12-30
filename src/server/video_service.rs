// 24FPS (actually 23.976FPS) is what video professionals ages ago determined to be the
// slowest playback rate that still looks smooth enough to feel real.
// Our eyes can see a slight difference and even though 30FPS actually shows
// more information and is more realistic.
// 60FPS is commonly used in game, teamviewer 12 support this for video editing user.

// how to capture with mouse cursor:
// https://docs.microsoft.com/zh-cn/windows/win32/direct3ddxgi/desktop-dup-api?redirectedfrom=MSDN

// RECORD: The following Project has implemented audio capture, hardware codec and mouse cursor drawn.
// https://github.com/PHZ76/DesktopSharing

// dxgi memory leak issue
// https://stackoverflow.com/questions/47801238/memory-leak-in-creating-direct2d-device
// but per my test, it is more related to AcquireNextFrame,
// https://forums.developer.nvidia.com/t/dxgi-outputduplication-memory-leak-when-using-nv-but-not-amd-drivers/108582

// to-do:
// https://slhck.info/video/2017/03/01/rate-control.html

use super::{display_service::check_display_changed, service::ServiceTmpl, video_qos::VideoQoS, *};
#[cfg(target_os = "linux")]
use crate::common::SimpleCallOnReturn;
#[cfg(target_os = "linux")]
use crate::platform::linux::is_x11;
use crate::privacy_mode::{get_privacy_mode_conn_id, INVALID_PRIVACY_MODE_CONN_ID};
#[cfg(windows)]
use crate::{
    platform::windows::is_process_consent_running,
    privacy_mode::{is_current_privacy_mode_impl, PRIVACY_MODE_IMPL_WIN_MAG},
    ui_interface::is_installed,
};
use hbb_common::{
    anyhow::anyhow,
    config,
    tokio::sync::{
        mpsc::{unbounded_channel, UnboundedReceiver, UnboundedSender},
        Mutex as TokioMutex,
    },
};
#[cfg(feature = "hwcodec")]
use scrap::hwcodec::{HwRamEncoder, HwRamEncoderConfig};
#[cfg(feature = "vram")]
use scrap::vram::{VRamEncoder, VRamEncoderConfig};
#[cfg(not(windows))]
use scrap::Capturer;
use scrap::{
    aom::AomEncoderConfig,
    codec::{Encoder, EncoderCfg},
    record::{Recorder, RecorderContext},
    vpxcodec::{VpxEncoderConfig, VpxVideoCodecId},
    CodecFormat, Display, EncodeInput, TraitCapturer, TraitPixelBuffer,
};
#[cfg(windows)]
use std::io::ErrorKind::ConnectionReset;
#[cfg(windows)]
use std::sync::Once;
use std::{
    collections::HashSet,
    io::ErrorKind::WouldBlock,
    ops::{Deref, DerefMut},
    time::{self, Duration, Instant},
};

pub const OPTION_REFRESH: &'static str = "refresh";

#[cfg(all(windows, feature = "vram"))]
mod gpu;
#[cfg(all(windows, feature = "vram"))]
pub(super) mod motion;
#[cfg(all(windows, feature = "vram"))]
mod pacing;
#[cfg(all(windows, feature = "vram"))]
mod parallel;
#[cfg(all(windows, feature = "vram"))]
mod qsv;
mod static_refresh;

#[cfg(windows)]
const DXGI_RECOVERY_LIMIT: usize = 3;
#[cfg(windows)]
const DXGI_RECOVERY_WINDOW: Duration = Duration::from_secs(10);
#[cfg(windows)]
const DXGI_RECOVERY_FRAME_GRACE: Duration = Duration::from_secs(2);

#[cfg(windows)]
struct DxgiRecoveryState {
    attempts: usize,
    window_started: Option<Instant>,
    restart_pending: bool,
    fallback_pending: bool,
}

#[cfg(windows)]
impl DxgiRecoveryState {
    fn new() -> Self {
        Self {
            attempts: 0,
            window_started: None,
            restart_pending: false,
            fallback_pending: false,
        }
    }

    fn next_attempt(&mut self) -> Option<usize> {
        if self
            .window_started
            .map(|started| started.elapsed() > DXGI_RECOVERY_WINDOW)
            .unwrap_or(true)
        {
            self.attempts = 0;
            self.window_started = Some(Instant::now());
        }
        if self.attempts >= DXGI_RECOVERY_LIMIT {
            self.fallback_pending = true;
            return None;
        }
        self.attempts += 1;
        self.restart_pending = true;
        Some(self.attempts)
    }

    fn take_restart_pending(&mut self) -> bool {
        std::mem::take(&mut self.restart_pending)
    }

    fn take_fallback_pending(&mut self) -> bool {
        std::mem::take(&mut self.fallback_pending)
    }
}

type FrameFetchedNotifierSender = UnboundedSender<(i32, Option<Instant>)>;
type FrameFetchedNotifierReceiver = Arc<TokioMutex<UnboundedReceiver<(i32, Option<Instant>)>>>;

lazy_static::lazy_static! {
    static ref FRAME_FETCHED_NOTIFIERS: Mutex<HashMap<usize, (FrameFetchedNotifierSender, FrameFetchedNotifierReceiver)>> = Mutex::new(HashMap::default());

    // display_idx -> set of conn id.
    // Used to record which connections need to be notified when
    // 1. A new frame is received from a web client.
    //   Because web client does not send the display index in message `VideoReceived`.
    // 2. The client is closing.
    static ref DISPLAY_CONN_IDS: Arc<Mutex<HashMap<usize, HashSet<i32>>>> = Default::default();
    pub static ref VIDEO_QOS: Arc<Mutex<VideoQoS>> = Default::default();
    pub static ref IS_UAC_RUNNING: Arc<Mutex<bool>> = Default::default();
    pub static ref IS_FOREGROUND_WINDOW_ELEVATED: Arc<Mutex<bool>> = Default::default();
    static ref SCREENSHOTS: Mutex<HashMap<(VideoSource, usize), Screenshot>> = Default::default();
}

struct Screenshot {
    sid: String,
    tx: Sender,
    restore_vram: bool,
}

#[inline]
pub fn notify_video_frame_fetched(display_idx: usize, conn_id: i32, frame_tm: Option<Instant>) {
    if let Some(notifier) = FRAME_FETCHED_NOTIFIERS.lock().unwrap().get(&display_idx) {
        notifier.0.send((conn_id, frame_tm)).ok();
    }
}

#[inline]
pub fn notify_video_frame_fetched_by_conn_id(conn_id: i32, frame_tm: Option<Instant>) {
    let vec_display_idx: Vec<usize> = {
        let display_conn_ids = DISPLAY_CONN_IDS.lock().unwrap();
        display_conn_ids
            .iter()
            .filter_map(|(display_idx, conn_ids)| {
                if conn_ids.contains(&conn_id) {
                    Some(*display_idx)
                } else {
                    None
                }
            })
            .collect()
    };
    let notifiers = FRAME_FETCHED_NOTIFIERS.lock().unwrap();
    for display_idx in vec_display_idx {
        if let Some(notifier) = notifiers.get(&display_idx) {
            notifier.0.send((conn_id, frame_tm)).ok();
        }
    }
}

struct VideoFrameController {
    display_idx: usize,
    cur: Instant,
    send_conn_ids: HashSet<i32>,
}

impl VideoFrameController {
    fn new(display_idx: usize) -> Self {
        Self {
            display_idx,
            cur: Instant::now(),
            send_conn_ids: HashSet::new(),
        }
    }

    fn reset(&mut self) {
        self.send_conn_ids.clear();
    }

    fn set_send(&mut self, tm: Instant, conn_ids: HashSet<i32>) {
        if !conn_ids.is_empty() {
            self.cur = tm;
            self.send_conn_ids = conn_ids;
            DISPLAY_CONN_IDS
                .lock()
                .unwrap()
                .insert(self.display_idx, self.send_conn_ids.clone());
        }
    }

    async fn try_wait_next(&mut self, fetched_conn_ids: &mut HashSet<i32>, timeout_millis: u64) {
        if self.send_conn_ids.is_empty() {
            return;
        }

        let timeout_dur = Duration::from_millis(timeout_millis as u64);
        let receiver = {
            match FRAME_FETCHED_NOTIFIERS
                .lock()
                .unwrap()
                .get(&self.display_idx)
            {
                Some(notifier) => notifier.1.clone(),
                None => {
                    return;
                }
            }
        };
        let mut receiver_guard = receiver.lock().await;
        // A local consumer can acknowledge before the encoder starts waiting.
        // Use that same FIFO notification without arming a timer for a ready item.
        #[cfg(windows)]
        if let Ok((id, _)) = receiver_guard.try_recv() {
            fetched_conn_ids.insert(id);
            return;
        }
        match tokio::time::timeout(timeout_dur, receiver_guard.recv()).await {
            Err(_) => {
                // break if timeout
                // log::error!("blocking wait frame receiving timeout {}", timeout_millis);
            }
            Ok(Some((id, instant))) => {
                if let Some(tm) = instant {
                    log::trace!("Channel recv latency: {}", tm.elapsed().as_secs_f32());
                }
                fetched_conn_ids.insert(id);
            }
            Ok(None) => {
                // this branch would never be reached
            }
        }
        while !receiver_guard.is_empty() {
            if let Some((id, instant)) = receiver_guard.recv().await {
                if let Some(tm) = instant {
                    log::trace!("Channel recv latency: {}", tm.elapsed().as_secs_f32());
                }
                fetched_conn_ids.insert(id);
            }
        }
    }
}

#[derive(Clone, Copy, Debug, Hash, PartialEq, Eq)]
pub enum VideoSource {
    Monitor,
    Camera,
}

impl VideoSource {
    pub fn service_name_prefix(&self) -> &'static str {
        match self {
            VideoSource::Monitor => "monitor",
            VideoSource::Camera => "camera",
        }
    }

    pub fn is_monitor(&self) -> bool {
        matches!(self, VideoSource::Monitor)
    }

    pub fn is_camera(&self) -> bool {
        matches!(self, VideoSource::Camera)
    }
}

#[derive(Clone)]
pub struct VideoService {
    sp: GenericService,
    idx: usize,
    source: VideoSource,
    #[cfg(windows)]
    dxgi_recovery_state: Arc<Mutex<DxgiRecoveryState>>,
}

impl Deref for VideoService {
    type Target = ServiceTmpl<ConnInner>;

    fn deref(&self) -> &Self::Target {
        &self.sp
    }
}

impl DerefMut for VideoService {
    fn deref_mut(&mut self) -> &mut Self::Target {
        &mut self.sp
    }
}

pub fn get_service_name(source: VideoSource, idx: usize) -> String {
    format!("{}{}", source.service_name_prefix(), idx)
}

pub fn new(source: VideoSource, idx: usize) -> GenericService {
    let _ = FRAME_FETCHED_NOTIFIERS
        .lock()
        .unwrap()
        .entry(idx)
        .or_insert_with(|| {
            let (tx, rx) = unbounded_channel();
            (tx, Arc::new(TokioMutex::new(rx)))
        });
    let vs = VideoService {
        sp: GenericService::new(get_service_name(source, idx), true),
        idx,
        source,
        #[cfg(windows)]
        dxgi_recovery_state: Arc::new(Mutex::new(DxgiRecoveryState::new())),
    };
    GenericService::run(&vs, run);
    vs.sp
}

// Capturer object is expensive, avoiding to create it frequently.
fn create_capturer(
    privacy_mode_id: i32,
    display: Display,
    _current: usize,
    _portable_service_running: bool,
) -> ResultType<Box<dyn TraitCapturer>> {
    #[cfg(not(windows))]
    let c: Option<Box<dyn TraitCapturer>> = None;
    #[cfg(windows)]
    let mut c: Option<Box<dyn TraitCapturer>> = None;
    if privacy_mode_id > 0 {
        #[cfg(windows)]
        {
            // Windows Mode 1 can cover every local monitor with overlay windows,
            // but the legacy magnifier capture backend is still single-monitor
            // constrained. Keep display-switch gating aligned with that backend
            // limit, not just the overlay coverage.
            if let Some(c1) = crate::privacy_mode::win_mag::create_capturer(
                privacy_mode_id,
                display.origin(),
                display.width(),
                display.height(),
            )? {
                c = Some(Box::new(c1));
            }
        }
    }

    match c {
        Some(c1) => return Ok(c1),
        None => {
            #[cfg(windows)]
            {
                log::debug!("Create capturer dxgi|gdi");
                return crate::portable_service::client::create_capturer(
                    _current,
                    display,
                    _portable_service_running,
                );
            }
            #[cfg(not(windows))]
            {
                log::debug!("Create capturer from scrap");
                return Ok(Box::new(
                    Capturer::new(display).with_context(|| "Failed to create capturer")?,
                ));
            }
        }
    };
}

// This function works on privacy mode. Windows only for now.
pub fn test_create_capturer(
    privacy_mode_id: i32,
    display_idx: usize,
    timeout_millis: u64,
) -> String {
    let test_begin = Instant::now();
    loop {
        let err = match Display::all() {
            Ok(mut displays) => {
                if displays.len() <= display_idx {
                    anyhow!(
                        "Failed to get display {}, the displays' count is {}",
                        display_idx,
                        displays.len()
                    )
                } else {
                    let display = displays.remove(display_idx);
                    match create_capturer(privacy_mode_id, display, display_idx, false) {
                        Ok(_) => return "".to_owned(),
                        Err(e) => e,
                    }
                }
            }
            Err(e) => e.into(),
        };
        if test_begin.elapsed().as_millis() >= timeout_millis as _ {
            return err.to_string();
        }
        std::thread::sleep(Duration::from_millis(300));
    }
}

// Note: This function is extremely expensive, do not call it frequently.
#[cfg(windows)]
fn check_uac_switch(privacy_mode_id: i32, capturer_privacy_mode_id: i32) -> ResultType<()> {
    if capturer_privacy_mode_id != INVALID_PRIVACY_MODE_CONN_ID
        && is_current_privacy_mode_impl(PRIVACY_MODE_IMPL_WIN_MAG)
    {
        if !is_installed() {
            if privacy_mode_id != capturer_privacy_mode_id {
                if !is_process_consent_running()? {
                    bail!("consent.exe is not running");
                }
            }
            if is_process_consent_running()? {
                bail!("consent.exe is running");
            }
        }
    }
    Ok(())
}

pub(super) struct CapturerInfo {
    pub origin: (i32, i32),
    pub width: usize,
    pub height: usize,
    pub ndisplay: usize,
    pub current: usize,
    pub privacy_mode_id: i32,
    pub _capturer_privacy_mode_id: i32,
    pub capturer: Box<dyn TraitCapturer>,
}

impl Deref for CapturerInfo {
    type Target = Box<dyn TraitCapturer>;

    fn deref(&self) -> &Self::Target {
        &self.capturer
    }
}

impl DerefMut for CapturerInfo {
    fn deref_mut(&mut self) -> &mut Self::Target {
        &mut self.capturer
    }
}

fn get_capturer_monitor(
    current: usize,
    portable_service_running: bool,
) -> ResultType<CapturerInfo> {
    #[cfg(target_os = "linux")]
    {
        if !is_x11() {
            return super::wayland::get_capturer_for_display(current);
        }
    }

    let mut displays = Display::all()?;
    let ndisplay = displays.len();
    if ndisplay <= current {
        bail!(
            "Failed to get display {}, displays len: {}",
            current,
            ndisplay
        );
    }

    let display = displays.remove(current);

    #[cfg(target_os = "linux")]
    if let Display::X11(inner) = &display {
        if let Err(err) = inner.get_shm_status() {
            log::warn!(
                "MIT-SHM extension not working properly on select X11 server: {:?}",
                err
            );
        }
    }

    let (origin, width, height) = (display.origin(), display.width(), display.height());
    let name = display.name();
    log::debug!(
        "#displays={}, current={}, origin: {:?}, width={}, height={}, cpus={}/{}, name:{}",
        ndisplay,
        current,
        &origin,
        width,
        height,
        num_cpus::get_physical(),
        num_cpus::get(),
        &name,
    );

    let privacy_mode_id = get_privacy_mode_conn_id().unwrap_or(INVALID_PRIVACY_MODE_CONN_ID);
    #[cfg(not(windows))]
    let capturer_privacy_mode_id = privacy_mode_id;
    #[cfg(windows)]
    let mut capturer_privacy_mode_id = privacy_mode_id;
    #[cfg(windows)]
    {
        if capturer_privacy_mode_id != INVALID_PRIVACY_MODE_CONN_ID
            && is_current_privacy_mode_impl(PRIVACY_MODE_IMPL_WIN_MAG)
        {
            if !is_installed() {
                if is_process_consent_running()? {
                    capturer_privacy_mode_id = INVALID_PRIVACY_MODE_CONN_ID;
                }
            }
        }
    }
    log::debug!(
        "Try create capturer with capturer privacy mode id {}",
        capturer_privacy_mode_id,
    );

    if privacy_mode_id != INVALID_PRIVACY_MODE_CONN_ID {
        if privacy_mode_id != capturer_privacy_mode_id {
            log::info!("In privacy mode, but show UAC prompt window for now");
        } else {
            log::info!("In privacy mode, the peer side cannot watch the screen");
        }
    }
    let capturer = create_capturer(
        capturer_privacy_mode_id,
        display,
        current,
        portable_service_running,
    )?;
    Ok(CapturerInfo {
        origin,
        width,
        height,
        ndisplay,
        current,
        privacy_mode_id,
        _capturer_privacy_mode_id: capturer_privacy_mode_id,
        capturer,
    })
}

fn get_capturer_camera(current: usize) -> ResultType<CapturerInfo> {
    let cameras = camera::Cameras::get_sync_cameras();
    let ncamera = cameras.len();
    if ncamera <= current {
        bail!("Failed to get camera {}, cameras len: {}", current, ncamera,);
    }
    let Some(camera) = cameras.get(current) else {
        bail!(
            "Camera of index {} doesn't exist or platform not supported",
            current
        );
    };
    let capturer = camera::Cameras::get_capturer(current)?;
    let (width, height) = (camera.width as usize, camera.height as usize);
    let origin = (camera.x as i32, camera.y as i32);
    let name = &camera.name;
    let privacy_mode_id = get_privacy_mode_conn_id().unwrap_or(INVALID_PRIVACY_MODE_CONN_ID);
    let _capturer_privacy_mode_id = privacy_mode_id;
    log::debug!(
        "#cameras={}, current={}, origin: {:?}, width={}, height={}, cpus={}/{}, name:{}",
        ncamera,
        current,
        &origin,
        width,
        height,
        num_cpus::get_physical(),
        num_cpus::get(),
        name,
    );
    return Ok(CapturerInfo {
        origin,
        width,
        height,
        ndisplay: ncamera,
        current,
        privacy_mode_id,
        _capturer_privacy_mode_id: privacy_mode_id,
        capturer,
    });
}
fn get_capturer(
    source: VideoSource,
    current: usize,
    portable_service_running: bool,
) -> ResultType<CapturerInfo> {
    match source {
        VideoSource::Monitor => get_capturer_monitor(current, portable_service_running),
        VideoSource::Camera => get_capturer_camera(current),
    }
}

#[cfg(feature = "single-media")]
mod single;
#[cfg(feature = "single-media")]
use single::run;

#[cfg(not(feature = "single-media"))]
fn run(vs: VideoService) -> ResultType<()> {
    let mut _raii = Raii::new(vs.idx, vs.sp.name());
    // Wayland only support one video capturer for now. It is ok to call ensure_inited() here.
    //
    // ensure_inited() is needed because clear() may be called.
    // to-do: wayland ensure_inited should pass current display index.
    // But for now, we do not support multi-screen capture on wayland.
    #[cfg(target_os = "linux")]
    super::wayland::ensure_inited()?;
    #[cfg(target_os = "linux")]
    let _wayland_call_on_ret = {
        // Increment active display count when starting
        let _display_count = super::wayland::increment_active_display_count();

        SimpleCallOnReturn {
            b: true,
            f: Box::new(|| {
                // Decrement active display count and only clear if this was the last display
                let remaining_count = super::wayland::decrement_active_display_count();
                if remaining_count == 0 {
                    super::wayland::clear();
                }
            }),
        }
    };

    #[cfg(windows)]
    let last_portable_service_running = crate::portable_service::client::running();
    #[cfg(not(windows))]
    let last_portable_service_running = false;

    let display_idx = vs.idx;
    #[cfg(windows)]
    let dxgi_recovery_state = vs.dxgi_recovery_state.clone();
    let sp = vs.sp;
    let mut c = get_capturer(vs.source, display_idx, last_portable_service_running)?;
    #[cfg(windows)]
    // ACCESS_LOST marks the next successful capturer creation as a recovery. This timestamp is
    // consumed once and temporarily holds off the normal WouldBlock-to-GDI fallback, giving the
    // replacement DXGI capturer time to produce its first frame. Normal startup is unaffected.
    let dxgi_recovery_started = dxgi_recovery_state
        .lock()
        .unwrap()
        .take_restart_pending()
        .then(Instant::now);
    #[cfg(windows)]
    if dxgi_recovery_state.lock().unwrap().take_fallback_pending() {
        c.set_gdi();
        log::info!("dxgi recovery exhausted, fall back to gdi");
    }
    #[cfg(windows)]
    if !scrap::codec::enable_directx_capture() && !c.is_gdi() {
        log::info!("disable dxgi with option, fall back to gdi");
        c.set_gdi();
    }
    let mut video_qos = VIDEO_QOS.lock().unwrap();
    let mut spf = video_qos.spf();
    let mut quality = video_qos.ratio();
    let record_incoming = config::option2bool(
        "allow-auto-record-incoming",
        &Config::get_option("allow-auto-record-incoming"),
    );
    let client_record = video_qos.record();
    let native = (c.width, c.height);
    #[cfg(windows)]
    let stream_size = |qos: &VideoQoS| {
        if vs.source.is_monitor() {
            scrap::stream_size(native, qos.stream_edge())
        } else {
            native
        }
    };
    #[cfg(not(windows))]
    let stream_size = |_: &VideoQoS| native;
    let size = stream_size(&video_qos);
    #[cfg(all(windows, feature = "vram"))]
    let single_display = video_qos.single_desktop_viewer();
    drop(video_qos);
    #[cfg(all(windows, feature = "vram"))]
    const SCALE_FAILED: &str = "dxgi-scale-failed";
    #[cfg(all(windows, feature = "vram"))]
    let gpu_desktop = single_display
        && vs.source.is_monitor()
        && !c.is_gdi()
        && !last_portable_service_running
        && !record_incoming
        && !client_record
        && scrap::codec::enable_vram_option(true);
    #[cfg(all(windows, feature = "vram"))]
    let mut scaler = if size == native {
        sp.set_option_bool(SCALE_FAILED, false);
        None
    } else if gpu_desktop
        && !sp.is_option_true(SCALE_FAILED)
        && VRamEncoder::try_get(&c.device(), Encoder::negotiated_codec()).is_some()
    {
        // SAFETY: c owns the DXGI device until after the encoder and scaler drop.
        match unsafe { scrap::dxgi::scale::TextureScaler::new(c.device(), native, size) } {
            Ok(scaler) => Some(scaler),
            Err(err) => {
                log::warn!("DXGI scaling unavailable, using pixel buffer: {err}");
                sp.set_option_bool(SCALE_FAILED, true);
                None
            }
        }
    } else {
        None
    };
    #[cfg(all(windows, feature = "vram"))]
    if size != native && scaler.is_none() {
        VRamEncoder::set_not_use(sp.name(), true);
    }
    // Choose before the first frame. A later FPS or quality adjustment
    // must never trigger a trial that tears down the running encoder.
    #[cfg(all(windows, feature = "vram"))]
    if gpu_desktop
        && (size == native || scaler.is_some())
        && Encoder::negotiated_codec() == CodecFormat::H265
        && VRamEncoder::try_get(&c.device(), CodecFormat::H264).is_some()
        && VRamEncoder::try_get(&c.device(), CodecFormat::H265).is_some()
    {
        if let Some(id) = Encoder::auto_dual_peer() {
            Encoder::select_auto_avc(id, true);
        }
    }
    let (encoder, encoder_cfg, codec_format, use_i444, recorder) = match setup_encoder(
        &c,
        size,
        sp.name(),
        quality,
        client_record,
        record_incoming,
        last_portable_service_running,
        vs.source,
        display_idx,
    ) {
        Ok(result) => result,
        Err(err) => {
            #[cfg(all(windows, feature = "vram"))]
            if scaler.is_some() {
                log::warn!("Scaled encoder unavailable, retry with pixel buffer: {err}");
                sp.set_option_bool(SCALE_FAILED, true);
                bail!("SWITCH");
            }
            log::error!("Failed to create encoder: {err:?}, fallback to VP9");
            Encoder::set_fallback(&EncoderCfg::VPX(VpxEncoderConfig {
                width: size.0 as _,
                height: size.1 as _,
                quality,
                codec: VpxVideoCodecId::VP9,
                keyframe_interval: None,
            }));
            setup_encoder(
                &c,
                size,
                sp.name(),
                quality,
                client_record,
                record_incoming,
                last_portable_service_running,
                vs.source,
                display_idx,
            )?
        }
    };
    #[cfg(feature = "vram")]
    c.set_output_texture(encoder.input_texture());
    #[cfg(target_os = "android")]
    if vs.source.is_monitor() {
        if let Err(e) = check_change_scale(encoder.is_hardware()) {
            try_broadcast_display_changed(&sp, display_idx, &c, true).ok();
            bail!(e);
        }
    }
    #[cfg(windows)]
    if vs.source.is_monitor() {
        announce_privacy_mode_display(&sp, display_idx, &c)?;
    }
    VIDEO_QOS.lock().unwrap().store_bitrate(encoder.bitrate());
    VIDEO_QOS
        .lock()
        .unwrap()
        .set_support_changing_quality(&sp.name(), encoder.support_changing_quality());
    log::info!("initial quality: {quality:?}");
    if crate::video_timing::testing() {
        let backend = match &encoder_cfg {
            #[cfg(feature = "vram")]
            EncoderCfg::VRAM(_) => "gpu_vram",
            #[cfg(feature = "hwcodec")]
            EncoderCfg::HWRAM(_) => "gpu_ram",
            _ => "cpu",
        };
        crate::video_timing::metric(format_args!(
            "encoder display={display_idx} codec={codec_format:?} backend={backend} native={}x{} stream={}x{}",
            native.0, native.1, size.0, size.1
        ));
    }

    if sp.is_option_true(OPTION_REFRESH) {
        sp.set_option_bool(OPTION_REFRESH, false);
    }

    #[cfg(all(windows, feature = "vram"))]
    let mut motion = motion::Motion::default();
    #[cfg(all(windows, feature = "vram"))]
    let mut drag_pressure = (vs.source.is_monitor()
        && encoder.input_texture()
        && c.device().vendor_id == 0x8086
        && codec_format == CodecFormat::H264)
        .then(motion::DragPressure::default);
    #[cfg(all(windows, feature = "vram"))]
    let mut pacer = pacing::Pacer::default();
    #[cfg(all(windows, feature = "vram"))]
    let mut direct = None::<std::rc::Rc<qsv::Surface>>;
    #[cfg(all(windows, feature = "vram"))]
    let mut pending_direct = None::<(Encoder, std::rc::Rc<qsv::Surface>)>;
    #[cfg(all(windows, feature = "vram"))]
    let mut threaded_gpu = None::<gpu::Worker>;
    #[cfg(all(windows, feature = "vram"))]
    let mut direct_overlap = motion::DirectOverlap::default();
    #[cfg(all(windows, feature = "vram"))]
    let adaptive_overlap = std::env::var_os("RUSTREACH_DISABLE_OVERLAP_TRIAL").is_none();
    #[cfg(all(windows, feature = "vram"))]
    let mut try_thread = gpu_desktop
        && encoder.input_texture()
        && matches!(codec_format, CodecFormat::H264 | CodecFormat::H265)
        && !sp.is_option_true(gpu::failure_key(codec_format))
        && std::env::var_os("RUSTREACH_DISABLE_GPU_THREAD").is_none()
        && (c.device().vendor_id != 0x8086
            || (!sp.is_option_true(qsv::failure_key(codec_format))
                && std::env::var_os("RUSTREACH_DISABLE_DIRECT_QSV").is_none()));
    #[cfg(all(windows, feature = "vram"))]
    let mut try_direct = gpu_desktop
        && c.device().vendor_id == 0x8086
        && (scaler.is_some() || size == native)
        && encoder.input_texture()
        && matches!(codec_format, CodecFormat::H264 | CodecFormat::H265)
        && !sp.is_option_true(qsv::failure_key(codec_format))
        && std::env::var_os("RUSTREACH_DISABLE_DIRECT_QSV").is_none();
    #[cfg(all(windows, feature = "vram"))]
    let mut last_fps_hint = 0;
    #[cfg(all(windows, feature = "vram"))]
    let mut frame_gap = crate::video_timing::Samples::new("fresh_frame_gap");
    #[cfg(all(windows, feature = "vram"))]
    let mut last_output = None;
    #[cfg(all(windows, feature = "vram"))]
    let lan_boost = if drag_pressure.is_some() {
        lan_h264_ratio(size)
    } else {
        1.0
    };
    #[cfg(all(windows, feature = "vram"))]
    let mut empty_polls = 0u32;
    #[cfg(all(windows, feature = "vram"))]
    let mut budget = crate::video_timing::testing().then(crate::video_timing::FrameBudget::default);
    #[cfg(all(windows, feature = "vram"))]
    let dynamic = vs.source.is_monitor()
        && encoder.input_texture()
        && !record_incoming
        && !client_record
        && (size == native || scaler.is_some());
    #[cfg(windows)]
    let mut scale_time = crate::video_timing::Samples::new("stream_scale");
    #[cfg(all(windows, feature = "vram"))]
    let mut gpu_time = crate::video_timing::Samples::new("gpu_scale");
    #[cfg(all(windows, feature = "vram"))]
    let mut timer = scaler
        .as_ref()
        .filter(|_| crate::video_timing::testing() && encoder.input_texture())
        .and_then(|s| match scrap::dxgi::scale::ScaleTimer::new(s) {
            Ok(timer) => Some(timer),
            Err(err) => {
                log::info!("GPU timing unavailable: {err}");
                None
            }
        });
    #[cfg(all(windows, feature = "vram"))]
    let mut scale_path = "";
    #[cfg(windows)]
    let mut reported_period = Duration::ZERO;
    #[cfg(windows)]
    let mut desktop_check = crate::video_timing::Samples::new("desktop_check");
    let mut frame_controller = VideoFrameController::new(display_idx);
    // The capture worker is synchronous. Reuse one timer driver for all its
    // acknowledgements rather than starting and tearing down Tokio every frame.
    let feedback_runtime = tokio::runtime::Builder::new_current_thread()
        .enable_time()
        .build()?;
    let mut fetched_conn_ids = HashSet::new();
    let mut capture = crate::video_timing::Samples::new("capture_wait");
    #[cfg(all(windows, feature = "vram"))]
    let mut capture_empty = crate::video_timing::Samples::new("capture_empty");
    let mut convert = crate::video_timing::Samples::new("convert");
    let mut encode = crate::video_timing::Samples::new("encode_dispatch");
    let mut codec_time = crate::video_timing::Samples::new("encode_only");
    let mut feedback = crate::video_timing::Samples::new("fetch_wait");
    #[cfg(all(windows, feature = "vram"))]
    let mut early_release = crate::video_timing::Samples::new("dxgi_early_release");

    let start = time::Instant::now();
    let mut last_check_displays = time::Instant::now();
    #[cfg(windows)]
    let mut try_gdi = 1;
    #[cfg(windows)]
    log::info!("gdi: {}", c.is_gdi());
    #[cfg(windows)]
    start_uac_elevation_check();

    #[cfg(target_os = "linux")]
    let mut would_block_count = 0u32;
    let mut yuv = Vec::new();
    let mut mid_data = Vec::new();
    let mut repeat_encode_counter = 0;
    let repeat_encode_max = 10;
    let mut encode_fail_counter = 0;
    let mut first_frame = true;
    // Set once the encoder emits its first packet; until then it may legitimately return nothing.
    let mut encoder_warmed_up = false;
    #[cfg(windows)]
    let mut scaled_pixels = Vec::new();
    let (capture_width, capture_height) = size;
    let mut static_refresh = static_refresh::StaticRefresh::new(
        vs.source,
        codec_format,
        &encoder_cfg,
        &sp,
        &recorder,
        display_idx,
        capture_width,
        capture_height,
    );
    let (mut second_instant, mut send_counter) = (Instant::now(), 0);
    #[cfg(windows)]
    let mut was_background = false;

    #[cfg(all(windows, feature = "vram", feature = "perf-diagnostics"))]
    let mut performance = vs.source.is_monitor().then(|| {
        let mut report = crate::video_timing::session::Sender::default();
        report.heading = format!("发送端，新画面输出 {codec_format:?} {capture_width}x{capture_height}");
        report
    });
    let mut sync_encoder = Some(encoder);
    while sp.ok() {
        #[cfg(all(windows, feature = "vram"))]
        if let Some(worker) = &threaded_gpu {
            worker.check(&sp, codec_format)?;
            let _ = worker.collect(
                &mut send_counter,
                #[cfg(feature = "perf-diagnostics")]
                performance.as_mut(),
                &mut motion,
                &mut drag_pressure,
                start,
                spf,
            );
        }
        #[cfg(all(windows, feature = "vram"))]
        let tick = start.elapsed();
        #[cfg(windows)]
        check_uac_switch(c.privacy_mode_id, c._capturer_privacy_mode_id)?;
        #[cfg(all(windows, feature = "vram"))]
        let busy = dynamic && motion.busy(start.elapsed());
        #[cfg(not(all(windows, feature = "vram")))]
        let busy = false;
        let background = check_qos(
            sync_encoder.as_mut(),
            #[cfg(all(windows, feature = "vram"))]
            &encoder_cfg,
            &mut quality,
            &mut spf,
            client_record,
            &mut send_counter,
            &mut second_instant,
            busy,
            #[cfg(all(windows, feature = "vram"))]
            if dynamic {
                Some(lan_boost)
            } else if vs.source.is_monitor()
                && !record_incoming
                && !client_record
                && matches!(encoder_cfg, EncoderCfg::VPX(_) | EncoderCfg::AOM(_))
            {
                // Allow ordinary balanced headroom, never the Intel-specific boost.
                Some(1.0)
            } else {
                None
            },
            vs.source.is_monitor() && !record_incoming,
            |qos| stream_size(qos) != size,
            &sp.name(),
        )?;
        #[cfg(windows)]
        {
            if was_background && !background {
                static_refresh.resume_foreground();
            }
            was_background = background;
        }
        #[cfg(windows)]
        if reported_period != spf && crate::video_timing::testing() {
            reported_period = spf;
            crate::video_timing::metric(format_args!("pacing period_us={}", spf.as_micros()));
        }
        #[cfg(all(windows, feature = "vram"))]
        if dynamic {
            let fps = (1.0 / spf.as_secs_f64()).round() as u32;
            if direct.as_ref().is_some_and(|s| s.failed()) {
                qsv::fallback(&sp, codec_format);
                bail!("SWITCH");
            }
            if try_thread && !background && fps >= 60 {
                try_thread = false;
                // Open before acquiring the next frame. The old codec remains
                // available until the worker acknowledges successful startup.
                threaded_gpu = unsafe {
                    gpu::Worker::start(
                        &encoder_cfg,
                        codec_format,
                        native,
                        fps,
                        quality,
                        &sp,
                        display_idx,
                    )
                };
                if threaded_gpu.is_some() {
                    try_direct = false;
                    sync_encoder = None;
                    timer = None;
                } else {
                    crate::video_timing::metric(format_args!("pacing gpu_thread=unavailable"));
                }
            }
            // Keep the same reference chain through QoS changes and minimize.
            if let Some(encoder) = sync_encoder.as_mut() {
                if try_direct && !background && fps >= 60 {
                    try_direct = false;
                    pending_direct = unsafe {
                        qsv::open(&encoder_cfg, codec_format, native, fps, encoder.bitrate())
                    };
                    if pending_direct.is_none() {
                        crate::video_timing::metric(format_args!("pacing qsv_direct=unavailable"));
                    }
                }
                if pending_direct.is_some() && (background || fps < 60) {
                    pending_direct = None;
                    try_direct = true;
                }
                if fps != last_fps_hint {
                    last_fps_hint = fps;
                    let accepted = encoder.set_fps_hint(fps);
                    crate::video_timing::metric(format_args!(
                        "pacing target_fps={fps} hint_ok={accepted}"
                    ));
                }
            }
        }
        // On macOS, a refresh here would destroy a hardware encoder that has been fed a frame but
        // not yet produced its first packet, restarting the warm-up forever. Defer until it has;
        // one that never does is still switched away from by max_fail_times in handle_one_frame.
        if sp.is_option_true(OPTION_REFRESH)
            && refresh_allowed(
                first_frame,
                encoder_warmed_up,
                sync_encoder.as_ref().map_or(true, |e| e.latency_free()),
            )
        {
            if vs.source.is_monitor() {
                let _ = try_broadcast_display_changed(&sp, display_idx, &c, true);
            }
            log::info!("switch to refresh");
            bail!("SWITCH");
        }
        if codec_format != Encoder::negotiated_codec() {
            log::info!(
                "switch due to codec changed, {:?} -> {:?}",
                codec_format,
                Encoder::negotiated_codec()
            );
            bail!("SWITCH");
        }
        #[cfg(windows)]
        if last_portable_service_running != crate::portable_service::client::running() {
            log::info!("switch due to portable service running changed");
            bail!("SWITCH");
        }
        if Encoder::use_i444(&encoder_cfg) != use_i444 {
            log::info!("switch due to i444 changed");
            bail!("SWITCH");
        }
        #[cfg(all(windows, feature = "vram"))]
        if c.is_gdi() && sync_encoder.as_ref().map_or(true, |e| e.input_texture()) {
            log::info!("changed to gdi when using vram");
            VRamEncoder::set_fallback_gdi(sp.name(), true);
            bail!("SWITCH");
        }
        if vs.source.is_monitor() {
            check_privacy_mode_changed(&sp, display_idx, &c)?;
        }
        #[cfg(windows)]
        {
            let began = crate::video_timing::start();
            let changed = crate::platform::windows::desktop_changed();
            desktop_check.finish(began);
            if changed && !crate::portable_service::client::running() {
                bail!("Desktop changed");
            }
        }
        let now = time::Instant::now();
        if vs.source.is_monitor() && last_check_displays.elapsed().as_millis() > 1000 {
            last_check_displays = now;
            // This check may be redundant, but it is better to be safe.
            // The previous check in `sp.is_option_true(OPTION_REFRESH)` block may be enough.
            try_broadcast_display_changed(&sp, display_idx, &c, false)?;
        }

        frame_controller.reset();

        let time = now - start;
        let ms = (time.as_secs() * 1000 + time.subsec_millis() as u64) as i64;
        #[cfg(all(windows, feature = "vram"))]
        let prepare_start = time::Instant::now();
        #[cfg(all(windows, feature = "vram"))]
        if let Some(b) = budget.as_mut() {
            b.preflight += prepare_start.duration_since(start).saturating_sub(tick);
        }
        #[cfg(all(windows, feature = "vram", feature = "perf-diagnostics"))]
        if let Some(report) = &mut performance {
            report.tick(spf, threaded_gpu.is_some(), background);
        }
        let capture_start = crate::video_timing::start();
        #[cfg(all(windows, feature = "vram"))]
        let mut fresh = false;
        #[cfg(all(windows, feature = "vram"))]
        let mut released_early = false;
        let capture_timeout = spf;
        #[cfg(all(windows, feature = "vram"))]
        let av1_desktop = codec_format == CodecFormat::AV1 && vs.source.is_monitor()
            && !record_incoming && !client_record && !c.is_gdi()
            && !background && spf <= Duration::from_micros(16_667);
        #[cfg(all(windows, feature = "vram"))]
        let retry_empty = (dynamic || av1_desktop)
            && !background
            && (drag_pressure.is_some() || spf <= Duration::from_micros(16_667));
        #[cfg(all(windows, feature = "vram"))]
        let capture_timeout = if retry_empty {
            pacer.capture_timeout(tick, spf)
        } else {
            capture_timeout
        };
        let capture_timeout = if background {
            capture_timeout.min(Duration::from_millis(40))
        } else {
            capture_timeout
        };
        #[cfg(all(windows, feature = "vram", feature = "perf-diagnostics"))]
        let capture_began = performance.as_ref().map(|_| Instant::now());
        let res = match c.frame(capture_timeout) {
            Ok(frame) => {
                #[cfg(all(windows, feature = "vram", feature = "perf-diagnostics"))]
                if let (Some(report), Some(began)) = (&mut performance, capture_began) {
                    report.wait += began.elapsed();
                    report.captures += 1;
                }
                capture.finish(capture_start);
                repeat_encode_counter = 0;
                if frame.valid() {
                    let screenshot_key = (vs.source, display_idx);
                    let screenshot = SCREENSHOTS.lock().unwrap().remove(&screenshot_key);
                    if let Some(mut screenshot) = screenshot {
                        let restore_vram = screenshot.restore_vram;
                        let (msg, w, h, data) = match &frame {
                            scrap::Frame::PixelBuffer(f) => match get_rgba_from_pixelbuf(f) {
                                Ok(rgba) => ("".to_owned(), f.width(), f.height(), rgba),
                                Err(e) => {
                                    let serr = e.to_string();
                                    log::error!(
                                        "Failed to convert the pix format into rgba, {}",
                                        &serr
                                    );
                                    (format!("Convert pixfmt: {}", serr), 0, 0, vec![])
                                }
                            },
                            scrap::Frame::Texture(_) => {
                                if restore_vram {
                                    // Already set one time, just ignore to break infinite loop.
                                    // Though it's unreachable, this branch is kept to avoid infinite loop.
                                    (
                                        "Please change codec and try again.".to_owned(),
                                        0,
                                        0,
                                        vec![],
                                    )
                                } else {
                                    #[cfg(all(windows, feature = "vram"))]
                                    VRamEncoder::set_not_use(sp.name(), true);
                                    screenshot.restore_vram = true;
                                    SCREENSHOTS
                                        .lock()
                                        .unwrap()
                                        .insert(screenshot_key, screenshot);
                                    _raii.try_vram = false;
                                    bail!("SWITCH");
                                }
                            }
                        };
                        std::thread::spawn(move || {
                            handle_screenshot(screenshot, msg, w, h, data);
                        });
                        if restore_vram {
                            bail!("SWITCH");
                        }
                    }

                    #[cfg(all(windows, feature = "vram"))]
                    if let Some(worker) = &threaded_gpu {
                        let copied = if worker.scaled_input() {
                            let Some(gpu) = scaler.as_mut() else {
                                bail!("SWITCH");
                            };
                            let began = crate::video_timing::start();
                            let output = unsafe { gpu.scale(&frame) };
                            scale_time.finish(began);
                            match output {
                                Ok(output) => unsafe {
                                    worker.submit(
                                        &output,
                                        ms,
                                        spf,
                                        quality,
                                        background,
                                        prepare_start,
                                    )
                                },
                                Err(err) => {
                                    log::warn!("Threaded GPU scaling failed: {err}");
                                    false
                                }
                            }
                        } else {
                            unsafe {
                                worker.submit(&frame, ms, spf, quality, background, prepare_start)
                            }
                        };
                        if !copied {
                            sp.set_option_bool(gpu::failure_key(codec_format), true);
                            crate::video_timing::metric(format_args!(
                                "pacing gpu_thread=copy_failed"
                            ));
                            bail!("SWITCH");
                        }
                        fresh = true;
                    }
                    if let Some(encoder) = sync_encoder.as_mut() {
                        #[cfg(windows)]
                        let needs_scale = size != native;
                        #[cfg(all(windows, feature = "vram"))]
                        let needs_scale =
                            needs_scale || direct.is_some() || pending_direct.is_some();
                        #[cfg(windows)]
                        let scaled;
                        #[cfg(windows)]
                        let frame = if needs_scale {
                            let began = crate::video_timing::start();
                            #[cfg(feature = "vram")]
                            let prepared =
                                if let Some((mut candidate, surface)) = pending_direct.take() {
                                    if unsafe { surface.prepare(&frame) }.is_some() {
                                        candidate.set_fps_hint(last_fps_hint);
                                        candidate.set_quality(quality)?;
                                        crate::video_timing::metric(format_args!(
                                    "pacing scale_path=qsv_direct mode={} codec={codec_format:?}",
                                    surface.mode()
                                ));
                                        direct = Some(surface);
                                        *encoder = candidate;
                                        timer = None;
                                        true
                                    } else {
                                        crate::video_timing::metric(format_args!(
                                            "pacing qsv_direct=unsupported_input"
                                        ));
                                        false
                                    }
                                } else {
                                    false
                                };
                            #[cfg(feature = "vram")]
                            let result = if let Some(surface) = &direct {
                                // The candidate has already blitted its first frame.
                                let output = if prepared {
                                    surface.prepared_frame()
                                } else {
                                    unsafe { surface.prepare(&frame) }
                                };
                                let Some(output) = output else {
                                    qsv::fallback(&sp, codec_format);
                                    log::warn!(
                                        "Direct QSV blit failed, restoring original encoder"
                                    );
                                    bail!("SWITCH");
                                };
                                // Deferred frames are released by DXGI before AcquireNextFrame.
                                if size != native && (!adaptive_overlap || background || !dynamic)
                                    || direct_overlap.early(start.elapsed(), spf)
                                {
                                    let release = crate::video_timing::start();
                                    if c.release_scaled_source().is_err() {
                                        qsv::fallback(&sp, codec_format);
                                        bail!("SWITCH");
                                    }
                                    early_release.finish(release);
                                    released_early = true;
                                }
                                output
                            } else if size == native {
                                frame
                            } else if encoder.input_texture() {
                                let Some(gpu) = scaler.as_mut() else {
                                    bail!("Missing scaler for texture input");
                                };
                                if let Some(probe) = timer.as_mut() {
                                    match probe.begin() {
                                        Ok(Some(cost)) => gpu_time.record(cost),
                                        Ok(None) => {}
                                        Err(err) => {
                                            log::info!("Disabling GPU timing: {err}");
                                            timer = None;
                                        }
                                    }
                                }
                                // SAFETY: the capture remains live through the blit.
                                // Submit the result to the same device before scaling again.
                                let output = unsafe { gpu.scale(&frame) };
                                if let Some(probe) = timer.as_mut() {
                                    probe.finish();
                                }
                                match output {
                                    Ok(output) => {
                                        // The scaler owns the output. Give DXGI back its surface
                                        // so it can update it while we encode this independent frame.
                                        if size != native
                                            && dynamic
                                            && !background
                                            && drag_pressure.as_ref().is_some_and(|p| {
                                                p.release_early(start.elapsed(), spf)
                                            })
                                        {
                                            let release = crate::video_timing::start();
                                            if let Err(err) = c.release_scaled_source() {
                                                log::warn!("DXGI early release failed: {err}");
                                                bail!("SWITCH");
                                            }
                                            released_early = true;
                                            early_release.finish(release);
                                        }
                                        output
                                    }
                                    Err(err) => {
                                        log::warn!(
                                            "DXGI scaling failed, retry with pixel buffer: {err}"
                                        );
                                        sp.set_option_bool(SCALE_FAILED, true);
                                        bail!("SWITCH");
                                    }
                                }
                            } else {
                                frame.downsample(size, &mut scaled_pixels)?
                            };
                            #[cfg(not(feature = "vram"))]
                            let result = frame.downsample(size, &mut scaled_pixels)?;
                            scaled = result;
                            scale_time.finish(began);
                            &scaled
                        } else {
                            &frame
                        };
                        let convert_start = crate::video_timing::start();
                        #[cfg(all(windows, feature = "vram"))]
                        let frame = if av1_desktop {
                            // AV1 owns a converted YUV buffer. Release the DXGI map before
                            // the slow CPU encode, without retaining a borrowed source.
                            let converted = frame.to(encoder.yuvfmt(), &mut yuv, &mut mid_data)?;
                            if !matches!(converted, EncodeInput::YUV(_)) {
                                bail!("Expected software AV1 input");
                            }
                            let release = crate::video_timing::start();
                            if c.release_scaled_source().is_err() {
                                bail!("SWITCH");
                            }
                            early_release.finish(release);
                            EncodeInput::YUV(&yuv)
                        } else {
                            frame.to(encoder.yuvfmt(), &mut yuv, &mut mid_data)?
                        };
                        #[cfg(not(all(windows, feature = "vram")))]
                        let frame = frame.to(encoder.yuvfmt(), &mut yuv, &mut mid_data)?;
                        convert.finish(convert_start);
                        static_refresh.on_frame(&frame);
                        #[cfg(all(windows, feature = "vram"))]
                        let prepare = prepare_start.elapsed();
                        let encode_start = crate::video_timing::start();
                        let result = handle_one_frame(
                            display_idx,
                            &sp,
                            frame,
                            ms,
                            encoder,
                            &mut codec_time,
                            recorder.clone(),
                            &mut encode_fail_counter,
                            &mut first_frame,
                            &mut encoder_warmed_up,
                            capture_width,
                            capture_height,
                        );
                        #[cfg(all(windows, feature = "vram"))]
                        if direct.as_ref().is_some_and(|s| s.failed()) {
                            qsv::fallback(&sp, codec_format);
                            bail!("SWITCH");
                        }
                        let result = result?;
                        #[cfg(all(windows, feature = "vram", feature = "perf-diagnostics"))]
                        if !result.send_conn_ids.is_empty() {
                            if let Some(report) = &mut performance {
                                report.encoded(1, result.codec_cost, result.codec_cost);
                            }
                        }
                        encode.finish(encode_start);
                        #[cfg(all(windows, feature = "vram"))]
                        if direct.is_none()
                            && crate::video_timing::testing()
                            && size != native
                            && encoder.input_texture()
                        {
                            if let Some(gpu) = &scaler {
                                if scale_path != gpu.path() {
                                    scale_path = gpu.path();
                                    crate::video_timing::metric(format_args!(
                                        "pacing scale_path={scale_path}"
                                    ));
                                }
                            }
                        }
                        #[cfg(all(windows, feature = "vram"))]
                        if (dynamic || av1_desktop) && !result.send_conn_ids.is_empty() {
                            fresh = true;
                            let emitted = start.elapsed();
                            if crate::video_timing::enabled() {
                                if let Some(last) = last_output.replace(emitted) {
                                    let gap = emitted - last;
                                    if let Some(b) = budget.as_mut() {
                                        b.frame(gap, spf, prepare, result.codec_cost, empty_polls);
                                    }
                                    frame_gap.record(gap);
                                    if gap >= Duration::from_millis(250)
                                        && crate::video_timing::testing()
                                    {
                                        crate::video_timing::metric(format_args!(
                                        "output_pause gap_ms={} empty_polls={empty_polls} prepare_us={} codec_us={}",
                                        gap.as_millis(), prepare.as_micros(), result.codec_cost.as_micros()
                                    ));
                                    }
                                } else if let Some(b) = budget.as_mut() {
                                    *b = Default::default();
                                }
                                empty_polls = 0;
                            }
                            if let Some(pressure) = drag_pressure.as_mut() {
                                let ids = &result.send_conn_ids;
                                let peer = if ids.len() == 1 {
                                    ids.iter().next().copied()
                                } else {
                                    None
                                };
                                if direct.is_none() && size != native && !background {
                                    if let Some((early, late, deferred)) =
                                        pressure.sample_release(peer, emitted, spf, released_early)
                                    {
                                        crate::video_timing::metric(format_args!(
                                        "dxgi_trial early_gap_us={early} late_gap_us={late} deferred={deferred}"
                                    ));
                                    }
                                }
                                pressure.observe(peer, emitted, result.codec_cost, prepare, spf);
                            }
                            if let Some(median) = motion.frame(emitted, result.codec_cost, spf) {
                                let gap = motion.mean_gap_us();
                                crate::video_timing::metric(format_args!(
                                "motion codec={codec_format:?} median_us={median} gap_us={gap} target_us={}",
                                spf.as_micros()
                            ));
                            }
                        }
                        static_refresh.on_frame_encoded(&result);
                        frame_controller.set_send(now, result.send_conn_ids);
                        send_counter += 1;
                    } else {
                        #[cfg(all(windows, feature = "vram"))]
                        {
                            let began = crate::video_timing::start();
                            if c.release_scaled_source().is_err() {
                                bail!("SWITCH");
                            }
                            early_release.finish(began);
                        }
                    }
                }
                #[cfg(windows)]
                {
                    #[cfg(feature = "vram")]
                    if try_gdi == 1 && !c.is_gdi() {
                        VRamEncoder::set_fallback_gdi(sp.name(), false);
                    }
                    try_gdi = 0;
                }
                Ok(())
            }
            Err(err) => Err(err),
        };

        #[cfg(all(windows, feature = "vram"))]
        let empty_capture = matches!(&res, Err(e) if e.kind() == WouldBlock);
        match res {
            Err(ref e) if e.kind() == WouldBlock => {
                #[cfg(all(windows, feature = "vram"))]
                if dynamic || av1_desktop {
                    #[cfg(all(windows, feature = "vram", feature = "perf-diagnostics"))]
                    if let Some(report) = &mut performance {
                        report.empty += 1;
                    }
                    capture_empty.finish(capture_start);
                    if crate::video_timing::testing() {
                        empty_polls = empty_polls.saturating_add(1);
                        if let Some(b) = budget.as_mut() {
                            b.empty += prepare_start.elapsed();
                        }
                    }
                }
                #[cfg(windows)]
                if dxgi_recovery_started
                    .map(|started| started.elapsed() >= DXGI_RECOVERY_FRAME_GRACE)
                    .unwrap_or(true)
                {
                    if try_gdi > 0 && !c.is_gdi() {
                        if try_gdi > 3 {
                            c.set_gdi();
                            try_gdi = 0;
                            log::info!("No image, fall back to gdi");
                        }
                        try_gdi += 1;
                    }
                }
                #[cfg(target_os = "linux")]
                {
                    would_block_count += 1;
                    if !is_x11() {
                        if would_block_count >= 100 {
                            // to-do: Unknown reason for WouldBlock 100 times (seconds = 100 * 1 / fps)
                            // https://github.com/rustdesk/rustdesk/blob/63e6b2f8ab51743e77a151e2b7ff18816f5fa2fb/libs/scrap/src/common/wayland.rs#L81
                            //
                            // Do not reset the capturer for now, as it will cause the prompt to show every few minutes.
                            // https://github.com/rustdesk/rustdesk/issues/4276
                            //
                            // super::wayland::clear();
                            // bail!("Wayland capturer none 100 times, try restart capture");
                        }
                    }
                }
                #[cfg(all(windows, feature = "vram"))]
                if let Some(worker) = &threaded_gpu {
                    worker.idle(ms, spf, quality, background);
                }
                if let Some(encoder) = sync_encoder.as_mut() {
                    if !encoder.latency_free() && yuv.len() > 0 {
                        // yun.len() > 0 means the frame is not texture.
                        if repeat_encode_counter < repeat_encode_max {
                            repeat_encode_counter += 1;
                            let send_conn_ids = handle_one_frame(
                                display_idx,
                                &sp,
                                EncodeInput::YUV(&yuv),
                                ms,
                                encoder,
                                &mut codec_time,
                                recorder.clone(),
                                &mut encode_fail_counter,
                                &mut first_frame,
                                &mut encoder_warmed_up,
                                capture_width,
                                capture_height,
                            )?
                            .send_conn_ids;
                            static_refresh.on_encoded(!send_conn_ids.is_empty());
                            frame_controller.set_send(now, send_conn_ids);
                            send_counter += 1;
                        }
                    }
                    static_refresh.try_encode(
                        &yuv,
                        spf,
                        quality,
                        now,
                        ms,
                        encoder,
                        &mut frame_controller,
                    )?;
                }
            }
            Err(err) => {
                #[cfg(windows)]
                // The display-change check can restart capture before error handling below.
                let recovery_attempt = if !c.is_gdi() && err.kind() == ConnectionReset {
                    dxgi_recovery_state.lock().unwrap().next_attempt()
                } else {
                    None
                };
                // This check may be redundant, but it is better to be safe.
                // The previous check in `sp.is_option_true(OPTION_REFRESH)` block may be enough.
                if vs.source.is_monitor() {
                    try_broadcast_display_changed(&sp, display_idx, &c, true)?;
                }

                #[cfg(windows)]
                if !c.is_gdi() {
                    if err.kind() == ConnectionReset {
                        if let Some(attempt) = recovery_attempt {
                            log::debug!(
                                "dxgi access lost, restart capture: attempt {attempt}, error: {err:?}"
                            );
                            bail!("SWITCH");
                        }
                        log::warn!(
                            "dxgi access lost after {DXGI_RECOVERY_LIMIT} restarts in {} seconds, fall back to gdi: {err:?}",
                            DXGI_RECOVERY_WINDOW.as_secs()
                        );
                        dxgi_recovery_state.lock().unwrap().take_fallback_pending();
                    }
                    c.set_gdi();
                    log::info!("dxgi error, fall back to gdi: {:?}", err);
                    continue;
                }
                return Err(err.into());
            }
            _ => {
                #[cfg(target_os = "linux")]
                {
                    would_block_count = 0;
                }
            }
        }

        fetched_conn_ids.clear();
        let timeout_millis = 3_000u64;
        let wait_begin = Instant::now();
        while wait_begin.elapsed().as_millis() < timeout_millis as _ {
            if vs.source.is_monitor() {
                check_privacy_mode_changed(&sp, display_idx, &c)?;
            }
            if frame_controller.send_conn_ids.is_empty() {
                break;
            }
            feedback_runtime.block_on(frame_controller.try_wait_next(&mut fetched_conn_ids, 300));
            // break if all connections have received current frame
            if fetched_conn_ids.len() >= frame_controller.send_conn_ids.len() {
                break;
            }
        }
        #[cfg(all(windows, feature = "vram", feature = "perf-diagnostics"))]
        if !frame_controller.send_conn_ids.is_empty() {
            if let Some(report) = &mut performance {
                report.feedback = report.feedback.max(wait_begin.elapsed());
            }
        }
        if !frame_controller.send_conn_ids.is_empty() && crate::video_timing::enabled() {
            feedback.record(wait_begin.elapsed());
        }
        if sync_encoder.is_some() {
            DISPLAY_CONN_IDS.lock().unwrap().remove(&display_idx);
        }

        let elapsed = now.elapsed();
        // may need to enable frame(timeout)
        log::trace!("{:?} {:?}", time::Instant::now(), elapsed);
        let wait = spf.saturating_sub(elapsed);
        #[cfg(all(windows, feature = "vram"))]
        let wait = if (dynamic || av1_desktop) && !background {
            if !fresh && !empty_capture {
                last_output = None;
                empty_polls = 0;
            }
            pacer.capture_wait(
                tick,
                start.elapsed(),
                spf,
                fresh,
                empty_capture && retry_empty && frame_controller.send_conn_ids.is_empty(),
            )
        } else {
            wait
        };
        #[cfg(windows)]
        if background {
            // Restore without waiting for the one-second tick.
            #[cfg(feature = "vram")]
            if let Some(b) = budget.as_mut() {
                *b = Default::default();
                last_output = None;
                empty_polls = 0;
            }
            let began = Instant::now();
            let mut remaining = wait;
            while !remaining.is_zero() && sp.ok() {
                std::thread::sleep(remaining.min(Duration::from_millis(40)));
                if VIDEO_QOS.lock().unwrap().background_limits().is_none() {
                    break;
                }
                remaining = wait.saturating_sub(began.elapsed());
            }
            continue;
        }
        if !wait.is_zero() {
            #[cfg(all(windows, feature = "vram"))]
            let sleep_start = budget.as_ref().filter(|_| dynamic).map(|_| Instant::now());
            std::thread::sleep(wait);
            #[cfg(all(windows, feature = "vram"))]
            if let (Some(b), Some(began)) = (budget.as_mut(), sleep_start) {
                let actual = began.elapsed();
                b.sleep += actual;
                b.oversleep += actual.saturating_sub(wait);
            }
        }
    }

    Ok(())
}

struct Raii {
    display_idx: usize,
    name: String,
    try_vram: bool,
}

impl Raii {
    fn new(display_idx: usize, name: String) -> Self {
        log::info!("new video service: {}", name);
        VIDEO_QOS.lock().unwrap().new_display(name.clone());
        Raii {
            display_idx,
            name,
            try_vram: true,
        }
    }
}

impl Drop for Raii {
    fn drop(&mut self) {
        log::info!("stop video service: {}", self.name);
        #[cfg(feature = "vram")]
        if self.try_vram {
            VRamEncoder::set_not_use(self.name.clone(), false);
        }
        #[cfg(feature = "vram")]
        Encoder::update(scrap::codec::EncodingUpdate::Check);
        VIDEO_QOS.lock().unwrap().remove_display(&self.name);
        DISPLAY_CONN_IDS.lock().unwrap().remove(&self.display_idx);
    }
}

fn setup_encoder(
    c: &CapturerInfo,
    size: (usize, usize),
    name: String,
    quality: f32,
    client_record: bool,
    record_incoming: bool,
    last_portable_service_running: bool,
    source: VideoSource,
    display_idx: usize,
) -> ResultType<(
    Encoder,
    EncoderCfg,
    CodecFormat,
    bool,
    Arc<Mutex<Option<Recorder>>>,
)> {
    let encoder_cfg = get_encoder_config(
        &c,
        size,
        name.to_string(),
        quality,
        client_record || record_incoming,
        last_portable_service_running,
        source,
    );
    Encoder::set_fallback(&encoder_cfg);
    let codec_format = Encoder::negotiated_codec();
    let recorder = get_recorder(record_incoming, display_idx, source == VideoSource::Camera);
    let use_i444 = Encoder::use_i444(&encoder_cfg);
    let encoder = Encoder::new(encoder_cfg.clone(), use_i444)?;
    Ok((encoder, encoder_cfg, codec_format, use_i444, recorder))
}

fn get_encoder_config(
    c: &CapturerInfo,
    size: (usize, usize),
    _name: String,
    quality: f32,
    record: bool,
    _portable_service: bool,
    _source: VideoSource,
) -> EncoderCfg {
    #[cfg(all(windows, feature = "vram"))]
    if _portable_service || c.is_gdi() || _source == VideoSource::Camera {
        log::info!("gdi:{}, portable:{}", c.is_gdi(), _portable_service);
        VRamEncoder::set_not_use(_name, true);
    }
    #[cfg(feature = "vram")]
    Encoder::update(scrap::codec::EncodingUpdate::Check);
    // https://www.wowza.com/community/t/the-correct-keyframe-interval-in-obs-studio/95162
    let keyframe_interval = if record { Some(240) } else { None };
    let negotiated_codec = Encoder::negotiated_codec();
    match negotiated_codec {
        CodecFormat::H264 | CodecFormat::H265 => {
            #[cfg(feature = "vram")]
            if let Some(feature) = scrap::codec::enable_vram_option(true)
                .then(|| VRamEncoder::try_get(&c.device(), negotiated_codec))
                .flatten()
            {
                return EncoderCfg::VRAM(VRamEncoderConfig {
                    #[cfg(windows)]
                    initial_fps: if record || !_source.is_monitor() {
                        30
                    } else {
                        VIDEO_QOS.lock().unwrap().encoder_start_fps()
                    },
                    #[cfg(not(windows))]
                    initial_fps: 30,
                    device: c.device(),
                    width: size.0,
                    height: size.1,
                    quality,
                    feature,
                    keyframe_interval,
                });
            }
            #[cfg(feature = "hwcodec")]
            if let Some(hw) = HwRamEncoder::try_get(negotiated_codec) {
                return EncoderCfg::HWRAM(HwRamEncoderConfig {
                    name: hw.name,
                    mc_name: hw.mc_name,
                    width: size.0,
                    height: size.1,
                    quality,
                    keyframe_interval,
                });
            }
            EncoderCfg::VPX(VpxEncoderConfig {
                width: size.0 as _,
                height: size.1 as _,
                quality,
                codec: VpxVideoCodecId::VP9,
                keyframe_interval,
            })
        }
        format @ (CodecFormat::VP8 | CodecFormat::VP9) => EncoderCfg::VPX(VpxEncoderConfig {
            width: size.0 as _,
            height: size.1 as _,
            quality,
            codec: if format == CodecFormat::VP8 {
                VpxVideoCodecId::VP8
            } else {
                VpxVideoCodecId::VP9
            },
            keyframe_interval,
        }),
        CodecFormat::AV1 => EncoderCfg::AOM(AomEncoderConfig {
            width: size.0 as _,
            height: size.1 as _,
            quality,
            keyframe_interval,
        }),
        _ => EncoderCfg::VPX(VpxEncoderConfig {
            width: size.0 as _,
            height: size.1 as _,
            quality,
            codec: VpxVideoCodecId::VP9,
            keyframe_interval,
        }),
    }
}

fn get_recorder(
    record_incoming: bool,
    display_idx: usize,
    camera: bool,
) -> Arc<Mutex<Option<Recorder>>> {
    #[cfg(windows)]
    let root = crate::platform::is_root();
    #[cfg(not(windows))]
    let root = false;
    let recorder = if record_incoming {
        use crate::hbbs_http::record_upload;

        let tx = if record_upload::is_enable() {
            let (tx, rx) = std::sync::mpsc::channel();
            record_upload::run(rx);
            Some(tx)
        } else {
            None
        };
        Recorder::new(RecorderContext {
            server: true,
            id: Config::get_id(),
            dir: crate::ui_interface::video_save_directory(root),
            display_idx,
            camera,
            tx,
        })
        .map_or(Default::default(), |r| Arc::new(Mutex::new(Some(r))))
    } else {
        Default::default()
    };

    recorder
}

#[cfg(target_os = "android")]
fn check_change_scale(hardware: bool) -> ResultType<()> {
    use base::config::keys::OPTION_ENABLE_ANDROID_SOFTWARE_ENCODING_HALF_SCALE as SCALE_SOFT;

    // isStart flag is set at the end of startCapture() in Android, wait it to be set.
    let n = 60; // 3s
    for i in 0..n {
        if scrap::is_start() == Some(true) {
            log::info!("start flag is set");
            break;
        }
        log::info!("wait for start, {i}");
        std::thread::sleep(Duration::from_millis(50));
        if i == n - 1 {
            log::error!("wait for start timeout");
        }
    }
    let screen_size = scrap::screen_size();
    let scale_soft = hbb_common::config::option2bool(SCALE_SOFT, &Config::get_option(SCALE_SOFT));
    let half_scale = !hardware && scale_soft;
    log::info!("hardware: {hardware}, scale_soft: {scale_soft}, screen_size: {screen_size:?}",);
    scrap::android::call_main_service_set_by_name(
        "half_scale",
        Some(half_scale.to_string().as_str()),
        None,
    )
    .ok();
    let old_scale = screen_size.2;
    let new_scale = scrap::screen_size().2;
    log::info!("old_scale: {old_scale}, new_scale: {new_scale}");
    if old_scale != new_scale {
        log::info!("switch due to scale changed, {old_scale} -> {new_scale}");
        // switch is not a must, but it is better to do so.
        bail!("SWITCH");
    }
    Ok(())
}

fn check_privacy_mode_changed(
    sp: &GenericService,
    display_idx: usize,
    ci: &CapturerInfo,
) -> ResultType<()> {
    // Linux privacy mode leaves capture as it is, and the Wayland and DRM capturers do not
    // record the owner, so a check would restart them on every tick.
    if cfg!(target_os = "linux") {
        return Ok(());
    }
    let privacy_mode_id_2 = get_privacy_mode_conn_id().unwrap_or(INVALID_PRIVACY_MODE_CONN_ID);
    if ci.privacy_mode_id != privacy_mode_id_2 {
        if privacy_mode_id_2 != INVALID_PRIVACY_MODE_CONN_ID {
            let msg_out = crate::common::make_privacy_mode_msg(
                back_notification::PrivacyModeState::PrvOnByOther,
                "".to_owned(),
            );
            sp.send_to_others(msg_out, privacy_mode_id_2);
        }
        log::info!("switch due to privacy mode changed");
        try_broadcast_display_changed(&sp, display_idx, ci, true).ok();
        bail!("SWITCH");
    }
    Ok(())
}

// Privacy mode 2 can switch to the virtual display between two runs of this service: one run
// exits before the switch, the next starts on the new display with the new privacy id, and no
// check sees a change. Announce the display whenever capture starts in privacy mode 2.
#[cfg(windows)]
fn announce_privacy_mode_display(
    sp: &GenericService,
    display_idx: usize,
    ci: &CapturerInfo,
) -> ResultType<()> {
    if ci.privacy_mode_id == INVALID_PRIVACY_MODE_CONN_ID
        || !is_current_privacy_mode_impl(crate::privacy_mode::PRIVACY_MODE_IMPL_WIN_VIRTUAL_DISPLAY)
    {
        return Ok(());
    }
    crate::display_service::check_displays_changed().ok();
    let display = display_service::get_display_info(ci.current);
    let Some(msg_out) = make_display_changed_msg(display_idx, display, VideoSource::Monitor) else {
        return Ok(());
    };
    let msg_out = Arc::new(msg_out);
    sp.send_shared(msg_out.clone());
    sp.snapshot(move |sps| {
        sps.send_shared(msg_out.clone());
        Ok(())
    })
}

#[inline]
fn refresh_allowed(unfed: bool, warmed_up: bool, latency_free: bool) -> bool {
    // Only VideoToolbox has been seen to need this; other platforms keep refreshing as before.
    !cfg!(target_os = "macos") || unfed || warmed_up || latency_free
}

#[inline]
fn handle_one_frame(
    display: usize,
    sp: &GenericService,
    frame: EncodeInput,
    ms: i64,
    encoder: &mut Encoder,
    codec_time: &mut crate::video_timing::Samples,
    recorder: Arc<Mutex<Option<Recorder>>>,
    encode_fail_counter: &mut usize,
    first_frame: &mut bool,
    encoder_warmed_up: &mut bool,
    width: usize,
    height: usize,
) -> ResultType<static_refresh::FrameEncodeResult> {
    sp.snapshot(|sps| {
        // so that new sub and old sub share the same encoder after switch
        if sps.has_subscribes() {
            log::info!("switch due to new subscriber");
            bail!("SWITCH");
        }
        Ok(())
    })?;

    let mut send_conn_ids: HashSet<i32> = Default::default();
    let mut vpx_no_output = false;
    let first = *first_frame;
    *first_frame = false;
    let started = Instant::now();
    let encoded = encoder.encode_to_message(frame, ms);
    let codec_cost = started.elapsed();
    if crate::video_timing::enabled() {
        codec_time.record(codec_cost);
    }
    match encoded {
        Ok(mut vf) => {
            *encode_fail_counter = 0;
            *encoder_warmed_up = true;
            vf.display = display as _;
            let mut msg = Message::new();
            msg.set_video_frame(vf);
            recorder
                .lock()
                .unwrap()
                .as_mut()
                .map(|r| r.write_message(&msg, width, height));
            send_conn_ids = sp.send_video_frame(msg);
        }
        Err(e) => {
            vpx_no_output = e.is::<scrap::VpxNoOutput>();
            *encode_fail_counter += 1;
            // Encoding errors are not frequent except on Android
            if !cfg!(target_os = "android") {
                log::error!("encode fail: {e:?}, times: {}", *encode_fail_counter,);
            }
            let max_fail_times = if cfg!(target_os = "android") && encoder.is_hardware() {
                9
            } else {
                3
            };
            let repeat = !encoder.latency_free();
            // repeat encoders can reach max_fail_times on the first frame
            if (first && !repeat) || *encode_fail_counter >= max_fail_times {
                *encode_fail_counter = 0;
                if encoder.is_hardware() {
                    encoder.disable();
                    log::error!("switch due to encoding fails, first frame: {first}, error: {e:?}");
                    bail!("SWITCH");
                }
            }
            match e.to_string().as_str() {
                scrap::codec::ENCODE_NEED_SWITCH => {
                    encoder.disable();
                    log::error!("switch due to encoder need switch");
                    bail!("SWITCH");
                }
                _ => {}
            }
        }
    }
    Ok(static_refresh::FrameEncodeResult {
        #[cfg(all(windows, feature = "vram"))]
        codec_cost,
        send_conn_ids,
        vpx_no_output,
    })
}

#[inline]
pub fn refresh() {
    #[cfg(target_os = "android")]
    Display::refresh_size();
}

#[cfg(windows)]
fn start_uac_elevation_check() {
    static START: Once = Once::new();
    START.call_once(|| {
        if !crate::platform::is_installed() && !crate::platform::is_root() {
            std::thread::spawn(|| loop {
                std::thread::sleep(std::time::Duration::from_secs(1));
                if let Ok(uac) = is_process_consent_running() {
                    *IS_UAC_RUNNING.lock().unwrap() = uac;
                }
                if !crate::platform::is_elevated(None).unwrap_or(false) {
                    if let Ok(elevated) = crate::platform::is_foreground_window_elevated() {
                        *IS_FOREGROUND_WINDOW_ELEVATED.lock().unwrap() = elevated;
                    }
                }
            });
        }
    });
}

#[inline]
fn try_broadcast_display_changed(
    sp: &GenericService,
    display_idx: usize,
    cap: &CapturerInfo,
    refresh: bool,
) -> ResultType<()> {
    if refresh {
        // Get display information immediately.
        crate::display_service::check_displays_changed().ok();
    }
    if let Some(display) = check_display_changed(
        cap.ndisplay,
        cap.current,
        (cap.origin.0, cap.origin.1, cap.width, cap.height),
    ) {
        log::info!("Display {} changed", display);
        if let Some(msg_out) =
            make_display_changed_msg(display_idx, Some(display), VideoSource::Monitor)
        {
            let msg_out = Arc::new(msg_out);
            sp.send_shared(msg_out.clone());
            // switch display may occur before the first video frame, add snapshot to send to new subscribers
            sp.snapshot(move |sps| {
                sps.send_shared(msg_out.clone());
                Ok(())
            })?;
            bail!("SWITCH");
        }
    }
    Ok(())
}

pub fn make_display_changed_msg(
    display_idx: usize,
    opt_display: Option<DisplayInfo>,
    source: VideoSource,
) -> Option<Message> {
    let display = match opt_display {
        Some(d) => d,
        None => match source {
            VideoSource::Monitor => display_service::get_display_info(display_idx)?,
            VideoSource::Camera => camera::Cameras::get_sync_cameras()
                .get(display_idx)?
                .clone(),
        },
    };
    let mut misc = Misc::new();
    misc.set_switch_display(SwitchDisplay {
        display: display_idx as _,
        x: display.x,
        y: display.y,
        width: display.width,
        height: display.height,
        cursor_embedded: match source {
            VideoSource::Monitor => display_service::capture_cursor_embedded(),
            VideoSource::Camera => false,
        },
        #[cfg(not(target_os = "android"))]
        resolutions: Some(SupportedResolutions {
            resolutions: match source {
                VideoSource::Monitor => {
                    if display.name.is_empty() {
                        vec![]
                    } else {
                        crate::platform::resolutions(&display.name)
                    }
                }
                VideoSource::Camera => camera::Cameras::get_camera_resolution(display_idx)
                    .ok()
                    .into_iter()
                    .collect(),
            },
            ..SupportedResolutions::default()
        })
        .into(),
        original_resolution: display.original_resolution,
        ..Default::default()
    });
    let mut msg_out = Message::new();
    msg_out.set_misc(misc);
    Some(msg_out)
}

// H.264's nonlinear bitrate curve maps a pre-adjustment value of 3378
// to ~4800 kbps. Limit this experiment to the tested 1080p class.
#[cfg(all(windows, feature = "vram"))]
fn lan_h264_ratio((w, h): (usize, usize)) -> f32 {
    if h != 1080 || !(1600..=1920).contains(&w) {
        return 1.0;
    }
    (3378.0 / scrap::codec::base_bitrate(w as _, h as _) as f32).min(1.81)
}

#[cfg(all(test, windows, feature = "vram"))]
#[test]
fn lan_rate_is_bounded_at_1080p() {
    for w in [1600, 1728, 1920] {
        let ratio = lan_h264_ratio((w, 1080));
        let rate = HwRamEncoder::calc_bitrate(w, 1080, ratio, true);
        assert!((4400..=4800).contains(&rate), "{w}: {rate}");
        if w == 1728 {
            assert!(rate >= 4790);
        }
    }
    for size in [(1280, 720), (2560, 1600), (3840, 2160), (1080, 1920)] {
        assert_eq!(lan_h264_ratio(size), 1.0);
    }
}

fn check_qos(
    encoder: Option<&mut Encoder>,
    #[cfg(all(windows, feature = "vram"))] cfg: &EncoderCfg,
    ratio: &mut f32,
    spf: &mut Duration,
    client_record: bool,
    send_counter: &mut usize,
    second_instant: &mut Instant,
    _busy: bool,
    #[cfg(all(windows, feature = "vram"))] lan_boost: Option<f32>,
    _allow_background: bool,
    resized: impl FnOnce(&VideoQoS) -> bool,
    name: &str,
) -> ResultType<bool> {
    let mut video_qos = VIDEO_QOS.lock().unwrap();
    #[cfg(all(windows, feature = "vram"))]
    if encoder.is_none() && !video_qos.single_desktop_viewer() {
        bail!("SWITCH");
    }
    let adjustable = encoder
        .as_ref()
        .map_or(true, |e| e.support_changing_quality());
    if resized(&video_qos) {
        bail!("SWITCH");
    }
    *spf = video_qos.spf();
    let target = video_qos.ratio();
    #[cfg(all(windows, feature = "vram"))]
    let target = if let Some(boost) = lan_boost {
        video_qos.stream_ratio(target, _busy, *ratio, boost)
    } else {
        target
    };
    #[cfg(windows)]
    let limits = video_qos.background_limits().filter(|_| _allow_background);
    #[cfg(not(windows))]
    let limits: Option<(Duration, f32)> = None;
    let mut target = target;
    if let Some((period, ceiling)) = limits {
        *spf = (*spf).max(period);
        if adjustable {
            target = target.min(ceiling);
        }
    }
    let quality_changed = *ratio != target;
    let live_quality = quality_changed && adjustable;
    if quality_changed
        && !live_quality
        && !video_qos.in_vbr_state()
        && !video_qos.latest_quality().is_custom()
    {
        // Now only vaapi doesn't support changing quality.
        log::info!("switch to change quality");
        bail!("SWITCH");
    }
    if client_record != video_qos.record() {
        log::info!("switch due to record changed");
        bail!("SWITCH");
    }
    if second_instant.elapsed() > Duration::from_secs(1) {
        *second_instant = Instant::now();
        video_qos.update_display_data(&name, *send_counter);
        *send_counter = 0;
    }
    if quality_changed {
        *ratio = target;
    }
    if live_quality {
        // Windows drivers can block here. Keep the shared controller
        // available to connection feedback while setting the bitrate.
        #[cfg(windows)]
        drop(video_qos);
        let change = crate::video_timing::start();
        let bitrate = if let Some(encoder) = encoder {
            allow_err!(encoder.set_quality(target));
            encoder.bitrate()
        } else {
            #[cfg(all(windows, feature = "vram"))]
            {
                let EncoderCfg::VRAM(v) = cfg else {
                    bail!("SWITCH");
                };
                VRamEncoder::bitrate(v.feature.data_format, v.width, v.height, target)
            }
            #[cfg(not(all(windows, feature = "vram")))]
            bail!("SWITCH")
        };
        let elapsed_us = change.map(|t| t.elapsed().as_micros()).unwrap_or_default();
        #[cfg(windows)]
        let mut video_qos = VIDEO_QOS.lock().unwrap();
        video_qos.store_bitrate(bitrate);
        crate::video_timing::metric(format_args!(
            "quality ratio={target:.3} actual_kbps={bitrate} motion={_busy} change_us={elapsed_us}"
        ));
    }
    Ok(limits.is_some())
}

pub fn set_take_screenshot(source: VideoSource, display_idx: usize, sid: String, tx: Sender) {
    SCREENSHOTS.lock().unwrap().insert(
        (source, display_idx),
        Screenshot {
            sid,
            tx,
            restore_vram: false,
        },
    );
}

// We need to this function, because the `stride` may be larger than `width * 4`.
fn get_rgba_from_pixelbuf<'a>(pixbuf: &scrap::PixelBuffer<'a>) -> ResultType<Vec<u8>> {
    let w = pixbuf.width();
    let h = pixbuf.height();
    let stride = pixbuf.stride();
    let Some(s) = stride.get(0) else {
        bail!("Invalid pixel buf stride.")
    };

    if *s == w * 4 {
        let mut rgba = vec![];
        scrap::convert(pixbuf, scrap::Pixfmt::RGBA, &mut rgba)?;
        Ok(rgba)
    } else {
        let bgra = pixbuf.data();
        let mut bit_flipped = Vec::with_capacity(w * h * 4);
        for y in 0..h {
            for x in 0..w {
                let i = s * y + 4 * x;
                bit_flipped.extend_from_slice(&[bgra[i + 2], bgra[i + 1], bgra[i], bgra[i + 3]]);
            }
        }
        Ok(bit_flipped)
    }
}

fn handle_screenshot(screenshot: Screenshot, msg: String, w: usize, h: usize, data: Vec<u8>) {
    let mut response = ScreenshotResponse::new();
    response.sid = screenshot.sid;
    if msg.is_empty() {
        if data.is_empty() {
            response.msg = "Failed to take screenshot, please try again later.".to_owned();
        } else {
            fn encode_png(width: usize, height: usize, rgba: Vec<u8>) -> ResultType<Vec<u8>> {
                let mut png = Vec::new();
                let mut encoder =
                    repng::Options::smallest(width as _, height as _).build(&mut png)?;
                encoder.write(&rgba)?;
                encoder.finish()?;
                Ok(png)
            }
            match encode_png(w as _, h as _, data) {
                Ok(png) => {
                    response.data = png.into();
                }
                Err(e) => {
                    response.msg = format!("Error encoding png: {}", e);
                }
            }
        }
    } else {
        response.msg = msg;
    }
    let mut msg_out = Message::new();
    msg_out.set_screenshot_response(response);
    if let Err(e) = screenshot
        .tx
        .send((hbb_common::tokio::time::Instant::now(), Arc::new(msg_out)))
    {
        log::error!("Failed to send screenshot, {}", e);
    }
}

#[cfg(test)]
mod tests {
    use super::refresh_allowed;

    #[cfg(windows)]
    #[test]
    fn av1_desktop_round_trip_preserves_cadence_and_content() {
        use super::*;
        use scrap::{aom::{AomDecoder, AomEncoder}, codec::EncoderApi};
        let mut encoder = AomEncoder::new(EncoderCfg::AOM(AomEncoderConfig {
            width: 2560,
            height: 1600,
            quality: 0.5,
            keyframe_interval: None,
        }), false).unwrap();
        let mut decoder = AomDecoder::new().unwrap();
        let mut yuv = vec![128; 2560 * 1600 * 3 / 2];
        for i in 0..6 {
            let pts = i * 1000 / 120;
            let shade = if i % 2 == 0 { 32 } else { 215 };
            yuv[..2560 * 1600].fill(shade);
            let packet = encoder.encode_to_message(EncodeInput::YUV(&yuv), pts).unwrap();
            let frames = &packet.av1s().frames;
            assert_eq!(frames.len(), 1);
            assert_eq!(frames[0].pts, pts);
            let image = decoder.decode(&frames[0].data).unwrap().next().unwrap();
            let img = image.inner();
            assert_eq!((img.d_w, img.d_h), (2560, 1600));
            // Read the first luma sample before the decoder can reuse this image.
            assert!(!img.planes[0].is_null());
            let first = unsafe { *img.planes[0] };
            assert!(first.abs_diff(shade) < 15);
        }
    }

    #[test]
    fn feedback_worker_handles_timeout_and_next_frame_without_stale_ids() {
        use super::*;
        let display = usize::MAX;
        let (tx, rx) = unbounded_channel();
        FRAME_FETCHED_NOTIFIERS
            .lock()
            .unwrap()
            .insert(display, (tx, Arc::new(TokioMutex::new(rx))));
        let mut controller = VideoFrameController::new(display);
        controller.send_conn_ids.insert(7);
        let rt = tokio::runtime::Builder::new_current_thread()
            .enable_time()
            .build()
            .unwrap();
        let mut fetched = HashSet::new();
        for id in [Some(7), None, Some(9)] {
            fetched.clear();
            if let Some(id) = id {
                controller.send_conn_ids = HashSet::from([id]);
                notify_video_frame_fetched(display, id, None);
            }
            rt.block_on(controller.try_wait_next(&mut fetched, 5));
            assert_eq!(fetched, id.into_iter().collect::<HashSet<_>>());
        }
        FRAME_FETCHED_NOTIFIERS.lock().unwrap().remove(&display);
    }

    #[test]
    fn refresh_waits_for_hw_encoder_warmup() {
        // Deferred on macOS only; everywhere else a refresh is always allowed.
        assert_eq!(
            refresh_allowed(false, false, false),
            !cfg!(target_os = "macos")
        );
        assert!(refresh_allowed(false, true, false));
        assert!(refresh_allowed(false, false, true));
        // Nothing fed yet: no warm-up to lose, and a refresh can restart a stalled capturer.
        assert!(refresh_allowed(true, false, false));
    }
}
