import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/l10n/app_strings.dart';
import '../../data/local/collections.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';

/// Wish List management screen (`F10`):
/// add, edit, prioritize, filter by status, mark `pledged` / `received`, and soft-delete.
class WishListScreen extends ConsumerStatefulWidget {
  const WishListScreen({super.key});

  @override
  ConsumerState<WishListScreen> createState() => _WishListScreenState();
}

class _WishListScreenState extends ConsumerState<WishListScreen> {
  String? _statusFilter; // null = All

  Future<void> _openForm({WishListItemEntity? existing}) async {
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    final repo = ref.read(wishListRepositoryProvider);
    if (repo == null) return;

    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final authorCtrl = TextEditingController(text: existing?.author ?? '');
    final qtyCtrl = TextEditingController(text: '${existing?.qtyNeeded ?? 1}');
    final reasonCtrl = TextEditingController(text: existing?.reason ?? '');
    var priority = existing?.priority ?? 'medium';
    var status = existing?.status ?? 'open';
    var language = existing?.language ?? 'ta';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    existing == null ? strings.addWishItem : strings.editWishItem,
                    style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: strings.bookTitle,
                      border: const OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? strings.requiredField : null,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: authorCtrl,
                          decoration: InputDecoration(
                            labelText: strings.author,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 96,
                        child: TextFormField(
                          controller: qtyCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: strings.qtyNeededLabel,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: priority,
                          decoration: InputDecoration(
                            labelText: strings.priorityLabel,
                            border: const OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'high', child: Text('HIGH')),
                            DropdownMenuItem(value: 'medium', child: Text('MEDIUM')),
                            DropdownMenuItem(value: 'low', child: Text('LOW')),
                          ],
                          onChanged: (v) =>
                              setSheetState(() => priority = v ?? 'medium'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: status,
                          decoration: InputDecoration(
                            labelText: strings.statusLabel,
                            border: const OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'open', child: Text('OPEN')),
                            DropdownMenuItem(value: 'pledged', child: Text('PLEDGED')),
                            DropdownMenuItem(value: 'received', child: Text('RECEIVED')),
                          ],
                          onChanged: (v) =>
                              setSheetState(() => status = v ?? 'open'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: language,
                    decoration: InputDecoration(
                      labelText: strings.languageLabel,
                      border: const OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'ta', child: Text('தமிழ் (Tamil)')),
                      DropdownMenuItem(value: 'en', child: Text('English')),
                    ],
                    onChanged: (v) => setSheetState(() => language = v ?? 'ta'),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: reasonCtrl,
                    decoration: InputDecoration(
                      labelText: strings.reasonLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () async {
                      if (!formKey.currentState!.validate()) return;
                      await repo.upsertItem(
                        existingRemoteId: existing?.remoteId,
                        schoolId: ref.read(activeSchoolIdProvider),
                        title: titleCtrl.text,
                        author: authorCtrl.text,
                        language: language,
                        priority: priority,
                        status: status,
                        qtyNeeded: int.tryParse(qtyCtrl.text.trim()) ?? 1,
                        reason: reasonCtrl.text,
                      );
                      ref.read(dataRevisionProvider.notifier).bump();
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.save_rounded),
                    label: Text(strings.save),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(ref.watch(appLanguageProvider));
    final isAdmin = ref.watch(activeUserRoleProvider) != AppRole.teacher;
    final hasIsar = ref.watch(isarProvider) != null;
    final all = ref.watch(wishListItemsProvider).value ?? const [];

    final filtered = _statusFilter == null
        ? all
        : all.where((w) => w.status == _statusFilter).toList();

    return Scaffold(
      appBar: AppBar(title: Text(strings.wishList)),
      body: Column(
        children: [
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _filterChip(strings.filterAll, null),
                _filterChip('OPEN', 'open'),
                _filterChip('PLEDGED', 'pledged'),
                _filterChip('RECEIVED', 'received'),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(child: Text(strings.noDataYet))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
                    itemCount: filtered.length,
                    itemBuilder: (context, idx) {
                      final w = filtered[idx];
                      final color = switch (w.priority) {
                        'high' => Colors.red.shade700,
                        'medium' => Colors.orange.shade800,
                        _ => Colors.blueGrey,
                      };
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      w.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(
                                      '${w.priority.toUpperCase()} · ${w.status.toUpperCase()}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: color,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (w.reason != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  w.reason!,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                children: [
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text('Qty: ${w.qtyNeeded}'),
                                  ),
                                  if (isAdmin && hasIsar && w.status == 'open')
                                    ActionChip(
                                      label: Text(strings.markPledged),
                                      onPressed: () async {
                                        await ref
                                            .read(wishListRepositoryProvider)
                                            ?.updateStatus(w, 'pledged');
                                        ref
                                            .read(dataRevisionProvider.notifier)
                                            .bump();
                                      },
                                    ),
                                  if (isAdmin &&
                                      hasIsar &&
                                      w.status != 'received')
                                    ActionChip(
                                      label: Text(strings.markReceived),
                                      onPressed: () async {
                                        await ref
                                            .read(wishListRepositoryProvider)
                                            ?.updateStatus(w, 'received');
                                        ref
                                            .read(dataRevisionProvider.notifier)
                                            .bump();
                                      },
                                    ),
                                  if (isAdmin && hasIsar)
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined),
                                      onPressed: () => _openForm(existing: w),
                                    ),
                                ],
                              ),
                            ],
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
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add_rounded),
              label: Text(strings.addWishItem),
            )
          : null,
    );
  }

  Widget _filterChip(String label, String? status) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: FilterChip(
          label: Text(label),
          selected: _statusFilter == status,
          onSelected: (_) => setState(() => _statusFilter = status),
        ),
      );
}
