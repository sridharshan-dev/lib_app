import 'dart:convert';

import 'package:isar_community/isar.dart';
import 'package:uuid/uuid.dart';

import 'collections.dart';

/// Pure sorting helper for Wish List (`high` -> `medium` -> `low`, open first).
int wishListPriorityRank(String priority) => switch (priority) {
      'high' => 0,
      'medium' => 1,
      _ => 2,
    };

int wishListStatusRank(String status) => switch (status) {
      'open' => 0,
      'pledged' => 1,
      'received' => 2,
      _ => 3,
    };

List<WishListItemEntity> sortWishList(List<WishListItemEntity> items) {
  final copy = List<WishListItemEntity>.from(items);
  copy.sort((a, b) {
    final s = wishListStatusRank(a.status).compareTo(wishListStatusRank(b.status));
    if (s != 0) return s;
    final p =
        wishListPriorityRank(a.priority).compareTo(wishListPriorityRank(b.priority));
    if (p != 0) return p;
    return a.title.compareTo(b.title);
  });
  return copy;
}

/// Offline-first repository for Wish List management (`F9, F10`).
class WishListRepository {
  WishListRepository(this._isar, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final Isar _isar;
  final Uuid _uuid;
  static const Duration _undoHold = Duration(seconds: 5);

  Future<List<WishListItemEntity>> listItems(String schoolId) async {
    final rows = await _isar.wishListItemEntitys
        .filter()
        .schoolIdEqualTo(schoolId)
        .isDeletedEqualTo(false)
        .findAll();
    return sortWishList(rows);
  }

  Future<WishListItemEntity> upsertItem({
    String? existingRemoteId,
    required String schoolId,
    required String title,
    String? author,
    String language = 'ta',
    String? readingLevel,
    String priority = 'medium',
    String status = 'open',
    int qtyNeeded = 1,
    String? reason,
  }) async {
    final now = DateTime.now().toUtc();
    final existing = existingRemoteId == null
        ? null
        : await _isar.wishListItemEntitys
            .filter()
            .remoteIdEqualTo(existingRemoteId)
            .findFirst();

    final item = existing ?? (WishListItemEntity()..remoteId = _uuid.v4());
    item
      ..schoolId = schoolId
      ..title = title.trim()
      ..author = _clean(author)
      ..language = language
      ..readingLevel = _clean(readingLevel)
      ..priority = priority
      ..status = status
      ..qtyNeeded = qtyNeeded < 1 ? 1 : qtyNeeded
      ..reason = _clean(reason)
      ..isDeleted = false
      ..deletedAt = null;

    await _isar.writeTxn(() async {
      await _isar.wishListItemEntitys.put(item);
      await _isar.pendingMutationEntitys.put(
        _mutation(
          schoolId: schoolId,
          entity: 'wish_list_item',
          op: 'upsert',
          now: now,
          payload: _toJson(item),
        ),
      );
    });
    return item;
  }

  Future<void> updateStatus(WishListItemEntity item, String newStatus) async {
    final now = DateTime.now().toUtc();
    item.status = newStatus;
    await _isar.writeTxn(() async {
      await _isar.wishListItemEntitys.put(item);
      await _isar.pendingMutationEntitys.put(
        _mutation(
          schoolId: item.schoolId,
          entity: 'wish_list_item',
          op: 'upsert',
          now: now,
          payload: _toJson(item),
        ),
      );
    });
  }

  Future<void> softDelete(WishListItemEntity item) async {
    final now = DateTime.now().toUtc();
    item
      ..isDeleted = true
      ..deletedAt = now;
    await _isar.writeTxn(() async {
      await _isar.wishListItemEntitys.put(item);
      await _isar.pendingMutationEntitys.put(
        _mutation(
          schoolId: item.schoolId,
          entity: 'wish_list_item',
          op: 'soft_delete',
          now: now,
          payload: {'id': item.remoteId, 'is_deleted': true},
        ),
      );
    });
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

  static Map<String, dynamic> _toJson(WishListItemEntity w) => {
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
        'is_deleted': w.isDeleted,
      };

  static String? _clean(String? v) {
    final t = v?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }
}
