import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/mobile/pages/home_page.dart';
import 'package:flutter_hbb/mobile/widgets/mobile_theme.dart';
import 'package:flutter_hbb/mobile/widgets/quality_choices.dart';
import 'package:stage1_settings_ui/stage1_window_ui.dart';

void main() {
  testWidgets('home settings and both back actions preserve device input',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(padding: EdgeInsets.only(bottom: 24)),
        child: MobileHomeLayout(
          brand: 'RustReach',
          devices: Align(alignment: Alignment.bottomCenter, child: TextField()),
          settings: Text('Preferences'),
          settingsTitle: 'Settings',
          settingsActions: [Icon(Icons.qr_code_scanner)],
        ),
      ),
    ));
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.getCenter(find.byTooltip('Settings')).dx, greaterThan(260));
    expect(tester.getBottomLeft(find.byType(TextField)).dy, 544);
    await tester.enterText(find.byType(TextField), '123456');
    for (final systemBack in [false, true]) {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Preferences'), findsOneWidget);
      expect(find.byIcon(Icons.qr_code_scanner), findsOneWidget);
      if (systemBack) {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.byType(BackButton));
      }
      await tester.pumpAndSettle();
      expect(find.text('RustReach'), findsOneWidget);
      expect(find.text('123456'), findsOneWidget);
    }
  });

  for (final brightness in Brightness.values) {
    for (final size in [
      const Size(320, 568),
      const Size(640, 320),
      const Size(1024, 768)
    ]) {
      testWidgets('mobile controls $brightness $size', (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final theme = mobileTheme(ThemeData(brightness: brightness));
        expect(
            theme.colorScheme.primary, Stage1HomeStyle.accentFor(brightness));
        expect(theme.scaffoldBackgroundColor,
            Stage1HomeStyle.canvasFor(brightness));
        var preset = 'balanced';
        await tester.pumpWidget(MaterialApp(
            theme: theme,
            home: MediaQuery(
                data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(1.8),
                    viewInsets: const EdgeInsets.only(bottom: 148)),
                child: Scaffold(
                    body: SingleChildScrollView(
                        child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: StatefulBuilder(
                                builder: (context, setState) => QualityChoices(
                                    selected: preset,
                                    chinese: true,
                                    labels: const {
                                      'low': Text('low'),
                                      'balanced': Text('balanced'),
                                      'best': Text('best'),
                                      'custom': Text('custom')
                                    },
                                    onSelected: (key) =>
                                        setState(() => preset = key)))))))));
        expect(find.byType(TextButton), findsNWidgets(4));
        for (final button in find.byType(TextButton).evaluate()) {
          expect((button.renderObject as RenderBox).size.height,
              greaterThanOrEqualTo(48));
        }
        await tester.ensureVisible(find.text('自定义'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('自定义'));
        await tester.pumpAndSettle();
        expect(preset, 'custom');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
