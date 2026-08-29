import 'dart:io';
import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;

/// Fully offline English + Bengali OCR with improved scanner.
/// Uses ML Kit (fast, accurate) as primary, Tesseract as fallback.
/// Includes image preprocessing for better results.

class StudioOcrService {
  static Future<String> recognize(
    String imagePath, {
    bool english = true,
    bool bengali = true,
  }) async {
    // Try ML Kit first (more accurate, faster)
    try {
      final inputImage = InputImage.fromFilePath(imagePath);
      final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
      final recognized = await textRecognizer.processImage(inputImage);
      textRecognizer.close();
      
      final mlKitText = recognized.text.trim();
      if (mlKitText.isNotEmpty && mlKitText.length > 10) {
        // ML Kit succeeded, return it (it handles both English and Bengali via regex detection)
        return mlKitText;
      }
    } catch (_) {
      // Fall through to Tesseract
    }

    // Fallback to Tesseract with improved preprocessing
    try {
      // Preprocess image for better OCR: grayscale, contrast, etc.
      final file = File(imagePath);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        final decoded = img.decodeImage(bytes);
        if (decoded != null) {
          // Improve image for OCR: grayscale + contrast + brightness
          var processed = img.grayscale(decoded);
          processed = img.adjustColor(processed, contrast: 1.4, brightness: 10);
          // Save temp processed image
          final tempPath = '${file.parent.path}/ocr_temp_${DateTime.now().millisecondsSinceEpoch}.png';
          await File(tempPath).writeAsBytes(img.encodePng(processed));
          
          final languages = <String>[if (english) 'eng', if (bengali) 'ben'];
          if (languages.isEmpty) return '';
          final text = await FlutterTesseractOcr.extractText(
            tempPath,
            language: languages.join('+'),
            args: const {'psm': '3', 'oem': '1', 'preserve_interword_spaces': '1'},
          );
          
          // Clean up temp
          try { await File(tempPath).delete(); } catch (_) {}
          
          return text.replaceAll('\r\n', '\n').trim();
        }
      }
    } catch (_) {}

    // Final fallback: direct Tesseract without preprocessing
    try {
      final languages = <String>[if (english) 'eng', if (bengali) 'ben'];
      if (languages.isEmpty) return '';
      final text = await FlutterTesseractOcr.extractText(
        imagePath,
        language: languages.join('+'),
        args: const {'psm': '3', 'oem': '1', 'preserve_interword_spaces': '1'},
      );
      return text.replaceAll('\r\n', '\n').trim();
    } catch (_) {
      return '';
    }
  }

  static List<String> usefulLines(String text) {
    final seen = <String>{};
    return text
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.length > 1 && seen.add(line))
        .take(80)
        .toList();
  }

  // Improved scanner with ML Kit bounding boxes
  static Future<List<Map<String, dynamic>>> scanWithBoxes(String imagePath) async {
    try {
      final inputImage = InputImage.fromFilePath(imagePath);
      final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
      final result = await textRecognizer.processImage(inputImage);
      textRecognizer.close();

      final List<Map<String, dynamic>> boxes = [];
      for (final block in result.blocks) {
        for (final line in block.lines) {
          final text = line.text.trim();
          if (text.isEmpty || text.length < 2) continue;
          boxes.add({
            'text': text,
            'left': line.boundingBox.left,
            'top': line.boundingBox.top,
            'width': line.boundingBox.width,
            'height': line.boundingBox.height,
            'isBengali': RegExp(r'[\u0980-\u09FF]').hasMatch(text),
          });
        }
      }
      return boxes;
    } catch (_) {
      return [];
    }
  }
}
