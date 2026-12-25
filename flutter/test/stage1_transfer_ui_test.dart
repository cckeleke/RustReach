import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart' show MyTheme;
import 'package:flutter_hbb/desktop/pages/file_manager_page.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_transfer_ui.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/file_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

class _Binding extends Fake implements RustdeskImpl {
  int nextId = 0;
  final sent = <(String, String, bool)>[];
  final cancelled = <int>[];
  final resumed = <(int, bool)>[];

  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;
  @override
  int getDoubleClickTime({dynamic hint}) => 400;
  @override
  int versionToNumber({required String v, dynamic hint}) => 0;
  @override
  String mainGetLocalOption({required String key, dynamic hint}) => '';
  @override
  Future<void> mainSetLocalOption(
      {required String key, required String value, dynamic hint}) async {}
  @override
  String mainGetCommonSync({required String key, dynamic hint}) =>
      (++nextId).toString();
  @override
  Future<String> sessionGetPlatform(
          {required UuidValue sessionId,
          required bool isRemote,
          dynamic hint}) async =>
      '';
  @override
  Future<void> sessionSendFiles(
      {required UuidValue sessionId,
      required int actId,
      required String path,
      required String to,
      required int fileNum,
      required bool includeHidden,
      required bool isRemote,
      required bool isDir,
      dynamic hint}) async {
    sent.add((path, to, isRemote));
  }

  @override
  Future<void> sessionResumeJob(
      {required UuidValue sessionId,
      required int actId,
      required bool isRemote,
      dynamic hint}) async {
    resumed.add((actId, isRemote));
  }

  @override
  Future<void> sessionCancelJob(
      {required UuidValue sessionId, required int actId, dynamic hint}) async {
    cancelled.add(actId);
  }
}

class _FFI extends Fake implements FFI {
  @override
  String id = 'test-peer';
  @override
  final sessionId = UuidValue('00000000-0000-0000-0000-000000000000');
  @override
  late final FfiModel ffiModel = FfiModel(WeakReference(this));
}

