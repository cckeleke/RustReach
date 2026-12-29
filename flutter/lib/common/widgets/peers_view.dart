import 'dart:async';
import 'dart:collection';

import 'package:dynamic_layouts/dynamic_layouts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/ab_model.dart';
import 'package:flutter_hbb/models/peer_tab_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:window_manager/window_manager.dart';

import '../../common.dart';
import 'package:stage1_settings_ui/stage1_settings_ui.dart' show Stage1BusyIndicator;
import '../../models/peer_model.dart';
import '../../models/platform_model.dart';
import 'peer_card.dart';
import '../../desktop/widgets/stage1_home_shell.dart';
import '../../desktop/widgets/stage1_device_grid.dart';

typedef PeerFilter = bool Function(Peer peer);
typedef PeerCardBuilder = Widget Function(Peer peer);

class PeerSortType {
  static const String remoteId = 'Remote ID';
  static const String remoteHost = 'Remote Host';
  static const String username = 'Username';
  static const String status = 'Status';

  static List<String> values = [
    PeerSortType.remoteId,
    PeerSortType.remoteHost,
    PeerSortType.username,
    PeerSortType.status
  ];
}

class LoadEvent {
  static const String recent = 'load_recent_peers';
  static const String favorite = 'load_fav_peers';
  static const String lan = 'load_lan_peers';
  static const String addressBook = 'load_address_book_peers';
  static const String group = 'load_group_peers';
}

class PeersModelName {
  static const String recent = 'recent peer';
  static const String favorite = 'fav peer';
  static const String lan = 'discovered peer';
  static const String addressBook = 'address book peer';
  static const String group = 'group peer';
}

/// for peer search text, global obs value
final peerSearchText = "".obs;

/// for peer sort, global obs value
RxString? _peerSort;
RxString get peerSort {
  _peerSort ??= bind.getLocalFlutterOption(k: kOptionPeerSorting).obs;
  return _peerSort!;
}

// list for listener
RxList<RxString> get obslist => [peerSearchText, peerSort].obs;

final peerSearchTextController =
    TextEditingController(text: peerSearchText.value);

Widget homePeersView({required EdgeInsets? menuPadding,
    required VoidCallback onManage, required VoidCallback onRecent}) =>
    _PeersView(
      key: const ValueKey('stage1-home-peers'),
      peers: gFFI.recentPeersModel,
      peerTabIndex: PeerTabIndex.recent,
      peerCardBuilder: (peer) => RecentPeerCard(peer: peer, menuPadding: menuPadding),
      favorites: FavoritePeersView(menuPadding: menuPadding),
      onManage: onManage,
      onRecent: onRecent,
    );

class _PeersView extends StatefulWidget {
  final FavoritePeersView? favorites;
  final VoidCallback? onManage, onRecent;
  final Peers peers;
  final PeerFilter? peerFilter;
  final PeerCardBuilder peerCardBuilder;
  final PeerTabIndex peerTabIndex;

  const _PeersView(
      {required this.peers,
      required this.peerCardBuilder,
      required this.peerTabIndex,
      this.favorites, this.onManage, this.onRecent,
      this.peerFilter,
      Key? key})
      : super(key: key);

  @override
  _PeersViewState createState() => _PeersViewState();
}

