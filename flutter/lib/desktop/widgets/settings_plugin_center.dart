import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart' show translate, reloadAllWindows;
import '../../utils/builtin_plugin.dart';
import '../../utils/display_enhance_stub.dart'
    if (dart.library.io) '../../utils/display_enhance.dart';
import 'stage1_settings_panel.dart' show Stage1SettingSwitch;

import 'plugin_inbox_stub.dart' if (dart.library.io) 'plugin_github.dart'
    as github;
import 'plugin_inbox_stub.dart' if (dart.library.io) 'plugin_inbox.dart';
import 'stage1_home_style.dart' show Stage1HomeStyle;
import 'stage1_settings_style.dart';

abstract interface class SettingsPluginCapabilities {
  List<String>? get providerIds;
}

class SettingsPluginCenter extends StatefulWidget {
  const SettingsPluginCenter(
      {super.key,
      this.capabilities,
      this.pickFile,
      this.inspect,
      this.save,
      this.hasDisplayFx,
      this.load});
  final Future<bool> Function()? hasDisplayFx;
  final SettingsPluginCapabilities? capabilities;
  final Future<String?> Function()? pickFile;
  final Future<PluginPackage> Function(String)? inspect;
  final Future<void> Function(PluginPackage)? save;
  final Future<List<PluginPackage>> Function()? load;

  @override
  State<SettingsPluginCenter> createState() => _SettingsPluginCenterState();
}

class _SettingsPluginCenterState extends State<SettingsPluginCenter> {
  bool _fx = false, _savingFx = false;

  Future<void> _readFx() async {
    final available = widget.hasDisplayFx == null
        ? await displayPayload() != null
        : await widget.hasDisplayFx!();
    if (mounted && available) {
      setState(() {
        _fx = true;
      });
    }
  }

