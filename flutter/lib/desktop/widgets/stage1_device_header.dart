import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../common.dart';
import '../../common/widgets/peer_card.dart';
import '../../common/widgets/peers_view.dart';
import '../../consts.dart';
import '../../models/platform_model.dart';
import 'package:stage1_settings_ui/stage1_window_ui.dart'
    show Stage1SearchHeader;
export 'package:stage1_settings_ui/stage1_window_ui.dart' show Stage1DevicePage;

class Stage1DeviceHeader extends StatelessWidget {
  const Stage1DeviceHeader(
      {super.key,
      required this.searchFocus,
      required this.title,
      this.showViews = true});

  final bool showViews;

  final FocusNode searchFocus;
  final Widget title;

  @override
  Widget build(BuildContext context) => Obx(() => Stage1SearchHeader(
        title: title,
        showViews: showViews,
        searchFocus: searchFocus,
        translate: translate,
        controller: peerSearchTextController,
        onChanged: (value) => peerSearchText.value = value,
        fixed: isOptionFixed(kOptionPeerCardUiType),
        current: peerCardUiType.value,
        onSelect: (type) async {
          if (isOptionFixed(kOptionPeerCardUiType)) return;
          peerCardUiType.value = type;
          await bind.setLocalFlutterOption(
              k: kOptionPeerCardUiType, v: type.index.toString());
        },
      ));
}
