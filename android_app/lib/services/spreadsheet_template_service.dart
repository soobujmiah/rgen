import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';

import '../models/certificate_model.dart';
import '../models/custom_template.dart';
import '../models/testimonial_model.dart';
import 'storage_service.dart';

/// Specification describing a downloadable CSV / XLSX template for any generator.
class CsvTemplateSpec {
  final String title;
  final String description;
  final String baseFilename;
  final String subfolder;
  final List<String> headers;
  final List<List<String>> sampleRows;
  final Map<String, String> columnHints;

  /// Headers whose cells must stay text in Excel.
  ///
  /// Excel silently converts `02/05/2026` to the serial date `2/5/2026` when a
  /// cell is typed while the column is "General". Formatting these columns as
  /// Text (`@`) in the exported workbook keeps the leading zero, so the
  /// certificate never prints `2/05/2026`.
  final Set<String> dateColumns;

  const CsvTemplateSpec({
    required this.title,
    required this.description,
    required this.baseFilename,
    required this.subfolder,
    required this.headers,
    required this.sampleRows,
    this.columnHints = const {},
    this.dateColumns = const {},
  });

  List<List<String>> rowsFor({required bool includeSampleRows}) {
    if (!includeSampleRows || sampleRows.isEmpty) {
      return [headers];
    }
    return [headers, ...sampleRows];
  }
}

enum SpreadsheetFormat { csv, xlsx }

extension SpreadsheetFormatInfo on SpreadsheetFormat {
  String get extension => this == SpreadsheetFormat.csv ? 'csv' : 'xlsx';
  String get label => this == SpreadsheetFormat.csv ? 'CSV (.csv)' : 'Excel (.xlsx)';
}

