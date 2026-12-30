import 'dart:async';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import '../../models/state_model.dart';
import '../../consts.dart';
import '../../models/platform_model.dart';
import '../../utils/builtin_plugin.dart';
import '../../utils/display_enhance_stub.dart'
    if (dart.library.io) '../../utils/display_enhance.dart';

class SessionDisplayFx extends StatefulWidget {
  const SessionDisplayFx(
      {super.key,
      required this.zh,
      required this.gpu,
      this.available,
      this.apply});
  final bool zh, gpu;
  final Future<bool> Function()? available;
  final Future<void> Function()? apply;

  @override
  State<SessionDisplayFx> createState() => _SessionDisplayFxState();
}

class _SessionDisplayFxState extends State<SessionDisplayFx> {
  bool ready = false, saving = false, failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final valid = widget.available == null
        ? await displayPayload() != null
        : await widget.available!();
    if (mounted && valid) setState(() => ready = true);
  }

  Future<void> _notifyOthers() async {
    try {
      final ids = await DesktopMultiWindow.getAllSubWindowIds();
      for (final id in {0, ...ids}..remove(stateGlobal.windowId)) {
        try {
          await DesktopMultiWindow.invokeMethod(id, kWindowActionRebuild);
        } catch (_) {
          // The other window may have closed.
        }
      }
    } catch (_) {
      // The current renderer has already been updated.
    }
  }

  Future<void> _change(Future<void> Function() write) async {
    if (saving) return;
    setState(() {
      saving = true;
      failed = false;
    });
    try {
      await write();
      if (widget.apply != null) {
        await widget.apply!();
      } else {
        await refreshDisplayFx();
        unawaited(_notifyOthers());
      }
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) return const SizedBox.shrink();
    final zh = widget.zh;
    final flags = displayFlags();
    final tuning = displayTuning();
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final bit in [1, 2])
            CheckboxMenuButton(
              closeOnActivate: false,
              value: flags & bit != 0,
              onChanged: saving || (!widget.gpu && flags & bit == 0)
                  ? null
                  : (value) =>
                      _change(() => saveDisplayFlag(bit, value == true)),
              child: Text(bit == 1
                  ? (zh ? '超分锐化' : 'Upscale and sharpen')
                  : (zh ? '运动补帧' : 'Motion interpolation')),
            ),
          if (widget.gpu && flags & 1 != 0)
            MenuItemButton(
              closeOnActivate: false,
              onPressed: saving
                  ? null
                  : () => _change(() async {
                        final next = ((tuning >> 2) & 3) % 3 + 1;
                        await bind.setLocalFlutterOption(
                            k: 'rr-sharp-level', v: '$next');
                      }),
              child: Text('${zh ? "锐化强度" : "Sharpness"}  '
                  '${(zh ? ["轻", "标准", "强"] : [
                      "Low",
                      "Medium",
                      "High"
                    ])[((tuning >> 2) & 3) - 1]}  ↻'),
            ),
          if (widget.gpu && flags & 2 != 0)
            MenuItemButton(
              closeOnActivate: false,
              onPressed: saving
                  ? null
                  : () => _change(() async {
                        await bind.setLocalFlutterOption(
                            k: 'rr-fx-half', v: tuning & 16 == 0 ? 'Y' : 'N');
                      }),
              child: Text('${zh ? "补帧上限" : "Interpolation limit"}  '
                  '${tuning & 16 == 0 ? "2×" : "1.5×"}  ↻'),
            ),
          Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 12, 6),
              child: Text(
                  failed
                      ? (zh ? '保存失败，请重试' : 'Save failed. Try again.')
                      : !widget.gpu
                          ? (zh
                              ? '当前未使用 D3D11，显示原画'
                              : 'Original frames · D3D11 inactive')
                          : (zh
                              ? '鼠标操作时暂停补帧，减少拖影'
                              : 'Interpolation pauses during pointer input'),
                  style: Theme.of(context).textTheme.bodySmall)),
        ]);
  }
}
