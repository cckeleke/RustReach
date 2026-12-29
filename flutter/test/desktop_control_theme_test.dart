import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart' show MyTheme, globalKey, showToast;
import 'package:flutter_hbb/common/widgets/peer_card.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_home_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final theme in [MyTheme.lightTheme, MyTheme.darkTheme]) {
    testWidgets(
        'desktop controls share the home palette in ${theme.brightness}',
        (tester) async {
      final accent = Stage1HomeStyle.accentFor(theme.brightness);
      const selected = {WidgetState.selected};
      const disabled = {WidgetState.disabled, WidgetState.selected};
      expect(theme.switchTheme.trackColor!.resolve(selected), accent);
      for (final fill in [
        theme.radioTheme.fillColor!,
        theme.checkboxTheme.fillColor!
      ]) {
        expect(fill.resolve(selected), accent);
        expect(fill.resolve(disabled), isNull);
      }
      expect(
          theme.inputDecorationTheme.focusedBorder!.borderSide.color, accent);
      expect(theme.popupMenuTheme.color, theme.dialogTheme.backgroundColor);
      expect(theme.dropdownMenuTheme.menuStyle, theme.menuTheme.style);
      for (final style in [
        theme.filledButtonTheme.style!,
        theme.elevatedButtonTheme.style!
      ]) {
        expect(style.backgroundColor!.resolve({}), accent);
        expect(style.shape!.resolve({}),
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)));
      }
      await tester.pumpWidget(MaterialApp(
        navigatorKey: globalKey,
        theme: theme,
        home: const Scaffold(body: SizedBox.shrink()),
      ));
      showToast('Copied');
      await tester.pump();
      expect(tester.widget<Text>(find.text('Copied')).style,
          theme.snackBarTheme.contentTextStyle);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      expect(find.text('Copied'), findsNothing);
      showStage1PeerRemovalConfirmation(
          globalKey.currentState!.overlay!.context,
          title: 'Remove 2 devices?',
          cancel: 'Cancel',
          remove: 'Remove',
          onRemove: () async => fail('unexpected removal'));
      await tester.pumpAndSettle();
      final dialog = Theme.of(tester.element(find.byType(AlertDialog)));
      expect(dialog.dialogTheme.shape, theme.dialogTheme.shape);
      expect(dialog.dialogTheme.titleTextStyle!.fontSize, 18);
      final button = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Remove'));
      expect(
          button.style!.backgroundColor!.resolve({}), theme.colorScheme.error);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });
  }
}