/// State for the peer widget.
class _PeersViewState extends State<_PeersView>
    with WindowListener, WidgetsBindingObserver {
  static const int _maxQueryCount = 3;
  final HashMap<String, String> _emptyMessages = HashMap.from({
    LoadEvent.recent: 'empty_recent_tip',
    LoadEvent.favorite: 'empty_favorite_tip',
    LoadEvent.lan: 'empty_lan_tip',
    LoadEvent.addressBook: 'empty_address_book_tip',
  });
  final space = (isDesktop || isWebDesktop) ? 12.0 : 8.0;
  final _curPeers = <String>{};
  var _lastChangeTime = DateTime.now();
  var _lastQueryPeers = <String>{};
  var _lastQueryTime = DateTime.now();
  var _lastWindowRestoreTime = DateTime.now();
  var _queryCount = 0;
  var _exit = false;
  bool _isActive = true;

  final _scrollController = ScrollController();

  _PeersViewState() {
    _startCheckOnlines();
  }

  @override
  void initState() {
    if (widget.favorites != null) {
      bind.mainLoadRecentPeers();
      bind.mainLoadFavPeers();
    }
    windowManager.addListener(this);
    WidgetsBinding.instance.addObserver(this);
    super.initState();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    WidgetsBinding.instance.removeObserver(this);
    _exit = true;
    super.dispose();
  }

  @override
  void onWindowFocus() {
    _queryCount = 0;
    _isActive = true;
  }

  @override
  void onWindowBlur() {
    // We need this comparison because window restore (on Windows) also triggers `onWindowBlur()`.
    // Maybe it's a bug of the window manager, but the source code seems to be correct.
    //
    // Although `onWindowRestore()` is called after `onWindowBlur()` in my test,
    // we need the following comparison to ensure that `_isActive` is true in the end.
    if (isWindows &&
        DateTime.now().difference(_lastWindowRestoreTime) <
            const Duration(milliseconds: 300)) {
      return;
    }
    _queryCount = _maxQueryCount;
    _isActive = false;
  }

  @override
  void onWindowRestore() {
    // Window restore (on MacOS and Linux) also triggers `onWindowFocus()`.
    // But on Windows, it triggers `onWindowBlur()`, maybe it's a bug of the window manager.
    if (!isWindows) return;
    _queryCount = 0;
    _isActive = true;
    _lastWindowRestoreTime = DateTime.now();
  }

  @override
  void onWindowMinimize() {
    // Window minimize also triggers `onWindowBlur()`.
  }

  // This function is required for mobile.
  // `onWindowFocus` works fine for desktop.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (isDesktop || isWebDesktop) return;
    if (state == AppLifecycleState.resumed) {
      _isActive = true;
      _queryCount = 0;
    } else if (state == AppLifecycleState.inactive) {
      _isActive = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // We should avoid too many rebuilds. MacOS(m1, 14.6.1) on Flutter 3.19.6.
    // Continuous rebuilds of `ChangeNotifierProvider` will cause memory leak.
    // Simple demo can reproduce this issue.
    final favorites = widget.favorites;
    if (favorites != null) {
      final fav = gFFI.favoritePeersModel;
      return ListenableBuilder(
        listenable: Listenable.merge([widget.peers, fav]),
        builder: (context, _) => Obx(() {
          final query = peerSearchText.value.trim().toLowerCase();
          return FutureBuilder<({List<Peer> peers, int favorites})>(
            future: _homeMatches(fav, query),
            builder: (context, snapshot) {
              if (snapshot.hasError) return Center(child: Text(translate('Error')));
              final data = snapshot.data;
              if (data == null) {
                return Center(child: isDesktop && !isWeb
                    ? const Stage1BusyIndicator()
                    : const CircularProgressIndicator());
              }
              if (snapshot.connectionState == ConnectionState.done &&
                  query.isNotEmpty && data.peers.isEmpty) {
                return Stage1EmptySearch(translate: translate, onClear: () {
                  peerSearchTextController.clear();
                  peerSearchText.value = '';
                });
              }
              if (isMobile) {
                // A batch operation always belongs to a single category.
                final count = data.favorites;
                final recent = data.peers.skip(count).toList();
                gFFI.peerTabModel.setCurrentTabCachedPeers(recent);
                if (data.peers.isEmpty) {
                  return Center(child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Text(translate('empty_recent_tip'), textAlign: TextAlign.center)));
                }
                Widget card(int i) {
                  final peer = data.peers[i];
                  return VisibilityDetector(key: ValueKey(_cardId(peer.id)),
                    onVisibilityChanged: onVisibilityChanged,
                    child: i < count ? favorites.peerCardBuilder(peer) : widget.peerCardBuilder(peer));
                }
                final zh = translate('Connect') == '连接';
                Widget heading(String text, VoidCallback? onTap) => Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(onPressed: onTap,
                    icon: const Icon(Icons.chevron_right_rounded, size: 18),
                    label: Text(text)));
                return CustomScrollView(slivers: [
                  if (count > 0) ...[
                    SliverToBoxAdapter(child: heading(zh ? '常用设备' : translate('Favorites'), widget.onManage)),
                    SliverToBoxAdapter(child: SizedBox(
                      height: (90 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.5)).toDouble(),
                      child: ListView.separated(scrollDirection: Axis.horizontal,
                        itemCount: count, separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, i) => SizedBox(
                          width: (MediaQuery.sizeOf(context).width - 64).clamp(225.0, 320.0).toDouble(),
                          child: card(i))))),
                    if (recent.isNotEmpty)
                      SliverToBoxAdapter(child: Padding(
                        padding: const EdgeInsets.fromLTRB(10,16,10,10),
                        child: Text(translate('Recent sessions'),style: Theme.of(context).textTheme.titleSmall))),
                  ],
                  SliverList(delegate: SliverChildBuilderDelegate(
                    (_, i) => Padding(padding: const EdgeInsets.only(bottom: 8),child: card(count+i)),
                    childCount: recent.length)),
                ]);
              }
              return Obx(() => Stage1DeviceGrid(translate: translate,
                count: data.peers.length, favoriteCount: data.favorites,
                searching: query.isNotEmpty, list: peerCardUiType.value == PeerUiType.list,
                onManage: widget.onManage, onRecent: widget.onRecent,
                itemBuilder: (context, index) {
                  final peer = data.peers[index];
                  return VisibilityDetector(
                    key: ValueKey(_cardId(peer.id)), onVisibilityChanged: onVisibilityChanged,
                    child: index < data.favorites
                        ? favorites.peerCardBuilder(peer)
                        : widget.peerCardBuilder(peer),
                  );
                },
              ));
            },
          );
        }),
      );
    }
    return ChangeNotifierProvider<Peers>.value(
      value: widget.peers,
      child: Consumer<Peers>(builder: (context, peers, child) {
        if (peers.peers.isEmpty) {
          gFFI.peerTabModel.setCurrentTabCachedPeers([]);
          final recent = context.dependOnInheritedWidgetOfExactType<Stage1RecentLayout>();
          if (recent != null) {
            return recent.wrap(0, false, Center(child: Text(
                translate('empty_recent_tip'), textAlign: TextAlign.center)));
          }
          final tab = widget.peerTabIndex;
          if (isWindows &&
              context.findAncestorWidgetOfExactType<Stage1HomeShell>() != null &&
              (tab == PeerTabIndex.fav || tab == PeerTabIndex.lan)) {
            final zh = translate('Connect') == '连接';
            final message = zh
                ? (tab == PeerTabIndex.lan ? '暂未发现局域网设备' : '还没有收藏设备')
                : translate(_emptyMessages[peers.loadEvent] ?? 'Empty');
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            );
          }
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Text(translate(_emptyMessages[peers.loadEvent] ?? 'Empty'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
          );
        } else {
          return _buildPeersView(peers);
        }
      }),
    );
  }

  // Preserve source identity for each menu. Never put mixed rows in the
  // single-category shift-selection cache.
  Future<({List<Peer> peers, int favorites})> _homeMatches(Peers fav, String query) async {
    final seen = <String>{};
    final result = <Peer>[];
    Future<void> append(List<Peer> peers, PeerTabIndex tab) async {
      final candidates = peers.where((peer) => !seen.contains(peer.id)).toList();
      final matches = query.isEmpty ? null : await Future.wait(
          candidates.map((peer) => matchPeer(query, peer, tab)));
      for (var i = 0; i < candidates.length && result.length < 1000; i++) {
        if ((matches == null || matches[i]) && seen.add(candidates[i].id)) {
          result.add(candidates[i]);
        }
      }
    }
    await append(fav.peers, PeerTabIndex.fav);
    final count = result.length;
    if (count < 1000) await append(widget.peers.peers, PeerTabIndex.recent);
    return (peers: result, favorites: count);
  }

  onVisibilityChanged(VisibilityInfo info) {
    final peerId = _peerId((info.key as ValueKey).value);
    if (info.visibleFraction > 0.00001) {
      _curPeers.add(peerId);
    } else {
      _curPeers.remove(peerId);
    }
    _lastChangeTime = DateTime.now();
  }

  String _cardId(String id) => widget.peers.name + id;
  String _peerId(String cardId) => cardId.replaceAll(widget.peers.name, '');

  Widget _buildPeersView(Peers peers) {
    final updateEvent = peers.event;
    final body = ObxValue<RxList>((filters) {
      return FutureBuilder<List<Peer>>(
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            var peers = snapshot.data!;
            if (peers.length > 1000) peers = peers.sublist(0, 1000);
            gFFI.peerTabModel.setCurrentTabCachedPeers(peers);
            buildOnePeer(Peer peer, bool isPortrait) {
              final visibilityChild = VisibilityDetector(
                key: ValueKey(_cardId(peer.id)),
                onVisibilityChanged: onVisibilityChanged,
                child: widget.peerCardBuilder(peer),
              );
              // `Provider.of<PeerTabModel>(context)` will causes infinete loop.
              // Because `gFFI.peerTabModel.setCurrentTabCachedPeers(peers)` will trigger `notifyListeners()`.
              //
              // No need to listen the currentTab change event.
              // Because the currentTab change event will trigger the peers change event,
              // and the peers change event will trigger _buildPeersView().
              return !isPortrait
                  ? Obx(() => peerCardUiType.value == PeerUiType.list
                      ? Container(height: 45, child: visibilityChild)
                      : peerCardUiType.value == PeerUiType.grid
                          ? SizedBox(
                              width: 220, height: 140, child: visibilityChild)
                          : SizedBox(
                              width: 220, height: 42, child: visibilityChild))
                  : Container(child: visibilityChild);
            }

            // We should avoid too many rebuilds. Win10(Some machines) on Flutter 3.19.6.
            // Continuous rebuilds of `ListView.builder` will cause memory leak.
            // Simple demo can reproduce this issue.
            final home = isWindows && context.findAncestorWidgetOfExactType<Stage1HomeShell>() != null;
            final Widget child = Obx(() => home && !stateGlobal.isPortrait.isTrue &&
                    peerCardUiType.value == PeerUiType.grid
                ? Stage1DeviceGrid(translate: translate,
                    count: peers.length,
                    itemBuilder: (context, index) => buildOnePeer(peers[index], false),
                  )
                : stateGlobal.isPortrait.isTrue
                ? ListView.builder(
                    itemCount: peers.length,
                    itemBuilder: (BuildContext context, int index) {
                      return buildOnePeer(peers[index], true).marginOnly(
                          top: index == 0 ? 0 : space / 2, bottom: space / 2);
                    },
                  )
                : peerCardUiType.value == PeerUiType.list
                    ? ListView.builder(
                        controller: _scrollController,
                        itemCount: peers.length,
                        itemBuilder: (BuildContext context, int index) {
                          return buildOnePeer(peers[index], false).marginOnly(
                              right: space,
                              top: index == 0 ? 0 : space / 2,
                              bottom: space / 2);
                        },
                      )
                    : DynamicGridView.builder(
                        gridDelegate: SliverGridDelegateWithWrapping(
                            mainAxisSpacing: space / 2,
                            crossAxisSpacing: space),
                        itemCount: peers.length,
                        itemBuilder: (BuildContext context, int index) {
                          return buildOnePeer(peers[index], false);
                        }));

            if (updateEvent == UpdateEvent.load) {
              _curPeers.clear();
              _curPeers.addAll(peers.map((e) => e.id));
              _queryOnlines(true);
            }
            final recent = home
                ? context.dependOnInheritedWidgetOfExactType<Stage1RecentLayout>()
                : null;
            if (recent != null) {
              final searching = peerSearchText.value.trim().isNotEmpty;
              return recent.wrap(peers.length, searching,
                  searching && peers.isEmpty && snapshot.connectionState == ConnectionState.done
                      ? Stage1EmptySearch(translate: translate, onClear: () {
                          peerSearchTextController.clear();
                          peerSearchText.value = '';
                        })
                      : Stage1DeviceGrid(translate: translate,
                          count: peers.length, list: true,
                          itemBuilder: (context, index) => buildOnePeer(peers[index], true),
                        ));
            }
            return child;
          } else {
            return Center(child: isDesktop && !isWeb
                ? const Stage1BusyIndicator()
                : const CircularProgressIndicator());
          }
        },
        future: matchPeers(filters[0].value, filters[1].value, peers.peers),
      );
    }, obslist);

    return body;
  }

  var _queryInterval = const Duration(seconds: 20);

  void _startCheckOnlines() {
    () async {
      final p = await bind.mainIsUsingPublicServer();
      if (!p) {
        _queryInterval = const Duration(seconds: 6);
      }
      while (!_exit) {
        final now = DateTime.now();
        if (!setEquals(_curPeers, _lastQueryPeers)) {
          if (now.difference(_lastChangeTime) > const Duration(seconds: 1)) {
            _queryOnlines(false);
          }
        } else {
          final skipIfIsWeb =
              isWeb && !(stateGlobal.isWebVisible && stateGlobal.isInMainPage);
          final skipIfMobile =
              (isAndroid || isIOS) && !stateGlobal.isInMainPage;
          final skipIfNotActive = skipIfIsWeb || skipIfMobile || !_isActive;
          if (!skipIfNotActive && (_queryCount < _maxQueryCount || !p)) {
            if (now.difference(_lastQueryTime) >= _queryInterval) {
              if (_curPeers.isNotEmpty) {
                bind.queryOnlines(ids: _curPeers.toList(growable: false));
                _lastQueryTime = DateTime.now();
                _queryCount += 1;
              }
            }
          }
        }
        await Future.delayed(const Duration(milliseconds: 300));
      }
    }();
  }

  _queryOnlines(bool isLoadEvent) {
    if (_curPeers.isNotEmpty) {
      bind.queryOnlines(ids: _curPeers.toList(growable: false));
      _queryCount = 0;
    }
    _lastQueryPeers = {..._curPeers};
    if (isLoadEvent) {
      _lastChangeTime = DateTime.now();
    } else {
      _lastQueryTime = DateTime.now().subtract(_queryInterval);
    }
  }

  Future<List<Peer>>? matchPeers(
      String searchText, String sortedBy, List<Peer> peers) async {
    if (widget.peerFilter != null) {
      peers = peers.where((peer) => widget.peerFilter!(peer)).toList();
    }

    // fallback to id sorting
    if (!PeerSortType.values.contains(sortedBy)) {
      sortedBy = PeerSortType.remoteId;
      bind.setLocalFlutterOption(
        k: kOptionPeerSorting,
        v: sortedBy,
      );
    }

    if (widget.peers.loadEvent != LoadEvent.recent) {
      switch (sortedBy) {
        case PeerSortType.remoteId:
          peers.sort((p1, p2) => p1.getId().compareTo(p2.getId()));
          break;
        case PeerSortType.remoteHost:
          peers.sort((p1, p2) =>
              p1.hostname.toLowerCase().compareTo(p2.hostname.toLowerCase()));
          break;
        case PeerSortType.username:
          peers.sort((p1, p2) =>
              p1.username.toLowerCase().compareTo(p2.username.toLowerCase()));
          break;
        case PeerSortType.status:
          peers.sort((p1, p2) => p1.online ? -1 : 1);
          break;
      }
    }

    searchText = searchText.trim();
    if (searchText.isEmpty) {
      return peers;
    }
    searchText = searchText.toLowerCase();
    final matches = await Future.wait(
        peers.map((peer) => matchPeer(searchText, peer, widget.peerTabIndex)));
    final filteredList = List<Peer>.empty(growable: true);
    for (var i = 0; i < peers.length; i++) {
      if (matches[i]) {
        filteredList.add(peers[i]);
      }
    }

    return filteredList;
  }
}

