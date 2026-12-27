import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/security/field_crypto_service.dart';
import '../../data/local/local_queries.dart';
import '../../data/local/students_csv_parser.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';

/// Students list with search, class filter, manual Add/Edit modal (NO child photos — N7),
/// and offline CSV bulk import matching `docs/templates/students_import_template.csv` (`F11`).
class StudentsScreen extends ConsumerStatefulWidget {
  const StudentsScreen({super.key});

  @override
  ConsumerState<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends ConsumerState<StudentsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  String? _selectedClassFilter;

  static const String _sampleCsv =
      'class_name,section,roll_number,first_name,gender,parent_phone,is_active\n'
      '3,A,1,Kavya,girl,+919876543210,true\n'
      '3,A,2,Karthik,boy,9876543211,true\n'
      '4,A,1,Anitha,girl,+919876543212,true';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openStudentForm({StudentWithClass? existing}) async {
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    final repo = ref.read(studentRepositoryProvider);
    if (repo == null) return;

    final activeUser = ref.read(activeUserProfileProvider);
    final crypto = ref.read(fieldCryptoServiceProvider);
    final decryptedPhone = existing == null
        ? ''
        : (await crypto.decryptIfAuthorized(
              classId: existing.student.classId,
              storedValue: existing.student.parentPhoneEnc,
              role: activeUser.role,
              assignedClassIds: activeUser.assignedClassIds.toSet(),
            ) ??
            '');
    if (!mounted) return;

    final formKey = GlobalKey<FormState>();
    final nameCtrl =
        TextEditingController(text: existing?.student.firstName ?? '');
    final classCtrl = TextEditingController(text: existing?.className ?? '3');
    final sectionCtrl = TextEditingController(text: existing?.section ?? 'A');
    final rollCtrl =
        TextEditingController(text: existing?.student.rollNumber ?? '');
    final phoneCtrl = TextEditingController(text: decryptedPhone);
    var gender = existing?.student.gender ?? 'girl';
    var isActive = existing?.student.isActive ?? true;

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
                    existing == null ? strings.addStudent : strings.editStudent,
                    style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    strings.privacyNoPhotoNote,
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                          color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: strings.firstName,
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
                          controller: classCtrl,
                          decoration: InputDecoration(
                            labelText: strings.classNameLabel,
                            border: const OutlineInputBorder(),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? strings.requiredField
                              : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: sectionCtrl,
                          decoration: InputDecoration(
                            labelText: strings.sectionLabel,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: rollCtrl,
                          decoration: InputDecoration(
                            labelText: strings.rollNumberLabel,
                            border: const OutlineInputBorder(),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? strings.requiredField
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: gender,
                    decoration: InputDecoration(
                      labelText: strings.genderLabel,
                      border: const OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'girl', child: Text('Girl')),
                      DropdownMenuItem(value: 'boy', child: Text('Boy')),
                      DropdownMenuItem(value: 'other', child: Text('Other')),
                    ],
                    onChanged: (v) => setSheetState(() => gender = v ?? 'girl'),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: strings.parentPhoneLabel,
                      hintText: '+919876543210',
                      border: const OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        StudentsCsvParser.normalizeIndianPhone(v ?? '') == null
                            ? 'Invalid +91 / 10-digit mobile'
                            : null,
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.activeStudentLabel),
                    value: isActive,
                    onChanged: (v) => setSheetState(() => isActive = v),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () async {
                      if (!formKey.currentState!.validate()) return;
                      await repo.upsertStudent(
                        existingRemoteId: existing?.student.remoteId,
                        schoolId: ref.read(activeSchoolIdProvider),
                        className: classCtrl.text,
                        section: sectionCtrl.text,
                        firstName: nameCtrl.text,
                        rollNumber: rollCtrl.text,
                        gender: gender,
                        parentPhone: phoneCtrl.text,
                        isActive: isActive,
                      );
                      ref.read(dataRevisionProvider.notifier).bump();
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(strings.studentSaved)),
                        );
                      }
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

