import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../common.dart' show connect;
import '../../common/widgets/lan_connection.dart';
import 'zerotier_stub.dart' if (dart.library.io) 'zerotier_io.dart';

String? virtualTarget(String input, List<String> own) {
  final target = normalizeLanInput(input.trim());
  final ip = target.split(':').first;
  if (own.isEmpty ||
      own.contains(ip) ||
      !isLanSwitchTarget(target) ||
      ip.startsWith('169.254.')) return null;
  return target;
}

class ZeroTierPanel extends StatefulWidget {
  const ZeroTierPanel(
      {super.key,
      required this.zh,
      this.read = zeroTierAddresses,
      this.request});
  final bool zh;
  final Future<List<String>> Function() read;
  final Future<void> Function(String)? request;
  @override
  State<ZeroTierPanel> createState() => _ZeroTierPanelState();
}

class _ZeroTierPanelState extends State<ZeroTierPanel> {
  final _input = TextEditingController();
  List<String> _addresses = [];
  bool _busy = false;
  String? _error;
  String t(String cn, String en) => widget.zh ? cn : en;
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _addresses = [];
    });
    try {
      final addresses = await widget.read();
      if (mounted) setState(() => _addresses = addresses);
    } catch (_) {
      if (mounted) {
        setState(() =>
            _error = t('无法读取网卡，请重试。', 'Cannot read adapters. Try again.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _request() async {
    if (_busy) return;
    final target = virtualTarget(_input.text, _addresses);
    if (target == null) {
      setState(() => _error = t('请输入对方的私有 IPv4 地址，可附端口。',
          'Enter the other device’s private IPv4 address, optionally with a port.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.request != null) {
        await widget.request!(target);
      } else {
        await connect(context, target);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = t('无法发起连接，请检查地址。',
            'Could not start the connection. Check the address.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Expanded(child: Text(t('本机虚拟 IP', 'Local virtual IP'))),
              IconButton(
                  tooltip: t('刷新', 'Refresh'),
                  onPressed: _busy ? null : _refresh,
                  icon: const Icon(Icons.refresh_rounded))
            ]),
            if (_addresses.isEmpty && _error == null)
              Text(_busy
                  ? t('正在读取网卡…', 'Reading adapters…')
                  : t('未找到可用的 ZeroTier IPv4。请在 ZeroTier 客户端加入网络后刷新。',
                      'No ZeroTier IPv4 found. Join a network in ZeroTier, then refresh.')),
            for (final ip in _addresses)
              Row(children: [
                Expanded(child: SelectableText(ip)),
                IconButton(
                    tooltip: t('复制地址', 'Copy address'),
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    onPressed: () async {
                      try {
                        await Clipboard.setData(ClipboardData(text: ip));
                        if (mounted) {
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                              SnackBar(
                                  content: Text(t('地址已复制', 'Address copied'))));
                        }
                      } catch (_) {
                        if (mounted) {
                          setState(() => _error = t('复制失败', 'Copy failed'));
                        }
                      }
                    })
              ]),
            if (_addresses.isNotEmpty) ...[
              const SizedBox(height: 8),
              TextField(
                  controller: _input,
                  enabled: !_busy,
                  decoration: InputDecoration(
                      labelText: t('对方的虚拟 IPv4', 'Peer virtual IPv4'),
                      hintText: '10.0.0.2'),
                  onSubmitted: (_) => _request()),
              const SizedBox(height: 10),
              Text(
                  t('请确认双方已加入同一网络。连接由系统路由，仍需通过远控验证。',
                      'Both devices must join the same network. System routing and remote authorization still apply.'),
                  style: Theme.of(context).textTheme.bodySmall),
            ],
            if (_error != null)
              Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 12),
            Wrap(alignment: WrapAlignment.end, spacing: 10, children: [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(t('关闭', 'Close'))),
              if (_addresses.isNotEmpty)
                FilledButton(
                    onPressed: _busy ? null : _request,
                    child: Text(t('请求连接', 'Request connection')))
            ])
          ]);
}
