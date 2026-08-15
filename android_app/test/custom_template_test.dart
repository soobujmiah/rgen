import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'package:rgen_app/models/custom_template.dart';
import 'package:rgen_app/services/custom_pdf_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('serial fields preserve prefix and pad to configured width', () {
    final serial = StudioElement.create(StudioElementType.serial, 1)
      ..serialPrefix = 'SL- '
      ..serialDigits = 4
      ..serialStart = 1;

    expect(serial.resolveValue(const {}), 'SL- 0001');
    expect(serial.resolveValue(const {}, batchIndex: 13), 'SL- 0014');
    expect(serial.resolveValue(const {'serial_1': '14'}), 'SL- 0014');
  });

  test('patterns interpolate other spreadsheet fields', () {
    final field = StudioElement.create(StudioElementType.text, 1)
      ..keyName = 'reference'
      ..pattern = 'Ref: {registration_no} / {roll}';
    expect(
      field.resolveValue(const {
        'registration_no': '11503',
        'roll': '24901721',
      }),
      'Ref: 11503 / 24901721',
    );
  });

  test('template JSON round-trip retains pages, layers and styling', () {
    final now = DateTime(2026, 8, 15);
    final text = StudioElement.create(StudioElementType.text, 1)
      ..keyName = 'student_name'
      ..fontFamily = 'bengali'
      ..bold = true
      ..rotation = 12;
    final template = CustomTemplate(
      id: 'demo',
      name: 'Demo',
      createdAt: now,
      updatedAt: now,
      pages: [
        StudioPage(
          id: 'page_1',
          backgroundType: StudioBackgroundType.blank,
          elements: [text],
        ),
      ],
    );

    final restored = CustomTemplate.fromJson(template.toJson());
    expect(restored.pages, hasLength(1));
    expect(restored.dataFields.single.keyName, 'student_name');
    expect(restored.pages.single.elements.single.fontFamily, 'bengali');
    expect(restored.pages.single.elements.single.bold, isTrue);
    expect(restored.pages.single.elements.single.rotation, 12);
  });

  test(
    'vector renderer creates a readable PDF with custom serial and QR',
    () async {
      final serial = StudioElement.create(StudioElementType.serial, 1)
        ..x = 0.1
        ..y = 0.1
        ..width = 0.4
        ..height = 0.08
        ..serialStart = 14;
      final qr = StudioElement.create(StudioElementType.qrCode, 2)
        ..x = 0.1
        ..y = 0.25
        ..width = 0.2
        ..height = 0.2
        ..defaultValue = 'https://rgen.local/test';
      final now = DateTime.now();
      final template = CustomTemplate(
        id: 'render',
        name: 'Render Test',
        createdAt: now,
        updatedAt: now,
        pages: [
          StudioPage(
            id: 'p1',
            backgroundType: StudioBackgroundType.blank,
            elements: [serial, qr],
          ),
        ],
      );

      final bytes = await CustomPdfService.render(template, const {});
      expect(bytes.length, greaterThan(5000));
      final document = PdfDocument(inputBytes: bytes);
      final text = PdfTextExtractor(document).extractText();
      expect(text, contains('SL- 0014'));
      document.dispose();
    },
  );
}
