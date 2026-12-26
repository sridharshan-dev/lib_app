import 'dart:convert';

import 'package:isar_community/isar.dart';
import 'package:uuid/uuid.dart';

import 'collections.dart';

/// Offline-first repository for School Settings, Holidays & SMS Templates (`F12`).
class SettingsRepository {
  SettingsRepository(this._isar, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final Isar _isar;
  final Uuid _uuid;
  static const Duration _undoHold = Duration(seconds: 5);

  Future<SchoolSettingsEntity> getOrCreateSettings(String schoolId) async {
    final existing = await _isar.schoolSettingsEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .findFirst();
    if (existing != null) return existing;
    return SchoolSettingsEntity()..schoolId = schoolId;
  }

  Future<void> saveSettings(SchoolSettingsEntity settings) async {
    final now = DateTime.now().toUtc();
    await _isar.writeTxn(() async {
      await _isar.schoolSettingsEntitys.put(settings);
      await _isar.pendingMutationEntitys.put(
        _mutation(
          schoolId: settings.schoolId,
          entity: 'school_settings',
          op: 'upsert',
          now: now,
          payload: {
            'school_id': settings.schoolId,
            'loan_period_days': settings.loanPeriodDays,
            'borrowing_limit': settings.borrowingLimit,
            'reminder_day_1': settings.reminderDay1,
            'reminder_day_2': settings.reminderDay2,
            'lost_prompt_days': settings.lostPromptDays,
            'skip_saturdays': settings.skipSaturdays,
            'default_language': settings.defaultLanguage,
            'is_deleted': settings.isDeleted,
          },
        ),
      );
    });
  }

  Future<List<SchoolHolidayEntity>> listHolidays(String schoolId) async {
    final rows = await _isar.schoolHolidayEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .findAll();
    rows.sort((a, b) => a.holidayDate.compareTo(b.holidayDate));
    return rows;
  }

  Future<SchoolHolidayEntity> addHoliday({
    required String schoolId,
    required String holidayDateIso,
    required String label,
  }) async {
    final now = DateTime.now().toUtc();
    final existing = await _isar.schoolHolidayEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .holidayDateEqualTo(holidayDateIso)
        .findFirst();
    final holiday = existing ?? (SchoolHolidayEntity()..remoteId = _uuid.v4());
    holiday
      ..schoolId = schoolId
      ..holidayDate = holidayDateIso
      ..label = label.trim()
      ..isDeleted = false
      ..deletedAt = null;

    await _isar.writeTxn(() async {
      await _isar.schoolHolidayEntitys.put(holiday);
      await _isar.pendingMutationEntitys.put(
        _mutation(
          schoolId: schoolId,
          entity: 'school_holiday',
          op: 'upsert',
          now: now,
          payload: {
            'id': holiday.remoteId,
            'school_id': holiday.schoolId,
            'holiday_date': holiday.holidayDate,
            'label': holiday.label,
            'is_deleted': false,
          },
        ),
      );
    });
    return holiday;
  }

  Future<void> softDeleteHoliday(SchoolHolidayEntity holiday) async {
    final now = DateTime.now().toUtc();
    holiday
      ..isDeleted = true
      ..deletedAt = now;
    await _isar.writeTxn(() async {
      await _isar.schoolHolidayEntitys.put(holiday);
      await _isar.pendingMutationEntitys.put(
        _mutation(
          schoolId: holiday.schoolId,
          entity: 'school_holiday',
          op: 'soft_delete',
          now: now,
          payload: {'id': holiday.remoteId, 'is_deleted': true},
        ),
      );
    });
  }

  Future<List<ReminderTemplateEntity>> listTemplates(String schoolId) async {
    final rows = await _isar.reminderTemplateEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .findAll();
    rows.sort((a, b) => '${a.reminderType}_${a.language}'
        .compareTo('${b.reminderType}_${b.language}'));
    return rows;
  }

  Future<void> saveTemplate({
    required String schoolId,
    required String reminderType,
    required String language,
    required String bodyTemplate,
  }) async {
    final now = DateTime.now().toUtc();
    final existing = await _isar.reminderTemplateEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .reminderTypeEqualTo(reminderType)
        .channelEqualTo('sms')
        .languageEqualTo(language)
        .findFirst();

    final tpl = existing ?? (ReminderTemplateEntity()..remoteId = _uuid.v4());
    tpl
      ..schoolId = schoolId
      ..reminderType = reminderType
      ..channel = 'sms'
      ..language = language
      ..bodyTemplate = bodyTemplate.trim()
      ..isActive = true
      ..isDeleted = false;

    await _isar.writeTxn(() async {
      await _isar.reminderTemplateEntitys.put(tpl);
      await _isar.pendingMutationEntitys.put(
        _mutation(
          schoolId: schoolId,
          entity: 'reminder_template',
          op: 'upsert',
          now: now,
          payload: {
            'id': tpl.remoteId,
            'school_id': tpl.schoolId,
            'reminder_type': tpl.reminderType,
            'channel': tpl.channel,
            'language': tpl.language,
            'body_template': tpl.bodyTemplate,
            'is_active': true,
            'is_deleted': false,
          },
        ),
      );
    });
  }

  PendingMutationEntity _mutation({
    required String schoolId,
    required String entity,
    required String op,
    required DateTime now,
    required Map<String, dynamic> payload,
  }) =>
      PendingMutationEntity()
        ..idempotencyKey = _uuid.v4()
        ..schoolId = schoolId
        ..entity = entity
        ..op = op
        ..clientTimestamp = now
        ..syncAfter = now.add(_undoHold)
        ..payloadJson = jsonEncode(payload)
        ..syncStatus = 'pending';
}
