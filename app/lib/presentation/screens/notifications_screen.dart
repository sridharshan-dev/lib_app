import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/l10n/app_strings.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';

/// Displays double-issue `conflict_flagged` loans (`Q3` — pure `client_timestamp`)
/// and admin resolution controls.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(ref.watch(appLanguageProvider));
    final isAdmin = ref.watch(activeUserRoleProvider) != AppRole.teacher;
    final conflicts = ref.watch(conflictLoansProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(title: Text(strings.notificationsTitle)),
      body: conflicts.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.notifications_none_rounded,
                      size: 64,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(strings.noNotifications),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  strings.conflictsSection,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 8),
                ...conflicts.map(
                  (loan) => Card(
                    color: Colors.red.shade50,
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Copy ID: ${loan.copyId}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Flagged timestamp: ${loan.issuedAtClient.toIso8601String()}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (loan.conflictWithLoanId != null)
                            Text(
                              'Earlier loan: ${loan.conflictWithLoanId}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          if (isAdmin && loan.conflictWithLoanId != null) ...[
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              onPressed: () async {
                                await ref
                                    .read(lendingRepositoryProvider)
                                    ?.resolveConflictLoan(
                                      winningLoanId: loan.conflictWithLoanId!,
                                      losingLoanId: loan.remoteId,
                                      resolutionNote:
                                          'Kept earlier client_timestamp loan',
                                    );
                                ref.read(dataRevisionProvider.notifier).bump();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(strings.conflictResolved),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.check_rounded),
                              label: Text(strings.keepEarlierLoan),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
