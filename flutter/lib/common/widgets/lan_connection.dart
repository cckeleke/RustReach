import 'dart:math' as math;
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../desktop/widgets/stage1_home_style.dart';

// Windows touch keyboards may enter Chinese punctuation in a numeric address.
String normalizeLanInput(String input) {
  final value =
      input.replaceAll('。', '.').replaceAll('．', '.').replaceAll('：', ':');
  final match =
      RegExp(r'^(\d{1,3}(?:\.\d{1,3}){3})(?::(\d{1,5}))?$').firstMatch(value);
  if (match == null || match[1]!.split('.').any((s) => int.parse(s) > 255))
    return input;
  final port = int.parse(match[2] ?? '21118');
  return port > 0 && port <= 65535 ? value : input;
}

// Only accept the native scan's ephemeral IPv4 hints for this exact card.
List<String> lanTargets(String data, String id, String host) {
  if (host.isEmpty || data.isEmpty) return [];
  try {
    final peers = jsonDecode(data);
    if (peers is! List) return [];
    for (final peer in peers) {
      if (peer is! Map || peer['id'] != id || peer['hostname'] != host) {
        continue;
      }
      final value = peer['lan_ipv4'];
      if (value is! String) return [];
      return validLanAddresses(value);
    }
  } on FormatException {
    return [];
  }
  return [];
}

List<String> validLanAddresses(String value) {
  return value
      .split(',')
      .where((ip) {
        final parts = ip.split('.');
        if (parts.length != 4) return false;
        final n = parts.map((v) => int.tryParse(v) ?? -1).toList();
        if (n.join('.') != ip || n.any((v) => v < 0 || v > 255)) {
          return false;
        }
        return n[0] == 10 ||
            n[0] == 192 && n[1] == 168 ||
            n[0] == 172 && n[1] >= 16 && n[1] <= 31 ||
            n[0] == 169 && n[1] == 254;
      })
      .toSet()
      .take(4)
      .toList();
}

// Only serialize local preflight. Permission is always decided by the incoming window.
class LanSwitchGate {
  final _checking = <Object>{};

  Future<void> request(Object session, Future<bool> Function() ready,
      Future<void> Function() send) async {
    if (!_checking.add(session)) return;
    try {
      if (await ready()) await send();
    } finally {
      _checking.remove(session);
    }
  }
}

bool isLanSwitchTarget(String id) {
  final parts = id.split(':');
  if (parts.length > 2 || validLanAddresses(parts.first).singleOrNull != parts.first) {
    return false;
  }
  if (parts.length == 1) return true;
  final port = int.tryParse(parts.last);
  return RegExp(r'^[0-9]{1,5}$').hasMatch(parts.last) &&
      port != null && port > 0 && port <= 65535;
}

bool lanSwitchReceiverReady(String enabled, String port) =>
    enabled == 'Y' && (port.isEmpty || port == '0' || port == '21118');

bool matchesShownLanAddress(String? shown, List<String> recent) =>
    shown != null && recent.length == 1 && recent.single == shown;

Future<String?> chooseLanTarget(
  BuildContext context, {
  required String id,
  required String host,
  required bool zh,
  required List<String> addresses,
  Future<List<String>> Function()? refresh,
}) {
  var pending = addresses.isEmpty ? refresh?.call() : null;
  final box = context.findRenderObject() as RenderBox;
  final overlay =
      Navigator.of(context).overlay!.context.findRenderObject() as RenderBox;
  final anchor = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
  return showGeneralDialog<String>(
    context: context,
    useRootNavigator: false,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: Stage1HomeStyle.duration(context),
    pageBuilder: (dialog, animation, secondary) => CustomSingleChildLayout(
      delegate: _LanPlacement(anchor, MediaQuery.viewInsetsOf(dialog).bottom),
      child: Material(
        key: const ValueKey('lan-card-options'),
        elevation: 6,
        shadowColor: const Color(0x55222d56),
        color: Stage1HomeStyle.surface(dialog),
        shape: RoundedRectangleBorder(
          side: BorderSide(color: Stage1HomeStyle.line(dialog)),
          borderRadius: BorderRadius.circular(Stage1HomeStyle.radius),
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: StatefulBuilder(
              builder: (context, update) => FutureBuilder<List<String>>(
                  future: pending,
                  builder: (context, snapshot) {
                    final busy =
                        snapshot.connectionState == ConnectionState.waiting;
                    final choices = pending == null
                        ? addresses
                        : busy
                            ? const <String>[]
                            : snapshot.data ?? const <String>[];
                    return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [
                            Icon(Icons.computer_rounded,
                                size: 19,
                                color: Stage1HomeStyle.accent(context)),
                            const SizedBox(width: 9),
                            Expanded(
                                child: Text(host.isEmpty ? 'ID  $id' : host,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600))),
                            if (refresh != null && !busy)
                              IconButton(
                                  tooltip: zh ? '刷新地址' : 'Refresh address',
                                  onPressed: () => update(() {
                                        pending = refresh();
                                      }),
                                  icon: const Icon(Icons.refresh_rounded,
                                      size: 19)),
                          ]),
                          const SizedBox(height: 6),
                          Text(
                              busy
                                  ? (zh
                                      ? '正在查找这台设备…'
                                      : 'Looking for this device…')
                                  : choices.isEmpty
                                      ? (zh
                                          ? '暂未找到直连地址，请刷新或使用设备 ID。'
                                          : 'No local address. Refresh or use the device ID.')
                                      : (zh
                                          ? '核对地址后请求对方同意。直连无端到端加密，仅限可信网络。'
                                          : 'Check the address before requesting approval. Direct IP has no end-to-end encryption. Use a trusted network only.'),
                              style:
                                  const TextStyle(fontSize: 13, height: 1.5)),
                          for (final ip in choices)
                            Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: ElevatedButton(
                                    style:
                                        Stage1HomeStyle.primaryButton(context),
                                    onPressed: () => Navigator.pop(dialog, ip),
                                    child: Text(
                                        zh ? '直连  $ip' : 'Connect to $ip'))),
                          Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              children: [
                                Tooltip(
                                    message: 'ID  $id',
                                    child: TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dialog, id),
                                        child: Text(
                                            zh ? '使用设备 ID' : 'Use device ID'))),
                                TextButton(
                                    autofocus: true,
                                    onPressed: () => Navigator.pop(dialog),
                                    child: Text(zh ? '取消' : 'Cancel')),
                              ]),
                        ]);
                  })),
        ),
      ),
    ),
  );
}

// Keep confirmation on the originating card, including near window edges.
class _LanPlacement extends SingleChildLayoutDelegate {
  const _LanPlacement(this.anchor, this.bottom);
  final Rect anchor;
  final double bottom;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final available =
        constraints.deflate(EdgeInsets.fromLTRB(8, 8, 8, 8 + bottom));
    return BoxConstraints.tightFor(
            width: anchor.width.clamp(320.0, 440.0).toDouble())
        .enforce(available.loosen());
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
      anchor.left
          .clamp(8.0, math.max(8.0, size.width - childSize.width - 8))
          .toDouble(),
      (anchor.bottom - childSize.height)
          .clamp(
              8.0, math.max(8.0, size.height - bottom - childSize.height - 8))
          .toDouble());

  @override
  bool shouldRelayout(_LanPlacement oldDelegate) =>
      anchor != oldDelegate.anchor || bottom != oldDelegate.bottom;
}
