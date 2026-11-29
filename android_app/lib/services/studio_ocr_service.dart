import 'dart:io';

import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;

class OcrBox {
  final String text;
  final double left;
  final double top;
  final double width;
  final double height;
  final bool isBengali;

  const OcrBox({
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.isBengali,
  });

  Map<String, dynamic> toMap() => {
        'text': text,
        'left': left,
        'top': top,
        'width': width,
        'height': height,
        'isBengali': isBengali,
      };
}

/// Offline English + Bengali OCR engine.
///
/// Uses ML Kit (Latin) for crisp English text, and Tesseract (`eng+ben`)
/// with HOCR bounding boxes for Bengali and bilingual documents.
class StudioOcrService {
  static final _bengaliRegex = RegExp(r'[\u0980-\u09FF]');

  static bool hasBengali(String text) => _bengaliRegex.hasMatch(text);

  static Future<String> recognize(
    String imagePath, {
    bool english = true,
    bool bengali = true,
  }) async {
    final languages = <String>[if (english) 'eng', if (bengali) 'ben'];
    if (languages.isEmpty) return '';

    String mlKitText = '';
    if (english) {
      try {
        final inputImage = InputImage.fromFilePath(imagePath);
        final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
        final recognized = await recognizer.processImage(inputImage);
        await recognizer.close();
        mlKitText = recognized.text.trim();
      } catch (_) {}
    }

    // When Bengali is NOT requested and ML Kit returned meaningful text,
    // use ML Kit immediately without paying Tesseract startup cost.
    if (!bengali && mlKitText.length > 5) {
      return mlKitText;
    }

    // When Bengali IS requested, always run Tesseract so Bengali script is captured.
    String tesseractText = '';
    String? tempPath;
    try {
      final prepared = await _prepareForOcr(imagePath);
      final targetPath = prepared.path;
      tempPath = prepared.isTemp ? prepared.path : null;

      tesseractText = await FlutterTesseractOcr.extractText(
        targetPath,
        language: languages.join('+'),
        args: const {
          'psm': '3',
          'oem': '1',
          'preserve_interword_spaces': '1',
        },
      );
      tesseractText = tesseractText.replaceAll('\r\n', '\n').trim();
    } catch (_) {
      // Fall back to direct image Tesseract below if preprocessed fails.
      if (tempPath != null) {
        try {
          tesseractText = await FlutterTesseractOcr.extractText(
            imagePath,
            language: languages.join('+'),
            args: const {
              'psm': '3',
              'oem': '1',
              'preserve_interword_spaces': '1',
            },
          );
          tesseractText = tesseractText.replaceAll('\r\n', '\n').trim();
        } catch (_) {}
      }
    } finally {
      if (tempPath != null) {
        try {
          await File(tempPath).delete();
        } catch (_) {}
      }
    }

    if (tesseractText.isNotEmpty) {
      if (!hasBengali(tesseractText) && mlKitText.length > tesseractText.length) {
        return mlKitText;
      }
      return tesseractText;
    }
    return mlKitText;
  }

