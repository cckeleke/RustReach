import '../models/platform_model.dart';

// Remote windows refresh this snapshot with their normal settings notification.
bool sessionGraphsEnabled = true;
bool sessionMiniEnabled = true;
bool sessionDuoEnabled = true;
void refreshSessionPlugins() {
  sessionGraphsEnabled = BuiltinPlugin.curves.enabled;
  sessionMiniEnabled = BuiltinPlugin.miniWindow.enabled;
  sessionDuoEnabled = BuiltinPlugin.duo.enabled;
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
