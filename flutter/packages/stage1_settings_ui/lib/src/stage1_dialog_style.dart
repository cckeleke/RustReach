import 'package:flutter/material.dart';

import 'stage1_home_style.dart';

class Stage1DialogStyle extends StatelessWidget {
  const Stage1DialogStyle({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Theme(
        data: controls(
            Theme.of(context),
            MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : Stage1HomeStyle.interaction),
        child: child);
  }

  static ThemeData controls(ThemeData theme, Duration duration,
      {bool desktop = false}) {
    final dark = theme.brightness == Brightness.dark;
    final accent = Stage1HomeStyle.accentFor(theme.brightness);
    final surface = Stage1HomeStyle.surfaceFor(theme.brightness);
    final ink = dark ? const Color(0xfff2f4ff) : const Color(0xff191f35);
    final line = dark ? const Color(0xff454d61) : const Color(0xffd9dfeb);
    final radius = BorderRadius.circular(8);
    final shape = RoundedRectangleBorder(borderRadius: radius);
    final label =
        theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600);
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
            borderRadius: radius,
            borderSide: BorderSide(color: color, width: width));
    final base = theme.copyWith(
      dialogTheme: theme.dialogTheme.copyWith(
        elevation: 5,
        shadowColor: const Color(0x47202949),
        surfaceTintColor: Colors.transparent,
        backgroundColor: surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Stage1HomeStyle.radius),
            side: BorderSide(color: line)),
        titleTextStyle: theme.textTheme.titleLarge
            ?.copyWith(color: ink, fontSize: 18, fontWeight: FontWeight.w600),
        contentTextStyle: theme.textTheme.bodyMedium?.copyWith(color: ink),
      ),
      textSelectionTheme: theme.textSelectionTheme.copyWith(
          cursorColor: accent, selectionColor: accent.withOpacity(.24)),
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: surface,
        enabledBorder: border(line),
        focusedBorder: border(accent, 1.5),
        errorBorder: border(theme.colorScheme.error),
        focusedErrorBorder: border(theme.colorScheme.error, 1.5),
        floatingLabelStyle: theme.textTheme.bodyMedium?.copyWith(color: accent),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: dark ? const Color(0xff181c34) : Colors.white,
              minimumSize: const Size(78, 36),
              textStyle: label,
              visualDensity: VisualDensity.standard,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              elevation: 0,
              shape: shape,
              animationDuration: duration)),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
              foregroundColor: ink,
              minimumSize: const Size(78, 36),
              textStyle: label,
              visualDensity: VisualDensity.standard,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              side: BorderSide(color: line),
              shape: shape,
              animationDuration: duration)),
    );
    if (!desktop) return base;
    final onAccent = dark ? const Color(0xff181c34) : Colors.white;
    final menu = MenuStyle(
      backgroundColor: WidgetStatePropertyAll(surface),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      elevation: const WidgetStatePropertyAll(4),
      shape: WidgetStatePropertyAll(shape),
      side: WidgetStatePropertyAll(BorderSide(color: line)),
    );
    final selected = WidgetStateProperty.resolveWith<Color?>((states) =>
        !states.contains(WidgetState.disabled) &&
                states.contains(WidgetState.selected)
            ? accent
            : null);
    return base.copyWith(
      primaryColor: accent,
      textTheme: theme.textTheme.copyWith(
        labelLarge: theme.textTheme.labelLarge?.copyWith(
            fontSize: 14, fontWeight: FontWeight.w600, color: accent),
        bodySmall: theme.textTheme.bodySmall?.copyWith(
            color: dark ? const Color(0xffbdc6d7) : const Color(0xff626d83)),
      ),
      colorScheme: theme.colorScheme.copyWith(
        primary: accent,
        secondary: accent,
        onPrimary: onAccent,
        onSecondary: onAccent,
        surface: surface,
        onSurface: ink,
      ),
      hoverColor: accent.withOpacity(.08),
      focusColor: accent.withOpacity(.15),
      textButtonTheme: TextButtonThemeData(
          style: (theme.textButtonTheme.style ?? const ButtonStyle()).copyWith(
        shape: WidgetStatePropertyAll(shape),
        animationDuration: duration,
      )),
      filledButtonTheme:
          FilledButtonThemeData(style: base.elevatedButtonTheme.style),
      checkboxTheme: theme.checkboxTheme.copyWith(
        fillColor: selected,
        checkColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled) ? null : onAccent),
      ),
      radioTheme: theme.radioTheme.copyWith(fillColor: selected),
      switchTheme: theme.switchTheme.copyWith(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled) ? null : Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? null
                : states.contains(WidgetState.selected)
                    ? accent
                    : const Color(0xff8994a8)),
      ),
      progressIndicatorTheme: theme.progressIndicatorTheme.copyWith(
        color: accent,
        linearTrackColor: accent.withOpacity(.12),
        circularTrackColor: accent.withOpacity(.12),
      ),
      tooltipTheme: theme.tooltipTheme.copyWith(
        waitDuration: const Duration(milliseconds: 500),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: ink, borderRadius: radius),
        textStyle: theme.textTheme.bodySmall?.copyWith(color: surface, fontSize: 12),
      ),
      popupMenuTheme: theme.popupMenuTheme.copyWith(
        color: surface,
        elevation: 4,
        surfaceTintColor: Colors.transparent,
        shape: shape.copyWith(side: BorderSide(color: line)),
        textStyle: theme.textTheme.bodyMedium?.copyWith(color: ink),
      ),
      menuTheme: MenuThemeData(style: menu),
      dropdownMenuTheme: DropdownMenuThemeData(
          menuStyle: menu, inputDecorationTheme: base.inputDecorationTheme),
      menuBarTheme: MenuBarThemeData(
          style: menu.copyWith(elevation: const WidgetStatePropertyAll(0))),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: ink,
        contentTextStyle: theme.textTheme.bodyMedium?.copyWith(color: surface),
        actionTextColor: Stage1HomeStyle.accentFor(
            dark ? Brightness.light : Brightness.dark),
        shape: shape,
        elevation: 4,
      ),
    );
  }
}
