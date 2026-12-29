import 'package:flutter/material.dart';

import 'stage1_toolbar_style.dart';

class Stage1StreamResolution extends StatefulWidget {
  const Stage1StreamResolution(
      {super.key,
      this.touch = false,
      required this.zh,
      required this.read,
      required this.write});
  final bool touch;
  final bool zh;
  final Future<String> Function() read;
  final Future<void> Function(int) write;

  @override
  State<Stage1StreamResolution> createState() => _StreamResolutionState();
}

class _StreamResolutionState extends State<Stage1StreamResolution> {
  int? selected;
  bool saving = false;
  bool readFailed = false;
  bool writeFailed = false;
  static const edges = [0, 1440, 1080, 720, 540];

  @override
  void initState() {
    super.initState();
    loadSelection();
  }

  Future<void> loadSelection() async {
    if (readFailed) setState(() => readFailed = false);
    int? edge;
    try {
      edge = int.tryParse(await widget.read());
    } catch (_) {
      // Closing a session can invalidate a pending bridge call.
    }
    if (!mounted) return;
    setState(() {
      selected = edges.contains(edge) ? edge : null;
      readFailed = selected == null;
    });
  }

  Future<void> choose(int edge) async {
    if (!mounted || saving || selected == null || selected == edge) return;
    setState(() {
      saving = true;
      writeFailed = false;
    });
    try {
      await widget.write(edge);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          writeFailed = true;
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      selected = edge;
      saving = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = widget.zh;
    return SizedBox(
        width: widget.touch ? double.infinity : 256,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(zh ? '传输分辨率 · 不改变对方桌面' : 'Stream resolution only',
                style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 6),
            Wrap(spacing: 4, runSpacing: 4, children: [
              for (final edge in edges)
                if (widget.touch)
                  ChoiceChip(
                    label:
                        Text(edge == 0 ? (zh ? '原始' : 'Native') : '${edge}P'),
                    selected: selected == edge,
                    showCheckmark: false,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onSelected:
                        selected == null || saving ? null : (_) => choose(edge),
                  )
                else
                  Semantics(
                      selected: selected == edge,
                      // Apply the lock on tap, before the next frame. MenuItemButton
                      // otherwise schedules activation after a pending write can finish.
                      child: TextButton(
                        style: Stage1ToolbarStyle.button(context,
                                active: selected == edge)
                            .copyWith(
                                minimumSize:
                                    const WidgetStatePropertyAll(Size(74, 34)),
                                alignment: Alignment.center,
                                padding: const WidgetStatePropertyAll(
                                    EdgeInsets.symmetric(horizontal: 8))),
                        onPressed: selected == null || saving
                            ? null
                            : () => choose(edge),
                        child: Text(
                            edge == 0 ? (zh ? '原始' : 'Native') : '${edge}P'),
                      )),
            ]),
            if (readFailed)
              TextButton.icon(
                onPressed: loadSelection,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(zh ? '重新读取' : 'Retry loading'),
              ),
            if (writeFailed)
              Text(zh ? '切换失败，请重新选择' : 'Switch failed. Select again.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 4),
            Text(
                zh
                    ? '仅本次会话，多人观看时使用原始分辨率'
                    : 'Session only. Shared viewing uses native resolution.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ));
  }
}
