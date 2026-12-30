import 'package:flutter/material.dart';

import '../../common.dart';
import '../../consts.dart';
import '../../models/model.dart';
import 'stage1_home_style.dart';
import 'session_curves.dart';
import 'display_fx_view.dart';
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
    return Stage1ToolbarSurface(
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
    );
  }
}

class Stage1ToolbarSurface extends StatelessWidget {
  const Stage1ToolbarSurface({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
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
        child: child,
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
        key: const ValueKey('session-toolbar-controls'),
        color: Stage1HomeStyle.surface(context),
        surfaceTintColor: Colors.transparent,
        shadowColor: const Color(0x55202949),
        clipBehavior: Clip.antiAlias,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: widget.collapsed
              ? BorderRadius.circular(12)
              : const BorderRadius.vertical(bottom: Radius.circular(12)),
          side: BorderSide(color: Stage1ToolbarStyle.line(context)),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(6, widget.collapsed ? 0 : 4, 6, 0),
          child: IconTheme(
            data: IconThemeData(color: Stage1HomeStyle.secondaryText(context)),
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
        ),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(14),
        child: CustomSingleChildLayout(
          key: _viewport,
          delegate: _FloatingToolbarLayout(_anchor),
          child: Stack(
            key: _group,
            alignment: Alignment.bottomCenter,
            clipBehavior: Clip.none,
            children: [
              // Only the flat lip sits behind the bar. Keep all three hit targets clear.
              _controls(context),
              Visibility(
                visible: !widget.collapsed,
                maintainState: true,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: widget.bar,
                ),
              ),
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

class Stage1DisplayStrip extends StatelessWidget {
  const Stage1DisplayStrip({super.key, required this.count, required this.current,
    required this.allowAll, required this.onSelected});

  final int count, current;
  final bool allowAll;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    Widget button(int i) {
      final all = i == kAllDisplayValue;
      return Stage1ToolbarButton(
        topLevel: false,
        glyph: Stage1ToolbarGlyph.screen,
        tooltip: all ? translate('All monitors') : "${translate('Monitor')} ${i + 1}",
        label: all ? (translate('Connect') == '连接' ? '全部' : translate('All monitors')) : '${i + 1}',
        active: current == i,
        onPressed: () => onSelected(i),
      );
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < count; i++) button(i),
      if (allowAll && count > 1) button(kAllDisplayValue),
    ]);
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
    this.graphsEnabled = false,
    this.touch = false,
  });

  final QualityMonitorModel model;
  final bool movable;
  final bool graphsEnabled;
  final bool touch;
  final VoidCallback onHide;

  @override
  State<Stage1SessionQualityMonitor> createState() =>
      _Stage1SessionQualityMonitorState();
}

class _Stage1SessionQualityMonitorState
    extends State<Stage1SessionQualityMonitor> {
  bool _expanded = false;
  bool _curves = false;

  @override
  void didUpdateWidget(Stage1SessionQualityMonitor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.graphsEnabled || oldWidget.model != widget.model) _curves = false;
  }

  String _value(String? value, [String unit = '']) =>
      value == null || value.isEmpty ? '-' : '$value$unit';

  Color get _muted => Stage1HomeStyle.secondaryText(context);
  Color get _signal => Stage1HomeStyle.accent(context);
  Color get _glass => Stage1HomeStyle.surface(context).withOpacity(.97);
  RoundedRectangleBorder get _shape => RoundedRectangleBorder(
    borderRadius: Stage1ToolbarStyle.radius,
    side: BorderSide(color: Stage1HomeStyle.line(context)),
  );

