import 'dart:io';
import 'dart:typed_data' show Int64List;
import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/display_fx_view.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/desktop/widgets/plugin_inbox.dart';
import 'package:flutter_hbb/utils/display_enhance.dart';

void main() {
  testWidgets('effects report separate submissions and pointer activity',
      (tester) async {
    const channel = MethodChannel('flutter_gpu_texture_renderer');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final views = <List<int>>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'displayFxStats')
        return Int64List.fromList([48, 22, 8000]);
      views.add(call.arguments as Int64List);
      return null;
    });
    activeDisplayFx = 3;
    addTearDown(() {
      activeDisplayFx = 0;
      messenger.setMockMethodCallHandler(channel, null);
    });
    await tester.pumpWidget(MaterialApp(
        home: Column(children: [
      const SizedBox(
          width: 300,
          height: 160,
          child: DisplayFxView(image: Texture(textureId: 7))),
      DisplayFxReadout(
          texture: () => 7, zh: true, row: (k, v) => Text('$k $v')),
    ])));
    await tester.pump();
    expect(find.text('原画 + 补帧 48 + 22 /s'), findsOneWidget);
    expect(find.text('补帧等待 8.0 ms'), findsOneWidget);
    expect(views.first[1], greaterThan(0));
    await tester.tap(find.byType(Texture));
    expect(views.last, [7, 0, 0]);
    await tester.pumpWidget(const SizedBox());
  });

  test('Only pinned package can enable display effects', () async {
    final file = File('../../插件/待发布/$enhanceFile');
    final bytes = await file.readAsBytes();
    expect(parsePlugin(bytes).basename, enhanceFile);
    final altered = Uint8List.fromList(bytes)..[12] ^= 1;
    expect(verifiedEnhance(altered), isFalse);
    expect(() => parsePlugin(altered), throwsFormatException);
  });
  test('Internal bundle and external library use identical shader bytes',
      () async {
    final bundle = Directory('../../插件/待发布');
    final library = await Directory.systemTemp.createTemp('rr-display-');
    addTearDown(() => library.delete(recursive: true));
    final builtin = await displayPayload(bundle: bundle, library: library);
    expect(builtin, isNotNull);
    expect(await displayPayload(bundle: library, library: library), isNull);
    await savePlugin(await inspectPlugin('${bundle.path}/$enhanceFile'),
        directory: library);
    expect(await displayPayload(bundle: library, library: library), builtin);
    await File('${library.path}/$enhanceFile').writeAsBytes([1, 2, 3]);
    expect(await displayPayload(bundle: library, library: library), isNull);
  }, skip: !Platform.isWindows);
}
