import 'package:flutter/material.dart';
import '../../native/windows_startup.dart'
    if (dart.library.html) '../../web/windows_startup.dart';
import 'stage1_dialog_style.dart';
import 'stage1_settings_panel.dart';

class WindowsStartupRow extends StatefulWidget {
  const WindowsStartupRow({
    super.key,
    required this.installed,
    required this.serviceName,
    required this.chinese,
    required this.enabled,
    required this.openSetup,
    this.read = readStartup,
    this.write = writeStartup,
  });

  final bool installed, chinese, enabled;
  final String serviceName;
  final Future<void> Function() openSetup;
  final (bool, bool)? Function(String) read;
  final Future<void> Function(String, bool) write;

  @override
  State<WindowsStartupRow> createState() => _WindowsStartupRowState();
}

class _WindowsStartupRowState extends State<WindowsStartupRow> {
  bool _busy = false;
  (bool, bool)? _state;
  Object? _error;
  String t(String zh, String en) => widget.chinese ? zh : en;

  void _refresh() {
    _error = null;
    try {
      _state = widget.installed ? widget.read(widget.serviceName) : null;
    } catch (e) {
      _state = null;
      _error = e;
    }
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(WindowsStartupRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_busy) _refresh();
  }

  Future<void> _confirm(bool enable) async {
    if (_busy || !widget.enabled) return;
    final install = _state == null;
    final name = widget.serviceName;
    final action = install
        ? t('打开安装界面', 'Open setup')
        : enable
            ? t('开启', 'Enable')
            : t('关闭', 'Disable');
    final message = install
        ? t('登录前接收远控需要安装 RustReach 服务。继续会关闭会话窗口并打开安装界面。',
            'Receiving requests before sign-in requires the RustReach service. Continuing closes session windows and opens setup.')
        : enable
            ? t('下次开机自动启动远控服务。当前连接和接收状态保持不变。',
                'Start the service automatically on next boot. Current sessions and service status stay unchanged.')
            : t('下次开机后需手动启动服务才能接收远控。当前连接不会断开。',
                'After the next boot, start the service manually to receive requests. Current sessions stay connected.');
    setState(() => _busy = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => Stage1DialogStyle(
            child: AlertDialog(
          title: Text(t('开机启动', 'Start on boot')),
          content: Text(message),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(t('取消', 'Cancel'))),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
          ],
        )),
      );
      if (!mounted ||
          confirmed != true ||
          !widget.enabled ||
          name != widget.serviceName) return;
      _refresh();
      if (_error != null || install != (_state == null)) return;
      if (install) {
        await widget.openSetup();
      } else if (_state!.$1 != enable) {
        await widget.write(name, enable);
        if (!mounted) return;
        _refresh();
        if (_error == null && _state?.$1 != enable)
          throw StateError('Startup mode unchanged');
      }
    } catch (e) {
      if (!mounted) return;
      final reason = e == 1223
          ? t('已取消管理员授权', 'Elevation cancelled')
          : e == 5
              ? t('没有修改服务的权限', 'Access denied')
              : t('无法更改开机启动（$e）', 'Could not change startup ($e)');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(reason)));
    } finally {
      if (mounted)
        setState(() {
          _busy = false;
          _refresh();
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = t('开机启动', 'Start on boot');
    if (_error != null) {
      return ListTile(
          title: Text(label),
          subtitle: Text(t('状态未知（$_error）', 'Unknown ($_error)')),
          trailing: TextButton(
              onPressed: () => setState(_refresh),
              child: Text(t('重试', 'Retry'))));
    }
    return Stage1SettingSwitchTile(
      label: label,
      labelSuffix: _state == null
          ? null
          : Flexible(
              child: Text(
              _state!.$2
                  ? t('服务运行中', 'Service running')
                  : t('服务已停止', 'Service stopped'),
              style: Theme.of(context).textTheme.bodySmall,
            )),
      value: _state?.$1 ?? false,
      onChanged: widget.enabled && !_busy ? _confirm : null,
    );
  }
}
