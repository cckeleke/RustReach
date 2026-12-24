import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_hbb/common.dart' show MyTheme;
import 'package:flutter_hbb/common/widgets/peer_card.dart' show build_more;
import 'package:flutter_hbb/desktop/widgets/stage1_device_art.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_peer_card.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget card({Widget? action, bool changed = false}) => Stage1PeerCard(
        title:
            changed ? 'Renamed peer' : 'A long real device alias for ellipsis',
        id: '123 456 789',
        host: 'user@very-long-hostname',
        platform: 'Windows',
        note: 'A long address-book note for this device',
        onlineIndicator: Text(changed ? 'Offline' : 'Online'),
        action: action ?? const Icon(Icons.more_vert),
        passwordIndicator: const Icon(Icons.key, size: 12),
        tags: const SizedBox(
            width: 12, height: 8, child: ColoredBox(color: Colors.red)),
      );

  Widget app(Widget child,
          {Brightness brightness = Brightness.light,
          bool reduceMotion = false,
          ThemeData? theme,
          Size size = const Size(220, 140),
          double textScale = 1}) =>
      MaterialApp(
        theme: theme ??
            ThemeData(
                colorScheme: ColorScheme.fromSeed(
                    seedColor: Colors.indigo, brightness: brightness)),
        home: MediaQuery(
          data: MediaQueryData(
              disableAnimations: reduceMotion,
              textScaler: TextScaler.linear(textScale)),
          child: Material(
            child: Center(
              child: SizedBox.fromSize(size: size, child: child),
            ),
          ),
        ),
      );

  testWidgets('real peer details and accessory slots fit the existing grid',
      (tester) async {
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(app(card(), brightness: brightness));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(Stage1PeerCard)), const Size(220, 140));
      expect(
          find.text('A long real device alias for ellipsis'), findsOneWidget);
      expect(find.text('123 456 789'), findsOneWidget);
      expect(find.text('user@very-long-hostname'), findsOneWidget);
      expect(find.text('Windows'), findsOneWidget);
      expect(find.text('A long address-book note for this device'),
          findsOneWidget);
      expect(find.text('Online'), findsOneWidget);
      expect(find.byIcon(Icons.key), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(app(card(changed: true)));
    await tester.pumpAndSettle();
    expect(find.text('Renamed peer'), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);
    expect(find.text('Online'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('real app themes fit all fields at 1.5 text scale',
      (tester) async {
    for (final theme in [MyTheme.lightTheme, MyTheme.darkTheme]) {
      await tester.pumpWidget(app(card(), theme: theme, textScale: 1.5));
      await tester.pumpAndSettle();
      final bounds = tester.getRect(find.byType(Stage1PeerCard));
      expect(bounds.size, const Size(220, 140));
      final title =
          tester.getRect(find.text('A long real device alias for ellipsis'));
      final note =
          tester.getRect(find.text('A long address-book note for this device'));
      expect(tester.getRect(find.byIcon(Icons.key)).bottom,
          lessThanOrEqualTo(title.top));
      expect(note.bottom, lessThanOrEqualTo(bounds.bottom - 40));
      expect(find.text('user@very-long-hostname'), findsOneWidget);
      expect(find.text('Windows'), findsOneWidget);
      expect(find.text('123 456 789'), findsOneWidget);
      expect(find.text('Online'), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('presentation leaves parent connection and child actions intact',
      (tester) async {
    var connected = 0;
    var opened = 0;
    await tester.pumpWidget(app(GestureDetector(
      excludeFromSemantics: true,
      onTap: () {},
      onLongPress: () {},
      onDoubleTap: () => connected++,
      child: Builder(
        builder: (context) => card(
          action: build_more(context, onTap: () => opened++),
        ),
      ),
    )));
    await tester.tap(find.byIcon(Icons.more_vert),
        kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(opened, 1);
    expect(connected, 0);
    final body =
        tester.getTopLeft(find.byType(Stage1PeerCard)) + const Offset(30, 30);
    await tester.tapAt(body);
    await tester.pump(const Duration(milliseconds: 75));
    await tester.tapAt(body);
    await tester.pumpAndSettle();
    expect(connected, 1);
    expect(opened, 1);
  }, semanticsEnabled: false);

  Widget interactive(List<String> events, {bool selecting = false}) =>
      Stage1PeerCard(
        title: '办公设备',
        id: '123 456 789',
        platform: 'Windows',
        host: 'user@very-long-hostname',
        note: 'A long address-book note',
        onlineIndicator: const Icon(Icons.circle),
        action: const Icon(Icons.check_box),
        passwordIndicator: const Icon(Icons.key, size: 12),
        selecting: selecting,
        status: '状态未知',
        connectLabel: '连接桌面',
        fileLabel: '传文件',
        onConnect: () => events.add('connect'),
        onTransfer: () => events.add('transfer'),
        onMore: (anchor) => events.add('more'),
        wrapBody: (child) => GestureDetector(
          onTap: () => events.add('select'),
          onDoubleTap: selecting ? null : () => events.add('double'),
          child: child,
        ),
      );

  testWidgets('hero and recent row keep actions outside the desktop double tap',
      (tester) async {
    for (final size in const [
      Size(330, 208),
      Size(430, 208),
      Size(700, 76),
      Size(658, 74)
    ]) {
      final events = <String>[];
      await tester.pumpWidget(app(interactive(events), size: size));
      await tester.pumpAndSettle();
      expect(find.text('状态未知'), findsOneWidget);
      expect(
          find.byTooltip(
              '办公设备\n123 456 789\nWindows\nuser@very-long-hostname\nA long address-book note'),
          findsOneWidget);
      if (size.height <= 100) {
        expect(find.text('123 456 789'), findsOneWidget);
        expect(
            tester.getSize(find.byType(Stage1DeviceArt)), const Size(47, 40));
      }
      expect(find.byIcon(Icons.key), findsOneWidget);
      final title = tester.getCenter(find.text('办公设备'));
      final connect = tester.getCenter(find.text('连接桌面'));
      if (size.height > 100) {
        expect(connect.dy, greaterThan(title.dy + 60));
      } else {
        expect(connect.dx, greaterThan(title.dx + 200));
      }
      await tester.tap(find.text('传文件'), kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 75));
      await tester.tap(find.text('传文件'), kind: PointerDeviceKind.mouse);
      await tester.tap(find.text('连接桌面'));
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.tapAt(title);
      await tester.pump(const Duration(milliseconds: 75));
      await tester.tapAt(title);
      await tester.pumpAndSettle();
      expect(events, ['transfer', 'transfer', 'connect', 'more', 'double']);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('selection replaces wide actions with the original checkbox',
      (tester) async {
    for (final size in const [Size(330, 242), Size(660, 94)]) {
      final events = <String>[];
      for (final selecting in [false, true]) {
        await tester.pumpWidget(app(interactive(events, selecting: selecting),
            size: size, theme: MyTheme.darkTheme, textScale: 1.5));
        await tester.pumpAndSettle();
        expect(find.text('办公设备'), findsOneWidget);
        expect(find.text('连接桌面'), selecting ? findsNothing : findsOneWidget);
        expect(find.text('传文件'), selecting ? findsNothing : findsOneWidget);
        expect(find.byIcon(Icons.more_horiz),
            selecting ? findsNothing : findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byIcon(Icons.check_box));
      await tester.pumpAndSettle();
      expect(events, ['select']);
    }
  });

  testWidgets(
      'short picker keeps actions visible; close and Escape discard previews',
      (tester) async {
    addTearDown(Stage1DeviceArt.clear);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(340, 360);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        theme: MyTheme.darkTheme,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.5)),
            child: child!),
        home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    onPressed: () => Stage1DeviceArt.choose(context,
                        peerId: 'device', title: '家里主机', zh: true),
                    child: const Text('选择'))))));
    for (final escape in [false, true]) {
      await tester.tap(find.text('选择'));
      await tester.pumpAndSettle();
      final confirm = find.text('确定').hitTestable();
      final position = tester.getCenter(confirm);
      await tester.ensureVisible(find.text('服务器'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('服务器'));
      await tester.pumpAndSettle();
      expect(tester.getCenter(confirm), position);
      expect(find.text('取消').hitTestable(), findsOneWidget);
      if (escape) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      } else {
        await tester.tap(find.byIcon(Icons.close));
      }
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(Stage1DeviceArt.forPeer('device'), Stage1ArtKind.pc);
    }
  });

  testWidgets('only confirmed artwork follows a peer across card and row',
      (tester) async {
    addTearDown(Stage1DeviceArt.clear);
    const id = 'chosen';
    Stage1DeviceArt.setForPeer('other', Stage1ArtKind.server);
    await tester.pumpWidget(app(Builder(
        builder: (context) => TextButton(
              onPressed: () => Stage1DeviceArt.choose(context,
                  peerId: id, title: '设备', zh: true),
              child: const Text('选择'),
            ))));
    for (final confirm in [false, true]) {
      await tester.tap(find.text('选择'));
      await tester.pumpAndSettle();
      for (final kind in Stage1ArtKind.values) {
        expect(find.text(kind.zh), findsOneWidget);
      }
      await tester.tap(find.text('笔记本'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(confirm ? '确定' : '取消'));
      await tester.pumpAndSettle();
      expect(Stage1DeviceArt.forPeer(id),
          confirm ? Stage1ArtKind.laptop : Stage1ArtKind.pc);
      expect(Stage1DeviceArt.forPeer('other'), Stage1ArtKind.server);
    }
    for (final size in [const Size(458, 209), const Size(658, 74)]) {
      await tester.pumpWidget(app(
          Stage1PeerCard(
            title: '设备',
            id: 'formatted',
            peerId: id,
            host: '',
            platform: 'Windows',
            onlineIndicator: const SizedBox(),
            action: const SizedBox(),
            status: '在线',
            online: true,
          ),
          size: size));
      await tester.pumpAndSettle();
      final art = tester.widget<Stage1DeviceArt>(find.byType(Stage1DeviceArt));
      expect(art.peerId, id);
      expect(art.thumbnail, size.height == 74);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('reduced motion disables the card surface transition',
      (tester) async {
    await tester.pumpWidget(app(card(), reduceMotion: true));
    expect(
        tester
            .widget<AnimatedContainer>(find.byType(AnimatedContainer))
            .duration,
        Duration.zero);
    expect(tester.takeException(), isNull);
  });
}
