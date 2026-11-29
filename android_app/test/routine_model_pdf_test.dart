import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'package:rgen_app/models/routine_model.dart';
import 'package:rgen_app/services/routine_pdf.dart';
import 'package:rgen_app/services/spreadsheet_template_service.dart';
import 'package:rgen_app/services/studio_data_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('RoutineModel JSON and CSV round-trip preserves class dates and slots', () {
    final model = RoutineModel.defaultTemplate(publishingDate: '29/11/2026');
    expect(model.matchesOfficialHeaderAndFooter, isTrue);
    expect(model.matchesOfficialTable, isTrue);

    model.rows.first.classDate = '04/12/2026';
    expect(model.matchesOfficialTable, isTrue);

    model.rows.add(
      RoutineRow(
        id: 'sun',
        dayName: 'Sunday',
        classDate: '06/12/2026',
        cells: [
          RoutineCell(
            timeText: '09.00 am - 10.00 am',
            bodyLines: ['Anatomy Lab', 'Batch A'],
            statusText: 'Practical',
            statusColorArgb: 0xFF15803D,
          ),
        ],
      ),
    );
    model.syncRowCells();
    expect(model.matchesOfficialTable, isFalse);

    final restored = RoutineModel.fromJson(model.toJson());
    expect(restored.publishingDate, '29/11/2026');
    expect(restored.rows, hasLength(3));
    expect(restored.rows[0].classDate, '04/12/2026');
    expect(restored.rows[2].cells[0].statusText, 'Practical');

    final csvBytes = SpreadsheetTemplateService.buildCsvBytes(
      headers: restored.csvHeaders,
      rows: restored.toCsvRows(),
    );
    final importedRows = StudioDataService.parseCsvContent(utf8.decode(csvBytes));
    final target = RoutineModel.defaultTemplate();
    target.applyImportedRows(importedRows);
    expect(target.rows, hasLength(3));
    expect(target.rows[0].classDate, '04/12/2026');
    expect(target.rows[2].cells[0].bodyLines, ['Anatomy Lab', 'Batch A']);
  });

  test('RoutinePdfService preserves exact official PDF template design by default', () async {
    final model = RoutineModel.defaultTemplate(publishingDate: '29/11/2026');
    model.rows.first.classDate = '04/12/2026';

    final bytes = await RoutinePdfService.generateFromModel(model);
    expect(bytes.length, greaterThan(50000));

    final doc = PdfDocument(inputBytes: bytes);
    expect(doc.pages.count, 1);
    expect(doc.pages[0].size.width, closeTo(841.92, 1.5));
    expect(doc.pages[0].size.height, closeTo(594.96, 1.5));
    final extracted = PdfTextExtractor(doc).extractText();
    expect(extracted, contains('Publishing Date:'));
    expect(extracted, contains('29/11/2026'));
    expect(extracted, contains('04/12/2026'));
    doc.dispose();

    final legacyBytes = await RoutinePdfService.generatePdf('30/11/2026');
    final legacyDoc = PdfDocument(inputBytes: legacyBytes);
    expect(legacyDoc.pages.count, 1);
    final legacyText = PdfTextExtractor(legacyDoc).extractText();
    expect(legacyText, contains('30/11/2026'));
    legacyDoc.dispose();
  });

  test('RoutinePdfService supports multi-row custom routine schedules', () async {
    final model = RoutineModel.defaultTemplate(publishingDate: '29/11/2026');
    model.rows.first.classDate = '04/12/2026';
    model.rows[1].classDate = '05/12/2026';
    model.rows.addAll([
      RoutineRow(
        id: 'r3',
        dayName: 'Sunday',
        classDate: '06/12/2026',
        cells: [
          RoutineCell(
            timeText: '09.00 am - 10.00 am',
            bodyLines: ['Clinical Practice'],
            statusText: 'Class',
          ),
        ],
      ),
      RoutineRow(
        id: 'r4',
        dayName: 'Monday',
        classDate: '07/12/2026',
        cells: [
          RoutineCell(
            timeText: '10.00 am - 11.30 am',
            bodyLines: ['First Aid Exam'],
            statusText: 'Exam',
          ),
        ],
      ),
      RoutineRow(
        id: 'r5',
        dayName: 'Tuesday',
        classDate: '08/12/2026',
        cells: [
          RoutineCell(
            timeText: '11.00 am - 12.00 pm',
            bodyLines: ['Caregiver Viva'],
            statusText: 'Viva',
          ),
        ],
      ),
      RoutineRow(
        id: 'r6',
        dayName: 'Wednesday',
        classDate: '09/12/2026',
        cells: [
          RoutineCell(
            timeText: '02.00 pm - 03.00 pm',
            bodyLines: ['Ward Demo'],
            statusText: 'Practical',
          ),
        ],
      ),
      RoutineRow(
        id: 'r7',
        dayName: 'Thursday',
        classDate: '10/12/2026',
        cells: [
          RoutineCell(
            timeText: '10.00 am - 11.00 am',
            bodyLines: ['Review Class'],
            statusText: 'Class',
          ),
        ],
      ),
    ]);

    final bytes = await RoutinePdfService.generateFromModel(model);
    expect(bytes.length, greaterThan(5000));

    final doc = PdfDocument(inputBytes: bytes);
    expect(doc.pages.count, greaterThanOrEqualTo(1));
    expect(doc.pages[0].size.width, greaterThan(doc.pages[0].size.height));
    final text = PdfTextExtractor(doc).extractText();
    expect(text, contains('Rabeya Education Family'));
    expect(text, contains('29/11/2026'));
    expect(text, contains('04/12/2026'));
    expect(text, contains('First Aid Exam'));
    doc.dispose();
  });
}
