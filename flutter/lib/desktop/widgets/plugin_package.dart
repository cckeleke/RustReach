import 'dart:typed_data';

class PluginPackage {
  final String id, name, version, author, entry;
  final List<String> permissions;
  final Uint8List bytes;
  const PluginPackage._(this.id, this.name, this.version, this.author,
      this.entry, this.permissions, this.bytes);

  String get basename => 'rr-$id@$version.zip';
  PluginPackage get metadata => PluginPackage._(
      id, name, version, author, entry, permissions, Uint8List(0));

  factory PluginPackage.fromJson(
      dynamic value, Set<String> files, Uint8List bytes) {
    if (value is! Map<String, dynamic>) throw const FormatException('manifest');
    String text(dynamic v) {
      if (v is! String ||
          v.trim().isEmpty ||
          v.length > 120 ||
          RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]').hasMatch(v)) {
        throw const FormatException('manifest');
      }
      return v.trim();
    }

    final id = text(value['id']);
    final version = text(value['version']);
    final permissions = value['permissions'];
    if (!RegExp(r'^[a-z][a-z0-9._-]{0,62}$').hasMatch(id) ||
        !RegExp(r'^(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})$')
            .hasMatch(version) ||
        permissions is! List ||
        permissions.length > 32) {
      throw const FormatException('manifest');
    }
    final entry = text(value['entry']);
    if (!files.contains(entry) ||
        !RegExp(r'\.(js|dll)$', caseSensitive: false).hasMatch(entry)) {
      throw const FormatException('entry');
    }
    return PluginPackage._(
        id,
        text(value['name']),
        version,
        text(value['author']),
        entry,
        permissions.map<String>(text).toSet().toList(),
        bytes);
  }
}
