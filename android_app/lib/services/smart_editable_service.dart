import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/custom_template.dart';
import 'studio_ocr_service.dart';

class OcrEditableBlock {
  final String text;
  final double x;
  final double y;
  final double width;
  final double height;
  final bool isBengali;
  final double? fontSize;
  final String fontFamily;
  final bool bold;
  final bool italic;
  final bool underline;

  const OcrEditableBlock({
    required this.text,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.isBengali,
    this.fontSize,
    this.fontFamily = '',
    this.bold = false,
    this.italic = false,
    this.underline = false,
  });
}

class SmartEditableService {
  static Future<List<OcrEditableBlock>> extractFromImage(
    String imagePath,
    double pageWidthPoints,
    double pageHeightPoints,
  ) async {
    final file = File(imagePath);
    if (!await file.exists()) return [];
    final bytes = await file.readAsBytes();
    final decoded = img.decodeImage(bytes);
    final imgW = (decoded?.width ?? 1000).toDouble();
    final imgH = (decoded?.height ?? 1000).toDouble();

    final ocrBoxes = await StudioOcrService.extractLineBoxes(
      imagePath,
      english: true,
      bengali: true,
    );

    final blocks = <OcrEditableBlock>[];
    for (final box in ocrBoxes) {
      final text = box.text.trim();
      if (text.length < 2) continue;

      final x = (box.left / imgW).clamp(0.0, 0.96).toDouble();
      final y = (box.top / imgH).clamp(0.0, 0.96).toDouble();
      final w = (box.width / imgW).clamp(0.02, 0.95).toDouble();
      final h = (box.height / imgH).clamp(0.015, 0.30).toDouble();

      blocks.add(
        OcrEditableBlock(
          text: text,
          x: x,
          y: y,
          width: w,
          height: h,
          isBengali: box.isBengali,
          fontSize: (h * pageHeightPoints * (box.isBengali ? 0.80 : 0.72))
              .clamp(7.0, 36.0)
              .toDouble(),
          fontFamily: box.isBengali ? 'bengali' : 'sans',
        ),
      );
    }

    return _deduplicate(blocks);
  }

  static List<OcrEditableBlock> _deduplicate(List<OcrEditableBlock> blocks) {
    final result = <OcrEditableBlock>[];
    for (final b in blocks) {
      var overlap = false;
      for (var j = 0; j < result.length; j++) {
        final existing = result[j];
        final dx = (b.x - existing.x).abs();
        final dy = (b.y - existing.y).abs();
        if (dx < 0.02 && dy < 0.015) {
          overlap = true;
          if (b.text.length > existing.text.length) {
            result[j] = b;
          }
          break;
        }
      }
      if (!overlap) result.add(b);
    }
    return result;
  }

  static Future<List<OcrEditableBlock>> extractFromPdf(
    String pdfPath,
    int pageIndex,
    double pageWidthPoints,
    double pageHeightPoints,
  ) async {
    try {
      final bytes = await File(pdfPath).readAsBytes();
      final doc = PdfDocument(inputBytes: bytes);
      if (pageIndex >= doc.pages.count) {
        doc.dispose();
        return [];
      }

      final page = doc.pages[pageIndex];
      final actualW = pageWidthPoints > 0 ? pageWidthPoints : page.size.width;
      final actualH =
          pageHeightPoints > 0 ? pageHeightPoints : page.size.height;

      final extractor = PdfTextExtractor(doc);
      final lines = extractor.extractTextLines(
        startPageIndex: pageIndex,
        endPageIndex: pageIndex,
      );

      final blocks = <OcrEditableBlock>[];
      for (final line in lines) {
        final text = line.text.trim();
        if (text.length < 2) continue;

        final bounds = line.bounds;
        final isBengali = StudioOcrService.hasBengali(text);

        // Syncfusion TextLine.bounds already uses a top-left origin matching
        // PdfGraphics coordinates: bounds.top = 0 at the top of the page.
        final x = (bounds.left / actualW).clamp(0.0, 0.96).toDouble();
        final y = (bounds.top / actualH).clamp(0.0, 0.96).toDouble();
        final w = (bounds.width / actualW).clamp(0.02, 0.96).toDouble();
        final h = (bounds.height / actualH).clamp(0.015, 0.25).toDouble();

        final fontLower = line.fontName.toLowerCase();
        final isSerif =
            fontLower.contains('serif') || fontLower.contains('times');
        final styles = line.fontStyle;
        final bold =
            styles.contains(PdfFontStyle.bold) || fontLower.contains('bold');
        final italic =
            styles.contains(PdfFontStyle.italic) ||
            fontLower.contains('italic') ||
            fontLower.contains('oblique');
        final underline = styles.contains(PdfFontStyle.underline);

        blocks.add(
          OcrEditableBlock(
            text: text,
            x: x,
            y: y,
            width: w,
            height: h,
            isBengali: isBengali,
            fontSize: line.fontSize > 0 ? line.fontSize : null,
            fontFamily: isBengali ? 'bengali' : (isSerif ? 'serif' : 'sans'),
            bold: bold,
            italic: italic,
            underline: underline,
          ),
        );
      }

      doc.dispose();
      return blocks;
    } catch (_) {
      return [];
    }
  }

  static List<StudioElement> blocksToElements(
    List<OcrEditableBlock> blocks, {
    double pageHeightPoints = 841.89,
  }) {
    final elements = <StudioElement>[];
    final usedKeys = <String>{};

    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      final element = StudioElement.create(StudioElementType.text, i + 1);

      var baseKey = b.text
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      if (baseKey.length > 28) baseKey = baseKey.substring(0, 28);
      baseKey = baseKey.replaceAll(RegExp(r'_+$'), '');
      if (baseKey.isEmpty) baseKey = 'field_${i + 1}';
      var uniqueKey = baseKey;
      var suffix = 2;
      while (!usedKeys.add(uniqueKey)) {
        uniqueKey = '${baseKey}_$suffix';
        suffix++;
      }

      element.keyName = uniqueKey;
      element.label =
          b.text.length > 40 ? '${b.text.substring(0, 40)}…' : b.text;
      element.defaultValue = b.text;
      element.x = b.x.clamp(0.0, 0.96).toDouble();
      element.y = b.y.clamp(0.0, 0.96).toDouble();
      element.width = b.width.clamp(0.02, 0.96).toDouble();
      element.height = math.max(b.height, 0.028);
      element.fontFamily = b.fontFamily.isNotEmpty
          ? b.fontFamily
          : (b.isBengali ? 'bengali' : 'sans');

      final rawFontSize = b.fontSize ??
          (b.height *
              pageHeightPoints *
              (b.isBengali ? 0.82 : 0.74));
      element.fontSize = rawFontSize.clamp(6.0, 42.0).toDouble();
      element.minFontSize = math.min(7.0, element.fontSize);
      element.bold =
          b.bold || b.text.trim().endsWith(':') || b.text.trim().endsWith('ঃ');
      element.italic = b.italic;
      element.underline = b.underline;
      element.alignment = StudioTextAlignment.left;
      element.autoFit = true;

      elements.add(element);
    }
    return elements;
  }
}
