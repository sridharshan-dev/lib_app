import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/isbn.dart';
import '../../core/l10n/app_strings.dart';
import '../../data/local/collections.dart';
import '../../data/remote/isbn_lookup_service.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';
import 'isbn_scanner_screen.dart';

/// Add / Edit book form (`F1`). Supports pre-filling a scanned uncatalogued
/// copy code when triggered by an Admin from the QR Scanner (`F3`), and
/// pre-filling details online from an ISBN (`F13`).
class BookFormScreen extends ConsumerStatefulWidget {
  const BookFormScreen({
    super.key,
    this.existingBook,
    this.initialCopyCode,
    this.initialIsbn,
  });

  final BookEntity? existingBook;
  final String? initialCopyCode;

  /// Scanned ISBN; its details are looked up as soon as the form opens.
  final String? initialIsbn;

  @override
  ConsumerState<BookFormScreen> createState() => _BookFormScreenState();
}

class _BookFormScreenState extends ConsumerState<BookFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _authorCtrl;
  late final TextEditingController _levelCtrl;
  late final TextEditingController _categoryCtrl;
  late final TextEditingController _isbnCtrl;
  late final TextEditingController _shelfCtrl;
  late final TextEditingController _copiesCtrl;
  String _language = 'ta';
  bool _languageChosen = false;
  bool _saving = false;
  bool _lookingUp = false;
  String? _isbnMessage;

  /// Text put in by the last lookup, so a new ISBN can replace it.
  final _autoFilled = <TextEditingController, String>{};

  bool get _isEdit => widget.existingBook != null;

  @override
  void initState() {
    super.initState();
    final b = widget.existingBook;
    _titleCtrl = TextEditingController(text: b?.title ?? '');
    _authorCtrl = TextEditingController(text: b?.author ?? '');
    _levelCtrl = TextEditingController(text: b?.readingLevel ?? '');
    _categoryCtrl = TextEditingController(text: b?.category ?? '');
    _isbnCtrl = TextEditingController(text: b?.isbn ?? widget.initialIsbn ?? '');
    _shelfCtrl = TextEditingController();
    _copiesCtrl = TextEditingController(text: '1');
    _language = b?.language ?? 'ta';
    _languageChosen = _isEdit;
    if (widget.initialIsbn != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookupIsbn());
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _authorCtrl.dispose();
    _levelCtrl.dispose();
    _categoryCtrl.dispose();
    _isbnCtrl.dispose();
    _shelfCtrl.dispose();
    _copiesCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanIsbn() async {
    final isbn = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const IsbnScannerScreen()),
    );
    if (isbn == null || !mounted) return;
    _isbnCtrl.text = isbn;
    await _lookupIsbn();
  }

  /// Fills only fields that are empty or still hold the previous lookup's text,
  /// so typed text is never lost.
  Future<void> _lookupIsbn() async {
    if (_lookingUp || !mounted) return;
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    final isbn = Isbn.normalize(_isbnCtrl.text);
    if (isbn == null) {
      setState(() => _isbnMessage = strings.isbnInvalid);
      return;
    }

    _clearAutoFilled();
    setState(() {
      _lookingUp = true;
      _isbnMessage = strings.isbnLookingUp;
    });
    String? message;
    try {
      final existing =
          await ref.read(catalogRepositoryProvider)?.findBookByIsbn(
                schoolId: ref.read(activeSchoolIdProvider),
                isbn: isbn,
              );
      if (!mounted) return;
      if (existing != null &&
          existing.remoteId != widget.existingBook?.remoteId) {
        message = strings.isbnAlreadyInCatalogue(existing.title);
        return;
      }

      final result = await ref.read(isbnLookupServiceProvider).lookup(isbn);
      // Drop the reply if the ISBN was edited while waiting for it.
      if (!mounted || Isbn.normalize(_isbnCtrl.text) != isbn) return;
      message = switch (result.status) {
        IsbnLookupStatus.found => strings.isbnFound,
        IsbnLookupStatus.notFound => strings.isbnNotFound,
        IsbnLookupStatus.unavailable => strings.isbnUnavailable,
      };
      final details = result.details;
      if (details != null) {
        _fillIfEmpty(_titleCtrl, details.title);
        _fillIfEmpty(_authorCtrl, details.author);
        _fillIfEmpty(_categoryCtrl, details.category);
        if (!_languageChosen) _language = details.language ?? _language;
      }
    } finally {
      if (mounted) {
        setState(() {
          _lookingUp = false;
          _isbnMessage = message;
        });
      }
    }
  }

  void _fillIfEmpty(TextEditingController ctrl, String? value) {
    if (value == null || ctrl.text.trim().isNotEmpty) return;
    ctrl.text = value;
    _autoFilled[ctrl] = value;
  }

  void _clearAutoFilled() {
    for (final MapEntry(key: ctrl, value: text) in _autoFilled.entries) {
      if (ctrl.text == text) ctrl.clear();
    }
    _autoFilled.clear();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final repo = ref.read(catalogRepositoryProvider);
    if (repo == null) return;

    final isbn = Isbn.normalize(_isbnCtrl.text) ?? _isbnCtrl.text.trim();
    setState(() => _saving = true);
    try {
      if (_isEdit) {
        final b = widget.existingBook!
          ..title = _titleCtrl.text.trim()
          ..author = _authorCtrl.text.trim().isEmpty
              ? null
              : _authorCtrl.text.trim()
          ..language = _language
          ..readingLevel = _levelCtrl.text.trim().isEmpty
              ? null
              : _levelCtrl.text.trim()
          ..category = _categoryCtrl.text.trim().isEmpty
              ? null
              : _categoryCtrl.text.trim()
          ..isbn = isbn.isEmpty ? null : isbn;
        await repo.updateBook(b);
      } else {
        final copies = int.tryParse(_copiesCtrl.text.trim()) ?? 1;
        await repo.addBookWithCopies(
          schoolId: ref.read(activeSchoolIdProvider),
          title: _titleCtrl.text,
          author: _authorCtrl.text,
          language: _language,
          readingLevel: _levelCtrl.text,
          category: _categoryCtrl.text,
          isbn: isbn,
          shelf: _shelfCtrl.text,
          initialCopies: copies,
          initialCopyCode: widget.initialCopyCode,
        );
      }

      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;
      final strings = AppStrings.of(ref.read(appLanguageProvider));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.bookSaved)),
      );
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(ref.watch(appLanguageProvider));

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? strings.editBook : strings.addBook),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.initialCopyCode != null) ...[
              Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(Icons.qr_code_2_rounded),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.initialCopyCode!,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _isbnCtrl,
              // ISBN-10 can end in X, which a number pad cannot type.
              keyboardType: TextInputType.visiblePassword,
              decoration: InputDecoration(
                labelText: strings.isbnLabel,
                helperText: _isbnMessage,
                helperMaxLines: 3,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  onPressed: _lookingUp ? null : _scanIsbn,
                  tooltip: strings.scanIsbn,
                  icon: const Icon(Icons.barcode_reader),
                ),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _lookingUp ? null : _lookupIsbn,
              icon: _lookingUp
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.travel_explore_rounded),
              label: Text(strings.fetchBookDetails),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: strings.bookTitle,
                border: const OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? strings.requiredField : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _authorCtrl,
              decoration: InputDecoration(
                labelText: strings.author,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              // Rebuilds with the looked-up language; initialValue is read once.
              key: ValueKey(_language),
              initialValue: _language,
              decoration: InputDecoration(
                labelText: strings.languageLabel,
                border: const OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'ta', child: Text('தமிழ் (Tamil)')),
                DropdownMenuItem(value: 'en', child: Text('English')),
              ],
              onChanged: (v) => setState(() {
                _language = v ?? 'ta';
                _languageChosen = true;
              }),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _levelCtrl,
                    decoration: InputDecoration(
                      labelText: strings.readingLevel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _categoryCtrl,
                    decoration: InputDecoration(
                      labelText: strings.category,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            if (!_isEdit) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _shelfCtrl,
                      decoration: InputDecoration(
                        labelText: strings.shelfLabel,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _copiesCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: strings.numberOfCopies,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.save_rounded),
              label: Text(strings.save),
            ),
          ],
        ),
      ),
    );
  }
}
