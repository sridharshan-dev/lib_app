import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/l10n/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'presentation/app_shell.dart';
import 'presentation/providers/app_providers.dart';
import 'presentation/screens/language_picker_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: LibraryApp()));
}

class LibraryApp extends ConsumerWidget {
  const LibraryApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(appLanguageProvider);
    final pickerDone = ref.watch(languagePickerDoneProvider);
    final strings = AppStrings.of(language);

    return MaterialApp(
      title: strings.appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: Locale(language.wireValue),
      supportedLocales: const [Locale('ta'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: pickerDone ? const AppShell() : const LanguagePickerScreen(),
    );
  }
}
