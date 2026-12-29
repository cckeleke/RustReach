import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;

import 'download_paths.dart';

class ExplorerDropPlan {
  final bool upload;
  final List<String> files;
  final String directory;

  ExplorerDropPlan(this.upload, List<String> paths, this.directory)
      : files = List.unmodifiable(paths);

  static final windows = path.Context(style: path.Style.windows);
  static final _reserved = RegExp(
      r'^(con|prn|aux|nul|conin\$|conout\$|com[1-9¹²³]|lpt[1-9¹²³])(\.|$)',
      caseSensitive: false);
  static final _unsafe = RegExp(r'[\x00-\x1f\u202a-\u202e\u2066-\u2069]');

  static bool _validPath(String value, {required bool folder}) {
    if (value.length > 32767 ||
        !RegExp(r'^[a-zA-Z]:\\').hasMatch(value) ||
        _unsafe.hasMatch(value)) return false;
    if (value.length == 3) return folder;
    return value.substring(3).split('\\').every((part) =>
        DownloadPaths.validName(part, windows: true) &&
        !_reserved.hasMatch(part));
  }

  bool get valid {
    if (files.isEmpty ||
        files.length > 64 ||
        !_validPath(directory, folder: true)) return false;
    final names = <String>{};
    return files.every((file) =>
        _validPath(file, folder: false) &&
        names.add(windows.basename(file).toLowerCase()));
  }

  Future<bool> localFilesValid() async {
    if (!valid) return false;
    if (!upload) {
      return await FileSystemEntity.type(directory, followLinks: false) ==
          FileSystemEntityType.directory;
    }
    for (final file in files) {
      if (await FileSystemEntity.type(file, followLinks: false) !=
          FileSystemEntityType.file) return false;
    }
    return true;
  }

  String encode() => jsonEncode([upload, files, directory]);

  static ExplorerDropPlan decode(String raw) {
    final data = jsonDecode(raw) as List;
    final plan = ExplorerDropPlan(
        data[0] as bool, (data[1] as List).cast<String>(), data[2] as String);
    if (!plan.valid) throw const FormatException('Invalid drop');
    return plan;
  }
}
