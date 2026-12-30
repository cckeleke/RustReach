import 'dart:ui' show PointerDeviceKind, SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/common/widgets/overlay.dart' show DesktopMobileActionsBar;
import 'package:flutter_hbb/desktop/widgets/remote_toolbar.dart' show toggleCameraMonitor;
import 'package:flutter_hbb/desktop/widgets/stage1_session_ui.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_toolbar_style.dart';
import 'package:flutter_hbb/generated_bridge.dart' hide Display;
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

final _sessionId = UuidValue('00000000-0000-0000-0000-000000000000');

class _Binding extends Fake implements RustdeskImpl {
  bool show = true;

  @override
  Future<void> sessionToggleOption(
      {required UuidValue sessionId, required String value, dynamic hint}) async {
    expect(sessionId, _sessionId);
    expect(value, 'show-quality-monitor');
    show = !show;
  }

  @override
  Future<bool> sessionGetToggleOption(
          {required UuidValue sessionId,
          required String arg,
          dynamic hint}) async =>
      show;

  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;
}

class _FakeFFI implements FFI {
  @override
  ConnType connType = ConnType.defaultConn;

  @override
  late final QualityMonitorModel qualityMonitorModel;
  @override
  late final ImageModel imageModel = ImageModel(WeakReference(this));

  @override
  UuidValue get sessionId => _sessionId;

  @override
  late final FfiModel ffiModel = FfiModel(WeakReference(this));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Binding binding;
  late _FakeFFI ffi;
  late QualityMonitorModel model;

  setUp(() async {
    binding = _Binding();
    platformFFI.setBindingForTesting(binding);
    ffi = _FakeFFI();
    model = QualityMonitorModel(WeakReference(ffi));
    ffi.qualityMonitorModel = model;
    await model.checkShowQualityMonitor(_sessionId);
  });

  test('camera monitor can hide and reopen without keyboard shortcuts', () async {
    ffi.connType = ConnType.viewCamera;
    await toggleCameraMonitor(ffi);
    expect(model.show, isFalse);
    await toggleCameraMonitor(ffi);
    expect(model.show, isTrue);
  });

  for (final brightness in Brightness.values) {
    testWidgets('desktop Android controls use the session surface in $brightness',
        (tester) async {
      final taps = <int>[];
      for (final scale in [.85, 1.0, 2.0]) {
        await tester.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Center(child: SizedBox(
            width: 200 * scale, height: 45 * scale,
            child: DesktopMobileActionsBar(
              scale: scale,
              onBackPressed: () => taps.add(0),
              onHomePressed: () => taps.add(1),
              onRecentPressed: () => taps.add(2),
              onHidePressed: () => taps.add(3),
            ),
          )),
        ));
        expect(find.byType(Stage1ToolbarSurface), findsOneWidget);
        for (final icon in [Icons.arrow_back_rounded, Icons.home_outlined,
            Icons.more_horiz_rounded, Icons.expand_more]) {
          await tester.tap(find.byIcon(icon));
        }
        await tester.pumpAndSettle();
        expect(taps, [0, 1, 2, 3]);
        taps.clear();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('inline monitor choices preserve indices in $brightness',
        (tester) async {
      final selected = <int>[];
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: Center(child: Stage1SessionToolbar(
          axis: Axis.horizontal,
          actions: [Stage1DisplayStrip(count: 2, current: 1,
            allowAll: true, onSelected: selected.add)],
          disconnect: const Icon(Icons.close),
        )),
      ));
      expect(tester.widgetList<Stage1ToolbarButton>(find.byType(Stage1ToolbarButton))
          .where((b) => b.active).single.label, '2');
      await tester.tap(find.text('1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All monitors'));
      await tester.pumpAndSettle();
      expect(selected, [0, kAllDisplayValue]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('floating toolbar keeps drag and fullscreen when collapsed',
      (tester) async {
    var collapsed = false;
    var fullscreen = false;
    final dragStates = <bool>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 380,
            height: 300,
            child: StatefulBuilder(builder: (context, setState) {
              return Stage1FloatingToolbar(
                collapsed: collapsed,
                fullscreen: fullscreen,
                onToggle: () => setState(() => collapsed = !collapsed),
                onToggleFullscreen: () =>
                    setState(() => fullscreen = !fullscreen),
                onDraggingChanged: dragStates.add,
                bar: const Stage1SessionToolbar(
                  axis: Axis.horizontal,
                  actions: [SizedBox(width: 460, height: 32)],
                  disconnect: Text('Disconnect'),
                ),
              );
            }),
          ),
        ),
      ),
    ));
    final bar = find.byType(Stage1SessionToolbar);
    final grip = find.byKey(const ValueKey('session-toolbar-drag-grip'));
    final fullscreenButton = find.byIcon(Icons.fullscreen_rounded);
    final exitFullscreen = find.byIcon(Icons.fullscreen_exit_rounded);
    final collapse = find.byIcon(Icons.expand_less);
    final expand = find.byIcon(Icons.expand_more);
    final viewport = tester.getRect(find.byType(Stage1FloatingToolbar));
    final controls = find.byKey(const ValueKey('session-toolbar-controls'));
    BorderRadius corners() => (tester.widget<Material>(controls).shape!
            as RoundedRectangleBorder).borderRadius as BorderRadius;
    expect(corners().topLeft, Radius.zero);
    expect(corners().bottomLeft, const Radius.circular(12));
    expect(tester.getRect(controls).top, tester.getRect(bar).bottom - 4);
    expect(tester.getRect(grip).top, tester.getRect(bar).bottom);
    expect(tester.getTopLeft(bar).dy, viewport.top + 14);
    expect(tester.getCenter(grip).dy, greaterThan(tester.getBottomLeft(bar).dy));
    expect(tester.getCenter(grip).dx, lessThan(tester.getCenter(fullscreenButton).dx));
    expect(tester.getCenter(fullscreenButton).dx, lessThan(tester.getCenter(collapse).dx));

