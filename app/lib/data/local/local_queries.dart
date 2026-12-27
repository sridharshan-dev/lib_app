import 'package:isar_community/isar.dart';

import 'collections.dart';

/// Joined view model for overdue rows on the Home screen (`F7`, `F11`).
class OverdueLoanItem {
  const OverdueLoanItem({
    required this.loanId,
    required this.bookTitle,
    required this.copyCode,
    required this.studentName,
    required this.classLabel,
    required this.studentActive,
    required this.dueDate,
    required this.daysOverdue,
  });

  final String loanId;
  final String bookTitle;
  final String copyCode;
  final String studentName;
  final String classLabel;
  final bool studentActive;
  final String dueDate;
  final int daysOverdue;
}

class HomeDashboardSnapshot {
  const HomeDashboardSnapshot({
    this.booksOnShelf = 0,
    this.activeLoans = 0,
    this.studentsCount = 0,
    this.overdueLoans = const [],
  });

  final int booksOnShelf;
  final int activeLoans;
  final int studentsCount;
  final List<OverdueLoanItem> overdueLoans;
}

class BookWithCopyStats {
  const BookWithCopyStats({
    required this.book,
    required this.onShelfCount,
    required this.totalCount,
    required this.sampleCopyCode,
  });

  final BookEntity book;
  final int onShelfCount;
  final int totalCount;
  final String? sampleCopyCode;
}

class StudentWithClass {
  const StudentWithClass({
    required this.student,
    required this.className,
    required this.section,
  });

  final StudentEntity student;
  final String className;
  final String section;
}

/// Computes IST calendar date (`YYYY-MM-DD`) and overdue day delta consistently
/// with `docs/api_contract.md` Section 1 (`Asia/Kolkata`, UTC+05:30).
int computeDaysOverdueIst(String dueDateIso, {DateTime? nowUtc}) {
  final now = (nowUtc ?? DateTime.now()).toUtc();
  final istNow = now.add(const Duration(hours: 5, minutes: 30));
  final todayIst = DateTime.utc(istNow.year, istNow.month, istNow.day);

  final parts = dueDateIso.split('-');
  if (parts.length != 3) return 0;
  final due = DateTime.utc(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
  final diff = todayIst.difference(due).inDays;
  return diff > 0 ? diff : 0;
}

/// Clean local query helpers over `isar_community` (no DB logic inside widgets).
class LocalLibraryQueries {
  LocalLibraryQueries(this._isar);
  final Isar _isar;

  Future<List<SchoolEntity>> loadSchools(List<String> ids) async {
    // An empty `anyOf` would match every school.
    if (ids.isEmpty) return const [];
    return _isar.schoolEntitys
        .filter()
        .isDeletedEqualTo(false)
        .anyOf(ids, (q, id) => q.remoteIdEqualTo(id))
        .findAll();
  }

  Future<HomeDashboardSnapshot> loadHomeSnapshot({
    required String schoolId,
    DateTime? nowUtc,
  }) async {
    final copies = await _isar.bookCopyEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .findAll();
    final books = await _isar.bookEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .findAll();
    final students = await _isar.studentEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .findAll();
    final classes = await _isar.classEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .findAll();
    final loans = await _isar.loanEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .statusEqualTo('active')
        .findAll();

    final bookById = {for (final b in books) b.remoteId: b};
    final copyById = {for (final c in copies) c.remoteId: c};
    final studentById = {for (final s in students) s.remoteId: s};
    final classById = {for (final cl in classes) cl.remoteId: cl};

    final onShelf = copies.where((c) => c.status == 'on_shelf').length;
    final activeStudents = students.where((s) => s.isActive).length;

    final overdue = <OverdueLoanItem>[];
    for (final loan in loans) {
      final days = computeDaysOverdueIst(loan.dueDate, nowUtc: nowUtc);
      if (days <= 0) continue;
      final copy = copyById[loan.copyId];
      final book = copy == null ? null : bookById[copy.bookId];
      final student = studentById[loan.studentId];
      final cl = student == null ? null : classById[student.classId];

      // Keep inactive students' open loans visible on the overdue list (F11 edge case).
      overdue.add(
        OverdueLoanItem(
          loanId: loan.remoteId,
          bookTitle: book?.title ?? '—',
          copyCode: copy?.copyCode ?? '—',
          studentName: student?.firstName ?? '—',
          classLabel: cl == null ? '—' : '${cl.name}${cl.section}',
          studentActive: student?.isActive ?? false,
          dueDate: loan.dueDate,
          daysOverdue: days,
        ),
      );
    }
    overdue.sort((a, b) => b.daysOverdue.compareTo(a.daysOverdue));

    return HomeDashboardSnapshot(
      booksOnShelf: onShelf,
      activeLoans: loans.length,
      studentsCount: activeStudents,
      overdueLoans: overdue,
    );
  }

  Future<List<BookWithCopyStats>> loadBooksWithStats({
    required String schoolId,
  }) async {
    final books = await _isar.bookEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .findAll();
    final copies = await _isar.bookCopyEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .findAll();

    final copiesByBook = <String, List<BookCopyEntity>>{};
    for (final c in copies) {
      copiesByBook.putIfAbsent(c.bookId, () => []).add(c);
    }

    final result = books.map((b) {
      final list = copiesByBook[b.remoteId] ?? const [];
      return BookWithCopyStats(
        book: b,
        onShelfCount: list.where((c) => c.status == 'on_shelf').length,
        totalCount: list.length,
        sampleCopyCode: list.isEmpty ? null : list.first.copyCode,
      );
    }).toList();
    result.sort((a, b) => a.book.title.compareTo(b.book.title));
    return result;
  }

  Future<List<StudentWithClass>> loadStudentsWithClass({
    required String schoolId,
    bool activeOnly = false,
  }) async {
    final students = await _isar.studentEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .findAll();
    final classes = await _isar.classEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .findAll();
    final classById = {for (final cl in classes) cl.remoteId: cl};

    final filtered =
        activeOnly ? students.where((s) => s.isActive).toList() : students;
    final result = filtered.map((s) {
      final cl = classById[s.classId];
      return StudentWithClass(
        student: s,
        className: cl?.name ?? '?',
        section: cl?.section ?? '',
      );
    }).toList();
    result.sort((a, b) {
      final cls = a.className.compareTo(b.className);
      if (cls != 0) return cls;
      return a.student.rollNumber.compareTo(b.student.rollNumber);
    });
    return result;
  }
}
