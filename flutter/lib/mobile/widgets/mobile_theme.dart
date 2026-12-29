import 'package:flutter/material.dart';
import 'package:stage1_settings_ui/stage1_window_ui.dart';

ThemeData mobileTheme(ThemeData base) {
  final brightness = base.brightness;
  final accent = Stage1HomeStyle.accentFor(brightness);
  final canvas = Stage1HomeStyle.canvasFor(brightness);
  final surface = Stage1HomeStyle.surfaceFor(brightness);
  final selected = Color.alphaBlend(accent.withOpacity(.14), surface);
  final colors =
      ColorScheme.fromSeed(seedColor: accent, brightness: brightness).copyWith(
    primary: accent,
    secondary: accent,
    surface: surface,
    onPrimary:
        brightness == Brightness.dark ? const Color(0xff181c34) : Colors.white,
    secondaryContainer: selected,
    onSecondaryContainer: accent,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  final panel = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Stage1HomeStyle.radius));
  return base.copyWith(
    colorScheme: colors,
    primaryColor: accent,
    scaffoldBackgroundColor: canvas,
    canvasColor: surface,
    cardColor: surface,
    focusColor: selected,
    appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: canvas,
        foregroundColor: colors.onSurface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: IconThemeData(color: colors.onSurface),
        actionsIconTheme: IconThemeData(color: accent),
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
            color: colors.onSurface,
            fontSize: 19,
            fontWeight: FontWeight.w600)),
    dialogTheme:
        base.dialogTheme.copyWith(shape: panel, backgroundColor: surface),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
        backgroundColor: surface,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)))),
    popupMenuTheme: base.popupMenuTheme.copyWith(color: surface, shape: shape),
    listTileTheme: base.listTileTheme.copyWith(
        shape: shape, selectedColor: accent, selectedTileColor: selected),
    textSelectionTheme: TextSelectionThemeData(
        cursorColor: accent,
        selectionColor: accent.withOpacity(.25),
        selectionHandleColor: accent),
    elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
            foregroundColor: colors.onPrimary,
            backgroundColor: accent,
            elevation: 0,
            shape: shape,
            minimumSize: const Size(48, 48))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            foregroundColor: accent,
            shape: shape,
            minimumSize: const Size(48, 48))),
    textButtonTheme: TextButtonThemeData(
        style: base.textButtonTheme.style?.copyWith(
            minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
            foregroundColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.disabled) ? null : accent))),
    progressIndicatorTheme:
        ProgressIndicatorThemeData(color: accent, linearTrackColor: selected),
    switchTheme: base.switchTheme.copyWith(
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) &&
                    !states.contains(WidgetState.disabled)
                ? accent
                : null),
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) &&
                    !states.contains(WidgetState.disabled)
                ? colors.onPrimary
                : null)),
  );
}
