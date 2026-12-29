pub fn paths(x: i32, y: i32, selection: bool, local: bool) -> Vec<String> {
    extern "C" {
        fn rr_explorer_paths(x: i32, y: i32, selection: bool, local: bool, out: *mut u16) -> i32;
    }
    let mut buf = vec![0u16; 32768];
    let n = unsafe { rr_explorer_paths(x, y, selection, local, buf.as_mut_ptr()) };
    String::from_utf16(&buf[..n as usize])
        .unwrap_or_default()
        .lines()
        .map(str::to_owned)
        .collect()
}

use std::{
    os::windows::fs::MetadataExt,
    path::{Path, PathBuf},
    sync::{Arc, Mutex},
    time::{Duration, Instant},
};

struct Target {
    ticket: String,
    created: Instant,
    folder: PathBuf,
    desktop: bool,
    x: i32,
    y: i32,
    handle: usize,
    pid: u32,
}

#[derive(Clone, Default)]
pub struct DropTargets(Arc<Mutex<Vec<Target>>>);

fn plain_name(name: &str) -> bool {
    let stem = name
        .split('.')
        .next()
        .unwrap_or_default()
        .trim_end()
        .to_ascii_uppercase();
    let device = matches!(
        stem.as_str(),
        "CON" | "PRN" | "AUX" | "NUL" | "CONIN$" | "CONOUT$"
    ) || stem
        .strip_prefix("COM")
        .or_else(|| stem.strip_prefix("LPT"))
        .is_some_and(|n| n.chars().count() == 1 && "123456789¹²³".contains(n));
    !device
        && !name.is_empty()
        && name.encode_utf16().count() <= 255
        && !name.ends_with(['.', ' '])
        && !name
            .chars()
            .any(|c| c.is_control() || r#"\/:*?"<>|"#.contains(c))
        && Path::new(name).file_name().and_then(|n| n.to_str()) == Some(name)
}

fn regular(path: &Path, directory: bool) -> bool {
    std::fs::symlink_metadata(path).is_ok_and(|m| {
        m.file_attributes() & 0x400 == 0 && if directory { m.is_dir() } else { m.is_file() }
    })
}

impl DropTargets {
    // Scoped to the authenticated CM connection. Never take a destination
    // path or window handle from the other computer on completion.
    pub fn prepare(&self, x: i32, y: i32) -> Vec<String> {
        extern "C" {
            fn rr_drop_target(
                x: i32,
                y: i32,
                out: *mut u16,
                hwnd: *mut usize,
                pid: *mut u32,
            ) -> i32;
        }
        let (mut buf, mut handle, mut pid) = (vec![0u16; 32768], 0, 0);
        let kind = unsafe { rr_drop_target(x, y, buf.as_mut_ptr(), &mut handle, &mut pid) };
        if kind == 0 {
            return paths(x, y, false, false);
        }
        let end = buf.iter().position(|&c| c == 0).unwrap_or(0);
        let Ok(base) = String::from_utf16(&buf[..end]) else {
            return vec![];
        };
        let mut folder = PathBuf::from(base);
        if !regular(&folder, true) {
            return vec![];
        }
        let ticket = uuid::Uuid::new_v4().to_string();
        let desktop = kind == 1;
        if !desktop {
            // The file transfer creates the directory only when it writes.
            folder.push(format!("RustReach-{}", uuid::Uuid::new_v4()));
        }
        let result = vec![
            folder.to_string_lossy().into_owned(),
            ticket.clone(),
            if desktop {
                "desktop".into()
            } else {
                "app".into()
            },
        ];
        let mut pending = self.0.lock().unwrap();
        if pending.len() >= 16 {
            pending.remove(0);
        }
        pending.push(Target {
            ticket,
            created: Instant::now(),
            folder,
            desktop,
            x,
            y,
            handle,
            pid,
        });
        result
    }

    pub fn finish(&self, ticket: &str, names: Vec<String>) -> Vec<String> {
        extern "C" {
            fn rr_finish_drop(
                x: i32,
                y: i32,
                hwnd: usize,
                pid: u32,
                desktop: bool,
                data: *const u16,
                units: usize,
            ) -> bool;
        }
        if names.is_empty() || names.len() > 64 || !names.iter().all(|n| plain_name(n)) {
            return vec![];
        }
        let target = {
            let mut pending = self.0.lock().unwrap();
            let Some(i) = pending.iter().position(|t| t.ticket == ticket) else {
                return vec![];
            };
            pending.remove(i)
        };
        if target.created.elapsed() > Duration::from_secs(24 * 3600) {
            return vec![];
        }
        let mut data = Vec::new();
        for name in names {
            let path = target.folder.join(&name);
            // A failed final rename can leave an older file at the destination.
            if !regular(&target.folder, true)
                || !regular(&path, false)
                || target
                    .folder
                    .join(format!("{name}.download"))
                    .try_exists()
                    .unwrap_or(true)
            {
                return vec![];
            }
            let value = if target.desktop {
                name
            } else {
                path.to_string_lossy().into_owned()
            };
            data.extend(value.encode_utf16());
            data.push(0);
        }
        data.push(0);
        let ok = unsafe {
            rr_finish_drop(
                target.x,
                target.y,
                target.handle,
                target.pid,
                target.desktop,
                data.as_ptr(),
                data.len(),
            )
        };
        if ok {
            vec!["ok".into()]
        } else {
            vec![]
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn explorer_drop_rejects_paths_and_unknown_tickets() {
        for file in [
            "",
            ".",
            "..",
            "../a",
            r"a\b",
            "a:stream",
            "a\0b",
            "a.",
            "x ",
            "con.txt",
            "LPT²",
            "COM1 .txt",
            "nul",
            "CONOUT$",
        ] {
            assert!(!plain_name(file));
        }
        assert!(plain_name("文 档.txt"));
        assert!(plain_name("COM10.txt"));
        assert!(DropTargets::default()
            .finish("unknown", vec!["a.txt".into()])
            .is_empty());
    }
}