    await tester.tap(fullscreenButton);
    await tester.pumpAndSettle();
    expect(exitFullscreen.hitTestable(), findsOneWidget);
    expect(tester.getCenter(exitFullscreen),
        tester.getCenter(find.byTooltip('Exit Fullscreen')));
    final fullscreenStyle = tester.widget<TextButton>(find.ancestor(
        of: exitFullscreen, matching: find.byType(TextButton))).style!;
    expect(fullscreenStyle.splashFactory, NoSplash.splashFactory);
    expect(fullscreenStyle.backgroundColor!.resolve({}), Colors.transparent);
    expect(fullscreenButton, findsNothing);
    await tester.drag(grip, const Offset(0, 105));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(bar).dy, greaterThan(viewport.top + 60));

    await tester.tap(collapse);
    await tester.pumpAndSettle();
    expect(bar, findsNothing);
    expect(grip.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(grip).dy, viewport.top + 14);
    expect(corners(), BorderRadius.circular(12));
    expect(expand.hitTestable(), findsOneWidget);
    await tester.tap(exitFullscreen);
    await tester.pumpAndSettle();
    expect(fullscreenButton.hitTestable(), findsOneWidget);

    final beforeDrag = tester.getCenter(grip);
    await tester.drag(grip, const Offset(55, 62));
    await tester.pumpAndSettle();
    expect(tester.getCenter(grip).dx, greaterThan(beforeDrag.dx + 20));
    expect(tester.getCenter(grip).dy, greaterThan(beforeDrag.dy + 20));
    expect(dragStates, [true, false, true, false]);
    await tester.tap(expand);
    await tester.pumpAndSettle();
    expect(bar.hitTestable(), findsOneWidget);
    expect(collapse.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Future<void> pumpMonitor(WidgetTester tester,
      {Brightness brightness = Brightness.light,
      double width = 360,
      double scale = 1,
      VoidCallback? onHide}) async {
    await tester.pumpWidget(MaterialApp(
      theme: brightness == Brightness.dark
          ? MyTheme.darkTheme
          : MyTheme.lightTheme,
      home: MediaQuery(
        data: MediaQueryData(
            textScaler: TextScaler.linear(scale), disableAnimations: true),
        child: Scaffold(
          body: Align(
            alignment: Alignment.bottomLeft,
            child: SizedBox(
              width: width,
              child: Stage1SessionQualityMonitor(
                  model: model, onHide: onHide ?? () {}),
            ),
          ),
        ),
      ),
    ));
  }

  testWidgets('touch monitor keeps anchor through rotation and drag',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(300, 560));
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: Stage1SessionQualityMonitor(model: model, touch: true,
          movable: true, onHide: () {}),
    )));
    final fps = find.text('- FPS');
    final top = tester.getCenter(fps);
    await tester.tap(fps);
    await tester.pumpAndSettle();
    expect(tester.getCenter(fps), top);
    expect(tester.getCenter(find.text('Resolution')).dy, greaterThan(top.dy));
    await tester.drag(fps, const Offset(-500, 800));
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(620, 270));
    await tester.pumpAndSettle();
    expect(tester.getCenter(fps).dy, greaterThan(210));
    expect(tester.getCenter(find.text('Resolution')).dy, lessThan(210));
    expect(tester.takeException(), isNull);
  });

  for (final camera in [false, true]) {
    testWidgets('movable monitor follows available height, camera=$camera',
        (tester) async {
      ffi.connType = camera ? ConnType.viewCamera : ConnType.defaultConn;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: Stage1SessionQualityMonitor(
          model: model, movable: true, onHide: () {},
        )),
      ));
      final fps = find.text('- FPS');
      final details = find.text('Resolution');
      Future<void> check(bool below) async {
        final before = tester.getCenter(fps);
        await tester.tap(fps);
        await tester.pumpAndSettle();
        expect(tester.getCenter(fps), before);
        expect(tester.getCenter(details).dy,
            below ? greaterThan(before.dy) : lessThan(before.dy));
        expect(find.byIcon(below ? Icons.expand_less : Icons.expand_more),
            findsOneWidget);
        await tester.tap(fps);
        await tester.pumpAndSettle();
        expect(tester.getCenter(fps), before);
      }

      await check(false);
      await tester.drag(fps, const Offset(1000, -1000));
      await tester.pumpAndSettle();
      expect(tester.getCenter(fps).dx, greaterThan(400));
      expect(tester.getCenter(fps).dy, lessThan(40));
      await check(true);
      await tester.drag(fps, const Offset(-1000, 0));
      await tester.pumpAndSettle();
      expect(tester.getCenter(fps).dx, lessThan(400));
      await check(true);
      // Still in the upper half, but a complete panel fits above.
      await tester.drag(fps, const Offset(0, 265));
      await tester.pumpAndSettle();
      expect(tester.getCenter(fps).dy, lessThan(300));
      await check(false);
      await tester.drag(fps, const Offset(1000, 1000));
      await tester.pumpAndSettle();
      await check(false);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('monitor cards align and arrow hover stays local', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Stage1SessionQualityMonitor(
        model: model, movable: true, onHide: () {},
      )),
    ));
    final arrow = find.byKey(const ValueKey('quality-monitor-toggle'));
    final fps = find.text('- FPS');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(arrow));
    await tester.pumpAndSettle();
    expect(tester.getSize(arrow).width, 24);
    expect(tester.widget<InkWell>(arrow).hoverColor, isNot(Colors.transparent));
    expect(tester.widget<InkWell>(find.ancestor(
      of: fps, matching: find.byType(InkWell)).first).hoverColor, Colors.transparent);
    await tester.tap(arrow);
    await tester.pumpAndSettle();
    Rect card(Finder child) => tester.getRect(find.ancestor(
        of: child, matching: find.byType(Material)).first);
    for (final dx in [0.0, 170.0, 1000.0]) {
      if (dx != 0) await tester.drag(fps, Offset(dx, 0));
      await tester.pumpAndSettle();
      final details = card(find.text('Resolution'));
      expect(card(fps).left, details.left);
      expect(card(fps).right, details.right);
    }
  });

  testWidgets('compact desktop summary keeps close beside the arrow',
      (tester) async {
    model.data..delay = '2'..fps = '54';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Stage1SessionQualityMonitor(
        model: model, movable: true, onHide: () {},
      )),
    ));
    final arrow = tester.getRect(find.byIcon(Icons.expand_less));
    final close = tester.getRect(find.byIcon(Icons.close));
    expect(close.left - arrow.right, inInclusiveRange(0, 12));
    expect(close.center.dy, arrow.center.dy);
    expect(find.text('54 FPS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('short movable monitor scrolls and flips while dragging',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(340, 230);
    addTearDown(tester.view.reset);
    ffi.ffiModel.pi.currentDisplay = kAllDisplayValue;
    ffi.ffiModel.pi.displays.addAll(List.generate(7, (_) => Display()));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Stage1SessionQualityMonitor(
        model: model, movable: true, onHide: () {},
      )),
    ));
    final fps = find.text('- FPS');
    final bottom = tester.getCenter(fps);
    await tester.tap(fps);
    await tester.pumpAndSettle();
    expect(tester.getCenter(fps), bottom);
    final pane = find.byType(SingleChildScrollView);
    expect(tester.getRect(pane).bottom, lessThan(bottom.dy));
    await tester.drag(fps, const Offset(0, -400));
    await tester.pumpAndSettle();
    final top = tester.getCenter(fps);
    expect(tester.getRect(pane).top, greaterThan(top.dy));
    await tester.ensureVisible(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Close').hitTestable(), findsOneWidget);
    expect(tester.getCenter(fps), top);
    await tester.tap(fps);
    await tester.pumpAndSettle();
    expect(tester.getCenter(fps), top);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disabling active graphs drops history and keeps the summary',
      (tester) async {
    ffi.ffiModel.pi.currentDisplay = 0;
    Future<void> show(bool enabled) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Stage1SessionQualityMonitor(
            model: model,
            movable: true,
            graphsEnabled: enabled,
            onHide: () {},
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    await show(true);
    await tester.tap(find.text('- FPS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Graphs'));
    await tester.pumpAndSettle();
    model.updateQualityStatus({'fps': '{"0":45}', 'decode_us': '{"0":7300}'});
    await tester.pumpAndSettle();
    expect(find.textContaining('Last 1 '), findsOneWidget);
    await show(false);
    expect(find.text('Graphs'), findsNothing);
    expect(find.textContaining('Last 1 '), findsNothing);
    expect(find.text('45 FPS'), findsOneWidget);
    await show(true);
    await tester.tap(find.text('Graphs'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Waiting for video statistics'), findsOneWidget);
  });

  testWidgets('summary preserves unknown path and actual zero measurements',
      (tester) async {
    await pumpMonitor(tester);
    expect(find.text('-'), findsNWidgets(2));
    expect(find.text('- FPS'), findsOneWidget);
    expect(find.text('0ms'), findsNothing);
    expect(find.text('Relay Connection'), findsNothing);
    model.data.fps = '0';
    model.updateQualityStatus({'delay': '137'});
    await tester.pump();
    expect(find.text('137ms'), findsOneWidget);
    expect(find.text('0 FPS'), findsOneWidget);
    ffi.ffiModel.setConnectionType('test-peer', true, true, 'TCP');
    model.updateQualityStatus({'delay': '0'});
    await tester.pump();
    expect(find.text('Direct Connection'), findsOneWidget);
    expect(find.text('0ms'), findsOneWidget);
    ffi.ffiModel.setConnectionType('test-peer', true, false, 'Relay');
    model.updateQualityStatus({});
    await tester.pump();
    expect(find.text('Relay Connection'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    for (final width in [280.0, 360.0]) {
      testWidgets('summary details fit $brightness width $width at text 1.5',
          (tester) async {
        ffi.ffiModel.setConnectionType('test-peer', true, false, 'Relay');
        model.data.fps = '0 0';
        model.updateQualityStatus({
          'delay': '137',
          'speed': '8.6Mbps',
          'target_bitrate': '8600',
          'codec_format': 'H265',
          'chroma': '4:4:4',
        });
        await pumpMonitor(tester,
            brightness: brightness, width: width, scale: 1.5);
        expect(find.text('Speed'), findsNothing);
        await tester.tap(find.text('137ms'));
        await tester.pump();
        expect(find.text('8.6Mbps'), findsOneWidget);
        expect(find.text('8600kb'), findsOneWidget);
        expect(find.text('H265'), findsOneWidget);
        expect(find.text('4:4:4'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('137ms'));
        await tester.pump();
        expect(find.text('Speed'), findsNothing);
      });
    }
  }

  testWidgets('decode latency follows display and ignores network-only ticks',
      (tester) async {
    final pi = ffi.ffiModel.pi;
    pi.displays.addAll([Display(), Display()]);
    pi.currentDisplay = 0;
    await pumpMonitor(tester);
    await tester.tap(find.text('- FPS'));
    await tester.pumpAndSettle();
    expect(find.text('Decode latency'), findsOneWidget);
    expect(model.decodeLatency, '—');
    model.updateQualityStatus({'decode_us': '{"0":8000,"1":12480}'});
    model.updateQualityStatus({'decode_us': '', 'delay': '4'});
    await tester.pump();
    expect(find.text('8.0 ms'), findsOneWidget);
    pi.currentDisplay = 1;
    expect(model.decodeLatency, '12.5 ms');
    expect(model.estimatedLatency, '—');
    model.updateQualityStatus({'fps': '{"1":50}', 'decode_us': '{"1":3000}',
      'pipeline_us': '{"1":12000}', 'delay': '30'});
    expect(model.estimatedLatency, '≈52 ms');
    await tester.pump();
    expect(find.text('≈52 ms'), findsOneWidget);
    model.updateQualityStatus({'delay': '20', 'decode_us': ''});
    expect(model.estimatedLatency, '≈42 ms');
    model.updateQualityStatus({'fps': '{"1":1}', 'decode_us': '{"1":3000}',
      'pipeline_us': '{"1":12000}'});
    expect(model.estimatedLatency, '—');
    model.updateQualityStatus({'fps': '{"1":60}', 'decode_us': '{"1":3000}',
      'pipeline_us': '{"1":-5}'});
    expect(model.estimatedLatency, '—');
    pi.currentDisplay = 0;
    expect(model.estimatedLatency, '—');
    model.updateQualityStatus({'decode_us': '{"0":8000,"1":12480}', 'fps': '{"0":30}'});
    expect(model.estimatedLatency, '—');
    pi.currentDisplay = kAllDisplayValue;
    expect(model.decodeLatency, '8.0 ms / 12.5 ms');
    model.updateQualityStatus({'decode_us': '{}'});
    await tester.pump();
    expect(find.text('8.0 ms'), findsNothing);
    expect(model.decodeLatency, '—');
  });

  testWidgets('expanded details show actual selected display resolution',
      (tester) async {
    final display = Display()
      ..width = 2560
      ..height = 1440;
    ffi.ffiModel.pi.displays.add(display);
    ffi.ffiModel.pi.currentDisplay = 0;
    await pumpMonitor(tester);
    final summary = tester.getCenter(find.text('- FPS'));
    await tester.tap(find.text('- FPS'));
    await tester.pump();
    expect(tester.getCenter(find.text('- FPS')), summary);
    expect(
        tester.getBottomLeft(find.text('Resolution')).dy, lessThan(summary.dy));
    expect(find.text('Screen'), findsOneWidget);
    expect(find.text('Screen 1'), findsOneWidget);
    expect(find.text('2560 × 1440'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('camera uses current frame dimensions without desktop labels',
      (tester) async {
    ffi.connType = ConnType.viewCamera;
    ffi.ffiModel.pi.displays.addAll([
      Display()
        ..width = 640
        ..height = 480,
      Display()
        ..width = 1280
        ..height = 720,
    ]);
    ffi.ffiModel.pi.currentDisplay = 1;
    await pumpMonitor(tester, brightness: Brightness.dark, scale: 1.5);
    await tester.tap(find.text('- FPS'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Screen'), findsNothing);
    expect(find.text('Resolution'), findsOneWidget);
    expect(find.text('1280 × 720'), findsOneWidget);
    expect(find.text('640 × 480'), findsNothing);
    ffi.ffiModel.pi.displays.clear();
    model.notifyListeners();
    await tester.pump();
    expect(find.text('1280 × 720'), findsNothing);
    expect(find.text('Resolution'), findsOneWidget);
  });

  testWidgets('all selected displays list real dimensions or unknown',
      (tester) async {
    ffi.ffiModel.pi.displays.addAll([
      Display()
        ..width = 1920
        ..height = 1080,
      Display()
        ..width = 2560
        ..height = 1440,
    ]);
    ffi.ffiModel.pi.currentDisplay = kAllDisplayValue;
    await pumpMonitor(tester);
    await tester.tap(find.text('- FPS'));
    await tester.pump();
    expect(find.text('All screens (2)'), findsOneWidget);
    expect(find.text('Screen 1'), findsOneWidget);
    expect(find.text('1920 × 1080'), findsOneWidget);
    expect(find.text('Screen 2'), findsOneWidget);
    expect(find.text('2560 × 1440'), findsOneWidget);
    ffi.ffiModel.pi.displays.clear();
    model.notifyListeners();
    await tester.pump();
    expect(find.text('All screens (2)'), findsNothing);
    expect(find.text('Resolution'), findsOneWidget);
    expect(find.text('Speed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('short session keeps summary usable and details scroll to hide',
      (tester) async {
    var hides = 0;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(300, 220);
    addTearDown(tester.view.reset);
    ffi.ffiModel.pi.currentDisplay = kAllDisplayValue;
    ffi.ffiModel.pi.displays.addAll(List.generate(6, (_) => Display()));
    await pumpMonitor(tester, scale: 1.5, onHide: () => hides++);
    await tester.tap(find.text('- FPS'));
    await tester.pumpAndSettle();
    expect(find.text('- FPS').hitTestable(), findsOneWidget);
    await tester.ensureVisible(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    expect(hides, 1);
    expect(tester.takeException(), isNull);
  });

  for (final axis in Axis.values) {
    testWidgets('narrow $axis toolbar scrolls without moving disconnect',
        (tester) async {
      var closed = 0;
      var remoteDowns = 0;
      final horizontal = axis == Axis.horizontal;
      await tester.pumpWidget(MaterialApp(
        theme: horizontal ? MyTheme.lightTheme : MyTheme.darkTheme,
        home: Scaffold(
          body: Stack(children: [
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => remoteDowns++,
              child: const SizedBox.expand(),
            ),
            SizedBox(
              width: horizontal ? 184 : null,
              height: horizontal ? null : 184,
              child: Stage1SessionToolbar(
                axis: axis,
                actions: [
                  for (var i = 0; i < 8; i++)
                    Stage1ToolbarButton(
                      tooltip: 'Display $i',
                      monitor: Text('$i'),
                      active: i == 0,
                      onPressed: () {},
                    ),
                ],
                disconnect: Stage1ToolbarButton(
                  tooltip: 'Close',
                  asset: 'assets/close.svg',
                  danger: true,
                  onPressed: () => closed++,
                ),
              ),
            ),
          ]),
        ),
      ));
      await tester.pumpAndSettle();
      final close = find.byTooltip('Close');
      final position = tester.getCenter(close);
      expect(find.text('7').hitTestable(), findsNothing);
      await tester.drag(find.text('1'),
          horizontal ? const Offset(-240, 0) : const Offset(0, -240));
      await tester.pumpAndSettle();
      expect(find.text('7').hitTestable(), findsOneWidget);
      expect(tester.getCenter(close), position);
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(closed, 1);
      expect(remoteDowns, 0);
      const outside = Offset(300, 300);
      expect(
          tester.getRect(find.byType(Stage1SessionToolbar)).contains(outside),
          isFalse);
      await tester.tapAt(outside);
      expect(remoteDowns, 1);
      expect(tester.takeException(), isNull);
    });
  }

  for (final dark in [false, true]) {
    testWidgets(
        'display choices follow the current screen and capability: $dark',
        (tester) async {
      final selected = <int>[];
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize =
          dark ? const Size(350, 390) : const Size(600, 410);
      addTearDown(tester.view.reset);
      Future<void> open(int current, bool allowAll) async {
        await tester.pumpWidget(MaterialApp(
          theme: dark ? MyTheme.darkTheme : MyTheme.lightTheme,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(dark ? 1.5 : 1)),
              child: child!),
          home: Scaffold(
              body: Stage1SessionToolbar(
                  axis: Axis.horizontal,
                  actions: [
                    Stage1ToolbarButton(
                        tooltip: 'Display',
                        glyph: Stage1ToolbarGlyph.screen,
                        panelTitle: 'Display',
                        menuChildren: [
                          Stage1DisplayChoices(
                              count: 2,
                              current: current,
                              allowAll: allowAll,
                              onSelected: selected.add),
                        ]),
                  ],
                  disconnect: Stage1ToolbarButton(
                      tooltip: 'Close',
                      glyph: Stage1ToolbarGlyph.leaveSession,
                      onPressed: () {}))),
        ));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Display'));
        await tester.pumpAndSettle();
      }

      await open(0, false);
      expect(find.text('All monitors'), findsNothing);
      expect(
          tester
              .getSemantics(find.text('Monitor 1'))
              .getSemanticsData()
              .hasFlag(SemanticsFlag.isSelected),
          isTrue);
      expect(
          tester
              .getSemantics(find.text('Monitor 2'))
              .getSemanticsData()
              .hasFlag(SemanticsFlag.isSelected),
          isFalse);
      await tester.tap(find.text('Monitor 2'));
      await tester.pumpAndSettle();
      expect(find.text('Monitor 1'), findsNothing);
      await open(1, true);
      expect(
          tester
              .getSemantics(find.text('Monitor 2'))
              .getSemanticsData()
              .hasFlag(SemanticsFlag.isSelected),
          isTrue);
      await tester.tap(find.text('All monitors'));
      await tester.pumpAndSettle();
      await open(kAllDisplayValue, true);
      expect(
          tester
              .getSemantics(find.text('All monitors'))
              .getSemanticsData()
              .hasFlag(SemanticsFlag.isSelected),
          isTrue);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('Monitor 1'), findsNothing);
      expect(selected, [1, kAllDisplayValue]);
    });
  }

  test('adaptive fit uses one scale for both axes in a square viewport', () {
    for (final (w, h) in [(1920, 1080), (1080, 1920)]) {
      final scale = ViewStyle(
              style: kRemoteViewStyleAdaptive,
              width: 960,
              height: 960,
              displayWidth: w,
              displayHeight: h)
          .scale;
      expect(scale, .5);
    }
  });

  testWidgets('fit keeps the remote aspect and custom keeps the parent open',
      (tester) async {
    final changes = <String>[];
    final size = ValueNotifier<Size?>(const Size(1920, 1080));
    addTearDown(size.dispose);
    await tester.pumpWidget(MaterialApp(
        theme: MyTheme.darkTheme,
        home: Scaffold(
            body: Stage1SessionToolbar(
                axis: Axis.horizontal,
                actions: [
                  Stage1ToolbarButton(
                      tooltip: 'Display',
                      glyph: Stage1ToolbarGlyph.screen,
                      panelTitle: 'Display',
                      menuChildren: [
                        ValueListenableBuilder<Size?>(
                            valueListenable: size,
                            builder: (_, value, __) => Stage1ViewScale(
                                current: kRemoteViewStyleAdaptive,
                                remoteSize: value,
                                onChanged: changes.add))
                      ]),
                ],
                disconnect: Stage1ToolbarButton(
                    tooltip: 'Close',
                    glyph: Stage1ToolbarGlyph.leaveSession,
                    onPressed: () {})))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Display'));
    await tester.pumpAndSettle();
    expect(find.textContaining('16:9'), findsOneWidget);
    size.value = const Size(1080, 1920);
    await tester.pumpAndSettle();
    expect(find.textContaining('9:16'), findsOneWidget);
    size.value = null;
    await tester.pumpAndSettle();
    expect(find.textContaining('9:16'), findsNothing);
    await tester.tap(find.text('Scale adaptive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scale custom'));
    await tester.pumpAndSettle();
    expect(changes, [kRemoteViewStyleCustom]);
    expect(find.text('Scale custom').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Scale custom'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scale original'));
    await tester.pumpAndSettle();
    expect(changes, [kRemoteViewStyleCustom, kRemoteViewStyleOriginal]);
    expect(find.text('Scale original'), findsNothing);
  });

  testWidgets('active toolbar glyphs stay centered across button types',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.lightTheme,
      home: Scaffold(
        body: Center(
          child: Stage1SessionToolbar(
            axis: Axis.horizontal,
            actions: [
              Stage1ToolbarButton(
                tooltip: 'Sound',
                glyph: Stage1ToolbarGlyph.speaker,
                active: true,
                onPressed: () {},
              ),
              Stage1ToolbarButton(
                tooltip: 'Performance',
                glyph: Stage1ToolbarGlyph.graph,
                active: true,
                onPressed: () {},
              ),
              Stage1ToolbarButton(
                tooltip: 'Options',
                glyph: Stage1ToolbarGlyph.more,
                menuChildren: [
                  MenuItemButton(onPressed: () {}, child: const Text('Choice')),
                ],
              ),
              Stage1ToolbarButton(
                tooltip: 'Monitor',
                monitor: const Icon(Icons.monitor),
                active: true,
                topLevel: false,
                onPressed: () {},
              ),
            ],
            disconnect: const SizedBox.shrink(),
          ),
        ),
      ),
    ));

    void expectCentered(String label, Finder glyph) {
      final button = find.byTooltip(label);
      final content = find.descendant(of: button, matching: glyph);
      expect(tester.getCenter(content), tester.getCenter(button));
    }

    for (final label in ['Sound', 'Performance', 'Options']) {
      expectCentered(label, find.byType(SvgPicture));
    }
    expectCentered('Monitor', find.byIcon(Icons.monitor));
    final context = tester.element(find.byTooltip('Sound'));
    final selected = Stage1ToolbarStyle.button(context, active: true);
    final unselected = Stage1ToolbarStyle.button(context);
    expect(unselected.backgroundColor!.resolve({WidgetState.focused}),
        isNot(selected.backgroundColor!.resolve({})));

    await tester.tap(find.byTooltip('Options'));
    await tester.pumpAndSettle();
    expect(find.text('Choice'), findsOneWidget);
    expectCentered('Options', find.byType(SvgPicture));
    expect(tester.takeException(), isNull);
  });

  testWidgets('icon-only toolbar actions reveal their name on keyboard focus',
      (tester) async {
    var disconnects = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Stage1SessionToolbar(
          axis: Axis.horizontal,
          actions: const [],
          disconnect: Stage1ToolbarButton(
            tooltip: 'Disconnect remote session',
            glyph: Stage1ToolbarGlyph.leaveSession,
            danger: true,
            onPressed: () => disconnects++,
          ),
        ),
      ),
    ));
    expect(find.text('Disconnect remote session'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.text('Disconnect remote session'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(disconnects, 1);
  });

  testWidgets('toolbar hover, disabled and nested actions stay local',
      (tester) async {
    var selected = 0;
    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.darkTheme,
      home: Scaffold(
        body: Center(
          child: Stage1SessionToolbar(
            axis: Axis.horizontal,
            actions: [
              Stage1ToolbarButton(
                tooltip: 'Display',
                asset: 'assets/pinned.svg',
                menuChildren: [
                  const MenuItemButton(onPressed: null, child: Text('Locked')),
                  SubmenuButton(
                    menuChildren: [
                      MenuItemButton(
                        onPressed: () => selected++,
                        child: const Text('Choose'),
                      ),
                    ],
                    child: const Text('More'),
                  ),
                ],
              ),
            ],
            disconnect: Stage1ToolbarButton(
              tooltip: 'Close',
              danger: true,
              asset: 'assets/close.svg',
              onPressed: () {},
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final menu = find.byTooltip('Display');
    expect(tester.getSize(menu), const Size(34, 32));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(menu));
    await tester.pumpAndSettle();
    expect(find.text('Locked'), findsNothing);
    await mouse.removePointer();
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Locked'));
    await tester.pumpAndSettle();
    expect(find.text('More'), findsOneWidget);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(find.text('More'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final kind in [PointerDeviceKind.mouse, PointerDeviceKind.touch]) {
    testWidgets('local summary $kind blocks only its own pointer footprint',
        (tester) async {
      var downs = 0;
      var ups = 0;
      var hides = 0;
      await tester.pumpWidget(MaterialApp(
        theme: MyTheme.lightTheme,
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) => downs++,
                  onPointerUp: (_) => ups++,
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                top: 64,
                bottom: 10,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Stage1SessionQualityMonitor(
                    model: model,
                    movable: true,
                    onHide: () {
                      hides++;
                      binding.show = false;
                      model.checkShowQualityMonitor(_sessionId);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ));
      final grip = find.byIcon(Icons.open_with);
      final start = tester.getCenter(grip);
      await tester.drag(grip, const Offset(90, -55), kind: kind);
      await tester.pump();
      final moved = tester.getCenter(grip);
      expect(moved.dx, greaterThan(start.dx));
      expect(moved.dy, lessThan(start.dy));
      await tester.tap(find.text('- FPS'), kind: kind);
      await tester.pump();
      expect(find.text('Speed'), findsOneWidget);
      final expanded = tester.getCenter(grip);
      await tester.drag(grip, const Offset(-60, 45), kind: kind);
      await tester.pump();
      expect(tester.getCenter(grip).dx, lessThan(expanded.dx));
      expect(tester.getCenter(grip).dy, greaterThan(expanded.dy));
      final close = find.widgetWithIcon(TextButton, Icons.close);
      expect(tester.widget<TextButton>(close).style!.splashFactory,
          NoSplash.splashFactory);
      expect(tester.getSize(close), const Size(28, 28));
      await tester.tap(find.text('Speed'), kind: kind);
      await tester.pump();
      expect(downs, 0);
      expect(ups, 0);
      await tester.tapAt(const Offset(600, 575), kind: kind);
      expect(downs, 1);
      expect(ups, 1);
      await tester.tap(find.byIcon(Icons.close), kind: kind);
      await tester.pump();
      expect(hides, 1);
      expect(find.text('- FPS'), findsNothing);
      expect(downs, 1);
      expect(ups, 1);
      await tester.tapAt(const Offset(25, 575), kind: kind);
      expect(downs, 2);
      expect(ups, 2);
      expect(tester.takeException(), isNull);
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('small expand control $brightness at 1.5 taps not drags',
        (tester) async {
      var expands = 0;
      var drags = 0;
      await tester.pumpWidget(MaterialApp(
        theme: brightness == Brightness.dark
            ? MyTheme.darkTheme
            : MyTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.5),
              disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: Draggable<int>(
              axis: Axis.horizontal,
              data: 1,
              feedback: const SizedBox(width: 32, height: 20),
              onDragStarted: () => drags++,
              child: Stage1SessionExpandButton(
                  icon: Icons.expand_more, onPressed: () => expands++),
            ),
          ),
        ),
      ));
      expect(tester.getSize(find.byType(Stage1SessionExpandButton)),
          const Size(32, 20));
      expect(find.byType(TextButton), findsOneWidget);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.byType(TextButton)));
      await tester.pump();
      expect(expands, 0);
      await tester.tap(find.byType(TextButton));
      await tester.pump();
      expect(expands, 1);
      await tester.drag(find.byType(TextButton), const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(drags, 1);
      expect(expands, 1);
      await mouse.removePointer();
      expect(tester.takeException(), isNull);
    });
  }
}
