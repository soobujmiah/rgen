import 'dart:io';
import 'dart:ui' show Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'package:rgen_app/models/custom_template.dart';
import 'package:rgen_app/services/custom_pdf_service.dart';
import 'package:rgen_app/services/smart_editable_service.dart';
import 'package:rgen_app/services/studio_ocr_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('serial fields preserve prefix, suffix and pad to configured width', () {
    final serial = StudioElement.create(StudioElementType.serial, 1)
      ..serialPrefix = 'SL- '
      ..serialSuffix = '/26'
      ..serialDigits = 4
      ..serialStart = 1;

    expect(serial.resolveValue(const {}), 'SL- 0001/26');
    expect(serial.resolveValue(const {}, batchIndex: 13), 'SL- 0014/26');
    expect(serial.resolveValue(const {'serial_1': '14'}), 'SL- 0014/26');
  });

  test('textTransform & patterns transform resolved values', () {
    final upper = StudioElement.create(StudioElementType.text, 1)
      ..keyName = 'student_name'
      ..textTransform = StudioTextTransform.uppercase;
    expect(upper.resolveValue(const {'student_name': 'Jane Doe'}), 'JANE DOE');

    final title = StudioElement.create(StudioElementType.text, 2)
      ..keyName = 'title_text'
      ..textTransform = StudioTextTransform.titleCase;
    expect(title.resolveValue(const {'title_text': 'hello WORLD'}), 'Hello World');

    final field = StudioElement.create(StudioElementType.text, 3)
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

  test('template JSON round-trip retains pages, borders, typography & media flags', () {
    final now = DateTime(2026, 8, 15);
    final text = StudioElement.create(StudioElementType.text, 1)
      ..keyName = 'student_name'
      ..fontFamily = 'bengali'
      ..bold = true
      ..required = true
      ..rotation = 12
      ..lineHeight = 1.4
      ..letterSpacing = 1.5
      ..borderRadius = 8
      ..padding = 6
      ..verticalAlignment = StudioVerticalAlignment.top
      ..textTransform = StudioTextTransform.uppercase;

    final barcode = StudioElement.create(StudioElementType.barcode, 2)
      ..barcodeType = StudioBarcodeType.code39
      ..showBarcodeText = true;

    final photo = StudioElement.create(StudioElementType.photo, 3)
      ..circularClip = true
      ..imageFit = StudioImageFit.cover;

    final shape = StudioElement.create(StudioElementType.rectangle, 4)
      ..dashed = true
      ..borderRadius = 10;

    final cb = StudioElement.create(StudioElementType.checkbox, 5)
      ..checkboxStyle = StudioCheckboxStyle.solid;

    final template = CustomTemplate(
      id: 'demo',
      name: 'Demo',
      createdAt: now,
      updatedAt: now,
      pages: [
        StudioPage(
          id: 'page_1',
          backgroundType: StudioBackgroundType.blank,
          hideBackground: true,
          hideOriginalText: true,
          backgroundOpacity: 0.4,
          backgroundColorArgb: 0xFFFFFBEB,
          showPageBorder: true,
          pageBorderColorArgb: 0xFF1E3A8A,
          pageBorderWidth: 3.0,
          pageBorderMargin: 24.0,
          elements: [text, barcode, photo, shape, cb],
        ),
      ],
    );

    final restored = CustomTemplate.fromJson(template.toJson());
    expect(restored.pages, hasLength(1));
    final rp = restored.pages.single;
    expect(rp.hideBackground, isTrue);
    expect(rp.hideOriginalText, isTrue);
    expect(rp.backgroundOpacity, closeTo(0.4, 0.001));
    expect(rp.backgroundColorArgb, 0xFFFFFBEB);
    expect(rp.showPageBorder, isTrue);
    expect(rp.pageBorderWidth, closeTo(3.0, 0.001));
    expect(rp.pageBorderMargin, closeTo(24.0, 0.001));

    final rText = rp.elements[0];
    expect(rText.fontFamily, 'bengali');
    expect(rText.bold, isTrue);
    expect(rText.required, isTrue);
    expect(rText.rotation, 12);
    expect(rText.lineHeight, closeTo(1.4, 0.01));
    expect(rText.letterSpacing, closeTo(1.5, 0.01));
    expect(rText.borderRadius, closeTo(8, 0.01));
    expect(rText.padding, closeTo(6, 0.01));
    expect(rText.verticalAlignment, StudioVerticalAlignment.top);
    expect(rText.textTransform, StudioTextTransform.uppercase);

    expect(rp.elements[1].barcodeType, StudioBarcodeType.code39);
    expect(rp.elements[1].showBarcodeText, isTrue);
    expect(rp.elements[2].circularClip, isTrue);
    expect(rp.elements[2].imageFit, StudioImageFit.cover);
    expect(rp.elements[3].dashed, isTrue);
    expect(rp.elements[4].checkboxStyle, StudioCheckboxStyle.solid);
  });

  test(
    'vector renderer creates a readable PDF with custom serial, barcode label, checkbox, shapes & page border',
    () async {
      final serial = StudioElement.create(StudioElementType.serial, 1)
        ..x = 0.1
        ..y = 0.1
        ..width = 0.4
        ..height = 0.08
        ..serialStart = 14
        ..fillColorArgb = 0xFFE3F2FD
        ..borderWidth = 1.5
        ..borderRadius = 6
        ..padding = 4;
      final qr = StudioElement.create(StudioElementType.qrCode, 2)
        ..x = 0.1
        ..y = 0.25
        ..width = 0.2
        ..height = 0.2
        ..defaultValue = 'https://rgen.local/test';
      final bar = StudioElement.create(StudioElementType.barcode, 3)
        ..x = 0.35
        ..y = 0.25
        ..width = 0.45
        ..height = 0.12
        ..barcodeType = StudioBarcodeType.code128
        ..showBarcodeText = true
        ..defaultValue = 'RGEN-2026-01';
      final cb = StudioElement.create(StudioElementType.checkbox, 4)
        ..x = 0.1
        ..y = 0.5
        ..width = 0.06
        ..height = 0.06
        ..defaultValue = 'true'
        ..checkboxStyle = StudioCheckboxStyle.cross
        ..colorArgb = 0xFF15803D;
      final line = StudioElement.create(StudioElementType.line, 5)
        ..x = 0.1
        ..y = 0.62
        ..width = 0.6
        ..height = 0.01
        ..dashed = true;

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
            backgroundColorArgb: 0xFFFFFBEB,
            showPageBorder: true,
            pageBorderColorArgb: 0xFF1E3A8A,
            pageBorderWidth: 2.5,
            elements: [serial, qr, bar, cb, line],
          ),
        ],
      );

      final bytes = await CustomPdfService.render(template, const {});
      expect(bytes.length, greaterThan(5000));
      final document = PdfDocument(inputBytes: bytes);
      final text = PdfTextExtractor(document).extractText();
      expect(text, contains('SL- 0014'));
      expect(text, contains('RGEN-2026-01'));
      document.dispose();
    },
  );

  test(
    'renderBatchMerged combines multiple records into one multi-page PDF',
    () async {
      final nameEl = StudioElement.create(StudioElementType.text, 1)
        ..keyName = 'student_name'
        ..x = 0.1
        ..y = 0.1
        ..width = 0.7
        ..height = 0.1;
      final serialEl = StudioElement.create(StudioElementType.serial, 2)
        ..x = 0.1
        ..y = 0.25
        ..width = 0.5
        ..height = 0.08
        ..serialStart = 1;
      final now = DateTime.now();
      final template = CustomTemplate(
        id: 'batch',
        name: 'Batch',
        createdAt: now,
        updatedAt: now,
        pages: [
          StudioPage(
            id: 'p1',
            backgroundType: StudioBackgroundType.blank,
            elements: [nameEl, serialEl],
          ),
        ],
      );

      final merged = await CustomPdfService.renderBatchMerged(template, const [
        {'student_name': 'Record Alpha'},
        {'student_name': 'Record Beta'},
      ]);
      final doc = PdfDocument(inputBytes: merged);
      expect(doc.pages.count, 2);
      final page1 = PdfTextExtractor(
        doc,
      ).extractText(startPageIndex: 0, endPageIndex: 0);
      final page2 = PdfTextExtractor(
        doc,
      ).extractText(startPageIndex: 1, endPageIndex: 1);
      expect(page1, contains('Record Alpha'));
      expect(page1, contains('SL- 0001'));
      expect(page2, contains('Record Beta'));
      expect(page2, contains('SL- 0002'));
      doc.dispose();
    },
  );

  test(
    'SmartEditableService.extractFromPdf preserves top-down Y coordinates',
    () async {
      final doc = PdfDocument();
      doc.pageSettings.margins.all = 0;
      doc.pageSettings.size = const Size(595.28, 841.89);
      final page = doc.pages.add();
      final font = PdfStandardFont(PdfFontFamily.helvetica, 14);

      page.graphics.drawString(
        'TOP HEADER LINE',
        font,
        bounds: const Rect.fromLTWH(50, 40, 300, 30),
      );
      page.graphics.drawString(
        'BOTTOM FOOTER LINE',
        font,
        bounds: const Rect.fromLTWH(50, 760, 300, 30),
      );

      final dir = await Directory.systemTemp.createTemp('rgen_extract_');
      try {
        final pdfFile = File('${dir.path}/sample.pdf');
        await pdfFile.writeAsBytes(doc.saveSync(), flush: true);
        doc.dispose();

        final blocks = await SmartEditableService.extractFromPdf(
          pdfFile.path,
          0,
          595.28,
          841.89,
        );

        final top = blocks.firstWhere((b) => b.text.contains('TOP HEADER'));
        final bottom = blocks.firstWhere(
          (b) => b.text.contains('BOTTOM FOOTER'),
        );
        expect(top.y, lessThan(0.15));
        expect(bottom.y, greaterThan(0.80));
        expect(top.y, lessThan(bottom.y));
        expect(top.fontSize, closeTo(14.0, 1.0));
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );

  test('StudioOcrService parses bilingual HOCR lines and merges boxes', () {
    const hocr = '''
<div class='ocr_page' title='bbox 0 0 1000 1400'>
  <p class='ocr_par'>
    <span class='ocr_line' id='line_1' title="bbox 100 120 700 170; baseline 0 0">
      <span class='ocrx_word' title='bbox 100 120 350 170'>Official</span>
      <span class='ocrx_word' title='bbox 370 120 700 170'>Header</span>
    </span>
    <span class='ocr_line' id='line_2' title="bbox 100 240 820 300; baseline 0 0">
      <span class='ocrx_word' title='bbox 100 240 420 300'>বিঃ দ্রঃ</span>
      <span class='ocrx_word' title='bbox 440 240 820 300'>রুটিন</span>
    </span>
  </p>
</div>
''';

    final parsed = StudioOcrService.parseHocrLines(hocr, scaleX: 2.0, scaleY: 2.0);
    expect(parsed, hasLength(2));
    expect(parsed[0].text, 'Official Header');
    expect(parsed[0].left, closeTo(50, 0.1));
    expect(parsed[0].top, closeTo(60, 0.1));
    expect(parsed[0].isBengali, isFalse);

    expect(parsed[1].text, 'বিঃ দ্রঃ রুটিন');
    expect(parsed[1].isBengali, isTrue);

    final merged = StudioOcrService.mergeOcrBoxes(
      mlKitBoxes: const [
        OcrBox(
          text: 'Official Header!',
          left: 50,
          top: 60,
          width: 300,
          height: 25,
          isBengali: false,
        ),
      ],
      tesseractBoxes: parsed,
    );
    expect(merged, hasLength(2));
    expect(merged[0].text, 'Official Header!');
    expect(merged[1].text, 'বিঃ দ্রঃ রুটিন');
  });
}
