import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/l10n/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'data/local/isar_service.dart';
import 'data/local/language_preference.dart';
import 'presentation/app_shell.dart';
import 'presentation/providers/app_providers.dart';
import 'presentation/providers/database_providers.dart';
import 'presentation/screens/language_picker_screen.dart';
import 'presentation/screens/pin_lock_screen.dart';
import 'presentation/screens/school_picker_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final isarService = await IsarService.open();
  final savedLanguage = await const LanguagePreference().load();
  runApp(
    ProviderScope(
      overrides: [
        isarProvider.overrideWithValue(isarService.isar),
        savedLanguageProvider.overrideWithValue(savedLanguage),
      ],
      child: const LibraryApp(),
    ),
  );
}

class LibraryApp extends ConsumerWidget {
  const LibraryApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(appLanguageProvider);
    final pickerDone = ref.watch(languagePickerDoneProvider);
    final unlocked = ref.watch(sessionUnlockedProvider);
    final schoolPicked = ref.watch(schoolPickedProvider);
    final strings = AppStrings.of(language);

    return MaterialApp(
      title: strings.appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: Locale(language.wireValue),
      supportedLocales: const [Locale('ta'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: !pickerDone
          ? const LanguagePickerScreen()
          : !unlocked
              ? const PinLockScreen()
              : schoolPicked
                  ? const AppShell()
                  : const SchoolPickerScreen(),
    );
  }
}
