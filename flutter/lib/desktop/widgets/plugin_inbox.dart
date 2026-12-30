import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZipDirectory, InputStream, getCrc32;
import 'package:path_provider/path_provider.dart';

import 'plugin_package.dart';
export 'plugin_package.dart';

const maxPluginZip = 32 * 1024 * 1024;
const _maxManifest = 64 * 1024;

Future<Directory> pluginLibrary() async => Directory(
    '${(await getApplicationSupportDirectory()).path}/RustReach/plugin-inbox');

Future<PluginPackage> inspectPlugin(String path) async {
  if (!path.toLowerCase().endsWith('.zip')) throw const FormatException('zip');
  return Isolate.run(() async {
    final file = File(path);
    if (await file.length() > maxPluginZip) throw const FormatException('size');
    final bytes = await file.openRead(0, maxPluginZip + 1).fold<BytesBuilder>(
        BytesBuilder(copy: false), (out, chunk) => out..add(chunk));
    return parsePlugin(bytes.takeBytes());
  });
}

// Inspect the directory and inflate only the bounded manifest. Never unpack
// entries to a path from the archive, including when restoring the library.
PluginPackage parsePlugin(Uint8List bytes) {
  if (bytes.length > maxPluginZip) throw const FormatException('size');
  try {
    final view = ByteData.sublistView(bytes);
    var end = bytes.length - 22;
    while (end >= 0 &&
        end >= bytes.length - 65557 &&
        view.getUint32(end, Endian.little) != 0x06054b50) {
      end--;
    }
    if (end < 0 ||
        end < bytes.length - 65557 ||
        end + 22 + view.getUint16(end + 20, Endian.little) != bytes.length ||
        view.getUint32(end + 4, Endian.little) != 0 ||
        view.getUint16(end + 10, Endian.little) > 512 ||
        view.getUint32(end + 12, Endian.little) > 128 * 1024 ||
        view.getUint32(end + 16, Endian.little) +
                view.getUint32(end + 12, Endian.little) !=
            end) {
      throw const FormatException('archive');
    }
    final headers = ZipDirectory.read(InputStream(bytes)).fileHeaders;
    if (headers.length != view.getUint16(end + 10, Endian.little) ||
        headers.length > 512) {
      throw const FormatException('archive');
    }
    final names = <String>{};
    final files = <String>{};
    var total = 0;
    for (final h in headers) {
      final name = h.filename;
      final parts = name.split('/');
      if (parts.last.isEmpty) parts.removeLast();
      total += h.uncompressedSize!;
      if (name.length > 240 ||
          parts.isEmpty ||
          parts.any((p) =>
              p.isEmpty ||
              p.endsWith('.') ||
              p.endsWith(' ') ||
              RegExp(r'[\\:\x00-\x1f<>"/|?*]').hasMatch(p)) ||
          !names.add(parts.join('/').toLowerCase()) ||
          h.file!.filename != name ||
          (h.generalPurposeBitFlag | h.file!.flags) & 1 != 0 ||
          (h.externalFileAttributes! >> 16) & 0xf000 == 0xa000 ||
          !const [0, 8].contains(h.compressionMethod) ||
          h.file!.compressionMethod != h.compressionMethod ||
          total > 128 * 1024 * 1024 ||
          h.uncompressedSize! < 0) {
        throw const FormatException('archive');
      }
      if (!name.endsWith('/') && h.uncompressedSize! > 0) files.add(name);
    }
    if (!files.contains('plugin.json')) throw const FormatException('manifest');
    final h = headers.singleWhere((item) => item.filename == 'plugin.json');
    if (h.uncompressedSize! > _maxManifest ||
        h.compressedSize! > _maxManifest + 1024) {
      throw const FormatException('manifest');
    }
    final raw = h.file!.rawContent!.toUint8List();
    final sink = _ManifestSink();
    if (h.compressionMethod == 8) {
      final decoder = ZLibDecoder(raw: true).startChunkedConversion(sink);
      for (var pos = 0; pos < raw.length; pos += 256) {
        decoder.add(
            Uint8List.sublistView(raw, pos, (pos + 256).clamp(0, raw.length)));
      }
      decoder.close();
    } else {
      sink.add(raw);
    }
    final data = sink.bytes.takeBytes();
    if (data.length != h.uncompressedSize || getCrc32(data) != h.crc32) {
      throw const FormatException('manifest');
    }
    return PluginPackage.fromJson(jsonDecode(utf8.decode(data)), files, bytes);
  } on FormatException catch (e) {
    if (const ['archive', 'manifest', 'entry'].contains(e.message)) rethrow;
    throw const FormatException('manifest');
  } catch (_) {
    throw const FormatException('archive');
  }
}

class _ManifestSink implements Sink<List<int>> {
  final bytes = BytesBuilder();
  @override
  void add(List<int> data) {
    if (bytes.length + data.length > _maxManifest) {
      throw const FormatException('manifest');
    }
    bytes.add(data);
  }

  @override
  void close() {}
}

Future<void> savePlugin(PluginPackage item, {Directory? directory}) async {
  final dir = directory ?? await pluginLibrary();
  await dir.create(recursive: true);
  final target = File('${dir.path}/${item.basename}');
  try {
    await target.create(exclusive: true);
  } on FileSystemException {
    if (await target.exists()) throw const FormatException('duplicate');
    rethrow;
  }
  try {
    await target.writeAsBytes(item.bytes, flush: true);
  } catch (_) {
    if (await target.exists()) await target.delete();
    rethrow;
  }
}

Future<List<PluginPackage>> savedPlugins({Directory? directory}) async {
  final dir = directory ?? await pluginLibrary();
  final items = <PluginPackage>[];
  if (!await dir.exists()) return items;
  await for (final file in dir.list(followLinks: false)) {
    if (file is! File || !file.path.endsWith('.zip')) continue;
    try {
      final item = await inspectPlugin(file.path);
      if (file.uri.pathSegments.last == item.basename) items.add(item.metadata);
    } on FormatException {
      continue;
    } on FileSystemException {
      continue;
    }
  }
  return items..sort((a, b) => a.basename.compareTo(b.basename));
}
