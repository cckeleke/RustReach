@TestOn('windows')
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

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
  @override
  String mainGetPeerOptionSync(
          {required String id, required String key, dynamic hint}) =>
      id == '123456789' && key == 'alias' ? 'Studio' : '';
}

const _message =
    'Please wait for the remote side to accept your session request...';
void _wait(FFI ffi, String id, {String message = _message}) {
  ffi.ffiModel.handleMsgBox(
      {'type': 'wait-remote-accept-nook', 'title': 'Prompt', 'text': message},
      ffi.sessionId,
      id);
}

void main() {
  setUpAll(() async {
    isTest = true;
    platformFFI.setBindingForTesting(_Binding());
    await initGlobalFFI();
  });
  for (final address in ['192.168.1.7', '10.0.0.2:21118']) {
    testWidgets('direct IP uses the standard approval card: $address', (tester) async {
      final ffi = FFI(null)..connType = ConnType.defaultConn;
      await tester.pumpWidget(MaterialApp(navigatorKey: globalKey,
          theme: address.contains(':') ? MyTheme.darkTheme : MyTheme.lightTheme,
          home: const Scaffold()));
      _wait(ffi, address);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text(address), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      ffi.dialogManager.dismissAll();
      await tester.pump();
    });
  }
  for (final file in [false, true]) {
    testWidgets(
        "waiting on a ${file ? 'file' : 'desktop'} request keeps Cancel and Escape on the current tab",
        (tester) async {
      final ffi = FFI(null)
        ..connType = file ? ConnType.fileTransfer : ConnType.defaultConn;
      final removed = <String>[];
      final tabs = Get.put(DesktopTabController(
          tabType:
              file ? DesktopTabType.fileTransfer : DesktopTabType.remoteScreen,
          onRemoved: (i, key) => removed.add(key)));
      addTearDown(() => Get.delete<DesktopTabController>());
      for (final id in ['other', 'target']) {
        tabs.add(TabInfo(key: id, label: id, page: const SizedBox()));
      }
      await tester.pumpWidget(MaterialApp(
          navigatorKey: globalKey,
          theme: file ? MyTheme.darkTheme : MyTheme.lightTheme,
          home: const Scaffold()));
      _wait(ffi, file ? 'desk-02' : '123456789');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text(file ? 'Transfer file' : 'Control Remote Desktop'),
          findsOneWidget);
      expect(find.text(file ? 'desk-02' : '123 456 789'), findsOneWidget);
      if (!file) expect(find.text('Studio'), findsOneWidget);
      expect(find.text(_message), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      if (file) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      } else {
        await tester.tap(find.text('Cancel'));
      }
      await tester.pump(const Duration(milliseconds: 200));
      expect(removed, ['target']);
      ffi.dialogManager.dismissAll();
      await tester.pump();
    });
  }
  testWidgets(
      'nonstandard addresses, terminal and unknown prompts keep original content',
      (tester) async {
    final ffi = FFI(null);
    await tester.pumpWidget(MaterialApp(
        navigatorKey: globalKey,
        theme: MyTheme.lightTheme,
        home: const Scaffold()));
    for (final (mode, id, message) in [
      (ConnType.defaultConn, 'desk@host?key=example', _message),
      (ConnType.terminal, 'desk', _message),
      (ConnType.fileTransfer, 'desk', 'Different prompt')
    ]) {
      ffi.connType = mode;
      _wait(ffi, id, message: message);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Prompt'), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      expect(find.textContaining('desk'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    }
    ffi.dialogManager.dismissAll();
    await tester.pump();
  });
}
