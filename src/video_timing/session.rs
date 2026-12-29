//! Windows desktop performance summaries. No packet, input or peer data on disk.
use base::message_proto::{RrVideoStats, TestDelay};
use scrap::CodecFormat;
use std::{
    collections::VecDeque,
    fs,
    io::{self, Write},
    path::Path,
    time::{Duration, Instant},
};

#[derive(Default)]
struct Summary {
    samples: usize,
    total: usize,
    peak: usize,
    below: usize,
}

#[derive(Default)]
struct Report {
    checkpoint: Checkpoint,
    rows: VecDeque<String>,
    summary: [Summary; 6],
    active_low: usize,
    capped: usize,
    queued: usize,
    slow_codec: usize,
    feedback: usize,
}

const SCENES: [&str; 6] = ["拖动", "滚动", "疑似静止", "其他", "发送", "对端"];
impl Report {
    fn record(
        &mut self,
        scene: usize,
        fps: usize,
        target: usize,
        details: std::fmt::Arguments<'_>,
    ) {
        let s = &mut self.summary[scene];
        s.samples += 1;
        s.total += fps;
        s.peak = s.peak.max(fps);
        let low = scene != 2 && fps * 5 < target * 4;
        s.below += usize::from(low);
        if self.rows.len() == 600 {
            self.rows.pop_front();
        }
        self.rows.push_back(format!(
            "{} {} {} {} {} {}",
            hbb_common::get_time(),
            SCENES[scene],
            fps,
            target,
            if low { "偏低" } else { "-" },
            details
        ));
    }

    fn render(&self, heading: &str) -> String {
        let mut text=format!("RustReach 本地性能摘要  {heading}\n偏低表示低于目标的 80%，静止或内容变化少也会少发帧。拖动指按住左键移动。\n");
        for (scene, s) in SCENES.iter().zip(&self.summary) {
            if s.samples > 0 {
                text.push_str(&format!(
                    "{scene} 采样 {} 平均 {:.1} FPS 峰值 {} FPS 偏低 {} 次\n",
                    s.samples,
                    s.total as f64 / s.samples as f64,
                    s.peak,
                    s.below
                ));
            }
        }
        if self.active_low > 0 {
            text.push_str(&format!("拖动或滚动偏低 {} 次，其中自动上限低于设置 {} 次，采样时仍有排队 {} 次。分类可能重叠。\n",self.active_low,self.capped,self.queued));
        }
        if self.summary[4].samples > 0 {
            text.push_str(&format!("前台平均编码超出单帧预算 {} 次，等待发送反馈峰值超出单帧预算 {} 次。反馈等待不等于网络延迟。\n",self.slow_codec,self.feedback));
        }
        text.push_str("最近 600 条，时间为本机 Unix 毫秒。耗时单位为微秒，缺失值用 - 表示。\n时间 场景 FPS 目标 状态 ");
        text.push_str(if self.summary[4].samples>0 {
            "采集成功数 空采集数 成功采集平均等待 编码平均 编码最大 编码前排队最大 发送反馈等待最大 GPU跨线程 后台 QSV模式 转换调用平均 提交平均 取包平均\n"
        } else {
            "屏幕 编码 连接 自动上限 解码平均 队列 网络毫秒 目标kbps\n"
        });
        for row in &self.rows {
            text.push_str(row);
            text.push('\n');
        }
        text
    }

    fn save(&mut self, heading: &str, final_save: bool) {
        let now = Instant::now();
        if self.rows.is_empty() || !self.checkpoint.ready(now, final_save) {
            return;
        }
        let root = hbb_common::config::Config::log_path();
        if root.is_absolute() {
            let path = root.join("performance").join(&self.checkpoint.name);
            self.checkpoint
                .write(path, self.render(heading), final_save);
        }
    }
}

const RECEIVER: &str = "控制端，FPS 按成功解码统计";
const INTERVAL: Duration = Duration::from_secs(30);

struct Checkpoint {
    name: String,
    last: Instant,
    worker: Option<std::thread::JoinHandle<()>>,
}

impl Default for Checkpoint {
    fn default() -> Self {
        Self {
            name: format!(
                "rr-video-{}-{}-{}.txt",
                hbb_common::get_time(),
                std::process::id(),
                uuid::Uuid::new_v4().as_u128() as u64
            ),
            last: Instant::now(),
            worker: None,
        }
    }
}

