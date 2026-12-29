//! Windows per-session input worker. Only pace confirmed move/size loops under encoder pressure.
use super::{std_mpsc, InputMouse, MessageInput};
use crate::input::{
    MOUSE_BUTTON_LEFT, MOUSE_TYPE_DOWN, MOUSE_TYPE_MASK, MOUSE_TYPE_MOVE, MOUSE_TYPE_UP,
};
use std::time::{Duration as Span, Instant as Tick};

const MAX_BATCH: usize = 64;

pub(super) struct MouseQueue {
    pending: Option<MessageInput>,
    last_drag: Option<(i32, Tick)>,
    pressed: i32,
    skipped: crate::video_timing::Samples,
    window_skipped: crate::video_timing::Samples,
    window_wait: crate::video_timing::Samples,
    other_drag_wait: crate::video_timing::Samples,
}

impl MouseQueue {
    pub(super) fn new() -> Self {
        Self {
            pending: None,
            last_drag: None,
            pressed: 0,
            skipped: crate::video_timing::Samples::new("pointer_superseded"),
            window_skipped: crate::video_timing::Samples::new("window_drag_superseded"),
            window_wait: crate::video_timing::Samples::new("window_drag_queue"),
            other_drag_wait: crate::video_timing::Samples::new("other_drag_queue"),
        }
    }

    pub(super) fn recv(
        &mut self,
        rx: &std_mpsc::Receiver<MessageInput>,
        timeout: std::time::Duration,
    ) -> Result<MessageInput, std_mpsc::RecvTimeoutError> {
        self.recv_with(rx, timeout, moving_window, should_pace)
    }

    fn recv_with(
        &mut self,
        rx: &std_mpsc::Receiver<MessageInput>,
        timeout: std::time::Duration,
        moving: impl FnOnce() -> bool,
        pressure: impl FnOnce(i32) -> Span,
    ) -> Result<MessageInput, std_mpsc::RecvTimeoutError> {
        let event = match self.pending.take() {
            Some(event) => event,
            None => rx.recv_timeout(timeout)?,
        };
        let MessageInput::Mouse(mut current) = event else {
            self.last_drag = None;
            return Ok(event);
        };
        // A drag's move packets can have mask zero even while a button is down.
        let mask = current.msg.mask;
        match mask & MOUSE_TYPE_MASK {
            MOUSE_TYPE_DOWN => self.pressed |= mask >> 3,
            MOUSE_TYPE_UP => self.pressed &= !(mask >> 3),
            _ => {}
        }
        // Only a confirmed system move/size loop makes intermediate drag points
        // redundant. Never infer it from button state or queue length alone.
        let window_drag = self.pressed == MOUSE_BUTTON_LEFT
            && current.simulate
            && eligible(&current, true)
            && moving();
        // Adapt the interval to recent encoder cost. Use one fixed deadline, never delay
        // the first point or wait past a button/key/permission boundary.
        let deadline = self.last_drag.take().and_then(|(id, last)| {
            if !window_drag || id != current.conn_id {
                return None;
            }
            let until = last + pressure(id);
            (until > Tick::now()).then_some(until)
        });
        if window_drag || (self.pressed == 0 && eligible(&current, false)) {
            for _ in 1..MAX_BATCH {
                let next = match deadline {
                    Some(until) => rx
                        .recv_timeout(until.saturating_duration_since(Tick::now()))
                        .ok(),
                    None => rx.try_recv().ok(),
                };
                match next {
                    Some(MessageInput::Mouse(next))
                        if eligible(&next, window_drag)
                            && next.msg.mask == current.msg.mask
                            && next.conn_id == current.conn_id
                            && next.simulate == current.simulate
                            && next.show_cursor == current.show_cursor
                            && next.argb == current.argb
                            && next.username == current.username =>
                    {
                        if window_drag {
                            self.window_skipped.finish(current.queued);
                        }
                        self.skipped.finish(current.queued);
                        current = next;
                    }
                    Some(boundary) => {
                        self.pending = Some(boundary);
                        break;
                    }
                    None => break,
                }
            }
        }
        if window_drag {
            self.last_drag = Some((current.conn_id, Tick::now()));
            self.window_wait.finish(current.queued);
        } else if self.pressed != 0 && mask & MOUSE_TYPE_MASK == MOUSE_TYPE_MOVE {
            self.other_drag_wait.finish(current.queued);
        }
        Ok(MessageInput::Mouse(current))
    }
}

