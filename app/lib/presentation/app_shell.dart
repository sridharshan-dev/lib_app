import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants/enums.dart';
import '../core/l10n/app_strings.dart';
import 'providers/app_providers.dart';

/// Persistent 5-tab navigation shell (`Home`, `Scan` center, `Books`, `Students`, `More`)
/// with visible offline/pending sync status badge in the app bar (N1, N5).
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabIndex = ref.watch(currentTabProvider);
    final language = ref.watch(appLanguageProvider);
    final syncSnapshot = ref.watch(syncStatusProvider);
    final strings = AppStrings.of(language);

    final pages = [
      _HomePlaceholder(strings: strings),
      _ScanPlaceholder(strings: strings),
      _SectionPlaceholder(
        icon: Icons.library_books_rounded,
        title: strings.tabBooks,
        subtitle: strings.wishList,
        emptyText: strings.noDataYet,
      ),
      _SectionPlaceholder(
        icon: Icons.groups_rounded,
        title: strings.tabStudents,
        subtitle: strings.classList,
        emptyText: strings.noDataYet,
      ),
      _MorePlaceholder(strings: strings, currentLanguage: language),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.appTitle),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _SyncStatusBadge(snapshot: syncSnapshot, strings: strings),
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

class _HomePlaceholder extends StatelessWidget {
  const _HomePlaceholder({required this.strings});
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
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
                value: '0',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MetricTile(
                icon: Icons.assignment_returned_outlined,
                label: strings.activeLoans,
                value: '0',
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          strings.overdueList,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                const Icon(Icons.check_circle_outline_rounded, size: 28),
                const SizedBox(width: 12),
                Expanded(child: Text(strings.noDataYet)),
              ],
            ),
          ),
        ),
      ],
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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary, size: 28),
            const SizedBox(height: 8),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 4),
            Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}

class _ScanPlaceholder extends StatelessWidget {
  const _ScanPlaceholder({required this.strings});
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.qr_code_scanner_rounded,
            size: 96,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            strings.scanPrompt,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () {},
            icon: const Icon(Icons.search_rounded),
            label: Text(strings.manualSearch),
          ),
        ],
      ),
    );
  }
}

class _SectionPlaceholder extends StatelessWidget {
  const _SectionPlaceholder({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.emptyText,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 12),
            Text(emptyText),
          ],
        ),
      ),
    );
  }
}

class _MorePlaceholder extends ConsumerWidget {
  const _MorePlaceholder({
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

    return ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.translate_rounded),
          title: Text(strings.switchLanguage),
          subtitle: Text(nextLabel),
          minTileHeight: 60,
          onTap: () =>
              ref.read(appLanguageProvider.notifier).setLanguage(nextLang),
        ),
        ListTile(
          leading: const Icon(Icons.settings_outlined),
          title: Text(strings.schoolSettings),
          minTileHeight: 60,
          onTap: () {},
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
