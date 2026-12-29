import 'package:flutter/material.dart';

class SessionTool {
  const SessionTool(this.id, this.label, this.icon, {this.run, this.page});
  final String id, label;
  final IconData icon;
  final VoidCallback? run;
  final Future<Widget> Function(VoidCallback close)? page;
}

class SessionMenu extends StatefulWidget {
  const SessionMenu(
      {super.key,
      required this.zh,
      required this.tools,
      required this.disconnect,
      required this.favorite,
      required this.pin});
  final bool zh;
  final List<SessionTool> Function() tools;
  final VoidCallback disconnect;
  final String favorite;
  final ValueChanged<String> pin;

  @override
  State<SessionMenu> createState() => _SessionMenuState();
}

class _SessionMenuState extends State<SessionMenu> {
  double x = 1, y = .35;
  bool active = false;

  Future<void> open() async {
    if (active) return;
    active = true;
    try {
      final tools = widget.tools();
      final selected = await showGeneralDialog<VoidCallback>(
        context: context,
        useRootNavigator: false,
        barrierDismissible: true,
        barrierLabel:
            MaterialLocalizations.of(context).modalBarrierDismissLabel,
        barrierColor: Colors.black26,
        transitionDuration: const Duration(milliseconds: 180),
        transitionBuilder: (_, animation, __, child) => SlideTransition(
            position: Tween(begin: const Offset(1, 0), end: Offset.zero)
                .animate(CurvedAnimation(
                    parent: animation, curve: Curves.easeOutCubic)),
            child: child),
        pageBuilder: (_, __, ___) => _Panel(menu: widget, tools: tools),
      );
      if (mounted) selected?.call();
    } finally {
      active = false;
    }
  }

  @override
  Widget build(BuildContext context) =>
      SafeArea(child: LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - 48).clamp(1.0, double.infinity);
        final h = (box.maxHeight - 48).clamp(1.0, double.infinity);
        return Stack(children: [
          Positioned(
              left: x * w,
              top: y * h,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (d) => setState(() {
                  x = (x + d.delta.dx / w).clamp(0.0, 1.0);
                  y = (y + d.delta.dy / h).clamp(0.0, 1.0);
                }),
                onPanEnd: (_) => setState(() => x = x < .5 ? 0 : 1),
                child: Material(
                    color: Theme.of(context).colorScheme.primary.withAlpha(209),
                    shape: const CircleBorder(),
                    child: IconButton(
                        constraints: const BoxConstraints.tightFor(
                            width: 48, height: 48),
                        tooltip: widget.zh ? '会话菜单' : 'Session menu',
                        color: Theme.of(context).colorScheme.onPrimary,
                        icon: const Icon(Icons.tune_rounded),
                        onPressed: open)),
              )),
        ]);
      }));
}

class _Panel extends StatefulWidget {
  const _Panel({required this.menu, required this.tools});
  final SessionMenu menu;
  final List<SessionTool> tools;
  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  SessionTool? current;
  Future<Widget>? content;
  late String favorite = widget.menu.favorite;
  bool get zh => widget.menu.zh;
  void close() {
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  void back() => setState(() {
        current = null;
        content = null;
      });
  void select(SessionTool tool) {
    if (tool.page == null) {
      Navigator.pop(context, tool.run);
    } else {
      setState(() {
        current = tool;
        content = tool.page!(close);
      });
    }
  }

  Widget home(ColorScheme colors) {
    final tools = widget.tools.toList();
    final index = tools.indexWhere((t) => t.id == favorite);
    if (index > 0) tools.insert(0, tools.removeAt(index));
    final shortcuts = tools
        .where((t) =>
            const {'keyboard', 'chat', 'capture', 'android'}.contains(t.id) &&
            t.id != favorite)
        .toList();
    tools.removeWhere(shortcuts.contains);
    Widget row(SessionTool t) => ListTile(
          contentPadding: const EdgeInsets.only(left: 12),
          minLeadingWidth: 24,
          horizontalTitleGap: 12,
          leading: Icon(t.icon, color: colors.primary),
          title: Text(t.label),
          trailing: IconButton(
              tooltip: t.id == favorite
                  ? (zh ? '取消置顶' : 'Unpin')
                  : (zh ? '置顶' : 'Pin to top'),
              icon: Icon(
                  t.id == favorite
                      ? Icons.push_pin_rounded
                      : Icons.push_pin_outlined,
                  size: 18,
                  color: t.id == favorite ? colors.primary : colors.outline),
              onPressed: () {
                setState(() => favorite = t.id == favorite ? '' : t.id);
                widget.menu.pin(favorite);
              }),
          onTap: () => select(t),
        );
    return Column(children: [
      if (index >= 0) row(tools.first),
      if (shortcuts.isNotEmpty)
        Row(children: [
          for (final t in shortcuts)
            Expanded(
                child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
                    child: Material(
                        color: colors.primary.withAlpha(18),
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => select(t),
                            onLongPress: () {
                              setState(() => favorite = t.id);
                              widget.menu.pin(t.id);
                            },
                            child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 10, horizontal: 2),
                                child: Column(children: [
                                  Icon(t.icon, color: colors.primary),
                                  const SizedBox(height: 4),
                                  Text(
                                      zh
                                          ? const {
                                              'keyboard': '键盘',
                                              'chat': '聊天',
                                              'capture': '截图',
                                              'android': '导航'
                                            }[t.id]!
                                          : t.label,
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium)
                                ])))))),
        ]),
      for (final t in tools)
        if (t.id != favorite) row(t),
      const Divider(),
      ListTile(
          leading: Icon(Icons.logout_rounded, color: colors.error),
          title: Text(zh ? '断开连接' : 'Disconnect',
              style: TextStyle(color: colors.error)),
          onTap: () => Navigator.pop(context, widget.menu.disconnect)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    final width = (size.width * (size.width > size.height ? .36 : .84))
        .clamp(320.0, 420.0)
        .clamp(0.0, size.width);
    return PopScope(
        canPop: current == null,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && current != null) back();
        },
        child: Align(
            alignment: Alignment.centerRight,
            child: Material(
              color: colors.surface,
              elevation: 8,
              borderRadius:
                  const BorderRadius.horizontal(left: Radius.circular(22)),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                  minimum: EdgeInsets.only(
                      bottom: MediaQuery.viewInsetsOf(context).bottom),
                  child: SizedBox(
                      width: width,
                      child: Column(children: [
                        Row(children: [
                          if (current != null)
                            BackButton(onPressed: back)
                          else
                            const SizedBox(width: 20),
                          Expanded(
                              child: Text(
                                  current?.label ??
                                      (zh ? '会话菜单' : 'Session menu'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      Theme.of(context).textTheme.titleMedium)),
                          CloseButton(onPressed: close),
                        ]),
                        const Divider(height: 1),
                        Expanded(
                            child: SingleChildScrollView(
                          key: ValueKey(current?.id),
                          padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
                          child: current == null
                              ? home(colors)
                              : FutureBuilder<Widget>(
                                  future: content,
                                  builder: (_, snap) {
                                    if (snap.hasError) {
                                      return TextButton(
                                          onPressed: () => select(current!),
                                          child:
                                              Text(zh ? '加载失败，重试' : 'Retry'));
                                    }
                                    return snap.data ??
                                        const LinearProgressIndicator();
                                  }),
                        )),
                      ]))),
            )));
  }
}
