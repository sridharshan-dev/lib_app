import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/qr_format.dart';
import '../../core/l10n/app_strings.dart';
import '../../data/local/lending_repository.dart';
import '../../data/local/local_queries.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';

/// Sequential Class Lending Mode (`F5`) optimized to finish a class of 30
/// inside one library period (`N3`), with **Skip**, **Finish**, and 5s Undo.
class ClassLendingScreen extends ConsumerStatefulWidget {
  const ClassLendingScreen({super.key});

  @override
  ConsumerState<ClassLendingScreen> createState() => _ClassLendingScreenState();
}

class _ClassLendingScreenState extends ConsumerState<ClassLendingScreen> {
  String? _selectedClassTag;
  int _index = 0;
  int _issuedCount = 0;
  final _copyCtrl = TextEditingController();
  String? _feedback;
  bool _isError = false;

  @override
  void dispose() {
    _copyCtrl.dispose();
    super.dispose();
  }

  Future<void> _issueForCurrent(List<StudentWithClass> roster) async {
    if (_index >= roster.length) return;
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    final catalog = ref.read(catalogRepositoryProvider);
    final lending = ref.read(lendingRepositoryProvider);
    if (catalog == null || lending == null) return;

    final raw = _copyCtrl.text.trim();
    if (raw.isEmpty) return;

    final code = QrFormat.parseAppQr(raw) ?? QrFormat.normalizeSearchInput(raw);
    final lookup = await catalog.findCopyByCode(code);
    if (lookup == null) {
      setState(() {
        _feedback = '${strings.uncataloguedTitle}: $code';
        _isError = true;
      });
      return;
    }

    final current = roster[_index];
    final result = await lending.issueCopy(
      schoolId: ref.read(activeSchoolIdProvider),
      copy: lookup.copy,
      student: current.student,
    );
    if (!mounted) return;

    switch (result.status) {
      case IssueStatus.issued:
        ref.read(dataRevisionProvider.notifier).bump();
        _copyCtrl.clear();
        setState(() {
          _issuedCount++;
          _index++;
          _feedback = '${lookup.copy.copyCode} → ${current.student.firstName}';
          _isError = false;
        });
        if (result.ticket != null) {
          _showUndoBanner(result.ticket!);
        }
      case IssueStatus.limitExceeded:
        setState(() {
          _feedback =
              '${strings.limitBlockedTitle}: ${result.heldBooks.map((h) => h.copyCode).join(', ')}';
          _isError = true;
        });
      case IssueStatus.studentInactive:
      case IssueStatus.copyUnavailable:
        setState(() {
          _feedback = strings.copyNotOnShelf;
          _isError = true;
        });
    }
  }

  void _showUndoBanner(UndoTicket ticket) {
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 5),
          content: Text('${strings.issuedSuccess}: ${ticket.label}'),
          action: SnackBarAction(
            label: strings.undoAction,
            onPressed: () async {
              final repo = ref.read(lendingRepositoryProvider);
              if (repo == null) return;
              final ok = await repo.undo(ticket);
              if (!mounted) return;
              if (ok) {
                ref.read(dataRevisionProvider.notifier).bump();
                setState(() {
                  if (_index > 0) _index--;
                  if (_issuedCount > 0) _issuedCount--;
                  _feedback = strings.actionUndone;
                  _isError = false;
                });
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(strings.undoExpired)),
                );
              }
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(ref.watch(appLanguageProvider));
    final allStudents = ref.watch(studentsListProvider).value ?? const [];
    final activeStudents =
        allStudents.where((s) => s.student.isActive).toList();
    final classTags = <String>{
      for (final s in activeStudents) '${s.className}${s.section}',
    }.toList()
      ..sort();

    final roster = _selectedClassTag == null
        ? const <StudentWithClass>[]
        : activeStudents
            .where((s) => '${s.className}${s.section}' == _selectedClassTag)
            .toList();

    return Scaffold(
      appBar: AppBar(title: Text(strings.classLendingMode)),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: _selectedClassTag == null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.selectClass,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 12),
                  if (classTags.isEmpty)
                    Text(strings.noDataYet)
                  else
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: classTags
                          .map(
                            (tag) => ActionChip(
                              avatar: const Icon(Icons.groups_rounded),
                              label: Text(tag),
                              onPressed: () => setState(() {
                                _selectedClassTag = tag;
                                _index = 0;
                                _issuedCount = 0;
                                _feedback = null;
                              }),
                            ),
                          )
                          .toList(),
                    ),
                ],
              )
            : _index >= roster.length
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 72,
                          color: Colors.green.shade700,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          strings.sessionComplete,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text('$_issuedCount / ${roster.length}'),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(strings.finishSession),
                        ),
                      ],
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$_selectedClassTag · ${_index + 1} / ${roster.length}',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: roster.isEmpty ? 0 : _index / roster.length,
                      ),
                      const SizedBox(height: 20),
                      Card(
                        child: ListTile(
                          minTileHeight: 76,
                          leading: const Icon(Icons.person_rounded, size: 36),
                          title: Text(
                            roster[_index].student.firstName,
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${strings.rollPrefix} ${roster[_index].student.rollNumber}',
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _copyCtrl,
                        autofocus: true,
                        decoration: InputDecoration(
                          labelText: strings.enterCopyId,
                          hintText: 'TM-TM01-000002',
                          prefixIcon: const Icon(Icons.qr_code_2_rounded),
                          border: const OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => _issueForCurrent(roster),
                      ),
                      if (_feedback != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _feedback!,
                          style: TextStyle(
                            color: _isError
                                ? Colors.red.shade700
                                : Colors.green.shade700,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => _issueForCurrent(roster),
                        icon: const Icon(Icons.arrow_forward_rounded),
                        label: Text(strings.scanNextCopy),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => setState(() {
                                _index++;
                                _feedback = null;
                              }),
                              child: Text(strings.skipStudent),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.of(context).pop(),
                              child: Text(strings.finishSession),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
      ),
    );
  }
}
