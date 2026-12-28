import 'dart:convert';

import 'package:isar_community/isar.dart';
import 'package:uuid/uuid.dart';

import '../../core/security/field_crypto_service.dart';
import 'collections.dart';
import 'students_csv_parser.dart';

/// Offline-first CRUD and CSV bulk import repository for Students (`F11, N7`).
/// Strictly stores only minimal fields — NO child photos.
/// Encrypts `parent_phone_enc` with a per-class AES-256-GCM key (`N6, N7`).
class StudentRepository {
  StudentRepository(
    this._isar, {
    Uuid? uuid,
    FieldCryptoService? crypto,
  })  : _uuid = uuid ?? const Uuid(),
        _crypto = crypto ?? FieldCryptoService();

  final Isar _isar;
  final Uuid _uuid;
  final FieldCryptoService _crypto;

  static const Duration _undoHold = Duration(seconds: 5);

  Future<ClassEntity> _getOrCreateClass({
    required String schoolId,
    required String className,
    required String section,
    required DateTime now,
  }) async {
    final normName = className.trim();
    final normSec = section.trim().isEmpty ? 'A' : section.trim().toUpperCase();
    final existing = await _isar.classEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .nameEqualTo(normName, caseSensitive: false)
        .sectionEqualTo(normSec, caseSensitive: false)
        .isDeletedEqualTo(false)
        .findFirst();
    if (existing != null) return existing;

    final created = ClassEntity()
      ..remoteId = _uuid.v4()
      ..schoolId = schoolId
      ..name = normName
      ..section = normSec
      ..isDeleted = false;
    await _isar.classEntitys.put(created);
    // The server rejects a student whose class it has never seen.
    await _isar.pendingMutationEntitys.put(
      PendingMutationEntity()
        ..idempotencyKey = _uuid.v4()
        ..schoolId = schoolId
        ..entity = 'class'
        ..op = 'upsert'
        ..clientTimestamp = now
        ..syncAfter = now.add(_undoHold)
        ..payloadJson = jsonEncode({
          'id': created.remoteId,
          'school_id': created.schoolId,
          'name': created.name,
          'section': created.section,
          'is_deleted': false,
        })
        ..syncStatus = 'pending',
    );
    return created;
  }

  Future<StudentEntity> upsertStudent({
    String? existingRemoteId,
    required String schoolId,
    required String className,
    required String section,
    required String firstName,
    required String rollNumber,
    required String gender,
    required String parentPhone,
    bool isActive = true,
  }) async {
    final normalizedPhone = StudentsCsvParser.normalizeIndianPhone(parentPhone);
    if (normalizedPhone == null) {
      throw ArgumentError('Enter a valid 10-digit Indian mobile number.');
    }

    final now = DateTime.now().toUtc();
    return _isar.writeTxn(() async {
      final cls = await _getOrCreateClass(
        schoolId: schoolId,
        className: className,
        section: section,
        now: now,
      );

      StudentEntity? student;
      if (existingRemoteId != null) {
        student = await _isar.studentEntitys
            .filter()
            .remoteIdEqualTo(existingRemoteId)
            .findFirst();
      } else {
        student = await _isar.studentEntitys
            .filter()
            .schoolIdEqualTo(schoolId)
            .classIdEqualTo(cls.remoteId)
            .rollNumberEqualTo(rollNumber.trim(), caseSensitive: false)
            .isDeletedEqualTo(false)
            .findFirst();
      }

      final encryptedPhone = await _crypto.encryptForClass(
        classId: cls.remoteId,
        plaintext: normalizedPhone,
      );

      student ??= StudentEntity()..remoteId = _uuid.v4();
      student
        ..schoolId = schoolId
        ..classId = cls.remoteId
        ..firstName = firstName.trim()
        ..rollNumber = rollNumber.trim()
        ..gender = gender
        ..parentPhoneEnc = encryptedPhone
        ..isActive = isActive
        ..isDeleted = false;

      await _isar.studentEntitys.put(student);
      await _isar.pendingMutationEntitys.put(
        PendingMutationEntity()
          ..idempotencyKey = _uuid.v4()
          ..schoolId = schoolId
          ..entity = 'student'
          ..op = 'upsert'
          ..clientTimestamp = now
          ..syncAfter = now.add(_undoHold)
          ..payloadJson = jsonEncode({
            'id': student.remoteId,
            'school_id': student.schoolId,
            'class_id': student.classId,
            'first_name': student.firstName,
            'roll_number': student.rollNumber,
            'gender': student.gender,
            'parent_phone': normalizedPhone,
            'is_active': student.isActive,
            'is_deleted': student.isDeleted,
          })
          ..syncStatus = 'pending',
      );
      return student;
    });
  }

  /// Imports parsed CSV rows, upserting duplicates on `(class_name, section, roll_number)`.
  Future<int> importParsedRows({
    required String schoolId,
    required List<ParsedStudentRow> rows,
  }) async {
    var count = 0;
    for (final row in rows) {
      await upsertStudent(
        schoolId: schoolId,
        className: row.className,
        section: row.section,
        firstName: row.firstName,
        rollNumber: row.rollNumber,
        gender: row.gender,
        parentPhone: row.parentPhone,
        isActive: row.isActive,
      );
      count++;
    }
    return count;
  }
}
