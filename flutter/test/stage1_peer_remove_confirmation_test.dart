import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common/widgets/peer_card.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('cancel and Escape preserve devices; Delete submits once',
      (tester) async {
    var removals = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showStage1PeerRemovalConfirmation(
          context,
          title: 'Delete (2)?',
          cancel: 'Cancel',
          remove: 'Delete',
          onRemove: () async { removals++; },
        ),
        child: const Text('Manage devices'),
      ),
    ))));
    Future<void> open() async {
      await tester.tap(find.text('Manage devices'));
      await tester.pumpAndSettle();
      expect(find.text('Delete (2)?'), findsOneWidget);
    }

    await open();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(removals, 0);
    await open();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(removals, 0);
    await open();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(removals, 1);
  });
}
