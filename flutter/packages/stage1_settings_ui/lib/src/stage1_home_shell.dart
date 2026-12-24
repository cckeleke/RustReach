import 'package:flutter/material.dart';

import 'stage1_home_style.dart';
import 'stage1_nav_icon.dart';

Color _secondary(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xffbdc6d7)
        : const Color(0xff626d83);

/// Local ink keeps hover, keyboard focus and press inside the icon's small box.
class Stage1HomeIconButton extends StatelessWidget {
  const Stage1HomeIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 18,
    this.width = 32,
    this.height = 32,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final double size, width, height;

  @override
  Widget build(BuildContext context) {
    final accent = Stage1HomeStyle.accent(context);
    final radius = BorderRadius.circular(6);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            borderRadius: radius,
            splashFactory: NoSplash.splashFactory,
            hoverColor: accent.withOpacity(.10),
            focusColor: accent.withOpacity(.16),
            highlightColor: accent.withOpacity(.20),
            child: SizedBox(
                width: width,
                height: height,
                child: Icon(icon, size: size, color: _secondary(context))),
          ),
        ),
      ),
    );
  }
}

class Stage1HomeShell extends StatefulWidget {
  const Stage1HomeShell(
      {super.key,
      required this.navigation,
      required this.identity,
      required this.content,
      required this.footer});

  final List<Widget> navigation;
  final Widget identity;
  final Widget content;
  final List<Widget> footer;

  @override
  State<Stage1HomeShell> createState() => _Stage1HomeShellState();
}

class _Stage1HomeShellState extends State<Stage1HomeShell> {
  bool _compact = false;
  bool _overlay = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final width = box.maxWidth;
        final narrow = width <= 850;
        final small = width <= 550;
        final reduced = width <= 1100 || box.maxHeight <= 780;
        final overlay = narrow && _overlay;
        final folded = narrow ? !overlay : _compact;
        final railWidth = narrow
            ? (small ? 47.0 : 62.0)
            : folded
                ? 68.0
                : width <= 960
                    ? 167.0
                    : reduced
                        ? 181.0
                        : 202.0;
        final inset = small
            ? 6.0
            : reduced
                ? 9.0
                : 12.0;
        final dark = Theme.of(context).brightness == Brightness.dark;
        final strings = MaterialLocalizations.of(context);
        void toggle() => setState(() {
              _overlay = narrow && !overlay;
              _compact = !narrow && !folded;
            });

        Widget item(Widget child) {
          if (child is Divider) {
            return const FractionallySizedBox(
              widthFactor: .88,
              child:
                  Divider(height: 21, thickness: 1, color: Color(0x328e99b6)),
            );
          }
          if (overlay && child is Stage1HomeNav && child.onTap != null) {
            return Stage1HomeNav(
                icon: child.icon,
                label: child.label,
                selected: child.selected,
                onTap: () {
                  toggle();
                  child.onTap!();
                });
          }
          return child;
        }

