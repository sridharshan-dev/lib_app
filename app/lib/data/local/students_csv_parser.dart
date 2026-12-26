/// Pure, offline CSV parser matching `docs/templates/students_import_template.csv`
/// and `docs/api_contract.md` Section 8 (`F11`, `N7`).
///
/// Required headers:
///   `class_name,section,roll_number,first_name,gender,parent_phone,is_active`
/// Strictly forbids any `photo` column (`N7`).
library;

class ParsedStudentRow {
  const ParsedStudentRow({
    required this.className,
    required this.section,
    required this.rollNumber,
    required this.firstName,
    required this.gender,
    required this.parentPhone,
    required this.isActive,
  });

  final String className;
  final String section;
  final String rollNumber;
  final String firstName;
  final String gender; // girl | boy | other
  final String parentPhone; // +91XXXXXXXXXX
  final bool isActive;

  String get duplicateKey =>
      '${className.toLowerCase()}|${section.toLowerCase()}|${rollNumber.toLowerCase()}';
}

class StudentCsvImportResult {
  const StudentCsvImportResult({
    required this.rows,
    required this.errors,
  });

  final List<ParsedStudentRow> rows;
  final List<String> errors;
}

class StudentsCsvParser {
  static const List<String> requiredHeaders = [
    'class_name',
    'section',
    'roll_number',
    'first_name',
    'gender',
    'parent_phone',
    'is_active',
  ];

  /// Normalizes a 10-digit Indian mobile or `+91...` string into `+91XXXXXXXXXX`.
  static String? normalizeIndianPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 10 && RegExp(r'^[6-9]\d{9}$').hasMatch(digits)) {
      return '+91$digits';
    }
    if (digits.length == 12 &&
        digits.startsWith('91') &&
        RegExp(r'^91[6-9]\d{9}$').hasMatch(digits)) {
      return '+$digits';
    }
    return null;
  }

  static StudentCsvImportResult parse(String csvContent) {
    final lines = csvContent
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .toList();

    if (lines.isEmpty) {
      return const StudentCsvImportResult(
        rows: [],
        errors: ['CSV content is empty.'],
      );
    }

    final headers =
        _splitCsvLine(lines.first).map((h) => h.trim().toLowerCase()).toList();

    // Enforce N7 privacy constraint: never permit child photos in bulk import.
    if (headers.any((h) => h.contains('photo') || h.contains('image'))) {
      return const StudentCsvImportResult(
        rows: [],
        errors: ['Child photo columns are not allowed (N7 privacy rule).'],
      );
    }

    for (final req in requiredHeaders) {
      if (!headers.contains(req)) {
        return StudentCsvImportResult(
          rows: const [],
          errors: ['Missing required column: $req'],
        );
      }
    }

    final indexByName = {
      for (var i = 0; i < headers.length; i++) headers[i]: i,
    };

    final deduped = <String, ParsedStudentRow>{};
    final errors = <String>[];

    for (var i = 1; i < lines.length; i++) {
      final lineNum = i + 1;
      final cols = _splitCsvLine(lines[i]);

      String cell(String name) {
        final idx = indexByName[name]!;
        return idx < cols.length ? cols[idx].trim() : '';
      }

      final className = cell('class_name');
      final section = cell('section').isEmpty ? 'A' : cell('section').toUpperCase();
      final rollNumber = cell('roll_number');
      final firstName = cell('first_name');
      final genderRaw = cell('gender').toLowerCase();
      final phoneRaw = cell('parent_phone');
      final activeRaw = cell('is_active').toLowerCase();

      if (className.isEmpty || rollNumber.isEmpty || firstName.isEmpty) {
        errors.add('Row $lineNum: class_name, roll_number, and first_name are required.');
        continue;
      }

      if (!const {'girl', 'boy', 'other'}.contains(genderRaw)) {
        errors.add('Row $lineNum: invalid gender "$genderRaw" (use girl/boy/other).');
        continue;
      }

      final normalizedPhone = normalizeIndianPhone(phoneRaw);
      if (normalizedPhone == null) {
        errors.add('Row $lineNum: invalid Indian mobile "$phoneRaw".');
        continue;
      }

      final isActive = activeRaw.isEmpty
          ? true
          : (activeRaw == 'true' || activeRaw == '1' || activeRaw == 'yes');

      final parsed = ParsedStudentRow(
        className: className,
        section: section,
        rollNumber: rollNumber,
        firstName: firstName,
        gender: genderRaw,
        parentPhone: normalizedPhone,
        isActive: isActive,
      );
      deduped[parsed.duplicateKey] = parsed;
    }

    return StudentCsvImportResult(
      rows: deduped.values.toList(),
      errors: errors,
    );
  }

  static List<String> _splitCsvLine(String line) {
    final result = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == ',' && !inQuotes) {
        result.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    result.add(buf.toString());
    return result;
  }
}
