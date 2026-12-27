import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/constants/qr_format.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/scan_debouncer.dart';
import '../../data/local/lending_repository.dart';
import '../../data/local/local_queries.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';

/// Sequential Class Lending Mode (`F5`) optimized to finish a class of 30
/// inside one library period (`N3`): scanning a book's QR sticker issues it to
/// the current student and moves on. Copy IDs can also be typed.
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
  bool _issuing = false;
  final _debouncer = ScanDebouncer();
  MobileScannerController? _scanner;

  /// Kept in a field because the scanner holds on to its first callback.
  List<StudentWithClass> _roster = const [];

  @override
  void dispose() {
    _scanner?.dispose();
    _copyCtrl.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    final code = _debouncer.firstNew(
      capture.barcodes
          .map((b) => QrFormat.parseAppQr(b.rawValue ?? ''))
          .nonNulls,
      DateTime.now(),
    );
    if (code != null) _issueForCurrent(_roster, scanned: code);
  }

  Future<void> _issueForCurrent(
    List<StudentWithClass> roster, {
    String? scanned,
  }) async {
    if (_issuing) return;
    _issuing = true;
    try {
      await _issue(roster, scanned ?? _copyCtrl.text.trim());
    } finally {
      _issuing = false;
    }
  }

  Future<void> _issue(List<StudentWithClass> roster, String raw) async {
    final index = _index;
    if (index >= roster.length) return;
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    final catalog = ref.read(catalogRepositoryProvider);
    final lending = ref.read(lendingRepositoryProvider);
    if (catalog == null || lending == null) return;

    if (raw.isEmpty) return;

    final code = QrFormat.parseAppQr(raw) ?? QrFormat.normalizeSearchInput(raw);
    final lookup = await catalog.findCopyByCode(
      code,
      schoolId: ref.read(activeSchoolIdProvider),
    );
    if (!mounted) return;
    if (lookup == null) {
      setState(() {
        _feedback = '${strings.uncataloguedTitle}: $code';
        _isError = true;
      });
      return;
    }

    final current = roster[index];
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
          _index = index + 1;
          _feedback = '${lookup.copy.copyCode} → ${current.student.firstName}';
          _isError = false;
        });
        if (result.ticket != null) {
          _showUndoBanner(result.ticket!, index);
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

  /// Undo goes back to the student at [issuedIndex], even if others were
  /// skipped since.
  void _showUndoBanner(UndoTicket ticket, int issuedIndex) {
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
                  _index = issuedIndex;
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

    _roster = roster;

    return Scaffold(
      appBar: AppBar(title: Text(strings.classLendingMode)),
      // Pinned here so they stay visible and the Undo message sits above them.
      bottomNavigationBar: _index >= roster.length
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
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
              ),
            ),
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
                : ListView(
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
                      const SizedBox(height: 12),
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
                      if (ref.watch(isarProvider) != null) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 220,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                MobileScanner(
                                  controller: _scanner ??=
                                      MobileScannerController(
                                    formats: const [BarcodeFormat.qrCode],
                                  ),
                                  onDetect: _onDetect,
                                ),
                                Align(
                                  alignment: Alignment.bottomRight,
                                  child: IconButton.filledTonal(
                                    onPressed: () => _scanner?.toggleTorch(),
                                    tooltip: strings.toggleTorch,
                                    icon: const Icon(Icons.flash_on_rounded),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextField(
                        controller: _copyCtrl,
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
                    ],
                  ),
      ),
    );
  }
}
