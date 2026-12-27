import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:lib_app/core/constants/enums.dart';
import 'package:lib_app/data/local/collections.dart';
import 'package:lib_app/data/local/lending_repository.dart';
import 'package:lib_app/presentation/providers/app_providers.dart';
import 'package:lib_app/presentation/providers/database_providers.dart';
import 'package:lib_app/presentation/screens/return_book_screen.dart';
import 'package:material_ui/material_ui.dart';

/// The desktop Isar library that ships with the Flutter plugin.
String _isarLibrary() {
  final config = jsonDecode(
    File('.dart_tool/package_config.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final root = (config['packages'] as List)
      .cast<Map<String, dynamic>>()
      .firstWhere((p) => p['name'] == 'isar_community_flutter_libs')['rootUri']
      as String;
  final file = Platform.isWindows
      ? 'windows/libisar.dll'
      : Platform.isMacOS
          ? 'macos/isar.xcframework/macos-arm64_x86_64/libisar.dylib'
          : 'linux/libisar.so';
  return Uri.parse('$root/$file').toFilePath();
}

ActiveLoanDetail _loan() => ActiveLoanDetail(
      loan: LoanEntity()
        ..remoteId = 'loan'
        ..schoolId = 'school'
        ..copyId = 'copy'
        ..studentId = 'student'
        ..issuedAtClient = DateTime.utc(2027)
        ..dueDate = '2099-01-15'
        ..status = 'active'
        ..conditionOnIssue = 'good',
      copy: BookCopyEntity()
        ..remoteId = 'copy'
        ..schoolId = 'school'
        ..bookId = 'book'
        ..copyCode = 'TM-TM01-000001'
        ..status = 'borrowed'
        ..condition = 'good',
      book: null,
      student: null,
      classLabel: '3A',
    );

void main() {
  group('saving reviews (F14)', () {
    late Directory dir;
    late Isar isar;
    late LendingRepository repo;
    final now = DateTime.utc(2027, 1, 10, 6);

    setUpAll(() => Isar.initializeIsarCore(
          libraries: {Abi.current(): _isarLibrary()},
        ));
    setUp(() async {
      dir = Directory.systemTemp.createTempSync('lib_app_review');
      isar = await Isar.open(
        [
          LoanEntitySchema,
          BookCopyEntitySchema,
          LoanReviewEntitySchema,
          WishListItemEntitySchema,
          PendingMutationEntitySchema,
        ],
        directory: dir.path,
      );
      repo = LendingRepository(isar);
    });
    tearDown(() async {
      await isar.close(deleteFromDisk: true);
      dir.deleteSync(recursive: true);
    });

    test('is stored and queued with the return, then undone with it', () async {
      final ticket = await repo.returnCopy(
        activeLoan: _loan(),
        conditionOnReturn: 'good',
        rating: EmojiRating.notForMe,
        teacherComment: '  Too hard  ',
        nowUtc: now,
      );
      final review = (await isar.loanReviewEntitys.where().findAll()).single;
      expect(review.rating, 'not_for_me');
      expect(review.teacherComment, 'Too hard');

      final queued = await isar.pendingMutationEntitys.where().findAll();
      expect(queued.map((m) => m.entity),
          unorderedEquals(['loan_return', 'loan_review']));
      final mutation = queued.firstWhere((m) => m.entity == 'loan_review');
      expect(mutation.syncAfter.toUtc(), now.add(const Duration(seconds: 5)));
      expect(jsonDecode(mutation.payloadJson), {
        'id': review.remoteId,
        'school_id': 'school',
        'loan_id': 'loan',
        'student_id': 'student',
        'book_id': 'book',
        'rating': 'not_for_me',
        'teacher_comment': 'Too hard',
        'is_deleted': false,
      });

      expect(
        await repo.undo(ticket, nowUtc: now.add(const Duration(seconds: 2))),
        isTrue,
      );
      expect(await isar.loanReviewEntitys.count(), 0);
      expect(await isar.pendingMutationEntitys.count(), 0);
      final loan = (await isar.loanEntitys.where().findAll()).single;
      expect(loan.status, 'active');
    });

    test('is skipped when no face was chosen', () async {
      await repo.returnCopy(
        activeLoan: _loan(),
        conditionOnReturn: 'good',
        teacherComment: 'ignored',
        nowUtc: now,
      );
      expect(await isar.loanReviewEntitys.count(), 0);
      expect(await isar.pendingMutationEntitys.count(), 1);
    });
  });

  for (final lang in AppLanguage.values) {
    testWidgets('return screen offers the three faces (${lang.name})',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = _FakeLending();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            savedLanguageProvider.overrideWithValue(lang),
            lendingRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(home: ReturnBookScreen(activeLoan: _loan())),
        ),
      );
      Future<void> tapFace(String face) async {
        await tester.tap(find.text(face));
        await tester.pumpAndSettle();
      }

      expect(find.byType(TextField), findsOneWidget); // notes only
      await tapFace('😕');
      await tapFace('😕');
      expect(find.byType(TextField), findsOneWidget, reason: 'face cleared');

      await tapFace('😍');
      await tester.enterText(find.byType(TextField).last, 'Read it twice');
      final confirm = find.byIcon(Icons.assignment_return_rounded);
      await tester.scrollUntilVisible(
        confirm,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(repo.rating, EmojiRating.loved);
      expect(repo.comment, 'Read it twice');
    });
  }
}

class _FakeLending extends Fake implements LendingRepository {
  EmojiRating? rating;
  String? comment;

  @override
  Future<UndoTicket> returnCopy({
    required ActiveLoanDetail activeLoan,
    required String conditionOnReturn,
    String? returnedToUserId,
    String? notes,
    EmojiRating? rating,
    String? teacherComment,
    DateTime? nowUtc,
  }) async {
    this.rating = rating;
    comment = teacherComment;
    return UndoTicket(
      idempotencyKey: 'k',
      syncAfterUtc: DateTime.now().toUtc(),
      loanRemoteId: 'loan',
      copyRemoteId: 'copy',
      isReturn: true,
      previousCopyStatus: 'borrowed',
      previousCopyCondition: 'good',
      label: 'x',
    );
  }
}