/// Builds and saves RFC-4180 CSV (UTF-8 + optional BOM) and XLSX spreadsheet
/// templates for Certificate, Testimonial, Class Routine, and Custom Studio.
class SpreadsheetTemplateService {
  /// Encodes [headers] and optional [rows] into UTF-8 CSV bytes.
  ///
  /// Including the UTF-8 BOM ensures Excel on desktop/mobile renders Bengali
  /// and Unicode text cleanly without garbling.
  static Uint8List buildCsvBytes({
    required List<String> headers,
    List<List<String>> rows = const [],
    bool includeBom = true,
  }) {
    final table = <List<dynamic>>[headers, ...rows];
    final csvText = const ListToCsvConverter().convert(table);
    final payload = utf8.encode(csvText);
    if (!includeBom) return Uint8List.fromList(payload);
    return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...payload]);
  }

  /// Encodes [headers] and optional [rows] into an `.xlsx` Excel workbook.
  static Uint8List buildXlsxBytes({
    required String sheetName,
    required List<String> headers,
    List<List<String>> rows = const [],
    Set<String> dateColumns = const {},
  }) {
    final workbook = Excel.createExcel();
    final targetName = workbook.getDefaultSheet() ?? 'Sheet1';
    final sheet = workbook[targetName];

    final headerStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.black,
      backgroundColorHex: ExcelColor.indigo50,
    );

    for (var col = 0; col < headers.length; col++) {
      final cell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0),
      );
      cell.value = TextCellValue(headers[col]);
      cell.cellStyle = headerStyle;
    }

    // Text number format ('@') on date columns stops Excel from re-parsing
    // `02/05/2026` into `2/5/2026` while the user edits the template.
    final textStyle = CellStyle(
      fontColorHex: ExcelColor.black,
      numberFormat: NumFormat.standard_49,
    );
    final textColumnIndexes = <int>[
      for (var col = 0; col < headers.length; col++)
        if (dateColumns.contains(headers[col])) col,
    ];

    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      for (var col = 0; col < headers.length; col++) {
        final value = col < row.length ? row[col] : '';
        final cell = sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: r + 1));
        cell.value = TextCellValue(value);
        if (textColumnIndexes.contains(col)) {
          cell.cellStyle = textStyle;
        }
      }
    }

    final encoded = workbook.encode();
    if (encoded == null) {
      throw StateError('Failed to encode XLSX template.');
    }
    return Uint8List.fromList(encoded);
  }

  static Uint8List buildBytes(
    CsvTemplateSpec spec, {
    required SpreadsheetFormat format,
    required bool includeSampleRows,
  }) {
    final rows = includeSampleRows ? spec.sampleRows : const <List<String>>[];
    if (format == SpreadsheetFormat.csv) {
      return buildCsvBytes(headers: spec.headers, rows: rows);
    }
    return buildXlsxBytes(
      sheetName: spec.baseFilename,
      headers: spec.headers,
      rows: rows,
      dateColumns: spec.dateColumns,
    );
  }

  static String suggestedFilename(
    CsvTemplateSpec spec, {
    required SpreadsheetFormat format,
    required bool includeSampleRows,
  }) {
    final suffix = includeSampleRows ? 'sample_template' : 'blank_template';
    return '${spec.baseFilename}_$suffix.${format.extension}';
  }

  static Future<String?> saveTemplate(
    CsvTemplateSpec spec, {
    required SpreadsheetFormat format,
    required bool includeSampleRows,
  }) async {
    final bytes = buildBytes(
      spec,
      format: format,
      includeSampleRows: includeSampleRows,
    );
    final filename = suggestedFilename(
      spec,
      format: format,
      includeSampleRows: includeSampleRows,
    );
    return StorageService.saveBytes(
      bytes: bytes,
      filename: filename,
      subfolder: spec.subfolder,
    );
  }

  static CsvTemplateSpec certificateSpec({CertificateModel? currentRow}) {
    final samples = <List<String>>[
      if (currentRow != null && currentRow.studentName.trim().isNotEmpty)
        CertificateModel.csvColumns
            .map((col) => currentRow.toMap()[col] ?? '')
            .toList(),
      ...CertificateModel.sampleCsvRows,
    ];
    return CsvTemplateSpec(
      title: 'Certificate CSV / Excel Template',
      description:
          'Fill one student per row. Upload directly into Certificate Bulk CSV Inside or Bulk CSV Generator.',
      baseFilename: 'certificate',
      subfolder: 'templates',
      headers: CertificateModel.csvColumns,
      sampleRows: samples,
      columnHints: CertificateModel.csvColumnHints,
      dateColumns: const {'from_date', 'to_date', 'date'},
    );
  }

  static CsvTemplateSpec testimonialSpec({TestimonialModel? currentRow}) {
    final samples = <List<String>>[
      if (currentRow != null && currentRow.name.trim().isNotEmpty)
        TestimonialModel.csvColumns
            .map((col) => currentRow.toMap()[col] ?? '')
            .toList(),
      ...TestimonialModel.sampleCsvRows,
    ];
    return CsvTemplateSpec(
      title: 'Testimonial CSV / Excel Template',
      description:
          'Fill one student per row using the 14 standard RCPI columns (compatible with CLI & mobile bulk).',
      baseFilename: 'testimonial',
      subfolder: 'templates',
      headers: TestimonialModel.csvColumns,
      sampleRows: samples,
      columnHints: TestimonialModel.csvColumnHints,
      dateColumns: const {'issue_date'},
    );
  }

  static CsvTemplateSpec customTemplateSpec(CustomTemplate template) {
    final fields = template.dataFields;
    final headers = fields.map((f) => f.keyName).toList();
    final hints = <String, String>{};
    final sampleRow1 = <String>[];
    final sampleRow2 = <String>[];

    for (final f in fields) {
      final typeLabel = f.type.label;
      final req = f.required ? 'Required' : 'Optional';
      final patternInfo = f.pattern.isNotEmpty ? ' • Pattern: ${f.pattern}' : '';
      hints[f.keyName] = '$typeLabel ($req) — ${f.label}$patternInfo';

      sampleRow1.add(_sampleValueForField(f, 0));
      sampleRow2.add(_sampleValueForField(f, 1));
    }

    final safeName = template.name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');

    return CsvTemplateSpec(
      title: '${template.name} — CSV / Excel Template',
      description:
          'Columns match every data field in your custom template. Upload to Generate Batch.',
      baseFilename: safeName.isEmpty ? 'custom_template' : safeName,
      subfolder: 'templates',
      headers: headers,
      sampleRows: headers.isEmpty ? const [] : [sampleRow1, sampleRow2],
      columnHints: hints,
      dateColumns: {
        for (final f in fields)
          if (f.type == StudioElementType.date) f.keyName,
      },
    );
  }

  static String _sampleValueForField(StudioElement field, int rowIndex) {
    if (field.type == StudioElementType.serial) {
      return (field.serialStart + rowIndex * field.serialIncrement).toString();
    }
    if (field.type == StudioElementType.checkbox) {
      return rowIndex == 0 ? 'true' : 'false';
    }
    if (field.type == StudioElementType.date) {
      return field.defaultValue.isNotEmpty
          ? field.defaultValue
          : field.resolveValue(const {});
    }
    if (field.type == StudioElementType.qrCode) {
      return field.defaultValue.isNotEmpty
          ? '${field.defaultValue}${rowIndex == 0 ? '' : '/${rowIndex + 1}'}'
          : 'https://rgen.local/verify/${rowIndex + 1}';
    }
    if (field.type == StudioElementType.barcode) {
      final base = int.tryParse(field.defaultValue) ?? 100001;
      return (base + rowIndex).toString().padLeft(12, '0');
    }
    if (field.type.isImageLike) {
      return field.assetPath.isNotEmpty
          ? field.assetPath
          : '/sdcard/Documents/rgen/assets/photo_${rowIndex + 1}.png';
    }
    if (field.defaultValue.isNotEmpty) {
      return rowIndex == 0
          ? field.defaultValue
          : '${field.defaultValue} ${rowIndex + 1}';
    }
    return 'Sample ${field.label} ${rowIndex + 1}';
  }
}
