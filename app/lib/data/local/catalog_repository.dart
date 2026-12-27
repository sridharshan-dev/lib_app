import 'dart:convert';

import 'package:isar_community/isar.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/isbn.dart';
import '../../core/constants/qr_format.dart';
import 'collections.dart';

/// Pure helper extracting the highest numeric sequence from copy codes
/// formatted as `TM-<SCHOOL_CODE>-<6-DIGIT-NUM>`.
int nextCopySequenceNumber(Iterable<String> existingCopyCodes) {
  var maxSeq = 0;
  final tailDigits = RegExp(r'(\d{6})$');
  for (final code in existingCopyCodes) {
    final m = tailDigits.firstMatch(code.trim());
    if (m == null) continue;
    final n = int.tryParse(m.group(1)!) ?? 0;
    if (n > maxSeq) maxSeq = n;
  }
  return maxSeq + 1;
}

/// Result of resolving a scanned or manually entered QR / copy ID.
class CopyLookupResult {
  const CopyLookupResult({
    required this.copy,
    required this.book,
  });

  final BookCopyEntity copy;
  final BookEntity? book;
}

/// Offline-first CRUD repository for Books & Physical Copies (`F1, F2, F3`).
/// Every write persists to Isar first and queues an idempotent mutation with a
/// 5-second `syncAfter` hold matching `docs/api_contract.md`.
class CatalogRepository {
  CatalogRepository(this._isar, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final Isar _isar;
  final Uuid _uuid;

  static const Duration _undoHold = Duration(seconds: 5);

  Future<String> _resolveSchoolCode(String schoolId) async {
    final school = await _isar.schoolEntitys
        .filter()
        .remoteIdEqualTo(schoolId)
        .findFirst();
    return school?.code ?? 'TM01';
  }

  Future<BookEntity> addBookWithCopies({
    required String schoolId,
    required String title,
    String? author,
    String language = 'ta',
    String? readingLevel,
    String? category,
    String? isbn,
    String? shelf,
    int initialCopies = 1,
    String? initialCopyCode,
  }) async {
    final now = DateTime.now().toUtc();
    final bookId = _uuid.v4();
    final schoolCode = await _resolveSchoolCode(schoolId);
    final existingCodes = (await _isar.bookCopyEntitys.where().findAll())
        .map((c) => c.copyCode);
    var nextSeq = nextCopySequenceNumber(existingCodes);

    final book = BookEntity()
      ..remoteId = bookId
      ..schoolId = schoolId
      ..title = title.trim()
      ..author = _cleanOptional(author)
      ..language = language
      ..readingLevel = _cleanOptional(readingLevel)
      ..category = _cleanOptional(category)
      ..isbn = _cleanOptional(isbn)
      ..isDeleted = false;

    final copies = <BookCopyEntity>[];
    final count = initialCopies < 1 ? 1 : initialCopies;
    for (var i = 0; i < count; i++) {
      final code = (i == 0 && initialCopyCode != null && initialCopyCode.trim().isNotEmpty)
          ? initialCopyCode.trim().toUpperCase()
          : QrFormat.buildCopyCode(schoolCode, nextSeq++);
      copies.add(
        BookCopyEntity()
          ..remoteId = _uuid.v4()
          ..schoolId = schoolId
          ..bookId = bookId
          ..copyCode = code
          ..shelf = _cleanOptional(shelf)
          ..condition = 'good'
          ..status = 'on_shelf'
          ..isDeleted = false,
      );
    }

    await _isar.writeTxn(() async {
      await _isar.bookEntitys.put(book);
      await _isar.pendingMutationEntitys.put(
        _mutation(
          schoolId: schoolId,
          entity: 'book',
          op: 'upsert',
          now: now,
          payload: _bookToJson(book),
        ),
      );
      for (final copy in copies) {
        await _isar.bookCopyEntitys.put(copy);
        await _isar.pendingMutationEntitys.put(
          _mutation(
            schoolId: schoolId,
            entity: 'book_copy',
            op: 'upsert',
            now: now,
            payload: _copyToJson(copy),
          ),
        );
      }
    });

    return book;
  }

  Future<void> updateBook(BookEntity book) async {
    final now = DateTime.now().toUtc();
    await _isar.writeTxn(() async {
      await _isar.bookEntitys.put(book);
      await _isar.pendingMutationEntitys.put(
        _mutation(
          schoolId: book.schoolId,
          entity: 'book',
          op: 'upsert',
          now: now,
          payload: _bookToJson(book),
        ),
      );
    });
  }

  Future<BookCopyEntity> addCopyForBook({
    required BookEntity book,
    String? shelf,
    String condition = 'good',
  }) async {
    final now = DateTime.now().toUtc();
    final schoolCode = await _resolveSchoolCode(book.schoolId);
    final existingCodes = (await _isar.bookCopyEntitys.where().findAll())
        .map((c) => c.copyCode);
    final copy = BookCopyEntity()
      ..remoteId = _uuid.v4()
      ..schoolId = book.schoolId
      ..bookId = book.remoteId
      ..copyCode = QrFormat.buildCopyCode(
        schoolCode,
        nextCopySequenceNumber(existingCodes),
      )
      ..shelf = _cleanOptional(shelf)
      ..condition = condition
      ..status = 'on_shelf'
      ..isDeleted = false;

    await _isar.writeTxn(() async {
      await _isar.bookCopyEntitys.put(copy);
      await _isar.pendingMutationEntitys.put(
        _mutation(
          schoolId: book.schoolId,
          entity: 'book_copy',
          op: 'upsert',
          now: now,
          payload: _copyToJson(copy),
        ),
      );
    });
    return copy;
  }

  /// Soft-deletes a book and its copies (`N9` — never hard delete).
  Future<void> softDeleteBook(BookEntity book) async {
    final now = DateTime.now().toUtc();
    final copies = await _isar.bookCopyEntitys
        .filter()
        .bookIdEqualTo(book.remoteId)
        .isDeletedEqualTo(false)
        .findAll();

    book
      ..isDeleted = true
      ..deletedAt = now;

    await _isar.writeTxn(() async {
      await _isar.bookEntitys.put(book);
      await _isar.pendingMutationEntitys.put(
        _mutation(
          schoolId: book.schoolId,
          entity: 'book',
          op: 'soft_delete',
          now: now,
          payload: {'id': book.remoteId, 'is_deleted': true},
        ),
      );
      for (final copy in copies) {
        copy
          ..isDeleted = true
          ..deletedAt = now;
        await _isar.bookCopyEntitys.put(copy);
        await _isar.pendingMutationEntitys.put(
          _mutation(
            schoolId: book.schoolId,
            entity: 'book_copy',
            op: 'soft_delete',
            now: now,
            payload: {'id': copy.remoteId, 'is_deleted': true},
          ),
        );
      }
    });
  }

  Future<List<BookCopyEntity>> getCopiesForBook(String bookId) async {
    final copies = await _isar.bookCopyEntitys
        .filter()
        .bookIdEqualTo(bookId)
        .isDeletedEqualTo(false)
        .findAll();
    copies.sort((a, b) => a.copyCode.compareTo(b.copyCode));
    return copies;
  }

  Future<List<BookCopyEntity>> getAllActiveCopies(String schoolId) async {
    final copies = await _isar.bookCopyEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .findAll();
    copies.sort((a, b) => a.copyCode.compareTo(b.copyCode));
    return copies;
  }

  Future<CopyLookupResult?> findCopyByCode(
    String rawInput, {
    required String schoolId,
  }) async {
    final normalized = QrFormat.normalizeSearchInput(rawInput).toUpperCase();
    if (normalized.isEmpty) return null;
    final copy = await _isar.bookCopyEntitys
        .filter()
        .copyCodeEqualTo(normalized, caseSensitive: false)
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .findFirst();
    if (copy == null) return null;
    final book = await _isar.bookEntitys
        .filter()
        .remoteIdEqualTo(copy.bookId)
        .findFirst();
    return CopyLookupResult(copy: copy, book: book);
  }

  /// Finds a catalogued book by ISBN, treating ISBN-10 and ISBN-13 as equal (`F13`).
  Future<BookEntity?> findBookByIsbn({
    required String schoolId,
    required String isbn,
  }) async {
    final target = Isbn.normalize(isbn);
    if (target == null) return null;
    final books = await _isar.bookEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isbnIsNotNull()
        .isDeletedEqualTo(false)
        .findAll();
    return books
        .where((b) => Isbn.normalize(b.isbn!) == target)
        .firstOrNull;
  }

  /// Manual fallback search matching copy code, title, or author (`F3`).
  Future<List<CopyLookupResult>> searchCopies(
    String rawQuery, {
    required String schoolId,
  }) async {
    final q = QrFormat.normalizeSearchInput(rawQuery).toLowerCase();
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
    final bookById = {for (final b in books) b.remoteId: b};

    final matches = <CopyLookupResult>[];
    for (final copy in copies) {
      final book = bookById[copy.bookId];
      if (q.isEmpty ||
          copy.copyCode.toLowerCase().contains(q) ||
          (book?.title.toLowerCase().contains(q) ?? false) ||
          (book?.author?.toLowerCase().contains(q) ?? false)) {
        matches.add(CopyLookupResult(copy: copy, book: book));
      }
    }
    matches.sort((a, b) => a.copy.copyCode.compareTo(b.copy.copyCode));
    return matches;
  }

  PendingMutationEntity _mutation({
    required String schoolId,
    required String entity,
    required String op,
    required DateTime now,
    required Map<String, dynamic> payload,
  }) =>
      PendingMutationEntity()
        ..idempotencyKey = _uuid.v4()
        ..schoolId = schoolId
        ..entity = entity
        ..op = op
        ..clientTimestamp = now
        ..syncAfter = now.add(_undoHold)
        ..payloadJson = jsonEncode(payload)
        ..syncStatus = 'pending';

  static Map<String, dynamic> _bookToJson(BookEntity b) => {
        'id': b.remoteId,
        'school_id': b.schoolId,
        'title': b.title,
        'author': b.author,
        'language': b.language,
        'reading_level': b.readingLevel,
        'category': b.category,
        'isbn': b.isbn,
        'cover_photo_url': b.coverPhotoUrl,
        'is_deleted': b.isDeleted,
      };

  static Map<String, dynamic> _copyToJson(BookCopyEntity c) => {
        'id': c.remoteId,
        'school_id': c.schoolId,
        'book_id': c.bookId,
        'copy_code': c.copyCode,
        'shelf': c.shelf,
        'condition': c.condition,
        'status': c.status,
        'donated_by': c.donatedBy,
        'is_deleted': c.isDeleted,
      };

  static String? _cleanOptional(String? v) {
    final trimmed = v?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}
