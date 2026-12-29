import '../consts.dart';

/// One instance per session. Only undo view-only if this session enabled it.
class SessionDuo {
  bool busy = false;
  bool _restoreControl = false;

  void reset() => _restoreControl = false;

  Future<bool> setEnabled(
    bool enabled, {
    required bool Function(String) read,
    required Future<void> Function(String) toggle,
    required bool Function() canControl,
  }) async {
    if (busy) return false;
    busy = true;
    const view = kOptionToggleViewOnly;
    const cursor = kOptionToggleShowMyCursor;
    try {
      if (enabled) {
        final wasViewing = read(view);
        if (wasViewing && read(cursor)) return true;
        reset();
        // Never send a pointing gesture before view-only is confirmed.
        if (!wasViewing) await toggle(view);
        if (!read(view)) return false;
        if (!read(cursor)) await toggle(cursor);
        if (!read(view) || !read(cursor)) return false;
        _restoreControl = !wasViewing;
      } else {
        final restore = _restoreControl && read(view) && read(cursor);
        reset();
        if (read(cursor)) await toggle(cursor);
        if (read(cursor)) return false;
        if (restore && read(view) && canControl()) {
          await toggle(view);
          if (read(view)) return false;
        }
      }
      return true;
    } finally {
      busy = false;
    }
  }
}
