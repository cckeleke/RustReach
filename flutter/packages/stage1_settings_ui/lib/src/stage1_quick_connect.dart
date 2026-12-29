import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import 'stage1_home_style.dart';
import 'stage1_nav_icon.dart';

class Stage1QuickConnect extends StatelessWidget {
  const Stage1QuickConnect({
    super.key,
    required this.title,
    required this.hint,
    required this.input,
    required this.actions,
    this.home = false,
    this.mobile = false,
  });

  final String title;
  final String hint;
  final Widget input;
  final Widget actions;
  final bool home;
  final bool mobile;

  static const _minFieldWidth = 200.0;

  static Widget menuLabel(BuildContext context, IconData icon, String label,
          TextStyle? style) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox.square(
            dimension: 18,
            child: FittedBox(
                child: stage1NavIcon(icon, Stage1HomeStyle.accent(context)))),
        const SizedBox(width: 9),
        Flexible(child: Text(label, style: style)),
      ]);

  static Widget menu(BuildContext context, Widget child) {
    final theme = Theme.of(context);
    return PopupMenuTheme(
      data: theme.popupMenuTheme,
      child: TextButtonTheme(
        data: TextButtonThemeData(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: Size.zero,
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final viewport = MediaQuery.sizeOf(context);
    final short = viewport.width <= 1100 || viewport.height <= 780;
    return DecoratedBox(
      key: const ValueKey('stage1-quick-connect'),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: home ? Alignment.centerLeft : Alignment.topLeft,
          end: home ? Alignment.centerRight : const Alignment(1, -.42),
          // CSS 106deg is 16 degrees clockwise from horizontal.
          transform: home ? const GradientRotation(0.27925268) : null,
          stops: const [0, .48],
          colors: dark
              ? const [Color(0xff2d3246), Color(0xff252932)]
              : const [Color(0xfff1f3ff), Colors.white],
        ),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: dark ? const Color(0xff353c53) : const Color(0xffe4e8f7),
        ),
        boxShadow: const [
          BoxShadow(
              color: Color(0x04222d56), offset: Offset(0, 2), blurRadius: 5),
        ],
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (mobile) {
          return Focus(
            canRequestFocus: false,
            child: Builder(builder: (context) {
              final showHeading = viewport.height >= 480 &&
                  width >= 190 &&
                  !Focus.of(context).hasFocus;
              return Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (showHeading) _heading(58, width - 92, 10, dark),
                    input,
                    actions,
                  ],
                ),
              );
            }),
          );
        }
        final compact = home ? viewport.width <= 960 : width < 680;
        final inset = ((width - _minFieldWidth) / 2).clamp(0.0, 10.0);
        final padding = home
            ? _homeInsets(viewport.width, short, inset)
            : width < 480
                ? EdgeInsets.symmetric(horizontal: inset, vertical: 10)
                : compact
                    ? const EdgeInsets.all(12)
                    : const EdgeInsets.fromLTRB(14, 18, 21, 18);
        final available = width - padding.horizontal;
        final gap = compact ? 8.0 : 12.0;
        final stacked = available < _minFieldWidth + gap + 148 * scale;
        return Padding(
          padding: padding,
          child: Flex(
            direction: stacked ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment:
                stacked ? CrossAxisAlignment.end : CrossAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Keep the autocomplete mounted when the window crosses a breakpoint.
              Flexible(
                flex: stacked ? 0 : 1,
                child: LayoutBuilder(builder: (context, space) {
                  final planeWidth = compact ? 54.0 : 73.0;
                  final fieldGap = home && compact ? gap + 9 : gap;
                  final labelRoom = space.maxWidth -
                      _minFieldWidth -
                      planeWidth -
                      gap -
                      fieldGap;
                  final showTitle = !stacked &&
                      (!home || viewport.width > 720) &&
                      labelRoom >= 80 * scale;
                  return Row(children: [
                    if (showTitle) ...[
                      _heading(planeWidth, labelRoom, gap, dark),
                      SizedBox(width: fieldGap),
                    ],
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        heightFactor: 1,
                        child: SizedBox(
                          width: 430,
                          child:
                              Tooltip(message: '$title\n$hint', child: input),
                        ),
                      ),
                    ),
                  ]);
                }),
              ),
              SizedBox.square(dimension: gap),
              ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth:
                        stacked ? available : available - _minFieldWidth - gap),
                child: FittedBox(fit: BoxFit.scaleDown, child: actions),
              ),
            ],
          ),
        );
      }),
    );
  }

  EdgeInsets _homeInsets(double viewportWidth, bool short, double inset) {
    // Padding includes the 1px border of the decorated box.
    if (viewportWidth <= 550) {
      return EdgeInsets.symmetric(
          horizontal: inset.clamp(0.0, 7.0), vertical: 7);
    }
    if (viewportWidth <= 720) return const EdgeInsets.all(10);
    if (viewportWidth <= 960) return const EdgeInsets.all(12);
    final vertical = short ? 14.0 : 18.0;
    return EdgeInsets.fromLTRB(14, vertical, 21, vertical);
  }

  Widget _heading(double planeWidth, double labelRoom, double gap, bool dark) {
    return Tooltip(
      message: '$title\n$hint',
      child: Row(children: [
        SizedBox(
          width: planeWidth,
          height: 46,
          child: FittedBox(
            child: CustomPaint(
                size: const Size(78, 52), painter: _PaperPlane(home)),
          ),
        ),
        SizedBox(width: gap),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: labelRoom),
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              letterSpacing: home ? 0 : null,
              height: 1.5,
              fontWeight: FontWeight.w700,
              color: dark ? const Color(0xfff2f4ff) : const Color(0xff191f35),
            ),
          ),
        ),
      ]),
    );
  }
}

