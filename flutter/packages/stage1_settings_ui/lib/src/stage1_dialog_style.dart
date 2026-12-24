import 'package:flutter/material.dart';

import 'stage1_home_style.dart';

/// Local scope: don't recolor the underlying workspace or native dialogs.
class Stage1DialogStyle extends StatelessWidget {
  const Stage1DialogStyle({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = Stage1HomeStyle.accent(context);
    final surface = Stage1HomeStyle.surface(context);
    final ink = dark ? const Color(0xfff2f4ff) : const Color(0xff191f35);
    final line = dark ? const Color(0xff454d61) : const Color(0xffd9dfeb);
    final radius = BorderRadius.circular(8);
    final shape = RoundedRectangleBorder(borderRadius: radius);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Stage1HomeStyle.interaction;
    final label =
        theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600);
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
            borderRadius: radius,
            borderSide: BorderSide(color: color, width: width));
    return Theme(
      data: theme.copyWith(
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
          floatingLabelStyle:
              theme.textTheme.bodyMedium?.copyWith(color: accent),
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
      ),
      child: child,
    );
  }
}
