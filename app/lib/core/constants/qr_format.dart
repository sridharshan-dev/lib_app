/// QR code and copy ID helpers matching `docs/api_contract.md` Section 4.
///
/// Format:
///   - Copy code: `TM-<SCHOOL_CODE>-<6-DIGIT-NUM>` (e.g. `TM-TM01-000142`)
///   - QR payload: `TM1:<copy_code>` (e.g. `TM1:TM-TM01-000142`)
library;

class QrFormat {
  static const String prefix = 'TM1:';
  static final RegExp _copyCodePattern = RegExp(
    r'^TM-[A-Z0-9]{2,6}-\d{6}$',
    caseSensitive: false,
  );
  static final RegExp _isbnPattern = RegExp(r'^\d{10}(\d{3})?$');

  /// Builds a human-readable copy ID like `TM-TM01-000142`.
  static String buildCopyCode(String schoolCode, int sequenceNumber) {
    final normalized = schoolCode.trim().toUpperCase();
    final padded = sequenceNumber.toString().padLeft(6, '0');
    return 'TM-$normalized-$padded';
  }

  /// Wraps a copy ID into the QR payload string `TM1:<copy_code>`.
  static String encodeQrPayload(String copyCode) =>
      '$prefix${copyCode.trim().toUpperCase()}';

  /// Parses a scanned string into a normalized copy code, or `null` if it is
  /// not a Tend & Mend app QR code.
  static String? parseAppQr(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.toUpperCase().startsWith(prefix)) return null;
    final code = trimmed.substring(prefix.length).trim().toUpperCase();
    return _copyCodePattern.hasMatch(code) ? code : null;
  }

  /// Strips the `TM1:` prefix if a user pastes a full payload into manual search.
  static String normalizeSearchInput(String raw) {
    final trimmed = raw.trim();
    if (trimmed.toUpperCase().startsWith(prefix)) {
      return trimmed.substring(prefix.length).trim();
    }
    return trimmed;
  }

  /// Returns true if the scanned barcode looks like an ISBN-10 or ISBN-13 (F13).
  static bool isIsbnBarcode(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return _isbnPattern.hasMatch(digits);
  }
}
