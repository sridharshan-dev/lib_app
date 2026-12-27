import 'dart:convert';

import 'package:isar_community/isar.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/enums.dart';
import 'collections.dart';

/// Computes IST due date string (`YYYY-MM-DD`) from UTC issue time + school's
/// `loanPeriodDays` (`Asia/Kolkata`, UTC+05:30).
String computeDueDateIst(DateTime issuedAtUtc, int loanPeriodDays) {
  final ist = issuedAtUtc.toUtc().add(const Duration(hours: 5, minutes: 30));
  final due = DateTime.utc(ist.year, ist.month, ist.day)
      .add(Duration(days: loanPeriodDays));
  final y = due.year.toString().padLeft(4, '0');
  final m = due.month.toString().padLeft(2, '0');
  final d = due.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Persisted handle allowing instant 5-second reversal (`F6`).
class UndoTicket {
  const UndoTicket({
    required this.idempotencyKey,
    required this.syncAfterUtc,
    required this.loanRemoteId,
    required this.copyRemoteId,
    required this.isReturn,
    required this.previousCopyStatus,
    required this.previousCopyCondition,
    required this.label,
    this.previousLoanDueDate,
    this.wishListRemoteId,
    this.wishListMutationKey,
    this.reviewMutationKey,
  });

  final String idempotencyKey;
  final DateTime syncAfterUtc;
  final String loanRemoteId;
  final String copyRemoteId;
  final bool isReturn;
  final String previousCopyStatus;
  final String previousCopyCondition;
  final String label;
  final String? previousLoanDueDate;
  final String? wishListRemoteId;
  final String? wishListMutationKey;
  final String? reviewMutationKey;

  bool canUndo({DateTime? nowUtc}) =>
      (nowUtc ?? DateTime.now()).toUtc().isBefore(syncAfterUtc);
}

class HeldBookInfo {
  const HeldBookInfo({
    required this.loanId,
    required this.copyCode,
    required this.bookTitle,
    required this.dueDate,
  });

  final String loanId;
  final String copyCode;
  final String bookTitle;
  final String dueDate;
}

class ActiveLoanDetail {
  const ActiveLoanDetail({
    required this.loan,
    required this.copy,
    required this.book,
    required this.student,
    required this.classLabel,
  });

  final LoanEntity loan;
  final BookCopyEntity copy;
  final BookEntity? book;
  final StudentEntity? student;
  final String classLabel;
}

enum IssueStatus {
  issued,
  limitExceeded,
  studentInactive,
  copyUnavailable,
}

class IssueResult {
  const IssueResult({
    required this.status,
    this.ticket,
    this.dueDate,
    this.heldBooks = const [],
  });

  final IssueStatus status;
  final UndoTicket? ticket;
  final String? dueDate;
  final List<HeldBookInfo> heldBooks;
}

/// Offline-first Lending, Class Mode & Return repository (`F4, F5, F6, F9`).
/// Every write persists to Isar first with a 5-second `syncAfter` hold so Undo
/// survives app backgrounding and never sends orphaned server records.
class LendingRepository {
  LendingRepository(this._isar, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final Isar _isar;
  final Uuid _uuid;

  static const Duration undoHoldDuration = Duration(seconds: 5);

  Future<SchoolSettingsEntity> _getSettings(String schoolId) async {
    final s = await _isar.schoolSettingsEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .findFirst();
    return s ?? (SchoolSettingsEntity()..schoolId = schoolId);
  }

  Future<List<HeldBookInfo>> getHeldBooksForStudent(String studentId) async {
    final activeLoans = await _isar.loanEntitys
        .filter()
        .studentIdEqualTo(studentId)
        .statusEqualTo('active')
        .isDeletedEqualTo(false)
        .findAll();

    final result = <HeldBookInfo>[];
    for (final loan in activeLoans) {
      final copy = await _isar.bookCopyEntitys
          .filter()
          .remoteIdEqualTo(loan.copyId)
          .findFirst();
      final book = copy == null
          ? null
          : await _isar.bookEntitys
              .filter()
              .remoteIdEqualTo(copy.bookId)
              .findFirst();
      result.add(
        HeldBookInfo(
          loanId: loan.remoteId,
          copyCode: copy?.copyCode ?? '—',
          bookTitle: book?.title ?? '—',
          dueDate: loan.dueDate,
        ),
      );
    }
    return result;
  }

  Future<ActiveLoanDetail?> getActiveLoanForCopy(String copyRemoteId) async {
    final copy = await _isar.bookCopyEntitys
        .filter()
        .remoteIdEqualTo(copyRemoteId)
        .findFirst();
    if (copy == null) return null;

    final loan = await _isar.loanEntitys
        .filter()
        .copyIdEqualTo(copyRemoteId)
        .statusEqualTo('active')
        .isDeletedEqualTo(false)
        .findFirst();
    if (loan == null) return null;

    final book = await _isar.bookEntitys
        .filter()
        .remoteIdEqualTo(copy.bookId)
        .findFirst();
    final student = await _isar.studentEntitys
        .filter()
        .remoteIdEqualTo(loan.studentId)
        .findFirst();
    final cls = student == null
        ? null
        : await _isar.classEntitys
            .filter()
            .remoteIdEqualTo(student.classId)
            .findFirst();

    return ActiveLoanDetail(
      loan: loan,
      copy: copy,
      book: book,
      student: student,
      classLabel: cls == null ? '—' : '${cls.name}${cls.section}',
    );
  }

  /// Issues a copy to a student (`F4, F5`). Checks `isActive`, `on_shelf`, and
  /// school's `borrowing_limit` (returning held books when blocked).
  Future<IssueResult> issueCopy({
    required String schoolId,
    required BookCopyEntity copy,
    required StudentEntity student,
    String? issuedByUserId,
    DateTime? nowUtc,
  }) async {
    if (!student.isActive || student.isDeleted) {
      return const IssueResult(status: IssueStatus.studentInactive);
    }
    if (copy.status != 'on_shelf' || copy.isDeleted) {
      return const IssueResult(status: IssueStatus.copyUnavailable);
    }

    final settings = await _getSettings(schoolId);
    final held = await getHeldBooksForStudent(student.remoteId);
    if (held.length >= settings.borrowingLimit) {
      return IssueResult(status: IssueStatus.limitExceeded, heldBooks: held);
    }

    final now = (nowUtc ?? DateTime.now()).toUtc();
    final syncAfter = now.add(undoHoldDuration);
    final dueDate = computeDueDateIst(now, settings.loanPeriodDays);
    final loanId = _uuid.v4();
    final idempotencyKey = _uuid.v4();
    final prevStatus = copy.status;
    final prevCondition = copy.condition;

    final loan = LoanEntity()
      ..remoteId = loanId
      ..schoolId = schoolId
      ..copyId = copy.remoteId
      ..studentId = student.remoteId
      ..issuedByUserId = issuedByUserId
      ..issuedAtClient = now
      ..dueDate = dueDate
      ..status = 'active'
      ..conditionOnIssue = copy.condition
      ..syncStatus = 'pending'
      ..isDeleted = false;

    copy.status = 'borrowed';

    await _isar.writeTxn(() async {
      await _isar.loanEntitys.put(loan);
      await _isar.bookCopyEntitys.put(copy);
      await _isar.pendingMutationEntitys.put(
        PendingMutationEntity()
          ..idempotencyKey = idempotencyKey
          ..schoolId = schoolId
          ..entity = 'loan'
          ..op = 'upsert'
          ..clientTimestamp = now
          ..syncAfter = syncAfter
          ..payloadJson = jsonEncode({
            'id': loan.remoteId,
            'school_id': schoolId,
            'copy_id': copy.remoteId,
            'student_id': student.remoteId,
            'issued_by_user_id': issuedByUserId,
            'issued_at_client': now.toIso8601String(),
            'due_date': dueDate,
            'status': 'active',
            'condition_on_issue': loan.conditionOnIssue,
            'is_deleted': false,
          })
          ..syncStatus = 'pending',
      );
    });

    return IssueResult(
      status: IssueStatus.issued,
      dueDate: dueDate,
      ticket: UndoTicket(
        idempotencyKey: idempotencyKey,
        syncAfterUtc: syncAfter,
        loanRemoteId: loanId,
        copyRemoteId: copy.remoteId,
        isReturn: false,
        previousCopyStatus: prevStatus,
        previousCopyCondition: prevCondition,
        label: '${copy.copyCode} → ${student.firstName}',
      ),
    );
  }

  /// Returns an active copy with condition tracking (`F6`).
  /// Marking condition as `damaged` auto-creates a Wish List item (`F9`).
  Future<UndoTicket> returnCopy({
    required ActiveLoanDetail activeLoan,
    required String conditionOnReturn,
    String? returnedToUserId,
    String? notes,
    EmojiRating? rating,
    String? teacherComment,
    DateTime? nowUtc,
  }) async {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    final syncAfter = now.add(undoHoldDuration);
    final idempotencyKey = _uuid.v4();
    final loan = activeLoan.loan;
    final copy = activeLoan.copy;
    final prevStatus = copy.status;
    final prevCondition = copy.condition;

    loan
      ..status = 'returned'
      ..returnedAtClient = now
      ..returnedToUserId = returnedToUserId
      ..conditionOnReturn = conditionOnReturn
      ..notes = (notes == null || notes.trim().isEmpty) ? null : notes.trim()
      ..syncStatus = 'pending';

    final isDamaged = conditionOnReturn == 'damaged';
    copy
      ..condition = conditionOnReturn
      ..status = isDamaged ? 'damaged' : 'on_shelf';

    String? wishId;
    String? wishKey;
    WishListItemEntity? wishItem;
    if (isDamaged) {
      wishId = _uuid.v4();
      wishKey = _uuid.v4();
      wishItem = WishListItemEntity()
        ..remoteId = wishId
        ..schoolId = loan.schoolId
        ..sourceBookId = activeLoan.book?.remoteId
        ..sourceCopyId = copy.remoteId
        ..title = activeLoan.book?.title ?? copy.copyCode
        ..author = activeLoan.book?.author
        ..language = activeLoan.book?.language ?? 'ta'
        ..readingLevel = activeLoan.book?.readingLevel
        ..priority = 'high'
        ..status = 'open'
        ..qtyNeeded = 1
        ..reason = 'Returned damaged (${copy.copyCode})';
    }

    // The server requires a rating, so a comment alone is not a review (F14).
    LoanReviewEntity? review;
    PendingMutationEntity? reviewMutation;
    if (rating != null) {
      final comment = teacherComment?.trim() ?? '';
      review = LoanReviewEntity()
        ..remoteId = _uuid.v4()
        ..schoolId = loan.schoolId
        ..loanId = loan.remoteId
        ..studentId = loan.studentId
        ..bookId = copy.bookId
        ..rating = rating.wireValue
        ..teacherComment = comment.isEmpty ? null : comment;
      reviewMutation = _simpleMutation(
        schoolId: loan.schoolId,
        entity: 'loan_review',
        now: now,
        payload: {
          'id': review.remoteId,
          'school_id': review.schoolId,
          'loan_id': review.loanId,
          'student_id': review.studentId,
          'book_id': review.bookId,
          'rating': review.rating,
          'teacher_comment': review.teacherComment,
          'is_deleted': false,
        },
      );
    }

    await _isar.writeTxn(() async {
      await _isar.loanEntitys.put(loan);
      await _isar.bookCopyEntitys.put(copy);
      if ((review, reviewMutation) case (final r?, final m?)) {
        await _isar.loanReviewEntitys.put(r);
        await _isar.pendingMutationEntitys.put(m);
      }
      await _isar.pendingMutationEntitys.put(
        PendingMutationEntity()
          ..idempotencyKey = idempotencyKey
          ..schoolId = loan.schoolId
          ..entity = 'loan_return'
          ..op = 'upsert'
          ..clientTimestamp = now
          ..syncAfter = syncAfter
          ..payloadJson = jsonEncode({
            'loan_id': loan.remoteId,
            'returned_at_client': now.toIso8601String(),
            'returned_to_user_id': returnedToUserId,
            'condition_on_return': conditionOnReturn,
            'notes': loan.notes,
          })
          ..syncStatus = 'pending',
      );
      if (wishItem != null && wishKey != null) {
        final w = wishItem;
        final wk = wishKey;
        await _isar.wishListItemEntitys.put(w);
        await _isar.pendingMutationEntitys.put(
          PendingMutationEntity()
            ..idempotencyKey = wk
            ..schoolId = loan.schoolId
            ..entity = 'wish_list_item'
            ..op = 'upsert'
            ..clientTimestamp = now
            ..syncAfter = syncAfter
            ..payloadJson = jsonEncode({
              'id': w.remoteId,
              'school_id': w.schoolId,
              'source_book_id': w.sourceBookId,
              'source_copy_id': w.sourceCopyId,
              'title': w.title,
              'author': w.author,
              'language': w.language,
              'reading_level': w.readingLevel,
              'priority': w.priority,
              'status': w.status,
              'qty_needed': w.qtyNeeded,
              'reason': w.reason,
              'is_deleted': false,
            })
            ..syncStatus = 'pending',
        );
      }
    });

    return UndoTicket(
      idempotencyKey: idempotencyKey,
      syncAfterUtc: syncAfter,
      loanRemoteId: loan.remoteId,
      copyRemoteId: copy.remoteId,
      isReturn: true,
      previousCopyStatus: prevStatus,
      previousCopyCondition: prevCondition,
      label: copy.copyCode,
      wishListRemoteId: wishId,
      wishListMutationKey: wishKey,
      reviewMutationKey: reviewMutation?.idempotencyKey,
    );
  }

  /// Reverses a local issue or return strictly BEFORE `syncAfter` passes (`F6`).
  Future<bool> undo(UndoTicket ticket, {DateTime? nowUtc}) async {
    if (!ticket.canUndo(nowUtc: nowUtc)) return false;

    return _isar.writeTxn(() async {
      final mutation = await _isar.pendingMutationEntitys
          .filter()
          .idempotencyKeyEqualTo(ticket.idempotencyKey)
          .findFirst();
      if (mutation == null || mutation.syncStatus != 'pending') return false;

      await _isar.pendingMutationEntitys.delete(mutation.isarId);

      final copy = await _isar.bookCopyEntitys
          .filter()
          .remoteIdEqualTo(ticket.copyRemoteId)
          .findFirst();
      if (copy != null) {
        copy
          ..status = ticket.previousCopyStatus
          ..condition = ticket.previousCopyCondition;
        await _isar.bookCopyEntitys.put(copy);
      }

      final loan = await _isar.loanEntitys
          .filter()
          .remoteIdEqualTo(ticket.loanRemoteId)
          .findFirst();
      if (loan != null) {
        if (ticket.isReturn) {
          loan
            ..status = 'active'
            ..returnedAtClient = null
            ..returnedToUserId = null
            ..conditionOnReturn = null
            ..syncStatus = 'synced';
          await _isar.loanEntitys.put(loan);
        } else {
          await _isar.loanEntitys.delete(loan.isarId);
        }
      }

      if (ticket.reviewMutationKey != null) {
        await _isar.pendingMutationEntitys
            .filter()
            .idempotencyKeyEqualTo(ticket.reviewMutationKey!)
            .deleteAll();
        await _isar.loanReviewEntitys
            .filter()
            .loanIdEqualTo(ticket.loanRemoteId)
            .deleteAll();
      }

      if (ticket.wishListMutationKey != null) {
        final wMut = await _isar.pendingMutationEntitys
            .filter()
            .idempotencyKeyEqualTo(ticket.wishListMutationKey!)
            .findFirst();
        if (wMut != null) {
          await _isar.pendingMutationEntitys.delete(wMut.isarId);
        }
      }
      if (ticket.wishListRemoteId != null) {
        final wItem = await _isar.wishListItemEntitys
            .filter()
            .remoteIdEqualTo(ticket.wishListRemoteId!)
            .findFirst();
        if (wItem != null) {
          await _isar.wishListItemEntitys.delete(wItem.isarId);
        }
      }

      return true;
    });
  }

  /// Confirms a 30+ day overdue loan as **Lost** (`F9`):
  ///   - marks loan `lost` & copy `lost`
  ///   - auto-creates a high-priority Wish List item
  ///   - queues offline mutations for sync
  Future<WishListItemEntity?> confirmLostLoan(String loanRemoteId) async {
    final now = DateTime.now().toUtc();
    return _isar.writeTxn(() async {
      final loan = await _isar.loanEntitys
          .filter()
          .remoteIdEqualTo(loanRemoteId)
          .findFirst();
      if (loan == null || loan.status != 'active') return null;

      final copy = await _isar.bookCopyEntitys
          .filter()
          .remoteIdEqualTo(loan.copyId)
          .findFirst();
      final book = copy == null
          ? null
          : await _isar.bookEntitys
              .filter()
              .remoteIdEqualTo(copy.bookId)
              .findFirst();

      loan
        ..status = 'lost'
        ..syncStatus = 'pending';
      await _isar.loanEntitys.put(loan);

      if (copy != null) {
        copy.status = 'lost';
        await _isar.bookCopyEntitys.put(copy);
        await _isar.pendingMutationEntitys.put(
          _simpleMutation(
            schoolId: loan.schoolId,
            entity: 'book_copy',
            now: now,
            payload: {
              'id': copy.remoteId,
              'school_id': copy.schoolId,
              'book_id': copy.bookId,
              'copy_code': copy.copyCode,
              'status': 'lost',
              'condition': copy.condition,
              'is_deleted': false,
            },
          ),
        );
      }

      await _isar.pendingMutationEntitys.put(
        _simpleMutation(
          schoolId: loan.schoolId,
          entity: 'loan',
          now: now,
          payload: {
            'id': loan.remoteId,
            'school_id': loan.schoolId,
            'copy_id': loan.copyId,
            'student_id': loan.studentId,
            'issued_at_client': loan.issuedAtClient.toIso8601String(),
            'due_date': loan.dueDate,
            'status': 'lost',
            'condition_on_issue': loan.conditionOnIssue,
            'is_deleted': false,
          },
        ),
      );

      final wish = WishListItemEntity()
        ..remoteId = _uuid.v4()
        ..schoolId = loan.schoolId
        ..sourceBookId = book?.remoteId
        ..sourceCopyId = copy?.remoteId
        ..title = book?.title ?? copy?.copyCode ?? 'Lost Book'
        ..author = book?.author
        ..language = book?.language ?? 'ta'
        ..readingLevel = book?.readingLevel
        ..priority = 'high'
        ..status = 'open'
        ..qtyNeeded = 1
        ..reason = 'Confirmed lost (${copy?.copyCode ?? loan.remoteId})';

      await _isar.wishListItemEntitys.put(wish);
      await _isar.pendingMutationEntitys.put(
        _simpleMutation(
          schoolId: loan.schoolId,
          entity: 'wish_list_item',
          now: now,
          payload: {
            'id': wish.remoteId,
            'school_id': wish.schoolId,
            'source_book_id': wish.sourceBookId,
            'source_copy_id': wish.sourceCopyId,
            'title': wish.title,
            'author': wish.author,
            'language': wish.language,
            'reading_level': wish.readingLevel,
            'priority': wish.priority,
            'status': wish.status,
            'qty_needed': wish.qtyNeeded,
            'reason': wish.reason,
            'is_deleted': false,
          },
        ),
      );
      return wish;
    });
  }

  /// Rejects the 30-day Lost prompt (`F9`): marks any related prompt read
  /// while keeping the loan `active` on the overdue list.
  Future<void> rejectLostPrompt(String loanRemoteId) async {
    final now = DateTime.now().toUtc();
    await _isar.writeTxn(() async {
      final matching = await _isar.adminNotificationEntitys
          .filter()
          .refIdEqualTo(loanRemoteId)
          .typeEqualTo('overdue_lost_prompt')
          .findAll();
      for (final n in matching) {
        n.isRead = true;
        await _isar.adminNotificationEntitys.put(n);
        await _isar.pendingMutationEntitys.put(
          _simpleMutation(
            schoolId: n.schoolId,
            entity: 'notification_read',
            now: now,
            payload: {'id': n.remoteId, 'is_read': true},
          ),
        );
      }
    });
  }

  /// Lists `conflict_flagged` loans (`Q3` — pure `client_timestamp` loser).
  Future<List<LoanEntity>> listConflictLoans(String schoolId) async {
    final rows = await _isar.loanEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .statusEqualTo('conflict_flagged')
        .isDeletedEqualTo(false)
        .findAll();
    rows.sort((a, b) => a.issuedAtClient.compareTo(b.issuedAtClient));
    return rows;
  }

  /// Marks a conflict loan resolved locally and queues admin resolution (`Q3`).
  Future<void> resolveConflictLoan({
    required String winningLoanId,
    required String losingLoanId,
    String? resolutionNote,
  }) async {
    final now = DateTime.now().toUtc();
    await _isar.writeTxn(() async {
      final winner = await _isar.loanEntitys
          .filter()
          .remoteIdEqualTo(winningLoanId)
          .findFirst();
      final loser = await _isar.loanEntitys
          .filter()
          .remoteIdEqualTo(losingLoanId)
          .findFirst();
      if (winner == null || loser == null) return;

      winner
        ..status = 'active'
        ..resolutionNote = resolutionNote
        ..syncStatus = 'pending';
      loser
        ..status = 'conflict_resolved'
        ..resolutionNote = resolutionNote
        ..syncStatus = 'pending';
      await _isar.loanEntitys.put(winner);
      await _isar.loanEntitys.put(loser);

      await _isar.pendingMutationEntitys.put(
        _simpleMutation(
          schoolId: winner.schoolId,
          entity: 'resolve_conflict',
          now: now,
          payload: {
            'winning_loan_id': winningLoanId,
            'losing_loan_id': losingLoanId,
            'resolution_note': resolutionNote,
          },
        ),
      );
    });
  }

  PendingMutationEntity _simpleMutation({
    required String schoolId,
    required String entity,
    required DateTime now,
    required Map<String, dynamic> payload,
  }) =>
      PendingMutationEntity()
        ..idempotencyKey = _uuid.v4()
        ..schoolId = schoolId
        ..entity = entity
        ..op = 'upsert'
        ..clientTimestamp = now
        ..syncAfter = now.add(undoHoldDuration)
        ..payloadJson = jsonEncode(payload)
        ..syncStatus = 'pending';
}
