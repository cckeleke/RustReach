import 'package:flutter/material.dart';

import '../../common.dart' show translate, isDesktop, isWeb;
import '../../common/formatter/id_formatter.dart';
import 'stage1_device_art.dart';
import 'stage1_home_style.dart';
import 'stage1_peer_status.dart';

class Stage1WaitAccept extends StatelessWidget {
  const Stage1WaitAccept(
      {super.key,
      required this.peerId,
      required this.alias,
      required this.file,
      required this.message});
  final String peerId, alias, message;
  final bool file;

  // A connection address can also include routing options and a server key.
  static bool supports(String id) => RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id) || isStage1DirectIp(id);

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    final desktop = isDesktop && !isWeb;
    final accent = Stage1HomeStyle.accent(context);
    final zh = translate('Permissions') == '权限';
    final title = zh
        ? (file ? '申请传输文件' : '等待对方确认')
        : translate(file ? 'Transfer file' : 'Control Remote Desktop');
    return SizedBox(
        width: 368,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: desktop ? Theme.of(context).dialogTheme.titleTextStyle : styles.titleLarge
                    ?.copyWith(fontSize: 19, fontWeight: FontWeight.w600)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: desktop ? Stage1HomeStyle.insetPanel(context) : Stage1HomeStyle.panel(context)
                  .copyWith(color: Stage1HomeStyle.canvas(context)),
              child: Row(children: [
                SizedBox(
                    width: 62,
                    height: 46,
                    child: Stage1DeviceArt(peerId: peerId, thumbnail: true)),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      if (alias.trim().isNotEmpty)
                        Text(alias,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: styles.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600)),
                      Text(formatID(peerId),
                          textDirection: TextDirection.ltr,
                          style: alias.trim().isEmpty
                              ? styles.titleMedium
                              : styles.bodyMedium),
                    ])),
              ]),
            ),
            const SizedBox(height: 16),
            if (!MediaQuery.disableAnimationsOf(context)) ...[
              ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                      color: accent, backgroundColor: accent.withOpacity(.13))),
              const SizedBox(height: 12),
            ],
            Text(message, style: styles.bodyMedium),
          ],
        ));
  }
}
