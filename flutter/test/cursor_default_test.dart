import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_custom_cursor/flutter_custom_cursor.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/pages/remote_page.dart';
import 'package:flutter_hbb/generated_bridge.dart' show CursorShape;
import 'package:flutter_hbb/models/input_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/native/custom_cursor.dart';
import 'package:flutter_hbb/utils/image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

// A file of its own: nothing else in this isolate has made the default cursor before the model.

/// A core that keeps no shape.
class _Cursor extends CursorModel {
  _Cursor(FFI ffi) : super(WeakReference(ffi));
  @override
  Future<CursorShape?> fetchCursorShape(String id) => Future.value(null);
  @override
  bool get showsRemoteCursor => false;
}

class _Input extends Fake implements InputModel {
  @override
  final relativeMouseMode = true.obs;

  @override
  Future<void> moveMouse(double x, double y) async {}
}

class _FFI extends Fake implements FFI {
  _FFI() {
    ffiModel = FfiModel(WeakReference(this));
    cursorModel = _Cursor(this);
    canvasModel = CanvasModel(WeakReference(this));
  }
  @override
  final SessionID sessionId = const Uuid().v4obj();
  @override
  late final FfiModel ffiModel;
  @override
  late final CursorModel cursorModel;
  @override
  late final CanvasModel canvasModel;
  @override
  final InputModel inputModel = _Input();
}

String? _key(MouseCursor cursor) =>
    cursor is FlutterCustomMemoryImageCursor ? cursor.key : null;

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final channel = Platform.isWindows
      ? SystemChannels.mouseCursor
      : const MethodChannel('flutter_custom_cursor');
  binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
      (call) async => (call.arguments as Map<dynamic, dynamic>)['name']);

  test('a shape the core cannot give shows the default cursor at once',
      () async {
    final ffi = _FFI();
    final cursor = ffi.cursorModel;
    final pixels = Uint8List.fromList(List.generate(8 * 8 * 4, (i) => i % 256));
    await ffi.ffiModel.handleCursorData('1', 0, 0, 8, 8, pixels);
    final shown = _key(buildCursorOfCache(cursor, 1.0, cursor.cache));
    final evt = {'id': '2'};
    ffi.ffiModel.updateLastCursorId(evt);
    ffi.ffiModel.handleCursorId(evt);
    // Not a wait for the default cursor itself: asking for it would make it.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(cursor.cache, isNull);
    final built = _key(buildCursorOfCache(
        cursor, 1.0, cursor.cache ?? preDefaultCursor.cache));
    expect(built, isNot(shown));
    expect(built, contains('_${kPreDefaultCursorId}_'));
    cursor.disposeImages();
  });

  testWidgets('game cursor paints a reported position independently of local movement',
      (tester) async {
    final ffi = _FFI();
    final cursor = ffi.cursorModel;
    await tester.pumpWidget(MaterialApp(
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<CanvasModel>.value(value: ffi.canvasModel),
          ChangeNotifierProvider<CursorModel>.value(value: cursor),
        ],
        child: Center(
          child: SizedBox(
            width: 320,
            height: 180,
            child: CursorPaint(
                id: 'game', zoomCursor: false.obs, useReportedPosition: true),
          ),
        ),
      ),
    ));
    final paint = find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is ImagePainter);
    expect(paint, findsNothing);

    await cursor.updateCursorPosition({'x': '40', 'y': '55'}, 'game');
    cursor.updateDisplayOriginWithCursor(10, 20, 90, 100);
    await tester.pump();
    expect(cursor.reportedCursorPosition, const Offset(30, 35));
    expect(Offset(cursor.x, cursor.y), const Offset(80, 80));
    expect(paint, findsOneWidget);
    expect(tester.getSize(paint), const Size(320, 180));

    await tester.pumpWidget(const SizedBox.shrink());
    cursor.clear();
    expect(cursor.reportedCursorPosition, isNull);
  });
}
