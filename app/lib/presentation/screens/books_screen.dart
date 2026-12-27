import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../core/constants/enums.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/pdf/qr_label_pdf.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';
import 'book_detail_screen.dart';
import 'book_form_screen.dart';

/// Books catalogue tab with search, bulk A4 QR sticker PDF export (`F2`),
/// and admin add-book FAB (`F1`).
class BooksScreen extends ConsumerStatefulWidget {
  const BooksScreen({super.key});

  @override
  ConsumerState<BooksScreen> createState() => _BooksScreenState();
}

class _BooksScreenState extends ConsumerState<BooksScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _exportAllQrLabels() async {
    final repo = ref.read(catalogRepositoryProvider);
    final booksAsync = ref.read(booksListProvider);
    if (repo == null) return;

    final copies = await repo.getAllActiveCopies(
      ref.read(activeSchoolIdProvider),
    );
    final titleById = {
      for (final item in (booksAsync.value ?? const []))
        item.book.remoteId: item.book.title,
    };

    final labels = copies
        .map(
          (c) => QrStickerData(
            copyCode: c.copyCode,
            bookTitle: titleById[c.bookId] ?? 'Library Book',
            shelf: c.shelf,
          ),
        )
        .toList();

    await Printing.layoutPdf(
      onLayout: (_) => QrLabelPdfBuilder.buildA4Sheet(labels),
      name: 'tend_and_mend_qr_labels.pdf',
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(ref.watch(appLanguageProvider));
    final role = ref.watch(activeUserRoleProvider);
    final isAdmin = role != AppRole.teacher;
    final hasIsar = ref.watch(isarProvider) != null;
    final items = ref.watch(booksListProvider).value ?? const [];

    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? items
        : items.where((item) {
            return item.book.title.toLowerCase().contains(q) ||
                (item.book.author?.toLowerCase().contains(q) ?? false) ||
                (item.sampleCopyCode?.toLowerCase().contains(q) ?? false);
          }).toList();

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: strings.searchHint,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  onPressed: hasIsar && items.isNotEmpty
                      ? _exportAllQrLabels
                      : null,
                  tooltip: strings.printQrLabels,
                  icon: const Icon(Icons.print_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      items.isEmpty ? strings.noDataYet : strings.noSearchResults,
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 88),
                    itemCount: filtered.length,
                    itemBuilder: (context, idx) {
                      final item = filtered[idx];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          minTileHeight: 68,
                          leading: Icon(
                            Icons.menu_book_rounded,
                            color: Theme.of(context).colorScheme.primary,
                            size: 32,
                          ),
                          title: Text(
                            item.book.title,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            [
                              if (item.book.author != null) item.book.author!,
                              strings.copiesCount(
                                item.onShelfCount,
                                item.totalCount,
                              ),
                            ].join(' · '),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  BookDetailScreen(book: item.book),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: isAdmin && hasIsar
          ? FloatingActionButton.extended(
              heroTag: 'add_book',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const BookFormScreen()),
              ),
              icon: const Icon(Icons.add_rounded),
              label: Text(strings.addBook),
            )
          : null,
    );
  }
}
