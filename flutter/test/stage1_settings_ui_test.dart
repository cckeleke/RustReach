import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart' show MyTheme;
import 'package:flutter_hbb/desktop/widgets/stage1_home_style.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_settings_panel.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_settings_style.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../ui_preview/lib/main.dart';

Widget _app(Widget child, ThemeData theme) => MaterialApp(
      theme: theme,
      home: MediaQuery(
        data: const MediaQueryData(
            textScaler: TextScaler.linear(1.5), disableAnimations: true),
        child: Scaffold(body: Center(child: child)),
      ),
    );

void main() {
  testWidgets('preview Escape closes the open menu before leaving clean mode',
      (tester) async {
    tester.binding.platformDispatcher.localeTestValue = const Locale('en');
    addTearDown(tester.binding.platformDispatcher.clearLocaleTestValue);
    await tester.pumpWidget(const SettingsPreviewApp());
    final clean = find.text('Clean mode (F8)');
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(clean, findsNothing);

    await tester.tap(find.text('Follow System'));
    await tester.pumpAndSettle();
    expect(find.text('Dark'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Dark'), findsNothing);
    expect(clean, findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(clean, findsOneWidget);
    expect(find.byType(Stage1AppearanceGroup), findsOneWidget);
  });

  testWidgets(
      'embedded categories scroll to the requested page and accept taps',
      (tester) async {
    const labels = ['General', 'Security', 'Network', 'Display', 'About'];
    var tapped = -1;
    Widget panel(int selected) => _app(
          SizedBox(
            width: 320,
            height: 420,
            child: Stage1SettingsPanel(
              title: 'Settings',
              categories: Stage1SettingsCategories(
                labels: labels,
                selected: selected,
                onSelected: (index) => tapped = index,
              ),
              body: const SizedBox.expand(),
            ),
          ),
          MyTheme.lightTheme,
        );

    await tester.pumpWidget(panel(0));
    await tester.pumpAndSettle();
    expect(find.text('General').hitTestable(), findsOneWidget);
    expect(find.text('About').hitTestable(), findsNothing);
    await tester.pumpWidget(panel(4));
    await tester.pumpAndSettle();
    expect(find.text('About').hitTestable(), findsOneWidget);
    expect(tapped, -1);
    await tester.tap(find.text('Display'));
    await tester.pumpAndSettle();
    expect(tapped, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'settings switch keeps the row action and respects locked options',
      (tester) async {
    final changes = <bool>[];
    await tester.pumpWidget(_app(
        SizedBox(
            width: 320,
            height: 460,
            child: Stage1SettingsPanel(
              title: 'Settings',
              categories: const SizedBox.shrink(),
              body: Column(children: [
                Stage1SettingSwitchTile(
                    label: 'Editable', labelSuffix: const Icon(Icons.help_outline),
                    value: false, onChanged: changes.add),
                const Stage1SettingSwitchTile(
                    label: 'Fixed', value: true, onChanged: null),
              ]),
            )),
        MyTheme.lightTheme));
    final switches = find.byType(Switch);
    expect(tester.getTopLeft(find.byIcon(Icons.help_outline)).dx,
        closeTo(tester.getTopRight(find.text('Editable')).dx + 5, 1));
    final left = tester.getTopLeft(switches.first);
    final right = tester.getTopRight(switches.first);
    expect(right.dx - left.dx, lessThanOrEqualTo(44));
    expect(
        right.dx,
        closeTo(
            tester.getTopRight(find.byType(Stage1SettingSwitchTile).first).dx,
            1));
    await tester.tap(find.text('Editable'));
    await tester.tap(switches.first);
    await tester.tap(find.text('Fixed'));
    await tester.tap(switches.last);
    await tester.pumpAndSettle();
    expect(changes, [true, true]);
    expect(tester.widget<Switch>(switches.last).onChanged, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account action stays compact with even card insets',
      (tester) async {
    var presses = 0;
    await tester.pumpWidget(_app(
        SizedBox(
            width: 320,
            height: 420,
            child: Stage1SettingsPanel(
              title: 'Settings',
              categories: const SizedBox.shrink(),
              body: SingleChildScrollView(
                  child: Stage1SettingsCard(
                title: 'Account',
                children: [
                  Stage1AccountAction(
                      loggedIn: false,
                      label: 'Login',
                      onPressed: () => presses++),
                ],
              )),
            )),
        MyTheme.darkTheme));
    final action = find.byWidgetPredicate((w) => w is ElevatedButton);
    final card = find.byType(Stage1SettingsCard);
    expect(tester.getSize(action).width, lessThan(200));
    expect(tester.getTopLeft(action).dx - tester.getTopLeft(card).dx, 16);
    expect(tester.getBottomLeft(card).dy - tester.getBottomLeft(action).dy, 20);
    await tester.tap(find.text('Login'));
    expect(presses, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings choice separates its popup, checks selection and locks',
      (tester) async {
    final changes = <String>[];
    Widget choice(bool enabled) => _app(
        SizedBox(
            width: 164,
            child: Stage1SettingChoice(
                keys: const ['a', 'b'],
                values: const ['First', 'Second'],
                initialKey: 'a',
                enabled: enabled,
                onChanged: changes.add)),
        MyTheme.darkTheme);
    await tester.pumpWidget(choice(true));
    final trigger = find.byType(OutlinedButton);
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    final items = find.byType(MenuItemButton);
    expect(items, findsNWidgets(2));
    expect(tester.getTopLeft(items.first).dy,
        greaterThan(tester.getBottomLeft(trigger).dy));
    expect(
        find.descendant(
            of: items.first, matching: find.byIcon(Icons.check_rounded)),
        findsOneWidget);
    await tester.tap(items.last);
    await tester.pumpAndSettle();
    expect(changes, ['b']);
    expect(find.text('Second'), findsOneWidget);
    expect(items, findsNothing);
    await tester.pumpWidget(choice(false));
    expect(tester.widget<OutlinedButton>(trigger).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('embedded groups use the right pane and local accent',
      (tester) async {
    for (final theme in [MyTheme.lightTheme, MyTheme.darkTheme]) {
      for (final width in [320.0, 633.0]) {
        await tester.pumpWidget(_app(
            SizedBox(
              width: width,
              height: 550,
              child: const Stage1SettingsPanel(
                title: 'Settings',
                categories: SizedBox.shrink(),
                body: SingleChildScrollView(
                  child: Stage1SettingsCard(
                    title: 'Appearance',
                    children: [
                      ElevatedButton(onPressed: null, child: Text('Apply')),
                    ],
                  ),
                ),
              ),
            ),
            theme));
        await tester.pumpAndSettle();
        final button = find.byType(ElevatedButton);
        final context = tester.element(button);
        expect(Theme.of(context).colorScheme.primary,
            Stage1HomeStyle.accent(context));
        expect(tester.widget<ElevatedButton>(button).onPressed, isNull);
        expect(tester.getSize(button).width, greaterThan(width - 70));
        expect(tester.getTopLeft(find.text('Settings')).dx,
            tester.getTopLeft(find.text('Appearance')).dx);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('settings labels remain visible in a 200px sidebar',
      (tester) async {
    const label = 'A long translated settings category';
    for (final theme in [MyTheme.lightTheme, MyTheme.darkTheme]) {
      for (final selected in [false, true]) {
        await tester.pumpWidget(_app(
            SizedBox(
              width: 200,
              height: 42,
              child: Stage1SettingsItem(
                  icon: Icons.settings, label: label, selected: selected),
            ),
            theme));
        expect(find.text(label), findsOneWidget);
        expect(tester.getSize(find.byType(Stage1SettingsItem)),
            const Size(200, 42));
        final text = tester.widget<Text>(find.text(label));
        expect(text.maxLines, 1);
        expect(text.overflow, TextOverflow.ellipsis);
        expect(find.byTooltip(label), findsOneWidget);
        expect(
            tester
                .widget<AnimatedContainer>(find.byType(AnimatedContainer))
                .duration,
            Duration.zero);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('settings presentation retains the parent navigation callback',
      (tester) async {
    var activated = 0;
    await tester.pumpWidget(_app(
        SizedBox(
          width: 200,
          height: 42,
          child: InkWell(
            onTap: () => activated++,
            child: const Stage1SettingsItem(
                icon: Icons.link, label: 'Network', selected: false),
          ),
        ),
        MyTheme.lightTheme));
    await tester.tap(find.text('Network'));
    await tester.pumpAndSettle();
    expect(activated, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'settings cards preserve title suffix content and disabled actions',
      (tester) async {
    var activated = 0;
    for (final theme in [MyTheme.lightTheme, MyTheme.darkTheme]) {
      for (final width in [320.0, 540.0]) {
        await tester.pumpWidget(_app(
            SizedBox(
              width: width,
              child: SingleChildScrollView(
                child: Stage1SettingsCard(
                  title: 'A long translated settings group title',
                  titleSuffix: [
                    IconButton(
                        tooltip: 'Group help',
                        onPressed: () => activated++,
                        icon: const Icon(Icons.help_outline)),
                  ],
                  children: const [
                    Text('Original option description remains available'),
                    ElevatedButton(onPressed: null, child: Text('Disabled')),
                  ],
                ),
              ),
            ),
            theme));
        expect(find.text('A long translated settings group title'),
            findsOneWidget);
        expect(find.text('Original option description remains available'),
            findsOneWidget);
        expect(tester.getSize(find.byType(Stage1SettingsCard)).width, width);
        expect(
            tester
                .widget<ElevatedButton>(find.byType(ElevatedButton))
                .onPressed,
            isNull);
        final before = activated;
        await tester.tap(find.byTooltip('Group help'));
        await tester.pumpAndSettle();
        expect(activated, before + 1);
        expect(tester.takeException(), isNull);
      }
    }
  });
}
