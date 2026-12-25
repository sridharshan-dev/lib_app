import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Shared-phone offline 4-digit PIN manager matching `docs/api_contract.md` Section 7:
/// - Per-user random 16-byte salt + SHA-256 hash in `flutter_secure_storage`.
/// - Locks out after 5 failed attempts (requires online Phone OTP re-login).
/// - Never stores plaintext PINs.
class PinService {
  PinService({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const int maxAttempts = 5;

  String _hashKey(String userId) => 'pin_hash_$userId';
  String _saltKey(String userId) => 'pin_salt_$userId';
  String _attemptsKey(String userId) => 'pin_attempts_$userId';

  static bool isValidPinFormat(String pin) =>
      RegExp(r'^\d{4}$').hasMatch(pin);

  /// Generates a 16-byte cryptographically random salt (base64).
  static String generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64Encode(bytes);
  }

  /// Hashes `salt + ":" + pin` with SHA-256.
  static String hashPin(String pin, String salt) {
    final input = utf8.encode('$salt:$pin');
    return sha256.convert(input).toString();
  }

  Future<void> setPin({required String userId, required String pin}) async {
    if (!isValidPinFormat(pin)) {
      throw ArgumentError('PIN must be exactly 4 digits.');
    }
    final salt = generateSalt();
    final hash = hashPin(pin, salt);
    await _storage.write(key: _saltKey(userId), value: salt);
    await _storage.write(key: _hashKey(userId), value: hash);
    await _storage.write(key: _attemptsKey(userId), value: '0');
  }

  Future<bool> hasPin(String userId) async =>
      (await _storage.read(key: _hashKey(userId))) != null;

  Future<int> getFailedAttempts(String userId) async {
    final raw = await _storage.read(key: _attemptsKey(userId));
    return int.tryParse(raw ?? '0') ?? 0;
  }

  Future<bool> isLockedOut(String userId) async =>
      (await getFailedAttempts(userId)) >= maxAttempts;

  /// Returns `true` on match and resets failed attempts; increments on mismatch.
  Future<bool> verifyPin({required String userId, required String pin}) async {
    if (await isLockedOut(userId)) return false;

    final salt = await _storage.read(key: _saltKey(userId));
    final expected = await _storage.read(key: _hashKey(userId));
    if (salt == null || expected == null) return false;

    final actual = hashPin(pin, salt);
    if (_constantTimeEquals(actual, expected)) {
      await _storage.write(key: _attemptsKey(userId), value: '0');
      return true;
    }

    final attempts = (await getFailedAttempts(userId)) + 1;
    await _storage.write(key: _attemptsKey(userId), value: '$attempts');
    return false;
  }

  Future<void> clearPin(String userId) async {
    await _storage.delete(key: _saltKey(userId));
    await _storage.delete(key: _hashKey(userId));
    await _storage.delete(key: _attemptsKey(userId));
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