  Future<void> _changeFx(int bit, bool value) async {
    if (_savingFx) return;
    setState(() => _savingFx = true);
    try {
      await saveDisplayFlag(bit, value);
      unawaited(reloadAllWindows().catchError((Object _) {
        if (mounted) {
          setState(() => _notice = t('已保存，请重开会话以刷新。', 'Saved. Reopen the session to refresh.'));
        }
      }));
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = true;
          _notice = t('请核对开关状态并重新打开会话。', 'Check settings and reopen the session.');
        });
      }
    } finally {
      if (mounted) setState(() => _savingFx = false);
    }
  }

  final _search = TextEditingController();
  bool _grid = true, _busy = false, _hover = false;
  List<PluginPackage> _saved = [];
  String? _notice;
  bool _error = false;
  final _saving = <BuiltinPlugin>{};
  final _enabled = {
    for (final plugin in BuiltinPlugin.values) plugin: plugin.enabled
  };
  Future<void> _toggle(BuiltinPlugin plugin, bool value) async {
    if (_saving.contains(plugin)) return;
    setState(() => _saving.add(plugin));
    try {
      await plugin.save(value);
      if (mounted) setState(() => _enabled[plugin] = value);
      await reloadAllWindows();
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = true;
          _notice = _enabled[plugin] == value
              ? t('开关已保存，请重新打开会话以刷新。', 'Saved. Reopen the session to refresh.')
              : t('开关未保存，请重试。', 'Could not save preference. Try again.');
        });
      }
    } finally {
      if (mounted) setState(() => _saving.remove(plugin));
    }
  }

  String t(String cn, String en) => translate('Connect') == '连接' ? cn : en;

  @override
  void initState() {
    super.initState();
    _restore();
    _readFx();
  }

  Future<void> _restore() async {
    try {
      final items = await (widget.load?.call() ?? savedPlugins());
      if (!mounted) return;
      setState(() {
        _saved = {
          for (final item in [...items, ..._saved]) item.basename: item
        }.values.toList();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _notice = t('无法读取本地插件包，请检查目录权限。',
            'Cannot read local packages. Check folder access.');
        _error = true;
      });
    }
  }

  @override
  void dispose() {
    _cancelTransfer();
    _search.dispose();
    super.dispose();
  }

  Future<String?> _pick() async {
    final result = await FilePicker.platform
        .pickFiles(type: FileType.custom, allowedExtensions: ['zip']);
    return result?.files.single.path;
  }

  Completer<void>? _transfer;

  void _cancelTransfer() {
    final current = _transfer;
    if (current != null && !current.isCompleted) current.complete();
  }

  Future<Uri?> _githubSource() async {
    var input = '';
    final address = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
                scrollable: true,
                title: Text(t('从 GitHub 下载', 'Download from GitHub')),
                content: SizedBox(
                    width: 410,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t('粘贴公开仓库、发布页或发布附件的 ZIP 地址。默认查找最新正式版。',
                              'Paste a public repository, release page or release ZIP link. Defaults to the latest stable release.')),
                          const SizedBox(height: 16),
                          TextField(
                              autofocus: true,
                              onChanged: (v) => input = v,
                              onSubmitted: (v) => Navigator.pop(ctx, v),
                              decoration: const InputDecoration(
                                  hintText: 'https://github.com/owner/repo',
                                  border: OutlineInputBorder())),
                        ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(t('取消', 'Cancel'))),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, input),
                      child: Text(t('下载并预览', 'Download and preview'))),
                ]));
    if (address == null || !mounted) return null;
    final transfer = Completer<void>();
    setState(() => _transfer = transfer);
    final links =
        await github.githubPackages(address, cancelled: transfer.future);
    if (transfer.isCompleted) return null;
    if (!mounted) return null;
    if (links.length == 1) return links.single;
    return showDialog<Uri>(
        context: context,
        builder: (ctx) => SimpleDialog(
                title: Text(t('选择插件 ZIP', 'Choose a plugin ZIP')),
                children: [
                  for (final uri in links)
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, uri),
                        child: Text(uri.pathSegments.last))
                ]));
  }

  Future<void> _import([List<String>? dropped, bool online = false]) async {
    if (_busy ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent == false ||
        !TickerMode.of(context)) return;
    setState(() {
      _busy = true;
      _hover = false;
      _notice = null;
      _error = false;
    });
    try {
      if (dropped != null && dropped.length != 1) {
        throw const FormatException('single');
      }
      final PluginPackage item;
      String source;
      if (online) {
        final uri = await _githubSource();
        if (uri == null || !mounted) return;
        final transfer = _transfer!;
        item = await github.downloadPlugin(uri, cancelled: transfer.future);
        if (transfer.isCompleted || !mounted) return;
        setState(() => _transfer = null);
        source =
            'GitHub · ${uri.pathSegments.take(2).join("/")} · ${uri.pathSegments.last}';
      } else {
        final path = dropped?.single ?? await (widget.pickFile ?? _pick)();
        if (path == null || !mounted) return;
        item = await (widget.inspect ?? inspectPlugin)(path);
        source = t('本地 ZIP', 'Local ZIP');
      }
      if (!mounted) return;
      if (_saved.any((p) => p.basename == item.basename)) {
        throw const FormatException('duplicate');
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(t('导入插件包', 'Import plugin package')),
          content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${item.name}  v${item.version}',
                    style: Theme.of(ctx).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text('ID  ${item.id}'),
                Text('${t("作者", "Author")}  ${item.author}'),
                Text(
                    '${t("来源", "Source")}  ${t("$source · 未验证签名", "$source · Signature unverified")}'),
                Text('${t("入口", "Entry")}  ${item.entry}'),
                Text(
                    '${t("声明权限", "Declared permissions")}  ${item.permissions.isEmpty ? t("无", "None") : item.permissions.join(" · ")}'),
                const SizedBox(height: 12),
                if (item.basename == enhanceFile)
                  Text(t('已核对画面增强包。导入后可在插件中心开启，开启时会在本机 GPU 上运行着色器。',
                      'Verified display shaders. Enable in the plugin center to run on your GPU.'))
                else Text(t('以上信息由插件包声明。只保存原包，不执行代码或授予权限。不同版本会分别保留。',
                    'Package details are self-declared. Only the ZIP is saved. No code runs or permissions are granted. Versions are kept separately.')),
              ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(t('取消', 'Cancel'))),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(t('确认导入', 'Import'))),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await (widget.save ?? savePlugin)(item);
      if (item.basename == enhanceFile) await _readFx();
      if (!mounted) return;
      _search.clear();
      setState(() {
        _saved = [
          item.metadata,
          ..._saved.where((p) => p.basename != item.basename)
        ];
        _notice = item.basename == enhanceFile
            ? t('已导入，请在下方「画面增强」中设置。', 'Imported. See Display enhancement below.')
            : t('已保存到本地，尚未启用。', 'Saved locally. Not enabled.');
      });
    } catch (e) {
      if (_transfer?.isCompleted == true) return;
      if (!mounted) return;
      setState(() {
        _error = true;
        _notice = switch (e is FormatException ? e.message : '') {
          'github' => t('请使用 GitHub 公开仓库、发布页或发布 ZIP 的 HTTPS 地址。',
              'Use a public GitHub repository, release or ZIP asset HTTPS link.'),
          'release' => t('未找到可下载的 ZIP（最多 32 MB），请检查发布页。',
              'No downloadable ZIP up to 32 MB. Check the release.'),
          'network' => t('无法下载，请检查网络后重试。',
              'Download failed. Check your network and retry.'),
          'limit' => t('GitHub 限制了访问，请稍后重试。',
              'GitHub restricted access. Try again later.'),
          'single' => t('请一次拖入一个 ZIP。', 'Drop one ZIP at a time.'),
          'zip' => t('请选择 ZIP 文件。', 'Choose a ZIP file.'),
          'size' => t('插件包不能超过 32 MB。', 'Package exceeds 32 MB.'),
          'manifest' => t('ZIP 根目录需有有效的 plugin.json。',
              'A valid plugin.json is required at the ZIP root.'),
          'entry' => t('插件入口缺失或画面增强包校验失败。',
              'Missing plugin entry or unverified display package.'),
          'archive' =>
            t('压缩包已损坏、加密或包含不支持的路径。', 'Invalid, encrypted or unsupported ZIP.'),
          'duplicate' => t('此版本已导入，原包保持不变。',
              'Version already imported. Existing file unchanged.'),
          _ => t('导入失败，请检查文件和目录权限。',
              'Import failed. Check file and folder access.'),
        };
      });
    } finally {
      if (mounted) {
        setState(() {
          _transfer = null;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final actionStyle = IconButton.styleFrom(
      fixedSize: const Size.square(40),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ).copyWith(overlayColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return Colors.transparent;
      if (states.contains(WidgetState.pressed)) return Stage1HomeStyle.pressed(context);
      if (states.contains(WidgetState.focused)) return Stage1HomeStyle.focus(context);
      if (states.contains(WidgetState.hovered)) return Stage1HomeStyle.hover(context);
      return Colors.transparent;
    }));
    final accent = theme.colorScheme.primary;
    final count = widget.capabilities?.providerIds
            ?.map((id) => id.trim())
            .where((id) => id.isNotEmpty)
            .toSet()
            .length ??
        0;
    final entries = [
      (
        plugin: BuiltinPlugin.curves,
        name: t('性能曲线', 'Performance graphs'),
        icon: Icons.show_chart_rounded,
        summary: t('查看帧率、码率和延迟', 'Track FPS, bitrate and latency'),
        category: t('会话监测', 'Session monitoring'),
        detail: t('在远控工具栏打开「性能信息」，点开浮窗，选择「性能曲线」。收起后清空记录。',
            'Open the quality monitor during a session, expand it and choose Performance graphs. Collapsing clears samples.')
      ),
      (
        plugin: BuiltinPlugin.miniWindow,
        name: t('桌面小窗', 'Desktop mini window'),
        icon: Icons.picture_in_picture_alt_outlined,
        summary: t('用小窗查看远端画面', 'View the remote desktop in a mini window'),
        category: t('窗口管理', 'Window management'),
        detail: t('在本地小窗中查看远端画面。退出全屏后，在会话选项中选择「桌面小窗」，再次选择即可还原整个窗口。',
            'Exit full screen and select Desktop mini window in Control Actions. Choose Restore window to return all tabs to the original size.')
      ),
      (
        plugin: BuiltinPlugin.duo,
        name: t('双人模式', 'Duo mode'),
        icon: Icons.people_outline_rounded,
        summary: t('你用彩色指针，对方操作', 'Point while your partner controls'),
        category: t('远程协作', 'Collaboration'),
        detail: t('连接 Windows 10 或更新版本后，在「会话选项」中开启双人模式。你可以指位置，点击不会操作对方电脑。关闭此入口不会改变当前会话的控制权。',
            'In Control Actions, enable Duo mode for a Windows 10 or newer peer. Your pointer guides without clicking their controls. Hiding this entry does not change control of an active session.')
      ),
    ];
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _search,
      builder: (context, value, _) {
        final query = value.text.trim().toLowerCase();
        final results = entries
            .where((e) => '${e.name} ${e.category} ${e.summary} ${e.detail}'
                .toLowerCase()
                .contains(query))
            .toList();
        final showFx = _fx && '画面增强 超分 放大锐化 补帧 display enhancement upscale interpolation'
            .contains(query);
        final local = _saved
            .where((e) => !_fx || e.basename != enhanceFile)
            .where((e) => '${e.name} ${e.author} ${e.id} ${e.version}'
                .toLowerCase()
                .contains(query))
            .toList();
        return CallbackShortcuts(
            bindings: {
              if (value.text.isNotEmpty)
                const SingleActivator(LogicalKeyboardKey.escape): _search.clear,
            },
            child: DropTarget(
                enable: !_busy &&
                    TickerMode.of(context) &&
                    ModalRoute.of(context)?.isCurrent != false,
                onDragEntered: (_) => setState(() => _hover = true),
                onDragExited: (_) => setState(() => _hover = false),
                onDragDone: (e) => _import(e.files.map((f) => f.path).toList()),
                child: Stack(fit: StackFit.passthrough, children: [
                  SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Stage1SettingsCard(
                              title: t('插件中心', 'Plugin center'),
                              children: [
                                Padding(
                                    padding: const EdgeInsets.only(left: 14),
                                    child: LayoutBuilder(builder: (context, c) {
                                      final compact = c.maxWidth < 440 ||
                                          MediaQuery.textScalerOf(context)
                                                  .scale(14) >
                                              20;
                                      final label = _busy
                                          ? t('处理中…', 'Working…')
                                          : t('导入插件', 'Import plugin');
                                      // The desktop M2 IconButton ignores its style and draws a circle.
                                      return Theme(
                                        data: theme.copyWith(useMaterial3: true),
                                        child: Row(children: [
                                        Expanded(
                                            child: TextField(
                                                controller: _search,
                                                style:
                                                    theme.textTheme.bodyMedium,
                                                decoration: InputDecoration(
                                                    isDense: true,
                                                    contentPadding: const EdgeInsets.symmetric(
                                                        vertical: 12),
                                                    hintText: compact
                                                        ? t('搜索', 'Search')
                                                        : t(
                                                            '搜索名称、作者或用途', 'Search name, author or purpose'),
                                                    hintMaxLines: 1,
                                                    prefixIconConstraints:
                                                        const BoxConstraints.tightFor(
                                                            width: 40,
                                                            height: 40),
                                                    prefixIcon: const Icon(Icons.search_rounded,
                                                        size: 20),
                                                    suffixIconConstraints:
                                                        const BoxConstraints.tightFor(
                                                            width: 40,
                                                            height: 40),
                                                    suffixIcon: value.text.isEmpty
                                                        ? null
                                                        : IconButton(
                                            style: actionStyle,
                                                            tooltip: t('清空搜索', 'Clear search'),
                                                            icon: const Icon(Icons.close_rounded, size: 18),
                                                            onPressed: _search.clear)))),
                                        const SizedBox(width: 10),
                                        if (compact)
                                          IconButton.filled(
                                            style: actionStyle,
                                              tooltip: label,
                                              onPressed: _busy
                                                  ? null
                                                  : () => _import(),
                                              icon: Icon(_busy
                                                  ? Icons.hourglass_top
                                                  : Icons.add))
                                        else
                                          Tooltip(
                                              message: t('选择 ZIP 或拖到插件中心',
                                                  'Choose a ZIP or drop it anywhere in the plugin center'),
                                              child: FilledButton.tonalIcon(
                                                  style: FilledButton.styleFrom(
                                                      minimumSize:
                                                          const Size(0, 40)),
                                                  onPressed: _busy
                                                      ? null
                                                      : () => _import(),
                                                  icon: const Icon(Icons.add,
                                                      size: 18),
                                                  label: Text(label))),
                                        const SizedBox(width: 4),
                                        IconButton(
                                            style: actionStyle,
                                            tooltip: t('从 GitHub 下载',
                                                'Download from GitHub'),
                                            icon: const Icon(
                                                Icons.cloud_download_outlined,
                                                size: 20),
                                            onPressed: _busy
                                                ? null
                                                : () => _import(null, true)),
                                        IconButton(
                                            style: actionStyle,
                                            tooltip: _grid
                                                ? t('列表视图', 'List view')
                                                : t('卡片视图', 'Card view'),
                                            icon: Icon(
                                                _grid
                                                    ? Icons.view_list_outlined
                                                    : Icons.grid_view_rounded,
                                                size: 20),
                                            onPressed: () =>
                                                setState(() => _grid = !_grid))
                                      ]));
                                    })),
                                if (_transfer != null)
                                  Padding(
                                      padding: const EdgeInsets.only(left: 14),
                                      child: Row(children: [
                                        const Expanded(
                                            child: LinearProgressIndicator()),
                                        TextButton(
                                            onPressed: _cancelTransfer,
                                            child: Text(
                                                t('取消下载', 'Cancel download')))
                                      ])),
                                if (_notice != null)
                                  Padding(
                                      padding: const EdgeInsets.only(
                                          left: 14, top: 4),
                                      child: Text(_notice!,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                  color: _error
                                                      ? theme.colorScheme.error
                                                      : null))),
                              ]),
                          if (count > 0)
                            Padding(
                                padding:
                                    const EdgeInsets.only(top: 10, left: 14),
                                child: Text(t('检测到 $count 个插件提供方',
                                    'Plugin providers detected ($count)'))),
                          if (results.isNotEmpty) ...[
                            Padding(
                                padding:
                                    const EdgeInsets.only(top: 18, bottom: 12),
                                child: Text(t('内置插件', 'Built-in plugins'),
                                    style: TextStyle(
                                        color: theme.colorScheme.onSurface,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w600))),
                            LayoutBuilder(builder: (context, c) {
                              final capacity = _grid
                                  ? (c.maxWidth /
                                          (252 *
                                              MediaQuery.textScalerOf(context)
                                                  .scale(14) /
                                              14))
                                      .floor()
                                      .clamp(1, 4)
                                  : 1;
                              final cols = capacity.clamp(1, results.length);
                              final width =
                                  (c.maxWidth - (cols - 1) * 12) / cols;
                              return Wrap(
                                  spacing: 12,
                                  runSpacing: 10,
                                  children: [
                                    for (final e in results)
                                      SizedBox(
                                          key: ValueKey(e.name),
                                          width: width,
                                          child: Material(
                                              color: Stage1HomeStyle.surface(
                                                  context),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(13),
                                                  side: BorderSide(
                                                      color:
                                                          theme.dividerColor)),
                                              clipBehavior: Clip.antiAlias,
                                              child: ExpansionTile(
                                                  shape: const Border(),
                                                  collapsedShape:
                                                      const Border(),
                                                  tilePadding: EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: _grid ? 12 : 4),
                                                  trailing: Semantics(
                                                      label: e.name,
                                                      child: Stage1SettingSwitch(
                                                          key: ValueKey(
                                                              e.plugin),
                                                          value: _enabled[
                                                              e.plugin]!,
                                                          onChanged:
                                                              _saving.contains(e.plugin)
                                                                  ? null
                                                                  : (v) => _toggle(
                                                                      e.plugin,
                                                                      v))),
                                                  expandedAlignment:
                                                      Alignment.centerLeft,
                                                  childrenPadding:
                                                      const EdgeInsets.fromLTRB(68, 0, 16, 16),
                                                  title: Row(children: [
                                                    Container(
                                                        width: 40,
                                                        height: 40,
                                                        decoration: BoxDecoration(
                                                            color: accent
                                                                .withOpacity(
                                                                    .10),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        11)),
                                                        child: Icon(e.icon,
                                                            color: accent,
                                                            size: 24)),
                                                    const SizedBox(width: 12),
                                                    Expanded(
                                                        child: Column(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .start,
                                                            children: [
                                                          Text(e.name,
                                                              style: theme
                                                                  .textTheme
                                                                  .titleSmall
                                                                  ?.copyWith(
                                                                      fontSize:
                                                                          15,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w600)),
                                                          const SizedBox(
                                                              height: 4),
                                                          Text(e.summary,
                                                              style: theme
                                                                  .textTheme
                                                                  .bodySmall),
                                                        ]))
                                                  ]),
                                                  children: [
                                                    Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Text(e.detail,
                                                              style: theme
                                                                  .textTheme
                                                                  .bodyMedium),
                                                          if (!_enabled[e.plugin]!)
                                                            Text(t('已关闭，打开开关后可使用。', 'Disabled. Turn on to use.'),
                                                                style: theme
                                                                    .textTheme
                                                                    .bodySmall)
                                                        ])
                                                  ]))),
                                  ]);
                            }),
                          ],
                          if (showFx)
                            Stage1SettingsCard(
                              title: t('画面增强', 'Display enhancement'),
                              children: [
                                for (final bit in [1, 2])
                                  ListTile(
                                    title: Text(bit == 1
                                        ? t('超分锐化', 'Upscale and sharpen')
                                        : t('运动补帧', 'Motion interpolation')),
                                    subtitle: Text(bit == 1
                                        ? t('最高放大至 1.5 倍，改善低分辨率画面的边缘。', 'Enhance edges at up to 1.5× resolution.')
                                        : t('在两帧之间估算画面，可能增加延迟或拖影。', 'Estimate intermediate frames. May add lag or ghosting.')),
                                    trailing: Stage1SettingSwitch(
                                      key: ValueKey('rr-display-$bit'),
                                      value: (displayFlags() & bit) != 0,
                                      onChanged: _savingFx ? null : (v) => _changeFx(bit, v),
                                    ),
                                  ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                                  child: Text(t('仅适用于 Windows 主控端 D3D11 纹理显示。条件不满足时显示原画，帧率统计只计真实帧。',
                                      'Windows D3D11 texture output only. Falls back to original frames. FPS counts real frames only.'),
                                      style: theme.textTheme.bodySmall),
                                ),
                              ],
                            ),
                          if (local.isNotEmpty)
                            Stage1SettingsCard(
                                title: t('本地插件包', 'Local packages'),
                                children: [
                                  for (final p in local)
                                    ExpansionTile(
                                        key: ValueKey(p.basename),
                                        expandedAlignment: Alignment.centerLeft,
                                        tilePadding: const EdgeInsets.symmetric(
                                            horizontal: 16),
                                        title: Text(p.name),
                                        subtitle:
                                            Text('v${p.version} · ${p.author}'),
                                        childrenPadding:
                                            const EdgeInsets.fromLTRB(
                                                16, 0, 12, 12),
                                        children: [
                                          Text(
                                              '${p.id} · ${t("未启用", "Inactive")}\n${t("声明权限", "Declared permissions")} · ${p.permissions.isEmpty ? t("无", "None") : p.permissions.join(", ")}')
                                        ]),
                                ]),
                          if (!showFx && results.isEmpty &&
                              local.isEmpty &&
                              query.isNotEmpty)
                            Padding(
                                padding: const EdgeInsets.all(22),
                                child: Text(t('没有匹配的插件', 'No matching plugins'),
                                    textAlign: TextAlign.center)),
                        ]),
                  ),
                  if (_hover)
                    Positioned.fill(
                        child: IgnorePointer(
                            child: Container(
                                decoration: BoxDecoration(
                                    color: Color.alphaBlend(
                                        accent.withOpacity(.07),
                                        theme.colorScheme.surface
                                            .withOpacity(.96)),
                                    border: Border.all(color: accent, width: 2),
                                    borderRadius: BorderRadius.circular(12)),
                                alignment: Alignment.center,
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.file_upload_outlined,
                                          color: accent, size: 32),
                                      const SizedBox(height: 8),
                                      Text(
                                          t('松开以检查 ZIP',
                                              'Release to inspect ZIP'),
                                          style: theme.textTheme.titleMedium,
                                          textAlign: TextAlign.center),
                                      Text(
                                          t('确认后仅保存原包，不运行插件。',
                                              'Only the ZIP is saved after confirmation. No code runs.'),
                                          style: theme.textTheme.bodySmall,
                                          textAlign: TextAlign.center),
                                    ])))),
                ])));
      },
    );
  }
}
