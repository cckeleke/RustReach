import 'package:flutter/material.dart';

import '../../native/direct_ip_firewall.dart'
    if (dart.library.html) '../../web/direct_ip_firewall.dart';
import 'stage1_dialog_style.dart';

class DirectIpFirewallButton extends StatefulWidget {
  const DirectIpFirewallButton({
    super.key,
    required this.readSavedPort,
    required this.enabled,
    required this.chinese,
    this.authorize = authorizeDirectIpFirewall,
    this.check = checkDirectIpListener,
  });

  final String Function() readSavedPort;
  final bool enabled;
  final bool chinese;
  final Future<int> Function(int) authorize;
  final Future<String> Function(int) check;

  @override
  State<DirectIpFirewallButton> createState() => _DirectIpFirewallButtonState();
}

class _DirectIpFirewallButtonState extends State<DirectIpFirewallButton> {
  bool _busy = false;
  String? _status;

  String _text(String english, String chinese) =>
      widget.chinese ? chinese : english;

  bool _checking = false;

  Future<void> _check() async {
    final saved = widget.readSavedPort();
    final port = saved.isEmpty ? 21118 : int.tryParse(saved);
    if (port == null || port <= 0 || port > 65535) {
      setState(() => _status = _text('Save a valid port first.', '请先保存有效端口。'));
      return;
    }
    setState(() {
      _checking = true;
      _status = null;
    });
    String result;
    try {
      result = await widget.check(port);
    } catch (_) {
      result = 'unknown';
    }
    if (!mounted) return;
    setState(() {
      _checking = false;
      if (saved != widget.readSavedPort()) {
        _status = _text('Port changed. Check again.', '端口已更改，请重新检查。');
        return;
      }
      _status = switch (result) {
        'listening' => _text(
            'Listening on TCP $port. If a trusted LAN device still times out, try authorizing LAN access here.',
            '本机正在接收 TCP $port。若同一可信网络的设备仍超时，可点“一键授权局域网访问”后重试。'),
        'stopped' => _text(
            'No listener on TCP $port. Check receiving and the saved port first.',
            '本机没有监听 TCP $port。请先在首页检查接收状态，并核对保存的端口。'),
        'other' => _text(
            'Another program is listening on TCP $port. Check for other versions first.',
            'TCP $port 由其他程序接收。请检查是否运行了其他版本。'),
        _ => _text('Could not verify the listener. No settings changed.',
            '暂时无法核实接收状态，未更改任何设置。'),
      };
    });
  }

  Future<void> _authorize() async {
    final saved = widget.readSavedPort();
    final port = saved.isEmpty ? 21118 : int.tryParse(saved);
    if (port == null || port <= 0 || port > 65535) {
      setState(() => _status = _text('Save a valid port first.', '请先保存有效端口。'));
      return;
    }
    setState(() {
      _busy = true;
      _status = null;
    });
    int result;
    try {
      result = await widget.authorize(port);
    } catch (_) {
      result = 2;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = switch (result) {
        0 => _text(
            'Firewall rule saved for TCP $port. Connection not yet tested.',
            '已保存 TCP $port 的防火墙规则，尚未测试连接。'),
        1 => _text('Authorization canceled.', '已取消授权。'),
        _ => _text(
            'Could not save the firewall rule. Check administrator access or device policy.',
            '未能保存防火墙规则，请检查管理员权限或设备策略。'),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hintStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _text(
            'Only needed if Windows Firewall blocks direct IP access. Windows asks for administrator approval. The rule applies only to this RustDesk program, the saved TCP port and local subnets. RustDesk session approval still applies.',
            '仅在 Windows 防火墙阻止 IP 直连时需要。Windows 会请求管理员授权，规则仅适用于此 RustDesk 程序、已保存的 TCP 端口和本地子网。远控仍需原有验证。',
          ),
          style: hintStyle,
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          OutlinedButton(
            onPressed: widget.enabled && !_busy && !_checking ? _check : null,
            child: Text(_checking
                ? _text('Checking…', '正在检查…')
                : _text('Check LAN access', '检查局域网连接')),
          ),
          Stage1DialogStyle(
            child: OutlinedButton(
              onPressed:
                  widget.enabled && !_busy && !_checking ? _authorize : null,
              child: Text(_busy
                  ? _text('Waiting for Windows…', '正在等待 Windows…')
                  : _text('Authorize LAN access', '一键授权局域网访问')),
            ),
          ),
        ]),
        if (_status != null) ...[
          const SizedBox(height: 6),
          Semantics(liveRegion: true, child: Text(_status!, style: hintStyle)),
        ],
      ],
    );
  }
}