  Widget _detail(String label, String value, {int labelFlex = 1}) => Padding(
        padding: EdgeInsets.symmetric(
            vertical: 1),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: labelFlex, child: Text(label, style: TextStyle(color: _muted))),
            const SizedBox(width: 7),
            Expanded(flex: 2, child: Text(value, textAlign: TextAlign.end)),
          ],
        ),
      );

  TextStyle? _textStyle(BuildContext context) =>
      Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
          fontSize: 12,
          height: 1.32,
          fontFeatures: const [FontFeature.tabularFigures()]);

  Widget _details(QualityMonitorModel model, bool zh) {
    final session = model.parent.target;
    final camera = session?.connType == ConnType.viewCamera;
    final graphs = widget.graphsEnabled && !widget.touch && !camera;
    final pi = session?.ffiModel.pi;
    final displays = pi?.getCurDisplays() ?? const <Display>[];
    final all = pi?.currentDisplay == kAllDisplayValue;
    final screen = zh ? '屏幕' : translate('Screen');
    final data = model.data;
    String resolution(Display d) =>
        d.width > 0 && d.height > 0 ? '${d.width} × ${d.height}' : '-';
    return Material(
      color: _glass,
      elevation: 4,
      shadowColor: const Color(0x47202949),
      surfaceTintColor: Colors.transparent,
      textStyle: _textStyle(context),
      shape: _shape,
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.fromLTRB(13, 8, 13, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (graphs && _curves)
              SessionCurves(model: model, zh: zh)
            else ...[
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
              if (widget.touch && !camera && session?.imageModel.image != null)
                _detail(zh ? '收到的画面' : 'Received video',
                    '${session!.imageModel.image!.width} × ${session.imageModel.image!.height}'),
              _detail(zh ? '视频编码' : translate('Codec'), _value(data.codecFormat)),
              _detail(zh ? '解码延迟' : 'Decode latency', model.decodeLatency,
                  labelFlex: zh ? 1 : 3),
              if (!camera && !all)
                Tooltip(
                  message: zh
                      ? '网络往返 + 约半帧等待 + 采集、编码、排队和解码。未计入应用响应和显示器刷新。静止或缺少数据时显示 —。'
                      : 'RTT + half a frame + capture, encode, queue and decode. Excludes app response and display refresh. Requires recent video samples.',
                  child: _detail(zh ? '预估操作延迟' : 'Input (est.)',
                      model.estimatedLatency, labelFlex: zh ? 2 : 4),
                ),
              if (isWindows && !widget.touch && !camera && !all && session != null && pi != null)
                DisplayFxReadout(
                  texture: () => session.textureModel.getTextureId(pi.currentDisplay).value,
                  zh: zh,
                  row: (label, value) => _detail(label, value),
                ),
              _detail(translate('Speed'), _value(data.speed)),
              _detail(zh ? '目标码率' : translate('Target Bitrate'),
                  _value(data.targetBitrate, 'kb')),
              _detail(zh ? '色度' : translate('Chroma'), _value(data.chroma)),
            ],
            const SizedBox(height: 7),
            Row(children: [
              if (graphs) ...[
                Expanded(child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: _signal,
                    textStyle: _textStyle(context),
                  ),
                  onPressed: () => setState(() => _curves = !_curves),
                  child: Text(_curves ? (zh ? '返回详情' : 'Details') : (zh ? '性能曲线' : 'Graphs')),
                )),
                const SizedBox(width: 6),
              ],
              Expanded(child: TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: _signal.withOpacity(.10),
                    foregroundColor: _signal,
                    textStyle: _textStyle(context),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: widget.onHide,
                  child: Text(zh ? '隐藏性能信息' : translate('Close')),
                )),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _summary(QualityMonitorModel model, bool zh,
      bool opensDown) {
    final data = model.data;
    final path = model.connectionPath;
    final direct = model.parent.target?.ffiModel.direct;
    final color = direct == null ? _muted : _signal;
    void toggle() => setState(() {
      _expanded = !_expanded;
      if (!_expanded) _curves = false;
    });
    return Material(
      color: _glass,
      elevation: 4,
      shadowColor: const Color(0x47202949),
      surfaceTintColor: Colors.transparent,
      textStyle: _textStyle(context),
      shape: _shape,
      clipBehavior: Clip.antiAlias,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Flexible(
            child: InkWell(
          onTap: toggle,
          hoverColor: Colors.transparent,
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
                SizedBox(
                    height: 12,
                    child: VerticalDivider(width: 1, color: Stage1HomeStyle.line(context))),
                Text(_value(data.delay, 'ms')),
                Text('${_value(data.fps)} FPS'),
              ],
            ),
          ),
        )),
        InkWell(
          key: const ValueKey('quality-monitor-toggle'),
          onTap: toggle,
          borderRadius: BorderRadius.circular(6),
          hoverColor: _signal.withOpacity(.10),
          child: SizedBox.square(
            dimension: widget.touch ? 36 : 24,
            child: Icon(_expanded != opensDown ? Icons.expand_more : Icons.expand_less,
                size: 15, color: _muted),
          ),
        ),
        Tooltip(
          message: translate('Close'),
          child: TextButton(
            onPressed: widget.onHide,
            style: ButtonStyle(
              fixedSize: WidgetStatePropertyAll(widget.touch ? const Size(44, 48) : const Size(28, 28)),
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
            child: Icon(Icons.close, size: 15, color: _muted),
          ),
        ),
        if (widget.movable)
          MouseRegion(
            cursor: SystemMouseCursors.move,
            child: SizedBox.square(
              dimension: widget.touch ? 44 : 30,
              child: Icon(Icons.open_with, size: 16, color: _muted),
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
          final width = ((zh ? 230 : 294) * scale).clamp(230.0, 360.0);
          if (!widget.movable) {
            return SizedBox(
              width: width,
              child: Listener(
                behavior: HitTestBehavior.opaque,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (_expanded) ...[
                    Flexible(child: _details(model, zh)),
                    const SizedBox(height: 7),
                  ],
                  _summary(model, zh, false),
                ]),
              ),
            );
          }
          return CustomMultiChildLayout(
            key: _viewport,
            delegate: _QualityMonitorPosition(_anchor, widget.touch ? 284 : width + 30, _direction),
            children: [
              LayoutId(
                id: _MonitorPart.summary,
                child: GestureDetector(
                  key: _summaryKey,
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (event) => _grab = event.localPosition,
                  onPanUpdate: _move,
                  child: _summary(model, zh, _expanded && _opensDown),
                ),
              ),
              if (_expanded)
                LayoutId(
                  id: _MonitorPart.details,
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    child: _details(model, zh),
                  ),
                ),
            ],
          );
        },
      );

  final _viewport = GlobalKey();
  final _summaryKey = GlobalKey();
  bool _opensDown = false;

  void _direction(bool down) {
    if (down == _opensDown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _expanded && down != _opensDown) {
        setState(() => _opensDown = down);
      }
    });
  }

  Offset _grab = Offset.zero;
  // Fractions of available travel preserve the chosen edge on resize.
  late Offset _anchor = widget.touch ? const Offset(1, 0) : const Offset(0, 1);

  void _move(DragUpdateDetails event) {
    final box = _viewport.currentContext!.findRenderObject()! as RenderBox;
    final summary = _summaryKey.currentContext!.size!;
    final point = box.globalToLocal(event.globalPosition) - _grab;
    double fraction(double value, double range, double previous) =>
        range <= 0 ? previous : (value / range).clamp(0.0, 1.0);
    setState(() {
      _anchor = Offset(
        fraction(point.dx, box.size.width - summary.width, _anchor.dx),
        fraction(point.dy, box.size.height - summary.height, _anchor.dy),
      );
    });
  }
}

