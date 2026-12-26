import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/constants/enums.dart';
import '../../core/constants/qr_format.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/pdf/qr_label_pdf.dart';
import '../../data/local/collections.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';
import 'book_form_screen.dart';

/// Shows book metadata, physical copies with QR preview, add-copy action,
/// A4 QR PDF export (`F2`), and admin edit/soft-delete (`F1`, `N9`).
class BookDetailScreen extends ConsumerStatefulWidget {
  const BookDetailScreen({super.key, required this.book});

  final BookEntity book;

  @override
  ConsumerState<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends ConsumerState<BookDetailScreen> {
  List<BookCopyEntity> _copies = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadCopies();
  }

  Future<void> _loadCopies() async {
    final repo = ref.read(catalogRepositoryProvider);
    if (repo == null) {
      setState(() => _loading = false);
      return;
    }
    final items = await repo.getCopiesForBook(widget.book.remoteId);
    if (mounted) {
      setState(() {
        _copies = items;
        _loading = false;
      });
    }
  }

  Future<void> _addCopy() async {
    final repo = ref.read(catalogRepositoryProvider);
    if (repo == null) return;
    await repo.addCopyForBook(
      book: widget.book,
      shelf: _copies.isEmpty ? null : _copies.first.shelf,
    );
    ref.read(dataRevisionProvider.notifier).bump();
    await _loadCopies();
  }

  Future<void> _printQrSheet() async {
    final labels = _copies
        .map(
          (c) => QrStickerData(
            copyCode: c.copyCode,
            bookTitle: widget.book.title,
            shelf: c.shelf,
          ),
        )
        .toList();
    await Printing.layoutPdf(
      onLayout: (_) => QrLabelPdfBuilder.buildA4Sheet(labels),
      name: '${widget.book.title}_qr_labels.pdf',
    );
  }

  Future<void> _confirmDelete() async {
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(strings.deleteLabel),
        content: Text(strings.deleteBookConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(strings.deleteLabel),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final repo = ref.read(catalogRepositoryProvider);
    if (repo == null) return;
    await repo.softDeleteBook(widget.book);
    ref.read(dataRevisionProvider.notifier).bump();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(ref.watch(appLanguageProvider));
    final role = ref.watch(activeUserRoleProvider);
    final isAdmin = role != AppRole.teacher;
    final b = widget.book;

    return Scaffold(
      appBar: AppBar(
        title: Text(b.title),
        actions: [
          if (isAdmin) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: strings.editBook,
              onPressed: () async {
                final updated = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => BookFormScreen(existingBook: b),
                  ),
                );
                if (updated == true && mounted) setState(() {});
              },
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: strings.deleteLabel,
              onPressed: _confirmDelete,
            ),
          ],
        ],
      ),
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
                    b.title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  if (b.author != null) ...[
                    const SizedBox(height: 4),
                    Text(b.author!),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Chip(label: Text(b.language.toUpperCase())),
                      if (b.readingLevel != null)
                        Chip(label: Text(b.readingLevel!)),
                      if (b.category != null) Chip(label: Text(b.category!)),
                      if (b.isbn != null) Chip(label: Text('ISBN ${b.isbn}')),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _copies.isEmpty ? null : _printQrSheet,
                  icon: const Icon(Icons.print_rounded),
                  label: Text(strings.printQrLabels),
                ),
              ),
              if (isAdmin) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _addCopy,
                    icon: const Icon(Icons.add_rounded),
                    label: Text(strings.addCopy),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 20),
          Text(
            '${strings.copiesListTitle} (${_copies.length})',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else
            ..._copies.map(
              (copy) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  minTileHeight: 72,
                  leading: QrImageView(
                    data: QrFormat.encodeQrPayload(copy.copyCode),
                    size: 52,
                    padding: EdgeInsets.zero,
                  ),
                  title: Text(
                    copy.copyCode,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      if (copy.shelf != null) '${strings.shelfLabel}: ${copy.shelf}',
                      '${strings.conditionLabel}: ${copy.condition}',
                      '${strings.statusLabel}: ${copy.status}',
                    ].join(' · '),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
