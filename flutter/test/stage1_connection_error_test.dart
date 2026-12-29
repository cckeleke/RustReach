import 'package:flutter/foundation.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_connection_error.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';

class _Binding extends Fake implements RustdeskImpl {
  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;
}

void main() {
  test('failure guidance distinguishes ID lookup and refused direct access', () {
    expect(connectionFailureHint('Failed to connect: the target device is offline or does not exist: Please try later'), contains('设备 ID'));
    expect(connectionFailureHint('Failed to connect to 10.1.2.7:21118: os error 10061'), contains('拒绝'));
    expect(connectionFailureHint('Failed to connect to 10.1.2.7:21118: timed out'), contains('核对'));
    final timeout = connectionFailureHint('Failed to connect to 10.1.2.7:21118: deadline has elapsed: Please try later');
    expect(timeout, contains('10.1.2.7:21118'));
    expect(timeout, contains('超时'));
    expect(timeout, contains('被控电脑'));
    expect(connectionFailureHint('Failed to connect to 203.0.113.8:21118: timed out'), isNot(contains('局域网')));
    expect(connectionFailureHint('Wrong Password'), isEmpty);
  });
  setUp(() => platformFFI.setBindingForTesting(_Binding()));

  Widget host({required ThemeData theme, required String title, required String message}) =>
      MaterialApp(theme: theme, home: Scaffold(body: Center(child: Stage1ConnectionErrorContent(title: title, message: Text(message)))));

  testWidgets('renders translated title and long message in light and dark themes', (tester) async {
    const title = 'Connection Error';
    final message = 'A long connection failure message with retry details. ' * 8;
    for (final theme in [ThemeData.light(), ThemeData.dark()]) {
      await tester.pumpWidget(host(theme: theme, title: title, message: message));
      expect(find.text(title), findsOneWidget);
      expect(find.textContaining('A long connection failure message'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    }
  });

  testWidgets('constrains narrow viewport and reconnect buttons invoke callbacks', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var retryCount = 0;
    var cancelCount = 0;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(1.5),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: CustomAlertDialog(
          title: null,
          content: const Stage1ConnectionErrorContent(
            title: 'Connection Error',
            message: Text('Retry or cancel this connection.'),
          ),
          actions: [
            dialogButton('Cancel', onPressed: () => cancelCount++, isOutline: true),
            dialogButton('Reconnect', onPressed: () => retryCount++),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(MediaQuery.textScalerOf(tester.element(find.byType(AlertDialog)))
        .scale(10), 15);
    expect(find.text('Connection Error'), findsOneWidget);
    final reconnect = find.text('Reconnect').hitTestable();
    final cancel = find.text('Cancel').hitTestable();
    expect(reconnect, findsOneWidget);
    expect(cancel, findsOneWidget);
    await tester.tap(reconnect);
    await tester.tap(cancel);
    await tester.pump();
    expect(retryCount, 1);
    expect(cancelCount, 1);
    expect(tester.takeException(), isNull);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));
}
