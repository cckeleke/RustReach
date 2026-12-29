//! Windows desktop capture runs on one worker. Anchor it to a clock rather
//! than adding every overrun and scheduler wakeup delay to the next frame.
use std::time::Duration;

#[derive(Default)]
pub(super) struct Pacer {
    deadline: Option<Duration>,
    period: Duration,
    just_sent: bool,
}

impl Pacer {
    fn retry_after(period: Duration) -> Duration {
        (period / 4).max(Duration::from_millis(2)).min(period)
    }

    fn can_retry(&self, began: Duration, period: Duration) -> bool {
        self.just_sent
            && self.period == period
            && self
                .deadline
                .is_some_and(|due| began >= due && began - due < period)
    }

    // Spend only the retry budget inside DXGI on the first attempt. A full
    // frame timeout here would exhaust the budget before we could retry.
    pub(super) fn capture_timeout(&self, began: Duration, period: Duration) -> Duration {
        if self.can_retry(began, period) {
            let timeout = Self::retry_after(period);
            if period <= Duration::from_micros(16_667) {
                // A late encoder may already have spent most of this tick.
                timeout.min((self.deadline.unwrap() + period).saturating_sub(began))
            } else {
                timeout
            }
        } else if !self.just_sent
            && self.period == period
            && period <= Duration::from_micros(16_667)
        {
            // The second DXGI wait shares the original deadline at 60+ FPS.
            self.deadline.map_or(period, |due| {
                (due + period).saturating_sub(began).min(period)
            })
        } else {
            period
        }
    }

    // A single early empty poll must not cost a full extra frame while moving.
    // Only arm after actual output. A second miss returns to normal idle pacing.
    pub(super) fn capture_wait(
        &mut self,
        began: Duration,
        end: Duration,
        period: Duration,
        fresh: bool,
        empty: bool,
    ) -> Duration {
        let retry = empty && !fresh && self.can_retry(began, period);
        self.just_sent = fresh;
        if retry {
            // This is a retry of the same capture deadline. Keep the clock
            // unless the retry also misses or overruns a full period.
            if period <= Duration::from_micros(16_667) {
                // Let DXGI wake on a new image instead of sleeping before
                // the only retry. capture_timeout bounds it to this tick.
                Duration::ZERO
            } else {
                (began + Self::retry_after(period)).saturating_sub(end)
            }
        } else {
            let retry_deadline = self.deadline.filter(|_| {
                empty
                    && !fresh
                    && !self.just_sent
                    && self.period == period
                    && period <= Duration::from_micros(16_667)
            });
            let wait = self.wait(began, end, period, fresh);
            retry_deadline.map_or(wait, |due| (due + period).saturating_sub(end))
        }
    }

