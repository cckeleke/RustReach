import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../common.dart';
import '../../consts.dart';
import '../../models/peer_tab_model.dart';
import '../../models/platform_model.dart';
import '../pages/desktop_setting_page.dart';
import 'stage1_assistance.dart';
import 'package:stage1_settings_ui/stage1_window_ui.dart'
    show Stage1Panel, Stage1Section, Stage1WindowBody;

export 'package:stage1_settings_ui/stage1_window_ui.dart' show Stage1Section;

class Stage1Workspace extends StatefulWidget {
  const Stage1Workspace(
      {super.key,
      required this.identity,
      required this.footer,
      required this.content,
      required this.assistance,
      this.installation,
      this.update,
      required this.selectRecent});
  final Widget identity;
  final List<Widget> footer;
  final Widget content;
  final Widget Function(VoidCallback openDevices) assistance;
  final Stage1Installation? installation, update;
  final VoidCallback selectRecent;

  static Stage1Scope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Stage1Scope>();

  @override
  Stage1WorkspaceState createState() => Stage1WorkspaceState();
}

class Stage1Scope extends InheritedWidget {
  const Stage1Scope(
      {required this.section,
      required this.open,
      required this.offline,
      this.idFocus,
      required super.child});
  final Set<String> offline;
  final FocusNode? idFocus;
  final Stage1Section section;
  final ValueChanged<Stage1Section> open;
  @override
  bool updateShouldNotify(Stage1Scope oldWidget) =>
      section != oldWidget.section ||
      offline != oldWidget.offline ||
      idFocus != oldWidget.idFocus;
}

class Stage1WorkspaceState extends State<Stage1Workspace> {
  final _idFocus = FocusNode();
  Stage1Panel? _panel;
  SettingsTabKey _settings = SettingsTabKey.general;

  @override
  void didUpdateWidget(Stage1Workspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((_panel == Stage1Panel.installation && widget.installation == null) ||
        (_panel == Stage1Panel.update && widget.update == null)) {
      _panel = null;
    }
  }

  void _show(Stage1Panel? panel) {
    FocusScope.of(context).unfocus();
    setState(() => _panel = panel);
  }

  void _openDevices() {
    _open(Stage1Section.devices);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _panel == null && _section == Stage1Section.devices) {
        _idFocus.requestFocus();
      }
    });
  }

  void showSettings(SettingsTabKey initial) {
    if (bind.isDisableSettings() || DesktopSettingPage.tabKeys.isEmpty) return;
    _settings = initial;
    _show(Stage1Panel.settings);
  }

  Stage1Section _section = Stage1Section.devices;

  static const _event = 'callback_query_onlines';
  Set<String> _offline = const {};

  @override
  void initState() {
    super.initState();
    platformFFI.registerEventHandler(_event, 'stage1-home', (event) async {
      if (!mounted) return;
      final online = (event['onlines'] as String).split(',')..remove('');
      final offline = (event['offlines'] as String).split(',')..remove('');
      // Transport failures also report the whole batch as offline. Only a
      // mixed response proves the server replied. No global peer state changes.
      final next = {..._offline}..removeAll(online);
      if (online.isEmpty) {
        next.removeAll(offline);
      } else {
        next.addAll(offline);
      }
      if (next.length != _offline.length || !_offline.containsAll(next)) {
        setState(() => _offline = next);
      }
    });
  }

  @override
  void dispose() {
    _idFocus.dispose();
    platformFFI.unregisterEventHandler(_event, 'stage1-home');
    super.dispose();
  }

  void _open(Stage1Section next) {
    if (_panel != null) {
      _show(null);
      if (next == _section) return;
    }
    final model = context.read<PeerTabModel>();
    if (model.multiSelectionMode) model.setMultiSelectionMode(false);
    if (model.currentTab != PeerTabIndex.recent.index &&
        model.visibleEnabledOrderedIndexs.contains(PeerTabIndex.recent.index) &&
        !isOptionFixed(kOptionPeerTabIndex)) widget.selectRecent();
    setState(() => _section = next);
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<PeerTabModel>();
    final recent = model.currentTab == PeerTabIndex.recent.index;
    final canOpenRecent =
        model.visibleEnabledOrderedIndexs.contains(PeerTabIndex.recent.index) &&
            (recent || !isOptionFixed(kOptionPeerTabIndex));
    final section = !recent && _section == Stage1Section.recent
        ? Stage1Section.devices
        : _section;
    return Stage1Scope(
        section: section, offline: _offline, idFocus: _idFocus, open: _open,
        child: Stage1WindowBody(
          translate: translate, section: section, panel: _panel, open: _open,
          show: (panel) => panel == Stage1Panel.settings
              ? showSettings(SettingsTabKey.general) : _show(panel),
          identity: widget.identity, content: widget.content,
          installation: widget.installation, update: widget.update,
          assistance: widget.assistance,
          openDevices: _openDevices, footer: widget.footer,
          canOpenRecent: canOpenRecent,
          settings: !bind.isDisableSettings() && DesktopSettingPage.tabKeys.isNotEmpty
              ? DesktopSettingPage(initialTabkey: _settings, embedded: true) : null,
        ));
  }
}
