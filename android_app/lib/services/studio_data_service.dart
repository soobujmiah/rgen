import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';

/// Reads CSV and XLSX records for batch document generation.
class StudioDataService {
  static Future<List<Map<String, String>>> readRows(String path) async {
    final lower = path.toLowerCase();
    if (lower.endsWith('.xlsx')) return _readXlsxBytes(await File(path).readAsBytes());
    return _readCsv(path);
  }

  static Future<List<Map<String, String>>> readRowsFromBytes(
    Uint8List bytes, {
    String? extension,
  }) async {
    final ext = (extension ?? '').toLowerCase();
    if (ext == 'xlsx' || ext == '.xlsx') {
      return _readXlsxBytes(bytes);
    }
    return parseCsvContent(utf8.decode(bytes, allowMalformed: true));
  }

  /// Parses raw CSV text into normalized key-value row maps.
  ///
  /// Handles Windows CRLF, Unix LF, old Mac CR, UTF-8 BOM, and mixed headers.
  static List<Map<String, String>> parseCsvContent(String content) {
    final normalized = content
        .replaceAll('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final rows = const CsvToListConverter(
      shouldParseNumbers: false,
    ).convert(normalized, eol: '\n');
    // Excel/Sheets exports often start with a blank line; the header is the
    // first row that actually contains something.
    final nonEmpty = rows
        .map((row) => row.map((e) => e.toString()).toList())
        .where((row) => row.any((cell) => cell.trim().isNotEmpty))
        .toList();
    if (nonEmpty.isEmpty) return [];
    final headers = nonEmpty.first.map(normalizeHeader).toList();
    return _maps(headers, nonEmpty.skip(1));
  }

  static Future<List<Map<String, String>>> _readCsv(String path) async {
    final content = await File(path).readAsString(encoding: utf8);
    return parseCsvContent(content);
  }

  static Future<List<Map<String, String>>> _readXlsxBytes(
    List<int> bytes,
  ) async {
    final workbook = Excel.decodeBytes(bytes);
    if (workbook.tables.isEmpty) return [];
    // Read the first sheet that actually holds data: a workbook frequently has
    // an untouched "Sheet1" ahead of the sheet the user filled in, and picking
    // blindly the first table just returned "no records found".
    for (final sheet in workbook.tables.values) {
      final rows = sheet.rows
          .map((row) => row.map((cell) => _cellText(cell?.value)).toList())
          .where((row) => row.any((cell) => cell.trim().isNotEmpty))
          .toList();
      if (rows.isEmpty) continue;
      final headers = rows.first.map(normalizeHeader).toList();
      return _maps(headers, rows.skip(1));
    }
    return [];
  }

  static String _cellText(CellValue? value) => switch (value) {
        null => '',
        TextCellValue() => value.value.toString(),
        FormulaCellValue() => value.formula.toString(),
        IntCellValue() => value.value.toString(),
        DoubleCellValue() => value.value.toString(),
        BoolCellValue() => value.value ? 'true' : 'false',
        DateCellValue() =>
          value.asDateTimeLocal().toIso8601String().split('T').first,
        DateTimeCellValue() => value.asDateTimeLocal().toIso8601String(),
        TimeCellValue() => value.asDuration().toString(),
      };

  static String normalizeHeader(String value) => value
      .replaceAll('\uFEFF', '')
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');

  static List<Map<String, String>> _maps(
    List<String> headers,
    Iterable<List<String>> rows,
  ) {
    final output = <Map<String, String>>[];
    for (final row in rows) {
      final mapped = <String, String>{};
      var hasValue = false;
      for (var i = 0; i < headers.length; i++) {
        if (headers[i].isEmpty) continue;
        final value = i < row.length ? row[i].trim() : '';
        mapped[headers[i]] = value;
        hasValue |= value.isNotEmpty;
      }
      if (hasValue) output.add(mapped);
    }
    return output;
  }
}
