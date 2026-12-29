import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'stage1_dialog_style.dart';
import 'stage1_home_style.dart';

/// Artwork is a local decoration, not a classification of the remote hardware.
enum Stage1ArtKind {
  pc(
      '台式机',
      'Desktop',
      Color(0xffe9ecff),
      Color(0xffdce1ff),
      Color(0xff30385b),
      Color(0xff9dacf9),
      Color(0xffb9c6ff),
      Color(0xff8489f7),
      Color(0xff5158da)),
  laptop(
      '笔记本',
      'Laptop',
      Color(0xffe0f6f9),
      Color(0xffc9eff2),
      Color(0xff214458),
      Color(0xff76bfc9),
      Color(0xff95e3e4),
      Color(0xff42b9bd),
      Color(0xff147a92)),
  hybrid(
      '二合一电脑',
      '2-in-1 PC',
      Color(0xffffefe6),
      Color(0xffffe1ce),
      Color(0xff463d59),
      Color(0xffe89f80),
      Color(0xffffc09e),
      Color(0xfff58b73),
      Color(0xffc75367)),
  allinone(
      '一体机',
      'All-in-one',
      Color(0xfff1eaff),
      Color(0xffe7dcff),
      Color(0xff493b68),
      Color(0xffaf99e6),
      Color(0xffd2b6ff),
      Color(0xffac86ec),
      Color(0xff7951cc)),
  mini(
      '迷你主机',
      'Mini PC',
      Color(0xffe3f6ef),
      Color(0xffcfeee2),
      Color(0xff284954),
      Color(0xff80beae),
      Color(0xff9ce5ce),
      Color(0xff49c2a1),
      Color(0xff168771)),
  tablet(
      '平板电脑',
      'Tablet',
      Color(0xffffeaf1),
      Color(0xffffdae9),
      Color(0xff533957),
      Color(0xffe7a8c6),
      Color(0xfff9bad3),
      Color(0xffec81af),
      Color(0xffac488c)),
  server(
      '服务器',
      'Server',
      Color(0xffe5f1ff),
      Color(0xffcfe5ff),
      Color(0xff233d60),
      Color(0xff83b6ed),
      Color(0xffa4ceff),
      Color(0xff5089dc),
      Color(0xff2664be));

  const Stage1ArtKind(this.zh, this.en, this.base, this.tint, this.ink,
      this.trim, this.sky, this.far, this.near);
  final String zh, en;
  final Color base, tint, ink, trim, sky, far, near;
}

/// Only explicit choices are held in memory. The same raw peer ID may be
/// rendered as a favorite, a recent row, or in a filtered view.
class Stage1DeviceArt extends StatelessWidget {
  const Stage1DeviceArt(
      {super.key, required this.peerId, this.thumbnail = false});
  final String peerId;
  final bool thumbnail;

  static final _choices = ValueNotifier<Map<String, Stage1ArtKind>>(const {});

  static Stage1ArtKind forPeer(String peerId) =>
      _choices.value[peerId] ?? Stage1ArtKind.pc;

  static void setForPeer(String peerId, Stage1ArtKind kind) {
    if (peerId.isEmpty || forPeer(peerId) == kind) return;
    final next = {..._choices.value};
    if (kind == Stage1ArtKind.pc) {
      next.remove(peerId);
    } else {
      next[peerId] = kind;
    }
    _choices.value = next;
  }

  static void clear() => _choices.value = const {};

