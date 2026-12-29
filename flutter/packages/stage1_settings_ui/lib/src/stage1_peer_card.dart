import 'package:flutter/material.dart';

import 'stage1_device_art.dart';
import 'stage1_home_style.dart';

/// Presentation only: the peer card retains its own gestures, menu and selection.
class Stage1PeerCard extends StatelessWidget {
  const Stage1PeerCard({
    super.key,
    required this.title,
    required this.id,
    this.peerId,
    required this.host,
    required this.platform,
    required this.onlineIndicator,
    required this.action,
    this.wrapBody,
    this.status = '',
    this.online = false,
    this.offline = false,
    this.refreshLabel = 'Refresh',
    this.onRefresh,
    this.selecting = false,
    this.connectLabel = 'Connect',
    this.fileLabel = 'Transfer file',
    this.moreLabel = 'More',
    this.onConnect,
    this.connectionNotice,
    this.onTransfer,
    this.onMore,
    this.note,
    this.passwordIndicator,
    this.tags,
    this.foregroundDecoration,
  });

  final String title;
  final String id;
  final String? peerId;
  final String host;
  final String platform;
  final String? note;
  final Widget onlineIndicator;
  final Widget action;
  final Widget? passwordIndicator;
  final Widget? tags;
  final Decoration? foregroundDecoration;

  final Widget Function(Widget)? wrapBody;
  final String status;
  final bool online, offline;
  final String refreshLabel;
  final VoidCallback? onRefresh;
  final bool selecting;
  final String connectLabel;
  final String fileLabel;
  final String moreLabel;
  final VoidCallback? onConnect;
  final Widget? connectionNotice;
  final VoidCallback? onTransfer;
  final ValueChanged<BuildContext>? onMore;

