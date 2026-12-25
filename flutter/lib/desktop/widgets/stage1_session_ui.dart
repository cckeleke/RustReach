import 'package:flutter/material.dart';

import '../../common.dart';
import '../../consts.dart';
import '../../models/model.dart';
import 'stage1_home_style.dart';
import 'stage1_settings_panel.dart';
import 'stage1_toolbar_style.dart';

/// The scrollable actions shrink first; disconnect stays accessible on either
/// axis even when additional displays no longer fit on the bar.
class Stage1SessionToolbar extends StatelessWidget {
  const Stage1SessionToolbar({
    super.key,
    required this.axis,
    required this.actions,
    required this.disconnect,
    this.trailing,
  });

  final Axis axis;
  final List<Widget> actions;
  final Widget disconnect;
  final Widget? trailing;

  static bool contains(BuildContext context) =>
      context.findAncestorWidgetOfExactType<Stage1SessionToolbar>() != null;

  @override
  Widget build(BuildContext context) {
    final horizontal = axis == Axis.horizontal;
    final line = Stage1ToolbarStyle.line(context);
    return Theme(
      data: Stage1ToolbarStyle.theme(context),
      child: Material(
        color: Stage1HomeStyle.surface(context).withOpacity(.96),
        shadowColor: const Color(0x55202949),
        surfaceTintColor: Colors.transparent,
        elevation: 5,
        shape: RoundedRectangleBorder(
          borderRadius: Stage1ToolbarStyle.radius,
          side: BorderSide(color: line),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: horizontal ? 7.5 : 4.5,
            vertical: horizontal ? 4.5 : 7.5,
          ),
          child: Flex(
            direction: axis,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  scrollDirection: axis,
                  child: Flex(
                    direction: axis,
                    mainAxisSize: MainAxisSize.min,
                    children: actions,
                  ),
                ),
              ),
              Stage1ToolbarDivider(axis: axis),
              disconnect,
              if (trailing != null) ...[
                Stage1ToolbarDivider(axis: axis),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class Stage1FloatingToolbar extends StatefulWidget {
  const Stage1FloatingToolbar({
    super.key,
    required this.collapsed,
    required this.fullscreen,
    required this.onToggle,
    required this.onToggleFullscreen,
    required this.onDraggingChanged,
    required this.bar,
  });

  final bool collapsed;
  final bool fullscreen;
  final VoidCallback onToggle;
  final VoidCallback onToggleFullscreen;
  final ValueChanged<bool> onDraggingChanged;
  final Widget bar;

  @override
  State<Stage1FloatingToolbar> createState() => _Stage1FloatingToolbarState();
}

class _Stage1FloatingToolbarState extends State<Stage1FloatingToolbar> {
  final _viewport = GlobalKey();
  final _group = GlobalKey();
  // X follows the center of the control strip as the toolbar changes width.
  Offset? _anchor;
  Offset? _dragOrigin;

  RenderBox get _viewportBox =>
      _viewport.currentContext!.findRenderObject()! as RenderBox;
  RenderBox get _groupBox =>
      _group.currentContext!.findRenderObject()! as RenderBox;

  Offset get _groupAnchor =>
      _groupBox.localToGlobal(Offset(_groupBox.size.width / 2, 0),
          ancestor: _viewportBox);

  @override
  void didUpdateWidget(covariant Stage1FloatingToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.collapsed && !oldWidget.collapsed) {
      _anchor = Offset(_groupAnchor.dx, 0);
    }
  }

  void _dragStart(DragStartDetails details) {
    _dragOrigin = _viewportBox.globalToLocal(details.globalPosition) -
        _groupAnchor;
    widget.onDraggingChanged(true);
  }

  void _dragUpdate(DragUpdateDetails details) {
    final origin = _dragOrigin;
    if (origin == null) return;
    final pointer = _viewportBox.globalToLocal(details.globalPosition);
    final requestedAnchor = pointer - origin;
    final halfWidth = _groupBox.size.width / 2;
    final position = _FloatingToolbarLayout.clampPosition(
      requestedAnchor - Offset(halfWidth, 0),
      _viewportBox.size,
      _groupBox.size,
    );
    setState(() => _anchor = position + Offset(halfWidth, 0));
  }

  void _dragEnd() {
    if (_dragOrigin == null) return;
    _dragOrigin = null;
    widget.onDraggingChanged(false);
  }

  Widget _control(BuildContext context, IconData icon, String tooltip,
          VoidCallback onPressed) =>
      Tooltip(
        message: translate(tooltip),
        child: SizedBox.square(
          dimension: 24,
          child: TextButton(
            onPressed: onPressed,
            style: Stage1ToolbarStyle.button(context).copyWith(
              alignment: Alignment.center,
            ),
            child: Icon(icon, size: 18),
          ),
        ),
      );

  Widget _controls(BuildContext context) => Material(
        color: Stage1HomeStyle.surface(context),
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
          side: BorderSide(color: Stage1ToolbarStyle.line(context)),
        ),
        child: IconTheme(
          data: IconThemeData(color: Theme.of(context).colorScheme.onSurfaceVariant),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MouseRegion(
                cursor: SystemMouseCursors.move,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: _dragStart,
                  onPanUpdate: _dragUpdate,
                  onPanEnd: (_) => _dragEnd(),
                  onPanCancel: _dragEnd,
                  child: const SizedBox(
                    key: ValueKey('session-toolbar-drag-grip'),
                    width: 24,
                    height: 24,
                    child: Icon(Icons.drag_handle, size: 16),
                  ),
                ),
              ),
              _control(
                context,
                widget.fullscreen
                    ? Icons.fullscreen_exit_rounded
                    : Icons.fullscreen_rounded,
                widget.fullscreen ? 'Exit Fullscreen' : 'Fullscreen',
                widget.onToggleFullscreen,
              ),
              _control(
                context,
                widget.collapsed ? Icons.expand_more : Icons.expand_less,
                widget.collapsed ? 'Show Toolbar' : 'Hide Toolbar',
                widget.onToggle,
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(14),
        child: CustomSingleChildLayout(
          key: _viewport,
          delegate: _FloatingToolbarLayout(_anchor),
          child: Column(
            key: _group,
            mainAxisSize: MainAxisSize.min,
            children: [
              Visibility(
                visible: !widget.collapsed,
                maintainState: true,
                child: widget.bar,
              ),
              _controls(context),
            ],
          ),
        ),
      );
}

class _FloatingToolbarLayout extends SingleChildLayoutDelegate {
  const _FloatingToolbarLayout(this.anchor);

  final Offset? anchor;

  static Offset clampPosition(Offset position, Size viewport, Size child) =>
      Offset(
        position.dx.clamp(0.0, (viewport.width - child.width).clamp(0.0, double.infinity)).toDouble(),
        position.dy.clamp(0.0, (viewport.height - child.height).clamp(0.0, double.infinity)).toDouble(),
      );

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final target = anchor ?? Offset(size.width / 2, 0);
    return clampPosition(
        target - Offset(childSize.width / 2, 0), size, childSize);
  }

  @override
  bool shouldRelayout(_FloatingToolbarLayout oldDelegate) =>
      anchor != oldDelegate.anchor;
}

class Stage1ViewScale extends StatelessWidget {
  const Stage1ViewScale(
      {super.key,
      required this.current,
      required this.remoteSize,
      required this.onChanged});

  final String current;
  final Size? remoteSize;
  final ValueChanged<String> onChanged;

  String? get _ratio {
    final size = remoteSize;
    if (size == null || !size.isFinite || size.isEmpty) return null;
    final w = size.width.round(), h = size.height.round();
    if (w <= 0 || h <= 0) return null;
    final divisor = w.gcd(h);
    return '${w ~/ divisor}:${h ~/ divisor}';
  }

  @override
  Widget build(BuildContext context) {
    final zh = translate('Connect') == '连接';
    final ratio = _ratio;
    return SizedBox(
        width: 276,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  [
                    zh ? '画面缩放' : translate('Display Settings'),
                    if (ratio != null) ratio
                  ].join('  ·  '),
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 6),
              SizedBox(
                  height: MediaQuery.textScalerOf(context).scale(14) * 1.5 + 18,
                  child: Stage1SettingChoice(
                    keys: const [
                      kRemoteViewStyleAdaptive,
                      kRemoteViewStyleOriginal,
                      kRemoteViewStyleCustom
                    ],
                    values: [
                      zh ? '适应窗口 · 远端比例' : translate('Scale adaptive'),
                      translate('Scale original'),
                      zh ? '自定义百分比' : translate('Scale custom')
                    ],
                    initialKey: current,
                    keepParentOpenFor: kRemoteViewStyleCustom,
                    onChanged: onChanged,
                  )),
            ])));
  }
}

