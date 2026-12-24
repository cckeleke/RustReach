import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_file_delete_dialog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('long path is selectable and apply-to-all reports changes', (tester) async {
    var applyToAll = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Stage1FileDeleteContent(
      path: 'C:/文件夹/多层/长路径/' + '删除项目名称-' * 25,
      warningText: '不可逆操作！',
      applyToAllText: '对所有冲突执行此操作',
      applyToAll: false,
      onApplyToAll: (value) => applyToAll = value,
      showApplyToAll: true,
    ))));
    expect(find.textContaining('C:/文件夹/多层/长路径/'), findsOneWidget);
    expect(find.text('不可逆操作！'), findsOneWidget);
    expect(find.text('对所有冲突执行此操作'), findsOneWidget);
    await tester.tap(find.byType(CheckboxListTile));
    expect(applyToAll, isTrue);
  });

  testWidgets('single file confirmation omits batch checkbox', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Stage1FileDeleteContent(
      path: '/folder/item.txt',
      warningText: '不可逆操作！',
      applyToAllText: '对所有冲突执行此操作',
      applyToAll: false,
      onApplyToAll: _ignore,
      showApplyToAll: false,
    ))));
    expect(find.byType(CheckboxListTile), findsNothing);
  });
}

void _ignore(bool _) {}
