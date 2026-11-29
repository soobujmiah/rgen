import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Renders Bengali (`\u0980-\u09FF`) and mixed Bengali+English strings with
/// HarfBuzz/Skia shaping on Android while providing a fast pure-PDF fallback
/// inside headless `flutter test` runners.
class BengaliPdfTextRenderer {
  @visibleForTesting
  static bool forcePurePdfFallback = false;

  static final Map<String, Uint8List> _fontCache = {};
  static final RegExp bengaliRegex = RegExp(r'[\u0980-\u09FF]');
  static final RegExp asciiLetterRegex = RegExp(r'[A-Za-z]');

  static bool containsBengali(String text) => bengaliRegex.hasMatch(text);

  static bool get canUseUiShaping {
    if (forcePurePdfFallback) return false;
    try {
      return Platform.environment['FLUTTER_TEST'] != 'true';
    } catch (_) {
      return true;
    }
  }

  static Future<Uint8List> _loadFont(String assetPath) async {
    final cached = _fontCache[assetPath];
    if (cached != null) return cached;
    final data = await rootBundle.load(assetPath);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    _fontCache[assetPath] = bytes;
    return bytes;
  }

  /// Draws [text] into [graphics] inside [rect].
  ///
  /// Uses 4x-supersampled HarfBuzz-shaped PNG via `dart:ui` when running on
  /// device, ensuring Bengali conjuncts, vowel signs (`ি`, `ে`, `ো`), and mixed
  /// English/Bengali phrases never break. Falls back to `PdfTrueTypeFont` when
  /// running under headless `flutter test`.
  static Future<void> draw(
    PdfGraphics graphics,
    String text, {
    required ui.Rect rect,
    required double fontSize,
    double minFontSize = 6.5,
    int colorArgb = 0xFF000000,
    bool bold = false,
    bool italic = false,
    bool underline = false,
    bool multiline = true,
    bool autoFit = true,
    PdfTextAlignment alignment = PdfTextAlignment.left,
    PdfVerticalAlignment verticalAlignment = PdfVerticalAlignment.middle,
    String? fallbackFontFamily,
  }) async {
    if (text.trim().isEmpty || rect.width <= 1 || rect.height <= 1) return;

    if (canUseUiShaping) {
      try {
        final png = await _rasterizeShapedText(
          text,
          widthPts: rect.width,
          heightPts: rect.height,
          fontSize: fontSize,
          minFontSize: minFontSize,
          colorArgb: colorArgb,
          bold: bold,
          italic: italic,
          underline: underline,
          multiline: multiline,
          autoFit: autoFit,
          alignment: alignment,
          verticalAlignment: verticalAlignment,
          fontFamily: fallbackFontFamily,
        );
        if (png != null && png.isNotEmpty) {
          graphics.drawImage(PdfBitmap(png), rect);
          return;
        }
      } catch (_) {
        // Fall through to pure PDF text drawing below.
      }
    }

    await _drawPurePdfFallback(
      graphics,
      text,
      rect: rect,
      fontSize: fontSize,
      minFontSize: minFontSize,
      colorArgb: colorArgb,
      bold: bold,
      italic: italic,
      underline: underline,
      multiline: multiline,
      autoFit: autoFit,
      alignment: alignment,
      verticalAlignment: verticalAlignment,
    );
  }

