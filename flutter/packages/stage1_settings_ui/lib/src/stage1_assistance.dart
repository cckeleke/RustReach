import 'package:flutter/material.dart';

import 'stage1_home_shell.dart';
import 'stage1_home_style.dart';

class Stage1Assistance extends StatelessWidget {
  const Stage1Assistance({
    super.key,
    required this.localize,
    required this.id,
    required this.password,
    required this.onCopyId,
    required this.onOpenDevices,
    this.onCopyPassword,
    this.onRefresh,
    this.onEdit,
    this.onSettings,
  });

  final String Function(String) localize;
  final TextEditingController id, password;
  final VoidCallback onCopyId, onOpenDevices;
  final VoidCallback? onCopyPassword, onRefresh, onEdit, onSettings;

  @override
  Widget build(BuildContext context) {
    final zh = localize('Connect') == '连接';
    final heading = Theme.of(context)
        .textTheme
        .titleMedium
        ?.copyWith(fontSize: 16, fontWeight: FontWeight.w600);
    final copy = localize('Copy');
    final passwordLabel = localize('One-time Password');
    return _HomePageBody(
      title: zh ? '远程协助' : localize('Remote control'),
      children: [
        _Card(children: [
          Row(children: [
            Expanded(
                child: Text(zh ? '让别人帮我' : localize('Your Desktop'),
                    style: heading)),
            if (onSettings != null)
              Stage1HomeIconButton(
                  icon: Icons.settings_outlined,
                  tooltip: localize('Settings'),
                  onPressed: onSettings!),
          ]),
          const SizedBox(height: 4),
          Text(localize('desk_tip')),
          const Divider(height: 30),
          Text(zh ? '本机 ID' : localize('ID')),
          _IdentityLine(
              controller: id,
              copyLabel: '$copy ID',
              generatingLabel: localize('Generating ...'),
              onCopy: onCopyId),
          if (onCopyPassword != null ||
              onEdit != null ||
              onRefresh != null) ...[
            const Divider(height: 30),
            Text(passwordLabel),
            _IdentityLine(
                controller: onCopyPassword == null ? null : password,
                copyLabel: '$copy $passwordLabel',
                generatingLabel: localize('Generating ...'),
                onCopy: onCopyPassword,
                actions: [
                  if (onRefresh != null)
                    Stage1HomeIconButton(
                        icon: Icons.refresh_rounded,
                        tooltip: localize('Refresh Password'),
                        onPressed: onRefresh!),
                  if (onEdit != null)
                    Stage1HomeIconButton(
                        icon: Icons.edit_outlined,
                        tooltip: localize('Change Password'),
                        onPressed: onEdit!),
                ]),
          ],
        ]),
        const SizedBox(height: 22),
        _Card(children: [
          Row(children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(zh ? '帮助别人' : localize('Control Remote Desktop'),
                      style: heading),
                  if (zh) ...[
                    const SizedBox(height: 4),
                    const Text('使用对方的设备 ID 发起临时连接。')
                  ],
                ])),
            const SizedBox(width: 12),
            Flexible(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Stage1HomeStyle.accent(context),
                    side: BorderSide(color: Theme.of(context).dividerColor),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    minimumSize: const Size(0, 38),
                    visualDensity: VisualDensity.standard,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: onOpenDevices,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                  label: Text(zh ? '输入 ID' : localize('Enter Remote ID')),
                ),
              ),
            ),
          ]),
        ]),
      ],
    );
  }
}

class _IdentityLine extends StatelessWidget {
  const _IdentityLine(
      {required this.controller,
      required this.copyLabel,
      required this.onCopy,
      this.generatingLabel,
      this.actions = const []});

  final TextEditingController? controller;
  final String copyLabel;
  final String? generatingLabel;
  final VoidCallback? onCopy;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final source = controller;
    final body = Theme.of(context).textTheme.bodyLarge;
    if (source == null)
      return Row(children: [const Expanded(child: Text('-')), ...actions]);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: source,
      builder: (context, value, _) {
        final canCopy = value.text.trim().isNotEmpty &&
            value.text != '-' &&
            value.text != generatingLabel;
        return Row(children: [
          Expanded(
              child: GestureDetector(
            onDoubleTap: canCopy ? onCopy : null,
            child: TextField(
              controller: source,
              readOnly: true,
              decoration: const InputDecoration(
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 6)),
              style: TextStyle(
                  fontSize: 25,
                  height: 1.5,
                  fontFamily: 'Segoe UI',
                  fontFamilyFallback: [
                    if (body?.fontFamily != null) body!.fontFamily!,
                    ...?body?.fontFamilyFallback,
                  ],
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1),
            ),
          )),
          if (canCopy && onCopy != null)
            Stage1HomeIconButton(
                icon: Icons.copy_rounded,
                tooltip: copyLabel,
                onPressed: onCopy!),
          ...actions,
        ]);
      },
    );
  }
}

class Stage1Installation extends StatelessWidget {
  const Stage1Installation(
      {super.key,
      required this.title,
      required this.message,
      required this.actionLabel,
      required this.onInstall,
      this.compact = false});

  final String title, message, actionLabel;
  final VoidCallback onInstall;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final card = _Card(children: [
      if (compact) ...[
        Semantics(
            header: true,
            child: Text(title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700))),
        const SizedBox(height: 8),
      ],
      Text(message, style: const TextStyle(height: 1.6)),
      const SizedBox(height: 18),
      ElevatedButton.icon(
          style: Stage1HomeStyle.primaryButton(context).copyWith(
            minimumSize: const WidgetStatePropertyAll(Size(0, 38)),
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: onInstall,
          icon: const Icon(Icons.install_desktop_rounded, size: 18),
          label: Text(actionLabel)),
    ]);
    return compact
        ? Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: card)
        : _HomePageBody(title: title, children: [card]);
  }
}

class _HomePageBody extends StatelessWidget {
  const _HomePageBody({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final padding = size.width <= 720
        ? 15.0
        : (size.width * .0265).clamp(21.0, 38.0).toDouble();
    return SingleChildScrollView(
      primary: false,
      padding: EdgeInsets.fromLTRB(padding,
          size.width <= 1100 || size.height <= 780 ? 20 : 26, padding, 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
            header: true,
            child: Text(title,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontSize: 26,
                    height: 36 / 26,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.5))),
        const SizedBox(height: 22),
        ...children,
      ]),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: Stage1HomeStyle.panel(context),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );
}
