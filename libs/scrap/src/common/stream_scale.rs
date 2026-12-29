use super::*;
use crate::convert::{ARGBScale, FilterMode};

/// Limit the short edge, preserving orientation. Zero means native.
pub fn stream_size(native: (usize, usize), limit: u32) -> (usize, usize) {
    let (w, h) = native;
    let short = w.min(h);
    let edge = limit as usize;
    if !matches!(edge, 540 | 720 | 1080 | 1440) || short <= edge || w.max(h) > 32768 {
        return native;
    }
    let even = |x| ((x * edge + short) / (2 * short)) * 2;
    (even(w), even(h))
}

impl Frame<'_> {
    // Keep the full-size capture available for screenshots and display geometry.
    pub fn downsample<'a>(
        &self,
        size: (usize, usize),
        pixels: &'a mut Vec<u8>,
    ) -> ResultType<Frame<'a>> {
        let Frame::PixelBuffer(src) = self else {
            bail!("scaling requires a pixel buffer")
        };
        let (w, h) = size;
        let (sw, sh) = (src.width(), src.height());
        let stride = src.stride()[0];
        if !matches!(src.pixfmt(), Pixfmt::BGRA | Pixfmt::RGBA)
            || w == 0
            || h == 0
            || w > sw
            || h > sh
            || sw > 32768
            || sh > 32768
            || stride < sw * 4
            || stride > i32::MAX as usize
            || src.data().len() / stride < sh
        {
            bail!("invalid stream source or target");
        }
        pixels.resize(w * h * 4, 0);
        // Both formats have four independent channels. Keep the original byte order.
        let status = unsafe {
            ARGBScale(
                src.data().as_ptr(),
                stride as _,
                sw as _,
                sh as _,
                pixels.as_mut_ptr(),
                (w * 4) as _,
                w as _,
                h as _,
                FilterMode::kFilterBilinear,
            )
        };
        if status != 0 {
            bail!("ARGBScale failed: {status}")
        }
        Ok(Frame::PixelBuffer(PixelBuffer::new(
            pixels,
            src.pixfmt(),
            w,
            h,
        )))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn short_edge_is_even_and_never_upscaled() {
        for (limit, size) in [
            (0, (3840, 2160)),
            (1440, (2560, 1440)),
            (1080, (1920, 1080)),
            (720, (1280, 720)),
            (540, (960, 540)),
            (1, (3840, 2160)),
        ] {
            assert_eq!(stream_size((3840, 2160), limit), size);
            assert_eq!(stream_size((2160, 3840), limit), (size.1, size.0));
        }
        assert_eq!(stream_size((1366, 768), 1080), (1366, 768));
        assert_eq!(stream_size((3440, 1440), 720), (1720, 720));
    }

    #[test]
    fn vp9_switches_resolution_without_moving_desktop_landmarks() {
        use crate::codec::{EncoderApi, EncoderCfg};
        let (w, h) = (1920, 1080);
        let mut pixels = vec![0; w * h * 4];
        for y in 0..h {
            for x in 0..w {
                let i = (y * w + x) * 4;
                let white = (x >= w / 2) != (y >= h / 2);
                pixels[i..i + 4].fill(if white { 255 } else { 0 });
            }
        }
        let src = Frame::PixelBuffer(PixelBuffer::with_BGRA(&pixels, w, h));
        let codec = VpxVideoCodecId::VP9;
        let mut dec = VpxDecoder::new(VpxDecoderConfig { codec }).unwrap();
        let (mut buf, mut yuv, mut mid) = (vec![], vec![], vec![]);
        for edge in [720, 540, 0] {
            let size = stream_size((w, h), edge);
            let scaled;
            let frame = if edge != 0 {
                scaled = src.downsample(size, &mut buf).unwrap();
                &scaled
            } else {
                &src
            };
            let mut enc = VpxEncoder::new(
                EncoderCfg::VPX(VpxEncoderConfig {
                    width: size.0 as _,
                    height: size.1 as _,
                    quality: 0.67,
                    codec,
                    keyframe_interval: None,
                }),
                false,
            )
            .unwrap();
            let input = frame.to(enc.yuvfmt(), &mut yuv, &mut mid).unwrap();
            let message = enc.encode_to_message(input, 0).unwrap();
            let packet = &message.vp9s().frames[0];
            assert!(packet.key);
            let img = dec
                .decode(&packet.data)
                .unwrap()
                .next()
                .or_else(|| dec.flush().unwrap().next())
                .unwrap();
            assert_eq!((img.width(), img.height()), size);
            let mut rgb = ImageRgb::new(ImageFormat::ABGR, 4);
            img.to(&mut rgb);
            for x in [0, w / 2 - 8, w / 2 + 8, w - 1] {
                for y in [0, h / 2 - 8, h / 2 + 8, h - 1] {
                    let idx = ((y * size.1 / h) * size.0 + x * size.0 / w) * 4;
                    assert_eq!(rgb.raw[idx] > 128, (x >= w / 2) != (y >= h / 2));
                }
            }
        }
    }

    #[test]
    fn padded_desktop_preserves_quadrants_and_pixel_order() {
        let mut src = vec![0xff; 36 * 8];
        for y in 0..8 {
            for x in 0..8 {
                let i = y * 36 + x * 4;
                src[i..i + 4].copy_from_slice(&[(x / 4) as u8, (y / 4) as u8, 33, 255]);
            }
        }
        let frame = Frame::PixelBuffer(PixelBuffer::with_BGRA(&src, 8, 8));
        let mut pixels = vec![];
        frame.downsample((4, 4), &mut pixels).unwrap();
        for (i, p) in pixels.chunks_exact(4).enumerate() {
            assert_eq!(p, &[(i % 4 / 2) as u8, (i / 8) as u8, 33, 255]);
        }
        assert!(frame.downsample((0, 2), &mut pixels).is_err());
        assert!(frame.downsample((9, 8), &mut pixels).is_err());
    }
}
