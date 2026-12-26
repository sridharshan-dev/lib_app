import 'dart:convert';

import 'package:isar_community/isar.dart';
import 'package:uuid/uuid.dart';

import '../../core/security/field_crypto_service.dart';
import '../local/collections.dart';

/// Applies `sync-pull` payloads into Isar and manages the persisted 5-second
/// undo outbox (`PendingMutationEntity.syncAfter`) per `docs/api_contract.md`.
class LocalSyncRepository {
  LocalSyncRepository(
    this._isar, {
    Uuid? uuid,
    FieldCryptoService? crypto,
  })  : _uuid = uuid ?? const Uuid(),
        _crypto = crypto ?? FieldCryptoService();

  final Isar _isar;
  final Uuid _uuid;
  final FieldCryptoService _crypto;

  static const Duration undoHoldDuration = Duration(seconds: 5);

  /// Applies a JSON map matching `docs/mocks/sync_pull_sample.json`.
  Future<int> applyPullPayload({
    required String schoolId,
    required Map<String, dynamic> payload,
  }) async {
    final changes = (payload['changes'] as Map<String, dynamic>?) ?? const {};
    final nextVersion = (payload['next_version'] as num?)?.toInt() ?? 0;

    // Encrypt parent phones OUTSIDE the Isar write transaction to avoid
    // holding a DB lock across secure-storage platform calls (N6, N7).
    final encryptedPhonesByStudentId = <String, String?>{};
    for (final raw in (changes['students'] as List<dynamic>? ?? const [])) {
      final m = raw as Map<String, dynamic>;
      encryptedPhonesByStudentId[m['id'] as String] =
          await _crypto.encryptForClass(
        classId: m['class_id'] as String,
        plaintext: m['parent_phone'] as String?,
      );
    }

    await _isar.writeTxn(() async {
      for (final raw in (changes['schools'] as List<dynamic>? ?? const [])) {
        final m = raw as Map<String, dynamic>;
        final entity = SchoolEntity()
          ..remoteId = m['id'] as String
          ..code = m['code'] as String
          ..name = m['name'] as String
          ..district = m['district'] as String?
          ..isDeleted = (m['is_deleted'] as bool?) ?? false
          ..syncVersion = (m['sync_version'] as num?)?.toInt() ?? 0;
        await _isar.schoolEntitys.put(entity);
      }

      for (final raw
          in (changes['school_settings'] as List<dynamic>? ?? const [])) {
        final m = raw as Map<String, dynamic>;
        final entity = SchoolSettingsEntity()
          ..schoolId = m['school_id'] as String
          ..loanPeriodDays = (m['loan_period_days'] as num?)?.toInt() ?? 7
          ..borrowingLimit = (m['borrowing_limit'] as num?)?.toInt() ?? 2
          ..reminderDay1 = (m['reminder_day_1'] as num?)?.toInt() ?? 1
          ..reminderDay2 = (m['reminder_day_2'] as num?)?.toInt() ?? 7
          ..lostPromptDays = (m['lost_prompt_days'] as num?)?.toInt() ?? 30
          ..skipSaturdays = (m['skip_saturdays'] as bool?) ?? false
          ..defaultLanguage = (m['default_language'] as String?) ?? 'ta'
          ..isDeleted = (m['is_deleted'] as bool?) ?? false
          ..syncVersion = (m['sync_version'] as num?)?.toInt() ?? 0;
        await _isar.schoolSettingsEntitys.put(entity);
      }

      for (final raw in (changes['classes'] as List<dynamic>? ?? const [])) {
        final m = raw as Map<String, dynamic>;
        final entity = ClassEntity()
          ..remoteId = m['id'] as String
          ..schoolId = m['school_id'] as String
          ..name = m['name'] as String
          ..section = (m['section'] as String?) ?? 'A'
          ..isDeleted = (m['is_deleted'] as bool?) ?? false
          ..syncVersion = (m['sync_version'] as num?)?.toInt() ?? 0;
        await _isar.classEntitys.put(entity);
      }

      for (final raw in (changes['students'] as List<dynamic>? ?? const [])) {
        final m = raw as Map<String, dynamic>;
        final studentId = m['id'] as String;
        final entity = StudentEntity()
          ..remoteId = studentId
          ..schoolId = m['school_id'] as String
          ..classId = m['class_id'] as String
          ..firstName = m['first_name'] as String
          ..rollNumber = m['roll_number'] as String
          ..gender = m['gender'] as String
          ..parentPhoneEnc = encryptedPhonesByStudentId[studentId]
          ..isActive = (m['is_active'] as bool?) ?? true
          ..isDeleted = (m['is_deleted'] as bool?) ?? false
          ..syncVersion = (m['sync_version'] as num?)?.toInt() ?? 0;
        await _isar.studentEntitys.put(entity);
      }

      for (final raw in (changes['books'] as List<dynamic>? ?? const [])) {
        final m = raw as Map<String, dynamic>;
        final entity = BookEntity()
          ..remoteId = m['id'] as String
          ..schoolId = m['school_id'] as String
          ..title = m['title'] as String
          ..author = m['author'] as String?
          ..language = (m['language'] as String?) ?? 'ta'
          ..readingLevel = m['reading_level'] as String?
          ..category = m['category'] as String?
          ..isbn = m['isbn'] as String?
          ..coverPhotoUrl = m['cover_photo_url'] as String?
          ..isDeleted = (m['is_deleted'] as bool?) ?? false
          ..syncVersion = (m['sync_version'] as num?)?.toInt() ?? 0;
        await _isar.bookEntitys.put(entity);
      }

      for (final raw in (changes['book_copies'] as List<dynamic>? ?? const [])) {
        final m = raw as Map<String, dynamic>;
        final entity = BookCopyEntity()
          ..remoteId = m['id'] as String
          ..schoolId = m['school_id'] as String
          ..bookId = m['book_id'] as String
          ..copyCode = m['copy_code'] as String
          ..shelf = m['shelf'] as String?
          ..condition = (m['condition'] as String?) ?? 'good'
          ..status = (m['status'] as String?) ?? 'on_shelf'
          ..donatedBy = m['donated_by'] as String?
          ..isDeleted = (m['is_deleted'] as bool?) ?? false
          ..syncVersion = (m['sync_version'] as num?)?.toInt() ?? 0;
        await _isar.bookCopyEntitys.put(entity);
      }

      for (final raw in (changes['loans'] as List<dynamic>? ?? const [])) {
        final m = raw as Map<String, dynamic>;
        final returnedRaw = m['returned_at_client'] as String?;
        final entity = LoanEntity()
          ..remoteId = m['id'] as String
          ..schoolId = m['school_id'] as String
          ..copyId = m['copy_id'] as String
          ..studentId = m['student_id'] as String
          ..issuedByUserId = m['issued_by_user_id'] as String?
          ..returnedToUserId = m['returned_to_user_id'] as String?
          ..issuedAtClient = DateTime.parse(m['issued_at_client'] as String).toUtc()
          ..returnedAtClient =
              returnedRaw == null ? null : DateTime.parse(returnedRaw).toUtc()
          ..dueDate = m['due_date'] as String
          ..status = (m['status'] as String?) ?? 'active'
          ..conditionOnIssue = (m['condition_on_issue'] as String?) ?? 'good'
          ..conditionOnReturn = m['condition_on_return'] as String?
          ..conflictWithLoanId = m['conflict_with_loan_id'] as String?
          ..resolutionNote = m['resolution_note'] as String?
          ..notes = m['notes'] as String?
          ..syncStatus = 'synced'
          ..isDeleted = (m['is_deleted'] as bool?) ?? false
          ..syncVersion = (m['sync_version'] as num?)?.toInt() ?? 0;
        await _isar.loanEntitys.put(entity);
      }

      final meta = SyncMetaEntity()
        ..schoolId = schoolId
        ..lastSyncVersion = nextVersion
        ..lastSyncedAt = DateTime.now().toUtc();
      await _isar.syncMetaEntitys.put(meta);
    });

    return nextVersion;
  }