  static List<String> usefulLines(String text) {
    final seen = <String>{};
    return text
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.length > 1 && seen.add(line))
        .take(100)
        .toList();
  }

  /// Extracts text lines with pixel-space bounding boxes using both ML Kit
  /// (Latin) and Tesseract HOCR (`eng+ben`), fusing bilingual results.
  static Future<List<Map<String, dynamic>>> scanWithBoxes(
    String imagePath, {
    bool english = true,
    bool bengali = true,
  }) async {
    final boxes = await extractLineBoxes(
      imagePath,
      english: english,
      bengali: bengali,
    );
    return boxes.map((b) => b.toMap()).toList();
  }

  static Future<List<OcrBox>> extractLineBoxes(
    String imagePath, {
    bool english = true,
    bool bengali = true,
  }) async {
    final mlKitBoxes = <OcrBox>[];
    if (english) {
      try {
        final inputImage = InputImage.fromFilePath(imagePath);
        final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
        final result = await recognizer.processImage(inputImage);
        await recognizer.close();
        for (final block in result.blocks) {
          for (final line in block.lines) {
            final text = line.text.trim();
            if (text.length < 2) continue;
            mlKitBoxes.add(
              OcrBox(
                text: text,
                left: line.boundingBox.left,
                top: line.boundingBox.top,
                width: line.boundingBox.width,
                height: line.boundingBox.height,
                isBengali: hasBengali(text),
              ),
            );
          }
        }
      } catch (_) {}
    }

    final tesseractBoxes = <OcrBox>[];
    final languages = <String>[if (english) 'eng', if (bengali) 'ben'];
    if (languages.isNotEmpty) {
      String? tempPath;
      try {
        final prepared = await _prepareForOcr(imagePath);
        tempPath = prepared.isTemp ? prepared.path : null;
        final hocr = await FlutterTesseractOcr.extractHocr(
          prepared.path,
          language: languages.join('+'),
          args: const {
            'psm': '3',
            'oem': '1',
            'preserve_interword_spaces': '1',
          },
        );
        tesseractBoxes.addAll(
          parseHocrLines(hocr, scaleX: prepared.scaleX, scaleY: prepared.scaleY),
        );
      } catch (_) {
      } finally {
        if (tempPath != null) {
          try {
            await File(tempPath).delete();
          } catch (_) {}
        }
      }
    }

    if (tesseractBoxes.isEmpty) return mlKitBoxes;
    if (mlKitBoxes.isEmpty) return tesseractBoxes;

    return mergeOcrBoxes(mlKitBoxes: mlKitBoxes, tesseractBoxes: tesseractBoxes);
  }

  /// Parses Tesseract HOCR output into pixel-coordinate [OcrBox] lines.
  static List<OcrBox> parseHocrLines(
    String hocr, {
    double scaleX = 1.0,
    double scaleY = 1.0,
  }) {
    if (hocr.trim().isEmpty) return const [];
    final linePattern = RegExp(
      r'''<span\b[^>]*class=['"][^'"]*ocr_(?:line|header|caption)[^'"]*['"][^>]*title=['"][^'"]*bbox\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)[^'"]*['"][^>]*>([\s\S]*?)</span>(?=\s*(?:</span>|</div>|</p>|<span\b[^>]*class=['"][^'"]*ocr_))''',
      caseSensitive: false,
    );

    final results = <OcrBox>[];
    final wordSpanPattern = RegExp(
      r'''<span\b[^>]*class=['"][^'"]*ocrx_word[^'"]*['"][^>]*title=['"][^'"]*bbox\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)[^'"]*['"][^>]*>([\s\S]*?)</span>''',
      caseSensitive: false,
    );

    // Split by ocr_line openings so nested ocrx_word spans don't break outer matching.
    final lineStarts = RegExp(
      r'''<span\b[^>]*class=['"][^'"]*ocr_(?:line|header|caption|textfloat)[^'"]*['"][^>]*title=['"][^'"]*bbox\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)[^'"]*['"][^>]*>''',
      caseSensitive: false,
    ).allMatches(hocr).toList();

    if (lineStarts.isEmpty) {
      // Fallback: match simple lines if any
      for (final m in linePattern.allMatches(hocr)) {
        final rawText = _cleanHtmlText(m.group(5) ?? '');
        if (rawText.length < 2) continue;
        final x1 = double.parse(m.group(1)!) / scaleX;
        final y1 = double.parse(m.group(2)!) / scaleY;
        final x2 = double.parse(m.group(3)!) / scaleX;
        final y2 = double.parse(m.group(4)!) / scaleY;
        if (x2 <= x1 || y2 <= y1) continue;
        results.add(
          OcrBox(
            text: rawText,
            left: x1,
            top: y1,
            width: x2 - x1,
            height: y2 - y1,
            isBengali: hasBengali(rawText),
          ),
        );
      }
      return results;
    }

    for (var i = 0; i < lineStarts.length; i++) {
      final start = lineStarts[i];
      final bodyStart = start.end;
      final bodyEnd =
          i + 1 < lineStarts.length ? lineStarts[i + 1].start : hocr.length;
      var segment = hocr.substring(bodyStart, bodyEnd);
      final blockClose = segment.indexOf('</p>');
      if (blockClose != -1) {
        segment = segment.substring(0, blockClose);
      }

      final words = <String>[];
      for (final wm in wordSpanPattern.allMatches(segment)) {
        final w = _cleanHtmlText(wm.group(5) ?? '');
        if (w.isNotEmpty) words.add(w);
      }
      final text = words.isNotEmpty
          ? words.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim()
          : _cleanHtmlText(segment);
      if (text.length < 2) continue;

      final x1 = double.parse(start.group(1)!) / scaleX;
      final y1 = double.parse(start.group(2)!) / scaleY;
      final x2 = double.parse(start.group(3)!) / scaleX;
      final y2 = double.parse(start.group(4)!) / scaleY;
      if (x2 <= x1 || y2 <= y1) continue;

      results.add(
        OcrBox(
          text: text,
          left: x1,
          top: y1,
          width: x2 - x1,
          height: y2 - y1,
          isBengali: hasBengali(text),
        ),
      );
    }

    return results;
  }

  /// Merges ML Kit Latin boxes with Tesseract `eng+ben` boxes.
  /// Any line containing Bengali characters or unmatched by ML Kit is kept
  /// from Tesseract; crisp ASCII Latin lines prefer ML Kit unless Tesseract
  /// captured missing Bengali characters in the same region.
  static List<OcrBox> mergeOcrBoxes({
    required List<OcrBox> mlKitBoxes,
    required List<OcrBox> tesseractBoxes,
  }) {
    final merged = <OcrBox>[];
    final usedMl = <int>{};

    for (final tb in tesseractBoxes) {
      int? matchIndex;
      var bestIou = 0.0;
      for (var i = 0; i < mlKitBoxes.length; i++) {
        final iou = _boxIou(tb, mlKitBoxes[i]);
        if (iou > bestIou) {
          bestIou = iou;
          matchIndex = i;
        }
      }

      if (tb.isBengali) {
        merged.add(tb);
        if (matchIndex != null && bestIou > 0.18) {
          usedMl.add(matchIndex);
        }
      } else if (matchIndex != null && bestIou > 0.30) {
        final ml = mlKitBoxes[matchIndex];
        usedMl.add(matchIndex);
        merged.add(ml.text.length >= tb.text.length ? ml : tb);
      } else {
        merged.add(tb);
      }
    }

    for (var i = 0; i < mlKitBoxes.length; i++) {
      if (!usedMl.contains(i)) {
        merged.add(mlKitBoxes[i]);
      }
    }

    merged.sort((a, b) {
      final dy = (a.top - b.top).abs();
      if (dy < 8) return a.left.compareTo(b.left);
      return a.top.compareTo(b.top);
    });
    return merged;
  }

  static double _boxIou(OcrBox a, OcrBox b) {
    final x1 = a.left > b.left ? a.left : b.left;
    final y1 = a.top > b.top ? a.top : b.top;
    final aRight = a.left + a.width;
    final bRight = b.left + b.width;
    final aBottom = a.top + a.height;
    final bBottom = b.top + b.height;
    final x2 = aRight < bRight ? aRight : bRight;
    final y2 = aBottom < bBottom ? aBottom : bBottom;
    if (x2 <= x1 || y2 <= y1) return 0.0;
    final inter = (x2 - x1) * (y2 - y1);
    final union = a.width * a.height + b.width * b.height - inter;
    return union <= 0 ? 0.0 : inter / union;
  }

  static String _cleanHtmlText(String raw) {
    var s = raw.replaceAll(RegExp(r'<[^>]+>'), ' ');
    s = s
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&nbsp;', ' ');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static Future<_PreparedImage> _prepareForOcr(String imagePath) async {
    final file = File(imagePath);
    if (!await file.exists()) {
      return _PreparedImage(imagePath, isTemp: false, scaleX: 1, scaleY: 1);
    }
    final bytes = await file.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return _PreparedImage(imagePath, isTemp: false, scaleX: 1, scaleY: 1);
    }

    var scale = 1.0;
    var processed = img.grayscale(decoded);
    if (decoded.width < 1100) {
      scale = 1400 / decoded.width;
      processed = img.copyResize(
        processed,
        width: (decoded.width * scale).round(),
        height: (decoded.height * scale).round(),
        interpolation: img.Interpolation.cubic,
      );
    }
    processed = img.adjustColor(processed, contrast: 1.35, brightness: 8);
    final tempPath =
        '${file.parent.path}/ocr_temp_${DateTime.now().microsecondsSinceEpoch}.png';
    await File(tempPath).writeAsBytes(img.encodePng(processed));
    return _PreparedImage(
      tempPath,
      isTemp: true,
      scaleX: scale,
      scaleY: scale,
    );
  }
}

class _PreparedImage {
  final String path;
  final bool isTemp;
  final double scaleX;
  final double scaleY;

  const _PreparedImage(
    this.path, {
    required this.isTemp,
    required this.scaleX,
    required this.scaleY,
  });
}
