import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _Binding extends Fake implements RustdeskImpl {
  @override
  String translate({required String name, required String locale, dynamic hint}) =>
      name == 'Connect' ? '连接' : name;
}

void main() {
  setUp(() => platformFFI.setBindingForTesting(_Binding()));

  testWidgets('plugin center states no provider and no integration', (tester) async {
    await tester.binding.setLocale('zh', 'CN');
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SettingsPluginCenter())));
    expect(find.text('插件尚未集成'), findsOneWidget);
    expect(find.text('没有可用的插件提供方。当前版本不支持安装或加载插件。'), findsOneWidget);
    expect(find.byType(ElevatedButton), findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));
}
