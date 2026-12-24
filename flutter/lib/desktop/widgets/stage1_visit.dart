import 'package:flutter/material.dart';

import 'stage1_home_style.dart';
import 'stage1_settings_panel.dart';

class Stage1VisitPermission extends StatelessWidget {
  const Stage1VisitPermission(
      {super.key,
      required this.label,
      required this.enabled,
      required this.common,
      required this.onChanged});
  final String label;
  final bool enabled, common;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(
                  child: Text(label,
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(fontSize: 13))),
              SizedBox(
                  height: 36,
                  child: Stage1SettingSwitch(
                      value: enabled, onChanged: onChanged)),
            ])),
      );
}

class Stage1VisitPanel extends StatefulWidget {
  const Stage1VisitPanel(
      {super.key, required this.permissions, required this.localize});
  final List<Stage1VisitPermission> permissions;
  final String Function(String) localize;

  @override
  State<Stage1VisitPanel> createState() => _Stage1VisitPanelState();
}

class _Stage1VisitPanelState extends State<Stage1VisitPanel> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = widget.localize;
    final other = widget.permissions.where((p) => !p.common);
    final zh = t('Permissions') == '权限';
    final enabled = other
        .where((p) => p.enabled)
        .map((p) => zh ? p.label.replaceFirst(RegExp(r'^允许'), '') : p.label);
    final heading = zh ? '其他权限' : t('More');
    final summary = enabled.isEmpty
        ? (zh ? '均未开启' : t('Off'))
        : (zh ? '已开启：' : '${t('On')}: ') + enabled.join(zh ? '、' : ', ');
    final accent = Stage1HomeStyle.accent(context);
    return Theme(
        data: theme.copyWith(
            switchTheme: theme.switchTheme.copyWith(
          thumbColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.disabled)
                  ? Colors.white70
                  : Colors.white),
          trackColor: WidgetStateProperty.resolveWith((states) {
            final color = states.contains(WidgetState.selected)
                ? accent
                : const Color(0xff99a4b5);
            return states.contains(WidgetState.disabled)
                ? color.withOpacity(.5)
                : color;
          }),
        )),
        child: Container(
          margin: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          decoration: Stage1HomeStyle.panel(context),
          clipBehavior: Clip.antiAlias,
          child: Material(
              color: Colors.transparent,
              child: SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                          padding: const EdgeInsets.fromLTRB(12, 3, 12, 3),
                          child: Text(t('Permissions'),
                              style: theme.textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600))),
                      ...widget.permissions.where((p) => p.common),
                      if (other.isNotEmpty) ...[
                        const Divider(height: 1, indent: 12, endIndent: 12),
                        Semantics(
                            button: true,
                            expanded: expanded,
                            child: InkWell(
                              onTap: () => setState(() => expanded = !expanded),
                              child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 8),
                                  child: Row(children: [
                                    Expanded(
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                          Text(heading,
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600)),
                                          if (!expanded)
                                            Text(summary,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                        fontSize: 12,
                                                        height: 1.45,
                                                        color: theme.colorScheme
                                                            .onSurfaceVariant)),
                                        ])),
                                    Icon(
                                        expanded
                                            ? Icons.expand_less
                                            : Icons.expand_more,
                                        size: 20),
                                  ])),
                            )),
                        if (expanded) ...other,
                      ],
                    ]),
              )),
        ));
  }
}