class _PaperPlane extends CustomPainter {
  const _PaperPlane(this.home);

  final bool home;

  @override
  void paint(Canvas canvas, Size size) {
    final trail = (Path()
          ..moveTo(1, 42)
          ..quadraticBezierTo(20, 49, 21, 41)
          ..quadraticBezierTo(22, 33, 12, 36)
          ..quadraticBezierTo(8, 45, 28, 44)
          ..lineTo(41, 38))
        .computeMetrics()
        .first;
    final paint = Paint()
      ..color = const Color(0xffa2a8fc)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (var start = 0.0; start < trail.length; start += 6) {
      canvas.drawPath(trail.extractPath(start, start + 3), paint);
    }
    paint.style = PaintingStyle.fill;
    void fold(Color color, List<Offset> points) {
      canvas.drawPath(Path()..addPolygon(points, true), paint..color = color);
    }

    fold(const Color(0xff939eff), const [
      Offset(14, 21),
      Offset(68, 4),
      Offset(39, 44),
      Offset(34, 30),
    ]);
    fold(home ? const Color(0xff5359e9) : const Color(0xff5856eb), const [
      Offset(34, 30),
      Offset(68, 4),
      Offset(53, 47),
      Offset(39, 35),
    ]);
    fold(const Color(0xffc6d7ff), const [
      Offset(32, 29),
      Offset(68, 4),
      Offset(39, 35),
      Offset(39, 44),
    ]);
    fold(const Color(0xff4047c2), const [
      Offset(39, 35),
      Offset(47, 41),
      Offset(39, 44),
    ]);
  }

  @override
  bool shouldRepaint(_PaperPlane oldDelegate) => oldDelegate.home != home;
}

Widget stage1IdField(BuildContext context,
    {required String Function(String) translate,
    required FocusNode fieldFocusNode,
    required TextEditingController fieldTextEditingController,
    required bool focused,
    required ValueChanged<String> onChanged,
    required ValueChanged<String> onSubmitted,
    List<TextInputFormatter>? formatters,
    bool shell = true}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return TextField(
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.visiblePassword,
      focusNode: fieldFocusNode,
      style: TextStyle(
        fontFamily: 'WorkSans',
        fontSize: shell ? 14 : 22,
        height: 1.4,
      ),
      maxLines: 1,
      cursorColor: Theme.of(context).textTheme.titleLarge?.color,
      decoration: InputDecoration(
          constraints: shell ? const BoxConstraints(minHeight: 40) : null,
          filled: shell,
          isDense: shell ? true : null,
          hintStyle: shell
              ? TextStyle(
                  fontSize: 14,
                  color:
                      dark ? const Color(0xffa6aec4) : const Color(0xff788398))
              : null,
          fillColor: shell ? Stage1HomeStyle.surface(context) : null,
          enabledBorder: shell
              ? OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                      color: dark
                          ? const Color(0xff373e50)
                          : const Color(0xffe2e6ef)),
                )
              : null,
          counterText: '',
          hintText: focused
              ? null
              : shell && translate('Connect') == '连接'
                  ? '输入设备 ID 或 IP 地址'
                  : translate('Enter Remote ID'),
          contentPadding: EdgeInsets.symmetric(
              horizontal: shell ? 16 : 15, vertical: shell ? 14 : 13)),
      controller: fieldTextEditingController,
      inputFormatters: formatters,
      onChanged: onChanged,
      onSubmitted: onSubmitted);
}