void main() {
  late _FFI ffi;
  late FileModel model;
  late _Binding binding;
  final longPath = '/folder/' + 'long-name-' * 25;

  setUp(() {
    binding = _Binding();
    platformFFI.setBindingForTesting(binding);
    ffi = _FFI();
    model = FileModel(WeakReference(ffi));
  });

  Widget layout(Brightness brightness) {
    final scope = MouseFocusScope.none.obs;
    return MaterialApp(
        theme: MyTheme.lightTheme,
        darkTheme: MyTheme.darkTheme,
        themeMode:
            brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        home: Scaffold(
          body: Stage1TransferLayout(
            local: FileManagerView(model.localController, ffi, scope,
                stage1: true),
            remote: FileManagerView(model.remoteController, ffi, scope,
                stage1: true),
            jobs: model.jobController,
          ),
        ));
  }

  testWidgets('file toolbar uses shared glyphs and keeps disabled delete',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 620));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    model.localController.directory.value.entries = [
      Entry()
        ..name = 'sample.txt'
        ..path = '/sample.txt',
    ];

    await tester.pumpWidget(layout(Brightness.dark));
    await tester.pumpAndSettle();
    Finder glyphs(String tooltip) => find.descendant(
        of: find.byTooltip(tooltip), matching: find.byType(SvgPicture));

    for (final tooltip in [
      'Back',
      'Parent directory',
      'Search',
      'Refresh File',
      'Home',
      'Create Folder',
      'More',
    ]) {
      expect(glyphs(tooltip).hitTestable(), findsNWidgets(2));
    }
    expect(glyphs('Delete'), findsNothing);
    await tester.tap(find.text('sample.txt'));
    await tester.pumpAndSettle();
    expect(glyphs('Delete').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'narrow panes keep keyboard selection and send in both directions above queue',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(650, 500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    model.localController.directory.value
      ..path = longPath
      ..entries = [
        for (final name in ['first.txt', 'second.txt'])
          Entry()
            ..name = name
            ..path = '$longPath/$name'
            ..size = 100
      ];
    model.remoteController.directory.value
      ..path = '/other'
      ..entries = [
        Entry()
          ..name = 'remote.txt'
          ..path = '/other/remote.txt'
          ..size = 200
      ];
    await tester.pumpWidget(layout(Brightness.light));
    await tester.pumpAndSettle();
    final local = tester.getRect(find.byType(FileManagerView).first);
    final remote = tester.getRect(find.byType(FileManagerView).last);
    expect(local.right, lessThan(remote.left));
    expect(remote.bottom,
        lessThan(tester.getTopLeft(find.text('No transfers in progress')).dy));
    expect(
        tester
            .widget<ElevatedButton>(find.byType(ElevatedButton).first)
            .onPressed,
        isNull);
    await tester.tap(find.text('first.txt'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pump();
    await tester.tap(find.text('remote.txt'));
    await tester.pump();
    await tester.tap(find.text('Download'));
    await tester.pump();
    expect(binding.sent, [
      ('$longPath/second.txt', '/other/second.txt', false),
      ('/other/remote.txt', '$longPath/remote.txt', true)
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'file rows keep selection, paging, sorting and context menu across resize',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final local = model.localController;
    local.directory.value.entries = [
      for (var i = 0; i < 80; i++)
        Entry()
          ..name = 'file-$i.txt'
          ..path = '/file-$i.txt'
          ..size = i + 1,
    ];
    await tester.pumpWidget(layout(Brightness.dark));
    await tester.pumpAndSettle();
    expect(find.byType(Stage1FileRow), findsWidgets);
    expect(find.text('file-79.txt'), findsNothing);
    await tester.tap(find.text('file-0.txt'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    final selected = local.selectedItems.items.single.name;
    expect(selected, isNot('file-0.txt'));
    expect(find.text(selected).hitTestable(), findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(650, 500));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    final next = find.text(local.selectedItems.items.single.name);
    await tester.tap(next, buttons: 2);
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsOneWidget);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsNothing);
    await tester.tap(find.text('Size').first);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(local.directory.value.entries.first.name, 'file-79.txt');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'dark queue resumes, clamps progress, and distinguishes cancel from cleanup',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(650, 500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    model.jobController.jobTable.add(JobProgress()
      ..type = JobType.transfer
      ..id = 17
      ..state = JobState.paused
      ..isRemoteToLocal = true
      ..jobName = longPath
      ..fileName = 'example.zip'
      ..totalSize = 100
      ..finishedSize = 42);
    await tester.pumpWidget(layout(Brightness.dark));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Resume'));
    await tester.pump();
    expect(binding.resumed, [(17, true)]);
    expect(find.textContaining('42%'), findsOneWidget);
    final jobs = model.jobController.jobTable;
    jobs.first.finishedSize = 150;
    jobs.refresh();
    await tester.pump();
    expect(
        tester
            .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator))
            .value,
        1.0);
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pump();
    for (final state in [JobState.done, JobState.error]) {
      jobs.add(JobProgress()
        ..type = JobType.transfer
        ..state = state
        ..id = state.index
        ..fileName = 'example.zip'
        ..jobName = longPath
        ..err = state == JobState.error ? 'Destination refused the transfer' : '');
      await tester.pump();
      expect(find.byTooltip('Cancel'), findsNothing);
      if (state == JobState.error) {
        final detail = find.text('Destination refused the transfer');
        expect(detail.hitTestable(), findsOneWidget);
        expect(tester.widget<Text>(detail).maxLines, 2);
        expect(find.textContaining('Send · Error'), findsOneWidget);
      }
      await tester.tap(find.byTooltip('Remove'));
      await tester.pump();
    }
    expect(binding.cancelled, [17, JobState.done.index, JobState.error.index]);
    expect(find.text('No transfers in progress'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
