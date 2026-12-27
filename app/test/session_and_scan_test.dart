import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:lib_app/core/constants/enums.dart';
import 'package:lib_app/core/scan_debouncer.dart';
import 'package:lib_app/data/local/catalog_repository.dart';
import 'package:lib_app/data/local/collections.dart';
import 'package:lib_app/data/local/language_preference.dart';
import 'package:lib_app/data/local/lending_repository.dart';
import 'package:lib_app/data/local/local_queries.dart';
import 'package:lib_app/main.dart';
import 'package:lib_app/presentation/providers/app_providers.dart';
import 'package:lib_app/presentation/providers/database_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

final _offline = connectivityStateProvider.overrideWith(
  (ref) => Stream.value(ConnectionSyncState.offline),
);

Future<void> _pumpApp(WidgetTester tester, {AppLanguage? saved}) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        _offline,
        savedLanguageProvider.overrideWithValue(saved),
      ],
      child: const LibraryApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Also lets the scanner's stream cancellation finish, which completes outside
/// the test's fake clock.
Future<void> _settleCamera(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }
  await tester.pumpAndSettle();
}

Future<void> _enterPin(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await tester.tap(find.widgetWithText(OutlinedButton, digit));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('ScanDebouncer passes each visible sticker once', () {
    final d = ScanDebouncer();
    final t = DateTime(2027);
    DateTime at(int ms) => t.add(Duration(milliseconds: ms));

    expect(d.firstNew(['A'], at(0)), 'A');
    expect(d.firstNew(['A'], at(1500)), isNull);
    expect(d.firstNew(['A'], at(3000)), isNull, reason: 'never left the view');
    expect(d.firstNew(['B', 'C'], at(3200)), 'B');
    expect(d.firstNew(['C'], at(3400)), isNull, reason: 'was beside B');
    expect(d.firstNew(['A'], at(5100)), 'A', reason: 'came back');
  });

  testWidgets('language is asked once, then remembered (N4)', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(await const LanguagePreference().load(), isNull);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(await const LanguagePreference().load(), AppLanguage.en);

    await _pumpApp(tester, saved: AppLanguage.en);
    expect(find.text('Choose Language'), findsNothing);
    expect(find.text('Headmaster (Test)'), findsOneWidget);
  });

  testWidgets('every launch needs a PIN; teachers get no School Settings',
      (tester) async {
    await _pumpApp(tester, saved: AppLanguage.en);
    expect(find.text('Home'), findsNothing);

    // First launch: the teacher sets up a PIN.
    await tester.tap(find.text('Class 3 Teacher (Test)'));
    await tester.pumpAndSettle();
    await _enterPin(tester, '1234');
    await _enterPin(tester, '1234');
    expect(find.text('Home'), findsOneWidget);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Class 3 Teacher (Test)'), findsOneWidget);
    expect(find.text('School Settings'), findsNothing);

    // Relaunch: locked again; a wrong PIN stays out, the right one gets in.
    await _pumpApp(tester, saved: AppLanguage.en);
    expect(find.text('Home'), findsNothing);
    await tester.tap(find.text('Class 3 Teacher (Test)'));
    await tester.pumpAndSettle();
    await _enterPin(tester, '9999');
    expect(find.textContaining('Incorrect PIN'), findsOneWidget);
    expect(find.text('Home'), findsNothing);
    await _enterPin(tester, '1234');
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('class lending scans, skips, undoes and hands the camera back',
      (tester) async {
    final camera = _FakeCamera();
    MobileScannerPlatform.instance = camera;
    final lending = _FakeLending();
    StudentWithClass student(String name) => StudentWithClass(
          student: StudentEntity()
            ..remoteId = name
            ..schoolId = 's'
            ..classId = 'c3'
            ..firstName = name
            ..rollNumber = '1'
            ..gender = 'girl'
            ..isActive = true,
          className: '3',
          section: 'A',
        );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          _offline,
          savedLanguageProvider.overrideWithValue(AppLanguage.en),
          sessionUnlockedProvider.overrideWith(() => _Unlocked()),
          isarProvider.overrideWithValue(_FakeIsar()),
          catalogRepositoryProvider.overrideWithValue(_FakeCatalog()),
          lendingRepositoryProvider.overrideWithValue(lending),
          homeSnapshotProvider
              .overrideWith((ref) async => const HomeDashboardSnapshot()),
          pendingSyncCountProvider.overrideWith((ref) async => 0),
          conflictLoansProvider.overrideWith((ref) async => const []),
          booksListProvider.overrideWith((ref) async => const []),
          studentsListProvider.overrideWith(
            (ref) async => [student('Anu'), student('Bala'), student('Chitra')],
          ),
        ],
        child: const LibraryApp(),
      ),
    );
    await _settleCamera(tester);
    expect(camera.running, isFalse);

    await tester.tap(find.text('Scan'));
    await _settleCamera(tester);
    expect(camera.running, isTrue);

    await tester.tap(find.text('Class Lending Mode'));
    await _settleCamera(tester);
    expect(camera.running, isFalse, reason: 'Scan tab released the camera');
    await tester.tap(find.text('3A'));
    await _settleCamera(tester);
    expect(camera.running, isTrue);

    camera.show('TM1:TM-TM01-000001');
    await _settleCamera(tester);
    camera.show('TM1:TM-TM01-000001');
    camera.show('https://example.org');
    await _settleCamera(tester);
    expect(lending.issued, ['TM-TM01-000001>Anu']);
    expect(find.text('Bala'), findsOneWidget);

    // Skip Bala, then undo Anu's book: back to Anu, not Bala.
    await tester.tap(find.text('Skip'));
    await _settleCamera(tester);
    expect(find.text('Chitra'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await _settleCamera(tester);
    expect(find.text('Anu'), findsOneWidget);

    camera.show('TM1:TM-TM01-000002');
    await _settleCamera(tester);
    expect(lending.issued.last, 'TM-TM01-000002>Anu');

    await tester.pageBack();
    await _settleCamera(tester);
    expect(camera.running, isTrue, reason: 'Scan tab took the camera back');
    expect(camera.doubleStarts, 0);
  });
}

