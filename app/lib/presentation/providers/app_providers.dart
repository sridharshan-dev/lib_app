import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/enums.dart';

/// Selected UI language (`ta` or `en`), switchable anytime (N4).
class AppLanguageNotifier extends Notifier<AppLanguage> {
  @override
  AppLanguage build() => AppLanguage.ta;

  void setLanguage(AppLanguage language) => state = language;
}

final appLanguageProvider =
    NotifierProvider<AppLanguageNotifier, AppLanguage>(AppLanguageNotifier.new);

/// Tracks whether the user completed the first-launch language picker.
class LanguagePickerDoneNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void markDone() => state = true;
}

final languagePickerDoneProvider =
    NotifierProvider<LanguagePickerDoneNotifier, bool>(
  LanguagePickerDoneNotifier.new,
);

/// Current persistent bottom tab index (0=Home, 1=Scan, 2=Books, 3=Students, 4=More).
class CurrentTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setTab(int index) => state = index;
}

final currentTabProvider =
    NotifierProvider<CurrentTabNotifier, int>(CurrentTabNotifier.new);

/// Visible sync status indicator state (N1).
class SyncStatusSnapshot {
  const SyncStatusSnapshot({
    this.connection = ConnectionSyncState.offline,
    this.pendingCount = 0,
  });

  final ConnectionSyncState connection;
  final int pendingCount;

  SyncStatusSnapshot copyWith({
    ConnectionSyncState? connection,
    int? pendingCount,
  }) =>
      SyncStatusSnapshot(
        connection: connection ?? this.connection,
        pendingCount: pendingCount ?? this.pendingCount,
      );
}

class SyncStatusNotifier extends Notifier<SyncStatusSnapshot> {
  @override
  SyncStatusSnapshot build() => const SyncStatusSnapshot();

  void update({ConnectionSyncState? connection, int? pendingCount}) {
    state = state.copyWith(connection: connection, pendingCount: pendingCount);
  }
}

final syncStatusProvider =
    NotifierProvider<SyncStatusNotifier, SyncStatusSnapshot>(
  SyncStatusNotifier.new,
);

/// Active user role used for UI gating (real value comes from Firebase JWT / PIN in Step 5).
/// Server-side RLS remains the authoritative security boundary (N8).
class ActiveUserRoleNotifier extends Notifier<AppRole> {
  @override
  AppRole build() => AppRole.schoolAdmin;

  void setRole(AppRole role) => state = role;
}

final activeUserRoleProvider =
    NotifierProvider<ActiveUserRoleNotifier, AppRole>(
  ActiveUserRoleNotifier.new,
);
