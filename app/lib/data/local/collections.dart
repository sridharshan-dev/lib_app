import 'package:isar_community/isar.dart';

part 'collections.g.dart';

/// Isar v3 (`isar_community`) collections mapped 1:1 to
/// `supabase/migrations/0001_initial_schema.sql` and `docs/api_contract.md`.
///
/// Primary keys use `remoteId` (UUIDv4 string generated client-side so offline
/// inserts sync with zero ID remapping). `isarId` is Isar's local auto-increment.
/// Note: NO child photos are ever stored on [StudentEntity] (N7).

@collection
class SchoolEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String remoteId;

  late String code;
  late String name;
  String? district;
  bool isDeleted = false;
  DateTime? deletedAt;
  int syncVersion = 0;
}

@collection
class SchoolSettingsEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String schoolId;

  int loanPeriodDays = 7;
  int borrowingLimit = 2;
  int reminderDay1 = 1;
  int reminderDay2 = 7;
  int lostPromptDays = 30;
  bool skipSaturdays = false;
  String defaultLanguage = 'ta';
  bool isDeleted = false;
  DateTime? deletedAt;
  int syncVersion = 0;
}

@collection
class SchoolHolidayEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String remoteId;

  @Index()
  late String schoolId;

  late String holidayDate; // YYYY-MM-DD (IST)
  late String label;
  bool isDeleted = false;
  DateTime? deletedAt;
  int syncVersion = 0;
}

@collection
class ReminderTemplateEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String remoteId;

  @Index()
  late String schoolId;

  late String reminderType; // overdue_day_1 | overdue_day_7 | overdue_day_30
  late String channel; // sms | whatsapp
  late String language; // ta | en
  late String bodyTemplate;
  String? dltTemplateId;
  bool isActive = true;
  bool isDeleted = false;
  DateTime? deletedAt;
  int syncVersion = 0;
}

@collection
class ClassEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String remoteId;

  @Index()
  late String schoolId;

  late String name;
  String section = 'A';
  bool isDeleted = false;
  DateTime? deletedAt;
  int syncVersion = 0;
}

@collection
class StudentEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String remoteId;

  @Index()
  late String schoolId;

  @Index()
  late String classId;

  late String firstName;
  late String rollNumber;
  late String gender; // girl | boy | other

  /// Encrypted parent phone scoped to class key on shared devices (N6, N7).
  /// Never store plaintext across unauthorized user sessions.
  String? parentPhoneEnc;

  bool isActive = true;
  bool isDeleted = false;
  DateTime? deletedAt;
  int syncVersion = 0;
}

@collection
class BookEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String remoteId;

  @Index()
  late String schoolId;

  @Index(type: IndexType.value, caseSensitive: false)
  late String title;

  String? author;
  String language = 'ta';
  String? readingLevel;
  String? category;
  String? isbn;
  String? coverPhotoUrl;
  bool isDeleted = false;
  DateTime? deletedAt;
  int syncVersion = 0;
}

@collection
class BookCopyEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String remoteId;

  @Index()
  late String schoolId;

  @Index()
  late String bookId;

  @Index(unique: true, replace: true, caseSensitive: false)
  late String copyCode; // TM-<SCHOOL_CODE>-<6-DIGIT>

  String? shelf;
  String condition = 'good'; // new | good | fair | poor | damaged
  String status = 'on_shelf'; // on_shelf | borrowed | lost | damaged | retired
  String? donatedBy;
  bool isDeleted = false;
  DateTime? deletedAt;
  int syncVersion = 0;
}

@collection
class LoanEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String remoteId;

  @Index()
  late String schoolId;

  @Index()
  late String copyId;

  @Index()
  late String studentId;

  String? issuedByUserId;
  String? returnedToUserId;
  late DateTime issuedAtClient; // UTC
  DateTime? returnedAtClient; // UTC
  late String dueDate; // YYYY-MM-DD (IST)
  String status = 'active'; // active | returned | lost | conflict_flagged | conflict_resolved
  String conditionOnIssue = 'good';
  String? conditionOnReturn;
  String? conflictWithLoanId;
  String? resolutionNote;
  String? notes;
  String syncStatus = 'synced'; // pending | synced | conflict | failed
  bool isDeleted = false;
  DateTime? deletedAt;
  int syncVersion = 0;
}

@collection
class LoanReviewEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String remoteId;

  @Index()
  late String schoolId;

  @Index(unique: true, replace: true)
  late String loanId;

  late String studentId;
  late String bookId;
  late String rating; // loved | okay | not_for_me
  String? teacherComment;
  String syncStatus = 'pending';
  bool isDeleted = false;
  DateTime? deletedAt;
  int syncVersion = 0;
}

@collection
class ReminderEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String remoteId;

  @Index()
  late String schoolId;

  @Index()
  late String loanId;

  late String studentId;
  late String reminderType;
  late String channel;
  late String sentDate; // YYYY-MM-DD (IST)
  late String status;
  bool isDeleted = false;
  DateTime? deletedAt;
  int syncVersion = 0;
}

@collection
class WishListItemEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String remoteId;

  @Index()
  late String schoolId;

  String? sourceBookId;
  String? sourceCopyId;
  late String title;
  String? author;
  String language = 'ta';
  String? readingLevel;
  String priority = 'medium';
  String status = 'open';
  int qtyNeeded = 1;
  String? reason;
  bool isDeleted = false;
  DateTime? deletedAt;
  int syncVersion = 0;
}

@collection
class AdminNotificationEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String remoteId;

  @Index()
  late String schoolId;

  late String type;
  late String title;
  late String body;
  String? refEntity;
  String? refId;
  bool isRead = false;
  bool isDeleted = false;
  DateTime? deletedAt;
  int syncVersion = 0;
}

/// Offline sync outbox queue with persisted 5-second undo hold (`F6`, `N1`).
/// Sync worker ignores entries while `DateTime.now().toUtc().isBefore(syncAfter)`.
@collection
class PendingMutationEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String idempotencyKey;

  @Index()
  late String schoolId;

  late String entity; // loan | loan_return | book | book_copy | student | ...
  late String op; // upsert | soft_delete
  late DateTime clientTimestamp; // UTC
  late DateTime syncAfter; // clientTimestamp + 5s undo window (survives backgrounding)
  late String payloadJson;

  @Index()
  String syncStatus = 'pending'; // pending | synced | conflict | failed

  int retryCount = 0;
  String? lastErrorCode;
  String? lastErrorMessage;
}

/// Stores last delta `sync_version` cursor per school.
@collection
class SyncMetaEntity {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String schoolId;

  int lastSyncVersion = 0;
  DateTime? lastSyncedAt;
}
