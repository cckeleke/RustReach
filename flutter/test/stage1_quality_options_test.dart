import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart' hide Dialog;
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/common/widgets/keyboard_shortcuts/shortcut_constants.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_quality_options.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_session_ui.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_toolbar_style.dart';
import 'package:flutter_hbb/generated_bridge.dart' hide Display;
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/shortcut_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

const _id = 'quality-test';

class _Binding extends Fake implements RustdeskImpl {
  String preset = kRemoteImageQualityBalanced;
  int quality = 75;
  String fps = '65';
  bool public = false;
  final writes = <Object>[];

  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name == 'Connect' ? '连接' : name;

  @override
  int versionToNumber({required String v, dynamic hint}) =>
      v.split('.').fold<int>(0, (n, s) => n * 100 + int.parse(s));

  @override
  String mainGetBuildinOption({required String key, dynamic hint}) => '';

  @override
  Future<bool> mainIsUsingPublicServer({dynamic hint}) async => public;

  @override
  Future<String?> sessionGetImageQuality(
          {required UuidValue sessionId, dynamic hint}) async =>
      preset;

  @override
  Future<Int32List?> sessionGetCustomImageQuality(
          {required UuidValue sessionId, dynamic hint}) async =>
      Int32List.fromList([quality]);

  @override
  Future<String?> sessionGetOption(
      {required UuidValue sessionId, required String arg, dynamic hint}) async {
    expect(arg, 'custom-fps');
    return fps;
  }

  @override
  Future<void> sessionSetImageQuality(
      {required UuidValue sessionId,
      required String value,
      dynamic hint}) async {
    writes.add(preset = value);
  }

  @override
  Future<void> sessionSetCustomImageQuality(
      {required UuidValue sessionId, required int value, dynamic hint}) async {
    writes.add(quality = value);
  }

  @override
  Future<void> sessionSetCustomFps(
      {required UuidValue sessionId, required int fps, dynamic hint}) async {
    writes.add(this.fps = fps.toString());
  }
}

class _Session implements FFI {
  @override
  ConnType connType = ConnType.defaultConn;
  @override
  final sessionId = UuidValue('00000000-0000-0000-0000-000000000000');
  @override
  bool closed = false;
  @override
  late final ffiModel = FfiModel(WeakReference(this));
  @override
  late final shortcutModel = ShortcutModel(WeakReference(this));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Binding binding;
  late _Session ffi;
  late int dismissed;
  setUp(() {
    binding = _Binding();
    platformFFI.setBindingForTesting(binding);
    ffi = _Session();
    ffi.ffiModel.pi.version = '1.2.2';
    dismissed = 0;
  });
  tearDown(() => ConnectionTypeState.delete(_id));

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.lightTheme,
      home: Scaffold(
        body: Stage1SessionToolbar(
          axis: Axis.horizontal,
          actions: [
            Stage1ToolbarButton(
              tooltip: 'Quality',
              glyph: Stage1ToolbarGlyph.quality,
              panelTitle: 'Quality',
              menuChildren: [
                Stage1QualityOptions(
                    id: _id, ffi: ffi, onDismiss: () => dismissed++),
              ],
            ),
          ],
          disconnect: Stage1ToolbarButton(
              tooltip: 'Close',
              glyph: Stage1ToolbarGlyph.leaveSession,
              onPressed: () {}),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Quality'));
    await tester.pumpAndSettle();
  }

  testWidgets('four presets, inline custom targets and native writes',
      (tester) async {
    await open(tester);
    for (final label in ['流畅', '均衡', '高清', '自定义']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.byType(Slider), findsNothing);
    await tester.tap(find.text('自定义'));
    await tester.pumpAndSettle();
    expect(dismissed, 0);
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('65 FPS'), findsOneWidget);
    expect(binding.writes, ['custom', 75, '65']);
    final sliders = find.byType(Slider);
    expect(tester.widget<Slider>(sliders.first).max, kMaxQuality);
    expect(tester.widget<Slider>(sliders.last).max, kMaxFps);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(sliders.first).max, kMaxMoreQuality);
    await tester.tap(sliders.first);
    await tester.pumpAndSettle();
    expect(binding.quality, greaterThan(kMaxQuality));
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(binding.quality, 100);
    await tester.drag(sliders.last, const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(binding.fps, '120');
    await tester.tap(find.text('流畅'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(dismissed, 1);
    expect(find.byType(Stage1QualityOptions), findsNothing);
    expect(binding.writes.last, kRemoteImageQualityLow);
    ffi.shortcutModel.onTriggered(kShortcutActionImageQualityBest);
    await tester.pumpAndSettle();
    expect(binding.writes.last, kRemoteImageQualityBest);
  });

  testWidgets('public direct retains saved extended range without writes',
      (tester) async {
    binding
      ..public = true
      ..preset = 'custom'
      ..quality = 2000
      ..fps = '144';
    ConnectionTypeState.init(_id);
    ConnectionTypeState.find(_id).setDirect(true);
    await open(tester);
    expect(find.text('2000%'), findsOneWidget);
    expect(find.text('30 FPS'), findsOneWidget);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    expect(binding.writes, isEmpty);
  });

  for (final version in ['1.1.9', '1.2.0', '1.2.2']) {
    testWidgets('version gates and public relay: $version', (tester) async {
      ffi.ffiModel.pi.version = version;
      binding
        ..public = version == '1.2.2'
        ..quality = 180;
      ConnectionTypeState.init(_id);
      ConnectionTypeState.find(_id).setDirect(false);
      await open(tester);
      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      final allowFps = version == '1.2.0';
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(Slider), findsNWidgets(allowFps ? 2 : 1));
      expect(find.text('50%'), findsOneWidget);
      expect(binding.writes, ['custom', 50, if (allowFps) '65']);
    });
  }
}
