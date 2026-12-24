import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/direct_ip_firewall_button.dart';
import 'package:flutter_test/flutter_test.dart';

Widget view(String saved, Future<int> Function(int) authorize,
        {bool enabled = true, bool dark = false}) =>
    MaterialApp(
      theme: dark ? ThemeData.dark() : ThemeData.light(),
      home: Scaffold(
        body: SizedBox(
          width: 260,
          child: DirectIpFirewallButton(
            readSavedPort: () => saved,
            enabled: enabled,
            chinese: true,
            authorize: authorize,
          ),
        ),
      ),
    );

void main() {
  testWidgets('shows optional firewall help in a narrow dark settings section',
      (tester) async {
    await tester.pumpWidget(view('', (_) async {
      fail('A locked setting must not request authorization.');
    }, enabled: false, dark: true));
    expect(find.textContaining('仅在 Windows 防火墙阻止 IP 直连时需要'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('requires an explicit click and reports a saved default rule',
      (tester) async {
    final request = Completer<int>();
    final ports = <int>[];
    await tester.pumpWidget(view('', (port) {
      ports.add(port);
      return request.future;
    }));
    expect(ports, isEmpty);
    await tester.tap(find.text('一键授权局域网访问'));
    await tester.pump();
    expect(ports, [21118]);
    expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull);
    request.complete(0);
    await tester.pumpAndSettle();
    expect(find.text('已保存 TCP 21118 的防火墙规则，尚未测试连接。'), findsOneWidget);
  });

  testWidgets('uses the saved custom port, reports cancellation and retries',
      (tester) async {
    final ports = <int>[];
    await tester.pumpWidget(view('32118', (port) async {
      ports.add(port);
      return ports.length == 1 ? 1 : 2;
    }));
    await tester.tap(find.text('一键授权局域网访问'));
    await tester.pumpAndSettle();
    expect(find.text('已取消授权。'), findsOneWidget);
    await tester.tap(find.text('一键授权局域网访问'));
    await tester.pumpAndSettle();
    expect(ports, [32118, 32118]);
    expect(find.text('未能保存防火墙规则，请检查管理员权限或设备策略。'), findsOneWidget);
  });
}
