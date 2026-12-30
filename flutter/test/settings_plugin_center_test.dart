import 'package:flutter_hbb/desktop/widgets/session_display_fx.dart';
import 'package:flutter_hbb/desktop/widgets/plugin_github.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show Endian;
import 'package:archive/archive.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:cross_file/cross_file.dart';
import 'package:flutter_hbb/desktop/widgets/plugin_inbox.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_settings_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/utils/builtin_plugin.dart';

class _Binding extends Fake implements RustdeskImpl {
  final options = <String, String>{};
  @override
  String getLocalFlutterOption({required String k, dynamic hint}) =>
      options[k] ?? '';
  @override
  Future<void> setLocalFlutterOption(
      {required String k, required String v, dynamic hint}) async {
    options[k] = v;
  }

  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name == 'Connect' ? '连接' : name;
}

Uint8List package(
    {String path = 'index.js',
    String version = '1.0.0',
    String id = 'sample.demo',
    bool manifest = true,
    String? extra}) {
  final a = Archive();
  void add(String name, String text) {
    final data = utf8.encode(text);
    a.addFile(ArchiveFile(name, data.length, data));
  }

  if (manifest) {
    add(
        'plugin.json',
        jsonEncode({
          'id': id,
          'name': '示例插件',
          'author': 'Test Author',
          'permissions': ['session.stats'],
          'entry': 'index.js',
          'version': version
        }));
  }
  add(path, '// test only');
  if (extra != null) add(extra, 'test');
  return Uint8List.fromList(ZipEncoder().encode(a)!);
}

