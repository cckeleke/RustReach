import 'package:flutter/material.dart';
import 'package:flutter_hbb/mobile/widgets/side_touchpad.dart';
import 'package:flutter_hbb/models/input_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final clicks = <MouseButtons>[];
  final taps = <Offset>[];
  final moves = <Offset>[];
  const image = Key('picture');

  setUp(() {
    clicks.clear();
    taps.clear();
    moves.clear();
  });

  Widget session(Size viewport, double pictureWidth, {bool menu = false}) {
    var position = PicturePosition.left;
    return MaterialApp(home: StatefulBuilder(builder: (context, update) {
      void select(PicturePosition value) => update(() => position = value);
      return Stack(children: [
        Center(
            child: SizedBox.fromSize(
          size: viewport,
          child: SideTouchpad(
              position: position,
              onPositionChanged: select,
              pictureWidth: pictureWidth,
              onClick: clicks.add,
              onMove: moves.add,
              canvas: (_) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (event) => taps.add(event.localPosition),
                    child: Center(
                        child: SizedBox(
                            key: image, width: pictureWidth, height: 360)),
                  )),
        )),
        if (menu)
          PicturePositionSelector(
              position: position, onChanged: select, chinese: true),
      ]);
    }));
  }

  testWidgets('position menu centers, swaps and restores the touchpad',
      (tester) async {
    await tester.pumpWidget(session(const Size(800, 360), 640, menu: true));
    final pad = find.byIcon(Icons.open_with_rounded);
    for (final entry in {'靠右': 160.0, '居中': 80.0, '靠左': 0.0}.entries) {
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(image)),
          Rect.fromLTWH(entry.value, 120, 640, 360));
      if (entry.key == '居中') {
        expect(pad, findsNothing);
      } else {
        expect(tester.getCenter(pad).dx, entry.key == '靠左' ? 720 : 80);
      }
    }
  });

  testWidgets('20:9 pad moves a 16:9 picture without resizing or leaking taps',
      (tester) async {
    await tester.pumpWidget(session(const Size(800, 360), 640));
    expect(tester.getRect(find.byKey(image)),
        const Rect.fromLTWH(0, 120, 640, 360));
    for (final label in ['Left', 'Mid', 'Right']) {
      await tester.tap(find.text(label));
    }
    final pad = find.byIcon(Icons.open_with_rounded);
    await tester.tap(pad);
    await tester.drag(pad, const Offset(50, -60));
    expect(clicks, [
      MouseButtons.left,
      MouseButtons.wheel,
      MouseButtons.right,
      MouseButtons.left
    ]);
    expect(moves.last.dx, greaterThan(0));
    expect(moves.last.dy, lessThan(0));
    await tester.tap(find.byIcon(Icons.swap_horiz_rounded));
    await tester.pump();
    expect(taps, isEmpty);
    expect(tester.getRect(find.byKey(image)),
        const Rect.fromLTWH(160, 120, 640, 360));
    await tester.tapAt(const Offset(200, 220));
    expect(taps.single, const Offset(120, 100));
  });

  testWidgets('swipe margins to open and swipe swap button outward to close',
      (tester) async {
    await tester.pumpWidget(session(const Size(800, 360), 640, menu: true));
    await tester.tap(find.text('居中'));
    await tester.pumpAndSettle();
    final swap = find.byIcon(Icons.swap_horiz_rounded);
    await tester.dragFrom(const Offset(300, 360), const Offset(90, 0));
    await tester.dragFrom(const Offset(60, 360), const Offset(-50, 0));
    await tester.dragFrom(const Offset(20, 360), const Offset(24, 0));
    await tester.pump();
    expect(swap, findsNothing);
    for (final left in [true, false]) {
      final delta = Offset(left ? 80 : -80, 0);
      final gesture = await tester.startGesture(Offset(left ? 30 : 770, 360));
      await gesture.moveBy(delta / 2);
      tester.element(find.byType(SideTouchpad)).markNeedsBuild();
      await tester.pump();
      await gesture.moveBy(delta / 2);
      await gesture.up();
      await tester.pump();
      expect(tester.getCenter(swap).dx, left ? 80 : 720);
      await tester.drag(swap, -delta);
      await tester.pump();
      expect(swap, findsNothing);
      expect(tester.getCenter(find.byKey(image)), const Offset(400, 300));
    }
    expect(taps, isEmpty);
    expect(clicks, isEmpty);
    expect(moves, isEmpty);
  });

  testWidgets(
      'compact pad keeps three keys; same ratio and portrait stay centered',
      (tester) async {
    await tester.pumpWidget(session(const Size(736, 360), 640));
    expect(find.byType(TextButton), findsNWidgets(3));
    expect(tester.getSize(find.widgetWithText(TextButton, 'Mid')).width, 48);
    for (final viewport in [
      const Size(640, 360),
      const Size(720, 360),
      const Size(360, 540)
    ]) {
      await tester
          .pumpWidget(session(viewport, viewport.width == 360 ? 240 : 640));
      expect(find.byType(TextButton), findsNothing);
      expect(tester.getCenter(find.byKey(image)), const Offset(400, 300));
    }
  });
}
