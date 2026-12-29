import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_hbb/common/widgets/remote_input.dart';
import 'package:flutter_hbb/models/input_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _Recorder extends Fake implements InputModel {
  final events = <String>[];
  @override
  bool get isViewOnly => false;
  @override
  void onPointDownImage(PointerDownEvent e) => events.add('down');
  @override
  void onPointMoveImage(PointerMoveEvent e) => events.add('move');
  @override
  void onPointUpImage(PointerUpEvent e) => events.add('up');
  @override
  void onPointHoverImage(PointerHoverEvent e) {}
}

void main() {
  for (final consume in [true, false]) {
    testWidgets('export consumes only its own pointer sequence $consume', (tester) async {
      final input = _Recorder();
      final seen = <PointerEvent>[];
      await tester.pumpWidget(RawPointerMouseRegion(
          inputModel: input,
          consumePointer: (event) {
            seen.add(event);
            return consume;
          },
          child: const ColoredBox(color: Color(0xff000000))));
      final mouse = await tester.startGesture(const Offset(50, 50),
          kind: PointerDeviceKind.mouse);
      await mouse.moveBy(const Offset(20, 0));
      await mouse.up();
      expect(seen, hasLength(3));
      expect(input.events, consume ? <String>[] : ['down', 'move', 'up']);
    });
  }
}
