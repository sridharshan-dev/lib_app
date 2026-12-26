import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../constants/enums.dart';

/// Per-class AES-256-GCM field encryption for `students.parent_phone_enc`
/// matching `docs/api_contract.md` Section 7 (`N6, N7`).
///
/// Format: `enc1:<base64_iv_12B>:<base64_ciphertext_and_tag>`
/// Never stores plaintext parent phones in Isar.
class FieldCryptoService {
  FieldCryptoService({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const String envelopePrefix = 'enc1:';

  String _classKeyStorageName(String classId) => 'class_aes_key_$classId';

  static bool isEncryptedEnvelope(String? value) =>
      value != null && value.startsWith(envelopePrefix);

  /// Generates a cryptographically random 32-byte (256-bit) AES key.
  static Uint8List generateKeyBytes() {
    final rng = Random.secure();
    return Uint8List.fromList(List<int>.generate(32, (_) => rng.nextInt(256)));
  }

  /// Pure AES-256-GCM encrypt helper (also used by deterministic unit tests).
  static String encryptWithKey({
    required Uint8List keyBytes,
    required String plaintext,
  }) {
    final key = enc.Key(keyBytes);
    final iv = enc.IV.fromSecureRandom(12);
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.gcm));
    final encrypted = encrypter.encrypt(plaintext, iv: iv);
    return '$envelopePrefix${base64Encode(iv.bytes)}:${encrypted.base64}';
  }

  /// Pure AES-256-GCM decrypt helper. Returns `null` if tampered or wrong key.
  static String? decryptWithKey({
    required Uint8List keyBytes,
    required String? storedValue,
  }) {
    if (storedValue == null || storedValue.isEmpty) return null;
    if (!isEncryptedEnvelope(storedValue)) return null;

    final body = storedValue.substring(envelopePrefix.length);
    final sep = body.indexOf(':');
    if (sep <= 0) return null;

    try {
      final ivBytes = base64Decode(body.substring(0, sep));
      final cipherBase64 = body.substring(sep + 1);
      final key = enc.Key(keyBytes);
      final iv = enc.IV(ivBytes);
      final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.gcm));
      return encrypter.decrypt64(cipherBase64, iv: iv);
    } catch (_) {
      return null;
    }
  }

  /// Authorization rule mirroring server RLS (`N7, N8`):
  /// parent phones are readable only by admins and that class's teacher.
  static bool canViewParentPhone({
    required AppRole role,
    required Set<String> assignedClassIds,
    required String classId,
  }) {
    if (role == AppRole.superAdmin || role == AppRole.schoolAdmin) return true;
    return assignedClassIds.contains(classId);
  }

  Future<Uint8List> _getOrCreateClassKey(String classId) async {
    final name = _classKeyStorageName(classId);
    final existing = await _storage.read(key: name);
    if (existing != null) {
      return Uint8List.fromList(base64Decode(existing));
    }
    final generated = generateKeyBytes();
    await _storage.write(key: name, value: base64Encode(generated));
    return generated;
  }

  Future<String?> encryptForClass({
    required String classId,
    required String? plaintext,
  }) async {
    if (plaintext == null || plaintext.trim().isEmpty) return null;
    if (isEncryptedEnvelope(plaintext)) return plaintext;
    final keyBytes = await _getOrCreateClassKey(classId);
    return encryptWithKey(keyBytes: keyBytes, plaintext: plaintext.trim());
  }

  Future<String?> decryptIfAuthorized({
    required String classId,
    required String? storedValue,
    required AppRole role,
    required Set<String> assignedClassIds,
  }) async {
    if (!canViewParentPhone(
      role: role,
      assignedClassIds: assignedClassIds,
      classId: classId,
    )) {
      return null;
    }
    if (storedValue == null || storedValue.isEmpty) return null;
    if (!isEncryptedEnvelope(storedValue)) return null;

    final name = _classKeyStorageName(classId);
    final existing = await _storage.read(key: name);
    if (existing == null) return null;
    return decryptWithKey(
      keyBytes: Uint8List.fromList(base64Decode(existing)),
      storedValue: storedValue,
    );
  }
}
