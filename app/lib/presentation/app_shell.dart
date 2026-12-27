import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants/enums.dart';
import '../core/l10n/app_strings.dart';
import '../data/local/local_queries.dart';
import 'providers/app_providers.dart';
import 'providers/database_providers.dart';
import 'screens/books_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/pin_lock_screen.dart';
import 'screens/scan_screen.dart';
import 'screens/school_settings_screen.dart';
import 'screens/students_screen.dart';
import 'screens/wish_list_screen.dart';

/// Persistent 5-tab navigation shell (`Home`, `Scan` center, `Books`, `Students`, `More`)
/// backed by live `isar_community` queries and `connectivity_plus` status badge (N1, N5).
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabIndex = ref.watch(currentTabProvider);
    final language = ref.watch(appLanguageProvider);
    final syncSnapshot = ref.watch(liveSyncStatusProvider);
    final conflictCount =
        (ref.watch(conflictLoansProvider).value ?? const []).length;
    final strings = AppStrings.of(language);

    final pages = [
      _HomeTab(strings: strings),
      ScanScreen(isActive: tabIndex == 1),
      const BooksScreen(),
      const StudentsScreen(),
      _MoreTab(strings: strings, currentLanguage: language),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.appTitle),
        actions: [
          _SyncStatusBadge(snapshot: syncSnapshot, strings: strings),
          IconButton(
            tooltip: strings.notificationsTitle,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
            ),
            icon: Badge(
              isLabelVisible: conflictCount > 0,
              label: Text('$conflictCount'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
        ],
      ),
      body: IndexedStack(index: tabIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tabIndex,
        onDestinationSelected: (idx) =>
            ref.read(currentTabProvider.notifier).setTab(idx),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: strings.tabHome,
          ),
          NavigationDestination(
            icon: const Icon(Icons.qr_code_scanner_outlined),
            selectedIcon: const Icon(Icons.qr_code_scanner_rounded),
            label: strings.tabScan,
          ),
          NavigationDestination(
            icon: const Icon(Icons.menu_book_outlined),
            selectedIcon: const Icon(Icons.menu_book_rounded),
            label: strings.tabBooks,
          ),
          NavigationDestination(
            icon: const Icon(Icons.groups_outlined),
            selectedIcon: const Icon(Icons.groups_rounded),
            label: strings.tabStudents,
          ),
          NavigationDestination(
            icon: const Icon(Icons.more_horiz_rounded),
            selectedIcon: const Icon(Icons.more_horiz_rounded),
            label: strings.tabMore,
          ),
        ],
      ),
    );
  }
}

class _SyncStatusBadge extends StatelessWidget {
  const _SyncStatusBadge({required this.snapshot, required this.strings});

  final SyncStatusSnapshot snapshot;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final (icon, label, color) = switch (snapshot.connection) {
      ConnectionSyncState.online => (
          Icons.cloud_done_rounded,
          strings.syncOnline,
          Colors.green.shade700,
        ),
      ConnectionSyncState.syncing => (
          Icons.sync_rounded,
          strings.syncSyncing,
          Colors.blue.shade700,
        ),
      ConnectionSyncState.offline => (
          Icons.cloud_off_rounded,
          strings.syncOffline,
          Colors.orange.shade800,
        ),
    };

    final displayLabel = snapshot.pendingCount > 0
        ? '$label · ${strings.pendingCount(snapshot.pendingCount)}'
        : label;

    return Chip(
      visualDensity: VisualDensity.compact,
      avatar: Icon(icon, size: 16, color: color),
      label: Text(
        displayLabel,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
      ),
      side: BorderSide(color: color.withValues(alpha: 0.4)),
      backgroundColor: color.withValues(alpha: 0.08),
    );
  }
}

class _HomeTab extends ConsumerWidget {
  const _HomeTab({required this.strings});
  final AppStrings strings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshotAsync = ref.watch(homeSnapshotProvider);
    final snapshot = snapshotAsync.value ?? const HomeDashboardSnapshot();
    final isEmpty = snapshot.booksOnShelf == 0 &&
        snapshot.activeLoans == 0 &&
        snapshot.studentsCount == 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          strings.todaySummary,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                icon: Icons.shelves,
                label: strings.booksOnShelf,
                value: '${snapshot.booksOnShelf}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricTile(
                icon: Icons.assignment_returned_outlined,
                label: strings.activeLoans,
                value: '${snapshot.activeLoans}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricTile(
                icon: Icons.groups_outlined,
                label: strings.studentsCount,
                value: '${snapshot.studentsCount}',
              ),
            ),
          ],
        ),
        if (isEmpty && ref.watch(isarProvider) != null) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () async {
              final loaded = await loadSampleDataIntoIsar(ref);
              if (loaded && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(strings.sampleDataLoaded)),
                );
              }
            },
            icon: const Icon(Icons.dataset_outlined),
            label: Text(strings.loadSampleData),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          strings.overdueList,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 8),
        if (snapshot.overdueLoans.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline_rounded, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      isEmpty ? strings.noDataYet : strings.noOverdueBooks,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ...snapshot.overdueLoans.map(
            (item) => _OverdueLoanCard(item: item, strings: strings),
          ),
      ],
    );
  }
}

