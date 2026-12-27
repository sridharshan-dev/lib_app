import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_app/core/constants/enums.dart';
import 'package:lib_app/core/security/local_session_service.dart';
import 'package:lib_app/data/local/collections.dart';
import 'package:lib_app/data/local/local_queries.dart';
import 'package:lib_app/main.dart';
import 'package:lib_app/presentation/providers/app_providers.dart';
import 'package:lib_app/presentation/providers/database_providers.dart';

void main() {
  testWidgets('Language picker transitions to 5-tab shell and switches locale',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionUnlockedProvider.overrideWith(() => _Unlocked()),
          connectivityStateProvider.overrideWith(
            (ref) => Stream.value(ConnectionSyncState.offline),
          ),
        ],
        child: const LibraryApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Starts in Tamil on the first-launch language picker.
    expect(find.text('மொழியைத் தேர்ந்தெடுக்கவும்'), findsOneWidget);

    // Switch to English and continue.
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Choose Language'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Verify all 5 bottom navigation tabs appear (Students also appears in Home metric tile).
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Scan'), findsOneWidget);
    expect(find.text('Books'), findsOneWidget);
    expect(find.text('Students'), findsAtLeastNWidgets(1));
    expect(find.text('More'), findsOneWidget);

    // Switch back to Tamil from More -> Switch Language.
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch Language'));
    await tester.pumpAndSettle();
    expect(find.text('முகப்பு'), findsOneWidget);
  });

  testWidgets('Home tab displays live counts, overdue row, and inactive badge',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          languagePickerDoneProvider.overrideWith(() => _DoneLanguagePicker()),
          sessionUnlockedProvider.overrideWith(() => _Unlocked()),
          appLanguageProvider.overrideWith(() => _EnglishLanguage()),
          connectivityStateProvider.overrideWith(
            (ref) => Stream.value(ConnectionSyncState.online),
          ),
          pendingSyncCountProvider.overrideWith((ref) async => 3),
          homeSnapshotProvider.overrideWith(
            (ref) async => const HomeDashboardSnapshot(
              booksOnShelf: 1,
              activeLoans: 2,
              studentsCount: 3,
              overdueLoans: [
                OverdueLoanItem(
                  loanId: 'e1',
                  bookTitle: 'The Banyan Tree',
                  copyCode: 'TM-TM01-000003',
                  studentName: 'Surya',
                  classLabel: '5A',
                  studentActive: false,
                  dueDate: '2026-11-20',
                  daysOverdue: 33,
                ),
              ],
            ),
          ),
        ],
        child: const LibraryApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Online · 3 pending'), findsOneWidget);
    expect(find.text('The Banyan Tree'), findsOneWidget);
    expect(find.text('33d overdue'), findsOneWidget);
    expect(find.text('Inactive'), findsOneWidget);
    // 30+ day overdue card shows F9 Confirm Lost / Keep Overdue prompts for admins.
    expect(find.text('Confirm Lost'), findsOneWidget);
    expect(find.text('Keep Overdue'), findsOneWidget);
  });

  testWidgets('Books tab filters live titles and opens Scan manual fallback',
      (tester) async {
    final sampleBook = BookEntity()
      ..remoteId = 'b1'
      ..schoolId = 's1'
      ..title = 'The Banyan Tree'
      ..author = 'Arun Kumar'
      ..language = 'en';

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          languagePickerDoneProvider.overrideWith(() => _DoneLanguagePicker()),
          sessionUnlockedProvider.overrideWith(() => _Unlocked()),
          appLanguageProvider.overrideWith(() => _EnglishLanguage()),
          connectivityStateProvider.overrideWith(
            (ref) => Stream.value(ConnectionSyncState.offline),
          ),
          booksListProvider.overrideWith(
            (ref) async => [
              BookWithCopyStats(
                book: sampleBook,
                onShelfCount: 1,
                totalCount: 2,
                sampleCopyCode: 'TM-TM01-000003',
              ),
            ],
          ),
        ],
        child: const LibraryApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Open Books tab and confirm catalogue card renders.
    await tester.tap(find.text('Books'));
    await tester.pumpAndSettle();
    expect(find.text('The Banyan Tree'), findsOneWidget);
    expect(find.text('Arun Kumar · 1 / 2 on shelf'), findsOneWidget);

    // Open Scan tab and confirm Class Lending Mode & manual fallback exist.
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();
    expect(find.text('Class Lending Mode'), findsOneWidget);
    await tester.tap(find.text('Search by copy ID or title'));
    await tester.pumpAndSettle();
    expect(find.text('No matching books found'), findsOneWidget);
  });

  testWidgets('Students tab filters by class and opens School Settings',
      (tester) async {
    final s1 = StudentEntity()
      ..remoteId = 'st1'
      ..schoolId = 'sc1'
      ..classId = 'c3'
      ..firstName = 'Kavya'
      ..rollNumber = '1'
      ..gender = 'girl'
      ..isActive = true;
    final s2 = StudentEntity()
      ..remoteId = 'st2'
      ..schoolId = 'sc1'
      ..classId = 'c5'
      ..firstName = 'Surya'
      ..rollNumber = '1'
      ..gender = 'boy'
      ..isActive = false;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          languagePickerDoneProvider.overrideWith(() => _DoneLanguagePicker()),
          sessionUnlockedProvider.overrideWith(() => _Unlocked()),
          appLanguageProvider.overrideWith(() => _EnglishLanguage()),
          connectivityStateProvider.overrideWith(
            (ref) => Stream.value(ConnectionSyncState.offline),
          ),
          studentsListProvider.overrideWith(
            (ref) async => [
              StudentWithClass(student: s1, className: '3', section: 'A'),
              StudentWithClass(student: s2, className: '5', section: 'A'),
            ],
          ),
        ],
        child: const LibraryApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Students').last);
    await tester.pumpAndSettle();
    expect(find.text('Kavya'), findsOneWidget);
    expect(find.text('Surya'), findsOneWidget);

    await tester.tap(find.text('3A'));
    await tester.pumpAndSettle();
    expect(find.text('Kavya'), findsOneWidget);
    expect(find.text('Surya'), findsNothing);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('School Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Skip Saturdays for SMS'), findsOneWidget);
    expect(find.text('SMS Reminder Templates'), findsOneWidget);
  });

  testWidgets('More tab opens Switch User / Lock PIN screen', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          languagePickerDoneProvider.overrideWith(() => _DoneLanguagePicker()),
          sessionUnlockedProvider.overrideWith(() => _Unlocked()),
          appLanguageProvider.overrideWith(() => _EnglishLanguage()),
          connectivityStateProvider.overrideWith(
            (ref) => Stream.value(ConnectionSyncState.offline),
          ),
          localSessionServiceProvider.overrideWithValue(_FakeSessionService()),
        ],
        child: const LibraryApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Switch User / Lock PIN'), findsOneWidget);
    await tester.tap(find.text('Switch User / Lock PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Headmaster (Test)'), findsOneWidget);
    expect(find.text('Class 3 Teacher (Test)'), findsOneWidget);
  });
}

class _FakeSessionService extends LocalSessionService {
  @override
  Future<List<CachedUserProfile>> loadProfiles() async =>
      CachedUserProfile.seedProfiles();
}

class _Unlocked extends SessionUnlockedNotifier {
  @override
  bool build() => true;
}

class _DoneLanguagePicker extends LanguagePickerDoneNotifier {
  @override
  bool build() => true;
}

class _EnglishLanguage extends AppLanguageNotifier {
  @override
  AppLanguage build() => AppLanguage.en;
}
