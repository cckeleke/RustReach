//! Separate, opt-in metrics sink. Never copy general application logs.
use std::{
    io::Write,
    sync::{
        mpsc::{sync_channel, SyncSender},
        OnceLock,
    },
    time::{Duration, Instant},
};
use winapi::um::pdh::*;

static SINK: OnceLock<Option<SyncSender<String>>> = OnceLock::new();

pub(super) fn active() -> bool {
    SINK.get_or_init(|| {
        let token = std::env::var("RUSTREACH_TEST_RUN").ok()?;
        if token.len() != 32 || !token.bytes().all(|b| b.is_ascii_hexdigit()) { return None; }
        let path = std::env::current_exe().ok()?.parent()?.join("metrics").join(token);
        if !path.is_dir() { return None; }
        let mut file = std::fs::File::options().write(true).create_new(true)
            .open(path.join(format!("video-{}.log",std::process::id()))).ok()?;
        let (tx,rx) = sync_channel::<String>(128);
        std::thread::Builder::new().name("video-metrics".into()).spawn(move || {
            let mut counters = Counters::new();
            let mut last = Instant::now();
            let start = last;
            while start.elapsed() < Duration::from_secs(3600) {
                let wait = Duration::from_secs(5).saturating_sub(last.elapsed());
                match rx.recv_timeout(wait) {
                    Ok(row) => if writeln!(file,"{row}").is_err() { break; },
                    Err(std::sync::mpsc::RecvTimeoutError::Timeout) => {},
                    Err(_) => break,
                }
                if last.elapsed() >= Duration::from_secs(5) {
                    last = Instant::now();
                    let sample = counters.as_mut().map(|c| c.read()).unwrap_or_default();
                    let _ = writeln!(file,"{} system cpu_pct={} gpu_busy_pct={} gpu_encode_pct={} gpu_decode_pct={} app_gpu_busy_pct={} other_gpu_pct={}",
                        hbb_common::get_time(),pct(sample[0]),pct(sample[1]),pct(sample[2]),pct(sample[3]),pct(sample[4]),pct(sample[5]));
                }
            }
        }).ok()?;
        Some(tx)
    }).is_some()
}

pub(super) fn send(row: std::fmt::Arguments<'_>) {
    if let Some(Some(tx)) = SINK.get() {
        let _ = tx.try_send(format!("{} {row}", hbb_common::get_time()));
    }
}

fn pct(v: Option<f64>) -> String {
    v.filter(|x| x.is_finite())
        .map(|x| format!("{:.1}", x.clamp(0., 100.)))
        .unwrap_or_else(|| "NA".into())
}

struct Counters {
    query: PDH_HQUERY,
    cpu: PDH_HCOUNTER,
    gpu: PDH_HCOUNTER,
}
impl Drop for Counters {
    fn drop(&mut self) {
        unsafe {
            PdhCloseQuery(self.query);
        }
    }
}

impl Counters {
    fn new() -> Option<Self> {
        unsafe {
            let mut c: Self = std::mem::zeroed();
            if PdhOpenQueryA(std::ptr::null(), 0, &mut c.query) != 0 {
                return None;
            }
            PdhAddEnglishCounterA(
                c.query,
                b"\\Processor(_Total)\\% Processor Time\0".as_ptr() as _,
                0,
                &mut c.cpu,
            );
            PdhAddEnglishCounterA(
                c.query,
                b"\\GPU Engine(*)\\Utilization Percentage\0".as_ptr() as _,
                0,
                &mut c.gpu,
            );
            PdhCollectQueryData(c.query);
            Some(c)
        }
    }

    fn read(&mut self) -> [Option<f64>; 6] {
        let mut out = [None; 6];
        unsafe {
            if PdhCollectQueryData(self.query) != 0 {
                return out;
            }
            let mut val: PDH_FMT_COUNTERVALUE = std::mem::zeroed();
            if !self.cpu.is_null()
                && PdhGetFormattedCounterValue(
                    self.cpu,
                    PDH_FMT_DOUBLE,
                    std::ptr::null_mut(),
                    &mut val,
                ) == 0
                && val.CStatus <= 1
            {
                out[0] = Some(*val.u.doubleValue());
            }
            if self.gpu.is_null() {
                return out;
            }
            let (mut bytes, mut count) = (0, 0);
            PdhGetFormattedCounterArrayA(
                self.gpu,
                PDH_FMT_DOUBLE,
                &mut bytes,
                &mut count,
                std::ptr::null_mut(),
            );
            if bytes == 0 || bytes > 16 * 1024 * 1024 {
                return out;
            }
            let mut buf = vec![0u64; (bytes as usize + 7) / 8];
            let ptr = buf.as_mut_ptr() as *mut PDH_FMT_COUNTERVALUE_ITEM_A;
            if PdhGetFormattedCounterArrayA(self.gpu, PDH_FMT_DOUBLE, &mut bytes, &mut count, ptr)
                != 0
                || count as usize
                    > buf.len() * 8 / std::mem::size_of::<PDH_FMT_COUNTERVALUE_ITEM_A>()
            {
                return out;
            }
            // Aggregate processes by physical engine. Never export instance names or PIDs.
            let mut engines = std::collections::HashMap::<&str, (f64, f64)>::new();
            let own = format!("pid_{}", std::process::id());
            for item in std::slice::from_raw_parts(ptr, count as usize) {
                if item.szName.is_null() || item.FmtValue.CStatus > 1 {
                    continue;
                }
                let Ok(name) = std::ffi::CStr::from_ptr(item.szName).to_str() else {
                    continue;
                };
                if let Some((process, engine)) = name.split_once("_luid_") {
                    let busy = *item.FmtValue.u.doubleValue();
                    if !busy.is_finite() || busy < 0.0 { continue; }
                    let totals = engines.entry(engine).or_default();
                    totals.0 += busy;
                    if process == own { totals.1 += busy; }
                }
            }
            for (name, (v, local)) in engines {
                // Both shares refer to the same busiest engine, not two independent maxima.
                if out[1].map_or(true, |peak| v > peak) {
                    out[5] = Some(v - local);
                }
                out[4] = Some(out[4].unwrap_or(0.).max(local));
                out[1] = Some(out[1].unwrap_or(0.).max(v));
                for (idx, kind) in [(2, "VideoEncode"), (3, "VideoDecode")] {
                    if name.contains(kind) {
                        out[idx] = Some(out[idx].unwrap_or(0.).max(v));
                    }
                }
            }
        }
        out
    }
}

#[test]
fn system_counters_sample() {
    let mut c = Counters::new().unwrap();
    std::thread::sleep(Duration::from_millis(1100));
    let values = c.read();
    println!("system counter sample {values:?}");
    assert!(values[0].is_some());
    assert_eq!(pct(None), "NA");
    assert_eq!(pct(Some(102.)), "100.0");
}