  static Future<void> choose(BuildContext context,
      {required String peerId, required String title, required bool zh}) async {
    var selected = forPeer(peerId);
    final result = await showDialog<Stage1ArtKind>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        final dark = theme.brightness == Brightness.dark;
        final accent = Stage1HomeStyle.accent(context);
        final narrow = MediaQuery.sizeOf(context).width < 500;
        final inset = narrow ? 14.0 : 23.0;
        void cancel() => Navigator.pop(context);

        final samples = StatefulBuilder(
            builder: (context, update) =>
                LayoutBuilder(builder: (context, box) {
                  final small = box.maxWidth < 440;
                  final gap = small ? 8.0 : 12.0;
                  final width = small
                      ? (box.maxWidth - gap) / 2
                      : (box.maxWidth - gap * 3) / 4;
                  final artWidth = math.min(width * .8, small ? 80.0 : 110.0);
                  return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final kind in Stage1ArtKind.values)
                          SizedBox(
                              width: width,
                              child: Semantics(
                                  selected: kind == selected,
                                  child: TextButton(
                                    onPressed: () =>
                                        update(() => selected = kind),
                                    style: TextButton.styleFrom(
                                      foregroundColor: kind == selected
                                          ? accent
                                          : theme.colorScheme.onSurface,
                                      backgroundColor: kind == selected
                                          ? (dark
                                              ? const Color(0xff333955)
                                              : const Color(0xffe6eaff))
                                          : Stage1HomeStyle.canvas(context),
                                      padding: EdgeInsets.zero,
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(11)),
                                      animationDuration:
                                          MediaQuery.disableAnimationsOf(
                                                  context)
                                              ? Duration.zero
                                              : Stage1HomeStyle.interaction,
                                    ).copyWith(
                                        side: WidgetStateProperty.resolveWith(
                                            (states) => BorderSide(
                                                width: kind == selected ? 2 : 1,
                                                color: kind == selected ||
                                                        states.contains(
                                                            WidgetState
                                                                .hovered) ||
                                                        states.contains(
                                                            WidgetState.focused)
                                                    ? accent
                                                    : dark
                                                        ? const Color(
                                                            0xff373e50)
                                                        : const Color(
                                                            0xffe2e6ef)))),
                                    child: Stack(children: [
                                      Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                              3, 12, 3, 10),
                                          child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                SizedBox(
                                                    width: double.infinity,
                                                    child: Center(
                                                        child: CustomPaint(
                                                            size: Size(
                                                                artWidth,
                                                                artWidth *
                                                                    140 /
                                                                    180),
                                                            painter:
                                                                _DevicePainter(
                                                                    kind,
                                                                    dark,
                                                                    true)))),
                                                const SizedBox(height: 3),
                                                Text(zh ? kind.zh : kind.en,
                                                    textAlign: TextAlign.center,
                                                    style: const TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w400,
                                                        height: 1.45)),
                                              ])),
                                      if (kind == selected)
                                        Positioned(
                                            right: 7,
                                            top: 7,
                                            child: Icon(Icons.check_circle,
                                                size: 16, color: accent)),
                                    ]),
                                  ))),
                      ]);
                }));

        return Stage1DialogStyle(
          child: Dialog(
            insetPadding: EdgeInsets.all(narrow ? 12 : 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 652),
              child: Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: inset, vertical: narrow ? 12 : 20),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(zh ? '更换插画' : 'Change illustration',
                                style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18))),
                        IconButton(
                            tooltip: MaterialLocalizations.of(context)
                                .closeButtonTooltip,
                            onPressed: cancel,
                            icon: const Icon(Icons.close, size: 18),
                            constraints: const BoxConstraints.tightFor(
                                width: 36, height: 36)),
                      ]),
                      const SizedBox(height: 8),
                      Flexible(
                          child: SingleChildScrollView(
                        padding: const EdgeInsets.only(top: 4, bottom: 2),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  zh
                                      ? '为「$title」选择设备外观（仅本次运行）'
                                      : 'Choose an illustration for $title (this run only)',
                                  style: theme.textTheme.bodySmall
                                      ?.copyWith(fontSize: 13, height: 1.65)),
                              const SizedBox(height: 15),
                              samples,
                            ]),
                      )),
                      SizedBox(height: narrow ? 12 : 16),
                      Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 10,
                          runSpacing: 6,
                          children: [
                            OutlinedButton(
                                onPressed: cancel,
                                child: Text(zh ? '取消' : 'Cancel')),
                            ElevatedButton(
                                onPressed: () =>
                                    Navigator.pop(context, selected),
                                child: Text(zh ? '确定' : 'OK')),
                          ]),
                    ]),
              ),
            ),
          ),
        );
      },
    );
    if (result != null) setForPeer(peerId, result);
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<Map<String, Stage1ArtKind>>(
        valueListenable: _choices,
        builder: (context, choices, _) => CustomPaint(
          painter: _DevicePainter(choices[peerId] ?? Stage1ArtKind.pc,
              Theme.of(context).brightness == Brightness.dark, thumbnail),
        ),
      );
}