  Widget _body(Widget child) => wrapBody?.call(child) ?? child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final row = box.maxWidth >= 658 && box.maxHeight <= 100;
        if (!row && (box.maxWidth < 320 || box.maxHeight < 196)) {
          return _body(_compact(context));
        }
        final dark = Theme.of(context).brightness == Brightness.dark;
        final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
        final height = (35 * scale).clamp(35.0, 50.0).toDouble();
        final actions = _actions(context, dark, row, height);
        final details = row ? _recent(dark) : _hero(dark, box.maxWidth - 2);
        // Only the device surface handles double-click. During selection every
        // part of the card, including the checkbox, goes to the original handler.
        final clipped = row
            ? details
            : ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(Stage1HomeStyle.radius - 1)),
                child: details);
        final body = selecting ? clipped : _body(clipped);
        final notice = selecting ? null : connectionNotice;
        final content = row
            ? Column(children: [
                Expanded(child: Row(children: [Expanded(child: body), actions])),
                if (notice != null) notice,
              ])
            : Column(children: [Expanded(child: body), if (notice != null) notice, actions]);
        return AnimatedContainer(
          duration: Stage1HomeStyle.duration(context),
          curve: Stage1HomeStyle.curve,
          decoration: BoxDecoration(
            color: dark ? const Color(0xff252932) : Colors.white,
            border: row ? null : Border.all(color: _border(dark)),
            borderRadius: row ? BorderRadius.zero : BorderRadius.circular(Stage1HomeStyle.radius),
            boxShadow: row
                ? null
                : const [
                    BoxShadow(
                        color: Color(0x04222d56),
                        offset: Offset(0, 2),
                        blurRadius: 5)
                  ],
          ),
          foregroundDecoration: foregroundDecoration,
          clipBehavior: Clip.antiAlias,
          child: selecting ? _body(content) : content,
        );
      });

  Color _border(bool dark) =>
      dark ? const Color(0xff373e50) : const Color(0xffe2e6ef);
  Color _ink(bool dark) =>
      dark ? const Color(0xfff2f4ff) : const Color(0xff191f35);
  Color _muted(bool dark) =>
      dark ? const Color(0xffbdc6d7) : const Color(0xff626d83);

  Widget _text(String value, double size, Color color,
          {bool bold = false, double spacing = 0}) =>
      Text(value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontSize: size,
              height: 1.5,
              letterSpacing: spacing,
              color: color,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400));

  Widget _status(bool dark, {bool badge = false}) {
    final color = offline
        ? _muted(dark)
        : online
            ? (dark ? const Color(0xff70e6c1) : const Color(0xff047659))
            : (dark ? const Color(0xffffd580) : const Color(0xff87550c));
    return FittedBox(
        fit: BoxFit.scaleDown,
        child: Container(
          padding: badge
              ? const EdgeInsets.symmetric(horizontal: 9, vertical: 3)
              : null,
          decoration: badge
              ? BoxDecoration(
                  color:
                      dark ? const Color(0xd91b1e27) : const Color(0xe6ffffff),
                  borderRadius: BorderRadius.circular(6))
              : null,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: offline
                        ? const Color(0xff99a3b6)
                        : online
                            ? const Color(0xff10b981)
                            : const Color(0xfff4ac39))),
            const SizedBox(width: 7),
            _text(status, badge ? 12 : 13, color),
          ]),
        ));
  }

  String get _info => [title, if (title != id) id, platform, host, note ?? '']
      .where((s) => s.isNotEmpty)
      .join('\n');

  Widget _hero(bool dark, double width) {
    final inset = width >= 380 ? 21.0 : 15.0;
    final subtitle = platform.isEmpty ? host : platform;
    final hasNote = note != null && note!.isNotEmpty;
    final muted = dark ? const Color(0xffe2e7ff) : const Color(0xff525e7c);
    return Tooltip(
      message: _info,
      waitDuration: const Duration(seconds: 1),
      child: Stack(children: [
        Positioned.fill(child: Stage1DeviceArt(peerId: peerId ?? id)),
        if (passwordIndicator != null)
          Positioned(top: 4, left: inset, child: passwordIndicator!),
        if (tags != null) Positioned(top: 5, right: 12, child: tags!),
        Positioned.fill(
            left: inset,
            right: width * .5,
            top: hasNote ? 17 : 24,
            bottom: 8,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topLeft,
              child: SizedBox(
                  width: width * .5 - inset,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _text(title, width >= 380 ? 19 : 17,
                          dark ? Colors.white : const Color(0xff1c2542),
                          bold: true, spacing: .2),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        _text(subtitle, width >= 380 ? 13 : 12, muted),
                      ],
                      if (hasNote) _text(note!, 12, muted),
                      SizedBox(height: hasNote ? 9 : 19),
                      _status(dark, badge: true),
                    ],
                  )),
            )),
      ]),
    );
  }

  Widget _recent(bool dark) => Tooltip(
      message: _info,
      waitDuration: const Duration(seconds: 1),
      child: Stack(children: [
        if (tags != null) Positioned(top: 4, right: 16, child: tags!),
        Positioned.fill(
            left: 16,
            right: 12,
            child: Row(children: [
              Expanded(
                  flex: 115,
                  child: Row(children: [
                    SizedBox(
                        width: 47,
                        height: 40,
                        child: Stage1DeviceArt(
                            peerId: peerId ?? id, thumbnail: true)),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(
                            child: Row(children: [
                          if (passwordIndicator != null) passwordIndicator!,
                          Expanded(
                              child: _text(title, 14, _ink(dark), bold: true)),
                        ])),
                        const SizedBox(height: 2),
                        Flexible(
                            child: _text(
                                [platform.isEmpty ? host : platform, note ?? '']
                                    .where((s) => s.isNotEmpty)
                                    .join(' · '),
                                12,
                                _muted(dark))),
                      ],
                    )),
                  ])),
              const SizedBox(width: 12),
              Expanded(
                  flex: 65,
                  child: Align(
                      alignment: Alignment.centerLeft, child: _status(dark))),
              const SizedBox(width: 12),
              // Peer has no last-connected timestamp; retain the actual ID.
              Expanded(
                  flex: 85,
                  child: _text(title == id ? '' : id, 12, _muted(dark))),
            ])),
      ]));

  Widget _actions(BuildContext context, bool dark, bool row, double height) {
    if (selecting) {
      return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Align(
              alignment: Alignment.centerRight,
              widthFactor: row ? 1 : null,
              heightFactor: 1,
              child: action));
    }
    final accent = Stage1HomeStyle.accent(context);
    Widget button(String label, VoidCallback? callback, bool primary) {
      final filled = primary && !row;
      final color = filled
          ? (dark ? const Color(0xff161c36) : Colors.white)
          : row
              ? accent
              : _ink(dark);
      final child = DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Stage1HomeStyle.controlRadius),
            boxShadow: filled
                ? const [
                    BoxShadow(
                        offset: Offset(0, 2),
                        blurRadius: 4,
                        color: Color(0x1a4147cc))
                  ]
                : null,
          ),
          child: Tooltip(
              message: label,
              child: TextButton(
                onPressed: callback,
                style: TextButton.styleFrom(
                  animationDuration: Stage1HomeStyle.duration(context),
                  overlayColor: filled ? color : accent,
                  backgroundColor: filled ? accent : Colors.transparent,
                  foregroundColor: color,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.standard,
                  padding: EdgeInsets.symmetric(
                      horizontal: row ? (primary ? 10 : 9) : 6),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Stage1HomeStyle.controlRadius)),
                  side: filled || (row && !primary)
                      ? BorderSide.none
                      : BorderSide(color: _border(dark)),
                ),
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (row && offline) ...[
                        Icon(Icons.refresh, size: 16, color: color),
                        const SizedBox(width: 6),
                      ] else if (!row || !primary) ...[
                        CustomPaint(
                            size: const Size.square(16),
                            painter: _ActionIcon(primary, color)),
                        const SizedBox(width: 7)
                      ],
                      _text(label, 13, color),
                    ])),
              )));
      return row
          ? Flexible(fit: FlexFit.loose, child: child)
          : Expanded(child: child);
    }

    return SizedBox(
        height: row ? height : height + 26,
        child: Padding(
            padding: row
                ? const EdgeInsets.only(right: 16)
                : const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: ConstrainedBox(
                constraints:
                    BoxConstraints(maxWidth: row ? 275 : double.infinity),
                child: Row(
                    mainAxisSize: row ? MainAxisSize.min : MainAxisSize.max,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (row && offline)
                        button(refreshLabel, onRefresh, true)
                      else ...[
                        button(connectLabel, onConnect, true),
                        SizedBox(width: row ? 5 : 11),
                        button(fileLabel, onTransfer, false),
                      ],
                      SizedBox(width: row ? 5 : 11),
                      SizedBox(
                          width: 34,
                          child: Builder(
                              builder: (anchor) => IconButton(
                                  tooltip: moreLabel,
                                  padding: EdgeInsets.zero,
                                  iconSize: Stage1HomeStyle.iconSize,
                                  onPressed: onMore == null
                                      ? null
                                      : () => onMore!(anchor),
                                  icon: Icon(Icons.more_horiz,
                                      color: _muted(dark))))),
                    ]))));
  }

  Widget _compact(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = scheme.primary;
    final ink = scheme.onSurface;
    final hero =
        Color.alphaBlend(accent.withOpacity(dark ? .12 : .055), scheme.surface);
    final duration = Stage1HomeStyle.duration(context);

    Widget line(String text, TextStyle style) => Tooltip(
          message: text,
          waitDuration: const Duration(seconds: 1),
          child: Text(text,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
        );

    return AnimatedContainer(
      duration: duration,
      curve: Stage1HomeStyle.curve,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: ink.withOpacity(dark ? .16 : .09)),
        borderRadius: BorderRadius.circular(16),
      ),
      foregroundDecoration: foregroundDecoration,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Column(
          children: [
            Expanded(
              child: ColoredBox(
                color: hero,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ExcludeSemantics(
                        child: CustomPaint(
                          painter: _RemoteScreenPainter(
                            accent: accent,
                            dark: dark,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      top: 2,
                      child: passwordIndicator ?? const SizedBox.shrink(),
                    ),
                    if (tags != null)
                      Positioned(top: 4, right: 12, child: tags!),
                    Positioned.fill(
                      left: 12,
                      right: 90,
                      top: 16,
                      bottom: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          line(
                              title,
                              TextStyle(
                                  fontSize: 13,
                                  height: 1.2,
                                  color: ink,
                                  fontWeight: FontWeight.w600)),
                          if (host.isNotEmpty)
                            line(
                                host,
                                TextStyle(
                                    fontSize: 10,
                                    height: 1.25,
                                    color: ink.withOpacity(.65))),
                          if (platform.isNotEmpty)
                            line(
                                platform,
                                TextStyle(
                                    fontSize: 10,
                                    height: 1.25,
                                    color: ink.withOpacity(.65))),
                          if (note != null && note!.isNotEmpty)
                            line(
                                note!,
                                TextStyle(
                                    fontSize: 10,
                                    height: 1.25,
                                    color: ink.withOpacity(.65))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: 40,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    onlineIndicator,
                    Expanded(
                      child: line(
                          id,
                          TextStyle(
                              color: ink.withOpacity(.75),
                              fontSize: 11,
                              height: 1.2)),
                    ),
                    action,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionIcon extends CustomPainter {
  const _ActionIcon(this.desktop, this.color);
  final bool desktop;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = desktop
        ? (Path()
          ..moveTo(5, 4)
          ..lineTo(19, 4)
          ..quadraticBezierTo(21, 4, 21, 6)
          ..lineTo(21, 16)
          ..lineTo(3, 16)
          ..lineTo(3, 6)
          ..quadraticBezierTo(3, 4, 5, 4)
          ..close()
          ..moveTo(12, 16)
          ..lineTo(12, 20)
          ..moveTo(7, 20)
          ..lineTo(17, 20))
        : (Path()
          ..moveTo(2, 7)
          ..lineTo(2, 5)
          ..quadraticBezierTo(2, 4, 4, 4)
          ..lineTo(10, 4)
          ..lineTo(12, 7)
          ..lineTo(20, 7)
          ..quadraticBezierTo(22, 7, 22, 9)
          ..lineTo(22, 18)
          ..quadraticBezierTo(22, 20, 20, 20)
          ..lineTo(4, 20)
          ..quadraticBezierTo(2, 20, 2, 18)
          ..lineTo(2, 7)
          ..lineTo(12, 7));
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ActionIcon oldDelegate) =>
      oldDelegate.desktop != desktop || oldDelegate.color != color;
}

class _RemoteScreenPainter extends CustomPainter {
  const _RemoteScreenPainter({required this.accent, required this.dark});

  final Color accent;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    // Normalized compact landscape, drawn without assets or platform guesses.
    canvas.save();
    canvas.translate(size.width - 91, (size.height - 78) / 2 + 5);
    canvas.scale(.65);
    final ink = Color.lerp(accent, dark ? Colors.white : Colors.black, .38)!;
    final sky = Color.lerp(accent, Colors.white, dark ? .35 : .65)!;
    final trim = Color.lerp(accent, Colors.white, .3)!;
    void rect(Rect rect, double radius, Color color) => canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        Paint()..color = color);
    rect(const Rect.fromLTWH(56, 84, 14, 20), 3, trim);
    rect(const Rect.fromLTWH(37, 101, 52, 5), 2.5, ink);
    rect(const Rect.fromLTWH(6, 18, 114, 72), 7, ink);
    final screen = RRect.fromRectAndRadius(
        const Rect.fromLTWH(11, 23, 104, 61), const Radius.circular(3));
    canvas.save();
    canvas.clipRRect(screen);
    canvas.drawRRect(screen, Paint()..color = sky);
    canvas.drawCircle(
        const Offset(87, 39), 8, Paint()..color = const Color(0xfffff3ce));
    canvas.drawPath(
        Path()
          ..moveTo(11, 69)
          ..lineTo(38, 46)
          ..quadraticBezierTo(42, 42, 47, 46)
          ..lineTo(83, 72)
          ..lineTo(115, 53)
          ..lineTo(115, 84)
          ..lineTo(11, 84)
          ..close(),
        Paint()..color = trim);
    canvas.drawPath(
        Path()
          ..moveTo(11, 73)
          ..quadraticBezierTo(39, 87, 70, 69)
          ..quadraticBezierTo(92, 54, 115, 64)
          ..lineTo(115, 84)
          ..lineTo(11, 84)
          ..close(),
        Paint()..color = accent);
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RemoteScreenPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.dark != dark;
}