Widget stage1ConnectActions(BuildContext context,
    {required String Function(String) translate,
    required bool files,
    required bool menuOpen,
    required VoidCallback onConnect,
    required void Function(BuildContext, Offset) onMenu,
    bool shell = true,
    bool isWindows = true,
    IconData? legacyIcon}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final button = dark ? const Color(0xff9ea6ff) : const Color(0xff5359e9);
  final ink = dark ? const Color(0xff191f35) : Colors.white;
  return Padding(
    padding: EdgeInsets.only(top: isWindows ? 0 : 13.0),
    child: Row(
        mainAxisSize: isWindows ? MainAxisSize.min : MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          SizedBox(
            height: shell
                ? 40
                : isWindows
                    ? 36.0
                    : 28.0,
            child: ElevatedButton(
              style: shell
                  ? ElevatedButton.styleFrom(
                      elevation: 0,
                      backgroundColor: button,
                      foregroundColor: ink,
                      animationDuration: Stage1HomeStyle.duration(context),
                      visualDensity: VisualDensity.standard,
                      minimumSize: const Size(69, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
                      shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.horizontal(
                              left: Radius.circular(8))),
                    )
                  : isWindows
                      ? Stage1HomeStyle.primaryButton(context)
                      : null,
              onPressed: onConnect,
              child: Text(files
                  ? (translate('Connect') == '连接'
                      ? '传文件'
                      : translate('Transfer file'))
                  : translate("Connect")),
            ),
          ),
          if (!shell)
            const SizedBox(width: 8)
          else
            Container(
                width: 1,
                height: 40,
                color: Color.alphaBlend(const Color(0x47ffffff), button)),
          Container(
            height: shell
                ? 40
                : isWindows
                    ? 36.0
                    : 28.0,
            width: shell
                ? 34
                : isWindows
                    ? 36.0
                    : 28.0,
            decoration: shell
                ? BoxDecoration(
                    color: button,
                    borderRadius:
                        BorderRadius.horizontal(right: Radius.circular(8)),
                  )
                : BoxDecoration(
                    border: Border.all(color: Theme.of(context).dividerColor),
                    borderRadius: BorderRadius.circular(8),
                  ),
            child: Center(
              child: Builder(
                builder: (context) {
                  var offset = Offset(0, 0);
                  final trigger = InkWell(
                    key: shell ? const ValueKey('stage1-quick-menu') : null,
                    hoverColor: shell ? ink.withOpacity(.10) : null,
                    focusColor: shell ? ink.withOpacity(.17) : null,
                    highlightColor: shell ? ink.withOpacity(.20) : null,
                    child: shell
                        ? SizedBox.expand(
                            child: Icon(
                            menuOpen
                                ? Icons.keyboard_arrow_up
                                : Icons.keyboard_arrow_down,
                            size: 17,
                            color: ink,
                          ))
                        : menuOpen
                            ? Transform.rotate(
                                angle: math.pi,
                                child: Icon(legacyIcon!, size: 14),
                              )
                            : Icon(legacyIcon!, size: 14),
                    onTapDown: (e) {
                      offset = e.globalPosition;
                    },
                    onTap: () => onMenu(context, offset),
                  );
                  if (!shell) return trigger;
                  return Material(
                    type: MaterialType.transparency,
                    clipBehavior: Clip.antiAlias,
                    borderRadius: const BorderRadius.horizontal(
                        right: Radius.circular(Stage1HomeStyle.controlRadius)),
                    child: trigger,
                  );
                },
              ),
            ),
          ),
        ]),
  );
}
