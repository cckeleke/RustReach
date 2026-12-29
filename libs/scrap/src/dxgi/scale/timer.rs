//! Optional diagnostic. Never flush or wait for a result on the capture worker.
use super::*;

pub struct ScaleTimer {
    ctx: ComPtr<ID3D11DeviceContext>,
    clock: ComPtr<ID3D11Query>,
    start: ComPtr<ID3D11Query>,
    end: ComPtr<ID3D11Query>,
    pending: bool,
    recording: bool,
}

impl ScaleTimer {
    pub fn new(scaler: &TextureScaler) -> io::Result<Self> {
        unsafe {
            let mut device = ComPtr(ptr::null_mut());
            (*scaler.immediate.0).GetDevice(&mut device.0);
            let query = |kind| {
                let desc = D3D11_QUERY_DESC {
                    Query: kind,
                    MiscFlags: 0,
                };
                let mut q = ComPtr(ptr::null_mut());
                checked((*device.0).CreateQuery(&desc, &mut q.0))?;
                Ok::<_, io::Error>(q)
            };
            let mut ctx = ComPtr(ptr::null_mut());
            (*device.0).GetImmediateContext(&mut ctx.0);
            Ok(Self {
                ctx,
                clock: query(D3D11_QUERY_TIMESTAMP_DISJOINT)?,
                start: query(D3D11_QUERY_TIMESTAMP)?,
                end: query(D3D11_QUERY_TIMESTAMP)?,
                pending: false,
                recording: false,
            })
        }
    }

    unsafe fn ready<T>(&self, q: &ComPtr<ID3D11Query>, out: &mut T) -> io::Result<bool> {
        let hr = (*self.ctx.0).GetData(
            q.0 as _,
            out as *mut T as _,
            mem::size_of::<T>() as _,
            D3D11_ASYNC_GETDATA_DONOTFLUSH,
        );
        checked(hr)?;
        Ok(hr == S_OK)
    }

    pub fn begin(&mut self) -> io::Result<Option<std::time::Duration>> {
        if self.recording {
            return Err(invalid());
        }
        let mut elapsed = None;
        unsafe {
            if self.pending {
                let mut clock: D3D11_QUERY_DATA_TIMESTAMP_DISJOINT = mem::zeroed();
                let (mut start, mut end) = (0u64, 0u64);
                if !self.ready(&self.clock, &mut clock)?
                    || !self.ready(&self.start, &mut start)?
                    || !self.ready(&self.end, &mut end)?
                {
                    return Ok(None);
                }
                if clock.Disjoint == FALSE && clock.Frequency != 0 && end >= start {
                    let ns = (end - start) as u128 * 1_000_000_000 / clock.Frequency as u128;
                    if ns <= u64::MAX as u128 {
                        elapsed = Some(std::time::Duration::from_nanos(ns as u64));
                    }
                }
                self.pending = false;
            }
            (*self.ctx.0).Begin(self.clock.0 as _);
            (*self.ctx.0).End(self.start.0 as _);
            self.recording = true;
        }
        Ok(elapsed)
    }

    pub fn finish(&mut self) {
        if self.recording {
            unsafe {
                (*self.ctx.0).End(self.end.0 as _);
                (*self.ctx.0).End(self.clock.0 as _);
            }
            self.recording = false;
            self.pending = true;
        }
    }
}

impl Drop for ScaleTimer {
    fn drop(&mut self) {
        self.finish();
    }
}
