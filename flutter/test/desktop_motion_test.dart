import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stage1_settings_ui/stage1_settings_ui.dart';

void main() {
  testWidgets('navigation fades once and retains the active field',
      (tester) async {
    Widget host(int page, {bool reduce = false}) => MaterialApp(
            home: Scaffold(
                body: MediaQuery(
          data: MediaQueryData(disableAnimations: reduce),
          child: Stage1Reveal(
              page: page, animateOnMount: false, child: const TextField()),
        )));
    double opacity() => tester
        .widget<FadeTransition>(find
            .descendant(
                of: find.byType(Stage1Reveal),
                matching: find.byType(FadeTransition))
            .first)
        .opacity
        .value;
    await tester.pumpWidget(host(1));
    expect(opacity(), 1);
    await tester.enterText(find.byType(TextField), 'sample');
    await tester.pumpWidget(host(2));
    expect(opacity(), lessThan(1));
    await tester.pump(const Duration(milliseconds: 70));
    final midway = opacity();
    expect(midway, inExclusiveRange(.72, 1));
    await tester.pumpWidget(host(2));
    expect(opacity(), midway);
    await tester.pump(Stage1HomeStyle.interaction);
    expect(opacity(), 1);
    expect(find.text('sample'), findsOneWidget);
    expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue);
    await tester.pumpWidget(host(3));
    await tester.pumpWidget(host(3, reduce: true));
    expect(opacity(), 1);
    await tester.pumpWidget(host(4, reduce: true));
    expect(opacity(), 1);
  });

  testWidgets('new overlays animate only when permitted', (tester) async {
    for (final reduce in [true, false]) {
      await tester.pumpWidget(MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: Stage1Reveal(key: ValueKey(reduce), child: const SizedBox()),
      ));
      final fade = tester.widget<FadeTransition>(find.byType(FadeTransition));
      expect(fade.opacity.value, reduce ? 1 : .72);
      await tester.pump(Stage1HomeStyle.interaction);
      expect(fade.opacity.value, 1);
    }
  });

  testWidgets('busy indicator stays square and respects reduced motion',
      (tester) async {
    for (final reduce in [false, true]) {
      await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: const Center(child: Stage1BusyIndicator()),
      )));
      expect(tester.getSize(find.byType(Stage1BusyIndicator)),
          const Size.square(22));
      expect(find.byType(CircularProgressIndicator),
          reduce ? findsNothing : findsOneWidget);
      expect(find.byIcon(Icons.hourglass_top_rounded),
          reduce ? findsOneWidget : findsNothing);
    }
    await tester.pumpAndSettle();
  });
}
