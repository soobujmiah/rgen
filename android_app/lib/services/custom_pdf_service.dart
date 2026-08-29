import 'dart:io';
import 'dart:math' as math;

import 'package:barcode_image/barcode_image.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/custom_template.dart';

/// Vector-first renderer for RGEN Pro custom templates.
///
/// Imported PDFs are placed as PDF templates (never screenshots), text and
/// shapes stay vector, fonts are embedded, and raster assets retain their
/// original bytes until the final PDF is serialized.
class CustomPdfService {
  static final Map<String, Uint8List> _bundleFontCache = {};

  static Future<Uint8List> render(
    CustomTemplate template,
    Map<String, String> data, {
    int batchIndex = 0,
  }) async {
    if (template.pages.isEmpty) throw StateError('Template has no pages.');
    final output = PdfDocument();
    output.pageSettings.margins.all = 0;
    final sourcePdfs = <String, PdfDocument>{};

    try {
      for (final definition in template.pages) {
        output.pageSettings.size = Size(
          definition.widthPoints,
          definition.heightPoints,
        );
        final page = output.pages.add();
        final pageRect = Rect.fromLTWH(
          0,
          0,
          definition.widthPoints,
          definition.heightPoints,
        );

        // User request: hide background picture (picture na thake) — true editable mode
        final shouldDrawBackground = !definition.hideBackground;

        if (shouldDrawBackground) {
          if (definition.backgroundType == StudioBackgroundType.pdf &&
              definition.backgroundPath.isNotEmpty) {
            final path = template.resolvePath(definition.backgroundPath);
            final source = sourcePdfs[path] ??= PdfDocument(
              inputBytes: await File(path).readAsBytes(),
            );
            if (definition.sourcePageIndex < source.pages.count) {
              final background = source.pages[definition.sourcePageIndex]
                  .createTemplate();
              if (definition.backgroundOpacity < 0.99) {
                final state = page.graphics.save();
                page.graphics.setTransparency(definition.backgroundOpacity);
                page.graphics.drawPdfTemplate(
                  background,
                  Offset.zero,
                  pageRect.size,
                );
                page.graphics.restore(state);
              } else {
                page.graphics.drawPdfTemplate(
                  background,
                  Offset.zero,
                  pageRect.size,
                );
              }
            }
          } else if (definition.backgroundType ==
                  StudioBackgroundType.image &&
              definition.backgroundPath.isNotEmpty) {
            final path = template.resolvePath(definition.backgroundPath);
            if (await File(path).exists()) {
              final bytes = await File(path).readAsBytes();
              final decoded = img.decodeImage(bytes);
              if (decoded != null && decoded.width > 0 && decoded.height > 0) {
                final scale = math.min(
                  pageRect.width / decoded.width,
                  pageRect.height / decoded.height,
                );
                final w = decoded.width * scale;
                final h = decoded.height * scale;
                final containRect = Rect.fromLTWH(
                  pageRect.left + (pageRect.width - w) / 2,
                  pageRect.top + (pageRect.height - h) / 2,
                  w,
                  h,
                );
                if (definition.backgroundOpacity < 0.99) {
                  final state = page.graphics.save();
                  page.graphics.setTransparency(definition.backgroundOpacity);
                  page.graphics.drawImage(PdfBitmap(bytes), containRect);
                  page.graphics.restore(state);
                } else {
                  page.graphics.drawImage(PdfBitmap(bytes), containRect);
                }
              } else {
                page.graphics.drawImage(PdfBitmap(bytes), pageRect);
              }
            }
          }
        }

        // Hide original text with white cover — makes editable look exactly like source, no double layer
        if (definition.hideOriginalText && shouldDrawBackground) {
          for (final element in definition.elements) {
            if (element.type.isTextLike) {
              final r = Rect.fromLTWH(
                element.x * definition.widthPoints,
                element.y * definition.heightPoints,
                element.width * definition.widthPoints,
                element.height * definition.heightPoints,
              );
              page.graphics.drawRectangle(
                bounds: r,
                brush: PdfSolidBrush(PdfColor(255, 255, 255)),
                pen: PdfPen(PdfColor(255, 255, 255), width: 0),
              );
            }
          }
        }

        for (final element in definition.elements) {
          if (element.hidden) continue;
          await _drawElement(
            page.graphics,
            definition,
            element,
            template,
            data,
            batchIndex,
          );
        }
      }
      return Uint8List.fromList(output.saveSync());
    } finally {
      output.dispose();
      for (final source in sourcePdfs.values) {
        source.dispose();
      }
    }
  }

