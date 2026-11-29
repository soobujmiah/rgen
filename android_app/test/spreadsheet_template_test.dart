import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:rgen_app/models/certificate_model.dart';
import 'package:rgen_app/models/custom_template.dart';
import 'package:rgen_app/models/testimonial_model.dart';
import 'package:rgen_app/services/spreadsheet_template_service.dart';
import 'package:rgen_app/services/studio_data_service.dart';

void main() {
  test('StudioDataService.parseCsvContent handles BOM, CRLF, CR, and quotes', () {
    const raw =
        '\uFEFFsl_no,student_name,placement\r'
        '01/26,"Amina, Begum","Emergency, Indoor & Outdoor"\r\n'
        '02/26,Rahim Mia,Dhaka Medical\r\n';
    final rows = StudioDataService.parseCsvContent(raw);
    expect(rows, hasLength(2));
    expect(rows[0]['sl_no'], '01/26');
    expect(rows[0]['student_name'], 'Amina, Begum');
    expect(rows[0]['placement'], 'Emergency, Indoor & Outdoor');
    expect(rows[1]['placement'], 'Dhaka Medical');
  });

  test('Certificate CSV & XLSX templates round-trip through StudioDataService', () async {
    final spec = SpreadsheetTemplateService.certificateSpec();
    final csvBytes = SpreadsheetTemplateService.buildBytes(
      spec,
      format: SpreadsheetFormat.csv,
      includeSampleRows: true,
    );
    final csvText = utf8.decode(csvBytes);
    final parsedCsv = StudioDataService.parseCsvContent(csvText);
    expect(parsedCsv, hasLength(CertificateModel.sampleCsvRows.length));
    expect(parsedCsv.first.keys.toSet(), containsAll(CertificateModel.csvColumns));

    final cert = CertificateModel.fromMap(parsedCsv.first);
    expect(cert.studentName, isNotEmpty);
    expect(cert.toMap()['sl_no'], cert.slNo);

    final xlsxBytes = SpreadsheetTemplateService.buildBytes(
      spec,
      format: SpreadsheetFormat.xlsx,
      includeSampleRows: true,
    );
    final dir = await Directory.systemTemp.createTemp('rgen_cert_xlsx_');
    try {
      final file = File('${dir.path}/cert_template.xlsx');
      await file.writeAsBytes(xlsxBytes, flush: true);
      final parsedXlsx = await StudioDataService.readRows(file.path);
      expect(parsedXlsx, hasLength(CertificateModel.sampleCsvRows.length));
      expect(parsedXlsx.first['student_name'], parsedCsv.first['student_name']);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('Testimonial CSV & XLSX templates round-trip through StudioDataService', () async {
    final spec = SpreadsheetTemplateService.testimonialSpec();
    final csvBytes = SpreadsheetTemplateService.buildBytes(
      spec,
      format: SpreadsheetFormat.csv,
      includeSampleRows: true,
    );
    final parsedCsv = StudioDataService.parseCsvContent(utf8.decode(csvBytes));
    expect(parsedCsv, hasLength(TestimonialModel.sampleCsvRows.length));
    expect(parsedCsv.first.keys.toSet(), containsAll(TestimonialModel.csvColumns));

    final model = TestimonialModel.fromMap(parsedCsv.first);
    expect(model.name, isNotEmpty);
    expect(model.registrationNo, isNotEmpty);
    expect(model.formattedSlNo, 'SL- 0001');

    final xlsxBytes = SpreadsheetTemplateService.buildBytes(
      spec,
      format: SpreadsheetFormat.xlsx,
      includeSampleRows: true,
    );
    final dir = await Directory.systemTemp.createTemp('rgen_test_xlsx_');
    try {
      final file = File('${dir.path}/testimonial_template.xlsx');
      await file.writeAsBytes(xlsxBytes, flush: true);
      final parsedXlsx = await StudioDataService.readRows(file.path);
      expect(parsedXlsx, hasLength(TestimonialModel.sampleCsvRows.length));
      expect(parsedXlsx.first['name'], parsedCsv.first['name']);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('Custom template spreadsheet spec matches template data fields', () {
    final now = DateTime.now();
    final template = CustomTemplate(
      id: 'c1',
      name: 'ID Card',
      createdAt: now,
      updatedAt: now,
      pages: [
        StudioPage(
          id: 'p1',
          backgroundType: StudioBackgroundType.blank,
          elements: [
            StudioElement.create(StudioElementType.serial, 1)
              ..keyName = 'id_no'
              ..serialStart = 101,
            StudioElement.create(StudioElementType.text, 2)
              ..keyName = 'student_name'
              ..defaultValue = 'Tariq',
            StudioElement.create(StudioElementType.checkbox, 3)
              ..keyName = 'verified',
          ],
        ),
      ],
    );
    final spec = SpreadsheetTemplateService.customTemplateSpec(template);
    expect(spec.headers, ['id_no', 'student_name', 'verified']);
    expect(spec.sampleRows, hasLength(2));
    expect(spec.sampleRows[0][0], '101');
    expect(spec.sampleRows[1][0], '102');
    expect(spec.sampleRows[0][2], 'true');
  });
}
