/// Canonical enums matching `docs/api_contract.md` (v1.0.0) and
/// `supabase/migrations/0001_initial_schema.sql`.
///
/// Always serialize using `.wireValue` so Dart, Isar, JSON, and Postgres match 1:1.
library;

enum AppRole {
  superAdmin('super_admin'),
  schoolAdmin('school_admin'),
  teacher('teacher');

  const AppRole(this.wireValue);
  final String wireValue;

  static AppRole fromWire(String? v) => AppRole.values.firstWhere(
        (e) => e.wireValue == v,
        orElse: () => AppRole.teacher,
      );
}

enum AppLanguage {
  ta('ta'),
  en('en');

  const AppLanguage(this.wireValue);
  final String wireValue;

  static AppLanguage fromWire(String? v) => AppLanguage.values.firstWhere(
        (e) => e.wireValue == v,
        orElse: () => AppLanguage.ta,
      );
}

enum StudentGender {
  girl('girl'),
  boy('boy'),
  other('other');

  const StudentGender(this.wireValue);
  final String wireValue;

  static StudentGender fromWire(String? v) => StudentGender.values.firstWhere(
        (e) => e.wireValue == v,
        orElse: () => StudentGender.other,
      );
}

enum CopyStatus {
  onShelf('on_shelf'),
  borrowed('borrowed'),
  lost('lost'),
  damaged('damaged'),
  retired('retired');

  const CopyStatus(this.wireValue);
  final String wireValue;

  static CopyStatus fromWire(String? v) => CopyStatus.values.firstWhere(
        (e) => e.wireValue == v,
        orElse: () => CopyStatus.onShelf,
      );
}

enum BookCondition {
  newBook('new'),
  good('good'),
  fair('fair'),
  poor('poor'),
  damaged('damaged');

  const BookCondition(this.wireValue);
  final String wireValue;

  static BookCondition fromWire(String? v) => BookCondition.values.firstWhere(
        (e) => e.wireValue == v,
        orElse: () => BookCondition.good,
      );
}

enum LoanStatus {
  active('active'),
  returned('returned'),
  lost('lost'),
  conflictFlagged('conflict_flagged'),
  conflictResolved('conflict_resolved');

  const LoanStatus(this.wireValue);
  final String wireValue;

  static LoanStatus fromWire(String? v) => LoanStatus.values.firstWhere(
        (e) => e.wireValue == v,
        orElse: () => LoanStatus.active,
      );
}

enum ReminderType {
  overdueDay1('overdue_day_1'),
  overdueDay7('overdue_day_7'),
  overdueDay30('overdue_day_30');

  const ReminderType(this.wireValue);
  final String wireValue;
}

enum ReminderChannel {
  sms('sms'),
  whatsapp('whatsapp');

  const ReminderChannel(this.wireValue);
  final String wireValue;
}

enum WishListStatus {
  open('open'),
  pledged('pledged'),
  received('received'),
  cancelled('cancelled');

  const WishListStatus(this.wireValue);
  final String wireValue;
}

enum WishListPriority {
  high('high'),
  medium('medium'),
  low('low');

  const WishListPriority(this.wireValue);
  final String wireValue;
}

enum EmojiRating {
  loved('loved'),
  okay('okay'),
  notForMe('not_for_me');

  const EmojiRating(this.wireValue);
  final String wireValue;
}

enum NotificationType {
  loanConflict('loan_conflict'),
  overdueLostPrompt('overdue_lost_prompt'),
  donorPledge('donor_pledge'),
  system('system');

  const NotificationType(this.wireValue);
  final String wireValue;
}

/// Client-only sync lifecycle state stored in Isar.
enum SyncStatus {
  pending('pending'),
  synced('synced'),
  conflict('conflict'),
  failed('failed');

  const SyncStatus(this.wireValue);
  final String wireValue;
}

/// High-level UI sync badge state.
enum ConnectionSyncState {
  online,
  offline,
  syncing,
}