impl Checkpoint {
    fn ready(&mut self, now: Instant, final_save: bool) -> bool {
        if !final_save
            && (now.duration_since(self.last) < INTERVAL
                || self.worker.as_ref().is_some_and(|w| !w.is_finished()))
        {
            return false;
        }
        // Only teardown can wait for an outstanding write. Never let an older
        // snapshot overwrite the final rows.
        if let Some(worker) = self.worker.take() {
            let _ = worker.join();
        }
        self.last = now;
        true
    }

    fn write(&mut self, path: std::path::PathBuf, text: String, final_save: bool) {
        let persist = move || {
            if let Err(e) = save(&path, &text) {
                hbb_common::log::warn!("Performance report unavailable: {:?}", e.kind());
            }
        };
        if final_save {
            persist();
        } else {
            match std::thread::Builder::new()
                .name("video-report".into())
                .spawn(persist)
            {
                Ok(worker) => self.worker = Some(worker),
                Err(e) => hbb_common::log::warn!("Performance worker unavailable: {:?}", e.kind()),
            }
        }
    }
}

fn save(path: &Path, text: &str) -> io::Result<()> {
    let dir = path.parent().ok_or(io::ErrorKind::InvalidInput)?;
    fs::create_dir_all(dir)?;
    let tmp = path.with_extension("tmp");
    let mut file = fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(&tmp)?;
    let result = file.write_all(text.as_bytes());
    drop(file);
    if let Err(e) = result.and_then(|_| fs::rename(&tmp, path)) {
        let _ = fs::remove_file(tmp);
        return Err(e);
    }
    // Rotate only this module's own generated files.
    let mut files: Vec<_> = fs::read_dir(dir)?
        .flatten()
        .filter(|e| {
            let name = e.file_name();
            let Some(body) = name
                .to_str()
                .and_then(|s| s.strip_prefix("rr-video-"))
                .and_then(|s| s.strip_suffix(".txt"))
            else {
                return false;
            };
            body.split('-').count() == 3
                && body.split('-').all(|x| x.parse::<u64>().is_ok())
                && e.file_type().is_ok_and(|t| t.is_file())
        })
        .map(|e| e.path())
        .collect();
    files.sort_by_cached_key(|p| p.metadata().and_then(|m| m.modified()).ok());
    for old in files.iter().rev().skip(20) {
        use std::io::Read;
        let mut prefix = [0; 10];
        if fs::File::open(old)
            .and_then(|mut f| f.read_exact(&mut prefix))
            .is_ok()
            && &prefix == b"RustReach "
        {
            let _ = fs::remove_file(old);
        }
    }
    Ok(())
}

#[derive(Default)]
pub(crate) struct Receiver {
    report: Report,
    pending: Option<(Instant, RrVideoStats)>,
    last_reply: Option<Instant>,
    held: bool,
    drag: bool,
    scroll: bool,
    network: Option<(Instant, u32, u32)>,
}

impl Receiver {
    pub fn clear_pending(&mut self) {
        self.pending = None;
    }

    pub fn reply(&mut self, t: &mut TestDelay) {
        t.video_stats = Default::default();
        if !std::mem::take(&mut t.request_video_stats)
            || t.from_client
            || self
                .last_reply
                .is_some_and(|at| at.elapsed() < Duration::from_millis(800))
        {
            return;
        }
        if let Some((at, sample)) = self.pending.take() {
            if at.elapsed() < Duration::from_secs(2) {
                t.video_stats = Some(sample).into();
                self.last_reply = Some(Instant::now());
            }
        }
    }

