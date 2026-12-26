import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../data/local/collections.dart';
import '../../data/local/lending_repository.dart';
import '../../data/local/local_queries.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';

/// Single-book Issue flow (`F4`):
///   Pick class → Pick active student (inactive hidden per `F11`) →
///   Check borrowing limit (stop & display held books if exceeded) →
///   Save loan & return [UndoTicket] for 5-second persisted Undo (`F6`).
class IssueBookScreen extends ConsumerStatefulWidget {
  const IssueBookScreen({
    super.key,
    required this.copy,
    this.book,
  });

  final BookCopyEntity copy;
  final BookEntity? book;

  @override
  ConsumerState<IssueBookScreen> createState() => _IssueBookScreenState();
}

class _IssueBookScreenState extends ConsumerState<IssueBookScreen> {
  String? _selectedClassTag;
  StudentWithClass? _selectedStudent;
  List<HeldBookInfo> _heldBooks = const [];
  bool _limitBlocked = false;
  bool _submitting = false;

  Future<void> _onStudentTap(StudentWithClass item) async {
    final lendingRepo = ref.read(lendingRepositoryProvider);
    final settingsRepo = ref.read(settingsRepositoryProvider);
    final schoolId = ref.read(activeSchoolIdProvider);

    setState(() {
      _selectedStudent = item;
      _heldBooks = const [];
      _limitBlocked = false;
    });

    if (lendingRepo == null || settingsRepo == null) return;
    final held = await lendingRepo.getHeldBooksForStudent(item.student.remoteId);
    final settings = await settingsRepo.getOrCreateSettings(schoolId);

    if (!mounted) return;
    setState(() {
      _heldBooks = held;
      _limitBlocked = held.length >= settings.borrowingLimit;
    });
  }

  Future<void> _confirmIssue() async {
    if (_selectedStudent == null || _limitBlocked || _submitting) return;
    final repo = ref.read(lendingRepositoryProvider);
    if (repo == null) return;

    setState(() => _submitting = true);
    try {
      final result = await repo.issueCopy(
        schoolId: ref.read(activeSchoolIdProvider),
        copy: widget.copy,
        student: _selectedStudent!.student,
      );
      if (!mounted) return;

      if (result.status == IssueStatus.limitExceeded) {
        setState(() {
          _heldBooks = result.heldBooks;
          _limitBlocked = true;
        });
        return;
      }

      if (result.status == IssueStatus.issued && result.ticket != null) {
        ref.read(dataRevisionProvider.notifier).bump();
        Navigator.of(context).pop(result.ticket);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(ref.watch(appLanguageProvider));
    final allStudents = ref.watch(studentsListProvider).value ?? const [];
    // Strict F11 edge case: hide inactive students from the Issue picker.
    final activeStudents =
        allStudents.where((s) => s.student.isActive).toList();

    final classTags = <String>{
      for (final s in activeStudents) '${s.className}${s.section}',
    }.toList()
      ..sort();

    final filteredStudents = _selectedClassTag == null
        ? activeStudents
        : activeStudents
            .where((s) => '${s.className}${s.section}' == _selectedClassTag)
            .toList();

    return Scaffold(
      appBar: AppBar(title: Text(strings.issueBook)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.qr_code_2_rounded, size: 32),
                title: Text(
                  widget.book?.title ?? widget.copy.copyCode,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(widget.copy.copyCode),
              ),
            ),
          ),
          if (classTags.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(strings.classList),
                      selected: _selectedClassTag == null,
                      onSelected: (_) =>
                          setState(() => _selectedClassTag = null),
                    ),
                  ),
                  ...classTags.map(
                    (tag) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(tag),
                        selected: _selectedClassTag == tag,
                        onSelected: (sel) => setState(
                          () => _selectedClassTag = sel ? tag : null,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_limitBlocked && _heldBooks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Card(
                color: Colors.red.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.limitBlockedTitle,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Colors.red.shade900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(strings.limitBlockedBody),
                      const SizedBox(height: 6),
                      ..._heldBooks.map(
                        (h) => Text(
                          '• ${h.bookTitle} (${h.copyCode}) — ${strings.duePrefix}: ${h.dueDate}',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Expanded(
            child: filteredStudents.isEmpty
                ? Center(child: Text(strings.noDataYet))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: filteredStudents.length,
                    itemBuilder: (context, idx) {
                      final item = filteredStudents[idx];
                      final selected = _selectedStudent?.student.remoteId ==
                          item.student.remoteId;
                      return Card(
                        color: selected
                            ? Theme.of(context)
                                .colorScheme
                                .primaryContainer
                                .withValues(alpha: 0.5)
                            : null,
                        child: ListTile(
                          minTileHeight: 60,
                          leading: Icon(
                            selected
                                ? Icons.check_circle_rounded
                                : Icons.person_outline_rounded,
                            color: selected
                                ? Theme.of(context).colorScheme.primary
                                : null,
                          ),
                          title: Text(
                            item.student.firstName,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${strings.classLabel(item.className, item.section)} · ${strings.rollPrefix} ${item.student.rollNumber}',
                          ),
                          onTap: () => _onStudentTap(item),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: (_selectedStudent != null && !_limitBlocked && !_submitting)
                    ? _confirmIssue
                    : null,
                icon: const Icon(Icons.check_rounded),
                label: Text(strings.confirmIssue),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
