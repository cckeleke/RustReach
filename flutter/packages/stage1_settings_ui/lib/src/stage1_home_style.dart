import 'package:flutter/material.dart';

/// Visual tokens scoped to the Windows home page, not the shared app theme.
class Stage1HomeStyle {
  static const radius = 16.0;
  static const interaction = Duration(milliseconds: 140);

  static Color accent(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xff9ea6ff)
          : const Color(0xff5359e9);

  static Color canvas(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF1B1E27)
          : const Color(0xFFFAFBFE);

  static Color surface(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF252932)
          : Colors.white;

  static BoxDecoration panel(BuildContext context) => BoxDecoration(
        color: surface(context),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
            color: Theme.of(context).dividerColor.withOpacity(0.12)),
      );

  static ButtonStyle primaryButton(BuildContext context) =>
      ElevatedButton.styleFrom(
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        animationDuration: MediaQuery.of(context).disableAnimations
            ? Duration.zero
            : interaction,
      );
}