class Stage1DisplayChoices extends StatelessWidget {
  const Stage1DisplayChoices(
      {super.key,
      required this.count,
      required this.current,
      required this.allowAll,
      required this.onSelected});

  final int count, current;
  final bool allowAll;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final zh = translate('Connect') == '连接';
    final screen = zh ? '屏幕' : translate('Monitor');
    const width = 276.0;
    const gap = 5.0;
    final showAll = allowAll && count > 1;
    final large = MediaQuery.textScalerOf(context).scale(13) > 16;
    final columns = (count + (showAll ? 1 : 0)).clamp(1, large || !zh ? 2 : 3);
    Widget choice(int index, String label) {
      final selected = current == index;
      final base = Stage1ToolbarStyle.button(context, active: selected);
      return SizedBox(
          width: (width + gap) / columns - gap,
          child: MenuItemButton(
            style: base.copyWith(
              visualDensity: VisualDensity.standard,
              minimumSize: const WidgetStatePropertyAll(Size(0, 34)),
              padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 6)),
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                final color = base.backgroundColor?.resolve(states);
                return color == Colors.transparent
                    ? Stage1HomeStyle.canvas(context)
                    : color;
              }),
            ),
            onPressed: () => onSelected(index),
            child: Semantics(
              selected: selected,
              child:
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                ExcludeSemantics(
                    child: Builder(builder: Stage1ToolbarGlyph.screen.icon)),
                const SizedBox(width: 5),
                Flexible(child: Text(label)),
              ]),
            ),
          ));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SizedBox(
          width: width,
          child: Wrap(spacing: gap, runSpacing: gap, children: [
            for (var i = 0; i < count; i++) choice(i, '$screen ${i + 1}'),
            if (showAll)
              choice(kAllDisplayValue, zh ? '全部' : translate('All monitors')),
          ])),
    );
  }
}

