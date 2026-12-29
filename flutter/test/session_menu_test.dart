import 'package:flutter_hbb/mobile/widgets/side_touchpad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/mobile/widgets/session_menu.dart';

void main() {
  testWidgets('menu stays outside either pad and reclaims the edge on rotation',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Future<void> show(Size size, PicturePosition position) async {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
              data: MediaQueryData(
                  size: size,
                  viewPadding: const EdgeInsets.only(left: 20, right: 12),
                  padding: const EdgeInsets.only(left: 20, right: 12)),
              child: SafeArea(
                  child: SideTouchpad.avoidPad(
                      position,
                      640,
                      SessionMenu(
                          zh: true,
                          tools: () => [],
                          favorite: '',
                          pin: (_) {},
                          disconnect: () {}))))));
      await tester.pumpAndSettle();
    }

    final menu = find.byType(IconButton);
    const landscape = Size(800, 320);
    await show(landscape, PicturePosition.left);
    expect(tester.getRect(menu).right, 660);
    await show(landscape, PicturePosition.right);
    expect(tester.getRect(menu).right, 788);
    await tester.drag(menu, const Offset(-520, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(menu).left, 148);
    await show(const Size(320, 800), PicturePosition.right);
    expect(tester.getRect(menu).left, 20);
  });

  testWidgets('last action scrolls above keyboard in landscape',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(720, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var disconnected = false;
    await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(viewInsets: const EdgeInsets.only(bottom: 160)),
            child: child!),
        home: SessionMenu(
            zh: false,
            tools: () => List.generate(
                6, (i) => SessionTool('item$i', 'Action $i', Icons.tune)),
            favorite: '',
            pin: (_) {},
            disconnect: () => disconnected = true)));
    await tester.tap(find.byTooltip('Session menu'));
    await tester.pumpAndSettle();
    final last = find.text('Disconnect');
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    expect(tester.getRect(last).bottom, lessThanOrEqualTo(160));
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(disconnected, isTrue);
  });

  for (final size in [const Size(320, 640), const Size(760, 320)]) {
    testWidgets('Session menu $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      int taps = 0, commands = 0;
      String pinned = '';
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Stack(fit: StackFit.expand, children: [
        GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++),
        SessionMenu(
            zh: true,
            disconnect: () => commands++,
            favorite: '',
            pin: (id) => pinned = id,
            tools: () => [
                  SessionTool('quality', '画面与帧率', Icons.tune,
                      page: (_) async => const Text('设置内容')),
                  SessionTool('keyboard', '键盘', Icons.keyboard,
                      run: () => commands++),
                ]),
      ]))));
      final button = find.byTooltip('会话菜单');
      await tester.drag(button, Offset(-size.width * .8, 30));
      await tester.pumpAndSettle();
      expect(tester.getCenter(button).dx, 24);
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.longPress(find.text('键盘'));
      await tester.pumpAndSettle();
      expect(pinned, 'keyboard');
      expect(tester.getTopLeft(find.text('键盘')).dy,
          lessThan(tester.getTopLeft(find.text('画面与帧率')).dy));
      await tester.tap(find.text('画面与帧率'));
      await tester.pumpAndSettle();
      expect(find.text('设置内容'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('键盘'), findsOneWidget);
      if (size.width > 400) {
        await tester.tapAt(const Offset(60, 60));
        await tester.pumpAndSettle();
        expect(taps, 0);
        expect(find.text('键盘'), findsNothing);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('键盘'));
      await tester.pumpAndSettle();
      expect(commands, 1);
      expect(taps, 0);
    });
  }
}
