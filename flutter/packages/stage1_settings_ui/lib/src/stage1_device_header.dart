import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'stage1_home_surface.dart';
import 'stage1_window_body.dart';
import 'stage1_home_style.dart';

enum PeerUiType { grid, tile, list }

class Stage1DevicePage extends StatelessWidget {
  const Stage1DevicePage(
      {super.key,
      required this.section,
      required this.translate,
      required this.searchFocus,
      required this.header,
      required this.quick,
      required this.devices,
      this.status,
      this.shell = true});
  final Stage1Section? section;
  final bool shell;
  final String Function(String) translate;
  final FocusNode searchFocus;
  final Widget Function(Widget, bool) header;
  final Widget Function() quick;
  final Widget devices;
  final Widget? status;
  @override
  Widget build(BuildContext context) {
    final zh = translate('Connect') == '连接';
    final size = MediaQuery.sizeOf(context);
    final short = size.width <= 1100 || size.height <= 780;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final heading = Text(
        switch (section) {
          Stage1Section.recent => zh ? '最近连接' : translate('Recent sessions'),
          Stage1Section.files => zh ? '文件传输' : translate('Transfer file'),
          _ => shell && zh ? '我的设备' : translate('Accessible devices'),
        },
        key: const ValueKey('stage1-device-heading'),
        maxLines: shell ? 1 : null,
        overflow: shell ? TextOverflow.ellipsis : null,
        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: shell ? FontWeight.w700 : FontWeight.w600,
            color: !shell
                ? null
                : dark
                    ? const Color(0xfff2f4ff)
                    : const Color(0xff191f35),
            fontSize: shell ? 26 : null,
            height: shell ? 36 / 26 : null,
            letterSpacing: shell ? -.5 : null));
    final surface = Stage1HomeSurface(
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: shell
                  ? EdgeInsets.symmetric(
                              horizontal: size.width <= 720
                                  ? 15
                                  : (size.width * .0265)
                                      .clamp(21.0, 38.0)
                                      .toDouble())
                          .copyWith(top: short ? 20 : 26) +
                      const EdgeInsets.only(left: 1)
                  : const EdgeInsets.fromLTRB(20, 20, 8, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (shell)
                    header(heading, section != Stage1Section.recent)
                  else
                    heading,
                  SizedBox(height: shell && !short ? 21 : 16),
                  if (section != Stage1Section.recent) ...[
                    quick(),
                    SizedBox(height: shell ? (short ? 18 : 23) : 20),
                  ],
                  Expanded(child: devices),
                ],
              ),
            ),
          ),
          if (status != null) const Divider(height: 1),
          if (status != null) status!,
        ],
      ),
    );
    if (!shell) return surface;
    return CallbackShortcuts(bindings: {
      const SingleActivator(LogicalKeyboardKey.keyK, control: true):
          searchFocus.requestFocus,
    }, child: Focus(autofocus: true, skipTraversal: true, child: surface));
  }
}

class Stage1SearchHeader extends StatelessWidget {
  const Stage1SearchHeader(
      {super.key,
      required this.searchFocus,
      required this.title,
      required this.showViews,
      required this.translate,
      required this.controller,
      required this.onChanged,
      required this.current,
      required this.onSelect,
      this.fixed = false});
  final FocusNode searchFocus;
  final Widget title;
  final bool showViews, fixed;
  final String Function(String) translate;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final PeerUiType current;
  final ValueChanged<PeerUiType> onSelect;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final line = dark ? const Color(0xff373e50) : const Color(0xffe2e6ef);
    final sub = dark ? const Color(0xffbdc6d7) : const Color(0xff626d83);
    final faint = dark ? const Color(0xffa6aec4) : const Color(0xff788398);
    final hover = dark ? const Color(0x18a5b4ef) : const Color(0x178395c1);

    final width = MediaQuery.sizeOf(context).width;
    final shortcut =
        width > 720 && MediaQuery.textScalerOf(context).scale(12) <= 15;
    final style =
        TextStyle(fontSize: 13, height: 1.5, letterSpacing: 0, color: sub);
    final accent = Stage1HomeStyle.accent(context);
    return Row(children: [
      Expanded(child: title),
      const SizedBox(width: 10),
      SizedBox(
        width: width <= 720
            ? 150
            : width <= 960
                ? 182
                : 232,
        height: 36,
        child: ListenableBuilder(
          listenable: searchFocus,
          builder: (context, child) => DecoratedBox(
            decoration: BoxDecoration(
              color: Stage1HomeStyle.surface(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: searchFocus.hasFocus ? accent : line),
              boxShadow: [
                if (searchFocus.hasFocus)
                  BoxShadow(color: accent.withOpacity(.12), spreadRadius: 2),
              ],
            ),
            child: child,
          ),
          child: TextField(
            key: const ValueKey('stage1-search'),
            focusNode: searchFocus,
            controller: controller,
            onChanged: onChanged,
            style: style,
            cursorColor: sub,
            textAlignVertical: TextAlignVertical.center,
            decoration: InputDecoration(
              filled: false,
              isDense: true,
              hintText:
                  translate('Connect') == '连接' ? '搜索设备' : translate('Search'),
              hintStyle: style.copyWith(color: faint),
              prefixIcon: Center(
                  child: _glyph(
                      'M17 10a7 7 0 1 1-14 0 7 7 0 0 1 14 0m-2 5 6 6', sub)),
              prefixIconConstraints: const BoxConstraints.tightFor(width: 40),
              suffixIconConstraints: const BoxConstraints.tightFor(height: 34),
              suffixIcon: ListenableBuilder(
                  listenable: controller,
                  builder: (_, __) => controller.text.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Center(
                              widthFactor: 1,
                              child: shortcut
                                  ? Text('Ctrl K',
                                      style: style.copyWith(
                                          fontSize: 12, color: faint))
                                  : const SizedBox.shrink()))
                      : IconButton(
                          key: const ValueKey('stage1-clear-search'),
                          tooltip: translate('Close'),
                          constraints: const BoxConstraints.tightFor(
                              width: 36, height: 34),
                          icon: Icon(Icons.close, size: 16, color: sub),
                          onPressed: () {
                            controller.clear();
                            onChanged('');
                          })),
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ),
      ),
      if (showViews) const SizedBox(width: 10),
      if (showViews)
        Container(
          decoration: BoxDecoration(
            color: hover,
            border: Border.all(color: line),
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.all(3),
          child: Row(children: [
            for (final type in [PeerUiType.grid, PeerUiType.list]) ...[
              if (type == PeerUiType.list) const SizedBox(width: 2),
              _ViewButton(
                key: ValueKey(type),
                type: type,
                current: current,
                translate: translate,
                onSelect: onSelect,
                fixed: fixed,
                sub: sub,
                hover: hover,
              ),
            ],
          ]),
        ),
    ]);
  }
}

Widget _glyph(String path, Color color) => SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
      '<path fill="none" stroke="black" stroke-width="1.7" stroke-linecap="round" '
      'stroke-linejoin="round" d="$path"/></svg>',
      width: 18,
      height: 18,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );

