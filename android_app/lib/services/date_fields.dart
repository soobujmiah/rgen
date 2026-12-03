import 'package:intl/intl.dart';

/// Normalises free-form date strings from CSV / XLSX / form input into a
/// single zero-padded display format.
///
/// ## Why this exists
///
/// Excel strips leading zeros when it auto-converts a typed date:
/// `02/05/2026` is stored and re-exported as `2/5/2026`. When that string
/// reaches the PDF verbatim, the certificate prints a single-digit day
/// (`2/05/2026`) instead of the official `02/05/2026`. The same happens
/// for XLSX files where Excel stored the cell as a real date and the
/// reader returns ISO `2026-05-02`.
///
/// Every date that comes from a spreadsheet therefore passes through
/// [DateFields.normalize] at the model boundary, so the PDF always shows
/// zero-padded `DD-MM-YYYY` (certificate) or `DD/MM/YYYY` (testimonial /
/// routine) regardless of how Excel mangled the input.
///
/// Values that are not numeric dates (`NOVEMBER-2023`, `2021-22`,
/// `03 (Three) Months.`, free text) are returned unchanged.
class DateFields {
  /// Parses [input] as a calendar date and re-formats it as [targetFormat].
  ///
  /// Accepted inputs (separators `/`, `-`, `.` or space):
  /// `D/M/YYYY`, `DD/MM/YYYY`, `YYYY-MM-DD`, `YYYY/MM/DD`, ISO datetimes
  /// (`2026-05-02T00:00:00`), and `DD MMM YYYY` / `D MMM YYYY`.
  ///
  /// Returns the trimmed input unchanged when it cannot be parsed as a
  /// valid date, so non-date fields are never corrupted.
  static String normalize(String input, {String targetFormat = 'dd-MM-yyyy'}) {
    final raw = input.trim();
    if (raw.isEmpty) return raw;

    final parsed = _parse(raw);
    if (parsed == null) return raw;

    try {
      return DateFormat(targetFormat).format(parsed);
    } catch (_) {
      return raw;
    }
  }

  /// Certificate / routine table dates: `DD-MM-YYYY`.
  static String certificateDate(String input) =>
      normalize(input, targetFormat: 'dd-MM-yyyy');

  /// Testimonial / routine publishing dates: `DD/MM/YYYY`.
  static String slashDate(String input) =>
      normalize(input, targetFormat: 'dd/MM/yyyy');

  /// Pads every embedded date token inside a free-text field.
  ///
  /// Class-routine cells hold values such as `05/01/2026` or
  /// `Friday 05/01/2026 - 10/01/2026`; each date-like token is normalised and
  /// everything else (day names, separators) is preserved untouched.
  static String normalizeEmbedded(String input, {String targetFormat = 'dd/MM/yyyy'}) {
    final raw = input.trim();
    if (raw.isEmpty) return raw;
    final pattern = RegExp(r'\b\d{1,4}[\/\-\.]\d{1,2}[\/\-\.]\d{2,4}\b');
    return raw.replaceAllMapped(
      pattern,
      (m) => normalize(m.group(0)!, targetFormat: targetFormat),
    );
  }

  /// Excel serial day number (1900 date system) for a plausible document date.
  ///
  /// When a spreadsheet cell is left on the "General" format, Excel converts a
  /// typed `02/05/2026` into the number `46144`. Reading that back as a string
  /// would print a meaningless number on the certificate, so such values are
  /// converted here as well.
  static DateTime? _fromExcelSerial(String raw) {
    if (!RegExp(r'^\d{5}(\.\d+)?$').hasMatch(raw)) return null;
    final value = double.parse(raw);
    if (value < 10000 || value > 80000) return null;
    final epoch = DateTime.utc(1899, 12, 30);
    final date = epoch.add(Duration(days: value.floor()));
    return DateTime(date.year, date.month, date.day);
  }

  static DateTime? _parse(String raw) {
    final serial = _fromExcelSerial(raw);
    if (serial != null) return serial;

    // ISO datetime / date: 2026-05-02 or 2026-05-02T10:30:00
    final iso = DateTime.tryParse(raw);
    if (iso != null && RegExp(r'^\d{4}-\d{1,2}-\d{1,2}').hasMatch(raw)) {
      return iso;
    }

    // DD MMM YYYY / D MMM YYYY (e.g. 2 May 2026, 02 May 2026)
    final monthNames = <String, int>{
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
      'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
    };
    final named =
        RegExp(r'^(\d{1,2})[\s\-\.]([A-Za-z]{3,9})[\s\-\.](\d{4})$')
            .firstMatch(raw);
    if (named != null) {
      final day = int.tryParse(named.group(1)!);
      final month = monthNames[named.group(2)!.toLowerCase().substring(0, 3)];
      final year = int.tryParse(named.group(3)!);
      if (day != null && month != null && year != null) {
        return _valid(year, month, day);
      }
      return null;
    }

    // Numeric: A/B/YYYY or YYYY/B/A with /, -, . or space separators.
    final parts = raw.split(RegExp(r'[\/\-\.\s]+')).where((p) => p.isNotEmpty).toList();
    if (parts.length != 3) return null;
    if (!parts.every((p) => RegExp(r'^\d+$').hasMatch(p))) return null;

    final a = int.tryParse(parts[0]);
    final b = int.tryParse(parts[1]);
    final c = int.tryParse(parts[2]);
    if (a == null || b == null || c == null) return null;

    // YYYY-first: 2026/05/02 or 2026-05-02
    if (parts[0].length == 4) {
      return _valid(a, b, c);
    }
    // DD/MM/YYYY (Bangladesh order): 02/05/2026 or 2/5/2026
    if (parts[2].length == 4) {
      return _valid(c, b, a);
    }
    return null;
  }

  static DateTime? _valid(int year, int month, int day) {
    if (year < 1900 || year > 2100) return null;
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > 31) return null;
    final dt = DateTime(year, month, day);
    // Reject overflow dates such as 31/02/2026 (DateTime rolls them over).
    if (dt.year != year || dt.month != month || dt.day != day) return null;
    return dt;
  }
}