        final railColor =
            dark ? const Color(0xff202430) : const Color(0xffebf1fc);
        return Stack(fit: StackFit.expand, children: [
          ColoredBox(color: railColor),
          // Keep the connection form mounted when the rail changes width.
          Padding(
            padding: EdgeInsets.only(left: railWidth),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (folded)
                    ConstrainedBox(
                      constraints:
                          BoxConstraints(maxHeight: box.maxHeight * .35),
                      child: SingleChildScrollView(
                        primary: false,
                        child: Column(children: [
                          for (final entry in widget.footer)
                            if (entry is! Stage1HomeNav) entry,
                        ]),
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  Expanded(
                    child: Container(
                      foregroundDecoration: BoxDecoration(
                        border: Border.all(
                            color: dark
                                ? const Color(0xff292e3c)
                                : const Color(0xffe5e9f4)),
                        borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(14)),
                      ),
                      decoration: BoxDecoration(
                        color: Stage1HomeStyle.canvas(context),
                        borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(14)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: widget.content,
                    ),
                  ),
                ]),
          ),
          if (overlay)
            ModalBarrier(
                onDismiss: toggle, semanticsLabel: strings.closeButtonTooltip),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: overlay ? 192 : railWidth,
            child: Material(
              elevation: overlay ? 8 : 0,
              color: overlay
                  ? (dark ? const Color(0xff1b1e27) : const Color(0xfffafbfe))
                  : railColor,
              child: SingleChildScrollView(
                primary: false,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                        inset, small ? 6 : 12, inset, small ? 6 : 16),
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Align(
                                  alignment: folded
                                      ? Alignment.center
                                      : Alignment.centerLeft,
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                        left: folded ? 0 : 7, bottom: 12),
                                    child: Stage1HomeIconButton(
                                      width: 34,
                                      icon: Icons.menu_rounded,
                                      onPressed: toggle,
                                      tooltip: folded
                                          ? strings.openAppDrawerTooltip
                                          : strings.expandedIconTapHint,
                                    ),
                                  ),
                                ),
                                for (final entry in widget.navigation) ...[
                                  item(entry),
                                  const SizedBox(height: 5),
                                ],
                                const SizedBox(height: 15),
                              ]),
                          Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final entry in widget.footer)
                                  if (!folded || entry is Stage1HomeNav)
                                    item(entry),
                                if (folded) ...[
                                  const SizedBox(height: 5),
                                  Stage1HomeNav(
                                      icon: Icons.desktop_windows_outlined,
                                      label: 'ID',
                                      onTap: toggle),
                                ] else
                                  Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          2, 15, 2, 0),
                                      child: widget.identity),
                              ]),
                        ]),
                  ),
                ),
              ),
            ),
          ),
        ]);
      });
}

class Stage1HomeNav extends StatelessWidget {
  const Stage1HomeNav(
      {super.key,
      required this.icon,
      required this.label,
      this.selected = false,
      this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? const Color(0xff9ea6ff) : const Color(0xff5359e9);
    final color = selected
        ? accent
        : dark
            ? const Color(0xfff2f4ff)
            : const Color(0xff191f35);
    final radius = BorderRadius.circular(7);
    return Tooltip(
      message: label,
      child: Semantics(
        selected: selected,
        button: true,
        enabled: onTap != null,
        child: Material(
          color: selected ? accent.withOpacity(.12) : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            splashFactory: NoSplash.splashFactory,
            highlightColor: accent.withOpacity(.14),
            focusColor: accent.withOpacity(.12),
            hoverColor:
                dark ? const Color(0x18a5b4ef) : const Color(0x178395c1),
            child: LayoutBuilder(builder: (context, box) {
              final folded = box.maxWidth < 80;
              return Stack(alignment: Alignment.centerLeft, children: [
                if (selected)
                  Container(
                      width: 3,
                      height: 18,
                      decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(8))),
                Container(
                  constraints: const BoxConstraints(minHeight: 43),
                  padding: EdgeInsets.symmetric(
                      horizontal: folded
                          ? 0
                          : box.maxWidth <= 149
                              ? 10
                              : 14),
                  child: Row(
                    mainAxisAlignment: folded
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.start,
                    children: [
                      stage1NavIcon(icon, color),
                      if (!folded) ...[
                        const SizedBox(width: 13),
                        Expanded(
                            child: Text(label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 14,
                                    height: 1.5,
                                    color: color,
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.w400))),
                      ],
                    ],
                  ),
                ),
              ]);
            }),
          ),
        ),
      ),
    );
  }
}

class Stage1LocalIdentity extends StatefulWidget {
  const Stage1LocalIdentity(
      {super.key,
      required this.title,
      this.localLabel,
      this.generatingLabel,
      required this.idLabel,
      required this.passwordLabel,
      required this.id,
      required this.password,
      required this.copyTooltip,
      required this.refreshTooltip,
      required this.editTooltip,
      required this.onCopyId,
      this.onCopyPassword,
      this.onRefresh,
      this.onEdit});

  final String? localLabel, generatingLabel;
  final String title,
      idLabel,
      passwordLabel,
      copyTooltip,
      refreshTooltip,
      editTooltip;
  final TextEditingController id, password;
  final VoidCallback onCopyId;
  final VoidCallback? onCopyPassword, onRefresh, onEdit;

  @override
  State<Stage1LocalIdentity> createState() => _Stage1LocalIdentityState();
}

