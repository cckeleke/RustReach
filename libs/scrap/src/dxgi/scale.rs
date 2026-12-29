//! One capture worker, one D3D11 immediate context. No staging/readback on this path.
use super::*;
mod shader;
mod timer;
pub use timer::ScaleTimer;

struct VideoBlit {
    device: ComPtr<ID3D11VideoDevice>,
    context: ComPtr<ID3D11VideoContext>,
    modes: ComPtr<ID3D11VideoProcessorEnumerator>,
    processor: ComPtr<ID3D11VideoProcessor>,
    output: ComPtr<ID3D11VideoProcessorOutputView>,
}

pub struct TextureScaler {
    video: Option<VideoBlit>,
    target: ComPtr<ID3D11Texture2D>,
    source: (usize, usize),
    size: (usize, usize),
    immediate: ComPtr<ID3D11DeviceContext>,
    shader: Option<shader::Blit>,
    allow_shader: bool,
    compatible: Option<(
        ComPtr<ID3D11Texture2D>,
        ComPtr<ID3D11VideoProcessorInputView>,
    )>,
}

#[track_caller]
fn checked(hr: HRESULT) -> io::Result<()> {
    if hr < 0 {
        return Err(io::Error::new(
            io::ErrorKind::Other,
            format!("D3D11 {hr:#x} at {}", std::panic::Location::caller()),
        ));
    }
    Ok(())
}

fn invalid() -> io::Error {
    io::ErrorKind::InvalidInput.into()
}

fn rect((w, h): (usize, usize)) -> RECT {
    RECT {
        left: 0,
        top: 0,
        right: w as _,
        bottom: h as _,
    }
}

impl TextureScaler {
    #[cfg(test)]
    pub(crate) fn test_shader(&mut self, enable: bool) {
        self.allow_shader = enable;
    }