class _ViewButton extends StatefulWidget {
  const _ViewButton(
      {required super.key,
      required this.type,
      required this.translate,
      required this.onSelect,
      required this.current,
      required this.fixed,
      required this.sub,
      required this.hover});

  final String Function(String) translate;
  final ValueChanged<PeerUiType> onSelect;
  final PeerUiType type;
  final PeerUiType current;
  final bool fixed;
  final Color sub;
  final Color hover;

  @override
  State<_ViewButton> createState() => _ViewButtonState();
}

class _ViewButtonState extends State<_ViewButton> {
  bool _pressed = false;
  bool _hovered = false;

  String translate(String key) => widget.translate(key);
  void _select(PeerUiType type) {
    if (!widget.fixed) widget.onSelect(type);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.type == PeerUiType.list || widget.fixed) {
      return _button(context, null);
    }
    // Both tile sizes belong to the card view; keep List one click away.
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      menuChildren: [
        for (final type in [PeerUiType.grid, PeerUiType.tile])
          MenuItemButton(
            key: type == PeerUiType.tile ? ValueKey(type) : null,
            autofocus: type == PeerUiType.grid,
            leadingIcon: Icon(
                type == PeerUiType.grid
                    ? Icons.grid_view_outlined
                    : Icons.view_agenda_outlined,
                size: 18),
            trailingIcon: widget.current == type
                ? const Icon(Icons.check, size: 16)
                : null,
            onPressed: () => _select(type),
            child: Text(translate(
                type == PeerUiType.grid ? 'Big tiles' : 'Small tiles')),
          ),
      ],
      builder: (context, controller, child) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true):
              controller.open,
          const SingleActivator(LogicalKeyboardKey.f10, shift: true):
              controller.open,
        },
        child: _button(context, controller.open),
      ),
    );
  }

  Widget _button(BuildContext context, VoidCallback? showSizes) {
    final grid = widget.type == PeerUiType.grid;
    final selected = widget.current == widget.type ||
        (grid && widget.current == PeerUiType.tile);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final accent = Stage1HomeStyle.accent(context);
    final radius = BorderRadius.circular(5);
    final label = translate(switch (selected ? widget.current : widget.type) {
      PeerUiType.grid => 'Big tiles',
      PeerUiType.tile => 'Small tiles',
      PeerUiType.list => 'List',
    });
    final hint =
        translate('Connect') == '连接' ? '右键或长按切换卡片大小' : translate('Change view');
    return Tooltip(
      message: showSizes == null ? label : '$label · $hint (Alt+↓)',
      triggerMode: TooltipTriggerMode.manual,
      child: Semantics(
        button: true,
        selected: selected,
        enabled: !widget.fixed,
        child: Transform.translate(
          offset: Offset(0, _pressed && !reduce ? 1 : 0),
          child: AnimatedContainer(
            duration: reduce ? Duration.zero : Stage1HomeStyle.interaction,
            curve: Curves.ease,
            width: 31,
            height: 28,
            decoration: BoxDecoration(
              color: selected
                  ? Stage1HomeStyle.surface(context)
                  : _hovered
                      ? widget.hover
                      : Colors.transparent,
              borderRadius: radius,
              boxShadow: [
                if (selected)
                  const BoxShadow(
                      color: Color(0x1618254b),
                      offset: Offset(0, 1),
                      blurRadius: 5),
              ],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: radius,
                focusColor: accent.withOpacity(.18),
                hoverColor: Colors.transparent,
                highlightColor: Colors.transparent,
                splashFactory: NoSplash.splashFactory,
                onHighlightChanged: (value) => setState(() => _pressed = value),
                onHover: (value) => setState(() => _hovered = value),
                onTap: widget.fixed
                    ? null
                    : widget.current == PeerUiType.grid && grid
                        ? showSizes
                        : () => _select(widget.type),
                onSecondaryTap: showSizes,
                onLongPress: showSizes,
                child: Center(
                    child: _glyph(
                        grid
                            ? 'M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h7v7h-7z'
                            : 'M3 5h2m4 0h12M3 12h2m4 0h12M3 19h2m4 0h12',
                        selected ? accent : widget.sub)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
