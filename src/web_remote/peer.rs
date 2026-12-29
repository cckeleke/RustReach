use std::{net::IpAddr, sync::Arc, time::Duration};

use bytes::Bytes;
use hbb_common::{bail, log, tokio, ResultType};
use tokio::{
    sync::{watch, Mutex, OwnedSemaphorePermit},
    time::{interval, timeout, Instant},
};
use webrtc::{
    api::{
        interceptor_registry::register_default_interceptors,
        media_engine::{MediaEngine, MIME_TYPE_VP8},
        APIBuilder,
    },
    interceptor::registry::Registry,
    media::Sample,
    peer_connection::{
        configuration::RTCConfiguration, peer_connection_state::RTCPeerConnectionState,
        sdp::session_description::RTCSessionDescription, RTCPeerConnection,
    },
    rtp_transceiver::{
        rtp_codec::{RTCRtpCodecCapability, RTCRtpCodecParameters, RTPCodecType},
        rtp_sender::RTCRtpSender,
    },
    track::track_local::{track_local_static_sample::TrackLocalStaticSample, TrackLocal},
};

use super::{capture, input::SessionInput};

const FRAME_INTERVAL: Duration = Duration::from_millis(40);
const CONNECTION_TIMEOUT: Duration = Duration::from_secs(15);
const HEARTBEAT_TIMEOUT: Duration = Duration::from_secs(12);

struct Control {
    input: SessionInput,
    heartbeat: Instant,
    channel_opened: bool,
    input_allowed: bool,
}

pub(super) async fn accept(
    offer: RTCSessionDescription,
    slot: OwnedSemaphorePermit,
    remote: IpAddr,
) -> ResultType<RTCSessionDescription> {
    let mut media = MediaEngine::default();
    let vp8 = RTCRtpCodecCapability {
        mime_type: MIME_TYPE_VP8.to_owned(),
        clock_rate: 90_000,
        ..Default::default()
    };
    media.register_codec(
        RTCRtpCodecParameters {
            capability: vp8.clone(),
            payload_type: 96,
            ..Default::default()
        },
        RTPCodecType::Video,
    )?;
    let registry = register_default_interceptors(Registry::new(), &mut media)?;
    let api = APIBuilder::new()
        .with_media_engine(media)
        .with_interceptor_registry(registry)
        .build();
    let connection = Arc::new(api.new_peer_connection(RTCConfiguration::default()).await?);

    let result = prepare(connection.clone(), offer, vp8, slot, remote).await;
    if result.is_err() {
        if let Err(err) = connection.close().await {
            log::debug!("Web remote peer close failed: {err}");
        }
    }
    result
}

