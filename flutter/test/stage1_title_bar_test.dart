import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/stage1_title_bar.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _Binding extends Fake implements RustdeskImpl {
  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;
}

void main() {
  setUp(() => platformFFI.setBindingForTesting(_Binding()));

  Widget window(List<String> events,
      {bool maximized = false, bool locked = false}) {
    return MaterialApp(
      theme: maximized ? ThemeData.dark() : ThemeData.light(),
      home: Scaffold(
        body: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: SizedBox(
            width: maximized ? 400 : 800,
            child: Stage1TitleBar(
        translate: (name) => name,
        windowResizeEdgeSize: 5,
              maximized: maximized,
              onDrag: () => events.add('drag'),
              onMaximize: () => events.add('toggle'),
              onMinimize: () => events.add('minimize'),
              onClose: () => events.add('close'),
              onTheme: locked ? null : () => events.add('theme'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('title bar separates window actions from dragging and resizing',
      (tester) async {
    final events = <String>[];
    await tester.pumpWidget(window(events));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(Stage1TitleBar)).height, 49);
    expect(find.text('RustDesk'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsNothing);
    for (final label in ['Theme', 'Minimize', 'Maximize', 'Close']) {
      await tester.tap(find.byTooltip(label));
    }
    await tester.dragFrom(const Offset(200, 2), const Offset(80, 0));
    expect(events, ['theme', 'minimize', 'toggle', 'close']);
    await tester.dragFrom(const Offset(200, 24), const Offset(80, 0));
    expect(events.last, 'drag');
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  });

  testWidgets('a locked theme still permits restore and title double click',
      (tester) async {
    final events = <String>[];
    await tester.pumpWidget(window(events, maximized: true, locked: true));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Theme'), findsNothing);
    expect(find.byTooltip('Maximize'), findsNothing);
    await tester.tap(find.byTooltip('Restore'));
    await tester.tapAt(const Offset(120, 24));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(const Offset(120, 24));
    expect(events, ['toggle', 'toggle']);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  });
}
