import 'package:isar_community/isar.dart';
import 'package:path_provider/path_provider.dart';

import 'collections.dart';

/// Opens and exposes the single local Isar database instance (`isar_community`).
class IsarService {
  IsarService._(this.isar);

  final Isar isar;

  static Future<IsarService> open({String? directory}) async {
    final dirPath = directory ?? (await getApplicationDocumentsDirectory()).path;
    final instance = await Isar.open(
      [
        SchoolEntitySchema,
        SchoolSettingsEntitySchema,
        SchoolHolidayEntitySchema,
        ReminderTemplateEntitySchema,
        ClassEntitySchema,
        StudentEntitySchema,
        BookEntitySchema,
        BookCopyEntitySchema,
        LoanEntitySchema,
        LoanReviewEntitySchema,
        ReminderEntitySchema,
        WishListItemEntitySchema,
        AdminNotificationEntitySchema,
        PendingMutationEntitySchema,
        SyncMetaEntitySchema,
      ],
      directory: dirPath,
      name: 'tend_and_mend_library',
    );
    return IsarService._(instance);
  }
}
