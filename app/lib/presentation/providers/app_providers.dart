import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/enums.dart';
import '../../core/security/field_crypto_service.dart';
import '../../core/security/local_session_service.dart';
import '../../core/security/pin_service.dart';
import '../../data/local/language_preference.dart';

/// Language saved by an earlier launch; overridden in `main.dart`.
final savedLanguageProvider = Provider<AppLanguage?>((ref) => null);

final languagePreferenceProvider =
    Provider<LanguagePreference>((ref) => const LanguagePreference());

/// Selected UI language (`ta` or `en`), switchable anytime (N4).
class AppLanguageNotifier extends Notifier<AppLanguage> {
  @override
  AppLanguage build() => ref.read(savedLanguageProvider) ?? AppLanguage.ta;

  void setLanguage(AppLanguage language) {
    state = language;
    // Until the first-launch picker is confirmed, this is only a preview.
    if (ref.read(languagePickerDoneProvider)) {
      ref.read(languagePreferenceProvider).save(language);
    }
  }
}

final appLanguageProvider =
    NotifierProvider<AppLanguageNotifier, AppLanguage>(AppLanguageNotifier.new);

/// Tracks whether the user completed the first-launch language picker.
class LanguagePickerDoneNotifier extends Notifier<bool> {
  @override
  bool build() => ref.read(savedLanguageProvider) != null;

  void markDone() {
    state = true;
    ref.read(languagePreferenceProvider).save(ref.read(appLanguageProvider));
  }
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

final fieldCryptoServiceProvider = Provider<FieldCryptoService>(
  (ref) => FieldCryptoService(),
);

final pinServiceProvider = Provider<PinService>(
  (ref) => PinService(),
);

final localSessionServiceProvider = Provider<LocalSessionService>(
  (ref) => LocalSessionService(),
);

/// False at every launch until a user enters or sets up a PIN (`N6`).
class SessionUnlockedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void unlock() => state = true;
}

final sessionUnlockedProvider =
    NotifierProvider<SessionUnlockedNotifier, bool>(
  SessionUnlockedNotifier.new,
);

/// Active unlocked user profile on this shared phone (`N6, N7`).
/// The seeded School Admin default is never shown: [sessionUnlockedProvider]
/// keeps the app on the PIN screen until a user is chosen.
class ActiveUserProfileNotifier extends Notifier<CachedUserProfile> {
  @override
  CachedUserProfile build() => CachedUserProfile.seedProfiles()[1];

  void switchUser(CachedUserProfile profile) => state = profile;
}

final activeUserProfileProvider =
    NotifierProvider<ActiveUserProfileNotifier, CachedUserProfile>(
  ActiveUserProfileNotifier.new,
);

/// Active user role used for UI gating (server-side RLS remains authoritative, N8).
class ActiveUserRoleNotifier extends Notifier<AppRole> {
  @override
  AppRole build() => ref.watch(activeUserProfileProvider).role;

  void setRole(AppRole role) {
    final current = ref.read(activeUserProfileProvider);
    ref.read(activeUserProfileProvider.notifier).switchUser(
          CachedUserProfile(
            userId: current.userId,
            fullName: current.fullName,
            role: role,
            schoolIds: current.schoolIds,
            assignedClassIds: current.assignedClassIds,
          ),
        );
  }
}

final activeUserRoleProvider =
    NotifierProvider<ActiveUserRoleNotifier, AppRole>(
  ActiveUserRoleNotifier.new,
);
