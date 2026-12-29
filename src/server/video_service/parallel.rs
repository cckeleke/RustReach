//! Bounded hand-off primitives for the capture/encode pipeline.
//!
//! The video path must prefer a fresh frame over a complete backlog.  This
//! single-slot mailbox is the first building block for the threaded pipeline:
//! submitting a frame replaces an older frame that has not started encoding.
//! It deliberately does not grow, so a slow encoder cannot turn into visible
//! latency.

use std::sync::{Condvar, Mutex};

struct State<T> {
    item: Option<T>,
    closed: bool,
}

/// A bounded mailbox that keeps at most the newest item.
pub(super) struct LatestFrameSlot<T> {
    state: Mutex<State<T>>,
    ready: Condvar,
}

impl<T> LatestFrameSlot<T> {
    pub(super) fn new() -> Self {
        Self {
            state: Mutex::new(State {
                item: None,
                closed: false,
            }),
            ready: Condvar::new(),
        }
    }

    /// Store the newest item. Returns `false` after the slot is closed.
    pub(super) fn submit(&self, item: T) -> bool {
        let mut state = self.state.lock().unwrap();
        if state.closed {
            return false;
        }
        state.item = Some(item);
        self.ready.notify_one();
        true
    }

    // Idle refinement must never displace the final fresh frame.
    pub(super) fn submit_idle(&self, item: T) {
        let mut state = self.state.lock().unwrap();
        if !state.closed && state.item.is_none() {
            state.item = Some(item);
            self.ready.notify_one();
        }
    }

    pub(super) fn closed(&self) -> bool {
        self.state.lock().unwrap().closed
    }

    /// Wait for the newest item, or return `None` after cancellation.
    pub(super) fn take(&self) -> Option<T> {
        let mut state = self.state.lock().unwrap();
        loop {
            if let Some(item) = state.item.take() {
                return Some(item);
            }
            if state.closed {
                return None;
            }
            state = self.ready.wait(state).unwrap();
        }
    }

    /// Cancel pending work before changing stream or desktop.
    pub(super) fn close(&self) {
        let mut state = self.state.lock().unwrap();
        state.closed = true;
        state.item = None;
        self.ready.notify_all();
    }
}

#[cfg(test)]
mod tests {
    use super::LatestFrameSlot;
    use std::sync::Arc;
    use std::thread;
    use std::time::Duration;

    #[test]
    fn keeps_only_the_newest_pending_frame() {
        let slot = LatestFrameSlot::new();
        assert!(slot.submit(1));
        assert!(slot.submit(2));
        assert_eq!(slot.take(), Some(2));
        slot.close();
        assert_eq!(slot.take(), None);
    }

    #[test]
    fn idle_never_replaces_fresh_and_close_cancels_pending() {
        let slot = LatestFrameSlot::new();
        slot.submit_idle(1);
        assert!(slot.submit(2));
        slot.submit_idle(3);
        assert_eq!(slot.take(), Some(2));
        assert!(slot.submit(4));
        slot.close();
        assert!(slot.closed());
        assert!(!slot.submit(5));
        assert_eq!(slot.take(), None);
    }

    #[test]
    fn wakes_a_waiting_worker_and_closes_cleanly() {
        let slot = Arc::new(LatestFrameSlot::new());
        let worker_slot = slot.clone();
        let worker = thread::spawn(move || worker_slot.take());
        thread::sleep(Duration::from_millis(2));
        assert!(slot.submit(7));
        assert_eq!(worker.join().unwrap(), Some(7));
        slot.close();
        assert_eq!(slot.take(), None);
    }
}
