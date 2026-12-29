import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/utils/explorer_drop.dart';

void main() {
  for (final upload in [true, false]) {
    test('round trip preserves direction $upload and both paths', () {
      final plan =
          ExplorerDropPlan(upload, [r'C:\中文 文件\a.pdf', r'C:\b.txt'], r'D:\接收');
      final result = ExplorerDropPlan.decode(plan.encode());
      expect(result.upload, upload);
      expect(result.directory, plan.directory);
      expect(result.files, plan.files);
    });
  }
  for (final path in [
    r'\\host\share\a',
    r'\\?\C:\a',
    r'C:\..\a',
    r'C:\.\a',
    r'C:\con.txt',
    r'C:\LPT1',
    r'C:\file:stream',
    r'D:relative',
    r'C:\a/b',
    'C:\\a ',
    'C:\\name\u202eexe',
    'C:\\a\nb',
    r'C:\a.',
    r'C:\a\\b',
  ]) {
    test('reject invalid source and destination $path', () {
      expect(ExplorerDropPlan(false, [path], r'D:\').valid, false);
      expect(ExplorerDropPlan(true, [r'C:\a'], path).valid, false);
    });
  }
  test('reject empty, duplicate and excessive batches', () {
    expect(ExplorerDropPlan(true, [], r'D:\').valid, false);
    expect(ExplorerDropPlan(true, [r'C:\a', r'D:\A'], r'D:\').valid, false);
    final files = List.generate(65, (i) => 'C:\\$i');
    expect(ExplorerDropPlan(true, files, r'D:\').valid, false);
    expect(ExplorerDropPlan(true, files.take(64).toList(), r'D:\').valid, true);
  });
  test('local side depends on direction', () async {
    final root = Directory.current.path;
    final file = File('pubspec.yaml').absolute.path;
    expect(
        await ExplorerDropPlan(true, [file], r'D:\').localFilesValid(), true);
    expect(
        await ExplorerDropPlan(true, [root], r'D:\').localFilesValid(), false);
    expect(
        await ExplorerDropPlan(false, [r'D:\sample'], root).localFilesValid(),
        true);
    expect(
        await ExplorerDropPlan(false, [r'D:\sample'], file).localFilesValid(),
        false);
  }, skip: !Platform.isWindows);
}
