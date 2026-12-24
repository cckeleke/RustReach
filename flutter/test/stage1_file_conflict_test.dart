@TestOn('windows')
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_file_name_dialog.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/file_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _Binding extends Fake implements RustdeskImpl {
  final renames = <(String, String, bool)>[];
  @override
  Future<void> sessionRenameFile(
      {required SessionID sessionId,
      required int actId,
      required String path,
      required String newName,
      required bool isRemote,
      dynamic hint}) async {
    renames.add((path, newName, isRemote));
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

  testWidgets(
      'rename rejects duplicates and sends the corrected name to the right side',
      (tester) async {
    final ffi = FFI(null);
    await tester.pumpWidget(MaterialApp(
        navigatorKey: globalKey,
        theme: MyTheme.lightTheme,
        home: const Scaffold()));
    for (final local in [true, false]) {
      final pane = local
          ? ffi.fileModel.localController
          : ffi.fileModel.remoteController;
      pane.options.value.isWindows = local;
      pane.directory.value.entries = [Entry()..name = 'taken'];
      final entry = Entry()
        ..name = 'draft'
        ..path = local ? 'D:/draft' : '/draft';
      await pane.renameAction(entry, local);
      await tester.pumpAndSettle();
      final input = find.byType(TextField);
      expect(tester.widget<TextField>(input).controller!.text, entry.name);
      for (final (name, message) in [
        ('taken', 'Already exists'),
        ('bad/name', 'Invalid file name')
      ]) {
        await tester.enterText(input, name);
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text(message), findsOneWidget);
        expect(binding.renames, isEmpty);
      }
      final newName = local ? 'final.txt' : 'final:1.txt';
      await tester.enterText(input, newName);
      await tester.pumpAndSettle();
      expect(find.text('Invalid file name'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(binding.renames, [(entry.path, newName, !local)]);
      binding.renames.clear();
      expect(input, findsNothing);
    }
  });

  testWidgets('long folder name stays cancellable with large text and errors',
      (tester) async {
    tester.view.physicalSize = const Size(340, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ffi = FFI(null);
    await tester.pumpWidget(MaterialApp(
        navigatorKey: globalKey,
        theme: MyTheme.darkTheme,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!),
        home: const Scaffold()));
    final pane = ffi.fileModel.localController;
    await pane.renameAction(
        Entry()
          ..name = 'directory' * 24
          ..entryType = 1,
        true);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'bad/name');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Invalid folder name'), findsOneWidget);
    expect(find.text('Cancel').hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(binding.renames, isEmpty);
  });

  testWidgets(
      'create folder uses the supplied input and confirmation callbacks',
      (tester) async {
    final name = TextEditingController();
    addTearDown(name.dispose);
    final actions = <String>[];
    await tester.pumpWidget(MaterialApp(
        theme: MyTheme.lightTheme,
        home: Scaffold(
            body: Builder(
                builder: (context) => stage1FileNameDialog(
                    context: context,
                    controller: name,
                    errorText: null,
                    onSubmit: () => actions.add(name.text),
                    onCancel: () => actions.add('cancel'))))));
    await tester.pumpAndSettle();
    expect(find.text('Create Folder'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Reports');
    await tester.tap(find.text('OK'));
    await tester.tap(find.byTooltip('Close'));
    expect(actions, ['Reports', 'cancel']);
  });

  testWidgets('conflict actions keep skip, cancel and overwrite distinct',
      (tester) async {
    final ffi = FFI(null);
    await tester.pumpWidget(MaterialApp(
        navigatorKey: globalKey,
        theme: MyTheme.lightTheme,
        home: const Scaffold()));
    for (final (action, result) in [
      ('Skip', null),
      ('Cancel', false),
      ('Overwrite', true)
    ]) {
      final pending = ffi.fileModel
          .showFileConfirmDialog('Overwrite', 'report.pdf', true, true);
      await tester.pumpAndSettle();
      expect(find.text('identical_file_tip'), findsOneWidget);
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
      if (action == 'Skip') {
        await tester.tap(find.byType(Checkbox));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.widgetWithText(
          action == 'Overwrite' ? ElevatedButton : OutlinedButton, action));
      await tester.pumpAndSettle();
      expect(await pending, result);
      expect(ffi.fileModel.fileConfirmCheckboxRemember, action == 'Skip');
    }
  });

  testWidgets('long paths leave conflict actions available with large text',
      (tester) async {
    tester.view.physicalSize = const Size(350, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ffi = FFI(null);
    final path = 'D:/work/${"report" * 23}.pdf';
    await tester.pumpWidget(MaterialApp(
        navigatorKey: globalKey,
        theme: MyTheme.darkTheme,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!),
        home: const Scaffold()));
    for (final key in [LogicalKeyboardKey.escape, LogicalKeyboardKey.enter]) {
      final pending =
          ffi.fileModel.showFileConfirmDialog('Overwrite', path, false, false);
      await tester.pumpAndSettle();
      expect(find.text(path), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('identical_file_tip'), findsNothing);
      expect(find.byType(OutlinedButton).hitTestable(), findsNWidgets(2));
      expect(find.byType(ElevatedButton).hitTestable(), findsOneWidget);
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect(await pending, key == LogicalKeyboardKey.enter);
    }
  });
}