enum _MonitorPart { summary, details }

class _QualityMonitorPosition extends MultiChildLayoutDelegate {
  _QualityMonitorPosition(this.anchor, this.width, this.onDirection);

  final ValueChanged<bool> onDirection;

  final Offset anchor;
  final double width;

  @override
  void performLayout(Size size) {
    final constraints = BoxConstraints(
      maxHeight: size.height,
      maxWidth: size.width,
    ).tighten(width: width);
    final summary = layoutChild(_MonitorPart.summary, constraints);
    final origin = Offset(
      (size.width - summary.width) * anchor.dx,
      (size.height - summary.height) * anchor.dy,
    );
    positionChild(_MonitorPart.summary, origin);
    if (!hasChild(_MonitorPart.details)) return;

    const gap = 7.0;
    final above = origin.dy;
    final below = size.height - origin.dy - summary.height;
    // Measure once against the larger side. The scroll view only shrinks
    // when neither side can contain the complete details.
    final space = above > below ? above : below;
    final details = layoutChild(
      _MonitorPart.details,
      constraints.copyWith(maxHeight: (space - gap).clamp(0.0, size.height)),
    );
    final down = above < details.height + gap && below > above;
    onDirection(down);
    final y = down
        ? origin.dy + summary.height + gap
        : origin.dy - gap - details.height;
    final x = origin.dx + (summary.width - details.width) / 2;
    positionChild(_MonitorPart.details,
        Offset(x.clamp(0.0, size.width - details.width), y));
  }

  @override
  bool shouldRelayout(_QualityMonitorPosition oldDelegate) =>
      anchor != oldDelegate.anchor || width != oldDelegate.width;
}
