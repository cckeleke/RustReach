import 'package:flutter/material.dart';

import 'popup_menu.dart';

// Keep the original gated buttons intact. Their translated labels and order
// vary between recent, favourite, LAN and address-book devices.
class Stage1CommonAction extends MenuEntryButton<String> {
  Stage1CommonAction(
      {required this.favorite,
      required super.childBuilder,
      required super.proc,
      super.padding,
      super.dismissOnClicked});
  final bool favorite;
}

List<MenuEntryBase<String>> buildStage1PeerMenu(
    List<MenuEntryBase<String>> entries,
    {required bool zh,
    required VoidCallback onArt,
    required VoidCallback onRefresh}) {
  final common = entries.whereType<Stage1CommonAction>();
  final others = <MenuEntryBase<String>>[];
  for (final entry in entries) {
    if (entry is Stage1CommonAction) continue;
    if (entry is MenuEntryDivider &&
        (others.isEmpty || others.last is MenuEntryDivider)) continue;
    others.add(entry);
  }
  if (others.isNotEmpty && others.last is MenuEntryDivider) others.removeLast();
  MenuEntryButton<String> action(String label, VoidCallback callback) =>
      MenuEntryButton<String>(
          childBuilder: (style) => Text(label, style: style),
          proc: callback,
          dismissOnClicked: true);
  return [
    ...common.where((item) => item.favorite),
    ...common.where((item) => !item.favorite),
    action(zh ? '更换插画' : 'Change illustration', onArt),
    action(zh ? '刷新状态' : 'Refresh', onRefresh),
    if (others.isNotEmpty)
      MenuEntrySubMenu<String>(
          text: zh ? '更多操作' : 'More actions',
          entries: others,
          dismissParentOnCanceled: true),
  ];
}
