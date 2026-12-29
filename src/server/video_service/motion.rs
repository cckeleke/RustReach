//! Measure sustained frame costs without restarting the stream.
use std::time::{Duration, Instant};

// One short lease for the single viewer whose Intel capture device is overloaded.
// No persistent setting, and no lock held while receiving input or encoding.
static DRAG_PRESSURE: std::sync::Mutex<Option<(i32, Instant, Duration)>> =
    std::sync::Mutex::new(None);

pub(in crate::server) fn pace_drag(id: i32) -> Duration {
    DRAG_PRESSURE
        .lock()
        .ok()
        .and_then(|slot| *slot)
        .filter(|(peer, until, _)| *peer == id && Instant::now() < *until)
        .map(|(_, _, interval)| interval)
        .unwrap_or_default()
}

#[derive(Default)]
pub(super) struct DragPressure {
    peer: Option<i32>,
    last: Option<Duration>,
    recent: u8,
    overruns: u8,
    hold_until: Duration,
    period: Duration,
    active: bool,
    timing: ReleaseTiming,
    high_costs: u8,
    high_pressure: bool,
}

// Compare two ways of handing a scaled desktop back to DXGI. Updating the
// desktop during encode may help, but it can also contend with the encoder.
// One trial per viewer/target. Never queue a second texture on this device.
#[derive(Default)]
struct ReleaseTiming {
    samples: [u64; 24],
    count: usize,
    deferred: bool,
}

impl ReleaseTiming {
    // At high targets bracket the deferred samples with early samples.
    // This reduces bias when GPU load rises throughout the short trial.
    fn early(&self, high: bool) -> bool {
        if high && self.count < 24 {
            return self.count < 6 || self.count >= 18;
        }
        self.count < 12 || (self.count == 24 && !self.deferred)
    }

    fn record(&mut self, gap: Duration, high: bool) -> Option<(u64, u64)> {
        if self.count == 24 {
            return None;
        }
        let index = match (high, self.count) {
            (true, 6..=17) => self.count + 6,
            (true, 18..=23) => self.count - 12,
            _ => self.count,
        };
        self.samples[index] = gap.as_micros() as u64;
        self.count += 1;
        if self.count != 24 {
            return None;
        }
        let (early, deferred) = self.samples.split_at_mut(12);
        early.sort_unstable();
        deferred.sort_unstable();
        // A single spike must not flip the policy. Require a median gain
        // of at least 10% with no regression in the second slowest frame.
        let a = (early[5] + early[6]) / 2;
        let b = (deferred[5] + deferred[6]) / 2;
        self.deferred = if high {
            // Holding the desktop until the next capture avoids concurrent
            // updates. Overlap only if it demonstrably helps under load.
            !(a * 10 <= b * 9 && early[10] <= deferred[10])
        } else {
            b * 10 <= a * 9 && deferred[10] <= early[10]
        };
        Some((a, b))
    }
}

fn high_target(period: Duration) -> bool {
    period <= Duration::from_micros(11_112) // 90 FPS and above
}

impl DragPressure {
    fn release_pressure(&self) -> bool {
        if high_target(self.period) {
            // Finish the bounded comparison even if one mode clears pressure.
            self.high_pressure || (1..24).contains(&self.timing.count)
        } else {
            self.active
        }
    }

    pub(super) fn release_early(&self, now: Duration, period: Duration) -> bool {
        self.overlap(now, period) && self.timing.early(high_target(period))
    }

    pub(super) fn sample_release(
        &mut self,
        peer: Option<i32>,
        now: Duration,
        period: Duration,
        early: bool,
    ) -> Option<(u64, u64, bool)> {
        if peer.is_none() || self.peer != peer || self.period != period {
            self.timing = ReleaseTiming::default();
            return None;
        }
        if self.timing.count == 24 {
            return None;
        }
        // A faster second group may clear pressure before the trial ends.
        let gap = now.saturating_sub(self.last?);
        if gap >= Duration::from_millis(180)
            || (self.timing.early(high_target(period)) && !self.release_pressure())
            || early != self.timing.early(high_target(period))
        {
            self.timing.count = 0;
            return None;
        }
        self.timing
            .record(gap, high_target(period))
            .map(|(a, b)| (a, b, self.timing.deferred))
    }

    pub(super) fn overlap(&self, now: Duration, period: Duration) -> bool {
        self.release_pressure()
            && self.period == period
            && self
                .last
                .is_some_and(|last| now.saturating_sub(last) < Duration::from_millis(180))
    }

