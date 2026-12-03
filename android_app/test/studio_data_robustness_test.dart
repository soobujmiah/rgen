import 'dart:convert';
import 'dart:io';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rgen_app/models/certificate_model.dart';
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

    test('XLSX template keeps date columns as text', () async {
      final workbook = Excel.createExcel();
      final sheet = workbook['Data'];
      sheet.appendRow([TextCellValue('from_date')]);
      sheet.appendRow([TextCellValue('02/05/2026')]);
      final encoded = utf8.decode(workbook.encode()!, allowMalformed: true);
      // Sanity check that the package stores the literal string, not a serial.
      expect(encoded.contains('02/05/2026'), isTrue);
    });
  });
}
