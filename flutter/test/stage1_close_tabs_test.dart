@TestOn('windows')
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _Binding extends Fake implements RustdeskImpl {
  final writes = <(String, String)>[];
  @override
  Future<void> mainSetLocalOption(
      {required String key, required String value, dynamic hint}) async {
    writes.add((key, value));
  }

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
  final binding = _Binding();
  setUpAll(() async {
    isTest = true;
    platformFFI.setBindingForTesting(binding);
    await initGlobalFFI();
  });

  for (final dark in [false, true]) {
    testWidgets('close all: only confirmation saves the preference, dark=$dark',
        (tester) async {
      binding.writes.clear();
      tester.view.physicalSize =
          dark ? const Size(370, 490) : const Size(600, 410);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          navigatorKey: globalKey,
          theme: dark ? MyTheme.darkTheme : MyTheme.lightTheme,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(dark ? 1.5 : 1)),
              child: child!),
          home: const Scaffold()));
      for (final accept in [false, true]) {
        final pending = closeConfirmDialog();
        await tester.pumpAndSettle();
        expect(find.text('Disconnect all devices?'), findsOneWidget);
        expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
        await tester.tap(find.byType(Checkbox));
        await tester.pumpAndSettle();
        expect(find.text('Disconnect').hitTestable(), findsOneWidget);
        if (dark) {
          await tester.sendKeyEvent(
              accept ? LogicalKeyboardKey.enter : LogicalKeyboardKey.escape);
        } else {
          await tester.tap(find.text(accept ? 'Disconnect' : 'Cancel'));
        }
        await tester.pumpAndSettle();
        expect(await pending, accept);
        expect(binding.writes,
            accept ? [(kOptionEnableConfirmClosingTabs, 'N')] : isEmpty);
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }
}