    pub fn pointer(&mut self, mask: i32) {
        use crate::common::input::*;
        match mask & MOUSE_TYPE_MASK {
            MOUSE_TYPE_DOWN if mask >> 3 == MOUSE_BUTTON_LEFT => self.held = true,
            MOUSE_TYPE_UP if mask >> 3 == MOUSE_BUTTON_LEFT => self.held = false,
            MOUSE_TYPE_MOVE | MOUSE_TYPE_MOVE_RELATIVE if self.held => self.drag = true,
            MOUSE_TYPE_WHEEL | MOUSE_TYPE_TRACKPAD => self.scroll = true,
            _ => {}
        }
    }
    pub fn network(&mut self, ms: u32, kbps: u32) {
        self.network = Some((Instant::now(), ms, kbps));
    }
    pub fn sample(
        &mut self,
        display: usize,
        codec: CodecFormat,
        direct: bool,
        fps: usize,
        target: usize,
        cap: Option<usize>,
        decode: Option<u64>,
        queue: usize,
    ) {
        self.pending = Some((
            Instant::now(),
            RrVideoStats {
                display: display as u32,
                fps: fps as u32,
                target: target as u32,
                cap: cap.unwrap_or_default() as u32,
                decode_us_plus_one: decode.map_or(0, |v| v.min(10_000_000) as u32 + 1),
                queue: queue as u32,
                codec: match codec {
                    CodecFormat::VP8 => 1,
                    CodecFormat::VP9 => 2,
                    CodecFormat::AV1 => 3,
                    CodecFormat::H264 => 4,
                    CodecFormat::H265 => 5,
                    _ => 0,
                },
                direct,
                ..Default::default()
            },
        ));
        let scene = if self.drag {
            0
        } else if self.scroll {
            1
        } else if fps <= 5 && queue == 0 {
            2
        } else {
            3
        };
        if scene < 2 && fps * 5 < target * 4 {
            self.report.active_low += 1;
            self.report.capped += usize::from(cap.is_some_and(|v| v < target));
            self.report.queued += usize::from(queue > 0);
        }
        let net = match self.network {
            Some((t, ms, kbps)) if t.elapsed() < Duration::from_secs(5) => format!("{ms} {kbps}"),
            _ => "- -".into(),
        };
        self.report.record(
            scene,
            fps,
            target,
            format_args!(
                "{display} {codec:?} {} {} {} {queue} {net}",
                if direct { "直连" } else { "中转" },
                cap.map_or("-".into(), |v| v.to_string()),
                decode.map_or("-".into(), |v| v.to_string())
            ),
        );
    }
    pub fn tick(&mut self) {
        self.report.save(RECEIVER, false);
        self.drag = false;
        self.scroll = false;
    }
}
const VIEWER: &str = "被控端收到的控制端统计，按本机回包时间记录，网络和目标码率取本机值";
#[derive(Default)]
pub(crate) struct Viewer(Report);

impl Viewer {
    pub fn receive(&mut self, v: &RrVideoStats, delay: u32, bitrate: u32) {
        let Some(codec) = ["Unknown", "VP8", "VP9", "AV1", "H264", "H265"]
            .get(v.codec as usize)
            .copied()
        else {
            return;
        };
        if v.display > 255
            || v.fps > 1000
            || !(1..=1000).contains(&v.target)
            || v.cap > 1000
            || v.queue > 65535
            || v.decode_us_plus_one > 10_000_001
        {
            return;
        }
        self.0.record(
            5,
            v.fps as usize,
            v.target as usize,
            format_args!(
                "{} {codec} {} {} {} {} {delay} {bitrate}",
                v.display,
                if v.direct { "直连" } else { "中转" },
                if v.cap == 0 {
                    "-".into()
                } else {
                    v.cap.to_string()
                },
                v.decode_us_plus_one
                    .checked_sub(1)
                    .map_or("-".into(), |x| x.to_string()),
                v.queue
            ),
        );
        self.0.save(VIEWER, false);
    }
}

impl Drop for Viewer {
    fn drop(&mut self) {
        self.0.save(VIEWER, true);
    }
}

impl Drop for Receiver {
    fn drop(&mut self) {
        self.report.save(RECEIVER, true);
    }
}

#[cfg(feature = "vram")]
#[derive(Default)]
pub(crate) struct Sender {
    qsv: (usize, Duration, u64, u64, i32),
    report: Report,
    pub heading: String,
    start: Option<Instant>,
    pub captures: usize,
    pub empty: usize,
    pub wait: Duration,
    pub feedback: Duration,
    pub queue: Duration,
    output: usize,
    cost: Duration,
    peak: Duration,
}

