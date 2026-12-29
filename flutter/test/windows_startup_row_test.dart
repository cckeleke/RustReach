import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/desktop/widgets/windows_startup_row.dart';

void main() {
  for (final mode in [
    'portable',
    'missing',
    'manual',
    'automatic',
    'locked',
    'denied',
    'unknown',
    'unchanged'
  ]) {
    testWidgets('Windows startup $mode', (tester) async {
      final events = <String>[];
      bool automatic = mode == 'automatic';
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SizedBox(
        width: 300,
        child: WindowsStartupRow(
          installed: mode != 'portable',
          serviceName: 'Test',
          read: (name) {
            if (mode == 'unknown') throw 5;
            if (mode == 'missing') return null;
            return (automatic, mode != 'automatic');
          },
          chinese: true,
          enabled: mode != 'locked',
          openSetup: () async {
            events.add('setup');
          },
          write: (name, enable) async {
            events.add(enable ? 'auto' : 'demand');
            if (mode == 'denied') throw 5;
            if (mode != 'unchanged') automatic = enable;
          },
        ),
      ))));
      final button = find.byType(Switch);
      expect(find.text('开机启动'), findsOneWidget);
      expect(find.textContaining('固定密码'), findsNothing);
      if (mode == 'unknown') {
        expect(button, findsNothing);
        expect(find.textContaining('状态未知'), findsOneWidget);
        return;
      }
      expect(tester.widget<Switch>(button).onChanged == null, mode == 'locked');
      expect(tester.widget<Switch>(button).value, automatic);
      await tester.tap(button);
      await tester.pumpAndSettle();
      if (mode == 'locked') {
        expect(find.byType(AlertDialog), findsNothing);
        expect(events, isEmpty);
        return;
      }
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(events, isEmpty);
      expect(tester.widget<Switch>(button).value, automatic);
      await tester.tap(button);
      await tester.pumpAndSettle();
      final setup = mode == 'portable' || mode == 'missing';
      await tester.tap(find.text(setup
          ? '打开安装界面'
          : automatic
              ? '关闭'
              : '开启'));
      await tester.pumpAndSettle();
      expect(events, [
        setup
            ? 'setup'
            : mode == 'automatic'
                ? 'demand'
                : 'auto'
      ]);
      expect(tester.widget<Switch>(button).value, mode == 'manual');
      if (mode == 'denied' || mode == 'unchanged')
        expect(find.byType(SnackBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
