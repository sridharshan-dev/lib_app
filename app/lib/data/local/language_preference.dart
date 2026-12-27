import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/constants/enums.dart';

/// Remembers the UI language between launches (`N4`).
/// Storage errors are ignored: the app then just asks for the language again.
class LanguagePreference {
  const LanguagePreference([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;
  static const String _key = 'app_language';

  /// Returns `null` until the user has chosen a language.
  Future<AppLanguage?> load() async {
    try {
      final saved = await _storage.read(key: _key);
      return saved == null ? null : AppLanguage.fromWire(saved);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(AppLanguage language) async {
    try {
      await _storage.write(key: _key, value: language.wireValue);
    } catch (_) {}
  }
}
