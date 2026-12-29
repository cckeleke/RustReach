import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dash_chat_2/dash_chat_2.dart' show ChatMessage, ChatUser;
import 'package:flutter_hbb/common/widgets/chat_page.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_connection_error.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_settings_panel.dart'
    show Stage1SettingsCategories;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/hbbs/hbbs.dart';
import 'package:flutter_hbb/common/widgets/address_book.dart';
import 'package:flutter_hbb/common/widgets/my_group.dart';
import 'package:flutter_hbb/models/ab_model.dart';
import 'package:flutter_hbb/common/widgets/peer_card.dart';
import 'package:flutter_hbb/common/widgets/peer_tab_page.dart';
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/connection_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_assistance.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_install_form.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_title_bar.dart';
import 'package:flutter_hbb/mobile/widgets/dialog.dart'
    show showServerSettingsWithValue;
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_home_shell.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_workspace.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_device_art.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_peer_card.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/peer_tab_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart' hide isWindows;
import 'package:provider/provider.dart';
import 'package:get/get.dart' show Get, Inst, RxBool;
import 'package:visibility_detector/visibility_detector.dart';

// Production shell and real connection/category/cards; all identities are fixtures.
// PNG output is a local widget fixture, not a running Windows client capture.
class _CompositionClient extends Fake implements RustdeskImpl {
  @override
  Future<List<String>> mainGetFav({dynamic hint}) async => ['fixture-office'];
  @override
  Future<bool> mainPeerHasPassword({required String id, dynamic hint}) async =>
      false;
  @override
  Future<String> mainGetPeerOption(
          {required String id, required String key, dynamic hint}) async =>
      '';
  @override
  Future<String> mainGetMyId({dynamic hint}) async => 'fixture';
  @override
  Future<String> mainGetFingerprint({dynamic hint}) async => 'fixture';
  @override
  Future<String> mainGetLicense({dynamic hint}) async => 'fixture';
  @override
  Future<String> mainGetVersion({dynamic hint}) async => 'fixture';
  @override
  Future<String> mainGetBuildDate({dynamic hint}) async => 'fixture';
  @override
  String mainResolveAvatarUrl({required String avatar, dynamic hint}) => '';
  @override
  String mainGetAppNameSync({dynamic hint}) => 'RustDesk';
  @override
  String mainGetPrinterNames({dynamic hint}) => '[]';
  @override
  String mainGetCommonSync({required String key, dynamic hint}) =>
      key.startsWith('resolve-api-server:') ? '{"url":""}' : '';
  @override
  String mainGetUserDefaultOption({required String key, dynamic hint}) => '';
  @override
  String mainSupportedHwdecodings({dynamic hint}) => '{}';
  @override
  String mainSupportedPrivacyModeImpls({dynamic hint}) => '[]';
  @override
  String mainSupportedInputSource({dynamic hint}) => '';
  @override
  bool mainHasValid2FaSync({dynamic hint}) => false;
  @override
  bool mainHasValidBotSync({dynamic hint}) => false;
  @override
  bool mainIsShareRdp({dynamic hint}) => false;
  @override
  String mainGetUnlockPin({dynamic hint}) => '';
  @override
  bool isOutgoingOnly({dynamic hint}) => false;
  @override
  bool isCustomClient({dynamic hint}) => false;
  @override
  bool isDisableSettings({dynamic hint}) => false;
  @override
  bool isDisableAccount({dynamic hint}) => false;
  @override
  Future<String> mainGetCommon({required String key, dynamic hint}) async =>
      'true';
  @override
  Future<String> mainGetOption({required String key, dynamic hint}) async => '';
  @override
  String mainGetOptionSync({required String key, dynamic hint}) => '';
  @override
  Future<String> mainGetLangs({dynamic hint}) async => '[]';
  @override
  bool mainIsInstalled({dynamic hint}) => false;
  @override
  bool isDisableInstallation({dynamic hint}) => false;
  @override
  bool mainHasHwcodec({dynamic hint}) => true;
  @override
  bool mainHasVram({dynamic hint}) => true;
  @override
  bool mainAudioSupportLoopback({dynamic hint}) => true;
  @override
  Future<List<String>> mainGetSoundInputs({dynamic hint}) async => [];
  @override
  String mainVideoSaveDirectory({required bool root, dynamic hint}) => '';
  @override
  bool mainGetUseTextureRender({dynamic hint}) => false;
  @override
  Future<bool> mainSupportRemoveWallpaper({dynamic hint}) async => false;
  @override
  Future<String> mainHandleWaylandScreencastRestoreToken(
          {required String key, required String value, dynamic hint}) async =>
      '';
  @override
  bool isIncomingOnly({dynamic hint}) => false;
  @override
  Future<String> mainGetConnectStatus({dynamic hint}) async =>
      '{"status_num":0,"video_conn_count":0}';
  @override
  bool isDisableAb({dynamic hint}) => true;
  @override
  bool isDisableGroupPanel({dynamic hint}) => true;
  @override
  bool mainIsOptionFixed({required String key, dynamic hint}) =>
      fixedOptions.contains(key);
  final fixedOptions = <String>{};
  @override
  String mainGetLocalOption({required String key, dynamic hint}) => '';
  @override
  String mainGetBuildinOption({required String key, dynamic hint}) => '';
  @override
  String getLocalFlutterOption({required String k, dynamic hint}) =>
      k == kOptionPeerTabVisible ? '[true,true,true,false,false]' : '';
  @override
  Future<void> setLocalFlutterOption(
      {required String k, required String v, dynamic hint}) async {}
  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      const {
        'connecting_status': '正在接入 RustDesk 网络...',
        'Recent sessions': '最近连接',
        'Favorites': '收藏设备',
        'Discovered': '局域网设备',
        'Accessible devices': '可访问的设备',
        'Control Remote Desktop': '控制远程桌面',
        'About': '关于',
        'Website': '网站',
        'Hardware Codec': '硬件编解码',
        'Close': '关闭',
        'Settings': '设置',
        'Account': '账户',
        'Language': '语言',
        'General': '常规',
        'Other': '其他',
        'Enable Unicode input': '启用 Unicode 输入',
        'Socks5/Http(s) Proxy': 'Socks5/Http(s) 代理',
        'Use WebSocket': '使用 WebSocket',
        'Login': '登录',
        'Permissions': '权限',
        'Custom': '自定义',
        'Security': '安全',
        'Theme': '主题',
        'Dark': '黑暗',
        'Light': '明亮',
        'Follow System': '跟随系统',
        'Enable hardware codec': '启用硬件编解码',
        'Audio Input Device': '音频输入设备',
        'Network': '网络',
        'Recording': '录屏',
        'Automatically record incoming sessions': '自动录制传入会话',
        'Automatically record outgoing sessions': '自动录制传出会话',
        'Change': '更改',
        'Display': '显示',
        'Minimize': '最小化',
        'Maximize': '最大化',
        'System Sound': '系统音频',
        'Default': '默认',
        'Service': '服务',
        'Start': '启动',
        'Stop': '停止',
        'Incoming': '被控',
        'Outgoing': '主控',
        'Printer': '打印机',
        'Connect': '连接',
        'Request approval': '请求批准',
        'Remove from Favorites': '取消收藏',
        'Add to Favorites': '加入收藏',
        'Rename': '修改备注名',
        'Transfer file': '传输文件',
        'View camera': '查看摄像头',
        'Terminal': '终端',
        'TCP tunneling': 'TCP 隧道',
        'Search ID': '搜索设备',
        'Remote ID': '远端设备 ID',
        'Enter Remote ID': '输入远端设备 ID',
        'ID/Relay Server': 'ID / 中继服务器',
        'ID Server': 'ID 服务器',
        'Relay Server': '中继服务器',
        'API Server': 'API 服务器',
        'Cancel': '取消',
        'OK': '确定',
        'Copy': '复制',
        'desk_tip': '你的桌面可以通过下面的 ID 和密码访问。',
        'Refresh Password': '刷新密码',
        'One-time Password': '一次性密码',
        'Plugins': '插件',
      }[name] ??
      name;
  @override
  Future<String> mainGetLastRemoteId({dynamic hint}) async => '';
  @override
  Future<void> mainLoadRecentPeers({dynamic hint}) async {}
  @override
  Future<void> mainLoadFavPeers({dynamic hint}) async {}
  @override
  Future<void> mainLoadLanPeers({dynamic hint}) async {}
  @override
  Future<String> mainGetLanPeers({dynamic hint}) async =>
      '[{"id":"fixture-lan","hostname":"test-pc","lan_ipv4":"192.168.1.7"}]';
  int discoveryRequests = 0;
  @override
  Future<void> mainDiscover({dynamic hint}) async {
    discoveryRequests++;
  }
  @override
  Future<bool> mainIsUsingPublicServer({dynamic hint}) async => true;
  @override
  Future<void> queryOnlines({required List<String> ids, dynamic hint}) async {}
}

