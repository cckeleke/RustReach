import { negotiate, sampleVideo, monitorLayout } from './peer.mjs';
import { attachInput } from './input.mjs';

const byId = (id) => document.getElementById(id);
const connect = byId('connect');
const cancel = byId('cancel');
const session = byId('session');
const video = byId('screen');
const status = byId('status');
const fullscreen = byId('fullscreen');
const toolbar = byId('toolbar');
const fold = byId('fold');
const stats = byId('stats');
const statsToggle = byId('stats-toggle');
function setupShell() {
  const find = (id) => document.getElementById(id);
  const system = matchMedia('(prefers-color-scheme: dark)');
  const select = find('theme-choice');
  const root = document.documentElement;
  function theme(value) {
    select.value = value;
    root.dataset.theme = value === 'system' ? (system.matches ? 'dark' : 'light') : value;
  }
  theme('system');
  system.addEventListener('change', () => { if (select.value === 'system') theme('system'); });
  select.addEventListener('change', () => theme(select.value));
  find('theme').addEventListener('click', () => theme(root.dataset.theme === 'dark' ? 'light' : 'dark'));
  const shell = find('web-shell');
  const menu = find('nav-menu');
  menu.addEventListener('click', () => {
    menu.setAttribute('aria-expanded', String(!shell.classList.toggle('compact')));
  });
  const nav = document.querySelectorAll('[data-page]');
  function showPage(page) {
    for (const button of nav) {
      if (button.dataset.page === page) button.setAttribute('aria-current', 'page');
      else button.removeAttribute('aria-current');
    }
    for (const panel of document.querySelectorAll('[data-panel]')) {
      panel.hidden = panel.dataset.panel !== page;
    }
  }
  for (const button of nav) button.addEventListener('click', () => showPage(button.dataset.page));
  return showPage;
}
const showPage = setupShell();
byId('local-launch').hidden = location.protocol === 'https:';
byId('host').textContent = location.host || '请从被控电脑的网页接入地址打开。';

const supported = location.protocol === 'https:' && typeof RTCPeerConnection === 'function';
connect.hidden = !supported;
connect.disabled = !supported;
if (!supported) status.textContent = '请使用支持 WebRTC 的浏览器，通过被控电脑的 HTTPS 地址打开。';
fullscreen.hidden = !document.fullscreenEnabled;

let current;
let statsTimer;
let sampleGeneration = 0;
function stop(message = '') {
  const previous = current;
  current = undefined;
  previous?.abort.abort();
  previous?.peer.close();
  resetStats();
  video.srcObject = null;
  session.hidden = true;
  cancel.hidden = true;
  connect.disabled = !supported;
  stats.hidden = true;
  statsToggle.setAttribute('aria-pressed', 'false');
  setToolbar(true);
  status.textContent = message;
  if (document.fullscreenElement === session) document.exitFullscreen().catch(() => {});
}

connect.addEventListener('click', async () => {
  if (current || !supported) return;
  const peer = new RTCPeerConnection({ iceServers: [] });
  const abort = new AbortController();
  const request = { peer, abort };
  current = request;
  connect.disabled = true;
  cancel.hidden = false;
  status.textContent = '正在请求被控端批准…';
  peer.addTransceiver('video', { direction: 'recvonly' });
  const inputChannel = peer.createDataChannel('rustreach-input');
  attachInput(video, inputChannel, abort.signal);
  const endSession = () => {
    if (current === request) stop('连接已结束，可以重新请求。');
  };
  // The host ends this session when its control channel closes.
  inputChannel.addEventListener('close', endSession, { signal: abort.signal });
  const heartbeat = () => {
    if (inputChannel.readyState === 'open' && inputChannel.bufferedAmount < 8192) {
      inputChannel.send('ping');
    }
  };
  inputChannel.addEventListener('open', heartbeat, { signal: abort.signal });
  const heartbeatTimer = setInterval(heartbeat, 3000);
  abort.signal.addEventListener('abort', () => clearInterval(heartbeatTimer), { once: true });
  peer.addEventListener('track', ({ track }) => {
    if (current !== request || track.kind !== 'video') return;
    const stream = new MediaStream([track]);
    video.srcObject = stream;
    // A replaced track may end after its successor has started playing.
    track.addEventListener('ended', () => {
      if (video.srcObject === stream) endSession();
    }, { once: true, signal: abort.signal });
  }, { signal: abort.signal });
  video.addEventListener('playing', () => {
    if (current !== request) return;
    showPage('home');
    session.hidden = false;
    const recent = byId('recent-list');
    if (!recent.children.length) {
      const entry = document.createElement('li');
      const item = document.createElement('button');
      item.type = 'button';
      item.textContent = location.host;
      item.addEventListener('click', () => showPage('home'));
      entry.append(item);
      recent.append(entry);
      byId('recent-empty').hidden = true;
    }
    cancel.hidden = true;
    status.textContent = '';
  }, { once: true, signal: abort.signal });
  peer.addEventListener('connectionstatechange', () => {
    if (peer.connectionState === 'failed' || peer.connectionState === 'closed') endSession();
  }, { signal: abort.signal });
  const deadline = setTimeout(() => {
    if (current === request && session.hidden) stop('等待批准或远端画面超时。');
  }, 60000);
  abort.signal.addEventListener('abort', () => clearTimeout(deadline), { once: true });
  try {
    await negotiate(peer, abort.signal);
  } catch (error) {
    if (current === request) stop(error instanceof TypeError ? '无法联系网页接入服务。' : error.message);
  }
});

