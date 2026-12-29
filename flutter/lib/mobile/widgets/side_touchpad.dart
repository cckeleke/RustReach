import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:stage1_settings_ui/stage1_window_ui.dart';

import '../../models/input_model.dart';

enum PicturePosition { left, center, right }

class PicturePositionSelector extends StatelessWidget {
  final PicturePosition position;
  final ValueChanged<PicturePosition> onChanged;
  final bool chinese;
  const PicturePositionSelector(
      {super.key,
      required this.position,
      required this.onChanged,
      required this.chinese});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final labels = chinese ? ['靠左', '居中', '靠右'] : ['Left', 'Center', 'Right'];
    return SizedBox(
        width: 440,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(chinese ? '画面位置' : 'Picture position'),
          const SizedBox(height: 6),
          Row(textDirection: TextDirection.ltr, children: [
            for (final side in PicturePosition.values) ...[
              if (side != PicturePosition.left) const SizedBox(width: 6),
              Expanded(
                  child: Semantics(
                      selected: position == side,
                      child: TextButton(
                          style: TextButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              backgroundColor: position == side
                                  ? colors.primary
                                  : colors.surfaceContainerHighest,
                              foregroundColor: position == side
                                  ? colors.onPrimary
                                  : colors.onSurface,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10))),
                          onPressed: () => onChanged(side),
                          child: Text(labels[side.index])))),
            ],
          ]),
          const SizedBox(height: 6),
          Text(
              position == PicturePosition.center
                  ? (chinese
                      ? '横屏居中时，从左右留白向内滑出触控板。'
                      : 'In landscape, swipe inward from either margin to open the touchpad.')
                  : (chinese
                      ? '横屏适应窗口时，留白足够的一侧会显示触控板。'
                      : 'In landscape, fit the picture to show a touchpad in the free space.'),
              style: Theme.of(context).textTheme.bodySmall),
        ]));
  }
}

/// Move the whole gesture region with the picture, keeping canvas coordinates
/// unchanged. The pad is a sibling, never a second receiver of canvas touches.
class SideTouchpad extends StatelessWidget {
  final PicturePosition position;
  final ValueChanged<PicturePosition> onPositionChanged;
  final double pictureWidth;
  final ValueChanged<MouseButtons> onClick;
  final ValueChanged<Offset> onMove;
  final Widget Function(double horizontalInset) canvas;

  const SideTouchpad(
      {super.key,
      required this.pictureWidth,
      required this.position,
      required this.onPositionChanged,
      required this.onClick,
      required this.onMove,
      required this.canvas});

  static double availableWidth(BoxConstraints box, double pictureWidth) {
    final gap = box.maxWidth - pictureWidth;
    if (pictureWidth <= 0 ||
        box.maxWidth <= box.maxHeight ||
        gap < 96 ||
        box.maxHeight < 192) return 0;
    return gap.clamp(96.0, 240.0);
  }

  static Widget avoidPad(
          PicturePosition position, double pictureWidth, Widget child) =>
      LayoutBuilder(builder: (context, box) {
        final width = availableWidth(box, pictureWidth);
        return Padding(
          padding: EdgeInsets.only(
            left: position == PicturePosition.right ? width : 0,
            right: position == PicturePosition.left ? width : 0,
          ),
          child: child,
        );
      });

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final gap = box.maxWidth - pictureWidth;
        final left = position == PicturePosition.right;
        final padWidth = availableWidth(box, pictureWidth);
        final available = padWidth > 0;
        final visible = available && position != PicturePosition.center;
        final width = visible ? padWidth : 0.0;
        final shift = (left ? 1 : -1) * width / 2;
        return ClipRect(
            child: Stack(fit: StackFit.expand, children: [
          Transform.translate(
              offset: Offset(shift, 0), child: canvas(width / 2)),
          if (available && !visible)
            for (final fromLeft in [true, false])
              Positioned(
                top: 0,
                bottom: 0,
                width: gap / 2,
                left: fromLeft ? 0 : null,
                right: fromLeft ? null : 0,
                child: _swipe(
                  rightward: fromLeft,
                  target:
                      fromLeft ? PicturePosition.right : PicturePosition.left,
                  child: const SizedBox.expand(),
                ),
              ),
          if (visible)
            Positioned(
                top: 0,
                bottom: 0,
                width: width,
                left: left ? 0 : null,
                right: left ? null : 0,
                child: _panel(context, width)),
        ]));
      });

  // Only the empty margins and the swap button own these gestures.
  Widget _swipe(
      {required bool rightward,
      required PicturePosition target,
      required Widget child}) {
    return _PadSwipe(
        rightward: rightward,
        onSwipe: () => onPositionChanged(target),
        child: child);
  }

  Widget _panel(BuildContext context, double width) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final accent = Stage1HomeStyle.accent(context);
    Widget key(String label, MouseButtons button) => Expanded(
            child: SizedBox(
          height: 48,
          child: TextButton(
              style: TextButton.styleFrom(
                  foregroundColor: accent,
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.all(4)),
              onPressed: () => onClick(button),
              child: FittedBox(child: Text(label))),
        ));
    final middle = key(zh ? '中键' : 'Mid', MouseButtons.wheel);
    return Material(
        color: Stage1HomeStyle.surface(context),
        child: Column(children: [
          Row(textDirection: TextDirection.ltr, children: [
            key(zh ? '左键' : 'Left', MouseButtons.left),
            if (width >= 144) middle,
            key(zh ? '右键' : 'Right', MouseButtons.right),
          ]),
          Row(textDirection: TextDirection.ltr, children: [
            if (width < 144) middle,
            Expanded(
                child: _swipe(
                    rightward: position == PicturePosition.left,
                    target: PicturePosition.center,
                    child: IconButton(
                        tooltip: zh
                            ? '轻点换边，向外滑动收起'
                            : 'Tap to switch sides, swipe outward to hide',
                        onPressed: () => onPositionChanged(
                            position == PicturePosition.right
                                ? PicturePosition.left
                                : PicturePosition.right),
                        icon: Icon(Icons.swap_horiz_rounded, color: accent)))),
          ]),
          Expanded(
              child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
            child: GestureDetector(
              supportedDevices: const {PointerDeviceKind.touch},
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (details) => onMove(details.delta),
              onTap: () => onClick(MouseButtons.left),
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      color: accent.withOpacity(.09),
                      borderRadius: BorderRadius.circular(14)),
                  child: Center(
                      child: Icon(Icons.open_with_rounded,
                          color: accent.withOpacity(.65)))),
            ),
          )),
        ]));
  }
}

class _PadSwipe extends StatefulWidget {
  final bool rightward;
  final VoidCallback onSwipe;
  final Widget child;
  const _PadSwipe(
      {required this.rightward, required this.onSwipe, required this.child});

  @override
  State<_PadSwipe> createState() => _PadSwipeState();
}

class _PadSwipeState extends State<_PadSwipe> {
  double start = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      supportedDevices: const {PointerDeviceKind.touch},
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      onHorizontalDragStart: (event) => start = event.globalPosition.dx,
      onHorizontalDragEnd: (event) {
        final distance = event.globalPosition.dx - start;
        if ((widget.rightward ? distance : -distance) >= 32) widget.onSwipe();
      },
      child: widget.child,
    );
  }
}
