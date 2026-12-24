import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/widgets/overlay.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

final _sessionId = UuidValue('00000000-0000-0000-0000-000000000000');

class _Binding extends Fake implements RustdeskImpl {
  @override
  Future<bool> sessionGetToggleOption(
          {required UuidValue sessionId, required String arg, dynamic hint}) async =>
      true;

  @override
  String translate({required String name, required String locale, dynamic hint}) =>
      name;
}

class _FakeFFI implements FFI {
  @override
  UuidValue get sessionId => _sessionId;

  @override
  late final FfiModel ffiModel = FfiModel(WeakReference(this));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeFFI ffi;
  late QualityMonitorModel model;

  setUp(() {
    platformFFI.setBindingForTesting(_Binding());
    ffi = _FakeFFI();
    model = QualityMonitorModel(WeakReference(ffi));
  });

  Future<void> showMonitor(WidgetTester tester) async {
    await model.checkShowQualityMonitor(_sessionId);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: QualityMonitor(model)),
    ));
  }

  testWidgets('zero FPS does not replace measured delay with zero', (tester) async {
    for (final fps in [null, '0', '0 0']) {
      model.data.fps = fps;
      model.updateQualityStatus({'delay': '137'});
      await showMonitor(tester);
      expect(find.text('137ms'), findsOneWidget);
      expect(find.text('0ms'), findsNothing);
    }
    model.updateQualityStatus({'delay': '0'});
    await tester.pump();
    expect(find.text('0ms'), findsOneWidget);
  });

  testWidgets('missing delay is unavailable rather than a measurement',
      (tester) async {
    await showMonitor(tester);
    expect(find.text('-ms'), findsNothing);
    expect(find.text('0ms'), findsNothing);
    expect(
        find.descendant(
            of: find.ancestor(of: find.text('Delay'), matching: find.byType(Row)),
            matching: find.text('-')),
        findsOneWidget);
    model.data.delay = '';
    await showMonitor(tester);
    expect(find.text('ms'), findsNothing);
    expect(
        find.descendant(
            of: find.ancestor(of: find.text('Delay'), matching: find.byType(Row)),
            matching: find.text('-')),
        findsOneWidget);
  });

  testWidgets('connection path distinguishes unknown direct and relay',
      (tester) async {
    await showMonitor(tester);
    expect(find.text('Connection'), findsOneWidget);
    expect(
        find.descendant(
            of: find.ancestor(
                of: find.text('Connection'), matching: find.byType(Row)),
            matching: find.text('-')),
        findsOneWidget);
    expect(find.text('Relay Connection'), findsNothing);
    expect(find.text('Direct Connection'), findsNothing);

    ffi.ffiModel.setConnectionType('test-peer', true, true, 'TCP');
    model.updateQualityStatus({'delay': '20'});
    await tester.pump();
    expect(find.text('Direct Connection'), findsOneWidget);

    ffi.ffiModel.setConnectionType('test-peer', true, false, 'Relay');
    model.updateQualityStatus({'delay': '40'});
    await tester.pump();
    expect(find.text('Relay Connection'), findsOneWidget);
    expect(find.text('Direct Connection'), findsNothing);
  });
}
