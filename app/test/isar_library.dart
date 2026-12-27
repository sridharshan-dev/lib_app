import 'dart:convert';
import 'dart:io';

/// The desktop Isar library that ships with the Flutter plugin.
String isarLibrary() {
  final config = jsonDecode(
    File('.dart_tool/package_config.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final root = (config['packages'] as List)
      .cast<Map<String, dynamic>>()
      .firstWhere((p) => p['name'] == 'isar_community_flutter_libs')['rootUri']
      as String;
  final file = Platform.isWindows
      ? 'windows/libisar.dll'
      : Platform.isMacOS
          ? 'macos/isar.xcframework/macos-arm64_x86_64/libisar.dylib'
          : 'linux/libisar.so';
  return Uri.parse('$root/$file').toFilePath();
}