class _Unlocked extends SessionUnlockedNotifier {
  @override
  bool build() => true;
}

class _FakeIsar extends Fake implements Isar {}

class _FakeCatalog extends Fake implements CatalogRepository {
  @override
  Future<CopyLookupResult?> findCopyByCode(
    String rawInput, {
    required String schoolId,
  }) async =>
      CopyLookupResult(
        copy: BookCopyEntity()
          ..remoteId = rawInput
          ..schoolId = 's'
          ..bookId = 'b'
          ..copyCode = rawInput,
        book: null,
      );
}

class _FakeLending extends Fake implements LendingRepository {
  final issued = <String>[];

  @override
  Future<IssueResult> issueCopy({
    required String schoolId,
    required BookCopyEntity copy,
    required StudentEntity student,
    String? issuedByUserId,
    DateTime? nowUtc,
  }) async {
    issued.add('${copy.copyCode}>${student.firstName}');
    return IssueResult(
      status: IssueStatus.issued,
      ticket: UndoTicket(
        idempotencyKey: 'k',
        syncAfterUtc: DateTime.now().toUtc(),
        loanRemoteId: 'l',
        copyRemoteId: copy.remoteId,
        isReturn: false,
        previousCopyStatus: 'on_shelf',
        previousCopyCondition: 'good',
        label: copy.copyCode,
      ),
    );
  }

  @override
  Future<bool> undo(UndoTicket ticket, {DateTime? nowUtc}) async => true;
}

/// Like a real phone, refuses to start while already running.
class _FakeCamera extends MobileScannerPlatform {
  final _barcodes = StreamController<BarcodeCapture?>.broadcast();
  bool running = false;
  int doubleStarts = 0;

  void show(String value) => _barcodes.add(
        BarcodeCapture(barcodes: [Barcode(rawValue: value)]),
      );

  @override
  Stream<BarcodeCapture?> get barcodesStream => _barcodes.stream;

  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();

  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Widget buildCameraView() => const SizedBox.expand();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    if (running) {
      doubleStarts++;
      throw const MobileScannerException(
        errorCode: MobileScannerErrorCode.controllerAlreadyInitialized,
      );
    }
    running = true;
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.off,
      size: Size(640, 480),
    );
  }

  @override
  Future<void> stop() async => running = false;

  @override
  Future<void> dispose() async => running = false;

  @override
  Future<void> updateScanWindow(Rect? window) async {}
}
