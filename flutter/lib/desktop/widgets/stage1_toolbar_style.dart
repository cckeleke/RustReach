import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'stage1_home_style.dart';
import 'stage1_session_ui.dart' show Stage1SessionToolbar;

enum Stage1ToolbarGlyph {
  quality('M3 6h5m4 0h9M3 12h10m4 0h4M3 18h3m4 0h11M8 4v4h4V4zM13 10v4h4v-4zM6 16v4h4v-4z'),
  screen('M5 4h14q2 0 2 2v10H3V6q0-2 2-2ZM12 16v4m-5 0h10'),
  folder('M2 7V5q0-1 2-1h6l2 3h8q2 0 2 2v9q0 2-2 2H4q-2 0-2-2V7h10'),
  clip('M8 5H5v16h14V5h-3M9 3h6v4H9zM9 12h6m-6 4h5'),
  key('M2 5h20v14H2zM6 9h.2m3.8 0h.2m4 0h.2m3.8 0h.2M6 12h.2m3.8 0h.2m4 0h.2m3.8 0h.2M9 15h6'),
  speaker('M3 9h4l5-5v16l-5-5H3zM16 8q4 4 0 8m3-11q7 7 0 14'),
  speakerMuted('M3 9h4l5-5v16l-5-5H3zM16 9l6 6m0-6-6 6'),
  graph('M2 13h5l3-9 4 16 3-7h5'),
  more('M5 12h.2m6.7 0h.2m6.7 0h.2'),
  expand('M3 9V3h6m6 0h6v6M3 15v6h6m6 0h6v-6'),
  down('m6 9 6 6 6-6'),
  leaveSession('M11 4H4v16h7M8 12h12m-4-4 4 4-4 4');

  const Stage1ToolbarGlyph(this.path);
  final String path;

  Widget icon(BuildContext context) => SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="black" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="$path"/></svg>',
    width: 18, height: 18, colorFilter: ColorFilter.mode(IconTheme.of(context).color!, BlendMode.srcIn),
  );
}

/// Local to the expanded bar and its cascading native menus.
class Stage1ToolbarStyle {
  static const radius = BorderRadius.all(Radius.circular(11));
  static const _shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(7)),
  );

  static Color line(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xff373e50)
          : const Color(0xffe2e6ef);

  static ThemeData theme(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = Stage1HomeStyle.accent(context);
    return theme.copyWith(
      menuBarTheme: const MenuBarThemeData(
          style: MenuStyle(
        padding: MaterialStatePropertyAll(EdgeInsets.zero),
        backgroundColor: MaterialStatePropertyAll(Colors.transparent),
        surfaceTintColor: MaterialStatePropertyAll(Colors.transparent),
        elevation: MaterialStatePropertyAll(0),
      )),
      menuTheme: MenuThemeData(
          style: MenuStyle(
        backgroundColor:
            MaterialStatePropertyAll(Stage1HomeStyle.surface(context)),
        surfaceTintColor: const MaterialStatePropertyAll(Colors.transparent),
        elevation: const MaterialStatePropertyAll(6),
        shadowColor: const MaterialStatePropertyAll(Color(0x55202949)),
        side: MaterialStatePropertyAll(BorderSide(color: line(context))),
        shape: const MaterialStatePropertyAll(RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
        )),
        visualDensity: VisualDensity.standard,
        padding: const MaterialStatePropertyAll(EdgeInsets.all(6)),
      )),
      menuButtonTheme: MenuButtonThemeData(
          style: ButtonStyle(
        minimumSize: const MaterialStatePropertyAll(Size(64, 34)),
        padding: const MaterialStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 10)),
        textStyle: MaterialStatePropertyAll(theme.textTheme.bodyMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.normal)),
        foregroundColor: MaterialStateProperty.resolveWith(
            (states) => states.contains(MaterialState.disabled)
                ? theme.disabledColor
                : dark
                    ? const Color(0xfff2f4ff)
                    : const Color(0xff191f35)),
        overlayColor: MaterialStateProperty.resolveWith((states) =>
            states.contains(MaterialState.focused) ||
                    states.contains(MaterialState.pressed)
                ? accent.withOpacity(.15)
                : dark
                    ? const Color(0x18a5b4ef)
                    : const Color(0x178395c1)),
        shape: const MaterialStatePropertyAll(_shape),
      )),
      dividerTheme:
          DividerThemeData(space: 10, thickness: 1, color: line(context)),
    );
  }

  static ButtonStyle button(
    BuildContext context, {
    bool active = false,
    bool danger = false,
    bool monitor = false,
  }) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = Stage1HomeStyle.accent(context);
    final muted = dark ? const Color(0xffbdc6d7) : const Color(0xff626d83);
    final red = dark ? const Color(0xffff8793) : const Color(0xffdf4051);
    final wash = dark ? const Color(0xff333955) : const Color(0xffe6eaff);
    final foreground = MaterialStateProperty.resolveWith<Color>((states) {
      if (states.contains(MaterialState.disabled)) return theme.disabledColor;
      if (danger) return red;
      return active ||
              states.contains(MaterialState.hovered) ||
              states.contains(MaterialState.focused)
          ? accent
          : muted;
    });
    return ButtonStyle(
      minimumSize: const MaterialStatePropertyAll(Size.zero),
      padding: const MaterialStatePropertyAll(EdgeInsets.zero),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      splashFactory: NoSplash.splashFactory,
      foregroundColor: foreground,
      iconColor: foreground,
      backgroundColor: MaterialStateProperty.resolveWith((states) {
        if (states.contains(MaterialState.disabled)) return Colors.transparent;
        final highlight = states.contains(MaterialState.hovered) ||
            states.contains(MaterialState.focused);
        // Monitor diagrams contain white screens and embedded display numbers.
        if (monitor) {
          return active ? const Color(0xff5359e9) : const Color(0xff626d83);
        }
        if (danger) return red.withOpacity(highlight ? .19 : .09);
        if (active) return wash;
        if (highlight) return accent.withOpacity(.10);
        return Colors.transparent;
      }),
      overlayColor: MaterialStateProperty.resolveWith((states) =>
          states.contains(MaterialState.pressed)
              ? (danger ? red : accent).withOpacity(.18)
              : Colors.transparent),
      side: MaterialStateProperty.resolveWith((states) =>
          states.contains(MaterialState.focused)
              ? BorderSide(color: accent.withOpacity(.60))
              : BorderSide.none),
      shape: const MaterialStatePropertyAll(_shape),
      animationDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : Stage1HomeStyle.interaction,
    );
  }
}