fn eligible(event: &InputMouse, window_drag: bool) -> bool {
    let mask = event.msg.mask;
    (mask == MOUSE_TYPE_MOVE || (window_drag && mask == (MOUSE_BUTTON_LEFT << 3 | MOUSE_TYPE_MOVE)))
        && event.msg.modifiers.is_empty()
}

fn should_pace(_id: i32) -> Span {
    #[cfg(feature = "vram")]
    return crate::server::video_service::motion::pace_drag(_id);
    #[cfg(not(feature = "vram"))]
    Span::ZERO
}

fn moving_window() -> bool {
    use winapi::um::winuser::{GetGUIThreadInfo, GUITHREADINFO, GUI_INMOVESIZE};
    // SAFETY: GUITHREADINFO is a plain Win32 output struct. Thread zero
    // queries the foreground input queue without attaching to its thread.
    unsafe {
        let mut info: GUITHREADINFO = std::mem::zeroed();
        info.cbSize = std::mem::size_of::<GUITHREADINFO>() as u32;
        GetGUIThreadInfo(0, &mut info) != 0
            && info.flags & GUI_INMOVESIZE != 0
            && !info.hwndMoveSize.is_null()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::input::{MOUSE_TYPE_MOVE_RELATIVE, MOUSE_TYPE_TRACKPAD, MOUSE_TYPE_WHEEL};
    use std::time::Duration;

    fn mouse(x: i32, mask: i32) -> MessageInput {
        MessageInput::Mouse(InputMouse {
            msg: super::super::MouseEvent {
                x,
                mask,
                ..Default::default()
            },
            queued: None,
            conn_id: 1,
            username: String::new(),
            argb: 0,
            simulate: true,
            show_cursor: false,
        })
    }

    fn drain(events: impl IntoIterator<Item = MessageInput>) -> Vec<i32> {
        drain_with(events, || false)
    }

    fn drain_with(
        events: impl IntoIterator<Item = MessageInput>,
        mut moving: impl FnMut() -> bool,
    ) -> Vec<i32> {
        let (tx, rx) = std_mpsc::channel();
        for event in events {
            tx.send(event).unwrap();
        }
        drop(tx);
        let mut queue = MouseQueue::new();
        let mut result = Vec::new();
        loop {
            match queue.recv_with(&rx, Duration::ZERO, &mut moving, |_| Span::ZERO) {
                Ok(MessageInput::Mouse(m)) => result.push(m.msg.x),
                Ok(MessageInput::Key(..)) => result.push(-1),
                Ok(MessageInput::Pointer(..)) => result.push(-2),
                Ok(MessageInput::ReleaseKeys) => result.push(-3),
                Ok(MessageInput::BlockOn) => result.push(-4),
                Ok(MessageInput::BlockOff) => result.push(-5),
                Err(std_mpsc::RecvTimeoutError::Disconnected) => return result,
                Err(_) => panic!("unexpected timeout"),
            }
        }
    }

    #[test]
    fn pressured_move_keeps_last_point_and_flushes_before_up() {
        let (tx, rx) = std_mpsc::channel();
        let mut q = MouseQueue::new();
        for (x, mask) in [(0, 9), (1, 8)] {
            tx.send(mouse(x, mask)).unwrap();
            let item = q
                .recv_with(&rx, Duration::ZERO, || true, |_| panic!("first point"))
                .unwrap();
            assert!(matches!(item, MessageInput::Mouse(m) if m.msg.x == x));
        }
        for (x, mask) in [(2, 8), (3, 8), (4, 10), (5, 0)] {
            tx.send(mouse(x, mask)).unwrap();
        }
        let mut paced = false;
        let item = q
            .recv_with(
                &rx,
                Duration::ZERO,
                || true,
                |_| {
                    paced = true;
                    Span::from_micros(12_500)
                },
            )
            .unwrap();
        assert!(paced);
        assert!(matches!(item, MessageInput::Mouse(m) if m.msg.x == 3));
        for x in [4, 5] {
            let item = q
                .recv_with(&rx, Duration::ZERO, || false, |_| panic!("boundary"))
                .unwrap();
            assert!(matches!(item, MessageInput::Mouse(m) if m.msg.x == x));
        }
        assert!(q.last_drag.is_none());
    }

    #[test]
    fn burst_is_bounded_and_keeps_last_position() {
        let moves = drain((1..=27349).map(|x| mouse(x, 0)));
        assert_eq!(moves.len(), 428);
        assert_eq!(moves[0], 64);
        assert_eq!(moves.last(), Some(&27349));
        let (tx, rx) = std_mpsc::channel();
        let mut queue = MouseQueue::new();
        tx.send(mouse(1, 0)).unwrap();
        assert!(matches!(
            queue.recv(&rx, Duration::ZERO),
            Ok(MessageInput::Mouse(_))
        ));
        assert!(matches!(
            queue.recv(&rx, Duration::ZERO),
            Err(std_mpsc::RecvTimeoutError::Timeout)
        ));
    }

    #[test]
    fn drag_preserves_every_point_until_last_button_up() {
        let masks = [0, 0, 9, 0, 0, 17, 10, 0, 0, 18, 0, 0];
        assert_eq!(
            drain(masks.iter().enumerate().map(|(i, m)| mouse(i as i32, *m))),
            [1, 2, 3, 4, 5, 6, 7, 8, 9, 11]
        );
    }

    #[test]
    fn system_drag_keeps_last_position_before_release_and_bounds_bursts() {
        for mask in [0, MOUSE_BUTTON_LEFT << 3] {
            let events = std::iter::once(mouse(0, 9))
                .chain((1..=26064).map(|x| mouse(x, mask)))
                .chain(std::iter::once(mouse(26065, 10)));
            let points = drain_with(events, || true);
            assert_eq!(points.len(), 410);
            assert_eq!(&points[..2], &[0, 64]);
            assert_eq!(&points[408..], &[26064, 26065]);
        }
    }

    #[test]
    fn rechecks_after_barriers_and_preserves_unconfirmed_paths() {
        let mut checks = [false, true, false, false].into_iter();
        let events = [
            mouse(0, 9),
            mouse(1, 8),
            mouse(2, 8),
            mouse(3, 8),
            MessageInput::Key((Default::default(), false), None),
            mouse(4, 8),
            mouse(5, 8),
            mouse(6, 10),
        ];
        assert_eq!(
            drain_with(events, || checks.next().unwrap()),
            [0, 1, 3, -1, 4, 5, 6]
        );
        assert_eq!(
            drain([mouse(0, 9), mouse(1, 8), mouse(2, 8), mouse(3, 10)]),
            [0, 1, 2, 3]
        );
    }

    #[test]
    fn window_drag_cannot_cross_modifiers_wheel_or_other_buttons() {
        let mut modified = mouse(4, 8);
        if let MessageInput::Mouse(m) = &mut modified {
            m.msg.modifiers.push(Default::default());
        }
        let events = [
            mouse(0, 9),
            mouse(1, 8),
            mouse(2, 8),
            mouse(3, 0),
            modified,
            mouse(5, 8),
            mouse(6, MOUSE_TYPE_WHEEL),
            mouse(7, 8),
            mouse(8, 17),
            mouse(9, 0),
            mouse(10, 0),
            mouse(11, 18),
            mouse(12, 8),
            mouse(13, 8),
            mouse(14, 10),
        ];
        assert_eq!(
            drain_with(events, || true),
            [0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 14]
        );
    }

    #[test]
    fn non_moves_and_context_changes_are_fifo_barriers() {
        let mut modified = mouse(8, 0);
        if let MessageInput::Mouse(m) = &mut modified {
            m.msg.modifiers.push(Default::default());
        }
        let mut cursor = mouse(10, 0);
        if let MessageInput::Mouse(m) = &mut cursor {
            m.simulate = false;
        }
        assert_eq!(
            drain([
                mouse(0, 0),
                mouse(1, 0),
                MessageInput::Key((Default::default(), false), None),
                mouse(2, 0),
                mouse(3, MOUSE_TYPE_WHEEL),
                mouse(4, MOUSE_TYPE_TRACKPAD),
                mouse(5, MOUSE_TYPE_MOVE_RELATIVE),
                mouse(6, MOUSE_TYPE_MOVE_RELATIVE),
                mouse(7, 0),
                modified,
                mouse(9, 0),
                cursor,
                mouse(11, 0),
                MessageInput::Pointer((Default::default(), 1), None),
                mouse(12, 0),
                MessageInput::ReleaseKeys,
                mouse(13, 0),
                MessageInput::BlockOn,
                MessageInput::BlockOff,
            ]),
            [1, -1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, -2, 12, -3, 13, -4, -5]
        );
    }
}
