@TestOn('windows')
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/desktop/widgets/update_progress.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _Binding extends Fake implements RustdeskImpl {
  late Completer<String> verified;
  String data = '';
  @override
  String mainGetAppNameSync({dynamic hint}) => 'RustDesk';
  @override
  Future<String> mainGetCommon({required String key, dynamic hint}) =>
      key.startsWith('verified-download-url-')
          ? verified.future
          : Future.value('error:Downloader not found');
  @override
  String mainGetCommonSync({required String key, dynamic hint}) => data;
  final writes = <(String, String)>[];
  @override
  Future<void> mainSetCommon(
      {required String key, required String value, dynamic hint}) async {
    writes.add((key, value));
  }

  @override
  bool isDisableAb({dynamic hint}) => true;
  @override
  bool isDisableGroupPanel({dynamic hint}) => true;
  @override
  String getLocalFlutterOption({required String k, dynamic hint}) => '';
  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;
  @override
  bool isCustomClient({dynamic hint}) => false;
  @override
  bool isIncomingOnly({dynamic hint}) => false;
  @override
  bool isOutgoingOnly({dynamic hint}) => false;
  @override
  String mainGetLocalOption({required String key, dynamic hint}) => '';
}

void main() {
  final binding = _Binding();
  setUpAll(() async {
    isTest = true;
    platformFFI.setBindingForTesting(binding);
    await initGlobalFFI();
  });

  testWidgets('closing verification prevents a late download', (tester) async {
    binding.writes.clear();
    binding.verified = Completer<String>();
    await tester.pumpWidget(MaterialApp(
        navigatorKey: globalKey,
        theme: MyTheme.lightTheme,
        home: const Scaffold()));
    final pending = handleUpdate('fixture');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.getSize(find.byType(LinearProgressIndicator)).height, 5);
    await tester.tap(find.text('Close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    binding.verified.complete('fixture');
    await pending;
    await tester.pump();
    expect(binding.writes, isEmpty);
    expect(find.byType(UpdateProgress), findsNothing);
  });

  testWidgets('download shows bytes without guessing a total and can cancel',
      (tester) async {
    binding.writes.clear();
    binding.verified = Completer<String>();
    await tester.pumpWidget(MaterialApp(
        navigatorKey: globalKey,
        theme: MyTheme.darkTheme,
        home: const Scaffold()));
    final pending = handleUpdate('fixture');
    await tester.pump();
    binding.verified.complete('fixture');
    await tester.pump();
    await pending;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final state =
        tester.state<UpdateProgressState>(find.byType(UpdateProgress));
    await state.handleDownloadNewVersion({'id': 'sample'});
    binding.data = '{"downloaded_size":1048576}';
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1.00 MB'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    binding.data = '{"downloaded_size":1048576,"total_size":4194304}';
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1.00 MB / 4.00 MB'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(binding.writes,
        [('download-new-version', 'fixture'), ('cancel-downloader', 'sample')]);
    expect(find.byType(UpdateProgress), findsNothing);
  });

  testWidgets('download failure uses themed feedback and can retry then close',
      (tester) async {
    const size = Size(360, 520);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    binding.writes.clear();
    binding.verified = Completer<String>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: globalKey,
      theme: MyTheme.darkTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.5)),
        child: child!,
      ),
      home: const Scaffold(),
    ));
    final pending = handleUpdate('fixture');
    await tester.pump();
    binding.verified.complete('fixture');
    await tester.pump();
    await pending;
    await tester.pump();
    final state = tester.state<UpdateProgressState>(find.byType(UpdateProgress));
    await state.handleDownloadNewVersion({'error': 'fixture failure'});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(find.text('download-new-version-failed-tip'), findsOneWidget);
    expect(find.text('Download').hitTestable(), findsOneWidget);
    expect(find.text('Close').hitTestable(), findsOneWidget);
    binding.verified = Completer<String>();
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    binding.verified.complete('unused');
    await tester.pump();
    expect(binding.writes, [('download-new-version', 'fixture')]);
    expect(find.byType(UpdateProgress), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