class Stage1ToolbarDivider extends StatelessWidget {
  const Stage1ToolbarDivider({super.key, required this.axis});
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    final horizontal = axis == Axis.horizontal;
    return Container(
      width: horizontal ? 1 : 16,
      height: horizontal ? 16 : 1,
      margin: horizontal
          ? const EdgeInsets.symmetric(horizontal: 5)
          : const EdgeInsets.symmetric(vertical: 5),
      color: Stage1ToolbarStyle.line(context),
    );
  }
}

class Stage1SessionExpandButton extends StatelessWidget {
  const Stage1SessionExpandButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.isHorizontal = true,
    this.tooltip = 'Show Toolbar',
  });

  final String tooltip;
  final bool isHorizontal;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: translate(tooltip),
        child: SizedBox(
          width: isHorizontal ? 32 : 20,
          height: isHorizontal ? 20 : 32,
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              minimumSize: Size.zero,
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              backgroundColor: Stage1HomeStyle.surface(context),
              animationDuration: MediaQuery.of(context).disableAnimations
                  ? Duration.zero
                  : Stage1HomeStyle.interaction,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
                side: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
            child: Icon(icon, size: 18),
          ),
        ),
      );
}

/// Local session chrome: host outside the remote raw-pointer region.
class Stage1SessionQualityMonitor extends StatefulWidget {
  const Stage1SessionQualityMonitor({
    super.key,
    required this.model,
    required this.onHide,
    this.movable = false,
  });