    pub fn path(&self) -> &'static str {
        if self.compatible.is_some() {
            "video_copy"
        } else if self.shader.is_some() {
            "shader"
        } else {
            "video"
        }
    }

    /// # Safety
    /// The non-null device must be the live capture worker's ID3D11Device.
    pub unsafe fn new(
        adapter: AdapterDevice,
        source: (usize, usize),
        size: (usize, usize),
    ) -> io::Result<Self> {
        let dev = adapter.device as *mut ID3D11Device;
        if dev.is_null()
            || size.0 == 0
            || size.1 == 0
            || size.0 > source.0
            || size.1 > source.1
            || source.0 > 16384
            || source.1 > 16384
            || size == source
            || size.0 % 2 != 0
            || size.1 % 2 != 0
        {
            return Err(invalid());
        }
        let mut immediate = ComPtr(ptr::null_mut());
        (*dev).GetImmediateContext(&mut immediate.0);
        if immediate.is_null() {
            return Err(invalid());
        }
        let mut desc: D3D11_TEXTURE2D_DESC = mem::zeroed();
        desc.Width = size.0 as _;
        desc.Height = size.1 as _;
        desc.MipLevels = 1;
        desc.ArraySize = 1;
        desc.SampleDesc.Count = 1;
        desc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
        desc.Usage = D3D11_USAGE_DEFAULT;
        desc.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
        desc.MiscFlags = D3D11_RESOURCE_MISC_SHARED;
        let mut target = ComPtr(ptr::null_mut());
        checked((*dev).CreateTexture2D(&desc, ptr::null(), &mut target.0))?;
        Ok(Self {
            video: None,
            target,
            source,
            size,
            immediate,
            compatible: None,
            shader: None,
            allow_shader: adapter.vendor_id == 0x8086
                && source.0 <= size.0 * 2
                && source.1 <= size.1 * 2,
        })
    }

    // A successful shader path never needs a video processor. Initialize
    // it once on fallback, with the original filter and compatibility copy.
    unsafe fn create_video_blit(&self) -> io::Result<VideoBlit> {
        let source = self.source;
        let size = self.size;
        let mut owner = ComPtr(ptr::null_mut());
        (*self.target.0).GetDevice(&mut owner.0);
        let dev = owner.0;
        let immediate = &self.immediate;
        let mut device = ComPtr::<ID3D11VideoDevice>(ptr::null_mut());
        let mut context = ComPtr::<ID3D11VideoContext>(ptr::null_mut());
        checked((*dev).QueryInterface(&IID_ID3D11VideoDevice, &mut device.0 as *mut _ as _))?;
        checked(
            (*immediate.0).QueryInterface(&IID_ID3D11VideoContext, &mut context.0 as *mut _ as _),
        )?;
        let rate = DXGI_RATIONAL {
            Numerator: 60,
            Denominator: 1,
        };
        let desc = D3D11_VIDEO_PROCESSOR_CONTENT_DESC {
            InputFrameFormat: D3D11_VIDEO_FRAME_FORMAT_PROGRESSIVE,
            InputFrameRate: rate,
            OutputFrameRate: rate,
            InputWidth: source.0 as _,
            InputHeight: source.1 as _,
            OutputWidth: size.0 as _,
            OutputHeight: size.1 as _,
            Usage: D3D11_VIDEO_USAGE_OPTIMAL_SPEED,
        };
        let mut modes = ComPtr(ptr::null_mut());
        checked((*device.0).CreateVideoProcessorEnumerator(&desc, &mut modes.0))?;
        let mut processor = ComPtr(ptr::null_mut());
        checked((*device.0).CreateVideoProcessor(modes.0, 0, &mut processor.0))?;
        (*context.0).VideoProcessorSetStreamAutoProcessingMode(processor.0, 0, FALSE);
        (*context.0).VideoProcessorSetStreamFrameFormat(
            processor.0,
            0,
            D3D11_VIDEO_FRAME_FORMAT_PROGRESSIVE,
        );
        (*context.0).VideoProcessorSetStreamSourceRect(processor.0, 0, TRUE, &rect(source));
        (*context.0).VideoProcessorSetStreamDestRect(processor.0, 0, TRUE, &rect(size));
        (*context.0).VideoProcessorSetOutputTargetRect(processor.0, TRUE, &rect(size));
        let mut view: D3D11_VIDEO_PROCESSOR_OUTPUT_VIEW_DESC = mem::zeroed();
        view.ViewDimension = D3D11_VPOV_DIMENSION_TEXTURE2D;
        let mut output = ComPtr(ptr::null_mut());
        checked((*device.0).CreateVideoProcessorOutputView(
            self.target.0 as _,
            modes.0,
            &view,
            &mut output.0,
        ))?;
        Ok(VideoBlit {
            device,
            context,
            modes,
            processor,
            output,
        })
    }

    /// # Safety
    /// Texture frames must be live ID3D11Texture2D objects from this capture device.
    /// Consume the output on the same worker before the next blit.
    pub unsafe fn scale(&mut self, frame: &Frame<'_>) -> io::Result<Frame<'_>> {
        let Frame::Texture((raw, 0)) = frame else {
            return Err(invalid());
        };
        let texture = *raw as *mut ID3D11Texture2D;
        if texture.is_null() {
            return Err(invalid());
        }
        let mut desc = mem::zeroed();
        (*texture).GetDesc(&mut desc);
        if (desc.Width as usize, desc.Height as usize) != self.source
            || desc.Format != DXGI_FORMAT_B8G8R8A8_UNORM
            || desc.ArraySize != 1
            || desc.MipLevels != 1
            || desc.SampleDesc.Count != 1
        {
            return Err(invalid());
        }
        // Do not keep a view of a borrowed surface across ReleaseFrame.
        // Larger reductions retain the video processor's wider filter.
        if self.allow_shader
            && self.compatible.is_none()
            && desc.BindFlags & D3D11_BIND_SHADER_RESOURCE != 0
        {
            let result = (|| {
                if self.shader.is_none() {
                    self.shader = Some(shader::Blit::new(self.target.0)?);
                }
                self.shader
                    .as_ref()
                    .ok_or_else(invalid)?
                    .draw(self.immediate.0, texture)
            })();
            match result {
                Ok(()) => return Ok(Frame::Texture((self.target.0 as _, 0))),
                Err(err) => {
                    hbb_common::log::warn!(
                        "Direct scaling unavailable, using video processor: {err}"
                    );
                    self.allow_shader = false;
                    self.shader = None;
                }
            }
        }
        self.shader = None;
        self.allow_shader = false;
        if self.video.is_none() {
            self.video = Some(self.create_video_blit()?);
        }
        let video = self.video.as_ref().ok_or_else(invalid)?;
        let mut view: D3D11_VIDEO_PROCESSOR_INPUT_VIEW_DESC = mem::zeroed();
        view.ViewDimension = D3D11_VPIV_DIMENSION_TEXTURE2D;
        // A duplication surface is borrowed only until ReleaseFrame. Never cache its view.
        let mut input = ComPtr(ptr::null_mut());
        if self.compatible.is_none() {
            let hr = (*video.device.0).CreateVideoProcessorInputView(
                texture as _,
                video.modes.0,
                &view,
                &mut input.0,
            );
            if hr == E_INVALIDARG {
                // Some drivers reject shader-only surfaces. Keep a video-compatible
                // copy on this device, with a single view for the entire stream.
                let mut dev = ComPtr(ptr::null_mut());
                (*self.immediate.0).GetDevice(&mut dev.0);
                desc.Usage = D3D11_USAGE_DEFAULT;
                desc.BindFlags = D3D11_BIND_RENDER_TARGET;
                desc.CPUAccessFlags = 0;
                desc.MiscFlags = 0;
                let mut copy = ComPtr(ptr::null_mut());
                checked((*dev.0).CreateTexture2D(&desc, ptr::null(), &mut copy.0))?;
                let mut copied_view = ComPtr(ptr::null_mut());
                checked((*video.device.0).CreateVideoProcessorInputView(
                    copy.0 as _,
                    video.modes.0,
                    &view,
                    &mut copied_view.0,
                ))?;
                self.compatible = Some((copy, copied_view));
            } else {
                checked(hr)?;
            }
        }
        let mut stream: D3D11_VIDEO_PROCESSOR_STREAM = mem::zeroed();
        stream.Enable = TRUE;
        stream.pInputSurface = if let Some((copy, copied_view)) = &self.compatible {
            (*self.immediate.0).CopyResource(copy.0 as _, texture as _);
            copied_view.0
        } else {
            input.0
        };
        checked((*video.context.0).VideoProcessorBlt(
            video.processor.0,
            video.output.0,
            0,
            1,
            &stream,
        ))?;
        Ok(Frame::Texture((self.target.0 as _, 0)))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn unavailable_device_returns_error() {
        unsafe {
            assert!(
                TextureScaler::new(AdapterDevice::default(), (2560, 1600), (1728, 1080)).is_err()
            );
        }
    }

    #[test]
    #[ignore = "requires a physical D3D11 video processor"]
    fn hardware_scales_two_synthetic_frames() -> io::Result<()> {
        unsafe {
            let mut dev = ComPtr(ptr::null_mut());
            let mut ctx = ComPtr(ptr::null_mut());
            checked(D3D11CreateDevice(
                ptr::null_mut(),
                winapi::um::d3dcommon::D3D_DRIVER_TYPE_HARDWARE,
                ptr::null_mut(),
                0,
                ptr::null(),
                0,
                D3D11_SDK_VERSION,
                &mut dev.0,
                ptr::null_mut(),
                &mut ctx.0,
            ))?;
            let adapter = AdapterDevice {
                device: dev.0 as _,
                ..Default::default()
            };
            for bind in [D3D11_BIND_RENDER_TARGET, D3D11_BIND_SHADER_RESOURCE] {
                let mut scaler = TextureScaler::new(adapter, (2560, 1600), (1728, 1080))?;
                scaler.test_shader(bind == D3D11_BIND_SHADER_RESOURCE);
                let mut timer = ScaleTimer::new(&scaler)?;
                let mut desc: D3D11_TEXTURE2D_DESC = mem::zeroed();
                desc.Width = 2560;
                desc.Height = 1600;
                desc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
                desc.ArraySize = 1;
                desc.MipLevels = 1;
                desc.SampleDesc.Count = 1;
                desc.BindFlags = bind;
                let mut src = ComPtr(ptr::null_mut());
                checked((*dev.0).CreateTexture2D(&desc, ptr::null(), &mut src.0))?;
                assert!(scaler.scale(&Frame::Texture((src.0 as _, 90))).is_err());
                desc.Width = 1728;
                desc.Height = 1080;
                desc.BindFlags = 0;
                desc.Usage = D3D11_USAGE_STAGING;
                desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
                let mut staging = ComPtr(ptr::null_mut());
                checked((*dev.0).CreateTexture2D(&desc, ptr::null(), &mut staging.0))?;
                let colors = [0xff0000ffu32, 0xff00ff00, 0xffff0000, 0xffffffff];
                for offset in [0, 1] {
                    let pixels: Vec<u32> = (0..2560 * 1600)
                        .map(|i| colors[((i % 2560) / 1280 + 2 * (i / 2560 / 800) + offset) % 4])
                        .collect();
                    (*ctx.0).UpdateSubresource(
                        src.0 as _,
                        0,
                        ptr::null(),
                        pixels.as_ptr() as _,
                        2560 * 4,
                        0,
                    );
                    let elapsed = timer.begin()?;
                    if offset == 1 {
                        assert!(elapsed.is_some());
                    }
                    let Frame::Texture((output, 0)) =
                        scaler.scale(&Frame::Texture((src.0 as _, 0)))?
                    else {
                        panic!("missing texture")
                    };
                    timer.finish();
                    (*ctx.0).CopyResource(staging.0 as _, output as _);
                    let mut map = mem::zeroed();
                    checked((*ctx.0).Map(staging.0 as _, 0, D3D11_MAP_READ, 0, &mut map))?;
                    let actual =
                        [(432, 270), (1296, 270), (432, 810), (1296, 810)].map(|(x, y)| {
                            (map.pData as *const u8)
                                .add(y * map.RowPitch as usize + x * 4)
                                .cast::<u32>()
                                .read_unaligned()
                        });
                    (*ctx.0).Unmap(staging.0 as _, 0);
                    for (i, pixel) in actual.iter().enumerate() {
                        for shift in [0, 8, 16] {
                            assert!(
                                ((pixel >> shift) & 255u32)
                                    .abs_diff((colors[(i + offset) % 4] >> shift) & 255u32)
                                    <= 8,
                                "{:x?}",
                                actual
                            );
                        }
                    }
                }
                assert_eq!(scaler.video.is_none(), scaler.path() == "shader");
                println!(
                    "synthetic bind={} gpu_copy={}",
                    bind,
                    scaler.compatible.is_some()
                );
            }
            Ok(())
        }
    }
}
