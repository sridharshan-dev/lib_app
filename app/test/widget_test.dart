import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_app/main.dart';

void main() {
  testWidgets('Language picker transitions to 5-tab shell and switches locale',
      (tester) async {
    await tester.pumpWidget(const ProviderScope(child: LibraryApp()));
    await tester.pumpAndSettle();

    // Starts in Tamil on the first-launch language picker.
    expect(find.text('மொழியைத் தேர்ந்தெடுக்கவும்'), findsOneWidget);

    // Switch to English and continue.
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Choose Language'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Verify all 5 bottom navigation tabs appear.
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Scan'), findsOneWidget);
    expect(find.text('Books'), findsOneWidget);
    expect(find.text('Students'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);

    // Switch back to Tamil from More -> Switch Language.
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch Language'));
    await tester.pumpAndSettle();
    expect(find.text('முகப்பு'), findsOneWidget);
  });
}
