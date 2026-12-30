//! Synthetic D3D11 frames, real codec, local in-memory service only.
use super::*;
use std::{mem, ptr};
use winapi::{
    shared::{
        dxgi::{CreateDXGIFactory1, IDXGIFactory1},
        dxgiformat::DXGI_FORMAT_B8G8R8A8_UNORM,
        dxgitype::DXGI_SAMPLE_DESC,
        winerror::DXGI_ERROR_NOT_FOUND,
    },
    um::{d3d11::*, d3dcommon::D3D_DRIVER_TYPE_UNKNOWN, unknwnbase::IUnknown},
    Interface,
};

struct Com<T>(*mut T);

impl<T> Drop for Com<T> {
    fn drop(&mut self) {
        if !self.0.is_null() {
            unsafe { (*(self.0 as *mut IUnknown)).Release() };
        }
    }
}

unsafe fn texture(
    device: *mut ID3D11Device,
    width: u32,
    height: u32,
    shade: u8,
) -> Com<ID3D11Texture2D> {
    texture_with_bind(
        device,
        width,
        height,
        shade,
        D3D11_BIND_SHADER_RESOURCE | D3D11_BIND_RENDER_TARGET,
    )
}

unsafe fn texture_with_bind(
    device: *mut ID3D11Device,
    width: u32,
    height: u32,
    shade: u8,
    bind: u32,
) -> Com<ID3D11Texture2D> {
    let pixels = pixels(width, height, shade);
    let desc = D3D11_TEXTURE2D_DESC {
        Width: width,
        Height: height,
        MipLevels: 1,
        ArraySize: 1,
        Format: DXGI_FORMAT_B8G8R8A8_UNORM,
        SampleDesc: DXGI_SAMPLE_DESC {
            Count: 1,
            Quality: 0,
        },
        Usage: D3D11_USAGE_DEFAULT,
        BindFlags: bind,
        CPUAccessFlags: 0,
        MiscFlags: if bind & D3D11_BIND_RENDER_TARGET != 0 {
            D3D11_RESOURCE_MISC_SHARED
        } else {
            0
        },
    };
    let data = D3D11_SUBRESOURCE_DATA {
        pSysMem: pixels.as_ptr() as _,
        SysMemPitch: width * 4,
        SysMemSlicePitch: 0,
    };
    let mut raw = ptr::null_mut();
    assert_eq!((*device).CreateTexture2D(&desc, &data, &mut raw), 0);
    Com(raw)
}

fn pixels(width: u32, height: u32, shade: u8) -> Vec<u8> {
    [shade, shade, shade, 255].repeat((width * height) as usize)
}

#[test]
fn codec_failure_isolation() {
    assert_ne!(
        failure_key(CodecFormat::H264),
        failure_key(CodecFormat::H265)
    );
    assert_ne!(
        failure_key(CodecFormat::H264),
        qsv::failure_key(CodecFormat::H264)
    );
}

