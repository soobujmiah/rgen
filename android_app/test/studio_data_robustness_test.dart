import 'dart:convert';
import 'dart:io';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rgen_app/models/certificate_model.dart';
import 'package:rgen_app/services/spreadsheet_template_service.dart';
import 'package:rgen_app/services/studio_data_service.dart';

/// ====================================================================
///  Spreadsheet import robustness (blank rows, extra sheets, dates)
/// ====================================================================
void main() {
  group('CSV import', () {
    test('skips blank leading lines before the header', () {
      const raw = '\n\nstudent_name,roll\nAmina,12\n';
      final rows = StudioDataService.parseCsvContent(raw);
      expect(rows, hasLength(1));
      expect(rows.first['student_name'], 'Amina');
      expect(rows.first['roll'], '12');
    });

    test('returns nothing for an empty file', () {
      expect(StudioDataService.parseCsvContent(''), isEmpty);
      expect(StudioDataService.parseCsvContent('\n\n'), isEmpty);
    });
  });

  group('XLSX import', () {
    test('reads the first sheet that actually contains data', () async {
      final workbook = Excel.createExcel(); // "Sheet1" stays empty
      final sheet = workbook['Data'];
      sheet.appendRow([
        TextCellValue('student_name'),
        TextCellValue('from_date'),
      ]);
      sheet.appendRow([
        TextCellValue('Amina'),
        TextCellValue('02/05/2026'),
      ]);

      final dir = await Directory.systemTemp.createTemp('rgen_xlsx_');
      final file = File('${dir.path}/import.xlsx');
      await file.writeAsBytes(workbook.encode()!);

      final rows = await StudioDataService.readRows(file.path);
      expect(rows, hasLength(1));
      expect(rows.first['student_name'], 'Amina');
      expect(rows.first['from_date'], '02/05/2026');

      await dir.delete(recursive: true);
    });

    test('a real Excel date cell still prints a zero-padded date', () async {
      final workbook = Excel.createExcel();
      final sheet = workbook['Data'];
      sheet.appendRow([
        TextCellValue('student_name'),
        TextCellValue('from_date'),
      ]);
      sheet.appendRow([
        TextCellValue('Amina'),
        DateCellValue(year: 2026, month: 5, day: 2),
      ]);

      final dir = await Directory.systemTemp.createTemp('rgen_xlsx_date_');
      final file = File('${dir.path}/import.xlsx');
      await file.writeAsBytes(workbook.encode()!);

      final rows = await StudioDataService.readRows(file.path);
      expect(rows, hasLength(1));

      // The reader hands back ISO; the model turns it into the printed format.
      final cert = CertificateModel.fromMap(rows.first);
      expect(cert.fromDate, '02-05-2026');

      await dir.delete(recursive: true);
    });

    test('date columns in the exported template are formatted as text', () async {
      final bytes = SpreadsheetTemplateService.buildXlsxBytes(
        sheetName: 'cert',
        headers: const ['student_name', 'from_date'],
        rows: const [
          ['Amina', '02/05/2026'],
        ],
        dateColumns: const {'from_date'},
      );

      // Values are stored as literal text...
      final decoded = Excel.decodeBytes(bytes);
      final sheet = decoded.tables.values.first;
      final dateCell = sheet.rows[1][1]!;
      expect((dateCell.value as TextCellValue).value.toString(), '02/05/2026');
      // ...and the column carries the '@' (Text) number format, which is what
      // stops Excel from rewriting `02/05/2026` into `2/5/2026` while editing.
      expect(dateCell.cellStyle?.numberFormat.formatCode, '@');
      final nameCell = sheet.rows[1][0]!;
      expect(nameCell.cellStyle?.numberFormat.formatCode, isNot('@'));

      // The full import path still yields a zero-padded certificate date.
      final dir = await Directory.systemTemp.createTemp('rgen_xlsx_text_');
      final file = File('${dir.path}/template.xlsx');
      await file.writeAsBytes(bytes);
      final rows = await StudioDataService.readRows(file.path);
      expect(rows, hasLength(1));
      expect(CertificateModel.fromMap(rows.first).fromDate, '02-05-2026');
      await dir.delete(recursive: true);
    });
  });
}