    pub(super) fn observe(
        &mut self,
        peer: Option<i32>,
        now: Duration,
        cost: Duration,
        prepare: Duration,
        period: Duration,
    ) {
        if self.period != period || self.peer != peer {
            self.timing = ReleaseTiming::default();
        }
        if self.period != period
            || self.peer != peer
            || self
                .last
                .is_some_and(|t| now.saturating_sub(t) >= Duration::from_millis(180))
        {
            self.high_costs = 0;
            self.high_pressure = false;
            self.recent = 0;
            self.overruns = 0;
            self.hold_until = Duration::ZERO;
            self.active = false;
            self.period = period;
            if let Ok(mut slot) = DRAG_PRESSURE.lock() {
                if slot.as_ref().map(|s| s.0) == self.peer {
                    *slot = None;
                }
            }
        }
        self.peer = peer;
        self.last = Some(now);
        let Some(id) = peer else { return };
        // High-rate desktops can miss several ticks below the old 18 ms floor.
        if high_target(period) {
            self.high_costs = (self.high_costs << 1) | u8::from(cost >= Duration::from_millis(12));
            let high = self.high_costs.count_ones();
            self.high_pressure = high >= 5 || (self.high_pressure && high >= 3);
        }
        let slow = cost >= period.max(Duration::from_millis(18));
        self.recent = (self.recent << 1) | u8::from(slow);
        let count = self.recent.count_ones();
        // Hysteresis avoids toggling after a single fast or slow frame.
        self.active = count >= 5 || (self.active && count >= 3);
        // Keep DXGI release tied to codec pressure alone. When capture and
        // encoding together miss the deadline, reduce only redundant window
        // redraws. A long wait for an idle desktop must not qualify by itself.
        let budget = period.max(Duration::from_millis(18));
        let late = cost >= budget * 2 / 3 && cost + prepare >= budget + Duration::from_millis(1);
        self.overruns = (self.overruns << 1) | u8::from(late);
        if self.overruns.count_ones() >= 5 {
            self.hold_until = now + Duration::from_millis(400);
        }
        let sustained = now < self.hold_until;
        if let Ok(mut slot) = DRAG_PRESSURE.lock() {
            if sustained || self.active || self.high_pressure {
                let interval = Duration::from_micros(match count {
                    // Match VideoQoS::spf only at the measured 45 fps operating point.
                    // Avoid extra redraws without coupling input to a blocked capture thread.
                    _ if sustained && period == Duration::from_secs_f32(1.0 / 45.0) => 22_222,
                    _ if sustained => 16_667,
                    // Confirmed window moves only. Coalesce excess redraws
                    // while encoding is over budget. Never delay the first point.
                    _ if self.high_pressure => 16_667,
                    7..=8 => 16_667,
                    5..=6 => 12_500,
                    _ => 8_333,
                });
                *slot = Some((id, Instant::now() + Duration::from_millis(180), interval));
            } else if slot.as_ref().map(|s| s.0) == Some(id) {
                *slot = None;
            }
        }
    }
}

// QSV owns its converted NV12 surface. Releasing DXGI before encode lets
// Windows accumulate updates concurrently; holding it avoids GPU contention.
// Measure from one blit to the next, attributing the gap to the prior choice.
#[derive(Default)]
pub(super) struct DirectOverlap {
    trial: ReleaseTiming,
    previous: Option<(Duration, Duration)>,
    complete: bool,
}

impl DirectOverlap {
    pub(super) fn early(&mut self, now: Duration, period: Duration) -> bool {
        if !high_target(period) {
            self.previous = None;
            return true;
        }
        if self.complete {
            return self.trial.early(true);
        }
        if let Some((last, prior)) = self.previous.replace((now, period)) {
            let gap = now.saturating_sub(last);
            if prior != period || gap >= Duration::from_millis(100) {
                self.trial = ReleaseTiming::default();
            } else if let Some((a, b)) = self.trial.record(gap, true) {
                // Keep the original path on ties. Require both throughput
                // and tail latency to support changing the release point.
                self.trial.deferred =
                    b * 10 <= a * 9 && self.trial.samples[22] <= self.trial.samples[10];
                self.complete = true;
                crate::video_timing::metric(format_args!(
                    "dxgi_trial early_gap_us={a} late_gap_us={b} deferred={}",
                    self.trial.deferred
                ));
            }
        } else {
            self.trial = ReleaseTiming::default();
        }
        self.trial.early(true)
    }
}

