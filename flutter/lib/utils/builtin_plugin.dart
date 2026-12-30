import '../models/platform_model.dart';
import 'display_enhance_stub.dart' if (dart.library.io) 'display_enhance.dart';

// Remote windows refresh this snapshot with their normal settings notification.
bool sessionGraphsEnabled = true;
bool sessionMiniEnabled = true;
bool sessionDuoEnabled = true;
void refreshSessionPlugins() {
  refreshDisplayFx();
  sessionGraphsEnabled = BuiltinPlugin.curves.enabled;
  sessionMiniEnabled = BuiltinPlugin.miniWindow.enabled;
  sessionDuoEnabled = BuiltinPlugin.duo.enabled;
}

Future<void> saveDisplayFlag(int bit, bool value) async {
  final key = switch (bit) {
    1 => 'rr-upscale',
    2 => 'rr-interpolate',
    _ => throw ArgumentError.value(bit),
  };
  await bind.setLocalFlutterOption(k: key, v: value ? 'Y' : 'N');
  if (((displayFlags() & bit) != 0) != value) throw StateError('Save failed');
}

enum BuiltinPlugin {
  curves('curves'),
  miniWindow('mini-window'),
  duo('duo');

  const BuiltinPlugin(this.id);
  final String id;
  String get key => 'rustreach-builtin-$id';
  bool get enabled => bind.getLocalFlutterOption(k: key) != 'N';
  Future<void> save(bool value) async {
    await bind.setLocalFlutterOption(k: key, v: value ? 'Y' : 'N');
    if (enabled != value) throw StateError('Could not save plugin option');
  }
}
