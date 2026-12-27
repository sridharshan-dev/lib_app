import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/constants/enums.dart';
import '../../core/constants/isbn.dart';
import '../../core/constants/qr_format.dart';
import '../../core/l10n/app_strings.dart';
import '../../data/local/catalog_repository.dart';
import '../../data/local/lending_repository.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';
import 'book_detail_screen.dart';
import 'book_form_screen.dart';
import 'class_lending_screen.dart';
import 'issue_book_screen.dart';
import 'return_book_screen.dart';

/// Live camera QR scanner tab (`F3`) using bundled ML Kit (`mobile_scanner`).
/// Camera activates only when [isActive] is true to preserve battery & RAM (`N2`).
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key, required this.isActive});

  final bool isActive;

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  MobileScannerController? _controller;
  bool _handlingScan = false;
  bool _paused = false;

  /// True while another screen is open on top. Some of them have their own
  /// scanner and only one can hold the camera, so this one leaves the tree.
  bool _screenOnTop = false;

  @override
  void didUpdateWidget(covariant ScanScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive && !_paused) {
      _controller?.start();
    } else if (!widget.isActive && oldWidget.isActive) {
      _controller?.stop();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  MobileScannerController _ensureController() {
    return _controller ??= MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
    );
  }

  Future<void> _onBarcodeDetected(BarcodeCapture capture) async {
    if (_handlingScan) return;
    // A back cover can show our QR sticker and the ISBN together: the sticker wins.
    final values = capture.barcodes.map((b) => b.rawValue).nonNulls;
    final raw = values.where((v) => QrFormat.parseAppQr(v) != null).firstOrNull ??
        values.firstOrNull;
    if (raw == null || raw.trim().isEmpty) return;

    setState(() => _handlingScan = true);
    try {
      await _processScannedCode(raw);
    } finally {
      if (mounted) setState(() => _handlingScan = false);
    }
  }

  /// Opens [screen] with this tab's camera released, and takes the camera back
  /// once that screen is gone.
  Future<T?> _open<T>(Widget screen) async {
    final route = MaterialPageRoute<T>(builder: (_) => screen);
    setState(() => _screenOnTop = true);
    final result = await Navigator.of(context).push(route);
    // `push` returns when the closing animation starts, but the screen keeps
    // its camera until it ends; starting ours before then fails.
    unawaited(
      route.completed.then((_) async {
        await WidgetsBinding.instance.endOfFrame;
        if (mounted) setState(() => _screenOnTop = false);
      }),
    );
    return result;
  }

  Future<void> _openBookForm({String? copyCode, String? isbn}) => _open<void>(
        BookFormScreen(initialCopyCode: copyCode, initialIsbn: isbn),
      );

  /// Opens the book if this ISBN is catalogued (works offline); otherwise
  /// admins get a pre-filled Add Book form and teachers are told to ask one.
  Future<void> _handleIsbn(String isbn) async {
    final existing = await ref.read(catalogRepositoryProvider)?.findBookByIsbn(
          schoolId: ref.read(activeSchoolIdProvider),
          isbn: isbn,
        );
    if (!mounted) return;
    if (existing != null) {
      await _open<void>(BookDetailScreen(book: existing));
    } else if (ref.read(activeUserRoleProvider) == AppRole.teacher) {
      await _showUncataloguedDialog(isbn);
    } else {
      await _openBookForm(isbn: isbn);
    }
  }

  Future<void> _processScannedCode(String raw) async {
    final parsedCopyCode = QrFormat.parseAppQr(raw);

    if (parsedCopyCode == null) {
      final isbn = Isbn.normalize(raw);
      if (isbn != null) {
        await _handleIsbn(isbn);
        return;
      }
      // Treat unknown QR as uncatalogued copy lookup attempt.
      await _showUncataloguedDialog(raw.trim());
      return;
    }

    final repo = ref.read(catalogRepositoryProvider);
    if (repo == null) return;
    final result = await repo.findCopyByCode(
      parsedCopyCode,
      schoolId: ref.read(activeSchoolIdProvider),
    );
    if (!mounted) return;

    if (result == null) {
      await _showUncataloguedDialog(parsedCopyCode);
    } else {
      await _showFoundCopySheet(result);
    }
  }

  Future<void> _showUncataloguedDialog(String scannedCode) async {
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    final isAdmin = ref.read(activeUserRoleProvider) != AppRole.teacher;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(strings.uncataloguedTitle),
        content: Text(
          '${isAdmin ? strings.uncataloguedAdminMsg : strings.uncataloguedVolunteerMsg}\n\n($scannedCode)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(strings.cancel),
          ),
          if (isAdmin)
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _openBookForm(
                  copyCode: QrFormat.parseAppQr('TM1:$scannedCode'),
                );
              },
              icon: const Icon(Icons.add_rounded),
              label: Text(strings.addThisBook),
            ),
        ],
      ),
    );
  }

  void _showUndoSnackBar(UndoTicket ticket) {
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    final message = ticket.isReturn
        ? '${strings.returnedSuccess}: ${ticket.label}'
        : '${strings.issuedSuccess}: ${ticket.label}';

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 5),
          content: Text(message),
          action: SnackBarAction(
            label: strings.undoAction,
            onPressed: () async {
              final repo = ref.read(lendingRepositoryProvider);
              if (repo == null) return;
              final ok = await repo.undo(ticket);
              if (!mounted) return;
              if (ok) {
                ref.read(dataRevisionProvider.notifier).bump();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(strings.actionUndone)),
                );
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

  Future<void> _showFoundCopySheet(CopyLookupResult result) async {
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    final copy = result.copy;
    final book = result.book;
    final canIssue = copy.status == 'on_shelf';
    final canReturn = copy.status == 'borrowed';

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              book?.title ?? copy.copyCode,
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Text(copy.copyCode),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                Chip(label: Text('${strings.statusLabel}: ${copy.status}')),
                Chip(
                  label: Text('${strings.conditionLabel}: ${copy.condition}'),
                ),
                if (copy.shelf != null)
                  Chip(label: Text('${strings.shelfLabel}: ${copy.shelf}')),
              ],
            ),
            const SizedBox(height: 16),
            if (canIssue) ...[
              FilledButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  final ticket = await _open<UndoTicket>(
                    IssueBookScreen(copy: copy, book: book),
                  );
                  if (ticket != null && mounted) _showUndoSnackBar(ticket);
                },
                icon: const Icon(Icons.output_rounded),
                label: Text(strings.issueBook),
              ),
              const SizedBox(height: 8),
            ],
            if (canReturn) ...[
              FilledButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  final lending = ref.read(lendingRepositoryProvider);
                  if (lending == null) return;
                  final activeLoan =
                      await lending.getActiveLoanForCopy(copy.remoteId);
                  if (activeLoan == null || !mounted) return;
                  final ticket = await _open<UndoTicket>(
                    ReturnBookScreen(activeLoan: activeLoan),
                  );
                  if (ticket != null && mounted) _showUndoSnackBar(ticket);
                },
                icon: const Icon(Icons.assignment_return_rounded),
                label: Text(strings.returnBook),
              ),
              const SizedBox(height: 8),
            ],
            if (book != null)
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _open<void>(BookDetailScreen(book: book));
                },
                icon: const Icon(Icons.menu_book_rounded),
                label: Text(strings.viewBook),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openManualSearch() async {
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    final repo = ref.read(catalogRepositoryProvider);
    final schoolId = ref.read(activeSchoolIdProvider);
    final initial = repo == null
        ? const <CopyLookupResult>[]
        : await repo.searchCopies('', schoolId: schoolId);
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        var results = initial;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.75,
            builder: (ctx, scrollCtrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    autofocus: true,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: strings.searchHint,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onChanged: (q) async {
                      if (repo == null) return;
                      final next = await repo.searchCopies(
                        q,
                        schoolId: schoolId,
                      );
                      setSheetState(() => results = next);
                    },
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: results.isEmpty
                      ? Center(child: Text(strings.noSearchResults))
                      : ListView.builder(
                          controller: scrollCtrl,
                          itemCount: results.length,
                          itemBuilder: (ctx, idx) {
                            final item = results[idx];
                            return ListTile(
                              leading: const Icon(Icons.qr_code_2_rounded),
                              title: Text(item.book?.title ?? item.copy.copyCode),
                              subtitle: Text(
                                '${item.copy.copyCode} · ${item.copy.status}',
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                _showFoundCopySheet(item);
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(ref.watch(appLanguageProvider));
    final hasIsar = ref.watch(isarProvider) != null;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: widget.isActive && hasIsar && !_paused && !_screenOnTop
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        MobileScanner(
                          controller: _ensureController(),
                          onDetect: _onBarcodeDetected,
                        ),
                        Center(
                          child: Container(
                            width: 220,
                            height: 220,
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.white, width: 3),
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Container(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.qr_code_scanner_rounded,
                              size: 88,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              strings.scanPrompt,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    setState(() => _paused = !_paused);
                    if (_paused) {
                      _controller?.stop();
                    } else {
                      _controller?.start();
                    }
                  },
                  icon: Icon(
                    _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                  ),
                  label: Text(
                    _paused ? strings.resumeCamera : strings.pauseCamera,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filledTonal(
                onPressed: widget.isActive && hasIsar && !_paused
                    ? () => _controller?.toggleTorch()
                    : null,
                tooltip: strings.toggleTorch,
                icon: const Icon(Icons.flash_on_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _openManualSearch,
            icon: const Icon(Icons.search_rounded),
            label: Text(strings.manualSearch),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _open<void>(const ClassLendingScreen()),
            icon: const Icon(Icons.groups_rounded),
            label: Text(strings.classLendingMode),
          ),
        ],
      ),
    );
  }
}