#[test]
#[ignore = "needs D3D11 hardware with H.264 and H.265"]
fn threaded_gpu_round_trip() {
    unsafe {
        let mut raw_factory = ptr::null_mut();
        assert_eq!(
            CreateDXGIFactory1(&IDXGIFactory1::uuidof(), &mut raw_factory),
            0
        );
        let factory = Com(raw_factory as *mut IDXGIFactory1);
        let mut tested = 0;
        for index in 0.. {
            let mut raw_adapter = ptr::null_mut();
            let result = (*factory.0).EnumAdapters1(index, &mut raw_adapter);
            if result == DXGI_ERROR_NOT_FOUND {
                break;
            }
            assert_eq!(result, 0);
            let adapter = Com(raw_adapter);
            let mut desc = mem::zeroed();
            assert_eq!((*adapter.0).GetDesc1(&mut desc), 0);
            let vendor = match desc.VendorId {
                0x10de => "NV",
                0x1002 => "AMF",
                0x8086 => "MFX",
                _ => continue,
            };
            let luid = ((desc.AdapterLuid.HighPart as i64) << 32) | desc.AdapterLuid.LowPart as i64;
            let mut raw_device = ptr::null_mut();
            let mut raw_context = ptr::null_mut();
            assert_eq!(
                D3D11CreateDevice(
                    adapter.0 as _,
                    D3D_DRIVER_TYPE_UNKNOWN,
                    ptr::null_mut(),
                    D3D11_CREATE_DEVICE_BGRA_SUPPORT | D3D11_CREATE_DEVICE_VIDEO_SUPPORT,
                    ptr::null(),
                    0,
                    D3D11_SDK_VERSION,
                    &mut raw_device,
                    ptr::null_mut(),
                    &mut raw_context,
                ),
                0
            );
            let device = Com(raw_device);
            let _context = Com(raw_context);
            for format in [CodecFormat::H264, CodecFormat::H265] {
                for size in [(640, 400), (480, 300), (1728, 1080), (2560, 1600)] {
                    let feature = serde_json::json!({"vendor":vendor,"driver":"FFMPEG","luid":luid,"data_format":format!("{format:?}")});
                    let cfg = EncoderCfg::VRAM(VRamEncoderConfig {
                        device: AdapterDevice {
                            device: device.0 as _,
                            vendor_id: desc.VendorId,
                            luid,
                        },
                        initial_fps: 120,
                        width: size.0,
                        height: size.1,
                        quality: 0.67,
                        keyframe_interval: None,
                        feature: serde_json::from_value(feature).unwrap(),
                    });
                    let display = 9001;
                    let sp = GenericService::new("gpu-test".to_owned(), false);
                    let (tx, mut rx) = unbounded_channel();
                    sp.on_subscribe(ConnInner::new(17, None, Some(tx)));
                    let (ack, recv) = unbounded_channel();
                    FRAME_FETCHED_NOTIFIERS
                        .lock()
                        .unwrap()
                        .insert(display, (ack, Arc::new(TokioMutex::new(recv))));
                    let native = if size.0 > 640 { (2560, 1600) } else { (640, 400) };
                    eprintln!("Testing {vendor} {format:?} {size:?}");
                    let worker =
                        Worker::start(&cfg, format, native, 120, 0.67, &sp, display).unwrap();
                    #[cfg(feature = "perf-diagnostics")]
                    {
                        #[cfg(feature = "single-media")]
                        let enabled = vendor == "MFX";
                        #[cfg(not(feature = "single-media"))]
                        let enabled = vendor == "MFX"
                            && std::env::var("RUSTREACH_MEDIA_ENGINE").as_deref() == Ok("experimental");
                        assert_eq!(rr_media_active(worker.pool.0) != 0, enabled);
                        eprintln!("NV12 pipeline active={enabled}");
                    }
                    let mut scaler = worker.scaled_input().then(|| {
                        scrap::dxgi::scale::TextureScaler::new(
                            AdapterDevice {
                                device: device.0 as _,
                                vendor_id: desc.VendorId,
                                luid,
                            },
                            native,
                            size,
                        )
                        .unwrap()
                    });
                    let dark = texture(device.0, native.0 as _, native.1 as _, 12);
                    #[cfg(feature = "single-media")]
                    let light = texture_with_bind(device.0, native.0 as _, native.1 as _, 240, D3D11_BIND_SHADER_RESOURCE);
                    #[cfg(not(feature = "single-media"))]
                    let light = texture(device.0, native.0 as _, native.1 as _, 240);
                    let bad = texture(device.0, 320, 240, 0);
                    let period = Duration::from_millis(8);
                    assert!(!worker.submit(
                        &Frame::Texture((bad.0 as _, 0)),
                        0,
                        period,
                        0.67,
                        false,
                        Instant::now()
                    ));
                    let mut send = |n: i64| {
                        let source = if n % 2 == 0 { dark.0 } else { light.0 };
                        let f = Frame::Texture((source as _, 0));
                        let f = if let Some(scale) = scaler.as_mut() {
                            scale.scale(&f).unwrap()
                        } else {
                            f
                        };
                        let interval = if n == 64 {
                            Duration::from_secs(1)
                        } else {
                            period
                        };
                        assert!(worker.submit(
                            &f,
                            n * 10,
                            interval,
                            if n >= 64 { 1.0 } else { 0.67 },
                            n == 64,
                            Instant::now()
                        ));
                    };
                    // Exercise the actual adapter when the decoder advertises
                    // texture output, in addition to checking pixels in RAM.
                    let mut direct = scrap::codec::Decoder::new(format, Some(luid));
                    let mut decoder = scrap::codec::Decoder::new(format, None);
                    assert!(decoder.valid());
                    let mut rgb = scrap::ImageRgb::new(scrap::ImageFormat::ABGR, 1);
                    let mut texture = scrap::ImageTexture::default();
                    let mut receive = |n: i64| {
                        let started = Instant::now();
                        let msg = loop {
                            if let Ok((_, msg)) = rx.try_recv() {
                                break msg;
                            }
                            assert!(
                                worker.check(&sp, format).is_ok(),
                                "worker stopped before packet {n}"
                            );
                            assert!(
                                started.elapsed() < Duration::from_secs(2),
                                "missing packet {n}"
                            );
                            std::thread::sleep(Duration::from_millis(1));
                        };
                        let Some(message::Union::VideoFrame(v)) = &msg.union else {
                            panic!()
                        };
                        #[cfg(feature = "single-media")]
                        assert!(v.sender_pipeline_us > 0);
                        let frames = match &v.union {
                            Some(video_frame::Union::H264s(f))
                            | Some(video_frame::Union::H265s(f)) => f,
                            _ => panic!(),
                        };
                        let packet = &frames.frames[0];
                        assert_eq!(packet.pts, n * 10);
                        if n == 0 {
                            assert!(packet.key);
                        }
                        let mut pixels = true;
                        if direct.diagnostic_backend() == "gpu_vram" {
                            assert!(direct.handle_video_frame(
                                v.union.as_ref().unwrap(), &mut rgb, &mut texture, &mut pixels, &mut None,
                            ).unwrap());
                            assert!(!pixels && !texture.texture.is_null());
                            assert_eq!((texture.w, texture.h), size);
                            pixels = true;
                        }
                        assert!(decoder.handle_video_frame(
                            v.union.as_ref().unwrap(), &mut rgb, &mut texture, &mut pixels, &mut None,
                        ).unwrap());
                        assert!(pixels);
                        assert_eq!((rgb.w, rgb.h), size);
                        let value = rgb.raw[(rgb.w * rgb.h / 2 + rgb.w / 2) * 4];
                        assert!(
                            if n % 2 == 0 { value < 60 } else { value > 195 },
                            "got {value} for {n}"
                        );
                    };
                    send(0);
                    receive(0);
                    // Hold feedback while replacing 62 pending inputs. An empty capture
                    // must not replace the last update. No further capture after ACK.
                    for n in 1..=63 {
                        send(n);
                    }
                    worker.idle(640, period, 0.67, false);
                    notify_video_frame_fetched(display, 17, None);
                    receive(63);
                    for n in 64..=95 {
                        send(n);
                        notify_video_frame_fetched(display, 17, None);
                        receive(n);
                    }
                    assert_eq!(worker.output.lock().unwrap().count, 34);
                    drop(worker);
                    FRAME_FETCHED_NOTIFIERS.lock().unwrap().remove(&display);
                    tested += 1;
                    eprintln!("verified {vendor} {format:?} {size:?} 34 packets via {} adapter={}", decoder.diagnostic_backend(), direct.diagnostic_backend());
                }
            }
        }
        assert!(tested > 0);
    }
}
