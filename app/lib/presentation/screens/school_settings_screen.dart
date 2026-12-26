import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../data/local/collections.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';

/// School Settings screen (`F12`):
/// - Loan period, borrowing limit, editable 1/7/30-day cadence
/// - Saturday skip switch (Sundays always skipped by 8:00 AM server job)
/// - Holiday calendar list (add / soft-delete)
/// - Editable Tamil & English SMS templates with live >70-char Unicode warning
class SchoolSettingsScreen extends ConsumerStatefulWidget {
  const SchoolSettingsScreen({super.key});

  @override
  ConsumerState<SchoolSettingsScreen> createState() =>
      _SchoolSettingsScreenState();
}

class _SchoolSettingsScreenState extends ConsumerState<SchoolSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _loanDaysCtrl = TextEditingController(text: '7');
  final _limitCtrl = TextEditingController(text: '2');
  final _day1Ctrl = TextEditingController(text: '1');
  final _day2Ctrl = TextEditingController(text: '7');
  final _lostCtrl = TextEditingController(text: '30');
  final _day1TaCtrl = TextEditingController();
  final _day7TaCtrl = TextEditingController();

  bool _skipSaturdays = false;
  List<SchoolHolidayEntity> _holidays = const [];
  SchoolSettingsEntity? _settings;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _loanDaysCtrl.dispose();
    _limitCtrl.dispose();
    _day1Ctrl.dispose();
    _day2Ctrl.dispose();
    _lostCtrl.dispose();
    _day1TaCtrl.dispose();
    _day7TaCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = ref.read(settingsRepositoryProvider);
    final schoolId = ref.read(activeSchoolIdProvider);
    if (repo == null) {
      setState(() => _loading = false);
      return;
    }

    final settings = await repo.getOrCreateSettings(schoolId);
    final holidays = await repo.listHolidays(schoolId);
    final templates = await repo.listTemplates(schoolId);

    String findTpl(String type) {
      for (final t in templates) {
        if (t.reminderType == type && t.language == 'ta') return t.bodyTemplate;
      }
      return type == 'overdue_day_1'
          ? '{{student_name}}: "{{book_title}}" ({{due_date}}) நூலை திருப்பவும்.'
          : '7 நாள் தாமதம் - {{student_name}}: "{{book_title}}" திருப்பவும்.';
    }

    if (!mounted) return;
    setState(() {
      _settings = settings;
      _loanDaysCtrl.text = '${settings.loanPeriodDays}';
      _limitCtrl.text = '${settings.borrowingLimit}';
      _day1Ctrl.text = '${settings.reminderDay1}';
      _day2Ctrl.text = '${settings.reminderDay2}';
      _lostCtrl.text = '${settings.lostPromptDays}';
      _skipSaturdays = settings.skipSaturdays;
      _holidays = holidays;
      _day1TaCtrl.text = findTpl('overdue_day_1');
      _day7TaCtrl.text = findTpl('overdue_day_7');
      _loading = false;
    });
  }

  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) return;
    final repo = ref.read(settingsRepositoryProvider);
    final schoolId = ref.read(activeSchoolIdProvider);
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    if (repo == null) return;

    final d1 = int.parse(_day1Ctrl.text.trim());
    final d2 = int.parse(_day2Ctrl.text.trim());
    final lost = int.parse(_lostCtrl.text.trim());
    if (!(d1 >= 1 && d2 > d1 && lost > d2)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.invalidCadenceError)),
      );
      return;
    }

    final s = (_settings ?? (SchoolSettingsEntity()..schoolId = schoolId))
      ..loanPeriodDays = int.parse(_loanDaysCtrl.text.trim())
      ..borrowingLimit = int.parse(_limitCtrl.text.trim())
      ..reminderDay1 = d1
      ..reminderDay2 = d2
      ..lostPromptDays = lost
      ..skipSaturdays = _skipSaturdays;

    await repo.saveSettings(s);
    await repo.saveTemplate(
      schoolId: schoolId,
      reminderType: 'overdue_day_1',
      language: 'ta',
      bodyTemplate: _day1TaCtrl.text,
    );
    await repo.saveTemplate(
      schoolId: schoolId,
      reminderType: 'overdue_day_7',
      language: 'ta',
      bodyTemplate: _day7TaCtrl.text,
    );
    ref.read(dataRevisionProvider.notifier).bump();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.settingsSaved)),
      );
    }
  }

  Future<void> _addHolidayDialog() async {
    final strings = AppStrings.of(ref.read(appLanguageProvider));
    final repo = ref.read(settingsRepositoryProvider);
    if (repo == null) return;

    final dateCtrl = TextEditingController(text: '2027-01-14');
    final labelCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(strings.addHoliday),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: dateCtrl,
              decoration: const InputDecoration(
                labelText: 'YYYY-MM-DD',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: labelCtrl,
              decoration: InputDecoration(
                labelText: strings.holidayLabel,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () async {
              final d = dateCtrl.text.trim();
              final l = labelCtrl.text.trim();
              if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d) || l.isEmpty) {
                return;
              }
              await repo.addHoliday(
                schoolId: ref.read(activeSchoolIdProvider),
                holidayDateIso: d,
                label: l,
              );
              ref.read(dataRevisionProvider.notifier).bump();
              if (ctx.mounted) Navigator.pop(ctx);
              await _load();
            },
            child: Text(strings.save),
          ),
        ],
      ),
    );
  }

  Widget _templateEditor(
    String label,
    TextEditingController ctrl,
    AppStrings strings,
  ) {
    final len = ctrl.text.length;
    final overLimit = len > 70;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: ctrl,
          maxLines: 2,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            helperText: overLimit
                ? '$len / 70 — ${strings.tamilLimitWarning}'
                : '$len / 70 chars',
            helperStyle: TextStyle(
              color: overLimit ? Colors.red.shade700 : Colors.green.shade700,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(ref.watch(appLanguageProvider));

    return Scaffold(
      appBar: AppBar(title: Text(strings.schoolSettings)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _loanDaysCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: strings.loanPeriodDays,
                            border: const OutlineInputBorder(),
                          ),
                          validator: (v) {
                            final n = int.tryParse(v ?? '');
                            return (n == null || n < 1 || n > 60)
                                ? '1–60'
                                : null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _limitCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: strings.borrowingLimit,
                            border: const OutlineInputBorder(),
                          ),
                          validator: (v) {
                            final n = int.tryParse(v ?? '');
                            return (n == null || n < 1 || n > 10)
                                ? '1–10'
                                : null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _day1Ctrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: strings.reminderDay1,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: _day2Ctrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: strings.reminderDay2,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: _lostCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: strings.lostPromptDays,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.skipSaturdays),
                    value: _skipSaturdays,
                    onChanged: (v) => setState(() => _skipSaturdays = v),
                  ),
                  const Divider(height: 24),
                  Text(
                    strings.reminderTemplatesTitle,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 10),
                  _templateEditor('Day 1 SMS (ta)', _day1TaCtrl, strings),
                  const SizedBox(height: 12),
                  _templateEditor('Day 7 SMS (ta)', _day7TaCtrl, strings),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _saveSettings,
                    icon: const Icon(Icons.save_rounded),
                    label: Text(strings.save),
                  ),
                  const Divider(height: 32),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        strings.holidaysTitle,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      TextButton.icon(
                        onPressed: _addHolidayDialog,
                        icon: const Icon(Icons.add_rounded),
                        label: Text(strings.addHoliday),
                      ),
                    ],
                  ),
                  ..._holidays.map(
                    (h) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_busy_outlined),
                      title: Text(h.label),
                      subtitle: Text(h.holidayDate),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () async {
                          final repo = ref.read(settingsRepositoryProvider);
                          if (repo == null) return;
                          await repo.softDeleteHoliday(h);
                          ref.read(dataRevisionProvider.notifier).bump();
                          await _load();
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