  final QualityMonitorModel model;
  final bool movable;
  final VoidCallback onHide;

  @override
  State<Stage1SessionQualityMonitor> createState() =>
      _Stage1SessionQualityMonitorState();
}

class _Stage1SessionQualityMonitorState
    extends State<Stage1SessionQualityMonitor> {
  bool _expanded = false;

  String _value(String? value, [String unit = '']) =>
      value == null || value.isEmpty ? '-' : '$value$unit';

  static const _muted = Color(0xffc3cee8);
  static const _signal = Color(0xff74edcc);
  static const _glass = Color(0xe0101932);
  static const _shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(10)),
    side: BorderSide(color: Color(0x1affffff)),
  );

  Widget _detail(String label, String value) => Padding(
        padding: EdgeInsets.symmetric(
            vertical: MediaQuery.textScalerOf(context).scale(12) >= 16 ? 1 : 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(label, style: const TextStyle(color: _muted))),
            const SizedBox(width: 7),
            Expanded(flex: 2, child: Text(value, textAlign: TextAlign.end)),
          ],
        ),
      );

  TextStyle? _textStyle(BuildContext context) =>
      Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Colors.white,
          fontSize: 12,
          height: 1.45,
          fontFeatures: const [FontFeature.tabularFigures()]);

  Widget _details(QualityMonitorModel model, bool zh) {
    final session = model.parent.target;
    final camera = session?.connType == ConnType.viewCamera;
    final pi = session?.ffiModel.pi;
    final displays = pi?.getCurDisplays() ?? const <Display>[];
    final all = pi?.currentDisplay == kAllDisplayValue;
    final screen = zh ? '屏幕' : translate('Screen');
    final data = model.data;
    String resolution(Display d) =>
        d.width > 0 && d.height > 0 ? '${d.width} × ${d.height}' : '-';
    return Material(
      color: _glass,
      textStyle: _textStyle(context),
      shape: _shape,
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!camera)
              _detail(
                  screen,
                  displays.isEmpty
                      ? '-'
                      : all
                          ? '${zh ? '全部屏幕' : translate('All screens')} (${displays.length})'
                          : '$screen ${pi!.currentDisplay + 1}'),
            if (all && displays.isNotEmpty)
              for (final (index, display) in displays.indexed)
                _detail(
                    '${camera ? translate('Resolution') : screen} ${index + 1}',
                    resolution(display))
            else
              _detail(translate('Resolution'),
                  displays.isEmpty ? '-' : resolution(displays.first)),
            _detail(zh ? '视频编码' : translate('Codec'), _value(data.codecFormat)),
            _detail(translate('Speed'), _value(data.speed)),
            _detail(zh ? '目标码率' : translate('Target Bitrate'),
                _value(data.targetBitrate, 'kb')),
            _detail(zh ? '色度' : translate('Chroma'), _value(data.chroma)),
            const SizedBox(height: 7),
            TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: const Color(0x18ffffff),
                foregroundColor: Colors.white,
                textStyle: _textStyle(context),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: widget.onHide,
              child: Text(zh ? '隐藏性能信息' : translate('Close')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summary(QualityMonitorModel model, bool zh,
      GestureDragUpdateCallback? onMove) {
    final data = model.data;
    final path = model.connectionPath;
    final direct = model.parent.target?.ffiModel.direct;
    final color = direct == null ? _muted : _signal;
    return Material(
      color: _glass,
      textStyle: _textStyle(context),
      shape: _shape,
      clipBehavior: Clip.antiAlias,
      child: Row(children: [
        Expanded(
            child: InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          hoverColor: const Color(0x33081435),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(11, 7, 0, 7),
            child: Wrap(
              spacing: 9,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(Icons.signal_cellular_alt, size: 15, color: color),
                Text(zh && direct != null ? (direct ? '直连' : '中继') : path,
                    style: TextStyle(color: color)),
                const SizedBox(
                    height: 12,
                    child: VerticalDivider(width: 1, color: Color(0x36ffffff))),
                Text(_value(data.delay, 'ms')),
                Text('${_value(data.fps)} FPS'),
                Icon(_expanded ? Icons.expand_more : Icons.expand_less,
                    size: 15, color: _muted),
              ],
            ),
          ),
        )),
        Tooltip(
          message: translate('Close'),
          child: TextButton(
            onPressed: widget.onHide,
            style: ButtonStyle(
              fixedSize: const MaterialStatePropertyAll(Size(28, 28)),
              minimumSize: const MaterialStatePropertyAll(Size.zero),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const MaterialStatePropertyAll(EdgeInsets.zero),
              splashFactory: NoSplash.splashFactory,
              shape: const MaterialStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
              ),
              overlayColor: MaterialStateProperty.resolveWith((states) {
                if (states.contains(MaterialState.pressed)) {
                  return const Color(0x335359e9);
                }
                if (states.contains(MaterialState.hovered) ||
                    states.contains(MaterialState.focused)) {
                  return const Color(0x269ea6ff);
                }
                return Colors.transparent;
              }),
            ),
            child: const Icon(Icons.close, size: 15, color: _muted),
          ),
        ),
        if (onMove != null)
          MouseRegion(
            cursor: SystemMouseCursors.move,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: onMove,
              child: const SizedBox.square(
                dimension: 30,
                child: Icon(Icons.open_with, size: 16, color: _muted),
              ),
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: widget.model,
        builder: (context, child) {
          final model = widget.model;
          if (!model.show) return const SizedBox.shrink();
          final zh = translate('Connect') == '连接';
          final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
          Widget panel(GestureDragUpdateCallback? onMove) => SizedBox(
            width: ((zh ? 230 : 294) * scale).clamp(230.0, 360.0) +
                (widget.movable ? 30 : 0),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_expanded) ...[
                    Flexible(child: _details(model, zh)),
                    const SizedBox(height: 7),
                  ],
                  _summary(model, zh, onMove),
                ],
              ),
            ),
          );

          if (!widget.movable) return panel(null);
          return LayoutBuilder(builder: (context, constraints) {
            final viewport = constraints.biggest;
            return CustomSingleChildLayout(
              delegate: _QualityMonitorPosition(_offset),
              child: Builder(builder: (panelContext) {
                return panel((details) {
                  final size = panelContext.size;
                  if (size == null) return;
                  setState(() {
                    _offset = _QualityMonitorPosition.clampOffset(
                        viewport, size,
                        _QualityMonitorPosition.clampOffset(
                                viewport, size, _offset) +
                            details.delta);
                  });
                });
              }),
            );
          });
        },
      );

  Offset _offset = Offset.zero;
}

class _QualityMonitorPosition extends SingleChildLayoutDelegate {
  const _QualityMonitorPosition(this.offset);

  final Offset offset;

  static Offset clampOffset(Size viewport, Size child, Offset offset) {
    final bounds = Offset(
        viewport.width - child.width, viewport.height - child.height);
    return Offset(offset.dx.clamp(0.0, bounds.dx),
        offset.dy.clamp(-bounds.dy, 0.0));
  }

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      Offset(0, size.height - childSize.height) +
      clampOffset(size, childSize, offset);

  @override
  bool shouldRelayout(_QualityMonitorPosition oldDelegate) =>
      offset != oldDelegate.offset;
}