function setToolbar(expanded) {
  toolbar.hidden = !expanded;
  fold.setAttribute('aria-expanded', String(expanded));
  const label = expanded ? '收起工具栏' : '展开工具栏';
  fold.title = label;
  fold.setAttribute('aria-label', label);
}
fold.addEventListener('click', () => setToolbar(toolbar.hidden));

cancel.addEventListener('click', () => stop('已取消连接请求。'));
byId('disconnect').addEventListener('click', () => stop('已断开远程会话。'));
addEventListener('pagehide', () => stop());
fullscreen.addEventListener('click', async () => {
  try {
    if (document.fullscreenElement) await document.exitFullscreen();
    else await session.requestFullscreen();
  } catch {
    status.textContent = '浏览器未能切换全屏。';
  }
});
document.addEventListener('fullscreenchange', () => {
  const label = document.fullscreenElement ? '退出全屏' : '全屏';
  fullscreen.title = label;
  fullscreen.setAttribute('aria-label', label);
});

const summary = byId('stats-summary');
const detail = byId('stats-detail');
let anchor = { x: 0, y: 1 };
let drag;
let moved = false;

function layoutStats() {
  if (stats.hidden) return;
  // On a small canvas even a collapsed overlay can block the disconnect
  // button. Reserve a row below the picture without changing the drag anchor.
  const docked = session.clientWidth <= 560;
  stats.classList.toggle('docked', docked);
  summary.title = docked ? '点按展开或收起' : '点按展开，可拖动';
  if (docked) {
    stats.classList.add('down');
    detail.style.removeProperty('max-height');
    return;
  }
  const w = session.clientWidth - 16;
  const h = session.clientHeight - 16;
  const pos = monitorLayout(w, h, stats.offsetWidth, summary.offsetHeight,
    anchor.x, anchor.y, detail.scrollHeight + 2);
  stats.style.left = (8 + pos.left) + 'px';
  stats.style.top = (8 + pos.top) + 'px';
  stats.classList.toggle('down', pos.down);
  detail.style.maxHeight = pos.available + 'px';
}
if (typeof ResizeObserver === 'function') {
  const observer = new ResizeObserver(layoutStats);
  observer.observe(session);
  observer.observe(summary);
} else addEventListener('resize', layoutStats);
summary.addEventListener('pointerdown', e => {
  if (!e.isPrimary || e.button !== 0 || drag) return;
  if (stats.classList.contains('docked')) {
    moved = false;
    return;
  }
  summary.setPointerCapture(e.pointerId);
  moved = false;
  drag = { id: e.pointerId, x: e.clientX, y: e.clientY,
    left: stats.offsetLeft - 8, top: stats.offsetTop - 8 };
});
summary.addEventListener('pointermove', e => {
  if (drag?.id !== e.pointerId || stats.classList.contains('docked')) return;
  const dx = e.clientX - drag.x, dy = e.clientY - drag.y;
  if (!moved && Math.hypot(dx, dy) < 4) return;
  moved = true;
  const fraction = (v, range) => Math.max(0, Math.min(1, v / Math.max(1, range)));
  anchor.x = fraction(drag.left + dx, session.clientWidth - 16 - stats.offsetWidth);
  anchor.y = fraction(drag.top + dy, session.clientHeight - 16 - summary.offsetHeight);
  layoutStats();
});
summary.addEventListener('lostpointercapture', e => {
  if (e.pointerId === drag?.id) drag = undefined;
});
summary.addEventListener('click', e => {
  if (moved && e.detail) return;
  detail.hidden = !detail.hidden;
  summary.setAttribute('aria-expanded', String(!detail.hidden));
  layoutStats();
});

function showMetrics(m, empty = '等待画面数据') {
  const unit = (v, suffix) => v == null ? '–' : v + suffix;
  byId('stats-value').textContent = m ? unit(m.fps, ' FPS') + ' · ' + unit(m.delay, ' ms') : empty;
  byId('stats-size').textContent = m?.size || '–';
  byId('stats-rate').textContent = unit(m?.kbps, ' kbps');
  byId('stats-codec').textContent = m?.codec || '–';
  byId('stats-rtt').textContent = unit(m?.delay, ' ms');
  layoutStats();
}
function pauseSampling() {
  clearInterval(statsTimer);
  sampleGeneration++;
}
function resetStats() {
  pauseSampling();
  drag = undefined;
  moved = false;
  detail.hidden = true;
  summary.setAttribute('aria-expanded', 'false');
}
statsToggle.addEventListener('click', () => {
  const request = current;
  if (!request) return;
  resetStats();
  stats.hidden = !stats.hidden;
  statsToggle.setAttribute('aria-pressed', String(!stats.hidden));
  if (!stats.hidden && !document.hidden) startSampling(request);
});
document.addEventListener('visibilitychange', () => {
  if (!current || stats.hidden) return;
  // Do not average across a suspended tab, or let a late response replace
  // the first sample taken after the tab becomes visible again.
  pauseSampling();
  if (!document.hidden) startSampling(current);
});
function startSampling(request) {
  showMetrics(null);
  const generation = sampleGeneration;
  let previous, busy = false;
  const sample = async () => {
    if (busy || document.hidden) return;
    busy = true;
    try {
      const report = await request.peer.getStats();
      if (generation !== sampleGeneration || current !== request) return;
      const metrics = sampleVideo(report, previous);
      previous = metrics?.video;
      showMetrics(metrics);
    } catch {
      previous = undefined;
      if (generation === sampleGeneration && current === request) showMetrics(null, '性能信息不可用');
    } finally {
      busy = false;
    }
  };
  sample();
  statsTimer = setInterval(sample, 1000);
}
