use serde_derive::Deserialize;
use std::{collections::BTreeSet, io, mem::size_of};
use winapi::um::winuser::*;

const MAX_MESSAGE_SIZE: usize = 256;
const WHEEL_DELTA_PER_NOTCH: f64 = 120.0;
const MAX_WHEEL_DELTA: f64 = WHEEL_DELTA_PER_NOTCH * 10.0;

#[derive(Deserialize)]
#[serde(tag = "type", rename_all = "lowercase", deny_unknown_fields)]
enum InputMessage {
    Move {
        x: f64,
        y: f64,
    },
    Button {
        button: u8,
        down: bool,
        x: Option<f64>,
        y: Option<f64>,
    },
    Key {
        code: String,
        down: bool,
    },
    Wheel {
        x: f64,
        y: f64,
        unit: u8,
    },
    Release {},
}

#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
enum Press {
    Button { vk: u16, down: u32, up: u32 },
    Key(u16),
}

impl Press {
    fn button(button: u8) -> io::Result<Self> {
        let (vk, down, up) = match button {
            0 => (VK_LBUTTON, MOUSEEVENTF_LEFTDOWN, MOUSEEVENTF_LEFTUP),
            1 => (VK_MBUTTON, MOUSEEVENTF_MIDDLEDOWN, MOUSEEVENTF_MIDDLEUP),
            2 => (VK_RBUTTON, MOUSEEVENTF_RIGHTDOWN, MOUSEEVENTF_RIGHTUP),
            _ => return Err(invalid_input("unsupported mouse button")),
        };
        Ok(Self::Button {
            vk: vk as u16,
            down,
            up,
        })
    }

    fn is_down(self) -> bool {
        let vk = match self {
            Self::Button { vk, .. } | Self::Key(vk) => vk,
        };
        // The sign bit is the current down state. Leave already-held local input alone.
        unsafe { GetAsyncKeyState(i32::from(vk)) < 0 }
    }

    fn send(self, pressed: bool) -> io::Result<()> {
        match self {
            Self::Button { down, up, .. } => mouse_event(if pressed { down } else { up }, 0),
            Self::Key(vk) => key_event(vk, pressed),
        }
    }
}

pub(super) struct SessionInput {
    x: i32,
    y: i32,
    width: u32,
    height: u32,
    input_allowed: bool,
    pressed: BTreeSet<Press>,
}

impl SessionInput {
    pub(super) fn new(x: i32, y: i32, width: u32, height: u32) -> Self {
        Self {
            x,
            y,
            width,
            height,
            input_allowed: matches!(crate::platform::is_elevated(None), Ok(false)),
            pressed: BTreeSet::new(),
        }
    }

    pub(super) fn apply(&mut self, bytes: &[u8]) -> io::Result<()> {
        if !self.input_allowed {
            return Err(io::Error::new(
                io::ErrorKind::PermissionDenied,
                "web session input requires a non-elevated process",
            ));
        }
        if bytes.len() > MAX_MESSAGE_SIZE {
            return Err(invalid_input("input message exceeds the size limit"));
        }
        let message =
            serde_json::from_slice(bytes).map_err(|_| invalid_input("invalid input message"))?;
        match message {
            InputMessage::Move { x, y } => self.move_cursor(x, y),
            InputMessage::Button { button, down, x, y } => {
                let button = Press::button(button)?;
                match (x, y) {
                    (Some(x), Some(y)) => self.move_cursor(x, y)?,
                    (None, None) => {}
                    _ => return Err(invalid_input("button coordinates must form a pair")),
                }
                self.set_pressed(button, down)
            }
            InputMessage::Key { code, down } => match virtual_key(&code) {
                Some(vk) => self.set_pressed(Press::Key(vk), down),
                // The browser can report keys outside the supported allowlist.
                None => Ok(()),
            },
            InputMessage::Wheel { x, y, unit } => scroll(x, y, unit),
            InputMessage::Release {} => self.release(),
        }
    }

    fn move_cursor(&self, x: f64, y: f64) -> io::Result<()> {
        let x = screen_coordinate(self.x, self.width, x)?;
        let y = screen_coordinate(self.y, self.height, y)?;
        if unsafe { SetCursorPos(x, y) } == 0 {
            return Err(io::Error::last_os_error());
        }
        Ok(())
    }

    fn set_pressed(&mut self, press: Press, down: bool) -> io::Result<()> {
        if down == self.pressed.contains(&press) {
            return Ok(());
        }
        if down && press.is_down() {
            return Ok(());
        }

        press.send(down)?;
        if down {
            self.pressed.insert(press);
        } else {
            self.pressed.remove(&press);
        }
        Ok(())
    }

    fn release(&mut self) -> io::Result<()> {
        let mut first_error = None;
        self.pressed.retain(|press| match press.send(false) {
            Ok(()) => false,
            Err(error) => {
                first_error.get_or_insert(error);
                true
            }
        });
        first_error.map_or(Ok(()), Err)
    }
}

impl Drop for SessionInput {
    fn drop(&mut self) {
        if let Err(error) = self.release() {
            hbb_common::log::trace!("Failed to release web session input: {error}");
        }
    }
}