class _OverdueLoanCard extends ConsumerWidget {
  const _OverdueLoanCard({required this.item, required this.strings});
  final OverdueLoanItem item;
  final AppStrings strings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLostPrompt = item.daysOverdue >= 30;
    final isAdmin = ref.watch(activeUserRoleProvider) != AppRole.teacher;
    final badgeColor =
        isLostPrompt ? Colors.red.shade700 : Colors.orange.shade800;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.bookTitle,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    strings.daysOverdue(item.daysOverdue),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: badgeColor,
                    ),
                  ),
                  side: BorderSide(color: badgeColor.withValues(alpha: 0.4)),
                  backgroundColor: badgeColor.withValues(alpha: 0.08),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${item.studentName} · ${item.classLabel}'),
                Text(
                  item.copyCode,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                if (!item.studentActive)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      strings.inactiveBadge,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade800,
                      ),
                    ),
                  ),
              ],
            ),
            if (isLostPrompt && isAdmin) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        await ref
                            .read(lendingRepositoryProvider)
                            ?.rejectLostPrompt(item.loanId);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(strings.keptOnOverdueList)),
                          );
                        }
                      },
                      child: Text(strings.keepOverdue),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () async {
                        final wish = await ref
                            .read(lendingRepositoryProvider)
                            ?.confirmLostLoan(item.loanId);
                        if (wish != null) {
                          ref.read(dataRevisionProvider.notifier).bump();
                        }
                        if (context.mounted && wish != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(strings.markedLostAddedWish),
                            ),
                          );
                        }
                      },
                      child: Text(strings.confirmLost),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary, size: 26),
            const SizedBox(height: 6),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _MoreTab extends ConsumerWidget {
  const _MoreTab({
    required this.strings,
    required this.currentLanguage,
  });

  final AppStrings strings;
  final AppLanguage currentLanguage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nextLang =
        currentLanguage == AppLanguage.ta ? AppLanguage.en : AppLanguage.ta;
    final nextLabel = nextLang == AppLanguage.ta ? 'தமிழ்' : 'English';
    final hasIsar = ref.watch(isarProvider) != null;
    final activeUser = ref.watch(activeUserProfileProvider);

    return ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.switch_account_rounded),
          title: Text(strings.switchUserLock),
          subtitle: Text('${activeUser.fullName} · ${activeUser.role.wireValue}'),
          minTileHeight: 60,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const PinLockScreen()),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.translate_rounded),
          title: Text(strings.switchLanguage),
          subtitle: Text(nextLabel),
          minTileHeight: 60,
          onTap: () =>
              ref.read(appLanguageProvider.notifier).setLanguage(nextLang),
        ),
        if (hasIsar)
          ListTile(
            leading: const Icon(Icons.dataset_outlined),
            title: Text(strings.loadSampleData),
            minTileHeight: 60,
            onTap: () async {
              final loaded = await loadSampleDataIntoIsar(ref);
              if (loaded && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(strings.sampleDataLoaded)),
                );
              }
            },
          ),
        ListTile(
          leading: const Icon(Icons.favorite_border_rounded),
          title: Text(strings.wishList),
          minTileHeight: 60,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const WishListScreen()),
          ),
        ),
        if (ref.watch(activeUserRoleProvider) != AppRole.teacher)
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: Text(strings.schoolSettings),
            minTileHeight: 60,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SchoolSettingsScreen()),
            ),
          ),
        ListTile(
          leading: const Icon(Icons.manage_accounts_outlined),
          title: Text(strings.users),
          minTileHeight: 60,
          onTap: () {},
        ),
        ListTile(
          leading: const Icon(Icons.bar_chart_rounded),
          title: Text(strings.reports),
          minTileHeight: 60,
          onTap: () {},
        ),
        ListTile(
          leading: const Icon(Icons.download_rounded),
          title: Text(strings.exportData),
          minTileHeight: 60,
          onTap: () {},
        ),
      ],
    );
  }
}
