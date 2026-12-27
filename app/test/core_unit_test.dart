import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lib_app/core/constants/enums.dart';
import 'package:lib_app/core/constants/qr_format.dart';
import 'package:lib_app/core/pdf/qr_label_pdf.dart';
import 'package:lib_app/core/security/field_crypto_service.dart';
import 'package:lib_app/core/security/local_session_service.dart';
import 'package:lib_app/core/security/pin_service.dart';
import 'package:lib_app/data/local/catalog_repository.dart';
import 'package:lib_app/data/local/collections.dart';
import 'package:lib_app/data/local/lending_repository.dart';
import 'package:lib_app/data/local/local_queries.dart';
import 'package:lib_app/data/local/sample_seed.dart';
import 'package:lib_app/data/local/students_csv_parser.dart';
import 'package:lib_app/data/local/wishlist_repository.dart';

void main() {
  group('QrFormat', () {
    test('builds and parses valid Tend & Mend QR payloads', () {
      final copyCode = QrFormat.buildCopyCode('tm01', 142);
      expect(copyCode, 'TM-TM01-000142');

      final payload = QrFormat.encodeQrPayload(copyCode);
      expect(payload, 'TM1:TM-TM01-000142');
      expect(QrFormat.parseAppQr(payload), 'TM-TM01-000142');
      expect(QrFormat.parseAppQr('  tm1:tm-tm01-000142  '), 'TM-TM01-000142');
    });

    test('rejects non-app QR payloads and detects ISBNs', () {
      expect(QrFormat.parseAppQr('https://example.org'), isNull);
      expect(QrFormat.parseAppQr('TM1:INVALID'), isNull);
      expect(QrFormat.normalizeSearchInput('TM1:TM-TM01-000001'), 'TM-TM01-000001');
      expect(QrFormat.isIsbnBarcode('978-0-14-344229-5'), isTrue);
      expect(QrFormat.isIsbnBarcode('12345'), isFalse);
    });
  });

  group('PinService hashing', () {
    test('validates 4-digit format and produces salted hashes', () {
      expect(PinService.isValidPinFormat('1234'), isTrue);
      expect(PinService.isValidPinFormat('12a4'), isFalse);
      expect(PinService.isValidPinFormat('123'), isFalse);

      final saltA = PinService.generateSalt();
      final saltB = PinService.generateSalt();
      expect(saltA, isNot(saltB));
      expect(
        PinService.hashPin('1234', saltA),
        isNot(PinService.hashPin('1234', saltB)),
      );
      expect(
        PinService.hashPin('1234', saltA),
        PinService.hashPin('1234', saltA),
      );
    });
  });

  group('API Contract fixtures', () {
    test('sync_pull_sample.json and sync_push_sample.json match contract enums',
        () {
      final pullFile = File('../docs/mocks/sync_pull_sample.json');
      final pushFile = File('../docs/mocks/sync_push_sample.json');
      expect(pullFile.existsSync(), isTrue);
      expect(pushFile.existsSync(), isTrue);

      final pull = jsonDecode(pullFile.readAsStringSync()) as Map<String, dynamic>;
      final changes = pull['changes'] as Map<String, dynamic>;
      final copies = changes['book_copies'] as List<dynamic>;
      expect(copies, isNotEmpty);
      final firstCopy = copies.first as Map<String, dynamic>;
      expect(
        CopyStatus.values.map((e) => e.wireValue),
        contains(firstCopy['status']),
      );
      expect(
        BookCondition.values.map((e) => e.wireValue),
        contains(firstCopy['condition']),
      );
      expect(QrFormat.parseAppQr('TM1:${firstCopy['copy_code']}'),
          firstCopy['copy_code']);
    });

    test('computeDaysOverdueIst respects IST boundary and ignores future dates',
        () {
      // 2027-02-15 20:00 UTC = 2027-02-16 01:30 IST
      final nowUtc = DateTime.utc(2027, 2, 15, 20, 0);
      expect(computeDaysOverdueIst('2027-02-16', nowUtc: nowUtc), 0);
      expect(computeDaysOverdueIst('2027-02-15', nowUtc: nowUtc), 1);
      expect(computeDaysOverdueIst('2027-01-17', nowUtc: nowUtc), 30);
      expect(computeDaysOverdueIst('2027-02-20', nowUtc: nowUtc), 0);
    });

    test('SampleSeedData matches expected pilot structure with inactive overdue',
        () {
      final nowUtc = DateTime.utc(2027, 2, 15, 6, 0);
      final payload = SampleSeedData.buildPullPayload(nowUtc: nowUtc);
      final changes = payload['changes'] as Map<String, dynamic>;
      final students = (changes['students'] as List<dynamic>)
          .where((s) => (s as Map)['school_id'] == SampleSeedData.pilotSchoolId)
          .toList();
      final loans = changes['loans'] as List<dynamic>;

      expect(students.length, 4);
      expect(loans.length, 2);
      // Inactive student has the >30-day overdue loan.
      final inactiveStudent =
          students.firstWhere((s) => (s as Map)['is_active'] == false) as Map;
      final overdueLoan = loans.firstWhere(
        (l) => (l as Map)['student_id'] == inactiveStudent['id'],
      ) as Map;
      expect(
        computeDaysOverdueIst(overdueLoan['due_date'] as String, nowUtc: nowUtc),
        greaterThanOrEqualTo(30),
      );
    });
  });

  group('Catalog & A4 QR PDF', () {
    test('nextCopySequenceNumber picks max 6-digit tail and increments', () {
      expect(nextCopySequenceNumber(const []), 1);
      expect(
        nextCopySequenceNumber(const [
          'TM-TM01-000001',
          'TM-TM01-000012',
          'TM-TM01-000005',
          'INVALID-CODE',
        ]),
        13,
      );
    });

    test('QrLabelPdfBuilder generates valid multi-label PDF bytes', () async {
      final bytes = await QrLabelPdfBuilder.buildA4Sheet(const [
        QrStickerData(
          copyCode: 'TM-TM01-000001',
          bookTitle: 'பூனைக்குட்டி பயணங்கள்',
          shelf: 'A1',
        ),
        QrStickerData(
          copyCode: 'TM-TM01-000002',
          bookTitle: 'The Banyan Tree',
          shelf: 'B1',
        ),
      ]);
      expect(bytes.length, greaterThan(500));
      // PDF files begin with `%PDF-`.
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });
  });

  group('StudentsCsvParser (F11, N7)', () {
    test('parses valid template file and normalizes 10-digit phones', () {
      final csv = File('../docs/templates/students_import_template.csv')
          .readAsStringSync();
      final result = StudentsCsvParser.parse(csv);
      expect(result.errors, isEmpty);
      expect(result.rows.length, 4);
      expect(result.rows.last.isActive, isFalse);

      final normalized = StudentsCsvParser.parse(
        'class_name,section,roll_number,first_name,gender,parent_phone,is_active\n'
        '3,A,1,Kavya,girl,9876543210,true\n'
        '3,A,1,Kavya Updated,girl,+91 98765 43210,true\n',
      );
      expect(normalized.errors, isEmpty);
      expect(normalized.rows.length, 1);
      expect(normalized.rows.first.firstName, 'Kavya Updated');
      expect(normalized.rows.first.parentPhone, '+919876543210');
    });

    test('rejects photo columns per N7 and flags invalid rows', () {
      final withPhoto = StudentsCsvParser.parse(
        'class_name,section,roll_number,first_name,gender,parent_phone,is_active,photo_url\n'
        '3,A,1,Kavya,girl,9876543210,true,https://example.org/a.jpg\n',
      );
      expect(withPhoto.rows, isEmpty);
      expect(withPhoto.errors.first, contains('photo'));

      final badRow = StudentsCsvParser.parse(
        'class_name,section,roll_number,first_name,gender,parent_phone,is_active\n'
        '3,A,1,Kavya,unknown,9876543210,true\n'
        '3,A,2,Arun,boy,12345,true\n',
      );
      expect(badRow.rows, isEmpty);
      expect(badRow.errors.length, 2);
    });
  });

  group('Lending & 5s Undo (F4–F6)', () {
    test('computeDueDateIst respects IST midnight boundary', () {
      // 2027-02-15 20:00 UTC = 2027-02-16 01:30 IST -> +7 days = 2027-02-23
      final issuedUtc = DateTime.utc(2027, 2, 15, 20, 0);
      expect(computeDueDateIst(issuedUtc, 7), '2027-02-23');
      // 2027-02-15 10:00 UTC = 2027-02-15 15:30 IST -> +7 days = 2027-02-22
      final dayIssuedUtc = DateTime.utc(2027, 2, 15, 10, 0);
      expect(computeDueDateIst(dayIssuedUtc, 7), '2027-02-22');
    });

    test('UndoTicket.canUndo enforces strict 5-second syncAfter window', () {
      final t0 = DateTime.utc(2027, 2, 15, 10, 0, 0);
      final ticket = UndoTicket(
        idempotencyKey: 'k1',
        syncAfterUtc: t0.add(const Duration(seconds: 5)),
        loanRemoteId: 'l1',
        copyRemoteId: 'c1',
        isReturn: false,
        previousCopyStatus: 'on_shelf',
        previousCopyCondition: 'good',
        label: 'TM-TM01-000001 -> Kavya',
      );
      expect(ticket.canUndo(nowUtc: t0.add(const Duration(milliseconds: 4999))),
          isTrue);
      expect(ticket.canUndo(nowUtc: t0.add(const Duration(seconds: 5))), isFalse);
      expect(ticket.canUndo(nowUtc: t0.add(const Duration(seconds: 10))), isFalse);
    });
  });

  group('WishList sorting (F10)', () {
    test('orders open before pledged/received and high before low priority', () {
      WishListItemEntity item(String title, String status, String priority) =>
          WishListItemEntity()
            ..remoteId = title
            ..schoolId = 's1'
            ..title = title
            ..status = status
            ..priority = priority;

      final sorted = sortWishList([
        item('Received High', 'received', 'high'),
        item('Open Low', 'open', 'low'),
        item('Pledged High', 'pledged', 'high'),
        item('Open High', 'open', 'high'),
      ]);

      expect(
        sorted.map((e) => e.title).toList(),
        ['Open High', 'Open Low', 'Pledged High', 'Received High'],
      );
    });
  });

  group('FieldCryptoService & LocalSession (N6, N7)', () {
    test('encrypts and decrypts parent phone with per-class AES-256-GCM key', () {
      final keyA = FieldCryptoService.generateKeyBytes();
      final keyB = FieldCryptoService.generateKeyBytes();
      const phone = '+919876543210';

      final env1 = FieldCryptoService.encryptWithKey(keyBytes: keyA, plaintext: phone);
      final env2 = FieldCryptoService.encryptWithKey(keyBytes: keyA, plaintext: phone);

      expect(FieldCryptoService.isEncryptedEnvelope(env1), isTrue);
      // Random IV guarantees identical plaintexts produce distinct ciphertexts.
      expect(env1, isNot(env2));
      // Plaintext never leaks inside envelope.
      expect(env1.contains('9876543210'), isFalse);

      expect(FieldCryptoService.decryptWithKey(keyBytes: keyA, storedValue: env1), phone);
      // Wrong class key fails cleanly (returns null).
      expect(FieldCryptoService.decryptWithKey(keyBytes: keyB, storedValue: env1), isNull);
    });

    test('canViewParentPhone mirrors server RBAC rules', () {
      expect(
        FieldCryptoService.canViewParentPhone(
          role: AppRole.superAdmin,
          assignedClassIds: const {},
          classId: 'c5',
        ),
        isTrue,
      );
      expect(
        FieldCryptoService.canViewParentPhone(
          role: AppRole.schoolAdmin,
          assignedClassIds: const {},
          classId: 'c5',
        ),
        isTrue,
      );
      expect(
        FieldCryptoService.canViewParentPhone(
          role: AppRole.teacher,
          assignedClassIds: const {'c3'},
          classId: 'c3',
        ),
        isTrue,
      );
      expect(
        FieldCryptoService.canViewParentPhone(
          role: AppRole.teacher,
          assignedClassIds: const {'c3'},
          classId: 'c5',
        ),
        isFalse,
      );
    });

    test('CachedUserProfile round-trips JSON cleanly', () {
      final original = CachedUserProfile.seedProfiles().last;
      final restored = CachedUserProfile.fromJson(original.toJson());
      expect(restored.userId, original.userId);
      expect(restored.role, AppRole.teacher);
      expect(restored.assignedClassIds, ['c0000003-0000-4000-8000-000000000003']);
    });
  });
}
