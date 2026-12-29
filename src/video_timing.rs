//! Local monotonic timings only. Enable with RUST_LOG=info,rustreach_video=trace.
//! No frame contents, peer identifiers or clock comparisons between computers.
use hbb_common::log;
use std::time::{Duration, Instant};

#[cfg(all(windows, feature = "perf-diagnostics"))]
mod diagnostic;
#[cfg(all(windows, feature = "perf-diagnostics"))]
pub(crate) mod session;

pub(crate) fn testing() -> bool {
    #[cfg(all(windows, feature = "perf-diagnostics"))]
    return diagnostic::active();
    #[cfg(not(all(windows, feature = "perf-diagnostics")))]
    false
}

pub(crate) fn metric(_row: std::fmt::Arguments<'_>) {
    #[cfg(all(windows, feature = "perf-diagnostics"))]
    diagnostic::send(_row);
}

pub(crate) fn enabled() -> bool {
    testing() || log::log_enabled!(target: "rustreach_video", log::Level::Trace)
}

pub(crate) fn start() -> Option<Instant> {
    enabled().then(Instant::now)
}

// No packet data or user input is logged. Time spent inside a selected
// branch is distinct from waiting for the transport to return a packet.
pub(crate) struct BranchTimer(&'static str, Instant);

pub(crate) fn branch(label: &'static str) -> Option<BranchTimer> {
    testing().then(|| BranchTimer(label, Instant::now()))
}

impl Drop for BranchTimer {
    fn drop(&mut self) {
        let elapsed = self.1.elapsed();
        if elapsed >= Duration::from_millis(40) {
            metric(format_args!("io_slow branch={} elapsed_us={}", self.0, elapsed.as_micros()));
        }
    }
}

pub(crate) struct Samples {
    stage: &'static str,
    window: Option<Instant>,
    micros: Vec<u64>,
}

impl Samples {
    pub(crate) fn new(stage: &'static str) -> Self {
        Self {
            stage,
            window: None,
            micros: Vec::new(),
        }
    }

    pub(crate) fn finish(&mut self, started: Option<Instant>) {
        if let Some(t) = started {
            self.record(t.elapsed());
        }
    }

    pub(crate) fn record(&mut self, elapsed: Duration) {
        let now = Instant::now();
        let start = *self.window.get_or_insert(now);
        self.micros.push(elapsed.as_micros() as u64);
        if self.micros.len() >= 600 || now.duration_since(start) >= Duration::from_secs(5) {
            self.report();
        }
    }

    fn report(&mut self) {
        if self.micros.is_empty() {
            return;
        }
        let n = self.micros.len();
        let (median, p95, max) = summarize(&mut self.micros);
        log::trace!(target: "rustreach_video",
            "video_timing stage={} samples={} p50_us={} p95_us={} max_us={}",
            self.stage, n, median, p95, max);
        metric(format_args!("timing stage={} samples={n} p50_us={median} p95_us={p95} max_us={max}", self.stage));
        self.micros.clear();
        self.window = None;
    }
}

impl Drop for Samples {
    fn drop(&mut self) {
        self.report();
    }
}

fn summarize(values: &mut [u64]) -> (u64, u64, u64) {
    values.sort_unstable();
    let n = values.len();
    (
        values[(n - 1) / 2],
        values[(95 * n - 1) / 100],
        values[n - 1],
    )
}

// One clock, consecutive fresh desktop outputs only. Never log frame contents.
#[cfg(all(windows, feature = "vram"))]
#[derive(Default)]
pub(crate) struct FrameBudget {
    pub preflight: Duration,
    pub empty: Duration,
    pub sleep: Duration,
    pub oversleep: Duration,
    total: Duration,
    prepare: Duration,
    codec: Duration,
    frames: u32,
    polls: u64,
    late: u32,
    slow_codec: u32,
    stalls: u32,
}

#[cfg(all(windows, feature = "vram"))]
impl FrameBudget {
    pub fn frame(&mut self, gap: Duration, period: Duration, prepare: Duration,
                 codec: Duration, polls: u32) {
        self.frames += 1;
        self.total += gap;
        self.prepare += prepare;
        self.codec += codec;
        self.polls += u64::from(polls);
        self.late += u32::from(gap > period);
        self.slow_codec += u32::from(codec > period);
        self.stalls += u32::from(gap >= Duration::from_millis(50));
        if self.total >= Duration::from_secs(5) {
            metric(format_args!(
                "frame_budget frames={} total_us={} prepare_us={} codec_us={} empty_us={} sleep_us={} oversleep_us={} polls={} late={} slow_codec={} stalls={} preflight_us={}",
                self.frames, self.total.as_micros(), self.prepare.as_micros(), self.codec.as_micros(),
                self.empty.as_micros(), self.sleep.as_micros(), self.oversleep.as_micros(),
                self.polls, self.late, self.slow_codec, self.stalls, self.preflight.as_micros()
            ));
            *self = Self::default();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    #[cfg(all(windows, feature = "vram"))]
    fn frame_budget_counts_and_resets() {
        let mut b = FrameBudget::default();
        let ms = Duration::from_millis;
        b.frame(ms(50), ms(10), ms(2), ms(10), 2);
        b.frame(ms(15), ms(10), ms(1), ms(11), 0);
        assert_eq!((b.frames, b.polls, b.late, b.slow_codec, b.stalls), (2, 2, 2, 1, 1));
        b.frame(ms(4935), ms(10), ms(1), ms(1), 1);
        assert_eq!((b.frames, b.polls, b.total), (0, 0, Duration::ZERO));
    }

    #[test]
    fn tail_reports_spikes_without_skewing_median() {
        let mut times: Vec<_> = (1..=99).rev().collect();
        times.push(80_000);
        assert_eq!(summarize(&mut times), (50, 95, 80_000));
        assert_eq!(summarize(&mut [0]), (0, 0, 0));
    }

    #[test]
    fn disabled_timer_is_empty_and_batches_are_bounded() {
        let mut samples = Samples::new("fixture");
        samples.finish(None);
        assert_eq!(samples.micros.capacity(), 0);
        for _ in 0..600 {
            samples.record(Duration::from_micros(125));
        }
        assert!(samples.micros.is_empty());
        assert!(samples.window.is_none());
    }
}