abstract class BasePeersView extends StatelessWidget {
  final PeerTabIndex peerTabIndex;
  final PeerFilter? peerFilter;
  final PeerCardBuilder peerCardBuilder;

  const BasePeersView({
    Key? key,
    required this.peerTabIndex,
    this.peerFilter,
    required this.peerCardBuilder,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    Peers peers;
    switch (peerTabIndex) {
      case PeerTabIndex.recent:
        peers = gFFI.recentPeersModel;
        break;
      case PeerTabIndex.fav:
        peers = gFFI.favoritePeersModel;
        break;
      case PeerTabIndex.lan:
        peers = gFFI.lanPeersModel;
        break;
      case PeerTabIndex.ab:
        peers = gFFI.abModel.peersModel;
        break;
      case PeerTabIndex.group:
        peers = gFFI.groupModel.peersModel;
        break;
    }
    return _PeersView(
        peers: peers,
        peerFilter: peerFilter,
        peerCardBuilder: peerCardBuilder,
        peerTabIndex: peerTabIndex);
  }
}

class RecentPeersView extends BasePeersView {
  RecentPeersView(
      {Key? key, EdgeInsets? menuPadding, ScrollController? scrollController})
      : super(
          key: key,
          peerTabIndex: PeerTabIndex.recent,
          peerCardBuilder: (Peer peer) => RecentPeerCard(
            peer: peer,
            menuPadding: menuPadding,
          ),
        );

