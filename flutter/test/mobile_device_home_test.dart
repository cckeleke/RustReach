import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/peer_tab_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/mobile/widgets/mobile_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:visibility_detector/visibility_detector.dart';

class _OutgoingClient extends Fake implements RustdeskImpl {
  @override
  bool isOutgoingOnly({dynamic hint}) => true;
  @override
  bool isDisableAb({dynamic hint}) => true;
  @override
  bool isDisableGroupPanel({dynamic hint}) => true;
  @override
  bool mainIsOptionFixed({required String key, dynamic hint}) => false;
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
      name;
  @override
  Future<String> mainGetLastRemoteId({dynamic hint}) async => '';
  @override
  Future<void> mainLoadRecentPeers({dynamic hint}) async {}
  @override
  Future<void> mainLoadLanPeers({dynamic hint}) async {}

  @override
  Future<void> mainLoadFavPeers({dynamic hint}) async {}
  @override
  Future<bool> mainIsUsingPublicServer({dynamic hint}) async => true;
  @override
  Future<void> queryOnlines({required List<String> ids, dynamic hint}) async {}
  @override
  Future<bool> mainPeerHasPassword({required String id, dynamic hint}) async =>
      false;
  @override
  Future<String> mainGetPeerOption(
          {required String id, required String key, dynamic hint}) async =>
      '';
  @override
  bool isIncomingOnly({dynamic hint}) => false;
  @override
  bool isCustomClient({dynamic hint}) => false;
  @override
  Future<List<String>> mainGetFav({dynamic hint}) async => ['111222333'];
}

void main() {
  setUpAll(() async {
    isTest = true;
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    platformFFI.setBindingForTesting(_OutgoingClient());
    await initGlobalFFI();
  });

  testWidgets('mobile home groups favorites and opens a touch menu',
      (tester) async {
    final baseTheme = MyTheme.lightTheme;
    final original = isMobile;
    final fav = gFFI.favoritePeersModel;
    final recent = gFFI.recentPeersModel;
    final oldFav = fav.peers;
    final oldRecent = recent.peers;
    isMobile = true;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 350));
      isMobile = original;
      fav.peers = oldFav;
      recent.peers = oldRecent;
      await tester.binding.setSurfaceSize(null);
    });
    await tester.binding.setSurfaceSize(const Size(320, 568));
    Peer device(String id, String alias) => Peer.fromJson({
          'id': id,
          'alias': alias,
          'platform': 'Windows',
          'hostname': 'studio',
        });
    fav.peers = [device('111222333', 'Pinned')];
    recent.peers = [...fav.peers, device('222333444', 'Latest')];
    await tester.pumpWidget(MaterialApp(
      theme: mobileTheme(baseTheme),
      home: ChangeNotifierProvider.value(
          value: gFFI.peerTabModel,
          child: Scaffold(
              body: homePeersView(
                  menuPadding: null, onManage: () {}, onRecent: () {}))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Pinned'), findsOneWidget);
    expect(find.text('Latest'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Pinned')).dy,
        lessThan(tester.getTopLeft(find.text('Latest')).dy));
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Pinned'));
    await tester.pump();
    expect(gFFI.peerTabModel.currentTab, PeerTabIndex.fav.index);
    expect(gFFI.peerTabModel.multiSelectionMode, isTrue);
    gFFI.peerTabModel.setMultiSelectionMode(false);
    gFFI.peerTabModel.setCurrentTab(PeerTabIndex.recent.index);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
