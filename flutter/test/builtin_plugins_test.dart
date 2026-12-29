import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/session_curves.dart';
import 'package:flutter_hbb/desktop/widgets/zerotier_panel.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/utils/session_mini_window.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

class CurveFixture implements FFI {
  @override
  UuidValue get sessionId => UuidValue('00000000-0000-0000-0000-000000000000');
  @override
  late final FfiModel ffiModel = FfiModel(WeakReference(this));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Window extends Fake implements WindowController {
  Rect rect = const Rect.fromLTWH(40, 60, 1200, 720);
  bool maximized = true;
  bool fail = false;
  @override
  Future<bool> isMaximized() async => maximized;
  @override
  Future<void> maximize() async {
    maximized = true;
  }

  @override
  Future<void> unmaximize() async {
    maximized = false;
  }

  @override
  Future<Rect> getFrame() async => rect;
  @override
  Future<void> setFrame(Rect frame) async {
    if (fail) throw StateError('window gone');
    rect = frame;
  }
}

void main() {
  test('virtual target rejects self, non-private and malformed input', () {
    const own = ['10.1.2.3'];
    for (final ip in [
      '10.1.2.3:21118',
      '169.254.1.1',
      '1.2.3.4',
      '10.1.2.5:0',
      '10.1.2.3,10.1.2.4',
      'host',
      '10.1.2.256'
    ]) {
      expect(virtualTarget(ip, own), isNull);
    }
    expect(virtualTarget('10。1。2。4：21118', own), '10.1.2.4:21118');
    expect(virtualTarget('10.1.2.4', []), isNull);
  });
  testWidgets('ZeroTier is explicit and refresh recovers from missing adapter',
      (tester) async {
    var reads = 0;
    final requests = <String>[];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ZeroTierPanel(
                zh: true,
                read: () async => reads++ == 0 ? [] : ['10.1.2.3'],
                request: (ip) async {
                  requests.add(ip);
                }))));
    await tester.pumpAndSettle();
    expect(find.text('请求连接'), findsNothing);
    await tester.tap(find.byTooltip('刷新'));
    await tester.pumpAndSettle();
    expect(find.text('10.1.2.3'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '10.1.2.3');
    await tester.tap(find.text('请求连接'));
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    await tester.enterText(find.byType(TextField), '10.1.2.4');
    await tester.tap(find.text('请求连接'));
    await tester.pumpAndSettle();
    expect(requests, ['10.1.2.4']);
  });
  testWidgets(
      'graphs limit samples, ignore network-only events and reset on display change',
      (tester) async {
    final ffi = CurveFixture();
    final model = QualityMonitorModel(WeakReference(ffi));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SessionCurves(model: model, zh: true))));
    model.updateQualityStatus(
        {'fps': '{}', 'decode_us': '', 'delay': '4', 'target_bitrate': '4800'});
    await tester.pump();
    expect(find.textContaining('等待下一次'), findsOneWidget);
    for (var i = 0; i < 65; i++) {
      model.updateQualityStatus({'fps': '{"0":45}', 'decode_us': '{"0":7300}'});
    }
    await tester.pump();
    expect(find.textContaining('最近 60 次'), findsOneWidget);
    for (final label in ['45 FPS', '7.3 ms', '4.0 ms', '4800 kbps']) {
      expect(find.text(label), findsOneWidget);
    }
    ffi.ffiModel.pi.currentDisplay = 1;
    model.updateQualityStatus({'fps': '{"0":33}', 'decode_us': '{}'});
    await tester.pump();
    expect(find.textContaining('最近 1 次'), findsOneWidget);
    expect(find.text('45 FPS'), findsNothing);
    expect(find.text('7.3 ms'), findsNothing);
    ffi.ffiModel.pi.currentDisplay = -1;
    model.updateQualityStatus({'fps': '{}', 'decode_us': '{}'});
    await tester.pump();
    expect(find.textContaining('选择单屏'), findsOneWidget);
    expect(find.text('帧率'), findsNothing);
  });
  test('disabling while a window is shrinking restores the original frame',
      () async {
    final w = _Window();
    final original = w.rect;
    final control = SessionMiniWindow();
    final entering = control.toggle(w, 1.6,
        screen: () async =>
            (work: const Rect.fromLTWH(0, 0, 1600, 900), scale: 1.0));
    await control.restore(w);
    await entering;
    expect(w.rect, original);
    expect(w.maximized, isTrue);
    expect(control.temporaryFrame, isFalse);
  });
  test('mini window remains inside a scaled negative-origin monitor', () {
    const work = Rect.fromLTWH(-1440, -100, 1440, 860);
    final bounds = compactFrame(work, 1.5, 16 / 10);
    expect(bounds.intersect(work), bounds);
    expect(bounds.width, 780);
    expect(compactFrame(const Rect.fromLTWH(0, 0, 400, 320), 2, 0).height,
        lessThan(320));
  });
  test(
      'mini window restores size and maximization and retains retry on failure',
      () async {
    final w = _Window();
    final original = w.rect;
    final control = SessionMiniWindow();
    Future<({Rect work, double scale})> screen() async =>
        (work: const Rect.fromLTWH(0, 0, 1600, 900), scale: 1.0);
    w.fail = true;
    await expectLater(control.toggle(w, 1.6, screen: screen), throwsStateError);
    expect(w.maximized, isTrue);
    expect(control.active, isFalse);
    w.fail = false;
    await control.toggle(w, 1.6, screen: screen);
    expect(control.temporaryFrame, isTrue);
    expect(w.rect.width, 520);
    expect(w.maximized, isFalse);
    w.fail = true;
    await expectLater(control.toggle(w, 1.6), throwsStateError);
    expect(control.active, isTrue);
    w.fail = false;
    await control.toggle(w, 1.6);
    expect(control.temporaryFrame, isFalse);
    expect(w.rect, original);
    expect(w.maximized, isTrue);
    expect(control.active, isFalse);
  });
}
