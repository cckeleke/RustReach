import 'plugin_package.dart';
export 'plugin_package.dart';

Future<List<PluginPackage>> savedPlugins() async => [];
Future<PluginPackage> inspectPlugin(String path) =>
    throw UnsupportedError('desktop');
Future<void> savePlugin(PluginPackage item) =>
    throw UnsupportedError('desktop');
Future<List<Uri>> githubPackages(String input, {Future<void>? cancelled}) =>
    throw UnsupportedError('desktop');
Future<PluginPackage> downloadPlugin(Uri uri, {Future<void>? cancelled}) =>
    throw UnsupportedError('desktop');
