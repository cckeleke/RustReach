// main window right pane

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/widgets/connection_page_title.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/popup_menu.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter_hbb/models/peer_model.dart';

import '../../common.dart';
import '../../utils/connection_recovery.dart';
import '../../common/formatter/id_formatter.dart';
import '../../common/widgets/peer_tab_page.dart';
import '../../common/widgets/lan_connection.dart';
import '../../common/widgets/autocomplete.dart';
import '../../models/platform_model.dart';
import '../../desktop/widgets/material_mod_popup_menu.dart' as mod_menu;
import '../widgets/stage1_home_style.dart';
import '../widgets/stage1_home_shell.dart';
import '../widgets/stage1_workspace.dart';
import '../widgets/stage1_device_header.dart';
import '../widgets/stage1_quick_connect.dart';

class OnlineStatusWidget extends StatefulWidget {
  const OnlineStatusWidget({Key? key, this.onSvcStatusChanged})
      : super(key: key);

  final VoidCallback? onSvcStatusChanged;

  @override
  State<OnlineStatusWidget> createState() => _OnlineStatusWidgetState();
}

/// State for the connection page.
class _OnlineStatusWidgetState extends State<OnlineStatusWidget> {
  final _svcStopped = Get.find<RxBool>(tag: 'stop-service');
  final _svcIsUsingPublicServer = true.obs;
  final _ipcDisconnected = false.obs;
  final _health = BackgroundHealth();
  bool _polling = false;
  bool _restoring = false;
  Timer? _updateTimer;

  double get em => 14.0;
  double? get height => bind.isIncomingOnly() ? null : em * 3;

