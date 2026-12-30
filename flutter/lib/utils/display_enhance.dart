import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import '../desktop/widgets/plugin_inbox.dart';
import '../models/platform_model.dart';

int _generation = 0;
int activeDisplayFx = 0;

Future<Uint8List?> displayPayload(
    {Directory? bundle, Directory? library}) async {
  if (!Platform.isWindows) return null;
  for (final folder in [
    bundle ?? File(Platform.resolvedExecutable).parent,
    library
  ]) {
    try {
      final file =
          File('${(folder ?? await pluginLibrary()).path}/$enhanceFile');
      if (await file.length() > 65536) continue;
      final bytes = await file
          .openRead(0, 65537)
          .fold<BytesBuilder>(BytesBuilder(), (out, chunk) => out..add(chunk));
      final zip = bytes.takeBytes();
      if (!verifiedEnhance(zip)) continue;
      final data = ZipDecoder()
          .decodeBytes(zip, verify: true)
          .findFile('image.dxbc')!
          .content as List<int>;
      return Uint8List.fromList(data);
    } catch (_) {
      // Missing or altered package. Never forward unverified bytecode.
    }
  }
  return null;
}

Future<void> refreshDisplayFx() async {
  if (!Platform.isWindows) return;
  final revision = ++_generation;
  final mode = displayFlags();
  final data = mode == 0 ? null : await displayPayload();
  if (revision != _generation) return;
  activeDisplayFx = 0;
  try {
    await const MethodChannel('flutter_gpu_texture_renderer')
        .invokeMethod<void>(
            'configureDisplayFx',
            Uint8List.fromList(
                data == null ? [0] : [mode | displayTuning(), ...data]));
    if (revision == _generation && data != null) activeDisplayFx = mode;
  } on MissingPluginException {
    // The memory renderer has no GPU channel.
  } on PlatformException {
    // Keep the original renderer on unsupported Windows builds.
  }
}

int displayFlags() =>
    (bind.getLocalFlutterOption(k: 'rr-upscale') == 'Y' ? 1 : 0) |
    (bind.getLocalFlutterOption(k: 'rr-interpolate') == 'Y' ? 2 : 0);

int displayTuning() {
  final level = int.tryParse(bind.getLocalFlutterOption(k: 'rr-sharp-level'));
  final strength = level == 1 || level == 3 ? level! : 2;
  return (strength << 2) |
      (bind.getLocalFlutterOption(k: 'rr-fx-half') == 'Y' ? 16 : 0);
}