fn invalid_input(message: &'static str) -> io::Error {
    io::Error::new(io::ErrorKind::InvalidData, message)
}

fn screen_coordinate(origin: i32, extent: u32, normalized: f64) -> io::Result<i32> {
    if extent == 0 || !(0.0..1.0).contains(&normalized) {
        return Err(invalid_input("pointer is outside the capture bounds"));
    }
    let offset = ((normalized * f64::from(extent)) as u32).min(extent - 1);
    i32::try_from(i64::from(origin) + i64::from(offset))
        .map_err(|_| invalid_input("pointer coordinate exceeds the Windows coordinate range"))
}

fn scroll(x: f64, y: f64, unit: u8) -> io::Result<()> {
    // DOM wheel deltas are in pixels, lines, or pages. Windows uses 120 units per notch.
    let scale = match unit {
        0 => WHEEL_DELTA_PER_NOTCH / 100.0,
        1 => WHEEL_DELTA_PER_NOTCH / 3.0,
        2 => WHEEL_DELTA_PER_NOTCH * 3.0,
        _ => return Err(invalid_input("unsupported wheel delta unit")),
    };
    if !x.is_finite() || !y.is_finite() {
        return Err(invalid_input("wheel delta must be finite"));
    }
    let delta = |value: f64| {
        (value * scale)
            .clamp(-MAX_WHEEL_DELTA, MAX_WHEEL_DELTA)
            .round() as i32
    };
    // Positive Windows vertical deltas scroll up. Positive horizontal deltas scroll right.
    let vertical = delta(-y);
    let horizontal = delta(x);
    if vertical != 0 {
        mouse_event(MOUSEEVENTF_WHEEL, vertical as u32)?;
    }
    if horizontal != 0 {
        mouse_event(MOUSEEVENTF_HWHEEL, horizontal as u32)?;
    }
    Ok(())
}

fn mouse_event(flags: u32, data: u32) -> io::Result<()> {
    let mut u = INPUT_u::default();
    unsafe {
        *u.mi_mut() = MOUSEINPUT {
            dx: 0,
            dy: 0,
            mouseData: data,
            dwFlags: flags,
            time: 0,
            dwExtraInfo: 0,
        };
    }
    send_input(INPUT {
        type_: INPUT_MOUSE,
        u,
    })
}

fn key_event(vk: u16, down: bool) -> io::Result<()> {
    let mut flags = if down { 0 } else { KEYEVENTF_KEYUP };
    if matches!(
        i32::from(vk),
        VK_PRIOR..=VK_DOWN | VK_INSERT | VK_DELETE | VK_RCONTROL | VK_RMENU
    ) {
        flags |= KEYEVENTF_EXTENDEDKEY;
    }
    let mut u = INPUT_u::default();
    unsafe {
        *u.ki_mut() = KEYBDINPUT {
            wVk: vk,
            wScan: 0,
            dwFlags: flags,
            time: 0,
            dwExtraInfo: 0,
        };
    }
    send_input(INPUT {
        type_: INPUT_KEYBOARD,
        u,
    })
}

fn send_input(mut input: INPUT) -> io::Result<()> {
    // SendInput uses Windows' normal desktop and integrity-level restrictions.
    if unsafe { SendInput(1, &mut input, size_of::<INPUT>() as i32) } != 1 {
        return Err(io::Error::last_os_error());
    }
    Ok(())
}

fn virtual_key(code: &str) -> Option<u16> {
    match code.as_bytes() {
        [b'K', b'e', b'y', key @ b'A'..=b'Z']
        | [b'D', b'i', b'g', b'i', b't', key @ b'0'..=b'9'] => {
            return Some(u16::from(*key));
        }
        _ => {}
    }
    let vk = match code {
        "Backspace" => VK_BACK,
        "Enter" => VK_RETURN,
        "Space" => VK_SPACE,
        "ArrowLeft" => VK_LEFT,
        "ArrowUp" => VK_UP,
        "ArrowRight" => VK_RIGHT,
        "ArrowDown" => VK_DOWN,
        "Home" => VK_HOME,
        "End" => VK_END,
        "PageUp" => VK_PRIOR,
        "PageDown" => VK_NEXT,
        "Insert" => VK_INSERT,
        "Delete" => VK_DELETE,
        "ShiftLeft" => VK_LSHIFT,
        "ShiftRight" => VK_RSHIFT,
        "ControlLeft" => VK_LCONTROL,
        "ControlRight" => VK_RCONTROL,
        "AltLeft" => VK_LMENU,
        "AltRight" => VK_RMENU,
        "Semicolon" => VK_OEM_1,
        "Equal" => VK_OEM_PLUS,
        "Comma" => VK_OEM_COMMA,
        "Minus" => VK_OEM_MINUS,
        "Period" => VK_OEM_PERIOD,
        "Slash" => VK_OEM_2,
        "Backquote" => VK_OEM_3,
        "BracketLeft" => VK_OEM_4,
        "Backslash" => VK_OEM_5,
        "BracketRight" => VK_OEM_6,
        "Quote" => VK_OEM_7,
        _ => return None,
    };
    Some(vk as u16)
}
