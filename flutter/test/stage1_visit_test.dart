@TestOn('windows')
library;

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/server_page.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_home_style.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Binding extends Fake implements RustdeskImpl {
  @override
  bool isDisableAb({dynamic hint}) => true;
  @override
  bool isDisableGroupPanel({dynamic hint}) => true;
  @override
  String getLocalFlutterOption({required String k, dynamic hint}) => '';
  bool locked = false, privacy = true, blocked = false;
  final changes = <(int, String, bool)>[];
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
  @override
  String mainGetBuildinOption({required String key, dynamic hint}) =>
      locked && key == kOptionEnablePermChangeInAcceptWindow ? 'N' : '';
  @override
  String mainSupportedPrivacyModeImpls({dynamic hint}) =>
      privacy ? '[1]' : '[]';
  @override
  bool cmCanElevate({dynamic hint}) => false;
  @override
  Future<void> cmCheckClickTime({required int connId, dynamic hint}) async {}
  @override
  Future<double> cmGetClickTime({dynamic hint}) async =>
      blocked ? DateTime.now().millisecondsSinceEpoch.toDouble() : 0;
  @override
  Future<void> cmSwitchPermission(
      {required int connId,
      required String name,
      required bool enabled,
      dynamic hint}) async {
    changes.add((connId, name, enabled));
  }
}

Client _visitor(int id) =>
    Client(id, false, false, false, 'Visitor', 'sample', true, false, true)
      ..recording = true
      ..privacyMode = true;
Widget _card(Client client, {bool dark = false, double scale = 1}) =>
    MaterialApp(
        theme: dark ? MyTheme.darkTheme : MyTheme.lightTheme,
        home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
                body: Center(
                    child: SizedBox(
                        width: 298,
                        height: 440,
                        child: ChangeNotifierProvider.value(
                            value: gFFI.serverModel,
                            child: buildConnectionCard(client)))))));

void main() {
  final binding = _Binding();
  setUpAll(() async {
    isTest = true;
    platformFFI.setBindingForTesting(binding);
    await initGlobalFFI();
  });
  setUp(() {
    binding.changes.clear();
    binding.locked = false;
    binding.privacy = true;
    binding.blocked = false;
  });
  for (final dark in [false, true]) {
    testWidgets('approval uses home palette and centered labels dark=$dark',
        (tester) async {
      await tester.pumpWidget(_card(_visitor(5), dark: dark));
      await tester.pumpAndSettle();
      final accept = find.text('Accept');
      final context = tester.element(accept);
      final style = Stage1HomeStyle.primaryButton(context);
      BoxDecoration button(String label) => tester
          .widgetList<Container>(find.ancestor(
              of: find.text(label), matching: find.byType(Container)))
          .firstWhere((c) => c.decoration is BoxDecoration)
          .decoration! as BoxDecoration;
      expect(button('Accept').color, style.backgroundColor!.resolve({}));
      expect(tester.widget<Text>(accept).style!.color,
          style.foregroundColor!.resolve({}));
      expect(button('Cancel').color, Stage1HomeStyle.surface(context));
      expect(button('Cancel').border, Border.all(color: Stage1HomeStyle.line(context)));
      for (final label in ['Accept', 'Cancel']) {
        final text = find.text(label);
        final ink = find.ancestor(of: text, matching: find.byType(InkWell)).first;
        expect(tester.getCenter(text).dx, closeTo(tester.getCenter(ink).dx, .1));
      }
    });
  }
  testWidgets(
      'collapsed permissions name active extras; actions stay fixed when scrolling',
      (tester) async {
    final client = _visitor(1);
    await tester.pumpWidget(_card(client));
    expect(find.byType(Switch), findsNWidgets(3));
    expect(
        find.text(
            'On: Enable audio, Enable recording session, Enable privacy mode'),
        findsOneWidget);
    final cancel = tester.getCenter(find.text('Cancel'));
    await tester.tap(find.byType(Switch).at(2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(binding.changes, [(1, 'file', true)]);
    await tester.ensureVisible(find.text('More'));
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNWidgets(8));
    await tester.ensureVisible(find.byType(Switch).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(binding.changes.last, (1, 'privacy_mode', false));
    expect(tester.getCenter(find.text('Cancel')), cancel);
    expect(find.text('Accept').hitTestable(), findsOneWidget);
    await tester.ensureVisible(find.text('More'));
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('On: Enable audio, Enable recording session'),
        findsOneWidget);
  });
  testWidgets('locked and unsupported options stay restricted across visitors',
      (tester) async {
    binding.locked = true;
    binding.privacy = false;
    await tester.pumpWidget(_card(_visitor(2), dark: true, scale: 1.5));
    await tester.ensureVisible(find.text('More'));
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNWidgets(7));
    expect(
        tester
            .widgetList<Switch>(find.byType(Switch))
            .every((s) => s.onChanged == null),
        isTrue);
    expect(find.text('Cancel').hitTestable(), findsOneWidget);
    binding.locked = false;
    binding.blocked = true;
    await tester.pumpWidget(_card(_visitor(3), dark: true, scale: 1.5));
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNWidgets(3));
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(binding.changes, isEmpty);
  });
  testWidgets(
      'active visitor can still disconnect; file requests have no remote switches',
      (tester) async {
    await tester.pumpWidget(
        _card(_visitor(4)..authorized = true, dark: true, scale: 1.5));
    expect(find.text('Disconnect').hitTestable(), findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(3));
    await tester.pumpWidget(_card(_visitor(5)..isFileTransfer = true));
    expect(find.byType(Switch), findsNothing);
    expect(find.text('Accept').hitTestable(), findsOneWidget);
  });
}
