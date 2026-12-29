import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter_hbb/utils/image.dart' show ImagePainter;
import 'package:flutter/material.dart';
import 'package:flutter_hbb/mobile/widgets/stream_size.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_stream_resolution.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('desktop menu stays open during repeated changes',
      (tester) async {
    final controller = MenuController();
    final writes = <int>[];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: MenuAnchor(
      controller: controller,
      menuChildren: [
        Stage1StreamResolution(
          zh: true,
          read: () async => '0',
          write: (edge) async {
            writes.add(edge);
          },
        )
      ],
      child: const Text('open'),
    ))));
    controller.open();
    await tester.pumpAndSettle();
    for (final label in ['1080P', '540P', '原始']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(controller.isOpen, isTrue);
    }
    expect(writes, [1080, 540, 0]);
    controller.close();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('empty session result is not reported as native', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Stage1StreamResolution(
      zh: true,
      touch: true,
      read: () async => '',
      write: (_) async {},
    ))));
    await tester.pumpAndSettle();
    expect(find.text('重新读取'), findsOneWidget);
    for (final chip in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip))) {
      expect(chip.selected, isFalse);
      expect(chip.onSelected, isNull);
    }
  });
  for (final touch in [true, false]) {
    testWidgets(
        'failed resolution read can be retried without a write, touch=$touch',
        (tester) async {
      var reads = 0;
      final writes = <int>[];
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Stage1StreamResolution(
        zh: true,
        touch: touch,
        read: () async {
          if (++reads == 1) throw StateError('session unavailable');
          return '720';
        },
        write: (edge) async {
          writes.add(edge);
        },
      ))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('重新读取'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('720P'));
      expect(reads, 2);
      expect(writes, isEmpty);
    });

    testWidgets('resolution writes stay serialized and retryable, touch=$touch',
        (tester) async {
      final first = Completer<void>();
      final writes = <int>[];
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Stage1StreamResolution(
        zh: true,
        touch: touch,
        read: () async => '1080',
        write: (edge) async {
          writes.add(edge);
          if (writes.length == 1) await first.future;
        },
      ))));
      await tester.pumpAndSettle();
      await tester.tap(find.text('720P'));
      await tester.pump();
      await tester.tap(find.text('540P'));
      expect(writes, [720]);
      first.completeError(StateError('session closed'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(writes, [720],
          reason: 'a deferred menu tap must not replay after failure');
      expect(find.text('切换失败，请重新选择'), findsOneWidget);
      await tester.tap(find.text('1080P'));
      expect(writes, [720]);
      await tester.tap(find.text('720P'));
      await tester.pumpAndSettle();
      expect(writes, [720, 720]);
      expect(find.text('切换失败，请重新选择'), findsNothing);
    });
  }

  testWidgets('late callbacks after closing the panel are ignored',
      (tester) async {
    for (final pendingRead in [true, false]) {
      final operation = Completer<String>();
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Stage1StreamResolution(
        zh: true,
        touch: true,
        read: () => pendingRead ? operation.future : Future.value('0'),
        write: (edge) async {
          await operation.future;
        },
      ))));
      await tester.pumpAndSettle();
      if (!pendingRead) await tester.tap(find.text('720P'));
      await tester.pumpWidget(const SizedBox.shrink());
      operation.completeError(StateError('disconnected'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('scaled video paints to desktop bounds without moving the origin',
      (tester) async {
    await tester.runAsync(() async {
      final source = ui.PictureRecorder();
      Canvas(source).drawRect(
          const Rect.fromLTWH(0, 0, 8, 5), Paint()..color = Colors.red);
      final picture = source.endRecording();
      final frame = await picture.toImage(8, 5);
      final output = ui.PictureRecorder();
      ImagePainter(
              image: frame,
              x: 3,
              y: 4,
              scale: 2,
              desktopSize: const Size(16, 10))
          .paint(Canvas(output), const Size(50, 40));
      final result = output.endRecording();
      final image = await result.toImage(50, 40);
      final bytes = (await image.toByteData())!;
      int alpha(int x, int y) => bytes.getUint8(4 * (y * 50 + x) + 3);
      expect(alpha(5, 8), 0);
      expect(alpha(6, 8), 255);
      expect(alpha(37, 27), 255);
      expect(alpha(38, 28), 0);
      image.dispose();
      result.dispose();
      frame.dispose();
      picture.dispose();
    });
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'Android keeps the touch origin when zooming and switching frames',
      (tester) async {
    await tester.runAsync(() async {
      for (final w in [16, 8, 16]) {
        final source = ui.PictureRecorder();
        Canvas(source).drawColor(Colors.red, BlendMode.src);
        final picture = source.endRecording();
        final frame = await picture.toImage(w, w ~/ 2);
        for (final dx in [15, -3]) {
          final output = ui.PictureRecorder();
          ImagePainter(
                  image: frame,
                  desktopSize: const Size(16, 8),
                  x: dx / 4,
                  y: 2.5,
                  scale: 4)
              .paint(Canvas(output), const Size(90, 54));
          final result = output.endRecording();
          final image = await result.toImage(90, 54);
          final bytes = (await image.toByteData())!;
          int alpha(int x, int y) => bytes.getUint8(4 * (y * 90 + x) + 3);
          // Touch mapping subtracts the full canvas offset before dividing
          // by zoom. The image must occupy that exact same rectangle.
          final left = dx < 0 ? 0 : dx;
          expect(alpha(left, 9), 0, reason: 'top edge at zoom 4, width $w');
          expect(alpha(left, 10), 255);
          if (dx > 0) expect(alpha(dx - 1, 10), 0);
          expect(alpha(dx + 63, 41), 255);
          expect(alpha(dx + 64, 41), 0);
          expect(alpha(dx + 63, 42), 0);
          image.dispose();
          result.dispose();
        }
        frame.dispose();
        picture.dispose();
      }
    });
    expect(tester.takeException(), isNull);
  });
  test('Android accepts native, rotated and even-rounded frames only', () {
    for (final edge in [540, 720, 1080, 1440, 1600]) {
      final w = edge * 8 ~/ 5;
      expect(mobileFrameSize(2560, 1600, w * edge * 4), (w, edge));
      expect(mobileFrameSize(1600, 2560, w * edge * 4), (edge, w));
    }
    expect(mobileFrameSize(1366, 768, 1280 * 720 * 4), (1280, 720));
    expect(mobileFrameSize(2560, 1600, 1728 * 1080 * 4 - 1), isNull);
    expect(mobileFrameSize(0, 0, 0), isNull);
    expect(mobileFrameSize(640, 480, 960 * 720 * 4), isNull);
  });
  testWidgets('Touch selection wraps on a narrow phone and restores native',
      (tester) async {
    final writes = <int>[];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
      width: 240,
      child: Stage1StreamResolution(
          touch: true,
          zh: true,
          read: () async => '0',
          write: (edge) async {
            writes.add(edge);
          }),
    ))));
    await tester.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNWidgets(5));
    for (final name in ['1080P', '720P', '原始']) {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }
    expect(writes, [1080, 720, 0]);
    expect(tester.takeException(), isNull);
  });
  for (final dark in [false, true]) {
    testWidgets('Stream limit stays separate from desktop settings, dark=$dark',
        (tester) async {
      final writes = <int>[];
      await tester.pumpWidget(MaterialApp(
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          home: Scaffold(
              body: Center(
                  child: Stage1StreamResolution(
            zh: !dark,
            read: () async => '1080',
            write: (v) async {
              writes.add(v);
            },
          )))));
      await tester.pumpAndSettle();
      expect(writes, isEmpty);
      for (final label in [
        '1080P',
        '720P',
        '540P',
        '1440P',
        dark ? 'Native' : '原始'
      ]) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      expect(writes, [720, 540, 1440, 0]);
      expect(tester.takeException(), isNull);
    });
  }
}
