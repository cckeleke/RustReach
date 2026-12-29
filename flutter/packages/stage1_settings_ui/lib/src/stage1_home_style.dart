import 'package:flutter/material.dart';

/// Visual tokens shared by the desktop and mobile branded surfaces.
class Stage1HomeStyle {
  static const radius = 16.0;
  static const interaction = Duration(milliseconds: 140);

  static const controlRadius = 8.0;
  static const iconSize = 18.0;
  static const curve = Curves.easeOutCubic;

  static Duration duration(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : interaction;

  static Color hover(BuildContext context) => accent(context).withOpacity(.08);
  static Color focus(BuildContext context) => accent(context).withOpacity(.15);
  static Color pressed(BuildContext context) => accent(context).withOpacity(.20);

  static Color line(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xff373e50)
          : const Color(0xffe2e6ef);

  static Color secondaryText(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xffbdc6d7)
          : const Color(0xff626d83);

  static EdgeInsets pageInsets(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final x = size.width <= 720
        ? 15.0
        : (size.width * .0265).clamp(21.0, 38.0).toDouble();
    return EdgeInsets.fromLTRB(
        x + 1, size.width <= 1100 || size.height <= 780 ? 20 : 26, x, 0);
  }

  static TextStyle? heading(BuildContext context, {bool compact = false}) =>
      Theme.of(context).textTheme.headlineSmall?.copyWith(
        fontSize: compact ? 22 : 26,
        height: 36 / 26,
        fontWeight: FontWeight.w700,
        letterSpacing: -.5,
        color: Theme.of(context).colorScheme.onSurface,
      );

  static TextStyle? sectionTitle(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium?.copyWith(
        fontSize: 17, fontWeight: FontWeight.w600,
        color: Theme.of(context).colorScheme.onSurface,
      );

  static BoxDecoration insetPanel(BuildContext context) => BoxDecoration(
        color: canvas(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: line(context)),
      );

  static Color accent(BuildContext context) =>
      accentFor(Theme.of(context).brightness);

  static Color accentFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xff9ea6ff)
          : const Color(0xff5359e9);

  static Color canvas(BuildContext context) =>
      canvasFor(Theme.of(context).brightness);

  static Color canvasFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF1B1E27)
          : const Color(0xFFFAFBFE);

  static Color surface(BuildContext context) =>
      surfaceFor(Theme.of(context).brightness);

  static Color surfaceFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF252932)
          : Colors.white;

  static BoxDecoration panel(BuildContext context) => BoxDecoration(
        color: surface(context),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
            color: Theme.of(context).dividerColor.withOpacity(0.12)),
      );

  static ButtonStyle primaryButton(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    return ElevatedButton.styleFrom(
      backgroundColor: accent(context),
      foregroundColor: theme.brightness == Brightness.dark
          ? const Color(0xff181c34)
          : Colors.white,
      disabledBackgroundColor: onSurface.withOpacity(.12),
      disabledForegroundColor: onSurface.withOpacity(.38),
      elevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      animationDuration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : interaction,
    );
  }
}