#[derive(Default)]
pub(super) struct Motion {
    costs: Vec<u64>,
    warm: usize,
    slow: bool,
    last: Option<Duration>,
    first: Duration,
    period: Duration,
    gap_us: u64,
}

impl Motion {
    pub(super) fn busy(&mut self, now: Duration) -> bool {
        if self.last.map_or(false, |t| {
            now.saturating_sub(t) >= Duration::from_millis(180)
        }) {
            self.costs.clear();
            self.slow = false;
            self.last = None;
        }
        self.slow
    }

    pub(super) fn frame(&mut self, now: Duration, cost: Duration, period: Duration) -> Option<u64> {
        self.busy(now);
        self.last = Some(now);
        if self.warm < 8 {
            self.warm += 1;
            return None;
        }
        if self.period != period {
            self.period = period;
            self.costs.clear();
            self.slow = false;
        }
        if self.costs.is_empty() {
            self.first = now;
        }
        // Raising the FPS cap alone must not lower the balanced bitrate.
        // Keep the 30 FPS workload threshold, while honoring slower targets.
        let quality_budget = period.max(Duration::from_secs(1) / 30);
        self.costs.push(cost.as_micros() as u64);
        // React to a short scroll without waiting for a full codec comparison.
        if self.costs.len() == 8 {
            let threshold = quality_budget.as_micros() as u64 * 4 / 5;
            if self.costs.iter().filter(|&&us| us > threshold).count() >= 6 {
                self.slow = true;
            }
        }
        if self.costs.len() < 60 {
            return None;
        }
        self.gap_us = (now.saturating_sub(self.first).as_micros() / 59) as u64;
        self.costs.sort_unstable();
        let median = self.costs[29];
        self.costs.clear();
        let budget = quality_budget.as_micros() as u64;
        self.slow = median > budget * 4 / 5;
        Some(median)
    }

