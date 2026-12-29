import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_assistance.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_home_shell.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'navigation shell keeps identity and content reachable at scaled sizes',
      (tester) async {
    final id = TextEditingController(text: '123 456 789');
    final password = TextEditingController(text: 'abcdef');
    addTearDown(id.dispose);
    addTearDown(password.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final theme in [MyTheme.lightTheme, MyTheme.darkTheme]) {
      for (final size in [const Size(1200, 800), const Size(900, 650)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(1.5),
                    disableAnimations: true),
                child: child!),
            home: Scaffold(
                body: Stage1HomeShell(
              navigation: [
                for (final label in [
                  'Recent sessions',
                  'Favorites',
                  'Discovered',
                  'Address book',
                  'Accessible devices'
                ])
                  Stage1HomeNav(
                      icon: Icons.desktop_windows,
                      label: label,
                      selected: label == 'Recent sessions',
                      onTap: () {})
              ],
              footer: [
                Stage1HomeNav(
                    icon: Icons.settings, label: 'Settings', onTap: () {})
              ],
              identity: Stage1LocalIdentity(
                  title: 'Your Desktop',
                  localLabel: 'Local',
                  idLabel: 'ID',
                  passwordLabel: 'One-time Password',
                  id: id,
                  password: password,
                  copyTooltip: 'Copy',
                  refreshTooltip: 'Refresh',
                  editTooltip: 'Edit',
                  onCopyId: () {},
                  onRefresh: () {},
                  onEdit: () {}),
              content: const Center(child: Text('Peer content')),
            ))));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('123 456 789'), findsOneWidget);
        expect(find.text('abcdef'), findsNothing);
        expect(find.byTooltip('abcdef'), findsNothing);
        expect(find.text('Peer content'), findsOneWidget);
        expect(tester.getSize(find.byType(Stage1HomeShell)), size);
      }
    }
    await tester.tap(find.byTooltip('One-time Password'));
    await tester.pumpAndSettle();
    expect(find.text('abcdef'), findsNothing);
    expect(find.byTooltip('Refresh'), findsOneWidget);
    expect(find.byTooltip('Edit'), findsOneWidget);
    expect(find.byTooltip('Copy One-time Password'), findsNothing);
    id.text = '987 654 321';
    await tester.pump();
    expect(find.text('987 654 321'), findsOneWidget);
  });

  testWidgets('sidebar follows prototype breakpoints without losing input',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    tester.view.physicalSize = const Size(1200, 800);
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: Stage1HomeShell(
        navigation: [
          Stage1HomeNav(
              icon: Icons.desktop_windows_rounded,
              label: 'Devices',
              selected: true,
              onTap: () => opened++),
          const Divider(),
          Stage1HomeNav(
              icon: Icons.support_agent_rounded, label: 'Help', onTap: () {}),
        ],
        footer: [
          Stage1HomeNav(
              icon: Icons.settings_outlined, label: 'Settings', onTap: () {}),
          Stage1HomeNav(
              icon: Icons.install_desktop_rounded,
              label: 'Installation',
              onTap: () {}),
          const Text('Security warning'),
        ],
        identity: const Text('Local ID'),
        content: const Center(child: TextField()),
      )),
    ));
    await tester.pumpAndSettle();
    final input = find.byType(TextField);
    final menu = find.byIcon(Icons.menu_rounded);
    expect(tester.getRect(find.byType(Stage1HomeNav).first),
        const Rect.fromLTWH(12, 56, 178, 43));
    expect(tester.getTopLeft(input).dx, 202);
    await tester.enterText(input, 'pending connection');
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(input).dx, 68);
    expect(find.text('Settings'), findsNothing);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.text('Installation'), findsNothing);
    expect(find.byTooltip('Installation'), findsOneWidget);
    expect(tester.getCenter(find.byTooltip('Installation')).dx, lessThan(68));
    expect(find.text('Security warning'), findsOneWidget);
    await tester.tap(find.byTooltip('ID'));
    await tester.pumpAndSettle();
    expect(find.text('Local ID'), findsOneWidget);
    for (final entry
        in {1100.0: 181, 960.0: 167, 850.0: 62, 550.0: 47}.entries) {
      tester.view.physicalSize = Size(entry.key, 650);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(input).dx, entry.value);
      expect(tester.getCenter(find.byTooltip('Installation')).dx,
          lessThan(entry.value));
      expect(find.text('Security warning'), findsOneWidget);
      expect(find.text('pending connection'), findsOneWidget);
    }
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('Local ID'), findsOneWidget);
    expect(tester.getTopLeft(input).dx, 47);
    await tester.tap(find.text('Devices'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    expect(find.text('Devices'), findsNothing);
    expect(find.text('pending connection'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'real action slots preserve navigation copy refresh and edit callbacks',
      (tester) async {
    final id = TextEditingController(text: '123 456 789');
    final password = TextEditingController(text: 'abcdef');
    addTearDown(id.dispose);
    addTearDown(password.dispose);
    var navigation = 0,
        copied = 0,
        copiedPassword = 0,
        refreshed = 0,
        edited = 0;
    await tester.pumpWidget(MaterialApp(
        theme: MyTheme.lightTheme,
        home: Scaffold(
            body: SizedBox(
                width: 208,
                child: Column(children: [
                  Stage1HomeNav(
                      icon: Icons.star,
                      label: 'Favorites',
                      onTap: () => navigation++),
                  Stage1LocalIdentity(
                      title: 'Your Desktop',
                      idLabel: 'ID',
                      passwordLabel: 'Password',
                      id: id,
                      password: password,
                      copyTooltip: 'Copy',
                      refreshTooltip: 'Refresh',
                      editTooltip: 'Edit',
                      onCopyId: () => copied++,
                      onCopyPassword: () => copiedPassword++,
                      generatingLabel: 'Generating ...',
                      onRefresh: () => refreshed++,
                      onEdit: () => edited++),
                ])))));
    await tester.tap(find.text('Favorites'));
    for (final label in ['Copy', 'Password']) {
      final ink = find.descendant(
          of: find.byTooltip(label), matching: find.byType(InkWell));
      expect(tester.getSize(ink), Size(22, label == 'Copy' ? 32 : 21));
      expect(tester.widget<InkWell>(ink).splashFactory, NoSplash.splashFactory);
      final action = tester.widget<InkWell>(ink);
      expect(action.borderRadius, BorderRadius.circular(8));
      final theme = Theme.of(tester.element(ink));
      expect(action.hoverColor, theme.hoverColor);
      expect(action.focusColor, theme.focusColor);
    }
    await tester.tap(find.byTooltip('Copy'));
    expect(find.text('abcdef'), findsNothing);
    expect(find.byTooltip('Copy Password'), findsNothing);
    Future<void> togglePassword() async {
      await tester.tap(find.byTooltip('Password'));
      await tester.pumpAndSettle();
    }

    await togglePassword();
    expect(find.text('abcdef'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy Password'));
    expect(copiedPassword, 1);
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('abcdef'), findsNothing);
    await togglePassword();
    password.text = 'updated';
    await tester.pumpAndSettle();
    expect(find.text('updated'), findsNothing);
    await togglePassword();
    expect(find.text('updated'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('updated'), findsNothing);
    for (final placeholder in ['', '-', 'Generating ...']) {
      password.text = placeholder;
      await tester.pump();
      await togglePassword();
      expect(find.byTooltip('Copy Password'), findsNothing);
      expect(find.byTooltip('Refresh'), findsOneWidget);
    }
    expect([navigation, copied, refreshed, edited], [1, 1, 1, 1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('assistance tracks real controllers and removes restricted actions',
      (tester) async {
    final id = TextEditingController(text: '123 456 789');
    final password = TextEditingController(text: 'Generating ...');
    addTearDown(id.dispose);
    addTearDown(password.dispose);
    final calls = <String>[];
    Future<void> show({required bool allowed}) async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SizedBox(
                  width: 420,
                  child: Stage1Assistance(
                    localize: (key) => key,
                    id: id,
                    password: password,
                    onCopyId: () => calls.add(id.text),
                    onOpenDevices: () => calls.add('devices'),
                    onCopyPassword:
                        allowed ? () => calls.add(password.text) : null,
                    onRefresh: allowed ? () => calls.add('refresh') : null,
                    onEdit: allowed ? () => calls.add('edit') : null,
                    onSettings: allowed ? () => calls.add('settings') : null,
                  )))));
      await tester.pumpAndSettle();
    }

    await show(allowed: true);
    expect(find.text('desk_tip'), findsOneWidget);
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    for (final field in fields) {
      expect(field.decoration?.filled, isFalse);
      expect(field.readOnly, isTrue);
    }
    expect(tester.getRect(find.text('Enter Remote ID')).center.dx,
        greaterThan(tester.getRect(find.byType(Stage1Assistance)).center.dx));
    expect(find.byTooltip('Copy One-time Password'), findsNothing);
    id.text = '987 654 321';
    password.text = 'fixture';
    await tester.pump();
    expect(find.text(id.text), findsOneWidget);
    expect(find.text(password.text), findsOneWidget);
    for (final label in [
      'Copy ID',
      'Copy One-time Password',
      'Refresh Password',
      'Change Password',
      'Settings'
    ]) {
      await tester.tap(find.byTooltip(label));
    }
    await tester.tap(find.text('Enter Remote ID'));
    expect(calls,
        [id.text, password.text, 'refresh', 'edit', 'settings', 'devices']);
    await show(allowed: false);
    expect(find.text(id.text), findsOneWidget);
    expect(find.text(password.text), findsNothing);
    expect(find.byTooltip('Copy One-time Password'), findsNothing);
    expect(find.byTooltip('Refresh Password'), findsNothing);
    expect(find.byTooltip('Change Password'), findsNothing);
    expect(find.byTooltip('Settings'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('installation requires an explicit action on the detail page',
      (tester) async {
    var installed = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Stage1Installation(
      title: 'Installation',
      message: 'Full installation and service warning',
      actionLabel: 'Install now',
      onInstall: () => installed++,
    ))));
    expect(find.text('Full installation and service warning'), findsOneWidget);
    expect(installed, 0);
    await tester.tap(find.text('Install now'));
    expect(installed, 1);
  });

  testWidgets('compact setup uses installation styling and an explicit action',
      (tester) async {
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
            body: SizedBox(
                width: 208,
                child: Stage1Installation(
                  compact: true,
                  title: 'Older installation detected',
                  message: 'Confirm the existing folder to update manually.',
                  actionLabel: 'Open setup',
                  onInstall: () => opened++,
                )))));
    expect(find.text('Confirm the existing folder to update manually.'),
        findsOneWidget);
    expect(find.byIcon(Icons.install_desktop_rounded), findsOneWidget);
    expect(opened, 0);
    expect(tester.widgetList(find.byWidgetPredicate(
        (widget) => widget is ElevatedButton)), hasLength(1));
    await tester.tap(find.text('Open setup'));
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'compact update notice keeps detail and original actions reachable',
      (tester) async {
    var updated = 0, helped = 0, closed = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 208,
                child: Stage1HomeNotice(
                  title: 'New version',
                  content: 'New version available',
                  onClose: () => closed++,
                  children: [
                    OutlinedButton(
                        onPressed: () => updated++,
                        child: const Text('Update now')),
                    TextButton(
                        onPressed: () => helped++, child: const Text('Help')),
                  ],
                )))));
    await tester.tap(find.text('New version'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update now'));
    await tester.tap(find.text('Help'));
    await tester.tap(find.byIcon(Icons.close));
    expect([updated, helped, closed], [1, 1, 1]);
    expect(tester.takeException(), isNull);
  });
}
