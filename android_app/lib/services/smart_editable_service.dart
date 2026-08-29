import 'dart:io';
import 'dart:math' as math;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/custom_template.dart';

class OcrEditableBlock {
  final String text;
  final double x;
  final double y;
  final double width;
  final double height;
  final bool isBengali;

  OcrEditableBlock({
    required this.text,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.isBengali,
  });
}

class SmartEditableService {
  static Future<List<OcrEditableBlock>> extractFromImage(
    String imagePath,
    double pageWidthPoints,
    double pageHeightPoints,
  ) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final result = await textRecognizer.processImage(inputImage);
      final blocks = <OcrEditableBlock>[];

      final file = File(imagePath);
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      final imgW = decoded?.width ?? 1000;
      final imgH = decoded?.height ?? 1000;

      for (final block in result.blocks) {
        for (final line in block.lines) {
          final rect = line.boundingBox;
          final text = line.text.trim();
          if (text.isEmpty || text.length < 2) continue;

          final isBengali = RegExp(r'[\u0980-\u09FF]').hasMatch(text);
          final x = (rect.left / imgW).clamp(0.0, 0.95);
          final y = (rect.top / imgH).clamp(0.0, 0.95);
          final w = (rect.width / imgW).clamp(0.02, 0.9);
          final h = (rect.height / imgH).clamp(0.02, 0.3);

          blocks.add(OcrEditableBlock(
            text: text,
            x: x,
            y: y,
            width: w,
            height: h,
            isBengali: isBengali,
          ));
        }
      }

      return _deduplicate(blocks);
    } finally {
      textRecognizer.close();
    }
  }

  static List<OcrEditableBlock> _deduplicate(List<OcrEditableBlock> blocks) {
    final result = <OcrEditableBlock>[];
    for (final b in blocks) {
      bool overlap = false;
      for (int j = 0; j < result.length; j++) {
        final existing = result[j];
        final dx = (b.x - existing.x).abs();
        final dy = (b.y - existing.y).abs();
        if (dx < 0.02 && dy < 0.02) {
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

      final extractor = PdfTextExtractor(doc);
      final lines = extractor.extractTextLines(
          startPageIndex: pageIndex, endPageIndex: pageIndex);

      final blocks = <OcrEditableBlock>[];
      for (final line in lines) {
        final text = line.text.trim();
        if (text.isEmpty || text.length < 2) continue;

        final bounds = line.bounds;
        final isBengali = RegExp(r'[\u0980-\u09FF]').hasMatch(text);

        final x = (bounds.left / pageWidthPoints).clamp(0.0, 0.95);
        final y = ((pageHeightPoints - bounds.top - bounds.height) /
                pageHeightPoints)
            .clamp(0.0, 0.95);
        final w = (bounds.width / pageWidthPoints).clamp(0.02, 0.9);
        final h = (bounds.height / pageHeightPoints).clamp(0.02, 0.2);

        blocks.add(OcrEditableBlock(
          text: text,
          x: x,
          y: y,
          width: w,
          height: h,
          isBengali: isBengali,
        ));
      }

      doc.dispose();
      return blocks;
    } catch (_) {
      return [];
    }
  }

  static List<StudioElement> blocksToElements(
    List<OcrEditableBlock> blocks,
  ) {
    final elements = <StudioElement>[];
    for (int i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      final element = StudioElement.create(StudioElementType.text, i + 1);

      final key = b.text
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9\u0980-\u09FF]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      element.keyName = key.isEmpty ? 'field_${i + 1}' : '${key}_${i + 1}';
      element.label =
          b.text.length > 40 ? '${b.text.substring(0, 40)}…' : b.text;
      element.defaultValue = b.text;
      // Perfect replica exact positions
      element.x = b.x.clamp(0.0, 0.95);
      element.y = b.y.clamp(0.0, 0.95);
      element.width = b.width.clamp(0.02, 0.95);
      element.height = math.max(b.height, 0.035);
      element.fontFamily = b.isBengali ? 'bengali' : 'sans';
      // Bangla needs larger font for perfect replica
      final baseSize = b.isBengali
          ? (b.height * 841.89 * 0.85).clamp(9.0, 28.0)
          : (b.height * 841.89 * 0.75).clamp(7.0, 24.0);
      element.fontSize = baseSize;
      element.alignment = StudioTextAlignment.left;
      element.autoFit = true;
      final trimmed = b.text.trim();
      if (trimmed.endsWith(':') || trimmed.endsWith('ঃ')) {
        element.bold = true;
      }

      elements.add(element);
    }
    return elements;
  }
}