    pub(super) fn mean_gap_us(&self) -> u64 {
        self.gap_us
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn ms(t: u64) -> Duration {
        Duration::from_millis(t)
    }

    #[test]
    fn ignore_warmup_and_short_spikes_restore_idle() {
        let mut m = Motion::default();
        for i in 0..67 {
            assert_eq!(
                m.frame(ms(i * 50), ms(if i < 10 { 150 } else { 45 }), ms(33)),
                None
            );
        }
        assert_eq!(m.frame(ms(3350), ms(45), ms(33)), Some(45000));
        assert!(m.busy(ms(3500)));
        assert!(!m.busy(ms(3530)));
        for i in 0..100 {
            assert_eq!(m.frame(ms(4000 + i * 200), ms(50), ms(33)), None);
        }
    }
    #[test]
    fn higher_fps_does_not_lower_quality_for_the_same_workload() {
        for fps in [30, 45, 60, 120] {
            let mut m = Motion::default();
            for i in 0..68 {
                m.frame(ms(i * 26), ms(24), Duration::from_secs(1) / fps);
                assert!(!m.busy(ms(i * 26)));
            }
        }
    }

    #[test]
    fn direct_overlap_measures_previous_release_and_rejects_stalls() {
        for (late, tail, defer) in [(15, 15, true), (19, 19, false), (15, 28, false)] {
            let mut d = DirectOverlap::default();
            assert!(d.early(ms(0), ms(8)));
            assert!(d.early(ms(150), ms(8)));
            assert!(d.early(ms(160), ms(10)));
            assert_eq!(d.trial.count, 0);
            let mut now = 160;
            for i in 0..24 {
                let early = d.early(ms(now), ms(8));
                assert_eq!(early, !(6..18).contains(&i));
                now += if early {
                    20
                } else if i >= 16 {
                    tail
                } else {
                    late
                };
            }
            assert_eq!(d.early(ms(now), ms(8)), !defer);
            assert!(d.complete);
            assert!(d.early(ms(now + 100), ms(22)));
        }
    }

    #[test]
    fn high_fps_requires_a_measured_overlap_gain() {
        for (a, b, tail, winner) in [
            (24, 32, 30, true),
            (30, 32, 31, false),
            (24, 32, 40, false),
            (32, 24, 32, false),
        ] {
            let mut trial = ReleaseTiming::default();
            for i in 0..24 {
                let early = i < 6 || i >= 18;
                assert_eq!(trial.early(true), early);
                let gap = if i >= 22 {
                    tail
                } else if early {
                    a
                } else {
                    b
                };
                let result = trial.record(ms(gap), true);
                if i == 23 {
                    assert_eq!(result, Some((a * 1000, b * 1000)));
                }
            }
            assert_eq!(trial.early(true), winner);
        }
        assert!(high_target(Duration::from_secs(1) / 90));
        assert!(!high_target(Duration::from_secs(1) / 89));
    }

    #[test]
    fn scaled_release_only_switches_for_consistent_gain() {
        for (median, tail, deferred) in [(26, 29, true), (28, 29, false), (25, 35, false)] {
            let mut trial = ReleaseTiming::default();
            for i in 0..24 {
                assert_eq!(trial.early(false), i < 12);
                let cost = if i < 12 {
                    30
                } else if i < 22 {
                    median
                } else {
                    tail
                };
                assert_eq!(trial.record(ms(cost), false).is_some(), i == 23);
            }
            assert_eq!(trial.early(false), !deferred);
            assert_eq!(trial.record(ms(10), false), None);
        }
    }

    #[test]
    fn faster_deferred_capture_can_clear_pressure_mid_trial() {
        let mut p = DragPressure {
            active: true,
            peer: Some(1),
            period: ms(22),
            last: Some(ms(0)),
            ..Default::default()
        };
        let mut now = ms(0);
        for i in 0..24 {
            p.active = i < 16;
            let early = p.release_early(now, ms(22));
            assert_eq!(early, i < 12);
            now += if early { ms(31) } else { ms(24) };
            let result = p.sample_release(Some(1), now, ms(22), early);
            if i == 23 {
                assert_eq!(result, Some((31_000, 24_000, true)));
            }
            p.last = Some(now);
        }
        p.active = true;
        assert!(!p.release_early(now, ms(22)));
    }

    #[test]
    fn release_trial_rejects_idle_viewer_and_period_changes() {
        let mut p = DragPressure {
            active: true,
            peer: Some(1),
            period: ms(22),
            last: Some(ms(0)),
            ..Default::default()
        };
        for (peer, now, period) in [
            (Some(1), 180, 22),
            (None, 30, 22),
            (Some(2), 30, 22),
            (Some(1), 30, 33),
        ] {
            p.sample_release(Some(1), ms(30), ms(22), true);
            assert_eq!(p.timing.count, 1);
            assert_eq!(p.sample_release(peer, ms(now), ms(period), true), None);
            assert_eq!(p.timing.count, 0);
        }
    }

    #[test]
    fn short_scroll_reacts_before_codec_trial() {
        let mut m = Motion::default();
        for i in 0..16 {
            assert_eq!(m.frame(ms(i * 45), ms(40), ms(33)), None);
        }
        assert!(m.busy(ms(690)));
        assert!(!m.busy(ms(900)));
        for i in 0..16 {
            m.frame(ms(1000 + i * 33), ms(9), ms(33));
        }
        assert!(!m.busy(ms(1510)));
    }

    #[test]
    fn drag_pressure_requires_sustained_cost_and_matches_one_viewer() {
        let mut p = DragPressure::default();
        let id = -399;
        for i in 0..4 {
            p.observe(Some(id), ms(i * 40), ms(22), ms(0), ms(22));
        }
        assert!(pace_drag(id).is_zero());
        p.observe(Some(id), ms(500), ms(22), ms(0), ms(22));
        assert!(pace_drag(id).is_zero());
        for i in 1..5 {
            p.observe(Some(id), ms(500 + i * 40), ms(22), ms(0), ms(22));
        }
        assert_eq!(pace_drag(id), Duration::from_micros(12_500));
        assert!(pace_drag(id + 1).is_zero());
        assert!(p.overlap(ms(700), ms(22)));
        assert!(!p.overlap(ms(700), ms(33)));
        assert!(!p.overlap(ms(840), ms(22)));
        for i in 5..8 {
            p.observe(Some(id), ms(500 + i * 40), ms(22), ms(0), ms(22));
        }
        assert_eq!(pace_drag(id), Duration::from_micros(16_667));
        for i in 8..12 {
            p.observe(Some(id), ms(500 + i * 40), ms(8), ms(0), ms(22));
        }
        assert_eq!(pace_drag(id), Duration::from_micros(8_333));
        for i in 12..14 {
            p.observe(Some(id), ms(500 + i * 40), ms(8), ms(0), ms(22));
        }
        assert!(!p.overlap(ms(1030), ms(22)));
        assert!(pace_drag(id).is_zero());
        for i in 14..20 {
            p.observe(Some(id), ms(500 + i * 40), ms(22), ms(0), ms(22));
        }
        p.observe(None, ms(1300), ms(22), ms(0), ms(22));
        assert!(pace_drag(id).is_zero());
        assert!(!p.overlap(ms(1300), ms(22)));
        *DRAG_PRESSURE.lock().unwrap() = Some((id, Instant::now(), ms(12)));
        assert!(pace_drag(id).is_zero());
        combined_overrun_holds_redraw_limit_without_forcing_early_release();
        sustained_drag_matches_only_the_45_fps_period();
        let mut high = DragPressure::default();
        for i in 0..5 {
            high.observe(Some(id), ms(i * 20), ms(14), ms(1), ms(9));
            assert_eq!(high.release_early(ms(i * 20), ms(9)), i == 4);
        }
        assert_eq!(pace_drag(id), Duration::from_micros(16_667));
        assert!(pace_drag(id + 1).is_zero());
        high.observe(Some(id), ms(300), ms(14), ms(1), ms(9));
        assert!(!high.release_early(ms(300), ms(9)));
        assert!(pace_drag(id).is_zero());
        high.observe(None, ms(320), ms(14), ms(1), ms(9));
        assert!(!high.release_early(ms(320), ms(9)));
    }

    // Run with the other lease checks because DRAG_PRESSURE is shared.
    fn sustained_drag_matches_only_the_45_fps_period() {
        let mut p = DragPressure::default();
        let id = -401;
        let mut now = Duration::ZERO;
        for fps in [30, 44, 45, 46, 60, 45] {
            let period = Duration::from_secs_f32(1.0 / fps as f32);
            for _ in 0..4 {
                p.observe(Some(id), now, ms(40), ms(1), period);
                assert!(pace_drag(id).is_zero());
                now += ms(45);
            }
            p.observe(Some(id), now, ms(40), ms(1), period);
            let expected = if fps == 45 { 22_222 } else { 16_667 };
            assert_eq!(pace_drag(id), Duration::from_micros(expected));
            assert!(pace_drag(id + 1).is_zero());
            now += ms(45);
        }
        p.observe(
            None,
            now,
            ms(40),
            ms(1),
            Duration::from_secs_f32(1.0 / 45.0),
        );
        assert!(pace_drag(id).is_zero());
    }

    fn combined_overrun_holds_redraw_limit_without_forcing_early_release() {
        let mut p = DragPressure::default();
        let id = -400;
        for i in 0..8 {
            p.observe(Some(id), ms(i * 25), ms(6), ms(22), ms(22));
        }
        assert!(pace_drag(id).is_zero());
        for i in 8..13 {
            p.observe(Some(id), ms(i * 25), ms(17), ms(7), ms(22));
        }
        assert_eq!(pace_drag(id), Duration::from_micros(16_667));
        assert!(!p.overlap(ms(301), ms(22)));
        for i in 13..=22 {
            p.observe(Some(id), ms(i * 25), ms(9), ms(4), ms(22));
        }
        assert_eq!(pace_drag(id), Duration::from_micros(16_667));
        for i in 23..=32 {
            p.observe(Some(id), ms(i * 25), ms(9), ms(4), ms(22));
        }
        assert!(pace_drag(id).is_zero());
    }

    #[test]
    fn changing_target_discards_previous_pressure() {
        let mut m = Motion::default();
        for i in 0..68 {
            m.frame(ms(i * 36), ms(29), ms(16));
        }
        assert!(m.busy(ms(2448)));
        assert_eq!(m.frame(ms(2448), ms(9), ms(33)), None);
        assert!(!m.busy(ms(2448)));
    }

    #[test]
    fn compare_only_complete_windows_at_one_target() {
        let mut m = Motion::default();
        for i in 0..65 {
            assert_eq!(m.frame(ms(i * 36), ms(24), ms(33)), None);
        }
        for i in 0..59 {
            assert_eq!(m.frame(ms(2340 + i * 24), ms(18), ms(22)), None);
        }
        assert_eq!(m.frame(ms(2340 + 59 * 24), ms(18), ms(22)), Some(18000));
        assert_eq!(m.mean_gap_us(), 24000);
    }
}