  Future<void> _openCsvImportSheet() async {
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    final repo = ref.read(studentRepositoryProvider);
    if (repo == null) return;

    final csvCtrl = TextEditingController();
    List<String> errors = const [];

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
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.importCsv,
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 6),
                Text(strings.csvHint, style: Theme.of(ctx).textTheme.bodySmall),
                const SizedBox(height: 10),
                TextField(
                  controller: csvCtrl,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: _sampleCsv,
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => csvCtrl.text = _sampleCsv,
                  icon: const Icon(Icons.description_outlined),
                  label: Text(strings.loadSampleCsv),
                ),
                if (errors.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      errors.join('\n'),
                      style: TextStyle(color: Colors.red.shade800, fontSize: 12),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () async {
                    final parsed = StudentsCsvParser.parse(csvCtrl.text);
                    if (parsed.rows.isEmpty || parsed.errors.isNotEmpty) {
                      setSheetState(() => errors = parsed.errors);
                      if (parsed.rows.isEmpty) return;
                    }
                    final count = await repo.importParsedRows(
                      schoolId: ref.read(activeSchoolIdProvider),
                      rows: parsed.rows,
                    );
                    ref.read(dataRevisionProvider.notifier).bump();
                    if (ctx.mounted && parsed.errors.isEmpty) {
                      Navigator.pop(ctx);
                    }
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(strings.importedCount(count))),
                      );
                    }
                  },
                  icon: const Icon(Icons.upload_file_rounded),
                  label: Text(strings.importCsv),
                ),
              ],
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
    final items = ref.watch(studentsListProvider).value ?? const [];

    final classTags = <String>{
      for (final item in items) '${item.className}${item.section}',
    }.toList()
      ..sort();

    final q = _query.trim().toLowerCase();
    final filtered = items.where((item) {
      final clsTag = '${item.className}${item.section}';
      if (_selectedClassFilter != null && clsTag != _selectedClassFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return item.student.firstName.toLowerCase().contains(q) ||
          item.student.rollNumber.toLowerCase().contains(q) ||
          clsTag.toLowerCase().contains(q);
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
                      hintText: strings.firstName,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                if (isAdmin) ...[
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    onPressed: hasIsar ? _openCsvImportSheet : null,
                    tooltip: strings.importCsv,
                    icon: const Icon(Icons.upload_file_rounded),
                  ),
                ],
              ],
            ),
          ),
          if (classTags.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(strings.classList),
                      selected: _selectedClassFilter == null,
                      onSelected: (_) =>
                          setState(() => _selectedClassFilter = null),
                    ),
                  ),
                  ...classTags.map(
                    (tag) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(tag),
                        selected: _selectedClassFilter == tag,
                        onSelected: (sel) => setState(
                          () => _selectedClassFilter = sel ? tag : null,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: filtered.isEmpty
                ? Center(child: Text(strings.noDataYet))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 88),
                    itemCount: filtered.length,
                    itemBuilder: (context, idx) {
                      final item = filtered[idx];
                      final s = item.student;
                      final activeUser = ref.watch(activeUserProfileProvider);
                      final allowedPhone = FieldCryptoService.canViewParentPhone(
                        role: activeUser.role,
                        assignedClassIds: activeUser.assignedClassIds.toSet(),
                        classId: s.classId,
                      );
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          minTileHeight: 64,
                          // Strict privacy (N7): NO child photos.
                          leading: Icon(
                            s.isActive
                                ? Icons.person_outline_rounded
                                : Icons.person_off_outlined,
                            color: s.isActive
                                ? Theme.of(context).colorScheme.primary
                                : Colors.grey,
                          ),
                          title: Text(
                            s.firstName,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            allowedPhone
                                ? '${strings.classLabel(item.className, item.section)} · ${strings.rollPrefix} ${s.rollNumber}'
                                : '${strings.classLabel(item.className, item.section)} · ${strings.rollPrefix} ${s.rollNumber} · 🔒',
                          ),
                          trailing: s.isActive
                              ? null
                              : Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    strings.inactiveBadge,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                          onTap: isAdmin && hasIsar
                              ? () => _openStudentForm(existing: item)
                              : null,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: isAdmin && hasIsar
          ? FloatingActionButton.extended(
              heroTag: 'add_student',
              onPressed: () => _openStudentForm(),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: Text(strings.addStudent),
            )
          : null,
    );
  }
}
