import 'package:flutter/material.dart';

import '../../common.dart' show isDesktop, isWeb;
import 'stage1_home_style.dart';

String connectionFailureHint(String raw) {
  final lower = raw.toLowerCase();
  if (lower.contains('target device is offline or does not exist') ||
      raw == 'Remote desktop is offline' || raw == 'ID does not exist') {
    return '设备 ID 未找到或已离线。同一网络下，请打开局域网，刷新地址后选择直连。';
  }
  final endpoint = RegExp(
      r'^Failed to connect to ((?:\d{1,3}\.){3}\d{1,3}(?::\d+)?)(?:$|: )')
      .firstMatch(raw)?[1];
  if (endpoint != null) {
    if (lower.contains('10061') || lower.contains('connection refused')) {
      return '$endpoint 拒绝了连接。请对方确认已开启接收远控和 IP 直连，并核对端口。';
    }
    final timedOut = lower.contains('timed out') || lower.contains('10060') ||
        lower.contains('deadline has elapsed') || lower.contains('超时');
    final reason = timedOut ? '连接 $endpoint 超时' : '未能连到 $endpoint';
    final local = RegExp(r'^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|169\.254\.)')
        .hasMatch(endpoint);
    if (local) {
      return '$reason。请核对双方是否在同一网络。若地址正确，请在被控电脑打开“设置 → 安全”，开启 IP 直连后点“检查局域网连接”。';
    }
    return '$reason。请核对目标地址、端口和对方的接收状态。';
  }
  return '';
}

/// Ordinary Windows connection-error content; actions remain in msgBox.
class Stage1ConnectionErrorContent extends StatelessWidget {
  const Stage1ConnectionErrorContent({
    super.key,
    required this.title,
    required this.message,
  });

  final String title;
  final Widget message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final desktop = isDesktop && !isWeb;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 500),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.error_outline_rounded,
                color: theme.colorScheme.error, size: desktop ? 22 : 30),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title,
                  style: desktop ? theme.dialogTheme.titleTextStyle : theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
            ),
          ]),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: desktop ? Stage1HomeStyle.insetPanel(context) : BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withOpacity(.45),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: theme.dividerColor.withOpacity(.5)),
            ),
            child: DefaultTextStyle(
              style: theme.textTheme.bodyMedium!,
              child: SelectionArea(child: message),
            ),
          ),
        ],
      ),
    );
  }
}