  /// Enqueues an offline mutation held for 5 seconds so Undo survives backgrounding.
  Future<PendingMutationEntity> enqueueWithUndoHold({
    required String schoolId,
    required String entity,
    required String op,
    required Map<String, dynamic> payload,
    DateTime? nowUtc,
  }) async {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    final mutation = PendingMutationEntity()
      ..idempotencyKey = _uuid.v4()
      ..schoolId = schoolId
      ..entity = entity
      ..op = op
      ..clientTimestamp = now
      ..syncAfter = now.add(undoHoldDuration)
      ..payloadJson = jsonEncode(payload)
      ..syncStatus = 'pending';

    await _isar.writeTxn(() async {
      await _isar.pendingMutationEntitys.put(mutation);
    });
    return mutation;
  }

  /// Reverses a queued mutation ONLY if its 5-second undo window has not elapsed.
  Future<bool> undoIfWithinHoldWindow(
    String idempotencyKey, {
    DateTime? nowUtc,
  }) async {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    return _isar.writeTxn(() async {
      final existing = await _isar.pendingMutationEntitys
          .filter()
          .idempotencyKeyEqualTo(idempotencyKey)
          .findFirst();
      if (existing == null || existing.syncStatus != 'pending') return false;
      if (!now.isBefore(existing.syncAfter)) return false;
      return _isar.pendingMutationEntitys.delete(existing.isarId);
    });
  }

  /// Returns mutations ready to push (past their 5-second `syncAfter` hold).
  Future<List<PendingMutationEntity>> getEligibleMutations({
    DateTime? nowUtc,
    int limit = 100,
  }) async {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    final pending = await _isar.pendingMutationEntitys
        .filter()
        .syncStatusEqualTo('pending')
        .sortByClientTimestamp()
        .findAll();
    return pending
        .where((m) => !now.isBefore(m.syncAfter))
        .take(limit)
        .toList();
  }

  Future<int> countPendingMutations() => _isar.pendingMutationEntitys
      .filter()
      .syncStatusEqualTo('pending')
      .count();
}
