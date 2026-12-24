// General settings owns the master toggles. The shared body handles all
// binding changes, recording, conflict resolution and reset confirmation.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../models/platform_model.dart';

import '../../common.dart';
import '../../common/widgets/keyboard_shortcuts/page_body.dart';
import '../widgets/stage1_home_style.dart';

class DesktopKeyboardShortcutsPage extends StatefulWidget {
  const DesktopKeyboardShortcutsPage({Key? key}) : super(key: key);

  @override
  State<DesktopKeyboardShortcutsPage> createState() =>
      _DesktopKeyboardShortcutsPageState();
}

class _DesktopKeyboardShortcutsPageState
    extends State<DesktopKeyboardShortcutsPage> {
  final GlobalKey<KeyboardShortcutsPageBodyState> _bodyKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final body = KeyboardShortcutsPageBody(
      key: _bodyKey,
      compact: true,
      showMasterToggles: false,
    );
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.windows &&
        !kUseCompatibleUiMode &&
        !bind.isIncomingOnly() &&
        !bind.isOutgoingOnly() &&
        !bind.isCustomClient()) {
      final canvas = Stage1HomeStyle.canvas(context);
      final accent = Stage1HomeStyle.accent(context);
      final reset = translate('Reset to defaults');
      final narrow = MediaQuery.sizeOf(context).width <
          MediaQuery.textScalerOf(context).scale(540);
      return Scaffold(
        backgroundColor: canvas,
        appBar: AppBar(
          backgroundColor: canvas,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleSpacing: 4,
          title: Text(translate('Keyboard shortcuts'),
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: narrow ? 17 : 26,
                  fontWeight: FontWeight.w600)),
          actions: [
            Padding(
              padding: EdgeInsets.only(right: narrow ? 8 : 20),
              child: narrow
                  ? IconButton(
                      tooltip: reset,
                      color: accent,
                      onPressed: _reset,
                      icon: const Icon(Icons.restore),
                    )
                  : TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: accent),
                      onPressed: _reset,
                      icon: const Icon(Icons.restore, size: 18),
                      label: Text(reset),
                    ),
            ),
          ],
        ),
        body: Padding(
          padding: EdgeInsets.all(narrow ? 8 : 20),
          child: Material(
            color: Stage1HomeStyle.surface(context),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
              side: BorderSide(color: Theme.of(context).dividerColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: body,
          ),
        ),
      );
    }
    final foregroundColor =
        AppBarTheme.of(context).titleTextStyle?.color ?? Colors.white;
    return Scaffold(
      appBar: AppBar(
        title: Text(translate('Keyboard shortcuts')),
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: foregroundColor),
            onPressed: _reset,
            icon: const Icon(Icons.restore),
            label: Text(translate('Reset to defaults')),
          ).marginOnly(right: 12),
        ],
      ),
      body: body,
    );
  }

  void _reset() => _bodyKey.currentState?.resetToDefaultsWithConfirm();
}
