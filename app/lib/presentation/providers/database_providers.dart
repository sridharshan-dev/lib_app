import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';

import '../../core/constants/enums.dart';
import '../../data/local/catalog_repository.dart';
import '../../data/local/collections.dart';
import '../../data/local/lending_repository.dart';
import '../../data/local/local_queries.dart';
import '../../data/local/sample_seed.dart';
import '../../data/local/settings_repository.dart';
import '../../data/local/student_repository.dart';
import '../../data/local/wishlist_repository.dart';
import '../../data/remote/isbn_lookup_service.dart';
import '../../data/sync/mock_sync_service.dart';
import 'app_providers.dart';

/// Live Isar instance overridden in `main.dart` at startup.
/// Kept nullable so widget tests run without opening native Isar binaries.
final isarProvider = Provider<Isar?>((ref) => null);

final localQueriesProvider = Provider<LocalLibraryQueries?>((ref) {
  final isar = ref.watch(isarProvider);
  return isar == null ? null : LocalLibraryQueries(isar);
});

final localSyncRepositoryProvider = Provider<LocalSyncRepository?>((ref) {
  final isar = ref.watch(isarProvider);
  return isar == null ? null : LocalSyncRepository(isar);
});

final catalogRepositoryProvider = Provider<CatalogRepository?>((ref) {
  final isar = ref.watch(isarProvider);
  return isar == null ? null : CatalogRepository(isar);
});

/// Online ISBN lookup used to pre-fill the Add Book form (`F13`).
final isbnLookupServiceProvider = Provider<IsbnLookupService>((ref) {
  final service = IsbnLookupService();
  ref.onDispose(service.close);
  return service;
});

final studentRepositoryProvider = Provider<StudentRepository?>((ref) {
  final isar = ref.watch(isarProvider);
  return isar == null ? null : StudentRepository(isar);
});

final settingsRepositoryProvider = Provider<SettingsRepository?>((ref) {
  final isar = ref.watch(isarProvider);
  return isar == null ? null : SettingsRepository(isar);
});

final lendingRepositoryProvider = Provider<LendingRepository?>((ref) {
  final isar = ref.watch(isarProvider);
  return isar == null ? null : LendingRepository(isar);
});

final wishListRepositoryProvider = Provider<WishListRepository?>((ref) {
  final isar = ref.watch(isarProvider);
  return isar == null ? null : WishListRepository(isar);
});

/// School the active user is working in: their only one, or the one picked on
/// the school picker.
class ActiveSchoolIdNotifier extends Notifier<String> {
  @override
  String build() =>
      ref.watch(activeUserProfileProvider).schoolIds.firstOrNull ??
      SampleSeedData.pilotSchoolId;

  void setSchoolId(String id) => state = id;
}

final activeSchoolIdProvider =
    NotifierProvider<ActiveSchoolIdNotifier, String>(
  ActiveSchoolIdNotifier.new,
);

/// False while a user with 2+ schools still has to pick one.
class SchoolPickedNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(activeUserProfileProvider).schoolIds.length < 2;

  void markPicked() => state = true;
}

final schoolPickedProvider =
    NotifierProvider<SchoolPickedNotifier, bool>(SchoolPickedNotifier.new);

/// The active user's schools that have been downloaded to this phone.
final userSchoolsProvider = FutureProvider<List<SchoolEntity>>((ref) async {
  ref.watch(dataRevisionProvider);
  final queries = ref.watch(localQueriesProvider);
  final ids = ref.watch(activeUserProfileProvider).schoolIds;
  if (queries == null) return const [];
  return queries.loadSchools(ids);
});

/// Bumped after any local DB write / sample load so all dependent UI refreshes.
class DataRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final dataRevisionProvider =
    NotifierProvider<DataRevisionNotifier, int>(DataRevisionNotifier.new);

/// Live network connectivity stream via `connectivity_plus` (N1).
final connectivityStateProvider = StreamProvider<ConnectionSyncState>((ref) {
  final connectivity = Connectivity();
  return connectivity.onConnectivityChanged.map((results) {
    final hasNetwork =
        results.any((r) => r != ConnectivityResult.none);
    return hasNetwork ? ConnectionSyncState.online : ConnectionSyncState.offline;
  });
});

/// Live pending offline mutation count from Isar outbox.
final pendingSyncCountProvider = FutureProvider<int>((ref) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(localSyncRepositoryProvider);
  if (repo == null) return 0;
  return repo.countPendingMutations();
});

/// Combined sync status snapshot used by the persistent header badge.
final liveSyncStatusProvider = Provider<SyncStatusSnapshot>((ref) {
  final manual = ref.watch(syncStatusProvider);
  final connAsync = ref.watch(connectivityStateProvider);
  final pendingAsync = ref.watch(pendingSyncCountProvider);

  return SyncStatusSnapshot(
    connection: connAsync.value ?? manual.connection,
    pendingCount: pendingAsync.value ?? manual.pendingCount,
  );
});

/// Live Home summary tiles & overdue list (`F7`, `F11`).
final homeSnapshotProvider = FutureProvider<HomeDashboardSnapshot>((ref) async {
  ref.watch(dataRevisionProvider);
  final queries = ref.watch(localQueriesProvider);
  if (queries == null) return const HomeDashboardSnapshot();
  return queries.loadHomeSnapshot(
    schoolId: ref.watch(activeSchoolIdProvider),
  );
});

/// Live Books catalogue list with copy counts (`F1`).
final booksListProvider = FutureProvider<List<BookWithCopyStats>>((ref) async {
  ref.watch(dataRevisionProvider);
  final queries = ref.watch(localQueriesProvider);
  if (queries == null) return const [];
  return queries.loadBooksWithStats(
    schoolId: ref.watch(activeSchoolIdProvider),
  );
});

/// Live Students list with class info (no photos per `N7`).
final studentsListProvider =
    FutureProvider<List<StudentWithClass>>((ref) async {
  ref.watch(dataRevisionProvider);
  final queries = ref.watch(localQueriesProvider);
  if (queries == null) return const [];
  return queries.loadStudentsWithClass(
    schoolId: ref.watch(activeSchoolIdProvider),
  );
});

/// Live Wish List items (`F9, F10`).
final wishListItemsProvider =
    FutureProvider<List<WishListItemEntity>>((ref) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(wishListRepositoryProvider);
  final schoolId = ref.watch(activeSchoolIdProvider);
  if (repo == null) return const [];
  return repo.listItems(schoolId);
});

/// Live double-issue conflict loans (`Q3`).
final conflictLoansProvider = FutureProvider<List<LoanEntity>>((ref) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(lendingRepositoryProvider);
  final schoolId = ref.watch(activeSchoolIdProvider);
  if (repo == null) return const [];
  return repo.listConflictLoans(schoolId);
});

/// Loads deterministic sample data matching `supabase/seed.sql` into Isar.
Future<bool> loadSampleDataIntoIsar(WidgetRef ref) async {
  final repo = ref.read(localSyncRepositoryProvider);
  if (repo == null) return false;
  await repo.applyPullPayload(
    schoolId: SampleSeedData.pilotSchoolId,
    payload: SampleSeedData.buildPullPayload(),
  );
  ref.read(dataRevisionProvider.notifier).bump();
  return true;
}
