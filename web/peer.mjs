export function waitForCandidates(peer, signal) {
  if (signal.aborted) return Promise.reject(signal.reason);
  if (peer.iceGatheringState === 'complete') return Promise.resolve();
  return new Promise((resolve, reject) => {
    const cleanup = () => {
      clearTimeout(timer);
      peer.removeEventListener('icegatheringstatechange', onState);
      signal.removeEventListener('abort', onAbort);
    };
    const onState = () => {
      if (peer.iceGatheringState !== 'complete') return;
      cleanup();
      resolve();
    };
    const onAbort = () => {
      cleanup();
      reject(signal.reason);
    };
    const timer = setTimeout(() => {
      cleanup();
      reject(new Error('等待局域网连接地址超时。'));
    }, 5000);
    peer.addEventListener('icegatheringstatechange', onState);
    signal.addEventListener('abort', onAbort, { once: true });
    onState();
  });
}

export async function negotiate(peer, signal, request = fetch) {
  await peer.setLocalDescription(await peer.createOffer());
  await waitForCandidates(peer, signal);
  const response = await request('/api/web-remote/session', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    credentials: 'same-origin',
    cache: 'no-store',
    redirect: 'error',
    body: JSON.stringify(peer.localDescription.toJSON()),
    signal,
  });
  if (response.status === 404 || response.status === 405) {
    throw new Error('此 RustReach 尚未启用网页接入服务。');
  }
  if (response.status === 401 || response.status === 403) {
    throw new Error('被控端未批准此次连接。');
  }
  if (response.status === 409) throw new Error('被控端正在处理另一条网页远控会话。');
  if (!response.ok) throw new Error('接入服务未能建立会话。');
  const answer = await response.json();
  if (answer?.type !== 'answer' || typeof answer.sdp !== 'string' || !answer.sdp) {
    throw new Error('接入服务返回了无效的连接信息。');
  }
  if (signal.aborted) throw signal.reason;
  await peer.setRemoteDescription({ type: 'answer', sdp: answer.sdp });
}

// One baseline per active session. Don't mix counters across tracks or resets.
export function sampleVideo(report, previous) {
  const rows = [...report.values()];
  const video = rows.find(r => r.type === 'inbound-rtp' && (r.kind ?? r.mediaType) === 'video');
  if (!video) return null;
  const selected = report.get(video.transportId)?.selectedCandidatePairId;
  const pair = report.get(selected) ?? rows.find(r =>
    r.type === 'candidate-pair' && r.state === 'succeeded' && (r.selected || r.nominated));
  const codec = report.get(video.codecId)?.mimeType?.split('/')[1];
  const elapsed = video.timestamp - previous?.timestamp;
  const same = previous && video.id === previous.id && video.ssrc === previous.ssrc && elapsed > 0;
  const rate = (field, factor) => {
    const delta = same ? video[field] - previous[field] : NaN;
    return Number.isFinite(delta) && delta >= 0 ? Math.round(delta * factor / elapsed) : null;
  };
  const fps = Number.isFinite(video.framesPerSecond) ? Math.round(video.framesPerSecond)
    : rate('framesDecoded', 1000);
  const kbps = rate('bytesReceived', 8);
  const rtt = pair?.currentRoundTripTime;
  const delay = Number.isFinite(rtt) && rtt >= 0 ? Math.round(1000 * rtt) : null;
  const size = video.frameWidth && video.frameHeight ? video.frameWidth + ' × ' + video.frameHeight : null;
  return { video, fps, kbps, delay, size, codec };
}

export function videoMetrics(report) {
  const m = sampleVideo(report);
  return m ? [m.fps == null ? null : m.fps + ' FPS', m.size].filter(Boolean).join(' · ') : '';
}

export function monitorLayout(width, height, w, h, x, y, detailsHeight) {
  const left = Math.round(Math.max(0, width - w) * x);
  const top = Math.round(Math.max(0, height - h) * y);
  const below = height - top - h;
  const down = top < detailsHeight + 6 && below > top;
  return { left, top, down, available: Math.max(0, (down ? below : top) - 6) };
}