  static Future<void> _drawElement(
    PdfGraphics graphics,
    StudioPage page,
    StudioElement element,
    CustomTemplate template,
    Map<String, String> data,
    int batchIndex,
  ) async {
    final rect = Rect.fromLTWH(
      element.x * page.widthPoints,
      element.y * page.heightPoints,
      element.width * page.widthPoints,
      element.height * page.heightPoints,
    );
    final state = graphics.save();
    try {
      if (element.opacity < 0.999) {
        graphics.setTransparency(element.opacity);
      }
      Rect drawRect = rect;
      if (element.rotation.abs() > 0.01) {
        graphics.translateTransform(rect.center.dx, rect.center.dy);
        graphics.rotateTransform(element.rotation);
        drawRect = Rect.fromLTWH(
          -rect.width / 2,
          -rect.height / 2,
          rect.width,
          rect.height,
        );
      }

      switch (element.type) {
        case StudioElementType.text:
        case StudioElementType.multilineText:
        case StudioElementType.date:
        case StudioElementType.serial:
          await _drawText(
            graphics,
            drawRect,
            element,
            template,
            element.resolveValue(data, batchIndex: batchIndex),
          );
          break;
        case StudioElementType.image:
        case StudioElementType.photo:
        case StudioElementType.signature:
          await _drawImage(graphics, drawRect, element, template, data);
          break;
        case StudioElementType.checkbox:
          _drawCheckbox(graphics, drawRect, element.resolveValue(data));
          break;
        case StudioElementType.qrCode:
          _drawCode(graphics, drawRect, element.resolveValue(data), qr: true);
          break;
        case StudioElementType.barcode:
          _drawCode(graphics, drawRect, element.resolveValue(data), qr: false);
          break;
        case StudioElementType.line:
          graphics.drawLine(
            PdfPen(
              _pdfColor(element.borderColorArgb),
              width: element.borderWidth,
            ),
            Offset(drawRect.left, drawRect.center.dy),
            Offset(drawRect.right, drawRect.center.dy),
          );
          break;
        case StudioElementType.rectangle:
          graphics.drawRectangle(
            bounds: drawRect,
            pen: PdfPen(
              _pdfColor(element.borderColorArgb),
              width: element.borderWidth,
            ),
            brush: _brushOrNull(element.fillColorArgb),
          );
          break;
        case StudioElementType.ellipse:
          graphics.drawEllipse(
            drawRect,
            pen: PdfPen(
              _pdfColor(element.borderColorArgb),
              width: element.borderWidth,
            ),
            brush: _brushOrNull(element.fillColorArgb),
          );
          break;
      }
    } finally {
      graphics.restore(state);
    }
  }

  static Future<void> _drawText(
    PdfGraphics graphics,
    Rect rect,
    StudioElement element,
    CustomTemplate template,
    String text,
  ) async {
    if (text.isEmpty) return;
    var size = element.fontSize;
    var font = await _fontFor(element, template, text, size);
    if (element.autoFit) {
      while (size > element.minFontSize &&
          !_textFits(
            font,
            text,
            rect,
            element.type == StudioElementType.multilineText,
          )) {
        size -= 0.5;
        font = await _fontFor(element, template, text, size);
      }
    }
    final format = PdfStringFormat(
      alignment: switch (element.alignment) {
        StudioTextAlignment.left => PdfTextAlignment.left,
        StudioTextAlignment.center => PdfTextAlignment.center,
        StudioTextAlignment.right => PdfTextAlignment.right,
        StudioTextAlignment.justify => PdfTextAlignment.justify,
      },
      lineAlignment: PdfVerticalAlignment.middle,
    );
    graphics.drawString(
      text,
      font,
      brush: PdfSolidBrush(_pdfColor(element.colorArgb)),
      bounds: rect,
      format: format,
    );
    if (element.underline) {
      graphics.drawLine(
        PdfPen(_pdfColor(element.colorArgb), width: math.max(0.5, size / 18)),
        Offset(rect.left, rect.bottom - 1),
        Offset(rect.right, rect.bottom - 1),
      );
    }
  }

  static bool _textFits(PdfFont font, String text, Rect rect, bool multiline) {
    if (!multiline && !text.contains('\n')) {
      return font.measureString(text).width <= rect.width;
    }
    final words = text.split(RegExp(r'\s+'));
    var lines = 1;
    var lineWidth = 0.0;
    final space =
        font.measureString('n n').width - font.measureString('nn').width;
    for (final word in words) {
      final width = font.measureString(word).width;
      if (lineWidth > 0 && lineWidth + space + width > rect.width) {
        lines++;
        lineWidth = width;
      } else {
        lineWidth += (lineWidth == 0 ? 0 : space) + width;
      }
    }
    return lines * font.height * 1.15 <= rect.height;
  }

