import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lib_app/core/constants/enums.dart';
import 'package:lib_app/core/constants/qr_format.dart';
import 'package:lib_app/core/security/pin_service.dart';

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
  });
}
