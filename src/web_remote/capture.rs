use hbb_common::{
    anyhow::Context,
    log,
    tokio::sync::{mpsc, oneshot},
    ResultType,
};
use scrap::{
    codec::{EncoderApi, EncoderCfg},
    Capturer, Display, EncodeFrame, TraitCapturer, VpxEncoder, VpxEncoderConfig, VpxVideoCodecId,
    STRIDE_ALIGN,
};
use std::{
    io::ErrorKind,
    thread,
    time::{Duration, Instant},
};

const FRAME_PERIOD: Duration = Duration::from_millis(40);

#[derive(Clone, Copy)]
pub(super) struct DisplayBounds {
    pub x: i32,
    pub y: i32,
    pub width: u32,
    pub height: u32,
}

pub(super) async fn start() -> ResultType<(DisplayBounds, mpsc::Receiver<Vec<u8>>)> {
    let (frames, receiver) = mpsc::channel(1);
    let (ready, initialized) = oneshot::channel();
    thread::Builder::new()
        .name("web-remote-capture".into())
        .spawn(move || {
            let (bounds, capturer, encoder) = match initialize() {
                Ok(capture) => capture,
                Err(err) => {
                    let _ = ready.send(Err(err));
                    return;
                }
            };
            if ready.send(Ok(bounds)).is_err() {
                return;
            }

            if let Err(err) = capture_frames(capturer, encoder, &frames) {
                if !frames.is_closed() {
                    log::warn!("Web remote capture stopped: {err:#}");
                }
            }
        })
        .context("Could not start the web remote capture thread")?;

    let bounds = initialized
        .await
        .context("Web remote capture stopped during initialization")??;
    Ok((bounds, receiver))
}

fn initialize() -> ResultType<(DisplayBounds, Capturer, VpxEncoder)> {
    let display = Display::all()
        .context("Could not enumerate web remote displays")?
        .into_iter()
        .find(|display| display.is_online() && display.is_primary())
        .context("No active primary display available for web remote capture")?;
    let (x, y) = display.origin();
    let bounds = DisplayBounds {
        x,
        y,
        width: display.width() as u32,
        height: display.height() as u32,
    };
    let capturer = Capturer::new(display).context("Could not capture the primary display")?;
    let encoder = VpxEncoder::new(
        EncoderCfg::VPX(VpxEncoderConfig {
            width: bounds.width,
            height: bounds.height,
            quality: 1.0,
            codec: VpxVideoCodecId::VP8,
            keyframe_interval: Some(50),
        }),
        false,
    )
    .context("Could not initialize the web remote VP8 encoder")?;
    Ok((bounds, capturer, encoder))
}

fn capture_frames(
    mut capturer: Capturer,
    mut encoder: VpxEncoder,
    frames: &mpsc::Sender<Vec<u8>>,
) -> ResultType<()> {
    let started = Instant::now();
    let mut yuv = Vec::new();
    let mut conversion_buffer = Vec::new();
    let mut sent_keyframe = false;
    let mut send_packet = |packet: EncodeFrame<'_>| -> ResultType<()> {
        if !packet.data.is_empty() && (sent_keyframe || packet.key) {
            frames.blocking_send(packet.data.to_vec())?;
            sent_keyframe = true;
        }
        Ok(())
    };

    while !frames.is_closed() {
        let cycle = Instant::now();
        // Wait before encoding when the queue is full so VP8 reference frames stay intact.
        if frames.capacity() > 0 {
            match capturer.frame(FRAME_PERIOD) {
                Ok(frame) => {
                    let input = frame.to(encoder.yuvfmt(), &mut yuv, &mut conversion_buffer)?;
                    let timestamp = started.elapsed().as_millis() as i64;
                    encoder
                        .encode(timestamp, input.yuv()?, STRIDE_ALIGN)?
                        .try_for_each(&mut send_packet)?;
                    encoder.flush()?.try_for_each(&mut send_packet)?;
                }
                Err(err) if err.kind() == ErrorKind::WouldBlock => {}
                Err(err) => return Err(err).context("Could not grab the primary display frame"),
            }
        }
        thread::sleep(FRAME_PERIOD.saturating_sub(cycle.elapsed()));
    }
    Ok(())
}
