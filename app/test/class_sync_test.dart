import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:lib_app/data/local/collections.dart';
import 'package:lib_app/data/local/student_repository.dart';

import 'isar_library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a class created with its first student is queued once for sync',
      () async {
    FlutterSecureStorage.setMockInitialValues({});
    await Isar.initializeIsarCore(libraries: {Abi.current(): isarLibrary()});
    final dir = Directory.systemTemp.createTempSync('lib_app_class');
    final isar = await Isar.open(
      [ClassEntitySchema, StudentEntitySchema, PendingMutationEntitySchema],
      directory: dir.path,
    );
    addTearDown(() async {
      await isar.close(deleteFromDisk: true);
      dir.deleteSync(recursive: true);
    });

    final repo = StudentRepository(isar);
    for (final roll in ['1', '2']) {
      await repo.upsertStudent(
        schoolId: 'school',
        className: '6',
        section: 'b',
        firstName: 'Student $roll',
        rollNumber: roll,
        gender: 'girl',
        parentPhone: '9876543210',
      );
    }

    final queued = await isar.pendingMutationEntitys.where().findAll();
    expect(queued.map((m) => m.entity), ['class', 'student', 'student']);
    final cls = (await isar.classEntitys.where().findAll()).single;
    expect(jsonDecode(queued.first.payloadJson), {
      'id': cls.remoteId,
      'school_id': 'school',
      'name': '6',
      'section': 'B',
      'is_deleted': false,
    });
    expect(jsonDecode(queued[1].payloadJson)['class_id'], cls.remoteId);
  });
}
