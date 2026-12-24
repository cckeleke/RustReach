import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/dialog.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart' hide isWindows;

class _Binding extends Fake implements RustdeskImpl {
  int changes = 0;
  int removals = 0;
  bool hasDevice = true;
  int passwordWrites = 0;
  int pinWrites = 0;
  int codeChecks = 0;

  @override
  int mainMaxEncryptLen({dynamic hint}) => 32;

  @override
  Future<String> mainGetCommon({required String key, dynamic hint}) async =>
      'false';

  @override
  Future<bool> mainSetPermanentPasswordWithResult(
      {required String password, dynamic hint}) async {
    passwordWrites++;
    return true;
  }

  @override
  String mainSetUnlockPin({required String pin, dynamic hint}) {
    pinWrites++;
    return '';
  }

  @override
  bool mainHasValid2FaSync({dynamic hint}) => false;

  @override
  Future<String> mainGenerate2Fa({dynamic hint}) async =>
      'otpauth://totp/Example?secret=DEMO';

  @override
  Future<bool> mainVerify2Fa({required String code, dynamic hint}) async {
    codeChecks++;
    return code == '123456';
  }

  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;

  @override
  String mainGetBuildinOption({required String key, dynamic hint}) => '';

  @override
  String mainGetLocalOption({required String key, dynamic hint}) => '';

  @override
  bool isDisableAb({dynamic hint}) => false;

  @override
  bool isDisableAccount({dynamic hint}) => false;

  @override
  bool isDisableGroupPanel({dynamic hint}) => false;

  @override
  String getLocalFlutterOption({required String k, dynamic hint}) => '';

  @override
  bool isIncomingOnly({dynamic hint}) => false;

  @override
  bool isOutgoingOnly({dynamic hint}) => false;

  @override
  bool isCustomClient({dynamic hint}) => false;

  @override
  Future<void> mainChangeId({required String newId, dynamic hint}) async {
    changes++;
  }

  @override
  Future<String> mainGetTrustedDevices({dynamic hint}) async => jsonEncode({
        'devices': [
          if (hasDevice)
            {
              'record_id': [1],
              'id': 'demo-id',
              'time': 0,
              'expires_at': 0,
              'name': 'Example device',
              'platform': 'Windows',
            }
        ],
      });

  @override
  Future<void> mainClearTrustedDevices({dynamic hint}) async {
    removals++;
  }
}

void main() {
  final binding = _Binding();

  setUpAll(() async {
    isTest = true;
    platformFFI.setBindingForTesting(binding);
    await initGlobalFFI();
  });

  Future<void> mount(WidgetTester tester, ThemeData theme) async {
    await tester.binding.setSurfaceSize(const Size(340, 460));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(gFFI.dialogManager.dismissAll);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: globalKey,
      theme: theme,
      home: const Scaffold(),
    ));
  }

  testWidgets('invalid ID is shown and Escape does not send a change',
      (tester) async {
    await mount(tester, ThemeData.dark());
    changeIdDialog();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '1!');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Prompt:'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Change ID'), findsNothing);
    expect(binding.changes, 0);
  });

  testWidgets('trusted device confirmation cancels and submits by keyboard',
      (tester) async {
    await mount(tester, ThemeData.light());
    manageTrustedDeviceDialog();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm Delete?'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(binding.removals, 0);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(binding.removals, 1);
    expect(find.text('Empty'), findsOneWidget);
  }, skip: !isWindows);

  testWidgets('permanent password mismatch is shown without saving',
      (tester) async {
    await mount(tester, ThemeData.dark());
    setPasswordDialog();
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.first, 'Example123');
    await tester.enterText(fields.last, 'Example124');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.textContaining('The confirmation is not identical.'),
        findsOneWidget);
    expect(binding.passwordWrites, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(fields, findsNothing);
  }, skip: !isWindows);

  testWidgets('PIN mismatch is rejected before matching PIN can be saved',
      (tester) async {
    await mount(tester, ThemeData.light());
    var callbacks = 0;
    changeUnlockPinDialog('', () => callbacks++);
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.first, '123456');
    await tester.enterText(fields.last, '123457');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('The confirmation is not identical.'), findsOneWidget);
    expect(binding.pinWrites, 0);
    await tester.enterText(fields.last, '123456');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(binding.pinWrites, 1);
    expect(callbacks, 1);
    expect(fields, findsNothing);
  }, skip: !isWindows);

  testWidgets('2FA setup keeps manual entry and submits six digits',
      (tester) async {
    await mount(tester, ThemeData.dark());
    var callbacks = 0;
    change2fa(callback: () => callbacks++);
    await tester.pumpAndSettle();
    expect(find.text('DEMO'), findsOneWidget);
    final field = find.byType(TextField);
    await tester.ensureVisible(field);
    await tester.enterText(field, '12345');
    await tester.pumpAndSettle();
    expect(binding.codeChecks, 0);
    await tester.enterText(field, '123456');
    await tester.pumpAndSettle();
    expect(binding.codeChecks, 1);
    expect(callbacks, 1);
    expect(field, findsNothing);
  }, skip: !isWindows);
}