class _Stage1LocalIdentityState extends State<Stage1LocalIdentity> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    widget.password.addListener(_hide);
  }

  @override
  void didUpdateWidget(Stage1LocalIdentity oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.password != widget.password) {
      oldWidget.password.removeListener(_hide);
      widget.password.addListener(_hide);
      _open = false;
    }
    if ((widget.onCopyPassword == null) != (oldWidget.onCopyPassword == null)) {
      _open = false;
    }
  }

  @override
  void dispose() {
    widget.password.removeListener(_hide);
    super.dispose();
  }

  void _hide() {
    if (_open) setState(() => _open = false);
  }

  Widget _button(IconData icon, String tooltip, VoidCallback callback,
          {double height = 32}) =>
      Stage1HomeIconButton(
        width: 22,
        height: height,
        icon: icon,
        size: 15,
        tooltip: tooltip,
        onPressed: callback,
      );

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xfff2f4ff) : const Color(0xff191f35);
    final small =
        TextStyle(fontSize: 12, height: 1.5, color: _secondary(context));
    final hasActions = widget.onCopyPassword != null ||
        widget.onRefresh != null ||
        widget.onEdit != null;
    final showPassword = _open &&
        widget.onCopyPassword != null &&
        widget.password.text.trim().isNotEmpty &&
        widget.password.text != '-' &&
        widget.password.text != widget.generatingLabel;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
      decoration: BoxDecoration(
        color: dark ? const Color(0xb0252932) : const Color(0xb0ffffff),
        border: Border.all(color: const Color(0x3898a4be)),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          stage1NavIcon(Icons.desktop_windows_rounded, ink),
          const SizedBox(width: 7),
          Expanded(
              child: Tooltip(
                  message: widget.title,
                  child: Text(widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          fontWeight: FontWeight.bold,
                          color: ink)))),
          if (widget.localLabel != null)
            ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 47),
                child: Text(widget.localLabel!,
                    style: small,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
              child: Text(widget.idLabel,
                  style: small, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (hasActions)
            _button(_open ? Icons.visibility_off_outlined : Icons.key_rounded,
                widget.passwordLabel, () => setState(() => _open = !_open),
                height: 21),
        ]),
        if (!hasActions) const SizedBox(height: 3),
        const SizedBox(height: 3),
        Row(children: [
          Expanded(
              child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: widget.id,
            builder: (context, value, child) => Tooltip(
                message: value.text,
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(value.text,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: MediaQuery.sizeOf(context).width <= 960
                                ? 14
                                : 16,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'Segoe UI',
                            letterSpacing: .6,
                            color: ink)))),
          )),
          _button(Icons.copy_rounded, widget.copyTooltip, widget.onCopyId),
        ]),
        if (_open && hasActions) ...[
          const SizedBox(height: 6),
          Text(widget.passwordLabel, style: small),
          if (showPassword)
            GestureDetector(
                onDoubleTap: widget.onCopyPassword,
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(widget.password.text,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            letterSpacing: .5,
                            color: ink)))),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            if (showPassword)
              _button(
                  Icons.copy_rounded,
                  '${widget.copyTooltip} ${widget.passwordLabel}',
                  widget.onCopyPassword!),
            if (widget.onRefresh != null)
              _button(Icons.refresh_rounded, widget.refreshTooltip, () {
                _hide();
                widget.onRefresh!();
              }),
            if (widget.onEdit != null)
              _button(Icons.edit_outlined, widget.editTooltip, () {
                _hide();
                widget.onEdit!();
              }),
          ]),
        ],
      ]),
    );
  }
}

class Stage1HomeNotice extends StatelessWidget {
  const Stage1HomeNotice(
      {super.key,
      required this.title,
      required this.content,
      required this.children,
      this.onClose});

  final String title, content;
  final List<Widget> children;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        decoration: Stage1HomeStyle.panel(context),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 10),
            childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            title: Text(title,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            subtitle: content.isEmpty
                ? null
                : Tooltip(
                    message: content,
                    child: Text(content,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11))),
            children: [
              if (content.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(content, style: const TextStyle(fontSize: 12))),
              ...children,
              if (onClose != null)
                Align(
                    alignment: Alignment.centerRight,
                    child: Stage1HomeIconButton(
                        tooltip: MaterialLocalizations.of(context)
                            .closeButtonTooltip,
                        onPressed: onClose!,
                        icon: Icons.close)),
            ],
          ),
        ),
      );
}
