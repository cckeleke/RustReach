// Match scrap::stream_size. A size change can race a previous frame or a
// shared viewer restoring native resolution. Only accept whole BGRA frames.
(int, int)? mobileFrameSize(int width, int height, int bytes) {
  if (width <= 0 || height <= 0 || width > 32768 || height > 32768) {
    return null;
  }
  if (bytes == width * height * 4) return (width, height);
  final short = width < height ? width : height;
  for (final edge in const [1440, 1080, 720, 540]) {
    if (short <= edge) continue;
    int even(int x) => ((x * edge + short) ~/ (2 * short)) * 2;
    final w = even(width);
    final h = even(height);
    if (w * h * 4 == bytes) return (w, h);
  }
  return null;
}