Future<void> _loadFixtureFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json'))
      as List<dynamic>;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final font
        in (entry['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
  // Use installed fonts only; never copy or redistribute the host font files.
  for (final entry in {
    'Segoe UI': 'C:/Windows/Fonts/segoeui.ttf',
    'Roboto': 'C:/Windows/Fonts/msyh.ttc',
    'Ahem': 'C:/Windows/Fonts/msyh.ttc',
    'WorkSans': 'C:/Windows/Fonts/msyh.ttc',
    'Fixture UI': 'C:/Windows/Fonts/msyh.ttc',
  }.entries) {
    final loader = FontLoader(entry.key);
    loader.addFont(File(entry.value)
        .readAsBytes()
        .then((bytes) => ByteData.sublistView(bytes)));
    await loader.load();
  }
}

ThemeData _fixtureTheme(ThemeData theme) => theme.copyWith(
      textTheme: theme.textTheme.apply(fontFamily: 'Fixture UI'),
      primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: 'Fixture UI'),
    );

Future<GlobalKey> _pumpComposition(
    WidgetTester tester, Brightness brightness, Size size, double textScale,
    {bool fullWindow = false, Stage1Installation? update}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  final id = TextEditingController(text: '621 408 357');
  final password = TextEditingController(text: '未展示');
  final boundaryKey = GlobalKey();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    // Let the existing peers-view polling future observe its disposed flag.
    await tester.pump(const Duration(seconds: 1));
    id.dispose();
    password.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  Widget page = Stage1Workspace(
    key: DesktopTabPage.workspaceKey,
    selectRecent: () => gFFI.peerTabModel.setCurrentTab(0),
    assistance: (openDevices) => Stage1Assistance(
      localize: (key) => translate(key),
      id: id,
      password: password,
      onOpenDevices: openDevices,
      onCopyId: () {},
      onCopyPassword: () {},
      onRefresh: () {},
      onEdit: () {},
    ),
    installation: fullWindow
        ? Stage1Installation(
            title: '安装 RustReach',
            message: '安装提示示例',
            actionLabel: '安装',
            onInstall: () => fail('must not install'))
        : null,
    update: update,
    footer: const [],
    identity: Stage1LocalIdentity(
      title: '这台电脑',
      localLabel: '本机',
      idLabel: '本机 ID',
      passwordLabel: '一次性密码',
      id: id,
      password: password,
      copyTooltip: '复制',
      refreshTooltip: '刷新',
      editTooltip: '编辑',
      onCopyId: () {},
      onEdit: () {},
      onCopyPassword: () {},
      onRefresh: () {},
    ),
    content: const ConnectionPage(),
  );
  if (fullWindow) {
    const channel = MethodChannel('window_manager');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'isMaximized') return false;
      throw UnsupportedError(call.method);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final controller = DesktopTabController(tabType: DesktopTabType.main);
    controller.add(
        TabInfo(key: kTabLabelHomePage, label: kTabLabelHomePage, page: page));
    page = DesktopTab(
        controller: controller, mainTitleBar: const MainWindowTitleBar());
  }
  await tester.pumpWidget(MaterialApp(
    navigatorKey: globalKey,
    theme: _fixtureTheme(MyTheme.lightTheme),
    darkTheme: _fixtureTheme(MyTheme.darkTheme),
    themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
    builder: (context, child) => RepaintBoundary(
        key: boundaryKey,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true),
          child: child!,
        )),
    home: ChangeNotifierProvider.value(
      value: gFFI.peerTabModel,
      child: Scaffold(
        body: page,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  final office = {
    'id': 'fixture-office',
    'alias': '家里主机',
    'platform': 'Windows 11',
    'hostname': '双屏'
  };
  final laptop = {
    'id': 'fixture-laptop',
    'alias': '办公笔记本',
    'platform': 'Windows 11'
  };
  Stage1DeviceArt.setForPeer('fixture-laptop', Stage1ArtKind.laptop);
  Stage1DeviceArt.setForPeer('fixture-studio', Stage1ArtKind.hybrid);
  Stage1DeviceArt.setForPeer('fixture-mini', Stage1ArtKind.mini);
  addTearDown(Stage1DeviceArt.clear);
  await platformFFI.tryHandle({
    'name': LoadEvent.recent,
    'peers': jsonEncode([
      office,
      {'id': 'fixture-studio', 'alias': '随行二合一', 'platform': 'Windows 11'},
      {'id': 'fixture-mini', 'alias': '客厅电脑', 'platform': 'Windows 10'}
    ])
  });
  await platformFFI.tryHandle({
    'name': LoadEvent.favorite,
    'peers': jsonEncode([office, laptop])
  });
  await platformFFI.tryHandle({
    'name': 'callback_query_onlines',
    'onlines': 'fixture-office,fixture-laptop',
    'offlines': 'fixture-mini'
  });
  await tester.pumpAndSettle();
  return boundaryKey;
}

void _expectComposition(WidgetTester tester, Size size) {
  expect(find.byType(Stage1HomeShell), findsOneWidget);
  expect(find.byType(ConnectionPage), findsOneWidget);
  expect(find.byType(OnlineStatusWidget), findsOneWidget);
  expect(find.byIcon(Icons.key_rounded), findsOneWidget);
  expect(find.byType(PeerTabPage), findsOneWidget);
  expect(find.byKey(const ValueKey('stage1-device-heading')), findsOneWidget);
  expect(find.byType(Stage1PeerCard),
      size.width >= 1000 ? findsNWidgets(4) : findsWidgets);
  expect(find.byType(PeerSearchBar), findsNothing);
  expect(find.byType(ReorderableListView), findsNothing);
  expect(find.byKey(const ValueKey('stage1-search')), findsOneWidget);
  expect(find.text('家里主机'), findsOneWidget);
  expect(find.text('设置'), findsOneWidget);
  expect(find.byType(Stage1LocalIdentity), findsOneWidget);
  expect(
      find.descendant(
          of: find.byType(RawAutocomplete<Peer>),
          matching: find.byType(TextField)),
      findsOneWidget);
  final identity = tester.getRect(find.byType(Stage1LocalIdentity));
  expect(identity.left, greaterThanOrEqualTo(0));
  expect(identity.bottom, lessThanOrEqualTo(size.height));
  final firstCard = tester.getRect(find.byType(Stage1PeerCard).first);
  expect(firstCard.left, greaterThanOrEqualTo(170));
  expect(firstCard.bottom, lessThanOrEqualTo(size.height));
  expect(tester.takeException(), isNull);
}

Future<void> _saveImage(WidgetTester tester, GlobalKey key,
    Brightness brightness, String label) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    expect(bytes, isNotNull);
    final name = brightness == Brightness.light ? '浅色' : '深色';
    final file = File('../../构建/screenshots/$label-$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(
        bytes!.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
    image.dispose();
  });
}

