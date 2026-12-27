import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:lib_app/core/constants/enums.dart';
import 'package:lib_app/data/local/catalog_repository.dart';
import 'package:lib_app/data/local/collections.dart';
import 'package:lib_app/data/local/isar_service.dart';
import 'package:lib_app/data/local/local_queries.dart';
import 'package:lib_app/data/local/sample_seed.dart';
import 'package:lib_app/data/sync/mock_sync_service.dart';
import 'package:lib_app/main.dart';
import 'package:lib_app/presentation/app_shell.dart';
import 'package:lib_app/presentation/providers/app_providers.dart';
import 'package:lib_app/presentation/providers/database_providers.dart';
import 'package:lib_app/presentation/screens/school_picker_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'isar_library.dart';

const _first = SampleSeedData.pilotSchoolId;
const _second = SampleSeedData.secondSchoolId;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('local data is limited to the chosen school', () async {
    await Isar.initializeIsarCore(libraries: {Abi.current(): isarLibrary()});
    final dir = Directory.systemTemp.createTempSync('lib_app_school');
    final isar = (await IsarService.open(directory: dir.path)).isar;
    addTearDown(() async {
      await isar.close(deleteFromDisk: true);
      dir.deleteSync(recursive: true);
    });
    await LocalSyncRepository(isar).applyPullPayload(
      schoolId: _first,
      payload: SampleSeedData.buildPullPayload(),
    );
    final queries = LocalLibraryQueries(isar);
    final catalog = CatalogRepository(isar);

    final home1 = await queries.loadHomeSnapshot(schoolId: _first);
    final home2 = await queries.loadHomeSnapshot(schoolId: _second);
    expect([home1.studentsCount, home1.activeLoans, home1.booksOnShelf],
        [3, 2, 1]);
    expect(home1.overdueLoans, hasLength(1));
    expect([home2.studentsCount, home2.activeLoans, home2.booksOnShelf],
        [1, 0, 1]);
    expect(home2.overdueLoans, isEmpty);

    expect(await queries.loadBooksWithStats(schoolId: _first), hasLength(2));
    expect(
      (await queries.loadBooksWithStats(schoolId: _second)).single.book.title,
      'The Little Lamp',
    );
    final student =
        (await queries.loadStudentsWithClass(schoolId: _second)).single;
    expect(student.student.firstName, 'Meena');
    expect(student.className, '3');

    const code = 'TM-TM02-000001';
    expect(await catalog.findCopyByCode(code, schoolId: _first), isNull);
    expect(await catalog.findCopyByCode(code, schoolId: _second), isNotNull);
    expect(await catalog.searchCopies('', schoolId: _second), hasLength(1));
    expect(await catalog.getAllActiveCopies(_first), hasLength(3));

    expect(await queries.loadSchools([_first, _second]), hasLength(2));
    expect(await queries.loadSchools([_second]), hasLength(1));
    expect(await queries.loadSchools([]), isEmpty);
  });

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> signIn(WidgetTester tester, String user) async {
    await tapText(tester, user);
    for (var i = 0; i < 8; i++) {
      await tester.tap(find.widgetWithText(OutlinedButton, '1'));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('only users with 2+ schools are asked, after the PIN',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          savedLanguageProvider.overrideWithValue(AppLanguage.en),
          connectivityStateProvider.overrideWith(
            (ref) => Stream.value(ConnectionSyncState.offline),
          ),
          userSchoolsProvider.overrideWith(
            (ref) async => [
              SchoolEntity()
                ..remoteId = _first
                ..code = 'TM01'
                ..name = 'Pilot School'
                ..district = 'Madurai',
            ],
          ),
        ],
        child: const LibraryApp(),
      ),
    );
    await tester.pumpAndSettle();
    String activeSchool() =>
        ProviderScope.containerOf(tester.element(find.byType(LibraryApp)))
            .read(activeSchoolIdProvider);

    // One school: straight in.
    await signIn(tester, 'Headmaster (Test)');
    expect(find.byType(AppShell), findsOneWidget);
    expect(activeSchool(), _first);

    // Two schools: must pick, even when switching user from More.
    await tapText(tester, 'More');
    await tapText(tester, 'Switch User / Lock PIN');
    await signIn(tester, 'Super Admin (Test)');
    expect(find.byType(SchoolPickerScreen), findsOneWidget);
    expect(find.byType(AppShell), findsNothing);
    expect(find.text('Pilot School'), findsOneWidget);
    expect(find.text('Not downloaded to this phone yet'), findsOneWidget);
    await tapText(tester, 'School 2');
    expect(find.byType(AppShell), findsOneWidget);
    expect(activeSchool(), _second);

    // Back to a one-school user: their school, not the one picked before.
    await tapText(tester, 'Switch User / Lock PIN');
    await signIn(tester, 'Class 3 Teacher (Test)');
    expect(find.byType(AppShell), findsOneWidget);
    expect(activeSchool(), _first);
  });
}
