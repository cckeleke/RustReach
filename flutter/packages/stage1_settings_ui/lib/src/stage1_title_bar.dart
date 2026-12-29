import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'stage1_home_style.dart';

class Stage1TitleBar extends StatelessWidget {
  const Stage1TitleBar({
    super.key,
    required this.translate,
    required this.windowResizeEdgeSize,
    required this.maximized,
    required this.onDrag,
    required this.onMaximize,
    required this.onMinimize,
    required this.onClose,
    required this.onTheme,
    this.brandName = 'RustDesk',
  });

  final String Function(String) translate;
  final double windowResizeEdgeSize;
  final bool maximized;
  final VoidCallback onDrag;
  final VoidCallback onMaximize;
  final VoidCallback onMinimize;
  final VoidCallback onClose;
  final VoidCallback? onTheme;
  final String brandName;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xfff2f4ff) : const Color(0xff191f35);
    final double edge = maximized ? 0.0 : windowResizeEdgeSize;
    return Material(
      color: dark ? const Color(0xff202430) : const Color(0xffebf1fc),
      child: SizedBox(
        height: 49,
        child: LayoutBuilder(builder: (context, box) {
          final compact = box.maxWidth <= 720;
          final gap = box.maxWidth <= 960 ? 6.0 : 11.0;
          final width = compact
              ? 28.0
              : box.maxWidth <= 850
                  ? 34.0
                  : 43.0;
          return Row(textDirection: TextDirection.ltr, children: [
            Expanded(
              // Leave the outer frame to DragToResizeArea, not the drag gesture.
              child: Padding(
                padding: EdgeInsets.only(left: edge, top: edge, bottom: edge),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (_) => onDrag(),
                  onDoubleTap: onMaximize,
                  child: Row(textDirection: TextDirection.ltr, children: [
                    SizedBox(width: (compact ? 10.0 : 19.0) - edge),
                    Stage1BrandMark(
                      size: 26,
                      semanticsLabel: compact ? brandName : null,
                    ),
                    if (!compact) ...[
                      SizedBox(width: gap),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(brandName,
                              maxLines: 1,
                              style: TextStyle(
                                  color: ink,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -.3)),
                        ),
                      ),
                    ],
                  ]),
                ),
              ),
            ),
            if (onTheme != null) ...[
              _CaptionButton(
                label: translate('Theme'),
                width: 34,
                size: 18,
                color: Stage1HomeStyle.secondaryText(context),
                path: dark
                    ? 'M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5M17 12a5 5 0 1 1-10 0 5 5 0 1 1 10 0'
                    : 'M20.9 14A9 9 0 0 1 10 3a9.2 9.2 0 1 0 10.9 11Z',
                onPressed: onTheme!,
              ),
              if (box.maxWidth > 960)
                Container(
                  margin: EdgeInsets.only(left: gap),
                  height: 16,
                  width: 1,
                  color:
                      dark ? const Color(0xff373e50) : const Color(0xffe2e6ef),
                ),
              SizedBox(width: gap),
            ],
            _CaptionButton(
              label: translate('Minimize'),
              width: width,
              color: ink,
              path: 'M4 12h16',
              onPressed: onMinimize,
            ),
            _CaptionButton(
              label: translate(maximized ? 'Restore' : 'Maximize'),
              width: width,
              color: ink,
              path:
                  maximized ? 'M5 8h11v11H5zM8 8V5h11v11h-3' : 'M5 5h14v14H5z',
              onPressed: onMaximize,
            ),
            _CaptionButton(
              label: translate('Close'),
              width: width,
              color: ink,
              path: 'm5 5 14 14M19 5 5 19',
              close: true,
              onPressed: onClose,
            ),
            const SizedBox(width: 5),
          ]);
        }),
      ),
    );
  }
}

class _CaptionButton extends StatelessWidget {
  const _CaptionButton({
    required this.label,
    required this.width,
    required this.color,
    required this.path,
    required this.onPressed,
    this.size = 15,
    this.close = false,
  });

  final String label;
  final double width;
  final Color color;
  final String path;
  final VoidCallback onPressed;
  final double size;
  final bool close;

  @override
  Widget build(BuildContext context) {
    final hover = Stage1HomeStyle.hover(context);
    final focus = Stage1HomeStyle.focus(context);
    final pressed = Stage1HomeStyle.pressed(context);
    bool active(Set<WidgetState> states) =>
        states.contains(WidgetState.hovered) ||
        states.contains(WidgetState.focused) ||
        states.contains(WidgetState.pressed);
    return Tooltip(
      message: label,
      child: SizedBox(
        width: width,
        height: 32,
        child: TextButton(
          onPressed: onPressed,
          style: ButtonStyle(
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            animationDuration: Stage1HomeStyle.duration(context),
            shape: const WidgetStatePropertyAll(RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(Stage1HomeStyle.controlRadius)))),
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            padding: WidgetStateProperty.resolveWith((states) =>
                EdgeInsets.only(
                    top: states.contains(WidgetState.pressed) ? 2 : 0)),
            backgroundColor:
                WidgetStateProperty.resolveWith((states) => !active(states)
                    ? Colors.transparent
                    : close
                        ? const Color(0xffd73647)
                        : states.contains(WidgetState.pressed)
                            ? pressed
                            : states.contains(WidgetState.focused) ? focus : hover),
            foregroundColor: WidgetStateProperty.resolveWith(
                (states) => close && active(states) ? Colors.white : color),
          ),
          child: Builder(
              builder: (context) => SvgPicture.string(
                    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
                    '<path fill="none" stroke="black" stroke-width="1.8" stroke-linecap="round" '
                    'stroke-linejoin="round" d="$path"/></svg>',
                    width: size,
                    height: size,
                    colorFilter: ColorFilter.mode(
                        DefaultTextStyle.of(context).style.color ?? color,
                        BlendMode.srcIn),
                  )),
        ),
      ),
    );
  }
}

class Stage1BrandMark extends StatelessWidget {
  const Stage1BrandMark({super.key, required this.size, this.semanticsLabel});

  final double size;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
        '<rect x="1" y="1" width="22" height="22" rx="6" fill="#5359e9"/>'
        '<path fill="white" d="m4 12 6-6v4h4V6l6 6-6 6v-4h-4v4z"/></svg>',
        width: size,
        height: size,
        semanticsLabel: semanticsLabel,
      );
}
