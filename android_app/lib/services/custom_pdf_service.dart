import 'dart:io';
import 'dart:math' as math;

import 'package:barcode_image/barcode_image.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/custom_template.dart';
import 'bengali_pdf_text.dart';
import 'pdf_merge_util.dart';

/// Vector-first renderer for RGEN Pro custom templates.
///
/// Imported PDFs are placed as PDF templates (never screenshots), Latin text
/// and shapes stay vector, Bengali/mixed strings render cleanly with HarfBuzz
/// shaping via [BengaliPdfTextRenderer], and raster assets preserve original
/// bytes until the final PDF is serialized.
class CustomPdfService {
  static final Map<String, Uint8List> _bundleFontCache = {};

  static Future<Uint8List> render(
    CustomTemplate template,
    Map<String, String> data, {
    int batchIndex = 0,
  }) async {
    return renderBatchMerged(
      template,
      [data],
      startBatchIndex: batchIndex,
    );
  }

  /// Renders one or more records into a single combined vector PDF document.
  static Future<Uint8List> renderBatchMerged(
    CustomTemplate template,
    List<Map<String, String>> records, {
    int startBatchIndex = 0,
  }) async {
    if (template.pages.isEmpty) throw StateError('Template has no pages.');
    if (records.isEmpty) throw ArgumentError('At least one record is required.');

    final output = PdfDocument();
    output.pageSettings.margins.all = 0;
    final sourcePdfs = <String, PdfDocument>{};

    try {
      for (var r = 0; r < records.length; r++) {
        final data = records[r];
        final batchIndex = startBatchIndex + r;

        for (var pageIndex = 0; pageIndex < template.pages.length; pageIndex++) {
          final definition = template.pages[pageIndex];
          // Orientation first, then size — see [PdfMergeUtil]. Without this a
          // landscape custom template was emitted as a portrait page.
          final page = PdfMergeUtil.addSizedPage(
            output,
            Size(definition.widthPoints, definition.heightPoints),
          );
          final pageRect = Rect.fromLTWH(
            0,
            0,
            definition.widthPoints,
            definition.heightPoints,
          );

          // Page background color (supports white, ivory, dark banners, etc.)
          if (definition.backgroundColorArgb != 0xFFFFFFFF &&
              ((definition.backgroundColorArgb >> 24) & 0xFF) > 0) {
            page.graphics.drawRectangle(
              bounds: pageRect,
              brush: PdfSolidBrush(_pdfColor(definition.backgroundColorArgb)),
            );
          }

          final shouldDrawBackground = !definition.hideBackground;

          if (shouldDrawBackground) {
            if (definition.backgroundType == StudioBackgroundType.pdf &&
                definition.backgroundPath.isNotEmpty) {
              final path = template.resolvePath(definition.backgroundPath);
              if (await File(path).exists()) {
                final source = sourcePdfs[path] ??= PdfDocument(
                  inputBytes: await File(path).readAsBytes(),
                );
                if (definition.sourcePageIndex < source.pages.count) {
                  final background =
                      source.pages[definition.sourcePageIndex].createTemplate();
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
              }
            } else if (definition.backgroundType ==
                    StudioBackgroundType.image &&
                definition.backgroundPath.isNotEmpty) {
              final path = template.resolvePath(definition.backgroundPath);
              if (await File(path).exists()) {
                final bytes = await File(path).readAsBytes();
                final decoded = img.decodeImage(bytes);
                if (decoded != null &&
                    decoded.width > 0 &&
                    decoded.height > 0) {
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

          if (definition.showPageBorder && definition.pageBorderWidth > 0) {
            final m = definition.pageBorderMargin.clamp(2.0, 100.0);
            if (pageRect.width > m * 2 && pageRect.height > m * 2) {
              page.graphics.drawRectangle(
                bounds: Rect.fromLTWH(
                  m,
                  m,
                  pageRect.width - m * 2,
                  pageRect.height - m * 2,
                ),
                pen: PdfPen(
                  _pdfColor(definition.pageBorderColorArgb),
                  width: definition.pageBorderWidth,
                ),
              );
            }
          }

          if (definition.hideOriginalText && shouldDrawBackground) {
            for (final element in definition.elements) {
              if (element.type.isTextLike) {
                const pad = 4.0;
                final rRect = Rect.fromLTWH(
                  math.max(0.0, (element.x * definition.widthPoints) - pad),
                  math.max(0.0, (element.y * definition.heightPoints) - pad),
                  (element.width * definition.widthPoints) + pad * 2,
                  (element.height * definition.heightPoints) + pad * 2,
                );
                page.graphics.drawRectangle(
                  bounds: rRect,
                  brush: PdfSolidBrush(PdfColor(255, 255, 255)),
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
              pageNumber: pageIndex + 1,
              pageCount: template.pages.length,
            );
          }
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
    int batchIndex, {
    int pageNumber = 1,
    int pageCount = 1,
  }) async {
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
          _drawBoxDecoration(graphics, drawRect, element);
          final innerRect = element.padding > 0
              ? drawRect.deflate(
                  math.min(
                    element.padding,
                    math.min(drawRect.width, drawRect.height) * 0.35,
                  ),
                )
              : drawRect;
          await _drawText(
            graphics,
            innerRect,
            element,
            template,
            element.resolveValue(
              data,
              batchIndex: batchIndex,
              pageNumber: pageNumber,
              pageCount: pageCount,
            ),
          );
          break;
        case StudioElementType.image:
        case StudioElementType.photo:
        case StudioElementType.signature:
          _drawBoxDecoration(graphics, drawRect, element);
          final inner = element.padding > 0
              ? drawRect.deflate(
                  math.min(
                    element.padding,
                    math.min(drawRect.width, drawRect.height) * 0.35,
                  ),
                )
              : drawRect;
          await _drawImage(graphics, inner, element, template, data);
          break;
        case StudioElementType.checkbox:
          _drawCheckbox(
            graphics,
            drawRect,
            element,
            element.resolveValue(
              data,
              pageNumber: pageNumber,
              pageCount: pageCount,
            ),
          );
          break;
        case StudioElementType.qrCode:
          _drawCode(
            graphics,
            drawRect,
            element.resolveValue(
              data,
              batchIndex: batchIndex,
              pageNumber: pageNumber,
              pageCount: pageCount,
            ),
            qr: true,
            element: element,
          );
          break;
        case StudioElementType.barcode:
          await _drawBarcodeWithLabel(
            graphics,
            drawRect,
            element.resolveValue(
              data,
              batchIndex: batchIndex,
              pageNumber: pageNumber,
              pageCount: pageCount,
            ),
            element: element,
            template: template,
          );
          break;
        case StudioElementType.line:
          final pen = _penFor(element);
          graphics.drawLine(
            pen,
            Offset(drawRect.left, drawRect.center.dy),
            Offset(drawRect.right, drawRect.center.dy),
          );
          break;
        case StudioElementType.rectangle:
          _drawShapeRect(
            graphics,
            drawRect,
            pen: element.borderWidth > 0 ? _penFor(element) : null,
            brush: _brushOrNull(element.fillColorArgb),
            radius: element.borderRadius,
          );
          break;
        case StudioElementType.ellipse:
          graphics.drawEllipse(
            drawRect,
            pen: element.borderWidth > 0 ? _penFor(element) : null,
            brush: _brushOrNull(element.fillColorArgb),
          );
          break;
      }
    } finally {
      graphics.restore(state);
    }
  }

  static void _drawBoxDecoration(
    PdfGraphics graphics,
    Rect rect,
    StudioElement element,
  ) {
    final hasFill = ((element.fillColorArgb >> 24) & 0xFF) > 0;
    final hasBorder = element.borderWidth > 0;
    if (!hasFill && !hasBorder) return;
    _drawShapeRect(
      graphics,
      rect,
      pen: hasBorder ? _penFor(element) : null,
      brush: _brushOrNull(element.fillColorArgb),
      radius: element.borderRadius,
    );
  }

  static void _drawShapeRect(
    PdfGraphics graphics,
    Rect rect, {
    PdfPen? pen,
    PdfBrush? brush,
    double radius = 0,
  }) {
    final maxR = math.min(rect.width, rect.height) / 2;
    final r = radius.clamp(0.0, maxR);
    if (r < 0.5) {
      graphics.drawRectangle(bounds: rect, pen: pen, brush: brush);
      return;
    }
    final d = r * 2;
    final path = PdfPath();
    path.addArc(Rect.fromLTWH(rect.left, rect.top, d, d), 180, 90);
    path.addArc(Rect.fromLTWH(rect.right - d, rect.top, d, d), 270, 90);
    path.addArc(Rect.fromLTWH(rect.right - d, rect.bottom - d, d, d), 0, 90);
    path.addArc(Rect.fromLTWH(rect.left, rect.bottom - d, d, d), 90, 90);
    path.closeFigure();
    graphics.drawPath(path, pen: pen, brush: brush);
  }

  static PdfPen _penFor(StudioElement element) {
    return PdfPen(
      _pdfColor(element.borderColorArgb),
      width: math.max(0.25, element.borderWidth),
      dashStyle: element.dashed ? PdfDashStyle.dash : PdfDashStyle.solid,
    );
  }

  static Future<void> _drawText(
    PdfGraphics graphics,
    Rect rect,
    StudioElement element,
    CustomTemplate template,
    String text,
  ) async {
    if (text.isEmpty || rect.width <= 1 || rect.height <= 1) return;

    final alignment = switch (element.alignment) {
      StudioTextAlignment.left => PdfTextAlignment.left,
      StudioTextAlignment.center => PdfTextAlignment.center,
      StudioTextAlignment.right => PdfTextAlignment.right,
      StudioTextAlignment.justify => PdfTextAlignment.justify,
    };
    final vAlign = switch (element.verticalAlignment) {
      StudioVerticalAlignment.top => PdfVerticalAlignment.top,
      StudioVerticalAlignment.middle => PdfVerticalAlignment.middle,
      StudioVerticalAlignment.bottom => PdfVerticalAlignment.bottom,
    };

    if (BengaliPdfTextRenderer.containsBengali(text) &&
        element.fontFamily != 'custom') {
      await BengaliPdfTextRenderer.draw(
        graphics,
        text,
        rect: rect,
        fontSize: element.fontSize,
        minFontSize: element.minFontSize,
        colorArgb: element.colorArgb,
        bold: element.bold,
        italic: element.italic,
        multiline:
            element.type == StudioElementType.multilineText ||
            text.contains('\n'),
        autoFit: element.autoFit,
        alignment: alignment,
        verticalAlignment: vAlign,
      );
      if (element.underline) {
        graphics.drawLine(
          PdfPen(
            _pdfColor(element.colorArgb),
            width: math.max(0.5, element.fontSize / 18),
          ),
          Offset(rect.left, rect.bottom - 1),
          Offset(rect.right, rect.bottom - 1),
        );
      }
      return;
    }

    var size = element.fontSize;
    var font = await _fontFor(element, template, text, size);
    if (element.autoFit) {
      while (size > element.minFontSize &&
          !_textFits(
            font,
            text,
            rect,
            element.type == StudioElementType.multilineText,
            lineHeight: element.lineHeight,
          )) {
        size -= 0.5;
        font = await _fontFor(element, template, text, size);
      }
    }
    final extraLineSpacing = math.max(0.0, (element.lineHeight - 1.15) * size);
    final format = PdfStringFormat(
      alignment: alignment,
      lineAlignment: vAlign,
      characterSpacing: element.letterSpacing,
      lineSpacing: extraLineSpacing,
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

  static bool _textFits(
    PdfFont font,
    String text,
    Rect rect,
    bool multiline, {
    double lineHeight = 1.2,
  }) {
    if (!multiline && !text.contains('\n')) {
      return font.measureString(text).width <= rect.width &&
          font.height <= rect.height;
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
    return lines * font.height * math.max(1.0, lineHeight) <= rect.height;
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
    var bytes = await file.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
      graphics.drawImage(PdfBitmap(bytes), rect);
      return;
    }

    if (element.circularClip) {
      final size = math.min(decoded.width, decoded.height);
      final cropped = img.copyCrop(
        decoded,
        x: ((decoded.width - size) / 2).round(),
        y: ((decoded.height - size) / 2).round(),
        width: size,
        height: size,
      );
      final rgba = cropped.numChannels < 4
          ? cropped.convert(numChannels: 4)
          : cropped;
      final circle = img.copyCropCircle(rgba);
      bytes = Uint8List.fromList(img.encodePng(circle));
      final side = math.min(rect.width, rect.height);
      final circleRect = Rect.fromLTWH(
        rect.left + (rect.width - side) / 2,
        rect.top + (rect.height - side) / 2,
        side,
        side,
      );
      graphics.drawImage(PdfBitmap(bytes), circleRect);
      return;
    }

    if (element.imageFit == StudioImageFit.fill) {
      graphics.drawImage(PdfBitmap(bytes), rect);
      return;
    }

    if (element.imageFit == StudioImageFit.cover && rect.height > 0) {
      final targetAspect = rect.width / rect.height;
      final imgAspect = decoded.width / decoded.height;
      int cropW = decoded.width;
      int cropH = decoded.height;
      int cropX = 0;
      int cropY = 0;
      if (imgAspect > targetAspect) {
        cropW = (decoded.height * targetAspect).round().clamp(1, decoded.width);
        cropX = ((decoded.width - cropW) / 2).round();
      } else {
        cropH = (decoded.width / targetAspect).round().clamp(1, decoded.height);
        cropY = ((decoded.height - cropH) / 2).round();
      }
      final cropped = img.copyCrop(
        decoded,
        x: cropX,
        y: cropY,
        width: cropW,
        height: cropH,
      );
      bytes = Uint8List.fromList(img.encodePng(cropped));
      graphics.drawImage(PdfBitmap(bytes), rect);
      return;
    }

    final scale = math.min(
      rect.width / decoded.width,
      rect.height / decoded.height,
    );
    final width = decoded.width * scale;
    final height = decoded.height * scale;
    final fitted = Rect.fromLTWH(
      rect.left + (rect.width - width) / 2,
      rect.top + (rect.height - height) / 2,
      width,
      height,
    );
    graphics.drawImage(PdfBitmap(bytes), fitted);
  }

  static void _drawCheckbox(
    PdfGraphics graphics,
    Rect rect,
    StudioElement element,
    String value,
  ) {
    final side = math.min(rect.width, rect.height);
    final box = Rect.fromLTWH(
      rect.left + (rect.width - side) / 2,
      rect.top + (rect.height - side) / 2,
      side,
      side,
    );
    final borderWidth =
        element.borderWidth > 0 ? element.borderWidth : math.max(0.8, side / 24);
    final pen = PdfPen(_pdfColor(element.borderColorArgb), width: borderWidth);
    _drawShapeRect(
      graphics,
      box,
      pen: pen,
      brush: _brushOrNull(element.fillColorArgb),
      radius: element.borderRadius,
    );
    final checked = {
      '1',
      'true',
      'yes',
      'y',
      'x',
      'checked',
    }.contains(value.trim().toLowerCase());
    if (checked) {
      final checkColor = _pdfColor(element.colorArgb);
      if (element.checkboxStyle == StudioCheckboxStyle.solid) {
        _drawShapeRect(
          graphics,
          box.deflate(side * 0.20),
          brush: PdfSolidBrush(checkColor),
          radius: math.max(0.0, element.borderRadius * 0.6),
        );
      } else if (element.checkboxStyle == StudioCheckboxStyle.cross) {
        final p = PdfPen(checkColor, width: math.max(1.2, side / 10));
        graphics.drawLine(
          p,
          Offset(box.left + side * 0.22, box.top + side * 0.22),
          Offset(box.right - side * 0.22, box.bottom - side * 0.22),
        );
        graphics.drawLine(
          p,
          Offset(box.right - side * 0.22, box.top + side * 0.22),
          Offset(box.left + side * 0.22, box.bottom - side * 0.22),
        );
      } else {
        final checkPen = PdfPen(checkColor, width: math.max(1.2, side / 10));
        graphics.drawLine(
          checkPen,
          Offset(box.left + side * 0.20, box.top + side * 0.54),
          Offset(box.left + side * 0.43, box.bottom - side * 0.22),
        );
        graphics.drawLine(
          checkPen,
          Offset(box.left + side * 0.43, box.bottom - side * 0.22),
          Offset(box.right - side * 0.16, box.top + side * 0.20),
        );
      }
    }
  }

  static Future<void> _drawBarcodeWithLabel(
    PdfGraphics graphics,
    Rect rect,
    String value, {
    required StudioElement element,
    required CustomTemplate template,
  }) async {
    if (value.trim().isEmpty) return;
    if (!element.showBarcodeText ||
        element.barcodeType == StudioBarcodeType.dataMatrix) {
      _drawCode(graphics, rect, value, qr: false, element: element);
      return;
    }

    final textH = math.min(16.0, rect.height * 0.28);
    final codeRect = Rect.fromLTWH(
      rect.left,
      rect.top,
      rect.width,
      math.max(8.0, rect.height - textH - 2),
    );
    final labelRect = Rect.fromLTWH(
      rect.left,
      rect.bottom - textH,
      rect.width,
      textH,
    );
    _drawCode(graphics, codeRect, value, qr: false, element: element);
    final fontBytes = await _bundleFont('assets/fonts/NotoSans-Regular.ttf');
    var labelSize = math.max(5.0, (textH - 1.0) / 1.45);
    var font = PdfTrueTypeFont(fontBytes, labelSize);
    while (labelSize > 5.0 &&
        (font.height > labelRect.height ||
            font.measureString(value).width > labelRect.width)) {
      labelSize = math.max(5.0, labelSize - 0.5);
      font = PdfTrueTypeFont(fontBytes, labelSize);
    }
    graphics.drawString(
      value,
      font,
      brush: PdfSolidBrush(_pdfColor(element.colorArgb)),
      bounds: labelRect,
      format: PdfStringFormat(
        alignment: PdfTextAlignment.center,
        lineAlignment: PdfVerticalAlignment.middle,
      ),
    );
  }

  static Barcode barcodeFor(StudioBarcodeType type) => switch (type) {
    StudioBarcodeType.code128 => Barcode.code128(),
    StudioBarcodeType.code39 => Barcode.code39(),
    StudioBarcodeType.ean13 => Barcode.ean13(),
    StudioBarcodeType.dataMatrix => Barcode.dataMatrix(),
  };

  static void _drawCode(
    PdfGraphics graphics,
    Rect rect,
    String value, {
    required bool qr,
    required StudioElement element,
  }) {
    if (value.trim().isEmpty) return;
    try {
      final width = math.max(200, (rect.width * 4).round());
      final height = qr ? width : math.max(100, (rect.height * 4).round());
      final canvas = img.Image(width: width, height: height);
      img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
      final bc = qr ? Barcode.qrCode() : barcodeFor(element.barcodeType);
      drawBarcode(
        canvas,
        bc,
        value,
        width: width,
        height: height,
        color: ((element.colorArgb >> 24) & 0xFF) == 0
            ? 0xFF000000
            : element.colorArgb,
      );
      graphics.drawImage(
        PdfBitmap(Uint8List.fromList(img.encodePng(canvas))),
        rect,
      );
    } catch (_) {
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