  static Future<PdfFont> _fontFor(
    StudioElement element,
    CustomTemplate template,
    String text,
    double size,
  ) async {
    final hasBengali = RegExp(r'[\u0980-\u09FF]').hasMatch(text);
    Uint8List bytes;
    if (element.fontFamily == 'custom' && element.fontPath.isNotEmpty) {
      final file = File(template.resolvePath(element.fontPath));
      if (await file.exists()) {
        bytes = await file.readAsBytes();
        return PdfTrueTypeFont(bytes, size);
      }
    }

    String path;
    if (hasBengali || element.fontFamily == 'bengali') {
      path = element.bold
          ? 'assets/fonts/NotoSansBengali-Bold.ttf'
          : 'assets/fonts/NotoSansBengali-Regular.ttf';
    } else if (element.fontFamily == 'serif') {
      if (element.bold && element.italic) {
        path = 'assets/fonts/NotoSerif-BoldItalic.ttf';
      } else if (element.bold) {
        path = 'assets/fonts/NotoSerif-Bold.ttf';
      } else if (element.italic) {
        path = 'assets/fonts/NotoSerif-Italic.ttf';
      } else {
        path = 'assets/fonts/NotoSerif-Regular.ttf';
      }
    } else if (element.fontFamily == 'calligraphy') {
      path = element.bold
          ? 'assets/fonts/RGENCalligraphy-Bold.ttf'
          : 'assets/fonts/RGENCalligraphy-Regular.ttf';
    } else {
      if (element.bold && element.italic) {
        path = 'assets/fonts/NotoSans-BoldItalic.ttf';
      } else if (element.bold) {
        path = 'assets/fonts/NotoSans-Bold.ttf';
      } else if (element.italic) {
        path = 'assets/fonts/NotoSans-Italic.ttf';
      } else {
        path = 'assets/fonts/NotoSans-Regular.ttf';
      }
    }
    bytes = await _bundleFont(path);
    return PdfTrueTypeFont(bytes, size);
  }

  static Future<Uint8List> _bundleFont(String path) async {
    final cached = _bundleFontCache[path];
    if (cached != null) return cached;
    final data = await rootBundle.load(path);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    _bundleFontCache[path] = bytes;
    return bytes;
  }

  static Future<void> _drawImage(
    PdfGraphics graphics,
    Rect rect,
    StudioElement element,
    CustomTemplate template,
    Map<String, String> data,
  ) async {
    final supplied = (data[element.keyName] ?? '').trim();
    final stored = supplied.isEmpty ? element.assetPath : supplied;
    if (stored.isEmpty) return;
    final path = stored.startsWith('/') ? stored : template.resolvePath(stored);
    final file = File(path);
    if (!await file.exists()) return;
    final bytes = await file.readAsBytes();
    final decoded = img.decodeImage(bytes);
    var fitted = rect;
    if (decoded != null && decoded.width > 0 && decoded.height > 0) {
      final scale = math.min(
        rect.width / decoded.width,
        rect.height / decoded.height,
      );
      final width = decoded.width * scale;
      final height = decoded.height * scale;
      fitted = Rect.fromLTWH(
        rect.left + (rect.width - width) / 2,
        rect.top + (rect.height - height) / 2,
        width,
        height,
      );
    }
    graphics.drawImage(PdfBitmap(bytes), fitted);
  }

  static void _drawCheckbox(PdfGraphics graphics, Rect rect, String value) {
    final side = math.min(rect.width, rect.height);
    final box = Rect.fromLTWH(rect.left, rect.top, side, side);
    final pen = PdfPen(PdfColor(0, 0, 0), width: math.max(0.8, side / 30));
    graphics.drawRectangle(bounds: box, pen: pen);
    final checked = {
      '1',
      'true',
      'yes',
      'y',
      'x',
      'checked',
    }.contains(value.trim().toLowerCase());
    if (checked) {
      graphics.drawLine(
        pen,
        Offset(box.left + side * 0.18, box.top + side * 0.52),
        Offset(box.left + side * 0.42, box.bottom - side * 0.18),
      );
      graphics.drawLine(
        pen,
        Offset(box.left + side * 0.42, box.bottom - side * 0.18),
        Offset(box.right - side * 0.12, box.top + side * 0.16),
      );
    }
  }

  static void _drawCode(
    PdfGraphics graphics,
    Rect rect,
    String value, {
    required bool qr,
  }) {
    if (value.trim().isEmpty) return;
    try {
      final width = math.max(200, (rect.width * 4).round());
      final height = qr ? width : math.max(100, (rect.height * 4).round());
      final canvas = img.Image(width: width, height: height);
      img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
      drawBarcode(
        canvas,
        qr ? Barcode.qrCode() : Barcode.code128(),
        value,
        width: width,
        height: height,
      );
      graphics.drawImage(
        PdfBitmap(Uint8List.fromList(img.encodePng(canvas))),
        rect,
      );
    } catch (_) {
      // An invalid barcode value should not abort a batch. Draw a visible
      // placeholder instead so the operator can identify the bad row.
      graphics.drawRectangle(
        bounds: rect,
        pen: PdfPen(PdfColor(200, 0, 0), width: 1),
      );
    }
  }

  static PdfColor _pdfColor(int argb) =>
      PdfColor((argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF);

  static PdfBrush? _brushOrNull(int argb) {
    final alpha = (argb >> 24) & 0xFF;
    return alpha == 0 ? null : PdfSolidBrush(_pdfColor(argb));
  }
}