    pub(super) fn wait(
        &mut self,
        began: Duration,
        end: Duration,
        period: Duration,
        fresh: bool,
    ) -> Duration {
        let nominal = began + period;
        if !fresh {
            self.deadline = None;
            return nominal.saturating_sub(end);
        }
        let next = match self.deadline {
            Some(previous)
                if self.period == period && began >= previous && began - previous < period =>
            {
                // Repay at most a quarter frame. A large stall starts a new clock.
                (previous + period).max(nominal - period / 4)
            }
            _ => nominal,
        };
        self.period = period;
        self.deadline = Some(next);
        next.saturating_sub(end)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn ms(t: u64) -> Duration {
        Duration::from_millis(t)
    }

    #[test]
    fn small_overrun_is_recovered_without_bursting() {
        let mut p = Pacer::default();
        assert_eq!(p.wait(ms(0), ms(37), ms(33), true), Duration::ZERO);
        assert_eq!(p.wait(ms(37), ms(65), ms(33), true), ms(1));
        assert_eq!(p.wait(ms(66), ms(86), ms(33), true), ms(13));
        assert_eq!(
            p.wait(ms(119), ms(120), ms(33), true),
            Duration::from_micros(23750)
        );
    }

    #[test]
    fn reset_on_idle_stall_or_target_change() {
        let mut p = Pacer::default();
        p.wait(ms(0), ms(60), ms(33), true);
        assert_eq!(p.wait(ms(60), ms(61), ms(33), false), ms(32));
        assert_eq!(p.wait(ms(95), ms(110), ms(33), true), ms(18));
        assert_eq!(p.wait(ms(400), ms(410), ms(33), true), ms(23));
        assert_eq!(p.wait(ms(439), ms(440), ms(66), true), ms(65));
    }

    #[test]
    fn empty_after_output_gets_only_one_early_retry() {
        let mut p = Pacer::default();
        assert_eq!(p.capture_wait(ms(0), ms(1), ms(24), false, true), ms(23));
        p.capture_wait(ms(24), ms(40), ms(24), true, false);
        assert_eq!(p.capture_wait(ms(48), ms(49), ms(24), false, true), ms(5));
        assert_eq!(p.capture_wait(ms(55), ms(56), ms(24), false, true), ms(23));
        p.capture_wait(ms(79), ms(85), ms(24), true, false);
        assert_eq!(
            p.capture_wait(ms(103), ms(127), ms(24), false, true),
            Duration::ZERO
        );
        p.capture_wait(ms(127), ms(141), ms(24), true, false);
        assert_eq!(
            p.capture_wait(ms(151), ms(152), ms(33), false, true),
            ms(32)
        );
    }

    #[test]
    fn early_miss_at_45_fps_preserves_capture_clock() {
        let period = Duration::from_secs_f32(1.0 / 45.0);
        let mut p = Pacer::default();
        let wait = p.capture_wait(Duration::ZERO, ms(14), period, true, false);
        assert_eq!(wait, period - ms(14));
        let retry = p.capture_wait(period, period + ms(1), period, false, true);
        assert_eq!(retry, period / 4 - ms(1));
        let next = period + ms(1) + retry;
        assert_eq!(
            p.capture_wait(next, next + ms(14), period, true, false),
            period - ms(14) - period / 4
        );
    }

    #[test]
    fn late_capture_only_spends_remaining_time_and_never_spins() {
        let mut p = Pacer::default();
        p.capture_wait(ms(0), ms(15), ms(8), true, false);
        assert_eq!(p.capture_timeout(ms(15), ms(8)), ms(1));
        assert_eq!(p.capture_wait(ms(15), ms(15), ms(8), false, true), ms(0));
        assert_eq!(p.capture_timeout(ms(15), ms(8)), ms(1));
        assert_eq!(p.capture_wait(ms(15), ms(15), ms(8), false, true), ms(1));
        assert_eq!(p.capture_wait(ms(16), ms(16), ms(8), false, true), ms(8));
    }

    #[test]
    fn high_fps_retry_does_not_extend_the_frame_budget() {
        for fps in [60, 90, 120] {
            let period = Duration::from_secs_f64(1.0 / fps as f64);
            let mut p = Pacer::default();
            p.capture_wait(ms(0), ms(2), period, true, false);
            let retry = period + p.capture_wait(period, period, period, false, true);
            assert_eq!(retry, period);
            let remaining = p.capture_timeout(retry, period);
            assert_eq!(retry + remaining, period * 2);
            assert_eq!(
                p.capture_wait(retry, retry + remaining, period, false, true),
                ms(0)
            );
            assert_eq!(p.capture_timeout(period * 2, period), period);
        }
    }

    #[test]
    fn short_dxgi_timeout_only_applies_after_fresh_output() {
        let mut p = Pacer::default();
        let period = ms(24);
        assert_eq!(p.capture_timeout(ms(0), period), period);
        p.capture_wait(ms(0), ms(10), period, true, false);
        assert_eq!(p.capture_timeout(ms(23), period), period);
        assert_eq!(p.capture_timeout(ms(24), ms(33)), ms(33));
        assert_eq!(p.capture_timeout(ms(48), period), period);
        assert_eq!(p.capture_timeout(ms(24), period), ms(6));
        assert_eq!(
            p.capture_wait(ms(24), ms(30), period, false, true),
            Duration::ZERO
        );
        assert_eq!(p.capture_timeout(ms(30), period), period);
        assert_eq!(p.capture_wait(ms(30), ms(42), period, true, false), ms(6));
        assert_eq!(p.capture_timeout(ms(48), period), ms(6));
    }

    #[test]
    fn repeated_brief_misses_do_not_drift() {
        let period = ms(24);
        let mut p = Pacer::default();
        let mut next = p.capture_wait(Duration::ZERO, ms(5), period, true, false) + ms(5);
        for i in 1..=60 {
            let miss_end = next + ms(1);
            let retry = miss_end + p.capture_wait(next, miss_end, period, false, true);
            let ready = retry + ms(5);
            next = ready + p.capture_wait(retry, ready, period, true, false);
            assert!(next <= period * (i + 1) + ms(2));
            assert!(next >= period * (i + 1));
        }
    }

    #[test]
    fn fixed_caps_do_not_drift_with_jitter() {
        for fps in [15, 30, 45, 60, 120] {
            let period = Duration::from_secs(1) / fps;
            let mut p = Pacer::default();
            let mut now = Duration::ZERO;
            for i in 0..600 {
                let cost = if i % 2 == 0 {
                    period + period / 8
                } else {
                    period / 2
                };
                let end = now + cost;
                now = end + p.wait(now, end, period, true) + Duration::from_micros(400);
            }
            assert!(now >= period * 600);
            assert!(now - period * 600 < ms(1));
        }
    }
}