  static Future<Uint8List?> _rasterizeShapedText(
    String text, {
    required double widthPts,
    required double heightPts,
    required double fontSize,
    required double minFontSize,
    required int colorArgb,
    required bool bold,
    required bool italic,
    required bool underline,
    required bool multiline,
    required bool autoFit,
    required PdfTextAlignment alignment,
    required PdfVerticalAlignment verticalAlignment,
    String? fontFamily,
  }) async {
    const scale = 4.0;
    final boxW = math.max(4.0, widthPts * scale);
    final boxH = math.max(4.0, heightPts * scale);

    final uiAlign = switch (alignment) {
      PdfTextAlignment.left => ui.TextAlign.left,
      PdfTextAlignment.center => ui.TextAlign.center,
      PdfTextAlignment.right => ui.TextAlign.right,
      PdfTextAlignment.justify => ui.TextAlign.justify,
    };

    final resolvedFamily = switch (fontFamily) {
      'serif' => 'NotoSerif',
      'calligraphy' => 'RGENCalligraphy',
      'sans' => 'NotoSans',
      _ => 'NotoSansBengali',
    };

    var currentSize = fontSize;
    late ui.Paragraph paragraph;

    while (true) {
      final pStyle = ui.ParagraphStyle(
        textAlign: uiAlign,
        fontFamily: resolvedFamily,
        fontSize: currentSize * scale,
        fontWeight: bold ? ui.FontWeight.bold : ui.FontWeight.normal,
        fontStyle: italic ? ui.FontStyle.italic : ui.FontStyle.normal,
        maxLines: multiline ? null : 1,
      );
      final tStyle = ui.TextStyle(
        color: ui.Color(colorArgb),
        fontFamily: resolvedFamily,
        fontFamilyFallback: const ['NotoSansBengali', 'NotoSans', 'NotoSerif'],
        fontSize: currentSize * scale,
        fontWeight: bold ? ui.FontWeight.bold : ui.FontWeight.normal,
        fontStyle: italic ? ui.FontStyle.italic : ui.FontStyle.normal,
        decoration: underline
            ? ui.TextDecoration.underline
            : ui.TextDecoration.none,
      );
      final builder = ui.ParagraphBuilder(pStyle)
        ..pushStyle(tStyle)
        ..addText(text);
      paragraph = builder.build();
      paragraph.layout(ui.ParagraphConstraints(width: boxW));

      final fitsHeight = paragraph.height <= boxH + 1.0;
      final fitsWidth = multiline || paragraph.maxIntrinsicWidth <= boxW + 1.0;
      if (!autoFit || (fitsHeight && fitsWidth) || currentSize <= minFontSize) {
        break;
      }
      currentSize = math.max(minFontSize, currentSize - 0.5);
      paragraph.dispose();
    }

    final dy = switch (verticalAlignment) {
      PdfVerticalAlignment.top => 0.0,
      PdfVerticalAlignment.bottom => math.max(0.0, boxH - paragraph.height),
      PdfVerticalAlignment.middle =>
        math.max(0.0, (boxH - paragraph.height) / 2.0),
    };

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.clipRect(ui.Rect.fromLTWH(0, 0, boxW, boxH));
    canvas.drawParagraph(paragraph, ui.Offset(0, dy));
    paragraph.dispose();

    final picture = recorder.endRecording();
    final image = await picture.toImage(
      math.max(1, boxW.ceil()),
      math.max(1, boxH.ceil()),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return data?.buffer.asUint8List();
  }

  static Future<void> _drawPurePdfFallback(
    PdfGraphics graphics,
    String text, {
    required ui.Rect rect,
    required double fontSize,
    required double minFontSize,
    required int colorArgb,
    required bool bold,
    required bool italic,
    required bool underline,
    required bool multiline,
    required bool autoFit,
    required PdfTextAlignment alignment,
    required PdfVerticalAlignment verticalAlignment,
  }) async {
    final hasBengali = containsBengali(text);
    final hasLatin = asciiLetterRegex.hasMatch(text);
    final path = (hasBengali && !hasLatin)
        ? (bold
            ? 'assets/fonts/NotoSansBengali-Bold.ttf'
            : 'assets/fonts/NotoSansBengali-Regular.ttf')
        : (bold
            ? 'assets/fonts/NotoSans-Bold.ttf'
            : 'assets/fonts/NotoSans-Regular.ttf');
    final fontBytes = await _loadFont(path);
    var size = fontSize;
    var font = PdfTrueTypeFont(fontBytes, size);
    if (autoFit) {
      while (size > minFontSize &&
          !multiline &&
          (font.measureString(text).width > rect.width ||
              font.height > rect.height)) {
        size -= 0.5;
        font = PdfTrueTypeFont(fontBytes, size);
      }
    }
    final color = PdfColor(
      (colorArgb >> 16) & 0xFF,
      (colorArgb >> 8) & 0xFF,
      colorArgb & 0xFF,
    );
    final format = PdfStringFormat(
      alignment: alignment,
      lineAlignment: verticalAlignment,
    );
    graphics.drawString(
      text,
      font,
      brush: PdfSolidBrush(color),
      bounds: rect,
      format: format,
    );
    if (underline) {
      graphics.drawLine(
        PdfPen(color, width: math.max(0.5, size / 18)),
        ui.Offset(rect.left, rect.bottom - 1),
        ui.Offset(rect.right, rect.bottom - 1),
      );
    }
  }
}