/// Keep MenuBar's focus, hover traversal and dismissal, including the existing
/// inline (non-root) monitor buttons. Only the presentation changes.
class Stage1ToolbarButton extends StatefulWidget {
  const Stage1ToolbarButton({
    super.key,
    required this.tooltip,
    this.glyph,
    this.label,
    this.panelTitle,
    this.quarterTurns = 0,
    this.asset,
    this.monitor,
    this.width,
    this.onPressed,
    this.onHover,
    this.menuChildren,
    this.menuStyle,
    this.topLevel = true,
    this.active = false,
    this.danger = false,
    this.margin,
  }) : assert(asset != null || monitor != null || glyph != null);

  final Stage1ToolbarGlyph? glyph;
  final String? label;
  final String? panelTitle;
  final int quarterTurns;

  final String tooltip;
  final String? asset;
  final Widget? monitor;
  final double? width;
  final VoidCallback? onPressed;
  final ValueChanged<bool>? onHover;
  final List<Widget>? menuChildren;
  final MenuStyle? menuStyle;
  final bool topLevel;
  final bool active;
  final bool danger;
  final EdgeInsets? margin;

  @override
  State<Stage1ToolbarButton> createState() => _Stage1ToolbarButtonState();
}

class _Stage1ToolbarButtonState extends State<Stage1ToolbarButton> {
  bool _open = false;
  final _tooltipKey = GlobalKey<TooltipState>();
  bool _showingFocusTooltip = false;

  void _setOpen(bool open) {
    // MenuAnchor may close during layout after resizing or scrolling.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _open = open);
      });
    } else {
      setState(() => _open = open);
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = Stage1ToolbarStyle.button(
      context,
      active: widget.active || _open,
      danger: widget.danger,
      monitor: widget.monitor != null,
    );
    final label = widget.label;
    final width = label != null ? null : widget.width ?? 34.0;
    final glyph = widget.glyph;
    final content = glyph != null
        ? Padding(
            padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RotatedBox(
                  quarterTurns: widget.quarterTurns,
                  child: Builder(builder: glyph.icon),
                ),
                if (label != null) ...[
                  const SizedBox(width: 6),
                  Text(label, maxLines: 1),
                ],
              ],
            ),
          )
        : widget.monitor ??
            Builder(
              builder: (context) => SvgPicture.asset(
                widget.asset!,
                colorFilter: ColorFilter.mode(
                    IconTheme.of(context).color!, BlendMode.srcIn),
                width: 32,
                height: 32,
              ),
            );
    // MenuItemButton and SubmenuButton reserve a start-aligned label slot.
    // Give it the full button width so icon-only controls stay centered.
    final icon = label == null
        ? SizedBox(width: width, height: 32, child: Center(child: content))
        : content;
    final button = Padding(
      padding: widget.margin ?? const EdgeInsets.all(1.5),
      child: Tooltip(
          key: _tooltipKey,
          message: widget.tooltip,
          child: SizedBox(
            width: width,
            height: 32,
            child: widget.menuChildren == null
                ? MenuItemButton(
                    style: style,
                    onPressed: widget.onPressed,
                    child: icon,
                  )
                : SubmenuButton(
                    menuStyle: widget.menuStyle ?? (widget.panelTitle == null ? null : const MenuStyle(minimumSize: MaterialStatePropertyAll(Size(300, 0)),padding: MaterialStatePropertyAll(EdgeInsets.all(12)))),
                    style: style,
                    onHover: widget.onHover,
                    onOpen: () => _setOpen(true),
                    onClose: () => _setOpen(false),
                    menuChildren: [
                      if (widget.panelTitle != null)
                        Row(children: [
                          const SizedBox(width: 10),
                          Expanded(child: Text(widget.panelTitle!, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
                          SizedBox.square(
                            dimension: 32,
                            child: MenuItemButton(
                              style: Stage1ToolbarStyle.button(context),
                              onPressed: () {},
                              child: const Center(child: Icon(Icons.close, size: 17)),
                            ),
                          ),
                        ]),
                      ...widget.menuChildren!,
                    ],
                    child: icon,
                  ),
          )),
    );
    if (widget.glyph == Stage1ToolbarGlyph.leaveSession) {
      return Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onFocusChange: (focused) {
          if (focused) {
            _showingFocusTooltip =
                _tooltipKey.currentState?.ensureTooltipVisible() ?? false;
          } else if (_showingFocusTooltip) {
            _showingFocusTooltip = false;
            Tooltip.dismissAllToolTips();
          }
        },
        child: button,
      );
    }
    // Top-level submenus need a MenuBar to avoid opening on hover alone.
    if (widget.menuChildren == null && Stage1SessionToolbar.contains(context)) {
      return button;
    }
    return widget.topLevel ? MenuBar(children: [button]) : button;
  }
}
