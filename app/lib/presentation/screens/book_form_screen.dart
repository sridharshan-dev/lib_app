import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../data/local/collections.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';

/// Add / Edit book form (`F1`). Supports pre-filling a scanned uncatalogued
/// copy code when triggered by an Admin from the QR Scanner (`F3`).
class BookFormScreen extends ConsumerStatefulWidget {
  const BookFormScreen({
    super.key,
    this.existingBook,
    this.initialCopyCode,
  });

  final BookEntity? existingBook;
  final String? initialCopyCode;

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
  bool _saving = false;

  bool get _isEdit => widget.existingBook != null;

  @override
  void initState() {
    super.initState();
    final b = widget.existingBook;
    _titleCtrl = TextEditingController(text: b?.title ?? '');
    _authorCtrl = TextEditingController(text: b?.author ?? '');
    _levelCtrl = TextEditingController(text: b?.readingLevel ?? '');
    _categoryCtrl = TextEditingController(text: b?.category ?? '');
    _isbnCtrl = TextEditingController(text: b?.isbn ?? '');
    _shelfCtrl = TextEditingController();
    _copiesCtrl = TextEditingController(text: '1');
    _language = b?.language ?? 'ta';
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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final repo = ref.read(catalogRepositoryProvider);
    if (repo == null) return;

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
          ..isbn =
              _isbnCtrl.text.trim().isEmpty ? null : _isbnCtrl.text.trim();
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
          isbn: _isbnCtrl.text,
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
              initialValue: _language,
              decoration: InputDecoration(
                labelText: strings.languageLabel,
                border: const OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'ta', child: Text('தமிழ் (Tamil)')),
                DropdownMenuItem(value: 'en', child: Text('English')),
              ],
              onChanged: (v) => setState(() => _language = v ?? 'ta'),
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
            const SizedBox(height: 12),
            TextFormField(
              controller: _isbnCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: strings.isbnLabel,
                border: const OutlineInputBorder(),
              ),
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