/// Mirrors scene() in the desktop prototype: the hero stretches to its box,
/// while the nested 180 x 140 device and the thumbnail use xMidYMid meet.
class _DevicePainter extends CustomPainter {
  const _DevicePainter(this.kind, this.dark, this.thumbnail);
  final Stage1ArtKind kind;
  final bool dark, thumbnail;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = kind.ink, trim = kind.trim, sky = kind.sky;
    final shell = dark ? trim : ink;
    final paint = Paint();
    void rect(double x, double y, double width, double height, double radius,
            Color color) =>
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(x, y, width, height), Radius.circular(radius)),
            paint..color = color);
    void dot(double x, double y, double radius, Color color) =>
        canvas.drawCircle(Offset(x, y), radius, paint..color = color);
    void path(Path shape, Color color) =>
        canvas.drawPath(shape, paint..color = color);
    void screen(double x, double y, double width, double height, double border,
        [double radius = 7]) {
      rect(x, y, width, height, radius, dark ? const Color(0xffb0bddf) : ink);
      final sx = (width - 2 * border) / 140, sy = (height - 2 * border) / 80;
      canvas.save();
      canvas.translate(x + border, y + border);
      canvas.scale(sx, sy);
      rect(0, 0, 140, 80, 3, sky);
      canvas.drawOval(
          Rect.fromCenter(
              center: const Offset(98, 23), width: 20 * sy / sx, height: 20),
          paint..color = const Color(0xfffff3ce));
      void hills(Path shape, Color color) => path(
          shape
            ..lineTo(140, 77)
            ..quadraticBezierTo(140, 80, 137, 80)
            ..lineTo(3, 80)
            ..quadraticBezierTo(0, 80, 0, 77)
            ..close(),
          color);
      hills(
          Path()
            ..moveTo(0, 56)
            ..lineTo(35, 29)
            ..quadraticBezierTo(40, 25, 45, 29)
            ..lineTo(91, 61)
            ..lineTo(140, 36),
          kind.far);
      hills(
          Path()
            ..moveTo(0, 60)
            ..quadraticBezierTo(34, 74, 75, 53)
            ..quadraticBezierTo(116, 32, 140, 47),
          kind.near);
      canvas.restore();
    }

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (!thumbnail) {
      // Only the decorative background stretches to the card bounds.
      canvas.save();
      canvas.scale(size.width / 430, size.height / 146);
      rect(0, 0, 430, 146, 0, dark ? ink : kind.base);
      path(
          Path()
            ..moveTo(128, 146)
            ..cubicTo(225, 115, 209, 18, 335, 0)
            ..lineTo(430, 0)
            ..lineTo(430, 146)
            ..close(),
          dark ? sky.withAlpha(26) : kind.tint);
      dot(372, 26, 84, Colors.white.withAlpha(dark ? 11 : 56));
      canvas.restore();
      canvas.translate(size.width * 221 / 430, 0);
    }
    final box = thumbnail ? size : Size(size.width * 190 / 430, size.height);
    final scale = math.min(box.width / 180, box.height / 140);
    canvas.translate(
        (box.width - 180 * scale) / 2, (box.height - 140 * scale) / 2);
    canvas.scale(scale);
    switch (kind) {
      case Stage1ArtKind.pc:
        rect(59, 94, 16, 19, 4, trim);
        rect(39, 109, 56, 6, 3, shell);
        screen(4, 25, 126, 75, 5);
        rect(138, 34, 38, 81, 6, shell);
        rect(146, 44, 14, 3, 1.5, sky);
        dot(166, 45.5, 2, Colors.white);
        for (final y in [68.0, 94.0]) {
          dot(157, y, 11, sky);
          dot(157, y, 6, ink);
        }
      case Stage1ArtKind.laptop:
        screen(17, 23, 146, 87, 5, 8);
        path(
            Path()
              ..moveTo(4, 107)
              ..lineTo(176, 107)
              ..quadraticBezierTo(175, 117, 164, 117)
              ..lineTo(16, 117)
              ..quadraticBezierTo(5, 117, 4, 107)
              ..close(),
            shell);
        rect(71, 107, 38, 4, 2, trim);
      case Stage1ArtKind.hybrid:
        screen(18, 16, 130, 88, 6, 8);
        dot(83, 19, 1.5, trim);
        rect(18, 107, 130, 18, 4, shell);
        for (double x = 27; x < 140; x += 10) {
          for (final y in [112.0, 118.0]) {
            rect(x, y - 1.5, math.min(7.0, 140 - x), 3, 0, sky);
          }
        }
        rect(159, 22, 6, 74, 3, shell);
        rect(159, 30, 6, 4, 0, trim);
        path(
            Path()
              ..moveTo(159, 94)
              ..lineTo(165, 94)
              ..lineTo(162, 102)
              ..close(),
            shell);
      case Stage1ArtKind.allinone:
        rect(79, 94, 22, 23, 3, trim);
        rect(58, 114, 64, 5, 2.5, shell);
        rect(17, 19, 146, 85, 8, trim);
        screen(17, 19, 146, 76, 4);
        dot(90, 99, 2.5, Colors.white);
      case Stage1ArtKind.mini:
        screen(26, 13, 128, 75, 5);
        rect(82, 87, 16, 9, 1, trim);
        rect(59, 94, 62, 5, 2.5, shell);
        rect(40, 103, 100, 23, 6, shell);
        rect(50, 111, 11, 5, 2, sky);
        rect(66, 111, 11, 5, 2, sky);
        dot(128, 114, 3, const Color(0xffedfff4));
      case Stage1ArtKind.tablet:
        screen(48, 9, 84, 122, 7, 11);
        rect(80, 126, 20, 2, 1, trim);
      case Stage1ArtKind.server:
        for (final y in [20.0, 55.0, 90.0]) {
          rect(24, y, 132, 30, 6, shell);
          rect(32, y + 6, 76, 18, 3, dark ? ink : const Color(0xff395b85));
          for (double x = 39; x <= 93; x += 9) {
            rect(x, y + 10, 4, 10, 1.5, sky);
          }
          dot(124, y + 15, 4, dark ? ink : sky);
          dot(141, y + 15, 4,
              dark ? const Color(0xff075c60) : const Color(0xff65ebce));
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DevicePainter oldDelegate) =>
      oldDelegate.kind != kind ||
      oldDelegate.dark != dark ||
      oldDelegate.thumbnail != thumbnail;
}