  void onUsePublicServerGuide() {
    const url = "https://rustdesk.com/pricing";
    canLaunchUrlString(url).then((can) {
      if (can) {
        launchUrlString(url);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _updateTimer = periodic_immediate(Duration(seconds: 1), () async {
      updateStatus();
    });
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isIncomingOnly = bind.isIncomingOnly();
    startServiceWidget() => Offstage(
          offstage: !_svcStopped.value || _ipcDisconnected.value,
          child: InkWell(
                  onTap: () async {
                    if (_restoring) return;
                    _restoring = true;
                    try {
                      await start_service(true);
                      if (mounted) await updateStatus();
                    } finally {
                      _restoring = false;
                    }
                  },
                  child: Text(isWindows && translate('Connect') == '连接'
                          ? '恢复接收' : translate("Start service"),
                      style: TextStyle(
                          decoration: TextDecoration.underline, fontSize: em)))
              .marginOnly(left: em),
        );

    setupServerWidget() => Flexible(
          child: Offstage(
            offstage: !(!_svcStopped.value &&
                stateGlobal.svcStatus.value == SvcStatus.ready &&
                _svcIsUsingPublicServer.value),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(', ', style: TextStyle(fontSize: em)),
                Flexible(
                  child: InkWell(
                    onTap: onUsePublicServerGuide,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            translate('setup_server_tip'),
                            style: TextStyle(
                                decoration: TextDecoration.underline,
                                fontSize: em),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              ],
            ),
          ),
        );

    basicWidget() => Stage1ConnectionStatus(
          color: _ipcDisconnected.value || _svcStopped.value || stateGlobal.svcStatus.value == SvcStatus.connecting
              ? kColorWarn
              : (stateGlobal.svcStatus.value == SvcStatus.ready
                  ? Color.fromARGB(255, 50, 190, 166)
                  : Color.fromARGB(255, 224, 79, 95)),
          message: Container(width: isIncomingOnly ? 226 : null, child: _buildConnStatusMsg()),
          actions: [
            if (!isIncomingOnly) startServiceWidget(),
            if (!isIncomingOnly) setupServerWidget(),
          ],
        );

    return Container(
      height: height,
      child: Obx(() => isIncomingOnly
          ? Column(
              children: [
                basicWidget(),
                Align(
                        child: startServiceWidget(),
                        alignment: Alignment.centerLeft)
                    .marginOnly(top: 2.0, left: 22.0),
              ],
            )
          : basicWidget()),
    ).paddingOnly(right: isIncomingOnly ? 8 : 0);
  }

  _buildConnStatusMsg() {
    widget.onSvcStatusChanged?.call();
    if (isWindows && _ipcDisconnected.value) {
      final zh = translate('Connect') == '连接';
      final hint = zh ? '请退出托盘中的其他版本，再从同一个目录打开软件。'
          : 'Quit other copies from the tray and reopen from the same folder.';
      return InkWell(
        onTap: () {
          final older = bind.mainIsInstalled() && bind.mainIsInstalledLowerVersion();
          showToast(older
              ? (zh ? '安装版可能比当前版本旧。请检查两个版本是否一致。' : 'Check whether the installed and running versions match.')
              : hint);
          updateStatus();
        },
        child: Text(zh ? '后台连接异常 · 查看处理方法' : 'Background unavailable · Help',
            style: TextStyle(fontSize: em, decoration: TextDecoration.underline)),
      );
    }
    if (isWindows && _svcStopped.value && translate('Connect') == '连接') {
      return Text(bind.isIncomingOnly() ? '已停止接收远控' : '接收已停，仅可主动连接',
          style: TextStyle(fontSize: em));
    }
    return Text(
      _svcStopped.value
          ? translate("Service is not running")
          : stateGlobal.svcStatus.value == SvcStatus.connecting
              ? translate("connecting_status")
              : stateGlobal.svcStatus.value == SvcStatus.notReady
                  ? translate("not_ready_status")
                  : translate('Ready'),
      style: TextStyle(fontSize: em),
    );
  }

  Future<void> updateStatus() async {
    if (_polling || !mounted) return;
    _polling = true;
    const timeout = Duration(seconds: 2);
    try {
      final raw = await bind.mainGetConnectStatus().timeout(timeout);
      if (!mounted) return;
      final status = jsonDecode(raw) as Map<String, dynamic>;
      final number = status['status_num'] as int;
      _health.sample(status['ipc_disconnected'] != true);
      _ipcDisconnected.value = _health.unavailable;
      stateGlobal.svcStatus.value = _health.unavailable
          ? SvcStatus.notReady
          : number == 1 ? SvcStatus.ready
          : number == 0 ? SvcStatus.connecting : SvcStatus.notReady;
      final count = status['video_conn_count'];
      if (count is int) stateGlobal.videoConnCount.value = count;
      try {
        final usingPublic = await bind.mainIsUsingPublicServer().timeout(timeout);
        if (mounted) _svcIsUsingPublicServer.value = usingPublic;
      } catch (_) {
        // The optional server guide is independent of background health.
      }
    } catch (_) {
      if (!mounted) return;
      _health.sample(false);
      _ipcDisconnected.value = _health.unavailable;
      if (_health.unavailable) stateGlobal.svcStatus.value = SvcStatus.notReady;
    } finally {
      _polling = false;
    }
  }
}

/// Connection page for connecting to a remote peer.
class ConnectionPage extends StatefulWidget {
  const ConnectionPage({Key? key}) : super(key: key);

  @override
  State<ConnectionPage> createState() => _ConnectionPageState();
}

/// State for the connection page.
class _ConnectionPageState extends State<ConnectionPage>
    with SingleTickerProviderStateMixin, WindowListener {
  /// Controller for the id input bar.
  final _idController = IDTextEditingController();

  final RxBool _idInputFocused = false.obs;
  final _searchFocus = FocusNode();
  late final FocusNode? _workspaceFocus;
  late final FocusNode _idFocusNode;
  final TextEditingController _idEditingController = TextEditingController();

  String selectedConnectionType = 'Connect';

  bool isWindowMinimized = false;

  final AllPeersLoader _allPeersLoader = AllPeersLoader();

  // https://github.com/flutter/flutter/issues/157244
  Iterable<Peer> _autocompleteOpts = [];

  final _menuOpen = false.obs;

  @override
  void initState() {
    super.initState();
    _allPeersLoader.init(setState);
    _workspaceFocus = isWindows && !isWeb
        ? context.getInheritedWidgetOfExactType<Stage1Scope>()?.idFocus
        : null;
    _idFocusNode = _workspaceFocus ?? FocusNode();
    _idFocusNode.addListener(onFocusChanged);
    if (_idController.text.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final lastRemoteId = await bind.mainGetLastRemoteId();
        if (lastRemoteId != _idController.id) {
          setState(() {
            _idController.id = lastRemoteId;
          });
        }
      });
    }
    Get.put<TextEditingController>(_idEditingController);
    Get.put<IDTextEditingController>(_idController);
    windowManager.addListener(this);
  }

  @override
  void dispose() {
    _idController.dispose();
    windowManager.removeListener(this);
    _allPeersLoader.clear();
    _idFocusNode.removeListener(onFocusChanged);
    if (_workspaceFocus == null) _idFocusNode.dispose();
    _searchFocus.dispose();
    _idEditingController.dispose();
    if (Get.isRegistered<IDTextEditingController>()) {
      Get.delete<IDTextEditingController>();
    }
    if (Get.isRegistered<TextEditingController>()) {
      Get.delete<TextEditingController>();
    }
    super.dispose();
  }

  @override
  void onWindowEvent(String eventName) {
    super.onWindowEvent(eventName);
    if (eventName == 'minimize') {
      isWindowMinimized = true;
    } else if (eventName == 'maximize' || eventName == 'restore') {
      if (isWindowMinimized && isWindows) {
        // windows can't update when minimized.
        Get.forceAppUpdate();
      }
      isWindowMinimized = false;
    }
  }

  @override
  void onWindowEnterFullScreen() {
    // Remove edge border by setting the value to zero.
    stateGlobal.resizeEdgeSize.value = 0;
  }

  @override
  void onWindowLeaveFullScreen() {
    // Restore edge border to default edge size.
    stateGlobal.resizeEdgeSize.value = stateGlobal.isMaximized.isTrue
        ? kMaximizeEdgeSize
        : windowResizeEdgeSize;
  }

  @override
  void onWindowClose() {
    super.onWindowClose();
    bind.mainOnMainWindowClose();
  }

  void onFocusChanged() {
    _idInputFocused.value = _idFocusNode.hasFocus;
    if (_idFocusNode.hasFocus) {
      if (_allPeersLoader.needLoad) {
        _allPeersLoader.getAllPeers();
      }

      final textLength = _idEditingController.value.text.length;
      // Select all to facilitate removing text, just following the behavior of address input of chrome.
      _idEditingController.selection =
          TextSelection(baseOffset: 0, extentOffset: textLength);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isWindows) return _buildWindowsHome(context);
    final isOutgoingOnly = bind.isOutgoingOnly();
    return Column(
      children: [
        Expanded(
            child: Column(
          children: [
            Row(
              children: [
                Flexible(child: _buildRemoteIDTextField(context)),
              ],
            ).marginOnly(top: 22),
            SizedBox(height: 12),
            Divider().paddingOnly(right: 12),
            Expanded(child: PeerTabPage()),
          ],
        ).paddingOnly(left: 12.0)),
        if (!isOutgoingOnly) const Divider(height: 1),
        if (!isOutgoingOnly) OnlineStatusWidget()
      ],
    );
  }

  Widget _buildWindowsHome(BuildContext context) {
    final isOutgoingOnly = bind.isOutgoingOnly();
    final shell =
        context.findAncestorWidgetOfExactType<Stage1HomeShell>() != null;
    final section = shell ? Stage1Workspace.of(context)?.section : null;
    return Stage1DevicePage(
      section: section, shell: shell, translate: translate,
      searchFocus: _searchFocus,
      header: (title, showViews) => Stage1DeviceHeader(
          searchFocus: _searchFocus, title: title, showViews: showViews),
      quick: () => _buildRemoteIDTextField(context),
      devices: const PeerTabPage(),
      status: isOutgoingOnly ? null : OnlineStatusWidget(),
    );
  }

  /// Callback for the connect button.
  /// Connects to the selected peer.
  void onConnect(
      {bool isFileTransfer = false,
      bool isViewCamera = false,
      bool isTerminal = false,
      bool isTcpTunneling = false}) {
    final id = isWindows ? normalizeLanInput(_idController.id) : _idController.id;
    connect(context, id,
        isFileTransfer: isFileTransfer,
        isViewCamera: isViewCamera,
        isTerminal: isTerminal,
        isTcpTunneling: isTcpTunneling);
  }

  MenuEntrySubMenu<String> _requestApprovalMenu(BuildContext context,
      {required bool shell}) {
    MenuEntryButton<String> action(String title,
            {bool isFileTransfer = false,
            bool isViewCamera = false,
            bool isTerminal = false,
            bool isTcpTunneling = false}) =>
        MenuEntryButton<String>(
          childBuilder: (style) => shell
              ? Stage1QuickConnect.menuLabel(
                  context,
                  isFileTransfer
                      ? Icons.folder_rounded
                      : isViewCamera
                          ? Icons.videocam_outlined
                          : isTerminal
                              ? Icons.terminal_rounded
                              : isTcpTunneling
                                  ? Icons.swap_horiz_rounded
                                  : Icons.desktop_windows_rounded,
                  translate(title),
                  style)
              : Text(translate(title), style: style),
          proc: () => connect(context, isWindows ? normalizeLanInput(_idController.id) : _idController.id,
              loginMethod: 'request-approval',
              isFileTransfer: isFileTransfer,
              isViewCamera: isViewCamera,
              isTerminal: isTerminal,
              isTcpTunneling: isTcpTunneling),
          padding: EdgeInsets.symmetric(horizontal: kDesktopMenuPadding.left),
          dismissOnClicked: true,
        );

    return MenuEntrySubMenu<String>(
      text: translate('Request approval'),
      dismissParentOnCanceled: true,
      padding: EdgeInsets.symmetric(horizontal: kDesktopMenuPadding.left),
      arrowScale: MenuConfig.iconScale,
      entries: [
        action('Connect'),
        action('Transfer file', isFileTransfer: true),
        if (!isViewCameraMenuHidden())
          action('View camera', isViewCamera: true),
        if (!isTerminalMenuHidden())
          action('${translate('Terminal')} (beta)', isTerminal: true),
        if (isDesktop && !isTcpTunnelingMenuHidden())
          action('TCP tunneling', isTcpTunneling: true),
      ],
    );
  }

  /// UI for the remote ID TextField.
  /// Search for a peer.
  Widget _buildRemoteIDTextField(BuildContext context) {
    final shell = isWindows &&
        context.findAncestorWidgetOfExactType<Stage1HomeShell>() != null;
    final files =
        shell && Stage1Workspace.of(context)?.section == Stage1Section.files;
    final title = (isWindows
            ? Row(children: [
                Expanded(
                  child: Text(translate('Control Remote Desktop'),
                      style: Theme.of(context).textTheme.titleLarge),
                ),
                Tooltip(
                  waitDuration: const Duration(milliseconds: 300),
                  message: translate('id_input_tip'),
                  child: Icon(Icons.help_outline_outlined,
                      size: 16,
                      color: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.color
                          ?.withOpacity(.5)),
                ),
              ])
            : getConnectionPageTitle(context, false))
        .marginOnly(bottom: 15);
    final input = Row(
      children: [
        Expanded(
            child: RawAutocomplete<Peer>(
          optionsBuilder: (TextEditingValue textEditingValue) {
            if (textEditingValue.text == '') {
              _autocompleteOpts = const Iterable<Peer>.empty();
            } else if (_allPeersLoader.peers.isEmpty &&
                !_allPeersLoader.isPeersLoaded) {
              Peer emptyPeer = Peer(
                id: '',
                username: '',
                hostname: '',
                alias: '',
                platform: '',
                tags: [],
                hash: '',
                password: '',
                forceAlwaysRelay: false,
                rdpPort: '',
                rdpUsername: '',
                loginName: '',
                device_group_name: '',
                note: '',
              );
              _autocompleteOpts = [emptyPeer];
            } else {
              String textWithoutSpaces =
                  textEditingValue.text.replaceAll(" ", "");
              if (int.tryParse(textWithoutSpaces) != null) {
                textEditingValue = TextEditingValue(
                  text: textWithoutSpaces,
                  selection: textEditingValue.selection,
                );
              }
              String textToFind = textEditingValue.text.toLowerCase();
              _autocompleteOpts = _allPeersLoader.peers
                  .where((peer) =>
                      peer.id.toLowerCase().contains(textToFind) ||
                      peer.username.toLowerCase().contains(textToFind) ||
                      peer.hostname.toLowerCase().contains(textToFind) ||
                      peer.alias.toLowerCase().contains(textToFind))
                  .toList();
              _allPeersLoader.queryOnlines(_autocompleteOpts);
            }
            return _autocompleteOpts;
          },
          focusNode: _idFocusNode,
          textEditingController: _idEditingController,
          fieldViewBuilder: (
            BuildContext context,
            TextEditingController fieldTextEditingController,
            FocusNode fieldFocusNode,
            VoidCallback onFieldSubmitted,
          ) {
            updateTextAndPreserveSelection(
                fieldTextEditingController, _idController.text);
            return Obx(() => stage1IdField(context,
              translate: translate, shell: shell, focused: _idInputFocused.value,
              fieldFocusNode: fieldFocusNode, fieldTextEditingController: fieldTextEditingController,
              formatters: [IDTextInputFormatter()], onChanged: (v) => _idController.id = v,
              onSubmitted: (_) => onConnect(isFileTransfer: files),
            ).workaroundFreezeLinuxMint());
          },
          onSelected: (option) {
            setState(() {
              _idController.id = option.id;
              FocusScope.of(context).unfocus();
            });
          },
          optionsViewBuilder: (BuildContext context,
              AutocompleteOnSelected<Peer> onSelected, Iterable<Peer> options) {
            options = _autocompleteOpts;
            double maxHeight = options.length * 50;
            if (options.length == 1) {
              maxHeight = 52;
            } else if (options.length == 3) {
              maxHeight = 146;
            } else if (options.length == 4) {
              maxHeight = 193;
            }
            maxHeight = maxHeight.clamp(0, 200);

            return Align(
              alignment: Alignment.topLeft,
              child: Container(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.3),
                        blurRadius: 5,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: Material(
                        elevation: 4,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: maxHeight,
                            maxWidth: 319,
                          ),
                          child: _allPeersLoader.peers.isEmpty &&
                                  !_allPeersLoader.isPeersLoaded
                              ? Container(
                                  height: 80,
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ))
                              : Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: ListView(
                                    children: options
                                        .map((peer) => AutocompletePeerTile(
                                            onSelect: () => onSelected(peer),
                                            peer: peer))
                                        .toList(),
                                  ),
                                ),
                        ),
                      ))),
            );
          },
        )),
      ],
    );
    final actions = Obx(() => stage1ConnectActions(context,
        translate: translate, files: files, menuOpen: _menuOpen.value,
        isWindows: isWindows, shell: shell, legacyIcon: IconFont.more,
        onConnect: () => onConnect(isFileTransfer: files),
        onMenu: (context, offset) async {
        _menuOpen.value = true;
        final x = offset.dx;
        final y = offset.dy;
        var position = RelativeRect.fromLTRB(x, y, x, y);
        const legacy = MenuConfig(
            commonColor: CustomPopupMenuTheme.commonColor,
            height: CustomPopupMenuTheme.height,
            dividerHeight: CustomPopupMenuTheme.dividerHeight);
        var config = legacy;
        double? menuWidth;
        if (shell) {
          final box = context.findRenderObject() as RenderBox;
          final overlay = Navigator.of(context)
              .overlay!.context.findRenderObject() as RenderBox;
          final bounds = MatrixUtils.transformRect(
              box.getTransformTo(overlay), Offset.zero & box.size);
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          menuWidth = max(184.0, 164 * scale);
          final left = Directionality.of(context) == TextDirection.ltr
              ? bounds.right - menuWidth
              : bounds.left;
          position = RelativeRect.fromRect(
              Rect.fromLTWH(left, bounds.bottom + 6, menuWidth, 0),
              Offset.zero & overlay.size);
          config = MenuConfig(
              commonColor: Stage1HomeStyle.accent(context),
              height: max(34.0, 20 * scale + 8),
              dividerHeight: 9);
        }
        await mod_menu
            .showMenu(
          context: context,
          position: position,
          constraints: menuWidth == null
              ? null
              : BoxConstraints(minWidth: menuWidth),
          menuWrapper: shell
              ? (child) => Stage1QuickConnect.menu(context, child)
              : null,
          items: [
            (
              'Transfer file',
              Icons.folder_rounded,
              () => onConnect(isFileTransfer: true)
            ),
            if (!isViewCameraMenuHidden())
              (
                'View camera',
                Icons.videocam_outlined,
                () => onConnect(isViewCamera: true)
              ),
            if (!isTerminalMenuHidden())
              (
                '${translate('Terminal')} (beta)',
                Icons.terminal_rounded,
                () => onConnect(isTerminal: true)
              ),
            // `connect` routes this through the
            // desktop path only; the peer card gates
            // it the same way.
            if (isDesktop && !isTcpTunnelingMenuHidden())
              (
                'TCP tunneling',
                Icons.swap_horiz_rounded,
                () => onConnect(isTcpTunneling: true)
              ),
          ]
              .map<MenuEntryBase<String>>(
                  (e) => MenuEntryButton<String>(
                        childBuilder: (style) => shell
                            ? Stage1QuickConnect.menuLabel(
                                context, e.$2, translate(e.$1), style)
                            : Text(translate(e.$1), style: style),
                        proc: () => e.$3(),
                        padding: EdgeInsets.symmetric(
                            horizontal:
                                kDesktopMenuPadding.left),
                        dismissOnClicked: true,
                      ))
              .followedBy([
                MenuEntryDivider<String>(),
                _requestApprovalMenu(context, shell: shell),
              ])
              .map((e) => e.build(context, config))
              .expand((i) => i)
              .toList(),
          elevation: shell ? 5 : 8,
        )
            .then((_) {
          _menuOpen.value = false;
        });
        }));
    if (isWindows) {
      return Stage1QuickConnect(
        home: shell,
        title: shell && translate('Connect') == '连接'
            ? '快速连接'
            : translate('Control Remote Desktop'),
        hint: translate('id_input_tip'),
        input: input,
        actions: actions,
      );
    }
    final w = Container(
      width: 320 + 20 * 2,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
      decoration: BoxDecoration(
          borderRadius: const BorderRadius.all(Radius.circular(13)),
          border: Border.all(color: Theme.of(context).colorScheme.background)),
      child: Ink(child: Column(children: [title, input, actions])),
    );
    return Container(
        constraints: const BoxConstraints(maxWidth: 600), child: w);
  }
}
