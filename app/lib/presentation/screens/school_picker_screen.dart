import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../providers/app_providers.dart';
import '../providers/database_providers.dart';

/// Asks which school to work in after the PIN. `main.dart` shows it only to
/// users assigned to 2+ schools.
class SchoolPickerScreen extends ConsumerWidget {
  const SchoolPickerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(ref.watch(appLanguageProvider));
    final schoolIds = ref.watch(activeUserProfileProvider).schoolIds;
    final schoolsAsync = ref.watch(userSchoolsProvider);
    final schoolById = {
      for (final s in schoolsAsync.value ?? const []) s.remoteId: s,
    };

    return Scaffold(
      appBar: AppBar(title: Text(strings.chooseSchool)),
      body: schoolsAsync.isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final (i, id) in schoolIds.indexed)
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      minTileHeight: 68,
                      leading: const Icon(Icons.school_rounded, size: 36),
                      title: Text(
                        schoolById[id]?.name ?? strings.schoolNumber(i + 1),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        schoolById.containsKey(id)
                            ? schoolById[id]?.district ?? ''
                            : strings.schoolNotDownloaded,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () {
                        ref
                            .read(activeSchoolIdProvider.notifier)
                            .setSchoolId(id);
                        ref.read(schoolPickedProvider.notifier).markPicked();
                      },
                    ),
                  ),
              ],
            ),
    );
  }
}