void main() {
  final client = _CompositionClient();
  final originalIsTest = isTest;
  final originalVisibilityInterval =
      VisibilityDetectorController.instance.updateInterval;
  setUpAll(() async {
    isTest = true;
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    platformFFI.setBindingForTesting(client);
    await _loadFixtureFonts();
    await initGlobalFFI();
    Get.put(RxBool(false), tag: 'stop-service');
  });
  tearDownAll(() async {
    await Get.delete<RxBool>(tag: 'stop-service');
    isTest = originalIsTest;
    VisibilityDetectorController.instance.updateInterval =
        originalVisibilityInterval;
  });

  Future<void> pumpDevicePanel(WidgetTester tester, Widget panel) async {
    await tester.binding.setSurfaceSize(const Size(680, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final username = gFFI.userModel.userName;
    username.value = 'fixture-user';
    addTearDown(() => username.value = '');
    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.darkTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.5)),
        child: child!,
      ),
      home: Scaffold(
        body: Stage1Scope(
          section: Stage1Section.devices,
          open: (_) {},
          offline: const {},
          child: panel,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('address book separates sync errors and gates tag menu by access',
      (tester) async {
    final model = gFFI.abModel;
    final profile = AbProfile('fixture', 'Shared fixture', 'owner', null,
        ShareRule.read.value, null);
    final book = Ab(profile, false);
    model.addressbooks[profile.name] = book;
    model.currentName.value = profile.name;
    addTearDown(() {
      model.currentName.value = '';
      model.addressbooks.remove(profile.name);
    });
    await pumpDevicePanel(tester, const AddressBook());
    final empty = find.text('地址簿中没有设备');
    expect(empty, findsOneWidget);
    expect(find.text('Read-only'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.text('Unselect all tags'), findsOneWidget);
    expect(find.text('Add ID'), findsNothing);
    expect(find.text('Add Tag'), findsNothing);
    await tester.tapAt(const Offset(670, 530));
    await tester.pumpAndSettle();

    book.pullError.value = 'Unable to load fixture book';
    await tester.pumpAndSettle();
    expect(find.text('Unable to load fixture book'), findsOneWidget);
    expect(empty, findsNothing);
    book.pullError.value = '';
    book.pushError.value = 'Unable to save fixture book';
    await tester.pumpAndSettle();
    expect(find.text('Unable to save fixture book'), findsOneWidget);
    expect(empty, findsNothing);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(empty, findsOneWidget);

    profile.rule = ShareRule.readWrite.value;
    model.addressbooks.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Read-only'), findsNothing);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.text('Add ID'), findsOneWidget);
    expect(find.text('Add Tag'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('device groups distinguish load failure, empty and filtered lists',
      (tester) async {
    final model = gFFI.groupModel;
    addTearDown(() {
      model.deviceGroups.clear();
      model.selectedAccessibleItemName.value = '';
      model.searchAccessibleItemNameText.value = '';
    });
    await pumpDevicePanel(tester, const MyGroup());
    final empty = find.text('没有可访问的组或用户');
    expect(empty, findsOneWidget);
    model.groupLoadError.value = 'Unable to load fixture groups';
    await tester.pumpAndSettle();
    expect(find.text('Unable to load fixture groups'), findsOneWidget);
    expect(empty, findsNothing);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(empty, findsOneWidget);
    model.deviceGroups.add(DeviceGroupPayload('Fixture group'));
    await tester.pumpAndSettle();
    expect(find.text('Fixture group'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'nonmatching');
    await tester.pumpAndSettle();
    expect(find.text('Fixture group'), findsNothing);
    expect(find.text('没有匹配的组或用户'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.text('Fixture group'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  for (final brightness in Brightness.values) {
    testWidgets('desktop status dialogs preserve cancel and detail in $brightness',
        (tester) async {
      await _pumpComposition(tester, brightness, const Size(1000, 720), 1,
          fullWindow: true);
      final manager = OverlayDialogManager();
      var cancelled = 0;
      manager.showLoading('正在连接…', onCancel: () => cancelled++);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('正在连接…'), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, '取消'));
      await tester.pumpAndSettle();
      expect(cancelled, 1);
      expect(find.text('正在连接…'), findsNothing);
      manager.show((_, close, context) => CustomAlertDialog(
        content: const Stage1ConnectionErrorContent(
          title: '连接失败', message: Text('无法连接到远程设备，请检查对方是否在线。')),
        actions: [OutlinedButton(onPressed: () => close(), child: const Text('关闭'))],
      ));
      await tester.pumpAndSettle();
      expect(find.byType(Stage1ConnectionErrorContent), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, '关闭'));
      await tester.pumpAndSettle();
      manager.showLoading('正在连接…', showCancel: false);
      await tester.pump();
      expect(find.widgetWithText(OutlinedButton, '取消'), findsNothing);
      manager.dismissAll();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('desktop chat distinguishes both senders in $brightness',
        (tester) async {
      final model = gFFI.chatModel;
      final key = model.currentKey;
      final original = model.messages.remove(key);
      addTearDown(() {
        model.messages.remove(key);
        if (original != null) model.messages[key] = original;
      });
      final now = DateTime.now();
      model.insertMessage(key, ChatMessage(user: ChatUser(id: 'fixture-user'),
          createdAt: now, text: '能看到我的桌面吗？'));
      model.insertMessage(key, ChatMessage(user: model.me,
          createdAt: now, text: '可以，画面很清晰。'));
      final theme = brightness == Brightness.light ? MyTheme.lightTheme : MyTheme.darkTheme;
      await tester.pumpWidget(MaterialApp(theme: _fixtureTheme(theme),
          home: Scaffold(body: ChatPage(chatModel: model, type: ChatPageType.desktopRemote))));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.text('可以，画面很清晰。')).style!.color,
          theme.colorScheme.onPrimary);
      expect(tester.widget<Text>(find.text('能看到我的桌面吗？')).style!.color,
          theme.colorScheme.onSurface);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('device empty states and LAN refresh in $brightness',
        (tester) async {
      await _pumpComposition(tester, brightness, const Size(900, 680), 1.5);
      final model = gFFI.peerTabModel;
      addTearDown(() => model.setCurrentTab(PeerTabIndex.recent.index));
      final before = client.discoveryRequests;
      model.setCurrentTab(PeerTabIndex.lan.index);
      await tester.pumpAndSettle();
      expect(client.discoveryRequests, greaterThan(before));
      expect(find.text('暂未发现局域网设备'), findsOneWidget);
      final refresh = find.byTooltip('重新扫描局域网');
      final afterEntering = client.discoveryRequests;
      await tester.tap(refresh);
      expect(client.discoveryRequests, afterEntering + 1);
      if (isWindows) {
        await tester.pump(const Duration(seconds: 15));
        expect(client.discoveryRequests, afterEntering + 2);
      }
      await platformFFI.tryHandle({
        'name': LoadEvent.lan,
        'peers': jsonEncode([
          {'id': 'fixture-lan', 'hostname': 'test-pc', 'alias': '局域网测试设备', 'platform': 'Windows'}
        ]),
      });
      await tester.pumpAndSettle();
      expect(find.text('暂未发现局域网设备'), findsNothing);
      expect(find.text('局域网测试设备'), findsOneWidget);
      if (isWindows) {
        final card = tester.getRect(find.byType(Stage1PeerCard).first);
        await tester.tap(find.text('连接桌面').first);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        final options = tester.getRect(find.byKey(const ValueKey('lan-card-options')));
        expect(card.contains(options.center), isTrue);
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('局域网测试设备'));
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tap(find.text('局域网测试设备'));
        await tester.pumpAndSettle();
        expect(find.text('直连  192.168.1.7'), findsOneWidget);
        expect(find.text('使用设备 ID'), findsOneWidget);
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        await platformFFI.tryHandle({
          'name': LoadEvent.lan,
          'peers': jsonEncode([
            {'id': 'fixture-lan', 'hostname': 'test-pc', 'alias': '局域网测试设备',
              'platform': 'Windows', 'lan_ipv4': '192.168.1.8'}
          ]),
        });
        await tester.pumpAndSettle();
        expect(find.text('192.168.1.8'), findsOneWidget);
        expect(find.textContaining('无端到端加密'), findsOneWidget);
        await tester.tap(find.text('连接桌面').first);
        await tester.pumpAndSettle();
        expect(find.text('直连  192.168.1.7'), findsOneWidget);
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
      }
      await platformFFI.tryHandle({'name': LoadEvent.lan, 'peers': '[]'});
      model.setCurrentTab(PeerTabIndex.fav.index);
      await platformFFI.tryHandle({'name': LoadEvent.favorite, 'peers': '[]'});
      await tester.pumpAndSettle();
      expect(refresh, findsNothing);
      final afterLeaving = client.discoveryRequests;
      await tester.pump(const Duration(seconds: 16));
      expect(client.discoveryRequests, afterLeaving);
      expect(find.text('还没有收藏设备'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    }, variant: const TargetPlatformVariant({TargetPlatform.windows}));
  }

  testWidgets(
      'home search, category management and view switches stay connected',
      (tester) async {
    await _pumpComposition(tester, Brightness.light, const Size(1200, 800), 1);
    for (final key in ['stage1-manage-tabs', 'stage1-all-recent']) {
      expect(tester.getRect(find.byKey(ValueKey(key))).right, closeTo(1168, 1));
    }
    final remote = find.descendant(
        of: find.byType(RawAutocomplete<Peer>),
        matching: find.byType(TextField));
    expect(tester.getSize(remote).height, closeTo(40, 1));
    final quick =
        tester.getRect(find.byKey(const ValueKey('stage1-quick-connect')));
    expect(quick.left, closeTo(235, 1));
    expect(quick.top, closeTo(83, 1));
    expect(quick.height, closeTo(82, 1));
    expect(
        tester.getRect(find.byType(Stage1PeerCard).first).top, closeTo(228, 1));
    expect(
        tester.getRect(find.byType(Stage1PeerCard).at(2)).top, closeTo(501, 1));
    await tester.tap(find.byKey(const ValueKey('stage1-all-recent')));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('stage1-device-heading')))
            .data,
        '最近连接');
    await tester.tap(find.text('文件传输').first);
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('stage1-device-heading')))
            .data,
        '文件传输');
    await tester.tap(find.text('我的设备').first);
    await tester.pumpAndSettle();
    expect(find.text('常用设备'), findsOneWidget);
    final search = find.byKey(const ValueKey('stage1-search'));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).focusNode!.hasFocus, isTrue);
    await tester.enterText(search, 'fixture-studio');
    await tester.pumpAndSettle();
    expect(find.text('随行二合一'), findsOneWidget);
    expect(find.byType(Stage1PeerCard), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('stage1-clear-search')));
    await tester.pumpAndSettle();
    expect(find.byType(Stage1PeerCard), findsNWidgets(4));
    final peerTabs = gFFI.peerTabModel;
    for (final index in [3, 4]) {
      peerTabs.isEnabled[index] = true;
      peerTabs.setTabVisible(index, true);
    }
    addTearDown(() {
      for (final index in [3, 4]) {
        peerTabs.setTabVisible(index, false);
        peerTabs.isEnabled[index] = false;
      }
    });
    final manage = find.byKey(const ValueKey('stage1-manage-tabs'));
    await tester.tap(manage);
    await tester.pumpAndSettle();
    final categories = find.byType(ReorderableListView);
    expect(categories, findsOneWidget);
    for (final icon in [
      Icons.access_time,
      Icons.star_border,
      Icons.explore_outlined,
      Icons.contact_page_outlined,
      Icons.devices_outlined,
    ]) {
      expect(find.descendant(of: categories, matching: find.byIcon(icon)),
          findsOneWidget);
    }
    final favorite = find.descendant(
        of: categories, matching: find.byIcon(Icons.star_border));
    await tester.tap(favorite);
    await tester.pumpAndSettle();
    expect(find.descendant(of: categories, matching: find.text('常用设备')),
        findsOneWidget);
    await tester.tap(find.descendant(
        of: categories, matching: find.byIcon(Icons.access_time)));
    await tester.pumpAndSettle();
    await tester.tap(manage);
    await tester.pumpAndSettle();
    expect(find.byType(ReorderableListView), findsNothing);
    for (final view in [PeerUiType.tile, PeerUiType.list, PeerUiType.grid]) {
      if (view == PeerUiType.tile) {
        await tester.longPress(find.byKey(const ValueKey(PeerUiType.grid)));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(ValueKey(view)));
      await tester.pumpAndSettle();
      expect(peerCardUiType.value, view);
      expect(find.byType(Stage1PeerCard),
          view == PeerUiType.tile ? findsNothing : findsNWidgets(4));
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('mixed statuses, unreachable server and empty home stay distinct',
      (tester) async {
    await _pumpComposition(tester, Brightness.light, const Size(1200, 800), 1);
    expect(find.text('离线'), findsOneWidget);
    expect(find.text('状态未知'), findsOneWidget);
    await tester.tap(find.text('刷新状态'));
    await platformFFI.tryHandle({
      'name': 'callback_query_onlines',
      'onlines': '',
      'offlines': 'fixture-mini,fixture-studio'
    });
    await tester.pumpAndSettle();
    expect(find.text('离线'), findsNothing);
    expect(find.text('状态未知'), findsNWidgets(2));
    await platformFFI.tryHandle({'name': LoadEvent.favorite, 'peers': '[]'});
    await tester.pumpAndSettle();
    expect(find.text('常用设备'), findsNothing);
    expect(find.byType(Stage1PeerCard), findsNWidgets(3));
    await platformFFI.tryHandle({'name': LoadEvent.recent, 'peers': '[]'});
    await tester.pumpAndSettle();
    expect(find.byType(Stage1PeerCard), findsNothing);
    expect(find.byKey(const ValueKey('stage1-manage-tabs')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  for (final width in [800.0, 660.0, 480.0]) {
    testWidgets('narrow home at $width keeps the form and device access',
        (tester) async {
      await _pumpComposition(tester, Brightness.light, Size(width, 600), 1);
      expect(find.byType(Stage1PeerCard), findsWidgets);
      expect(find.byType(RawAutocomplete<Peer>), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }
  testWidgets('update sidebar opens a review page without launching setup',
      (tester) async {
    var opens = 0;
    await _pumpComposition(tester, Brightness.dark, const Size(1000, 700), 1,
        fullWindow: true,
        update: Stage1Installation(
          title: '更新 RustReach',
          message: '覆盖安装说明',
          actionLabel: '打开安装界面',
          onInstall: () => opens++,
        ));
    expect(find.text('RustReach'), findsOneWidget);
    expect(find.text('覆盖安装说明'), findsNothing);
    await tester.tap(find.text('更新 RustReach'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('覆盖安装说明')).dx, greaterThan(202));
    expect(opens, 0);
    final setup = find.ancestor(
      of: find.text('打开安装界面'),
      matching: find.byWidgetPredicate((widget) => widget is ElevatedButton),
    );
    final surface =
        find.descendant(of: setup, matching: find.byType(Material)).first;
    expect(tester.widget<Material>(surface).color, const Color(0xff9ea6ff));
    await tester.tap(find.text('打开安装界面'));
    expect(opens, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 550));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('embedded settings at 800x600 keeps every category reachable',
      (tester) async {
    await _pumpComposition(tester, Brightness.light, const Size(800, 600), 1,
        fullWindow: true);
    await tester.pump(const Duration(milliseconds: 550));
    for (final page in DesktopSettingPage.tabKeys) {
      DesktopSettingPage.switch2page(page);
      await tester.pumpAndSettle();
      expect(find.byType(DesktopSettingPage), findsOneWidget);
      expect(tester.widget<Stage1SettingsCategories>(
          find.byType(Stage1SettingsCategories)).selected,
          DesktopSettingPage.tabKeys.indexOf(page));
      if (page == SettingsTabKey.about) {
        final upstream = find.text('RustDesk 原版官网');
        final fork = find.text('RustReach 改版 · GitHub');
        expect(upstream, findsOneWidget);
        expect(fork, findsOneWidget);
        expect(tester.getTopLeft(fork).dy,
            greaterThan(tester.getTopLeft(upstream).dy));
      }
      expect(tester.takeException(), isNull, reason: page.name);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  testWidgets('install and update form comparison uses the same viewport',
      (tester) async {
    final boundary = GlobalKey();
    for (final updating in [false, true]) {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: RepaintBoundary(
            key: boundary,
            child: Stage1InstallForm(
              translate: (key) => key == 'agreement_tip'
                  ? 'By continuing, you accept the license agreement.'
                  : key,
              path: r'C:\Program Files\RustDesk',
              warning: const SizedBox.shrink(),
              options: const [
                CheckboxListTile(value: true, onChanged: null,
                    title: Text('Create desktop icon')),
              ],
              busy: false,
              updating: updating,
              onChoosePath: () {},
              onLicense: () {},
              onInstall: () {},
              onCancel: () {},
              onPortable: () {},
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await _saveImage(tester, boundary, Brightness.dark,
          updating ? '安装表单对照-覆盖更新' : '安装表单对照-首次安装');
    }
  });

  testWidgets('embedded settings show policy-disabled network and display switches',
      (tester) async {
    client.fixedOptions.addAll([kOptionAllowWebSocket, kKeyReverseMouseWheel]);
    addTearDown(client.fixedOptions.clear);
    await _pumpComposition(tester, Brightness.dark, const Size(800, 600), 1.5,
        fullWindow: true);
    await tester.pump(const Duration(milliseconds: 550));
    DesktopSettingPage.switch2page(SettingsTabKey.network);
    await tester.pumpAndSettle();
    final networkTile = find.ancestor(
        of: find.text('使用 WebSocket'), matching: find.byType(ListTile));
    expect(tester.widget<ListTile>(networkTile).enabled, isFalse);
    expect(tester.widget<Switch>(find.descendant(
        of: networkTile, matching: find.byType(Switch))).onChanged, isNull);

    DesktopSettingPage.switch2page(SettingsTabKey.display);
    await tester.pumpAndSettle();
    final displayLabel = find.text('Reverse mouse wheel');
    final scrollable = find.descendant(
        of: find.byType(DesktopSettingPage), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(displayLabel, 200, scrollable: scrollable.last);
    final displayTile = find.ancestor(
        of: displayLabel, matching: find.byType(ListTile));
    expect(tester.widget<Switch>(find.descendant(
        of: displayTile, matching: find.byType(Switch))).onChanged, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  for (final brightness in Brightness.values) {
    testWidgets(
        'recent section shows only history and preserves home in $brightness',
        (tester) async {
      final narrow = brightness == Brightness.dark;
      final key = await _pumpComposition(
          tester,
          brightness,
          narrow ? const Size(800, 600) : const Size(1100, 720),
          narrow ? 1.5 : 1,
          fullWindow: true);
      final remote = find.descendant(
          of: find.byType(RawAutocomplete<Peer>),
          matching: find.byType(TextField));
      await tester.enterText(remote, '123456789');
      await tester.pumpAndSettle();
      final input = tester.widget<TextField>(remote).controller!.text;
      await tester.tap(find.byTooltip('最近连接').first);
      await tester.pumpAndSettle();
      expect(remote, findsNothing);
      expect(find.byKey(const ValueKey(PeerUiType.grid)), findsNothing);
      expect(find.text('全部记录'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('办公笔记本'), findsNothing);
      expect(find.text('家里主机'), findsOneWidget);
      if (!narrow) {
        expect(find.byType(Stage1PeerCard), findsNWidgets(3));
        expect(tester.getSize(find.byType(Stage1PeerCard).first).height,
            lessThan(75));
      }
      await _saveImage(tester, key, brightness, 'UI-015-最近连接');
      final search = find.byKey(const ValueKey('stage1-search'));
      await tester.enterText(search, 'fixture-studio');
      await tester.pumpAndSettle();
      expect(find.text('搜索结果'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('随行二合一'), findsOneWidget);
      await tester.tap(find.byTooltip('Select'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Select All'));
      await tester.pumpAndSettle();
      expect(find.text('1 Selected'), findsOneWidget);
      await tester.tap(find.byTooltip('关闭').last);
      await tester.pumpAndSettle();
      await tester.enterText(search, 'no-such-fixture');
      await tester.pumpAndSettle();
      await tester.tap(find.text('清除搜索'));
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);
      final manage = find.byKey(const ValueKey('stage1-manage-tabs'));
      await tester.tap(manage);
      await tester.pumpAndSettle();
      expect(find.byType(ReorderableListView), findsOneWidget);
      await tester.tap(manage);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('我的设备').first);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(remote).controller!.text, input);
      expect(find.byKey(const ValueKey(PeerUiType.grid)), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    testWidgets('empty home search clears only the filter in $brightness',
        (tester) async {
      final keyboard = brightness == Brightness.dark;
      final key = await _pumpComposition(
          tester,
          brightness,
          keyboard ? const Size(800, 600) : const Size(1100, 720),
          keyboard ? 1.5 : 1,
          fullWindow: true);
      final search = find.byKey(const ValueKey('stage1-search'));
      final remote = find.descendant(
          of: find.byType(RawAutocomplete<Peer>),
          matching: find.byType(TextField));
      await tester.enterText(remote, '123456789');
      await tester.pumpAndSettle();
      final input = tester.widget<TextField>(remote).controller!.text;
      expect(input, isNotEmpty);
      await tester.enterText(search, 'no-such-fixture');
      await tester.pumpAndSettle();
      expect(find.text('没有找到设备。'), findsOneWidget);
      expect(find.byType(Stage1PeerCard), findsNothing);
      final clear = find.text('清除搜索');
      expect(clear.hitTestable(), findsOneWidget);
      await _saveImage(tester, key, brightness, 'UI-014-搜索无匹配');
      if (keyboard) {
        Focus.of(tester.element(clear)).requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      } else {
        await tester.tap(clear);
      }
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(clear, findsNothing);
      expect(find.text('家里主机'), findsOneWidget);
      expect(find.text('常用设备'), findsOneWidget);
      expect(tester.widget<TextField>(remote).controller!.text, input);
      await tester.enterText(remote, '');
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets(
        'device actions expose common items and preserve secondary commands in $brightness',
        (tester) async {
      final shadows = debugDisableShadows;
      try {
        debugDisableShadows = false;
        final key = await _pumpComposition(
            tester, brightness, const Size(1100, 720), 1,
            fullWindow: true);
        await tester.tap(find.byTooltip('更多').first);
        await tester.pumpAndSettle();
        expect(find.text('更换插画').hitTestable(), findsOneWidget);
        expect(find.text('修改备注名').hitTestable(), findsOneWidget);
        expect(find.text('从常用设备移除').hitTestable(), findsOneWidget);
        expect(find.text('请求批准'), findsNothing);
        await _saveImage(tester, key, brightness, 'UI-022-设备常用操作');
        await tester.tap(find.text('更多操作'));
        await tester.pumpAndSettle();
        expect(find.text('请求批准').hitTestable(), findsOneWidget);
        await _saveImage(tester, key, brightness, 'UI-022-设备二级菜单');
        await tester.tapAt(const Offset(4, 60));
        await tester.pumpAndSettle();
        expect(find.text('更多操作'), findsNothing);
        await tester.tap(find.text('办公笔记本').first,
            kind: ui.PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
        await tester.pumpAndSettle();
        expect(find.text('请求批准').hitTestable(), findsOneWidget);
        expect(find.text('从常用设备移除').hitTestable(), findsOneWidget);
        expect(find.text('更多操作'), findsNothing);
        await _saveImage(tester, key, brightness, 'UI-022-设备右键');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      } finally {
        debugDisableShadows = shadows;
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets(
        'quick menu follows its button and keeps approval in $brightness',
        (tester) async {
      final shadows = debugDisableShadows;
      debugDisableShadows = false;
      try {
        final keyboard = brightness == Brightness.dark;
        final key = await _pumpComposition(
            tester,
            brightness,
            keyboard ? const Size(800, 600) : const Size(1100, 720),
            keyboard ? 1.5 : 1,
            fullWindow: true);
        final trigger = find.byKey(const ValueKey('stage1-quick-menu'));
        final button = tester.getRect(trigger);
        if (keyboard) {
          Focus.of(tester.element(find.descendant(
                  of: trigger,
                  matching: find.byIcon(Icons.keyboard_arrow_down))))
              .requestFocus();
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        } else {
          await tester.tapAt(button.topLeft + const Offset(4, 5));
        }
        await tester.pumpAndSettle();
        final transfer = find.text('传输文件');
        final approval = find.text('请求批准');
        expect(transfer.hitTestable(), findsOneWidget);
        final panel = find
            .ancestor(
                of: transfer,
                matching: find.byWidgetPredicate(
                    (w) => w is Material && w.type == MaterialType.card))
            .first;
        final rect = tester.getRect(panel);
        expect(rect.top, closeTo(button.bottom + 6, 1));
        expect(rect.right, closeTo(button.right, 1));
        await tester.tap(approval);
        await tester.pumpAndSettle();
        expect(transfer.hitTestable(), findsNWidgets(2));
        final tunnel = find.text('TCP 隧道');
        expect(tunnel.hitTestable(), findsNWidgets(2));
        final sub = find
            .ancestor(
                of: tunnel.last,
                matching: find.byWidgetPredicate(
                    (w) => w is Material && w.type == MaterialType.card))
            .first;
        expect(tester.getRect(sub).bottom,
            lessThanOrEqualTo(keyboard ? 592 : 712));
        await _saveImage(tester, key, brightness, 'UI-013-快速连接菜单');
        await tester.tapAt(const Offset(4, 70));
        await tester.pumpAndSettle();
        expect(approval, findsNothing);
        expect(find.byIcon(Icons.keyboard_arrow_down), findsWidgets);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      } finally {
        debugDisableShadows = shadows;
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('assistance returns to the same ID field in $brightness',
        (tester) async {
      final key = await _pumpComposition(
          tester, brightness, const Size(1200, 849), 1,
          fullWindow: true);
      await tester.pump(const Duration(milliseconds: 550));
      final form = tester.state(find.byType(ConnectionPage));
      expect(find.text('安装提示示例'), findsNothing);
      await tester.tap(find.text('安装 RustReach'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('安装提示示例')).dx, greaterThan(202));
      await _saveImage(tester, key, brightness, 'UI-006-安装说明');
      await tester.tap(find.text('远程协助'));
      await tester.pumpAndSettle();
      expect(find.byType(Stage1Assistance), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      await _saveImage(tester, key, brightness, 'UI-006-远程协助');
      await tester.tap(find.text('输入 ID'));
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(ConnectionPage)), same(form));
      expect(
          tester
              .widget<TextField>(find.descendant(
                  of: find.byType(RawAutocomplete<Peer>),
                  matching: find.byType(TextField)))
              .focusNode!
              .hasFocus,
          isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    testWidgets(
        'server configuration can be cancelled at desktop and narrow widths in $brightness',
        (tester) async {
      final key = await _pumpComposition(
          tester, brightness, const Size(1000, 720), 1,
          fullWindow: true);
      await tester.pump(const Duration(milliseconds: 550));
      final manager = OverlayDialogManager();
      for (final width in [1000.0, 380.0]) {
        tester.view.physicalSize = Size(width, 640);
        await tester.pumpAndSettle();
        showServerSettingsWithValue(ServerConfig(), manager, null);
        await tester.pumpAndSettle();
        final dialog = find.byType(AlertDialog);
        final fields =
            find.descendant(of: dialog, matching: find.byType(TextFormField));
        expect(fields, findsNWidgets(4));
        expect(tester.takeException(), isNull);
        await _saveImage(tester, key, brightness,
            width > 500 ? 'UI-006-服务器' : 'UI-006-窄窗服务器');
        await tester.enterText(fields.last, 'fixture-value');
        await tester.pumpAndSettle();
        expect(find.text('fixture-value'), findsOneWidget);
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    testWidgets(
        'full window $brightness keeps the rail and restores the connection form',
        (tester) async {
      const size = Size(1200, 849);
      final key =
          await _pumpComposition(tester, brightness, size, 1, fullWindow: true);
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pumpAndSettle();
      _expectComposition(tester, size);
      final form = tester.state(find.byType(ConnectionPage));
      expect(tester.getRect(find.byType(Stage1TitleBar)),
          const Rect.fromLTWH(0, 0, 1200, 49));
      expect(tester.getTopLeft(find.byType(Stage1HomeShell)).dy, 49);
      expect(find.text(kTabLabelHomePage), findsNothing);
      await _saveImage(tester, key, brightness, 'UI-006-整窗首页');
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      expect(find.byType(DesktopSettingPage), findsOneWidget);
      expect(find.byType(Stage1TitleBar), findsOneWidget);
      expect(find.byType(ConnectionPage), findsNothing);
      expect(find.text('常规'), findsOneWidget);
      await _saveImage(tester, key, brightness, 'UI-006-整窗设置');
      await tester.tap(find.text('网络'));
      await tester.pumpAndSettle();
      expect(find.text('ID / 中继服务器'), findsOneWidget);
      await _saveImage(tester, key, brightness, 'UI-006-网络设置');
      await tester.tap(find.text('账户'));
      await tester.pumpAndSettle();
      await _saveImage(tester, key, brightness, 'UI-006-账户');
      await tester.tap(find.text('插件').first);
      await tester.pumpAndSettle();
      expect(find.text('安装'), findsNothing);
      await _saveImage(tester, key, brightness, 'UI-006-插件');
      await tester.tap(find.text('我的设备'));
      await tester.pumpAndSettle();
      expect(find.byType(DesktopSettingPage), findsNothing);
      expect(tester.state(find.byType(ConnectionPage)), same(form));
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      expect(find.text('外观与语言'), findsOneWidget);
      expect(find.text('ID / 中继服务器'), findsNothing);
      expect(
          tester.widget<DesktopTab>(find.byType(DesktopTab)).controller.length,
          1);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    testWidgets(
        'complete Windows home fixture $brightness captures real content',
        (tester) async {
      const size = Size(1200, 800);
      final key = await _pumpComposition(tester, brightness, size, 1);
      _expectComposition(tester, size);
      await _saveImage(tester, key, brightness, 'UI-006-首页内容');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets(
        'complete Windows home fixture $brightness fits 900 at text 1.5',
        (tester) async {
      const size = Size(900, 650);
      await _pumpComposition(tester, brightness, size, 1.5);
      _expectComposition(tester, size);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }
}
