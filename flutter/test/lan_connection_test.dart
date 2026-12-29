import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/common/widgets/lan_connection.dart';

void main() {
  test('LAN reversal sends once without a preliminary approval dialog', () async {
    final gate = LanSwitchGate();
    var sent = 0;
    Future<void> send() async { sent++; }
    await gate.request(1, () async => false, send);
    expect(sent, 0);
    await Future.wait([gate.request(1, () async => true, send),
      gate.request(1, () async => true, send)]);
    expect(sent, 1);
    await gate.request(1, () async => true, send);
    expect(sent, 2);
  });
  test('LAN switch only applies to one private IPv4 endpoint', () {
    for (final id in ['10.0.0.2', '192.168.1.2:21118', '172.16.1.2:6000', '169.254.5.2']) {
      expect(isLanSwitchTarget(id), isTrue);
    }
    for (final id in ['123456', '10.0.0.1,10.0.0.2', '203.0.113.1',
        '10.0.0.1:0', '10.0.0.1:65536', 'localhost:21118', '10.1.2.3:1:2']) {
      expect(isLanSwitchTarget(id), isFalse);
    }
  });
  test('LAN switch requires default listening port and explicit enablement', () {
    expect(lanSwitchReceiverReady('Y', ''), isTrue);
    expect(lanSwitchReceiverReady('Y', '21118'), isTrue);
    expect(lanSwitchReceiverReady('N', '21118'), isFalse);
    expect(lanSwitchReceiverReady('Y', '30000'), isFalse);
  });
  test('one click only for the exact single address already shown', () {
    const ip = '192.168.1.7';
    expect(matchesShownLanAddress(ip, [ip]), isTrue);
    expect(matchesShownLanAddress(null, [ip]), isFalse);
    expect(matchesShownLanAddress(ip, []), isFalse);
    expect(matchesShownLanAddress(ip, ['192.168.1.8']), isFalse);
    expect(matchesShownLanAddress(ip, [ip, '192.168.1.8']), isFalse);
  });
  test('Windows touch punctuation only changes valid IPv4 endpoints', () {
    expect(normalizeLanInput('10。1．2。7：21118'), '10.1.2.7:21118');
    expect(normalizeLanInput('pc。office'), 'pc。office');
    expect(normalizeLanInput('10。1。2。999'), '10。1。2。999');
    expect(normalizeLanInput('123456'), '123456');
  });

  testWidgets('missing addresses refresh in place without choosing ID',
      (tester) async {
    String? chosen;
    var ip = '10.1.2.7';
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      chosen = await chooseLanTarget(context,
                          id: '123456',
                          host: 'pc',
                          zh: true,
                          addresses: const [],
                          refresh: () async => [ip]);
                    },
                    child: const Text('Open'))))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('直连  10.1.2.7'), findsOneWidget);
    ip = '10.1.2.8';
    await tester.tap(find.byTooltip('刷新地址'));
    await tester.pumpAndSettle();
    expect(find.text('直连  10.1.2.7'), findsNothing);
    expect(chosen, isNull);
    await tester.tap(find.text('直连  10.1.2.8'));
    await tester.pumpAndSettle();
    expect(chosen, ip);
  });
  test('cached, invalid and unrelated addresses are never offered', () {
    const data =
        '[{"id":"123456","hostname":"pc","lan_ipv4":"10.1.2.7,10.1.2.7,127.0.0.1,1.2.3.4,10.1.2.9:21118,10.0.0.256"}]';
    expect(lanTargets(data, '123456', 'pc'), ['10.1.2.7']);
    expect(lanTargets(data, '123456', 'other'), isEmpty);
    expect(lanTargets(data, '654321', 'pc'), isEmpty);
    expect(lanTargets('[{"id":"123456","hostname":"pc"}]', '123456', 'pc'),
        isEmpty);
  });

  testWidgets('LAN choice requires a visible address or explicit ID',
      (tester) async {
    String? selected;
    var addresses = ['10.1.2.7'];
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      selected = await chooseLanTarget(context,
                          id: '123456',
                          host: 'pc',
                          zh: true,
                          addresses: addresses);
                    },
                    child: const Text('open'))))));
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('open');
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('端到端加密'), findsOneWidget);
    await tap('取消');
    expect(selected, isNull);
    await tap('open');
    await tap('直连  10.1.2.7');
    expect(selected, '10.1.2.7');
    addresses = [];
    await tap('open');
    expect(find.textContaining('10.1.2.7'), findsNothing);
    await tap('使用设备 ID');
    expect(selected, '123456');
  });
}