  @override
  Widget build(BuildContext context) {
    final widget = super.build(context);
    bind.mainLoadRecentPeers();
    return widget;
  }
}

class FavoritePeersView extends BasePeersView {
  FavoritePeersView(
      {Key? key, EdgeInsets? menuPadding, ScrollController? scrollController})
      : super(
          key: key,
          peerTabIndex: PeerTabIndex.fav,
          peerCardBuilder: (Peer peer) => FavoritePeerCard(
            peer: peer,
            menuPadding: menuPadding,
          ),
        );

  @override
  Widget build(BuildContext context) {
    final widget = super.build(context);
    bind.mainLoadFavPeers();
    return widget;
  }
}

class DiscoveredPeersView extends BasePeersView {
  DiscoveredPeersView(
      {Key? key, EdgeInsets? menuPadding, ScrollController? scrollController})
      : super(
          key: key,
          peerTabIndex: PeerTabIndex.lan,
          peerCardBuilder: (Peer peer) => DiscoveredPeerCard(
            peer: peer,
            menuPadding: menuPadding,
          ),
        );

  @override
  Widget build(BuildContext context) {
    return _LanScanScope(child: super.build(context));
  }
}

class _LanScanScope extends StatefulWidget {
  const _LanScanScope({required this.child});
  final Widget child;