void main() {
  test('GitHub repository, tag and ZIP links stay on the requested repository',
      () async {
    const repo = 'https://github.com/example/tools';
    final latest = githubPluginUrl('$repo.git');
    expect(latest.toString(),
        'https://api.github.com/repos/example/tools/releases/latest');
    expect(githubPluginUrl('$repo/releases/tag/v1').path,
        '/repos/example/tools/releases/tags/v1');
    const zip = '$repo/releases/download/v1/plugin.zip';
    expect(await githubPackages(zip), [Uri.parse(zip)]);
    final plugin = zip.replaceFirst('plugin.zip', 'RustReach-Plugin-A.zip');
    expect(
        githubReleasePackages(latest, [
          {'browser_download_url': zip, 'size': 300},
          {'browser_download_url': plugin, 'size': 300}
        ]),
        [Uri.parse(plugin)]);
    for (final input in [
      'http://github.com/example/tools',
      'https://github.com.invalid/x/y',
      'https://name@github.com/x/y',
      '$repo/archive/main.zip'
    ]) {
      expect(() => githubPluginUrl(input), throwsFormatException);
    }
    Map asset(String link, int size) =>
        {'browser_download_url': link, 'size': size};
    expect(
        githubReleasePackages(latest, [
          asset(zip, 30),
          asset('$zip.json', 5),
          asset('$repo/releases/download/v1/main.zip', maxPluginZip + 1),
          asset('$repo/releases/download/v1/other.zip', 4)
        ]).length,
        2);
    expect(
        () => githubReleasePackages(
            latest, [asset(zip.replaceFirst('tools', 'other'), 1)]),
        throwsFormatException);
  });
  testWidgets('GitHub dialog cancels and rejects invalid sources before import',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SettingsPluginCenter(load: () async => []))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('从 GitHub 下载'));
    await tester.pumpAndSettle();
    expect(find.text('国内镜像'), findsNothing);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('从 GitHub 下载'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'https://example.com');
    await tester.tap(find.text('下载并预览'));
    await tester.pumpAndSettle();
    expect(find.textContaining('请使用 GitHub'), findsOneWidget);
  });
  setUp(() => platformFFI.setBindingForTesting(_Binding()));
  test('reject corrupt manifest checksum and incorrect file suffix', () async {
    final data = package();
    final view = ByteData.sublistView(data);
    final central = view.getUint32(data.length - 6, Endian.little);
    data[central + 16] ^= 1;
    expect(() => parsePlugin(data), throwsFormatException);
    await expectLater(inspectPlugin('invalid.txt'), throwsFormatException);
  });
  test('reject malformed, missing, ambiguous, unsafe or unsupported packages',
      () {
    // ArchiveFile normalizes backslashes. Mutate both headers after encoding.
    final badPath = package(extra: 'a/b');
    for (var i = 0; i + 2 < badPath.length; i++) {
      if (badPath[i] == 97 && badPath[i + 1] == 47 && badPath[i + 2] == 98) {
        badPath[i + 1] = 92;
      }
    }
    for (final b in [
      Uint8List(60),
      package(manifest: false),
      package(id: '../escape'),
      package(path: 'missing.js'),
      package(version: 'dev'),
      package(extra: '../file'),
      package(extra: 'INDEX.js'),
      package(extra: 'c:/test'),
      badPath
    ]) {
      expect(() => parsePlugin(b), throwsFormatException);
    }
  });
  test(
      'restore immutable original, reject duplicate, keep distinct versions without extracting',
      () async {
    final dir = await Directory.systemTemp.createTemp('rr-plugin-test-');
    addTearDown(() => dir.delete(recursive: true));
    final first = parsePlugin(package());
    expect(first.name, '示例插件');
    await savePlugin(first, directory: dir);
    await expectLater(savePlugin(first, directory: dir), throwsFormatException);
    await savePlugin(parsePlugin(package(version: '1.1.0')), directory: dir);
    expect(await dir.list().length, 2);
    expect(
        await File('${dir.path}/${first.basename}').readAsBytes(), first.bytes);
    final saved = await savedPlugins(directory: dir);
    expect(saved.map((e) => e.version), ['1.0.0', '1.1.0']);
    expect(saved.first.bytes, isEmpty);
  });
  testWidgets('more menu stays open while switching effects', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: MenuBar(children: [
      SubmenuButton(menuChildren: [
        SessionDisplayFx(zh: true, gpu: true,
            available: () async => true, apply: () async {}),
      ], child: const Text('…')),
    ]))));
    await tester.tap(find.text('…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('运动补帧'));
    await tester.pumpAndSettle();
    expect(find.text('超分锐化'), findsOneWidget);
    expect(tester.widgetList<CheckboxMenuButton>(
        find.byType(CheckboxMenuButton)).last.value, isTrue);
  });

  testWidgets('session menu applies both effects and shares plugin settings',
      (tester) async {
    var updates = 0;
    Widget menu(bool valid, bool gpu) => MaterialApp(
        home: Scaffold(
            body: SizedBox(width: 240, child: SessionDisplayFx(
                key: ValueKey(valid), zh: true, gpu: gpu,
                available: () async => valid, apply: () async { updates++; }))));
    await tester.pumpWidget(menu(false, true));
    await tester.pumpAndSettle();
    expect(find.text('超分锐化'), findsNothing);
    await tester.pumpWidget(menu(true, true));
    await tester.pumpAndSettle();
    for (final label in ['超分锐化', '运动补帧', '超分锐化']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(updates, 3);
    await tester.tap(find.textContaining('补帧上限'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1.5×'), findsOneWidget);
    await tester.tap(find.text('超分锐化'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('锐化强度'));
    await tester.pumpAndSettle();
    expect(find.textContaining('强  ↻'), findsOneWidget);
    await tester.tap(find.text('超分锐化'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(menu(true, false));
    await tester.pumpAndSettle();
    expect(find.textContaining('当前未使用 D3D11'), findsOneWidget);
    final buttons = tester.widgetList<CheckboxMenuButton>(
        find.byType(CheckboxMenuButton)).toList();
    expect(buttons.first.onChanged, isNull);
    expect(buttons.last.onChanged, isNotNull);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SettingsPluginCenter(
        load: () async => [], hasDisplayFx: () async => true))));
    await tester.pumpAndSettle();
    for (final bit in [1, 2]) {
      expect(tester.widget<Stage1SettingSwitch>(
          find.byKey(ValueKey('rr-display-$bit'))).value, bit == 2);
    }
  });

  testWidgets('display effects default off, toggle independently and persist', (tester) async {
    Widget page() => MaterialApp(home: Scaffold(body: SettingsPluginCenter(
      load: () async => [], hasDisplayFx: () async => true)));
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    final scale = find.byKey(const ValueKey('rr-display-1'));
    final mid = find.byKey(const ValueKey('rr-display-2'));
    bool on(Finder f) => tester.widget<Stage1SettingSwitch>(f).value;
    expect(on(scale) || on(mid), isFalse);
    for (final f in [scale, mid, scale]) {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(on(scale), isFalse);
    expect(on(mid), isTrue);
  });

  testWidgets('independent switches persist and do not expand the card',
      (tester) async {
    Widget page() => MaterialApp(
        theme: ThemeData(useMaterial3: false),
        home: Scaffold(body: SettingsPluginCenter(load: () async => [])));
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(find.byType(Stage1SettingSwitch), findsNWidgets(3));
    expect(find.text('ZeroTier'), findsNothing);
    for (final icon in [Icons.cloud_download_outlined, Icons.view_list_outlined]) {
      final target = find.ancestor(of: find.byIcon(icon), matching: find.byType(IconButton));
      expect(Theme.of(tester.element(target)).useMaterial3, isTrue);
      final style = tester.widget<IconButton>(target).style!;
      for (final state in [WidgetState.hovered, WidgetState.pressed, WidgetState.focused]) {
        expect(style.shape!.resolve({state}), isA<RoundedRectangleBorder>());
        expect(style.overlayColor!.resolve({state}), isNot(Colors.transparent));
      }
    }
    expect(BuiltinPlugin.values.every((p) => p.enabled), isTrue);
    final mini = find.byKey(const ValueKey(BuiltinPlugin.miniWindow));
    await tester.tap(mini);
    await tester.pumpAndSettle();
    expect(BuiltinPlugin.miniWindow.enabled, isFalse);
    expect(BuiltinPlugin.curves.enabled, isTrue);
    expect(find.textContaining('退出全屏后'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(tester.widget<Stage1SettingSwitch>(mini).value, isFalse);
    await tester.tap(find.text('桌面小窗'));
    await tester.pumpAndSettle();
    expect(find.textContaining('已关闭'), findsOneWidget);
    await tester.tap(mini);
    await tester.pumpAndSettle();
    expect(BuiltinPlugin.miniWindow.enabled, isTrue);
    await BuiltinPlugin.duo.save(false);
    refreshSessionPlugins();
    expect(sessionDuoEnabled, isFalse);
    expect(sessionGraphsEnabled, isTrue);
    await BuiltinPlugin.duo.save(true);
    await BuiltinPlugin.curves.save(false);
    refreshSessionPlugins();
    expect(sessionDuoEnabled, isTrue);
    expect(sessionGraphsEnabled, isFalse);
    expect(sessionMiniEnabled, isTrue);
    await BuiltinPlugin.miniWindow.save(false);
    await BuiltinPlugin.curves.save(true);
    refreshSessionPlugins();
    expect(sessionGraphsEnabled, isTrue);
    expect(sessionMiniEnabled, isFalse);
    await BuiltinPlugin.miniWindow.save(true);
    refreshSessionPlugins();
  });
  testWidgets('built-ins include connection and session actions',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SettingsPluginCenter(load: () async => []))));
    await tester.pumpAndSettle();
    expect(find.text('待接入'), findsNothing);
    expect(find.text('本地插件包'), findsNothing);
    expect(find.text('查看帧率、码率和延迟'), findsOneWidget);
    expect(find.text('用小窗查看远端画面'), findsOneWidget);
    expect(find.text('双人模式'), findsOneWidget);
    expect(find.text('Moonlight'), findsNothing);
    final y = tester.getCenter(find.byType(TextField)).dy;
    expect(tester.getCenter(find.text('导入插件')).dy, closeTo(y, 2));
    expect(tester.getCenter(find.byTooltip('列表视图')).dy, closeTo(y, 2));
    expect(find.text('松开以检查 ZIP'), findsNothing);
    final target = find.byType(DropTarget);
    final event = DropEventDetails(
        localPosition: Offset.zero, globalPosition: Offset.zero);
    tester.widget<DropTarget>(target).onDragEntered!(event);
    await tester.pump();
    expect(find.text('松开以检查 ZIP'), findsOneWidget);
    tester.widget<DropTarget>(target).onDragExited!(event);
    await tester.pump();
    expect(find.text('松开以检查 ZIP'), findsNothing);
    await tester.tap(find.byTooltip('列表视图'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('卡片视图'), findsOneWidget);
    expect(find.text('ZeroTier'), findsNothing);
    await tester.tap(find.text('性能曲线'));
    await tester.pumpAndSettle();
    expect(find.textContaining('收起后'), findsOneWidget);
    await tester.tap(find.text('性能曲线'));
    await tester.pumpAndSettle();
    expect(find.textContaining('收起后'), findsNothing);
  });
  testWidgets('Duo card is balanced and explains how to point', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SettingsPluginCenter(load: () async => []))));
    await tester.pumpAndSettle();
    final duo = find.text('双人模式');
    expect(tester.getTopLeft(duo).dy, tester.getTopLeft(find.text('桌面小窗')).dy);
    await tester.tap(duo);
    await tester.pumpAndSettle();
    expect(find.textContaining('点击不会操作对方电脑'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey(BuiltinPlugin.duo)));
    await tester.pumpAndSettle();
    expect(BuiltinPlugin.duo.enabled, isFalse);
    await BuiltinPlugin.duo.save(true);
    refreshSessionPlugins();
  });
  testWidgets('filter, escape, clear in embedded dark settings',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
            body: Stage1SettingsPanel(
                title: '设置',
                categories: const SizedBox(),
                body: SettingsPluginCenter(load: () async => [])))));
    final field = find.byType(TextField);
    await tester.enterText(field, '  zErO  ');
    await tester.pumpAndSettle();
    expect(find.text('ZeroTier'), findsNothing);
    expect(find.text('性能曲线'), findsNothing);
    await tester.enterText(field, 'unknown');
    await tester.pumpAndSettle();
    expect(find.text('没有匹配的插件'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('桌面小窗'), findsOneWidget);
    await tester.enterText(field, '延迟');
    await tester.pumpAndSettle();
    expect(find.text('性能曲线'), findsOneWidget);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(find.text('双人模式'), findsOneWidget);
  });
  testWidgets('narrow layout and enlarged text', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
                child: SettingsPluginCenter(load: () async => [])))));
    expect(find.byTooltip('导入插件'), findsOneWidget);
    await tester.ensureVisible(find.text('桌面小窗'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('桌面小窗'));
    await tester.pumpAndSettle();
    expect(find.textContaining('在本地小窗'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'picker and drop share preview, cancel, confirm and duplicate handling',
      (tester) async {
    final item = parsePlugin(package());
    final stored = <PluginPackage>[];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SettingsPluginCenter(
                load: () async => [],
                pickFile: () async => 'a.zip',
                inspect: (path) async => item,
                save: (p) async {
                  stored.add(p);
                }))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入插件'));
    await tester.pumpAndSettle();
    expect(find.textContaining('session.stats'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(stored, isEmpty);
    Future<void> drop(int count) async {
      tester.widget<DropTarget>(find.byType(DropTarget)).onDragDone!(
          DropDoneDetails(
              files: List.generate(count, (i) => XFile('demo.zip')),
              localPosition: Offset.zero,
              globalPosition: Offset.zero));
      await tester.pumpAndSettle();
    }

    await drop(2);
    expect(find.textContaining('一次拖入一个'), findsOneWidget);
    await drop(1);
    await tester.tap(find.text('确认导入'));
    await tester.pumpAndSettle();
    expect(stored.single, item);
    expect(find.text('本地插件包'), findsOneWidget);
    expect(find.text('示例插件'), findsOneWidget);
    await drop(1);
    expect(find.textContaining('此版本已导入'), findsOneWidget);
    expect(stored.length, 1);
  });
}
