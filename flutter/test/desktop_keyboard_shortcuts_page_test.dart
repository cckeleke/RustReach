import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/desktop/pages/desktop_keyboard_shortcuts_page.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _Binding extends Fake implements RustdeskImpl {
  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name.startsWith('shortcut-') ? 'Shortcut' : name;

  @override
  String mainGetLocalOption({required String key, dynamic hint}) =>
      '{"enabled":true,"bindings":[]}';

  @override
  String mainGetBuildinOption({required String key, dynamic hint}) => '';

  @override
  bool mainCurrentIsWayland({dynamic hint}) => false;

  @override
  bool isIncomingOnly({dynamic hint}) => false;

  @override
  bool isOutgoingOnly({dynamic hint}) => false;

  @override
  bool isCustomClient({dynamic hint}) => false;
}

void main() {
  testWidgets('compact reset keeps keyboard focus after Escape',
      (tester) async {
    platformFFI.setBindingForTesting(_Binding());
    await tester.binding.setSurfaceSize(const Size(340, 460));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(size: const Size(340, 460)),
        child: child!,
      ),
      home: const Scaffold(),
      initialRoute: '/keys',
      routes: {'/keys': (_) => const DesktopKeyboardShortcutsPage()},
    ));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Reset to defaults'), findsOneWidget);
    expect(find.text('Reset to defaults'), findsNothing);
    for (final key in [
      LogicalKeyboardKey.tab,
      LogicalKeyboardKey.tab,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.enter,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
    expect(find.text('Reset to defaults'), findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));
}
