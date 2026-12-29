export function imagePosition(bounds, width, height, clientX, clientY) {
  if (width <= 0 || height <= 0 || bounds.width <= 0 || bounds.height <= 0) return null;
  const scale = Math.min(bounds.width / width, bounds.height / height);
  const imageWidth = width * scale;
  const imageHeight = height * scale;
  const x = (clientX - bounds.left - (bounds.width - imageWidth) / 2) / imageWidth;
  const y = (clientY - bounds.top - (bounds.height - imageHeight) / 2) / imageHeight;
  return x >= 0 && x < 1 && y >= 0 && y < 1 ? { x, y } : null;
}

export function attachInput(video, channel, signal) {
  const keys = new Set();
  let pressed;
  const listen = { signal };
  const send = (event) => {
    if (channel.readyState === 'open') channel.send(JSON.stringify(event));
  };
  const release = () => {
    if (!keys.size && !pressed) return;
    keys.clear();
    pressed = undefined;
    send({ type: 'release' });
  };
  const position = (event) => imagePosition(video.getBoundingClientRect(),
    video.videoWidth, video.videoHeight, event.clientX, event.clientY);

  video.addEventListener('pointermove', (event) => {
    if (!event.isPrimary || (pressed && event.pointerId !== pressed.id)) return;
    const point = position(event);
    if (point && channel.bufferedAmount < 8192) send({ type: 'move', ...point });
  }, listen);
  video.addEventListener('pointerdown', (event) => {
    if (!event.isPrimary || pressed) return;
    const point = position(event);
    if (!point || ![0, 1, 2].includes(event.button) || channel.readyState !== 'open') return;
    video.focus({ preventScroll: true });
    video.setPointerCapture(event.pointerId);
    pressed = { id: event.pointerId, button: event.button };
    send({ type: 'button', button: event.button, down: true, ...point });
    event.preventDefault();
  }, listen);
  video.addEventListener('pointerup', (event) => {
    if (pressed?.id !== event.pointerId) return;
    const { button } = pressed;
    pressed = undefined;
    send({ type: 'button', button, down: false });
  }, listen);
  // Normal pointerup also triggers lostpointercapture. Only an interrupted
  // drag should trigger a full release, otherwise Ctrl/Shift must stay down.
  const cancelDrag = event => {
    if (pressed?.id === event.pointerId) release();
  };
  video.addEventListener('pointercancel', cancelDrag, listen);
  video.addEventListener('lostpointercapture', cancelDrag, listen);
  video.addEventListener('contextmenu', (event) => {
    if (channel.readyState === 'open') event.preventDefault();
  }, listen);
  video.addEventListener('wheel', (event) => {
    if (!position(event) || channel.readyState !== 'open') return;
    send({ type: 'wheel', x: event.deltaX, y: event.deltaY, unit: event.deltaMode });
    event.preventDefault();
  }, { signal, passive: false });

  video.addEventListener('keydown', (event) => {
    if (channel.readyState !== 'open' || !event.code || event.code === 'Tab' || event.code === 'Escape') return;
    if (!keys.has(event.code)) {
      keys.add(event.code);
      send({ type: 'key', code: event.code, down: true });
    }
    event.preventDefault();
  }, listen);
  video.addEventListener('keyup', (event) => {
    if (!keys.delete(event.code)) return;
    send({ type: 'key', code: event.code, down: false });
    event.preventDefault();
  }, listen);
  video.addEventListener('blur', release, listen);
  window.addEventListener('blur', release, listen);
  signal.addEventListener('abort', release, { once: true });
}
