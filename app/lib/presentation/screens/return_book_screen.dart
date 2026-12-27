import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/l10n/app_strings.dart';
import '../../data/local/lending_repository.dart';
import '../../data/local/local_queries.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';

/// Book return, condition tracking & 3-face review screen (`F6, F9, F14`).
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
  EmojiRating? _rating;
  final _commentCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _notesCtrl.dispose();
    _commentCtrl.dispose();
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
        rating: _rating,
        teacherComment: _commentCtrl.text,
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
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('${strings.duePrefix}: ${detail.loan.dueDate}'),
                      if (overdueDays > 0)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(strings.daysOverdue(overdueDays)),
                        ),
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
          const SizedBox(height: 20),
          Text(
            strings.reviewTitle,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final rating in EmojiRating.values)
                Expanded(
                  child: _RatingFace(
                    rating: rating,
                    label: strings.ratingLabel(rating),
                    selected: _rating == rating,
                    // Tapping the chosen face again clears it.
                    onTap: () => setState(
                      () => _rating = _rating == rating ? null : rating,
                    ),
                  ),
                ),
            ],
          ),
          if (_rating != null) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _commentCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: strings.teacherCommentHint,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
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

class _RatingFace extends StatelessWidget {
  const _RatingFace({
    required this.rating,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final EmojiRating rating;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final face = switch (rating) {
      EmojiRating.loved => '😍',
      EmojiRating.okay => '🙂',
      EmojiRating.notForMe => '😕',
    };
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? colors.primaryContainer : null,
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: 2,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              ExcludeSemantics(
                child: Text(face, style: const TextStyle(fontSize: 36)),
              ),
              const SizedBox(height: 4),
              Text(label, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
