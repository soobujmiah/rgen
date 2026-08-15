import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';

/// Fully offline English + Bengali OCR.
///
/// The compact `eng` and `ben` Tesseract models are bundled inside the APK,
/// so official documents and personal data are never uploaded anywhere.
class StudioOcrService {
  static Future<String> recognize(
    String imagePath, {
    bool english = true,
    bool bengali = true,
  }) async {
    final languages = <String>[if (english) 'eng', if (bengali) 'ben'];
    if (languages.isEmpty) return '';
    final text = await FlutterTesseractOcr.extractText(
      imagePath,
      language: languages.join('+'),
      args: const {'psm': '3', 'oem': '1', 'preserve_interword_spaces': '1'},
    );
    return text.replaceAll('\r\n', '\n').trim();
  }

  static List<String> usefulLines(String text) {
    final seen = <String>{};
    return text
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.length > 1 && seen.add(line))
        .take(40)
        .toList();
  }
}
