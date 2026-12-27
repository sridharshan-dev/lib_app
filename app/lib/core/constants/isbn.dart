/// ISBN parsing for barcode scans and manual entry (`F13`).
library;

class Isbn {
  /// Returns the canonical 13-digit ISBN, or `null` if [raw] is not a valid
  /// ISBN-10 / ISBN-13. Hyphens and spaces are ignored; check digits are
  /// verified, which rejects grocery barcodes and most other numbers.
  static String? normalize(String raw) {
    final s = raw.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    if (RegExp(r'^97[89]\d{10}$').hasMatch(s)) {
      return _checkDigit13(s.substring(0, 12)) == s[12] ? s : null;
    }
    if (RegExp(r'^\d{9}[\dX]$').hasMatch(s)) {
      var sum = 0;
      for (var i = 0; i < 10; i++) {
        final digit = s[i] == 'X' ? 10 : int.parse(s[i]);
        sum += digit * (10 - i);
      }
      if (sum % 11 != 0) return null;
      final body = '978${s.substring(0, 9)}';
      return '$body${_checkDigit13(body)}';
    }
    return null;
  }

  static String _checkDigit13(String first12) {
    var sum = 0;
    for (var i = 0; i < 12; i++) {
      sum += int.parse(first12[i]) * (i.isEven ? 1 : 3);
    }
    return '${(10 - sum % 10) % 10}';
  }
}