async fn prepare(
    peer: Arc<RTCPeerConnection>,
    offer: RTCSessionDescription,
    vp8: RTCRtpCodecCapability,
    slot: OwnedSemaphorePermit,
    remote: IpAddr,
) -> ResultType<RTCSessionDescription> {
    let (display, frames) = timeout(Duration::from_secs(5), capture::start()).await??;
    let control = Arc::new(Mutex::new(Some(Control {
        input: SessionInput::new(display.x, display.y, display.width, display.height),
        heartbeat: Instant::now(),
        channel_opened: false,
        input_allowed: keyboard_allowed(),
    })));
    let (state_sender, state) = watch::channel(RTCPeerConnectionState::New);
    peer.on_peer_connection_state_change(Box::new(move |next| {
        state_sender.send_replace(next);
        Box::pin(async {})
    }));
    let input_control = control.clone();
    peer.on_data_channel(Box::new(move |channel| {
        let control = input_control.clone();
        Box::pin(async move {
            if channel.label() != "rustreach-input"
                || !channel.ordered()
                || channel.max_retransmits().is_some()
                || channel.max_packet_lifetime().is_some()
            {
                return;
            }
            {
                let mut state = control.lock().await;
                match state.as_mut() {
                    Some(state) if !state.channel_opened => state.channel_opened = true,
                    _ => return,
                }
            }
            let on_message = control.clone();
            channel.on_message(Box::new(move |message| {
                let control = on_message.clone();
                Box::pin(async move {
                    let mut state = control.lock().await;
                    if let Some(state) = state.as_mut() {
                        if message.data.as_ref() == b"ping" {
                            state.heartbeat = Instant::now();
                        } else if message.is_string && state.input_allowed {
                            if let Err(err) = state.input.apply(&message.data) {
                                log::trace!("Web remote input ignored: {err}");
                            }
                        }
                    }
                })
            }));
            channel.on_close(Box::new(move || {
                let control = control.clone();
                Box::pin(async move {
                    control.lock().await.take();
                })
            }));
        })
    }));

    let track = Arc::new(TrackLocalStaticSample::new(
        vp8,
        "screen".into(),
        "rustreach".into(),
    ));
    let sender = peer
        .add_track(track.clone() as Arc<dyn TrackLocal + Send + Sync>)
        .await?;
    peer.set_remote_description(offer).await?;
    let answer = peer.create_answer(None).await?;
    let mut gathering = peer.gathering_complete_promise().await;
    peer.set_local_description(answer).await?;
    timeout(Duration::from_secs(6), gathering.recv()).await?;
    let answer = peer
        .local_description()
        .await
        .ok_or_else(|| hbb_common::anyhow::anyhow!("Missing WebRTC answer"))?;

    tokio::spawn(async move {
        let _slot = slot;
        let listener = tokio::spawn(read_feedback(sender));
        if let Err(err) = stream(track, frames, state, &control, remote).await {
            log::debug!("Web remote stream ended: {err}");
        }
        control.lock().await.take();
        listener.abort();
        if let Err(err) = peer.close().await {
            log::debug!("Web remote peer close failed: {err}");
        }
    });
    Ok(answer)
}

async fn read_feedback(sender: Arc<RTCRtpSender>) {
    let mut packet = [0; 1500];
    while sender.read(&mut packet).await.is_ok() {}
}

async fn stream(
    track: Arc<TrackLocalStaticSample>,
    mut frames: tokio::sync::mpsc::Receiver<Vec<u8>>,
    mut state: watch::Receiver<RTCPeerConnectionState>,
    control: &Mutex<Option<Control>>,
    remote: IpAddr,
) -> ResultType<()> {
    timeout(CONNECTION_TIMEOUT, async {
        while *state.borrow_and_update() != RTCPeerConnectionState::Connected {
            state.changed().await?;
        }
        Ok::<_, watch::error::RecvError>(())
    })
    .await??;
    let mut wait_for_keyframe = true;
    let mut watch_input = interval(Duration::from_secs(1));
    loop {
        tokio::select! {
            changed = state.changed() => {
                changed?;
                if *state.borrow() != RTCPeerConnectionState::Connected {
                    return Ok(());
                }
            }
            _ = watch_input.tick() => {
                if !super::access_allowed(remote) { return Ok(()); }
                match control.lock().await.as_ref() {
                    Some(control) if control.heartbeat.elapsed() <= HEARTBEAT_TIMEOUT
                        && control.input_allowed == keyboard_allowed() => {}
                    _ => return Ok(()),
                }
            }
            frame = frames.recv() => {
                let Some(frame) = frame else { bail!("Display capture ended"); };
                if wait_for_keyframe && !frame.first().map_or(false, |byte| byte & 1 == 0) {
                    continue;
                }
                wait_for_keyframe = false;
                track.write_sample(&Sample {
                    data: Bytes::from(frame),
                    duration: FRAME_INTERVAL,
                    ..Default::default()
                }).await?;
            }
        }
    }
}

fn keyboard_allowed() -> bool {
    crate::server::Connection::is_permission_enabled_locally(
        base::config::keys::OPTION_ENABLE_KEYBOARD,
    )
}