  @override
  State<_LanScanScope> createState() => _LanScanScopeState();
}

class _LanScanScopeState extends State<_LanScanScope> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    bind.mainLoadLanPeers();
    bind.mainDiscover();
    if (isWindows && !isWeb) {
      _timer = Timer.periodic(const Duration(seconds: 15), (_) {
        final state = WidgetsBinding.instance.lifecycleState;
        if (state != AppLifecycleState.hidden &&
            state != AppLifecycleState.paused &&
            gFFI.peerTabModel.currentTab == PeerTabIndex.lan.index) {
          bind.mainDiscover();
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class AddressBookPeersView extends BasePeersView {
  AddressBookPeersView(
      {Key? key, EdgeInsets? menuPadding, ScrollController? scrollController})
      : super(
          key: key,
          peerTabIndex: PeerTabIndex.ab,
          peerFilter: (Peer peer) =>
              _hitTag(gFFI.abModel.selectedTags, peer.tags),
          peerCardBuilder: (Peer peer) => AddressBookPeerCard(
            peer: peer,
            menuPadding: menuPadding,
          ),
        );

  static bool _hitTag(List<dynamic> selectedTags, List<dynamic> idents) {
    if (selectedTags.isEmpty) {
      return true;
    }
    // The result of a no-tag union with normal tags, still allows normal tags to perform union or intersection operations.
    final selectedNormalTags =
        selectedTags.where((tag) => tag != kUntagged).toList();
    if (selectedTags.contains(kUntagged)) {
      if (idents.isEmpty) return true;
      if (selectedNormalTags.isEmpty) return false;
    }
    if (gFFI.abModel.filterByIntersection.value) {
      for (final tag in selectedNormalTags) {
        if (!idents.contains(tag)) {
          return false;
        }
      }
      return true;
    } else {
      for (final tag in selectedNormalTags) {
        if (idents.contains(tag)) {
          return true;
        }
      }
      return false;
    }
  }
}

class MyGroupPeerView extends BasePeersView {
  MyGroupPeerView(
      {Key? key, EdgeInsets? menuPadding, ScrollController? scrollController})
      : super(
          key: key,
          peerTabIndex: PeerTabIndex.group,
          peerFilter: filter,
          peerCardBuilder: (Peer peer) => MyGroupPeerCard(
            peer: peer,
            menuPadding: menuPadding,
          ),
        );

  static bool filter(Peer peer) {
    final model = gFFI.groupModel;
    if (model.searchAccessibleItemNameText.isNotEmpty) {
      final text = model.searchAccessibleItemNameText.value.toLowerCase();
      final searchPeersOfUser = model.users.any((user) =>
          user.name == peer.loginName &&
          (user.name.toLowerCase().contains(text) ||
              user.displayNameOrName.toLowerCase().contains(text)));
      final searchPeersOfDeviceGroup =
          peer.device_group_name.toLowerCase().contains(text) &&
              model.deviceGroups.any((g) => g.name == peer.device_group_name);
      if (!searchPeersOfUser && !searchPeersOfDeviceGroup) {
        return false;
      }
    }
    if (model.selectedAccessibleItemName.isNotEmpty) {
      if (model.isSelectedDeviceGroup.value) {
        if (model.selectedAccessibleItemName.value != peer.device_group_name) {
          return false;
        }
      } else {
        if (model.selectedAccessibleItemName.value != peer.loginName) {
          return false;
        }
      }
    }
    return true;
  }
}
