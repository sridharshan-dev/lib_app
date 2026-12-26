import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/l10n/app_strings.dart';
import '../../data/local/lending_repository.dart';
import '../../data/local/local_queries.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';

/// Book return & condition tracking screen (`F6, F9`).
/// Marking condition as `damaged` automatically creates a Wish List item.
class ReturnBookScreen extends ConsumerStatefulWidget {
  const ReturnBookScreen({super.key, required this.activeLoan});

  final ActiveLoanDetail activeLoan;

  @override
  ConsumerState<ReturnBookScreen> createState() => _ReturnBookScreenState();
}

class _ReturnBookScreenState extends ConsumerState<ReturnBookScreen> {
  String _condition = BookCondition.good.wireValue;
  final _notesCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmReturn() async {
    if (_submitting) return;
    final repo = ref.read(lendingRepositoryProvider);
    if (repo == null) return;

    setState(() => _submitting = true);
    try {
      final ticket = await repo.returnCopy(
        activeLoan: widget.activeLoan,
        conditionOnReturn: _condition,
        notes: _notesCtrl.text,
      );
      ref.read(dataRevisionProvider.notifier).bump();
      if (mounted) Navigator.of(context).pop(ticket);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(ref.watch(appLanguageProvider));
    final detail = widget.activeLoan;
    final overdueDays = computeDaysOverdueIst(detail.loan.dueDate);

    return Scaffold(
      appBar: AppBar(title: Text(strings.returnBook)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    detail.book?.title ?? detail.copy.copyCode,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(detail.copy.copyCode),
                  const SizedBox(height: 8),
                  Text(
                    '${detail.student?.firstName ?? '—'} · ${detail.classLabel}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text('${strings.duePrefix}: ${detail.loan.dueDate}'),
                      if (overdueDays > 0) ...[
                        const SizedBox(width: 8),
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(strings.daysOverdue(overdueDays)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            strings.conditionLabel,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: BookCondition.values.map((cond) {
              final selected = _condition == cond.wireValue;
              return ChoiceChip(
                label: Text(cond.wireValue.toUpperCase()),
                selected: selected,
                onSelected: (_) => setState(() => _condition = cond.wireValue),
              );
            }).toList(),
          ),
          if (_condition == BookCondition.damaged.wireValue) ...[
            const SizedBox(height: 10),
            Card(
              color: Colors.orange.shade50,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        color: Colors.orange.shade800),
                    const SizedBox(width: 10),
                    Expanded(child: Text(strings.damagedWishNote)),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _notesCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: strings.returnNotesHint,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _submitting ? null : _confirmReturn,
            icon: const Icon(Icons.assignment_return_rounded),
            label: Text(strings.confirmReturn),
          ),
        ],
      ),
    );
  }
}
