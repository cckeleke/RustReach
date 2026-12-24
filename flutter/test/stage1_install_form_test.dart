import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_install_form.dart';
import 'package:flutter_test/flutter_test.dart';

Widget form(List<String> calls, {bool busy = false}) => MaterialApp(
      home: Scaffold(
        body: Stage1InstallForm(
          translate: (key) => key,
          path: r'C:\Example',
          warning: const Text('Directory warning'),
          options: const [Text('Create desktop icon')],
          busy: busy,
          onChoosePath: busy ? null : () => calls.add('path'),
          onLicense: () => calls.add('license'),
          onInstall: busy ? null : () => calls.add('install'),
          onCancel: busy ? null : () => calls.add('cancel'),
          onPortable: busy ? null : () => calls.add('portable'),
        ),
      ),
    );

void main() {
  const actions = {
    'Change Path': 'path',
    'End-user license agreement': 'license',
    'Accept and Install': 'install',
    'Run without install': 'portable',
    'Cancel': 'cancel',
  };

  testWidgets('path, license and actions are available on one page',
      (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(form(calls));
    expect(find.text(r'C:\Example'), findsOneWidget);
    expect(find.text('Directory warning'), findsOneWidget);
    expect(find.text('Create desktop icon'), findsOneWidget);
    for (final label in actions.keys) {
      final target = find.text(label).hitTestable();
      expect(target, findsOneWidget);
      await tester.tap(target);
    }
    expect(calls, actions.values.toList());
  });

  testWidgets('busy actions stay visible without triggering callbacks',
      (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(form(calls, busy: true));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    for (final label
        in actions.keys.where((key) => key != 'End-user license agreement')) {
      final button = find.ancestor(
        of: find.text(label),
        matching:
            find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
      );
      expect(tester.widget<ButtonStyleButton>(button).onPressed, isNull);
    }
    expect(calls, isEmpty);
  });
}
