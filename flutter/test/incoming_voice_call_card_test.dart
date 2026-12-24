import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/widgets/overlay.dart';
import 'package:flutter_hbb/desktop/widgets/incoming_voice_call_card.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _Binding extends Fake implements RustdeskImpl {
  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;
}

void main() {
  setUp(() => platformFFI.setBindingForTesting(_Binding()));

  testWidgets('Windows chat header drags from its empty area', (tester) async {
    var horizontalTravel = 0.0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        appBar: CustomAppBar(
          opaqueDragArea: true,
          onPanUpdate: (details) => horizontalTravel += details.delta.dx,
          appBar: const SizedBox.expand(),
        ),
      ),
    ));
    await tester.drag(find.byType(CustomAppBar), const Offset(80, 0));
    expect(horizontalTravel, greaterThan(0));
  });

  testWidgets('call card preserves typing focus and reports the shown client',
      (tester) async {
    final first = Client(1, true, false, false, 'First', '100', true, true, true)
      ..incomingVoiceCall = true;
    final second = Client(2, true, false, false, 'Second', '200', true, true, true)
      ..incomingVoiceCall = true;
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final responses = <String>[];
    Client? caller;
    late StateSetter refresh;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(builder: (context, setState) {
          refresh = setState;
          final shown = caller;
          return Stack(fit: StackFit.expand, children: [
            TextField(focusNode: focus),
            if (shown != null && shown.hasPendingVoiceCall)
              Positioned(
                top: 50,
                right: 8,
                child: IncomingVoiceCallCard(
                  key: ValueKey(shown.id),
                  client: shown,
                  keyboardEnabled: true,
                  onAccept: () => responses.add('accept:${shown.id}'),
                  onDismiss: () => responses.add('dismiss:${shown.id}'),
                ),
              ),
          ]);
        }),
      ),
    ));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focus.hasPrimaryFocus, isTrue);
    refresh(() => caller = first);
    await tester.pump();
    expect(focus.hasPrimaryFocus, isTrue);
    expect(find.text('First'), findsOneWidget);
    await tester.tap(find.text('Accept'));
    refresh(() {
      first.incomingVoiceCall = false;
      first.inVoiceCall = true;
      caller = second;
    });
    await tester.pump();
    expect(find.text('First'), findsNothing);
    await tester.tap(find.text('Dismiss'));
    refresh(() => second.incomingVoiceCall = false);
    await tester.pump();
    expect(find.byType(IncomingVoiceCallCard), findsNothing);
    expect(responses, ['accept:1', 'dismiss:2']);
    expect(tester.takeException(), isNull);
  });
}
