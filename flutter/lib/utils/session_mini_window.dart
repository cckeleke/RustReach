import 'dart:math' as math;
import 'dart:ui';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:window_size/window_size.dart' as screens;

// One controller per desktop window engine, shared by its session tabs.
final sessionMiniWindow = SessionMiniWindow();

Rect compactFrame(Rect work, double scale, double aspect) {
  if (!work.isFinite || work.isEmpty || !scale.isFinite || scale <= 0) {
    throw StateError('No work area');
  }
  if (!aspect.isFinite || aspect <= 0) aspect = 16 / 9;
  final margin = math.min(16 * scale, work.shortestSide / 12);
  final width = math.min(520 * scale, work.width - margin * 2);
  final height = math.min(
      width / aspect.clamp(1.2, 2.4) + 48 * scale, work.height - margin * 2);
  return Rect.fromLTWH(work.right - margin - width,
      work.bottom - margin - height, width, height);
}

class SessionMiniWindow {
  Rect? _original;
  bool _maximized = false;
  Future<void>? _transition;
  bool get active => _original != null;
  bool get temporaryFrame => _transition != null || active;
  Future<void> restore(WindowController window) async {
    await _transition;
    if (active) await toggle(window, 1);
  }

  Future<void> toggle(WindowController window, double aspect,
      {Future<({Rect work, double scale})> Function()? screen}) async {
    if (_transition != null) return;
    try {
      await (_transition = _apply(window, aspect, screen ?? _screen));
    } finally {
      _transition = null;
    }
  }

  Future<void> _apply(WindowController window, double aspect,
      Future<({Rect work, double scale})> Function() screen) async {
    final original = _original;
    if (original != null) {
      await window.setFrame(original);
      if (_maximized) await window.maximize();
      _original = null;
      return;
    }
    final area = await screen();
    final frame = compactFrame(area.work, area.scale, aspect);
    final maximized = await window.isMaximized();
    if (maximized) await window.unmaximize();
    try {
      if (maximized) {
        // Windows posts SC_RESTORE asynchronously.
        for (var i = 0; await window.isMaximized(); i++) {
          if (i >= 20) throw StateError('Window did not restore');
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
      }
      final old = await window.getFrame();
      if (old.isEmpty || !old.isFinite) throw StateError('No window frame');
      await window.setFrame(frame);
      _original = old;
      _maximized = maximized;
    } catch (_) {
      if (maximized) await window.maximize();
      rethrow;
    }
  }

  Future<({Rect work, double scale})> _screen() async {
    final screen = (await screens.getWindowInfo()).screen;
    if (screen == null) throw StateError('No screen');
    return (work: screen.visibleFrame, scale: screen.scaleFactor);
  }
}
