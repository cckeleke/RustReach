import 'package:flutter/material.dart';
import 'stage1_assistance.dart';
import 'stage1_home_shell.dart';
import 'stage1_motion.dart';

class Stage1MainWindow extends StatelessWidget {
  const Stage1MainWindow(
      {super.key, required this.titleBar, required this.body});
  final Widget titleBar;
  final Widget body;

  @override
  Widget build(BuildContext context) =>
      Column(children: [titleBar, Expanded(child: body)]);
}

enum Stage1Section { devices, recent, files }

enum Stage1Panel { assistance, installation, update, settings }

class Stage1WindowBody extends StatelessWidget {
  const Stage1WindowBody(
      {super.key,
      required this.translate,
      required this.section,
      required this.panel,
      required this.open,
      required this.show,
      required this.identity,
      required this.content,
      required this.assistance,
      required this.openDevices,
      this.canOpenRecent = true,
      this.footer = const [],
      this.installation,
      this.update,
      this.settings});
  final String Function(String) translate;
  final Stage1Section section;
  final Stage1Panel? panel;
  final ValueChanged<Stage1Section> open;
  final ValueChanged<Stage1Panel> show;
  final Widget identity, content;
  final Widget Function(VoidCallback) assistance;
  final VoidCallback openDevices;
  final bool canOpenRecent;
  final List<Widget> footer;
  final Stage1Installation? installation, update;
  final Widget? settings;
  @override
  Widget build(BuildContext context) {
    final zh = translate('Connect') == '连接';
    Widget item(Stage1Section page, IconData icon, String label) =>
        Stage1HomeNav(
            icon: icon,
            label: label,
            selected: panel == null && section == page,
            onTap: () => open(page));
    return Stage1HomeShell(
      navigation: [
        item(Stage1Section.devices, Icons.desktop_windows_rounded,
            zh ? '我的设备' : translate('Accessible devices')),
        if (canOpenRecent)
          item(Stage1Section.recent, Icons.access_time_rounded,
              zh ? '最近连接' : translate('Recent sessions')),
        item(Stage1Section.files, Icons.folder_rounded,
            zh ? '文件传输' : translate('Transfer file')),
        const Divider(),
        Stage1HomeNav(
            icon: Icons.support_agent_rounded,
            label: zh ? '远程协助' : translate('Remote control'),
            selected: panel == Stage1Panel.assistance,
            onTap: () => show(Stage1Panel.assistance)),
      ],
      identity: identity,
      footer: [
        if (installation != null)
          Stage1HomeNav(
              icon: Icons.install_desktop_rounded,
              label: installation!.title,
              selected: panel == Stage1Panel.installation,
              onTap: () => show(Stage1Panel.installation)),
        if (update != null)
          Stage1HomeNav(
              icon: Icons.system_update_alt_rounded,
              label: update!.title,
              selected: panel == Stage1Panel.update,
              onTap: () => show(Stage1Panel.update)),
        if (settings != null)
          Stage1HomeNav(
              icon: Icons.settings_outlined,
              label: translate('Settings'),
              selected: panel == Stage1Panel.settings,
              onTap: () => show(Stage1Panel.settings)),
        ...footer,
      ],
      // Keep ConnectionPage's window-close listener and ID controller alive.
      content: Stage1Reveal(
        page: panel ?? section,
        animateOnMount: false,
        child: Stack(fit: StackFit.expand, children: [
          Offstage(
            offstage: panel != null,
            child: ExcludeFocus(excluding: panel != null, child: content),
          ),
          if (panel == Stage1Panel.assistance) assistance(openDevices),
          if (panel == Stage1Panel.installation) installation!,
          if (panel == Stage1Panel.update) update!,
          if (panel == Stage1Panel.settings) settings!,
        ]),
      ),
    );
  }
}
