import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/custom_template.dart';

/// Smart Editable Service — makes existing PDF/image text truly editable
/// instead of adding new layer on top.
///
/// User request (Bangla): When we create template from custom PDF, changes
/// should happen INSIDE the custom PDF itself. If it's picture, system should
/// remove picture and make text inside correctly editable, not add new layer
/// that looks different from source.

class OcrEditableBlock {
  final String text;
  final double x; // normalized 0..1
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
  /// Extract text with bounding boxes from image using ML Kit (offline on-device)
  static Future<List<OcrEditableBlock>> extractFromImage(
    String imagePath,
    double pageWidthPoints,
    double pageHeightPoints,
  ) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final bengaliRecognizer = TextRecognizer(script: TextRecognitionScript.bengali);

    try {
      // Try both Latin and Bengali
      final latinResult = await textRecognizer.processImage(inputImage);
      final bengaliResult = await bengaliRecognizer.processImage(inputImage);

      final blocks = <OcrEditableBlock>[];
      
      // Get image dimensions for normalization
      final file = File(imagePath);
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      final imgW = decoded?.width ?? 1000;
      final imgH = decoded?.height ?? 1000;

      void addBlocks(RecognizedText result) {
        for (final block in result.blocks) {
          for (final line in block.lines) {
            final rect = line.boundingBox;
            final text = line.text.trim();
            if (text.isEmpty || text.length < 2) continue;
            
            final isBengali = RegExp(r'[\u0980-\u09FF]').hasMatch(text);
            // Normalize to 0..1 page coordinates
            // ML Kit gives pixels in image coordinates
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
      }

      addBlocks(latinResult);
      addBlocks(bengaliResult);

      // Deduplicate overlapping blocks (keep longer text)
      return _deduplicate(blocks);
    } finally {
      textRecognizer.close();
      bengaliRecognizer.close();
    }
  }

  static List<OcrEditableBlock> _deduplicate(List<OcrEditableBlock> blocks) {
    final result = <OcrEditableBlock>[];
    for (final b in blocks) {
      bool overlap = false;
      for (final existing in result) {
        final dx = (b.x - existing.x).abs();
        final dy = (b.y - existing.y).abs();
        if (dx < 0.02 && dy < 0.02) {
          overlap = true;
          // Keep longer text
          if (b.text.length > existing.text.length) {
            result.remove(existing);
            result.add(b);
          }
          break;
        }
      }
      if (!overlap) result.add(b);
    }
    return result;
  }

  /// Extract text with bounds from PDF using Syncfusion (for vector PDFs)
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
      final extractor = PdfTextExtractor(doc);
      final lines = extractor.extractTextLines(startPageIndex: pageIndex, endPageIndex: pageIndex);
      
      final blocks = <OcrEditableBlock>[];
      for (final line in lines) {
        final text = line.text.trim();
        if (text.isEmpty || text.length < 2) continue;
        
        final bounds = line.bounds; // Rect in PDF points
        final isBengali = RegExp(r'[\u0980-\u09FF]').hasMatch(text);
        
        // Convert PDF points to normalized 0..1
        // PDF origin is bottom-left, but our editor is top-left, so flip Y
        final x = (bounds.left / pageWidthPoints).clamp(0.0, 0.95);
        final y = ((pageHeightPoints - bounds.top - bounds.height) / pageHeightPoints).clamp(0.0, 0.95);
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
    } catch (e) {
      return [];
    }
  }

  /// Convert OCR blocks to editable StudioElements that match source
  static List<StudioElement> blocksToElements(
    List<OcrEditableBlock> blocks,
  ) {
    final elements = <StudioElement>[];
    for (int i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      final element = StudioElement.create(StudioElementType.text, i + 1);
      
      // Key from text, sanitized
      final key = b.text
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9\u0980-\u09FF]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      element.keyName = key.isEmpty ? 'field_${i + 1}' : '${key}_${i + 1}';
      element.label = b.text.length > 40 ? '${b.text.substring(0, 40)}…' : b.text;
      element.defaultValue = b.text;
      element.x = b.x;
      element.y = b.y;
      element.width = b.width;
      element.height = math.max(b.height, 0.04);
      element.fontFamily = b.isBengali ? 'bengali' : 'sans';
      element.fontSize = (b.height * 841.89 * 0.8).clamp(8.0, 24.0); // Estimate from height
      element.alignment = StudioTextAlignment.left;
      
      elements.add(element);
    }
    return elements;
  }
}
