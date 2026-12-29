import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'plugin_inbox.dart';

const _invalid = FormatException('github');
const _unavailable = FormatException('release');

Uri githubPluginUrl(String value) {
  final input = value.trim();
  final uri =
      Uri.tryParse(input.startsWith('github.com/') ? 'https://$input' : input);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host != 'github.com' ||
      uri.userInfo.isNotEmpty ||
      uri.port != 443 ||
      uri.hasQuery ||
      uri.hasFragment) throw _invalid;
  final p = uri.pathSegments.toList();
  if (p.isNotEmpty && p.last.isEmpty) p.removeLast();
  if (p.length < 2 ||
      p.any((s) =>
          s.isEmpty ||
          s == '.' ||
          s == '..' ||
          RegExp(r'[\\/\x00-\x1f]').hasMatch(s)) ||
      !RegExp(r'^[a-zA-Z0-9-]+$').hasMatch(p[0]) ||
      !RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(p[1])) throw _invalid;
  if (p.length == 6 &&
      p[2] == 'releases' &&
      (p[3] == 'download' || (p[3] == 'latest' && p[4] == 'download')) &&
      p.last.toLowerCase().endsWith('.zip')) return uri;
  final repo = p[1].replaceFirst(RegExp(r'\.git$'), '');
  if (repo.isEmpty || repo == '.' || repo == '..') throw _invalid;
  final base = ['repos', p.first, repo, 'releases'];
  if (p.length == 2 ||
      p.skip(2).join('/') == 'releases' ||
      p.skip(2).join('/') == 'releases/latest') {
    return Uri.https('api.github.com', '')
        .replace(pathSegments: [...base, 'latest']);
  }
  if (p.length == 5 && p[2] == 'releases' && p[3] == 'tag') {
    return Uri.https('api.github.com', '')
        .replace(pathSegments: [...base, 'tags', p.last]);
  }
  throw _invalid;
}

Future<Uint8List> _read(Uri uri, int limit, Future<void>? cancelled) async {
  const idle = Duration(seconds: 45);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  Future<Uint8List> fetch() async {
    for (var i = 0; i < 5; i++) {
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      request.headers.set('User-Agent', 'RustReach');
      final response = await request.close().timeout(idle);
      if (response.isRedirect) {
        final location = response.headers.value('location');
        if (location == null) throw _invalid;
        uri = uri.resolve(location);
        if (uri.scheme != 'https' ||
            uri.userInfo.isNotEmpty ||
            uri.port != 443 ||
            !const {
              'github.com',
              'api.github.com',
              'release-assets.githubusercontent.com',
              'objects.githubusercontent.com'
            }.contains(uri.host)) throw _invalid;
        continue;
      }
      if (response.statusCode == 404) throw _unavailable;
      if (response.statusCode == 403 || response.statusCode == 429) {
        throw const FormatException('limit');
      }
      if (response.statusCode != 200) throw const HttpException('download');
      if (response.contentLength > limit) throw const FormatException('size');
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(idle)) {
        if (bytes.length + chunk.length > limit) {
          throw const FormatException('size');
        }
        bytes.add(chunk);
      }
      return bytes.takeBytes();
    }
    throw _invalid;
  }

  try {
    return await Future.any<Uint8List>([
      fetch(),
      if (cancelled != null)
        cancelled
            .then<Uint8List>((_) => throw const FormatException('cancelled')),
    ]);
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException('network');
  } finally {
    client.close(force: true);
  }
}

Future<List<Uri>> githubPackages(String input,
    {Future<void>? cancelled}) async {
  final url = githubPluginUrl(input);
  if (url.host == 'github.com') return [url];
  final json =
      jsonDecode(utf8.decode(await _read(url, 2 * 1024 * 1024, cancelled)));
  return githubReleasePackages(url, json['assets']);
}

List<Uri> githubReleasePackages(Uri url, List assets) {
  final items = <Uri>[];
  for (final asset in assets) {
    final link = asset['browser_download_url'] as String;
    if (!link.toLowerCase().endsWith('.zip')) continue;
    final uri = githubPluginUrl(link);
    if (uri.host != 'github.com' ||
        uri.pathSegments.take(2).join('/').toLowerCase() !=
            url.pathSegments.skip(1).take(2).join('/').toLowerCase()) {
      throw _invalid;
    }
    if (asset['size'] <= maxPluginZip) items.add(uri);
  }
  if (items.isEmpty) throw _unavailable;
  final plugins = items
      .where((uri) =>
          uri.pathSegments.last.toLowerCase().startsWith('rustreach-plugin-'))
      .toList();
  return plugins.isEmpty ? items : plugins;
}

Future<PluginPackage> downloadPlugin(Uri uri, {Future<void>? cancelled}) async {
  final url = githubPluginUrl(uri.toString());
  if (url.host != 'github.com') throw _invalid;
  final data = await _read(url, maxPluginZip, cancelled);
  return Isolate.run(() => parsePlugin(data));
}
