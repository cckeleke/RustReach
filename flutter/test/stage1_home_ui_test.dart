import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/peer_card.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:stage1_settings_ui/stage1_window_ui.dart'
    show Stage1DeviceArt, Stage1QuickConnect;
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/connection_page.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_home_style.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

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
      k == kOptionPeerTabVisible ? '[false,false,false,false,false]' : '';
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
}

Future<void> _pumpPage(WidgetTester tester, Brightness brightness,
    {Size size = const Size(900, 650), double scale = 1}) async {
  tester.view.devicePixelRatio = scale;
  tester.view.physicalSize = size * scale;
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(MaterialApp(
    theme: MyTheme.lightTheme,
    darkTheme: MyTheme.darkTheme,
    themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
    builder: (context, child) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: ChangeNotifierProvider.value(
      value: gFFI.peerTabModel,
      child: const Scaffold(body: ConnectionPage()),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder get _remoteIdField => find.descendant(
    of: find.byType(RawAutocomplete<Peer>), matching: find.byType(TextField));

void main() {
  final originalIsTest = isTest;
  setUpAll(() async {
    isTest = true;
    platformFFI.setBindingForTesting(_OutgoingClient());
    await initGlobalFFI();
  });
  tearDownAll(() {
    isTest = originalIsTest;
  });

  testWidgets('phone quick connect keeps the action visible when typing',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(() {
      tester.view.resetViewInsets();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    var pressed = false;
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
      home: Scaffold(
        appBar: AppBar(),
        body: SizedBox(
          width: 288,
          child: Stage1QuickConnect(
            mobile: true,
            home: true,
            title: 'Quick connect',
            hint: 'Remote ID',
            input: const TextField(),
            actions: FilledButton(
              onPressed: () => pressed = true,
              child: const Text('Connect'),
            ),
          ),
        ),
      ),
    ));
    expect(find.text('Quick connect'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456789');
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    expect(find.text('Quick connect'), findsNothing);
    expect(tester.getBottomLeft(find.byType(FilledButton)).dy,
        lessThanOrEqualTo(360));
    await tester.tap(find.text('Connect'));
    expect(pressed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'phone devices keep artwork, identity and menu in both orientations',
      (tester) async {
    final mobile = isMobile;
    final portrait = stateGlobal.isPortrait.value;
    final layout = peerCardUiType.value;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      isMobile = mobile;
      stateGlobal.isPortrait.value = portrait;
      peerCardUiType.value = layout;
    });
    isMobile = true;
    final peer = Peer.fromJson({
      'id': '123456789',
      'alias': 'Workstation',
      'platform': 'Windows',
      'hostname': 'studio',
    });
    for (final height in [null, 140.0, 42.0, 45.0]) {
      stateGlobal.isPortrait.value = height == null;
      peerCardUiType.value = height == 42
          ? PeerUiType.tile
          : height == 45
              ? PeerUiType.list
              : PeerUiType.grid;
      await tester.pumpWidget(MaterialApp(
        theme: height == null ? MyTheme.lightTheme : MyTheme.darkTheme,
        home: ChangeNotifierProvider.value(
          value: gFFI.peerTabModel,
          child: Scaffold(
              body: SizedBox(
            width: height == null ? 288 : 220,
            height: height,
            child: RecentPeerCard(peer: peer),
          )),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(Stage1DeviceArt), findsOneWidget);
      expect(find.text('Workstation'), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets('home tokens follow $brightness and reduced motion',
        (tester) async {
      late BuildContext tokenContext;
      await tester.pumpWidget(MaterialApp(
        theme: brightness == Brightness.dark
            ? MyTheme.darkTheme
            : MyTheme.lightTheme,
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(builder: (context) {
            tokenContext = context;
            return const Stage1HomeSurface(child: SizedBox.expand());
          }),
        ),
      ));
      final canvas = brightness == Brightness.dark
          ? const Color(0xFF1B1E27)
          : const Color(0xFFFAFBFE);
      final surface = brightness == Brightness.dark
          ? const Color(0xFF252932)
          : Colors.white;
      expect(Stage1HomeStyle.canvas(tokenContext), canvas);
      expect(Stage1HomeStyle.surface(tokenContext), surface);
      expect(
          tester
              .widget<ColoredBox>(find.descendant(
                  of: find.byType(Stage1HomeSurface),
                  matching: find.byType(ColoredBox)))
              .color,
          canvas);
      expect(Stage1HomeStyle.panel(tokenContext).color, surface);
      expect(Stage1HomeStyle.panel(tokenContext).borderRadius,
          BorderRadius.circular(Stage1HomeStyle.radius));
      final primary = Stage1HomeStyle.primaryButton(tokenContext);
      final dark = brightness == Brightness.dark;
      expect(primary.animationDuration, Duration.zero);
      expect(primary.backgroundColor!.resolve({}),
          dark ? const Color(0xff9ea6ff) : const Color(0xff5359e9));
      expect(primary.foregroundColor!.resolve({}),
          dark ? const Color(0xff181c34) : Colors.white);
      expect(primary.backgroundColor!.resolve({WidgetState.disabled}),
          isNot(primary.backgroundColor!.resolve({})));
      expect(primary.foregroundColor!.resolve({WidgetState.disabled}),
          isNot(primary.foregroundColor!.resolve({})));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets(
        'home tab uses the homepage accent only when selected $brightness',
        (tester) async {
      const label = 'Recent connections with a long translated label';
      Widget tab(bool selected) => MaterialApp(
            theme: brightness == Brightness.dark
                ? MyTheme.darkTheme
                : MyTheme.lightTheme,
            home: MediaQuery(
              data: const MediaQueryData(
                  disableAnimations: true, textScaler: TextScaler.linear(1.5)),
              child: Scaffold(
                body: Center(
                  child: Stage1HomeTab(
                      icon: Icons.history, label: label, selected: selected),
                ),
              ),
            ),
          );
      await tester.pumpWidget(tab(true));
      expect(find.text(label), findsOneWidget);
      final text = tester.widget<Text>(find.text(label));
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
      final animated = find.descendant(
          of: find.byType(Stage1HomeTab),
          matching: find.byType(AnimatedContainer));
      expect(
          tester.widget<AnimatedContainer>(animated).duration, Duration.zero);
      expect(tester.takeException(), isNull);
      final selectedIcon = tester.widget<Icon>(find.byIcon(Icons.history));
      expect(selectedIcon.color,
          Stage1HomeStyle.accent(tester.element(find.byType(Stage1HomeTab))));
      await tester.pumpWidget(tab(false));
      expect(find.text(label), findsNothing);
      expect(tester.widget<Icon>(find.byIcon(Icons.history)).color,
          isNot(selectedIcon.color));
      expect(find.byIcon(Icons.history), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('home tab fits actual 32px category strip $brightness',
        (tester) async {
      const label = 'Recent connections with a long translated label';
      const stripKey = ValueKey('category-strip');
      await tester.pumpWidget(MaterialApp(
        theme: brightness == Brightness.dark
            ? MyTheme.darkTheme
            : MyTheme.lightTheme,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                key: stripKey,
                width: 300,
                height: 32,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: ReorderableListView(
                        buildDefaultDragHandles: false,
                        scrollDirection: Axis.horizontal,
                        physics: const ClampingScrollPhysics(),
                        onReorder: (_, __) {},
                        children: List.generate(
                            5,
                            (index) => ReorderableDragStartListener(
                                  key: ValueKey(index),
                                  index: index,
                                  child: Tooltip(
                                    message: label,
                                    child: InkWell(
                                      onTap: () {},
                                      child: Stage1HomeTab(
                                        icon: Icons.history,
                                        label: label,
                                        selected: index == 0,
                                      ),
                                    ),
                                  ),
                                )),
                      ),
                    ),
                    const Icon(Icons.more_vert, size: 18),
                  ],
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
      final strip = tester.getRect(find.byKey(stripKey));
      final selectedLabel = tester.getRect(find.text(label).first);
      expect(selectedLabel.top, greaterThanOrEqualTo(strip.top));
      expect(selectedLabel.bottom, lessThanOrEqualTo(strip.bottom));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    for (final size in [const Size(900, 650), const Size(1200, 800)]) {
      for (final scale in [1.0, 1.5]) {
        testWidgets('Windows connection page $brightness $size scale $scale',
            (tester) async {
          await _pumpPage(tester, brightness, size: size, scale: scale);
          expect(find.byType(Stage1HomeSurface), findsOneWidget);
          expect(_remoteIdField, findsOneWidget);
          final connect = find.widgetWithText(ElevatedButton, 'Connect');
          expect(connect, findsOneWidget);
          expect(tester.widget<ElevatedButton>(connect).onPressed, isNotNull);
          expect(find.byIcon(IconFont.more), findsOneWidget);
          final context = tester.element(find.byType(Stage1HomeSurface));
          final surface = tester.widget<ColoredBox>(find
              .descendant(
                  of: find.byType(Stage1HomeSurface),
                  matching: find.byType(ColoredBox))
              .first);
          expect(surface.color, Stage1HomeStyle.canvas(context));
          expect(tester.takeException(), isNull);
        }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
      }
    }

    testWidgets(
        'Windows $brightness refresh keeps caret and menu opens locally',
        (tester) async {
      await _pumpPage(tester, brightness, scale: 1.5);
      await tester.showKeyboard(_remoteIdField);
      await tester.enterText(_remoteIdField, 'lhb');
      final controller = tester.widget<TextField>(_remoteIdField).controller!;
      expect(controller.selection, const TextSelection.collapsed(offset: 3));
      await platformFFI.tryHandle({'name': LoadEvent.recent, 'peers': '[]'});
      await tester.pumpAndSettle();
      expect(controller.text, 'lhb');
      expect(controller.selection, const TextSelection.collapsed(offset: 3));

      await tester.tap(find.byIcon(IconFont.more));
      await tester.pumpAndSettle();
      expect(find.text('Transfer file'), findsOneWidget);
      expect(find.text('Request approval'), findsOneWidget);
      expect(find.text('TCP tunneling'), findsOneWidget);
      expect(find.byType(ConnectionPage), findsOneWidget);
      expect(tester.takeException(), isNull);
      // Dismiss rather than selecting an action: no session is started.
      Navigator.of(tester.element(find.byType(ConnectionPage))).pop();
      await tester.pumpAndSettle();
      expect(find.text('Request approval'), findsNothing);
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }
}
