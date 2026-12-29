import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../common.dart';
import '../../common/widgets/toolbar.dart';
import '../../consts.dart';
import '../../models/platform_model.dart';
import 'session_menu.dart';

Widget sessionControls(
  BuildContext context, {
  required bool camera,
  required VoidCallback disconnect,
  required VoidCallback chat,
  required Future<Widget> Function(VoidCallback) settings,
  required List<TTextMenu> Function() more,
  VoidCallback? keyboard,
  Widget Function()? gestures,
}) {
  final zh = translate('Connect') == '连接';
  final key = camera ? 'camera-menu-pin' : 'remote-menu-pin';
  final session = gFFI.sessionId;
  return SessionMenu(
      zh: zh,
      disconnect: disconnect,
      favorite: bind.mainGetLocalOption(key: key),
      pin: (value) => bind.mainSetLocalOption(key: key, value: value),
      tools: () {
        final model = gFFI.ffiModel;
        final control = !camera && !model.viewOnly && model.keyboard;
        final display =
            bind.mainGetBuildinOption(key: kOptionHideToolbarDisplaySettings) !=
                'Y';
        final monitor = bind.sessionGetToggleOptionSync(
            sessionId: session, arg: 'show-quality-monitor');
        final actions = more();
        return [
          if (control && keyboard != null)
            SessionTool(
                'keyboard', translate('Keyboard'), Icons.keyboard_rounded,
                run: keyboard),
          if (control && model.isPeerAndroid)
            SessionTool('android', zh ? '安卓导航键' : 'Android navigation',
                Icons.phone_android_rounded,
                run: () =>
                    gFFI.dialogManager.toggleMobileActionsOverlay(ffi: gFFI))
          else if (control &&
              gestures != null &&
              bind.mainGetBuildinOption(
                      key: kOptionHideToolbarKeyboardSettings) !=
                  'Y')
            SessionTool('gesture', zh ? '触控与手势' : 'Touch and gestures',
                Icons.touch_app_rounded,
                page: (_) async => gestures()),
          if (display)
            SessionTool('display', zh ? '画面与帧率' : translate('Display Settings'),
                Icons.tune_rounded,
                page: settings),
          if (display)
            SessionTool(
                'monitor',
                zh
                    ? (monitor ? '隐藏性能浮窗' : '显示性能浮窗')
                    : (monitor ? 'Hide performance' : 'Show performance'),
                Icons.speed_rounded, run: () async {
              await bind.sessionToggleOption(
                  sessionId: session, value: 'show-quality-monitor');
              if (context.mounted && session == gFFI.sessionId) {
                await gFFI.qualityMonitorModel.checkShowQualityMonitor(session);
              }
            }),
          if (isAndroid &&
              bind.mainGetBuildinOption(key: kOptionHideToolbarScreenshot) !=
                  'Y' &&
              gFFI.imageModel.image != null)
            SessionTool('capture', zh ? '保存画面截图' : translate('Take screenshot'),
                Icons.screenshot_monitor_rounded,
                run: () => _saveFrame(context, zh)),
          SessionTool('chat', zh ? '会话聊天' : translate('Chat'),
              Icons.chat_bubble_outline_rounded,
              run: chat),
          if (actions.isNotEmpty)
            SessionTool('more', zh ? '更多操作' : translate('More'),
                Icons.more_horiz_rounded,
                page: (close) async => Column(children: [
                      for (final action in actions)
                        ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: action.child,
                            trailing: action.trailingIcon,
                            enabled: action.onPressed != null,
                            onTap: action.onPressed == null
                                ? null
                                : () {
                                    close();
                                    action.onPressed!();
                                  }),
                    ])),
        ];
      });
}

// Capture only the decoded frame, never the phone UI or a notification.
Future<void> _saveFrame(BuildContext context, bool zh) async {
  final image = gFFI.imageModel.image?.clone();
  if (image == null) return;
  final model = gFFI.ffiModel;
  Directory? staging;
  File? file;
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('PNG encoding failed');
    if (!context.mounted) return;
    staging =
        await (await getApplicationSupportDirectory()).createTemp('frame-');
    file = File(
        '${staging.path}/RustReach-${DateTime.now().millisecondsSinceEpoch}.png');
    await file.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    if (!context.mounted) return;
    model.beginAndroidDocumentPicker();
    try {
      final saved = await gFFI.invokeMethodWithResult<bool>(
          AndroidChannel.kExportFile, {'path': file.path});
      if (saved == true && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(zh ? '截图已保存' : 'Screenshot saved')));
      }
    } finally {
      model.endAndroidDocumentPicker();
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(zh ? '截图保存失败' : 'Could not save screenshot')));
    }
  } finally {
    image.dispose();
    if (staging != null) {
      try {
        if (file != null && await file.exists()) await file.delete();
        await staging.delete();
      } on FileSystemException {
        debugPrint('Frame cleanup failed');
      }
    }
  }
}