#[cfg(feature = "vram")]
impl Sender {
    pub fn qsv_cost(
        &mut self,
        count: usize,
        prepare: Duration,
        submit: u64,
        packet: u64,
        mode: i32,
    ) {
        self.qsv.0 += count;
        self.qsv.1 += prepare;
        self.qsv.2 += submit;
        self.qsv.3 += packet;
        self.qsv.4 = mode;
    }
    pub fn encoded(&mut self, n: usize, cost: Duration, peak: Duration) {
        self.output += n;
        self.cost += cost;
        self.peak = self.peak.max(peak);
    }
    pub fn tick(&mut self, period: Duration, threaded: bool, background: bool) {
        let now = Instant::now();
        let dt = now.duration_since(*self.start.get_or_insert(now));
        if dt < Duration::from_secs(1) {
            return;
        }
        let fps = (self.output as f64 / dt.as_secs_f64()).round() as usize;
        let target = (1.0 / period.as_secs_f64().max(0.001)).round() as usize;
        if !background {
            self.report.slow_codec += usize::from(
                self.output > 0 && self.cost > period.saturating_mul(self.output as u32),
            );
            self.report.feedback += usize::from(self.feedback > period);
        }
        let mean = |t: Duration, n: usize| {
            t.as_micros()
                .checked_div(n as u128)
                .map_or("-".into(), |x| x.to_string())
        };
        let (n, prepare, submit, packet, mode) = std::mem::take(&mut self.qsv);
        let stages = if n > 0 {
            format!(
                "{mode} {} {} {}",
                mean(prepare, n),
                submit / n as u64,
                packet / n as u64
            )
        } else {
            "- - - -".into()
        };
        self.report.record(
            4,
            fps,
            target,
            format_args!(
                "{} {} {} {} {} {} {} {} {} {stages}",
                self.captures,
                self.empty,
                mean(self.wait, self.captures),
                mean(self.cost, self.output),
                self.peak.as_micros(),
                self.queue.as_micros(),
                self.feedback.as_micros(),
                threaded,
                background
            ),
        );
        self.report.save(&self.heading, false);
        self.start = Some(now);
        self.captures = 0;
        self.empty = 0;
        self.output = 0;
        self.queue = Duration::ZERO;
        self.feedback = Duration::ZERO;
        self.wait = Duration::ZERO;
        self.cost = Duration::ZERO;
        self.peak = Duration::ZERO;
    }
}
#[cfg(feature = "vram")]
impl Drop for Sender {
    fn drop(&mut self) {
        self.report.save(&self.heading, true);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn live_report_replaces_one_file_and_final_save_wins() {
        let mut c = Checkpoint::default();
        let dir = std::env::temp_dir().join(&c.name);
        let path = dir.join(&c.name);
        let start = c.last;
        assert!(!c.ready(start + Duration::from_secs(29), false));
        assert!(c.ready(start + INTERVAL, false));
        c.write(path.clone(), "first".into(), false);
        c.worker.take().unwrap().join().unwrap();
        assert_eq!(fs::read_to_string(&path).unwrap(), "first");
        assert!(!c.ready(start + Duration::from_secs(59), false));
        assert!(c.ready(start + INTERVAL * 2, false));
        c.write(path.clone(), "second".into(), false);
        assert!(c.ready(start + INTERVAL * 2, true));
        assert_eq!(fs::read_to_string(&path).unwrap(), "second");
        c.write(path.clone(), "final".into(), true);
        assert_eq!(fs::read_to_string(&path).unwrap(), "final");
        assert_eq!(fs::read_dir(&dir).unwrap().count(), 1);
        fs::remove_file(path).unwrap();
        fs::remove_dir(dir).unwrap();
    }

    #[test]
    fn viewer_roundtrip_is_opt_in_and_single_use() {
        use hbb_common::protobuf::Message;
        let mut r = Receiver::default();
        r.sample(0, CodecFormat::H264, true, 52, 120, Some(60), Some(2500), 2);
        r.report.rows.clear();
        let mut t = TestDelay::default();
        r.reply(&mut t);
        assert!(t.video_stats.is_none());
        t.request_video_stats = true;
        r.reply(&mut t);
        let wire = t.write_to_bytes().unwrap();
        let parsed = TestDelay::parse_from_bytes(&wire).unwrap();
        let mut viewer = Viewer::default();
        viewer.receive(parsed.video_stats.as_ref().unwrap(), 13, 4800);
        let text = std::mem::take(&mut viewer.0).render(VIEWER);
        assert!(text.contains("对端 52 120 偏低 0 H264 直连 60 2500 2 13 4800"));
        t.request_video_stats = true;
        r.last_reply = None;
        r.reply(&mut t);
        assert!(t.video_stats.is_none());
    }

    #[test]
    fn viewer_ignores_stale_and_malformed_samples() {
        let mut r = Receiver::default();
        let mut t = TestDelay {
            request_video_stats: true,
            ..Default::default()
        };
        r.pending = Some((
            Instant::now() - Duration::from_secs(3),
            RrVideoStats::default(),
        ));
        r.reply(&mut t);
        assert!(t.video_stats.is_none());
        let mut viewer = Viewer::default();
        viewer.receive(
            &RrVideoStats {
                target: 120,
                queue: u32::MAX,
                ..Default::default()
            },
            1,
            1,
        );
        assert!(viewer.0.rows.is_empty());
    }

    #[test]
    fn active_and_quiet_windows_are_not_confused() {
        use crate::common::input::*;
        let mut r = Receiver::default();
        r.pointer((MOUSE_BUTTON_LEFT << 3) | MOUSE_TYPE_DOWN);
        r.pointer(MOUSE_TYPE_MOVE);
        r.network(12, 1399);
        r.sample(0, CodecFormat::H265, true, 52, 120, Some(60), Some(2500), 2);
        r.tick();
        r.pointer((MOUSE_BUTTON_LEFT << 3) | MOUSE_TYPE_UP);
        r.pointer(MOUSE_TYPE_WHEEL);
        r.sample(
            0,
            CodecFormat::H265,
            true,
            110,
            120,
            Some(120),
            Some(2500),
            0,
        );
        r.tick();
        r.sample(0, CodecFormat::H265, true, 0, 120, None, None, 0);
        let report = std::mem::take(&mut r.report).render("控制端");
        assert!(report.contains("拖动 52 120 偏低 0 H265 直连 60 2500 2 12 1399"));
        assert!(report.contains("滚动 110 120 -"));
        assert!(report.contains("疑似静止 0 120 -"));
        assert!(report.contains("自动上限低于设置 1 次，采样时仍有排队 1 次"));
    }

    #[cfg(feature = "vram")]
    #[test]
    fn encoder_and_feedback_budgets_are_distinct() {
        let mut r = Sender::default();
        r.start = Some(Instant::now() - Duration::from_secs(1));
        r.qsv_cost(2, Duration::from_micros(600), 4000, 18000, 1);
        r.encoded(2, Duration::from_millis(23), Duration::from_millis(15));
        r.feedback = Duration::from_millis(3);
        r.tick(Duration::from_millis(10), true, false);
        let report = std::mem::take(&mut r.report).render("发送端");
        assert!(report.contains("平均编码超出单帧预算 1 次，等待发送反馈峰值超出单帧预算 0 次"));
        assert!(report.contains("11500 15000 0 3000 true false 1 300 2000 9000"));
    }

    #[test]
    fn bounded_reports_keep_summary_and_unrelated_files() {
        let mut r = Report::default();
        for _ in 0..605 {
            r.record(1, 50, 120, format_args!("test"));
        }
        let text = r.render("控制端");
        assert!(text.contains("滚动 采样 605"));
        assert_eq!(text.matches("50 120 偏低").count(), 600);
        let dir = std::env::temp_dir().join(format!(
            "rr-session-{}-{}",
            std::process::id(),
            hbb_common::get_time()
        ));
        fs::create_dir(&dir).unwrap();
        let other = dir.join("rr-video-0-0-0.txt");
        fs::write(&other, "unrelated file").unwrap();
        for _ in 0..22 {
            save(&dir.join(Checkpoint::default().name), &text).unwrap();
        }
        assert_eq!(fs::read_to_string(&other).unwrap(), "unrelated file");
        assert_eq!(fs::read_dir(&dir).unwrap().count(), 21);
        for file in fs::read_dir(&dir).unwrap() {
            fs::remove_file(file.unwrap().path()).unwrap();
        }
        fs::remove_dir(dir).unwrap();
    }
}
