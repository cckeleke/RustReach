@TestOn('windows')
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/dialog.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _Binding extends Fake implements RustdeskImpl {
  @override
  bool isDisableAb({dynamic hint}) => true;
  @override
  bool isDisableGroupPanel({dynamic hint}) => true;
  @override
  String getLocalFlutterOption({required String k, dynamic hint}) => '';
  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;
  @override
  bool isCustomClient({dynamic hint}) => false;
  @override
  bool isIncomingOnly({dynamic hint}) => false;
  @override
  bool isOutgoingOnly({dynamic hint}) => false;
  @override
  String mainGetLocalOption({required String key, dynamic hint}) => '';
}

void main() {
  setUpAll(() async {
    isTest = true;
    platformFFI.setBindingForTesting(_Binding());
    await initGlobalFFI();
  });

  Future<void> open(WidgetTester tester, {bool dark = false}) async {
    await tester.pumpWidget(MaterialApp(
        navigatorKey: globalKey,
        theme: dark ? MyTheme.darkTheme : MyTheme.lightTheme,
        home: const Scaffold()));
  }

  testWidgets(
      'device aliases keep the current value, trim on save and allow clearing',
      (tester) async {
    await open(tester);
    final saved = <String>[];
    const oldName = 'Studio workstation with a long name';
    for (final next in ['  $oldName 2  ', '  ']) {
      renameDialog(peerAlias: true, oldName: oldName, onSubmit: saved.add);
      await tester.pumpAndSettle();
      expect(find.text(oldName), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), next);
      if (saved.isEmpty) {
        await tester.tap(find.text('Save'));
      } else {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      }
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNothing);
    }
    expect(saved, ['$oldName 2', '']);
  });
  testWidgets(
      'close, Cancel and Escape discard edits on a narrow device dialog',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(340, 360);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await open(tester, dark: true);
    var cancelled = 0;
    for (final action in ['Close', 'Cancel', 'Escape']) {
      renameDialog(
          peerAlias: true,
          oldName: '',
          onSubmit: (_) => fail('unexpected save'),
          onCancel: () => cancelled++);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Temporary');
      if (action == 'Escape') {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      } else {
        await tester.tap(
            action == 'Close' ? find.byTooltip('Close') : find.text(action));
      }
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNothing);
    }
    expect(cancelled, 3);
  });
  testWidgets('tag rename keeps validation and its original actions',
      (tester) async {
    await open(tester);
    renameDialog(
        oldName: 'Tag',
        validator: (_) => 'Already exists',
        onSubmit: (_) => fail('invalid tag accepted'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Already exists'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
  });
}
