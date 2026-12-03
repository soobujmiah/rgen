import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/routine_model.dart';
import 'bengali_pdf_text.dart';
import 'date_fields.dart';

class RoutinePdfService {
  static final Map<String, Uint8List> _assetCache = {};

  static Future<Uint8List> _loadAsset(String path) async {
    final cached = _assetCache[path];
    if (cached != null) return cached;
    final data = await rootBundle.load(path);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    _assetCache[path] = bytes;
    return bytes;
  }

  /// Official Class Routine PDF generator.
  ///
  /// Uses the pristine vector `assets/routine_template.pdf` directly without
  /// altering any line, typography, notice, or signature of the original
  /// template design—updating only the Publishing Date field.
  static Future<Uint8List> generatePdf(String publishingDate) async {
    final templateBytes = await _loadAsset('assets/routine_template.pdf');
    final document = PdfDocument(inputBytes: templateBytes);
    final page = document.pages[0];

    final fontBytes = await _loadAsset('assets/fonts/NotoSerif-Regular.ttf');
    final font = PdfTrueTypeFont(fontBytes, 15.98);

    final cleanDate = DateFields.slashDate(publishingDate);
    final dateText = cleanDate.isNotEmpty
        ? 'Publishing Date: $cleanDate'
        : 'Publishing Date: ------------------';

    page.graphics.drawString(
      dateText,
      font,
      brush: PdfBrushes.black,
      bounds: const Rect.fromLTWH(550.0, 137.64, 253.0, 28.0),
      format: PdfStringFormat(alignment: PdfTextAlignment.right),
    );

    final bytes = Uint8List.fromList(document.saveSync());
    document.dispose();
    return bytes;
  }

  /// Renders a [RoutineModel]. Preserves `assets/routine_template.pdf`
  /// directly whenever the official header/table/footer design is intact, and
  /// cleanly extends to customized schedules/multi-page layouts when edited.
  static Future<Uint8List> generateFromModel(RoutineModel routine) async {
    routine.syncRowCells();

    if (routine.matchesOfficialHeaderAndFooter && routine.matchesOfficialTable) {
      final hasClassDates =
          routine.rows.any((r) => r.classDate.trim().isNotEmpty);
      if (!hasClassDates) {
        return generatePdf(routine.publishingDate);
      }

      // Overlay ONLY Publishing Date + optional class dates onto pristine template.
      final templateBytes = await _loadAsset('assets/routine_template.pdf');
      final doc = PdfDocument(inputBytes: templateBytes);
      final page = doc.pages[0];
      final serifRegBytes =
          await _loadAsset('assets/fonts/NotoSerif-Regular.ttf');
      final dateFont = PdfTrueTypeFont(serifRegBytes, 15.98);

      final cleanDate = DateFields.slashDate(routine.publishingDate);
      final dateText = cleanDate.isNotEmpty
          ? 'Publishing Date: $cleanDate'
          : 'Publishing Date: ------------------';
      page.graphics.drawString(
        dateText,
        dateFont,
        brush: PdfBrushes.black,
        bounds: const Rect.fromLTWH(550.0, 137.64, 253.0, 28.0),
        format: PdfStringFormat(alignment: PdfTextAlignment.right),
      );

      // Exact y positions inside Friday & Saturday Day cells of assets/routine_template.pdf
      const dayDateRects = [
        Rect.fromLTWH(34.0, 236.0, 106.0, 20.0),
        Rect.fromLTWH(34.0, 321.0, 106.0, 20.0),
      ];
      final classDateFont = PdfTrueTypeFont(serifRegBytes, 10.0);
      for (var i = 0; i < routine.rows.length && i < dayDateRects.length; i++) {
        final d = DateFields.normalizeEmbedded(routine.rows[i].classDate);
        if (d.isEmpty) continue;
        page.graphics.drawString(
          d,
          classDateFont,
          brush: PdfSolidBrush(PdfColor(30, 58, 138)),
          bounds: dayDateRects[i],
          format: PdfStringFormat(alignment: PdfTextAlignment.center),
        );
      }

      final out = Uint8List.fromList(doc.saveSync());
      doc.dispose();
      return out;
    }

    // If header & footer match the official template and custom rows fit within
    // the table band (y = 156..358), preserve the original vector header/notice/signatures!
    if (routine.matchesOfficialHeaderAndFooter && routine.rows.length <= 2) {
      final templateBytes = await _loadAsset('assets/routine_template.pdf');
      final doc = PdfDocument(inputBytes: templateBytes);
      final page = doc.pages[0];
      final serifRegBytes =
          await _loadAsset('assets/fonts/NotoSerif-Regular.ttf');
      final serifBoldBytes =
          await _loadAsset('assets/fonts/NotoSerif-Bold.ttf');
      final sansBoldBytes = await _loadAsset('assets/fonts/NotoSans-Bold.ttf');

      PdfFont serifReg(double s) => PdfTrueTypeFont(serifRegBytes, s);
      PdfFont serifBold(double s) => PdfTrueTypeFont(serifBoldBytes, s);
      PdfFont sansBold(double s) => PdfTrueTypeFont(sansBoldBytes, s);

      final cleanDate = DateFields.slashDate(routine.publishingDate);
      final dateText = cleanDate.isNotEmpty
          ? 'Publishing Date: $cleanDate'
          : 'Publishing Date: ------------------';
      page.graphics.drawString(
        dateText,
        serifReg(15.98),
        brush: PdfBrushes.black,
        bounds: const Rect.fromLTWH(550.0, 137.64, 253.0, 28.0),
        format: PdfStringFormat(alignment: PdfTextAlignment.right),
      );

      // Cover ONLY the table rectangle cleanly with white, keeping header, notice & signatures untouched.
      page.graphics.drawRectangle(
        bounds: const Rect.fromLTWH(30.0, 155.0, 782.0, 202.0),
        brush: PdfSolidBrush(PdfColor(255, 255, 255)),
      );

      const marginX = 32.3;
      const contentW = 776.2;
      const dayColW = 110.2;
      final colWidths = _computeColumnWidths(
        routine.columns,
        availableWidth: contentW - dayColW,
      );

      var y = await _drawTableHeader(
        page.graphics,
        routine,
        xStart: marginX,
        y: 158.0,
        dayColW: dayColW,
        colWidths: colWidths,
        headerH: 24.0,
        serifBold: serifBold,
      );
      final rowH = routine.rows.length == 1 ? 168.0 : 85.0;
      for (final row in routine.rows) {
        y = await _drawRow(
          page.graphics,
          row,
          routine.columns,
          xStart: marginX,
          y: y,
          dayColW: dayColW,
          colWidths: colWidths,
          rowH: rowH,
          serifReg: serifReg,
          serifBold: serifBold,
          sansBold: sansBold,
        );
      }

      final out = Uint8List.fromList(doc.saveSync());
      doc.dispose();
      return out;
    }

    // Full dynamic rendering when custom headers/footers or 3+ rows are used.
    return _generateDynamic(routine);
  }

  static Future<Uint8List> _generateDynamic(RoutineModel routine) async {
    final doc = PdfDocument();
    doc.pageSettings.margins.all = 0;
    const pageW = 841.89;
    const pageH = 595.28;
    doc.pageSettings.size = const Size(pageW, pageH);
    doc.pageSettings.orientation = PdfPageOrientation.landscape;

    final serifRegBytes = await _loadAsset('assets/fonts/NotoSerif-Regular.ttf');
    final serifBoldBytes = await _loadAsset('assets/fonts/NotoSerif-Bold.ttf');
    final sansBoldBytes = await _loadAsset('assets/fonts/NotoSans-Bold.ttf');

    PdfFont serifReg(double size) => PdfTrueTypeFont(serifRegBytes, size);
    PdfFont serifBold(double size) => PdfTrueTypeFont(serifBoldBytes, size);
    PdfFont sansBold(double size) => PdfTrueTypeFont(sansBoldBytes, size);

    const marginX = 32.3;
    const contentW = 776.2;
    const dayColW = 110.2;

    final colWidths = _computeColumnWidths(
      routine.columns,
      availableWidth: contentW - dayColW,
    );

    var page = doc.pages.add();
    var cursorY = await _drawHeader(
      page.graphics,
      routine,
      marginX: marginX,
      contentW: contentW,
      serifReg: serifReg,
      serifBold: serifBold,
    );

    const headerH = 24.0;
    cursorY = await _drawTableHeader(
      page.graphics,
      routine,
      xStart: marginX,
      y: cursorY,
      dayColW: dayColW,
      colWidths: colWidths,
      headerH: headerH,
      serifBold: serifBold,
    );

    const bottomMargin = 28.0;
    const footerReserve = 178.0;

    for (var i = 0; i < routine.rows.length; i++) {
      final row = routine.rows[i];
      final rowH = _measureRowHeight(row, routine.columns, colWidths);
      final isLastRow = i == routine.rows.length - 1;
      final limitY =
          isLastRow ? (pageH - footerReserve) : (pageH - bottomMargin);

      if (cursorY + rowH > limitY && i > 0) {
        page = doc.pages.add();
        cursorY = 32.0;
        cursorY = await _drawTableHeader(
          page.graphics,
          routine,
          xStart: marginX,
          y: cursorY,
          dayColW: dayColW,
          colWidths: colWidths,
          headerH: headerH,
          serifBold: serifBold,
        );
      }

      cursorY = await _drawRow(
        page.graphics,
        row,
        routine.columns,
        xStart: marginX,
        y: cursorY,
        dayColW: dayColW,
        colWidths: colWidths,
        rowH: rowH,
        serifReg: serifReg,
        serifBold: serifBold,
        sansBold: sansBold,
      );
    }

    if (cursorY + 165 > pageH - 12) {
      page = doc.pages.add();
      cursorY = 40.0;
    }

    await _drawFooter(
      page.graphics,
      routine,
      marginX: marginX,
      contentW: contentW,
      startY: math.min(pageH - 165.0, math.max(cursorY + 16.0, 368.0)),
      serifBold: serifBold,
    );

    final bytes = Uint8List.fromList(doc.saveSync());
    doc.dispose();
    return bytes;
  }

  static List<double> _computeColumnWidths(
    List<RoutineColumn> columns, {
    required double availableWidth,
  }) {
    if (columns.isEmpty) return const [];
    final totalWeight = columns.fold<double>(
      0.0,
      (sum, c) => sum + math.max(0.2, c.weight),
    );
    return columns
        .map((c) => availableWidth * (math.max(0.2, c.weight) / totalWeight))
        .toList();
  }

  static double _measureRowHeight(
    RoutineRow row,
    List<RoutineColumn> columns,
    List<double> colWidths,
  ) {
    var maxLines = row.classDate.trim().isNotEmpty ? 3 : 2;
    for (var i = 0; i < columns.length && i < row.cells.length; i++) {
      final cell = row.cells[i];
      var lines = 0;
      if (cell.timeText.trim().isNotEmpty) lines++;
      lines += cell.bodyLines.where((l) => l.trim().isNotEmpty).length;
      if (cell.statusText.trim().isNotEmpty) lines++;
      if (lines > maxLines) maxLines = lines;
    }
    return math.max(82.0, 22.0 + maxLines * 15.5);
  }

  static Future<double> _drawHeader(
    PdfGraphics graphics,
    RoutineModel routine, {
    required double marginX,
    required double contentW,
    required PdfFont Function(double) serifReg,
    required PdfFont Function(double) serifBold,
  }) async {
    var y = 26.0;
    await _drawSmartText(
      graphics,
      routine.instituteName,
      rect: Rect.fromLTWH(marginX, y, contentW, 34),
      fontSize: 23.0,
      bold: true,
      alignment: PdfTextAlignment.center,
      serifReg: serifReg,
      serifBold: serifBold,
    );
    y += 33.0;

    if (routine.instituteLocation.trim().isNotEmpty) {
      await _drawSmartText(
        graphics,
        routine.instituteLocation,
        rect: Rect.fromLTWH(marginX, y, contentW, 24),
        fontSize: 15.5,
        bold: false,
        alignment: PdfTextAlignment.center,
        serifReg: serifReg,
        serifBold: serifBold,
      );
      y += 23.0;
    }

    if (routine.routineTitle.trim().isNotEmpty) {
      await _drawSmartText(
        graphics,
        routine.routineTitle,
        rect: Rect.fromLTWH(marginX, y, contentW, 24),
        fontSize: 15.5,
        bold: false,
        alignment: PdfTextAlignment.center,
        serifReg: serifReg,
        serifBold: serifBold,
      );
      y += 23.0;
    }

    if (routine.courseTitle.trim().isNotEmpty) {
      await _drawSmartText(
        graphics,
        routine.courseTitle,
        rect: Rect.fromLTWH(marginX, y, contentW, 24),
        fontSize: 15.5,
        bold: true,
        alignment: PdfTextAlignment.center,
        serifReg: serifReg,
        serifBold: serifBold,
      );
      y += 24.0;
    }

    final cleanDate = DateFields.slashDate(routine.publishingDate);
    final dateLabel = routine.publishingDateLabel.trim().isEmpty
        ? 'Publishing Date:'
        : routine.publishingDateLabel.trim();
    final dateLine = cleanDate.isNotEmpty
        ? '$dateLabel $cleanDate'
        : '$dateLabel ------------------';
    await _drawSmartText(
      graphics,
      dateLine,
      rect: Rect.fromLTWH(marginX, y + 2, contentW, 24),
      fontSize: 15.0,
      bold: false,
      alignment: PdfTextAlignment.right,
      serifReg: serifReg,
      serifBold: serifBold,
    );

    return math.max(160.0, y + 28.0);
  }

  static Future<double> _drawTableHeader(
    PdfGraphics graphics,
    RoutineModel routine, {
    required double xStart,
    required double y,
    required double dayColW,
    required List<double> colWidths,
    required double headerH,
    required PdfFont Function(double) serifBold,
  }) async {
    final borderPen = PdfPen(PdfColor(0, 0, 0), width: 0.8);

    var x = xStart;
    final dayRect = Rect.fromLTWH(x, y, dayColW, headerH);
    graphics.drawRectangle(bounds: dayRect, pen: borderPen);
    await _drawSmartText(
      graphics,
      'Day',
      rect: dayRect.deflate(2),
      fontSize: 11.5,
      bold: true,
      alignment: PdfTextAlignment.center,
      serifReg: serifBold,
      serifBold: serifBold,
    );
    x += dayColW;

    for (var i = 0; i < routine.columns.length; i++) {
      final w = colWidths[i];
      final cellRect = Rect.fromLTWH(x, y, w, headerH);
      graphics.drawRectangle(bounds: cellRect, pen: borderPen);
      await _drawSmartText(
        graphics,
        routine.columns[i].header,
        rect: cellRect.deflate(2),
        fontSize: w < 60 ? 9.5 : 11.5,
        bold: true,
        alignment: PdfTextAlignment.center,
        serifReg: serifBold,
        serifBold: serifBold,
      );
      x += w;
    }

    return y + headerH;
  }

  static Future<double> _drawRow(
    PdfGraphics graphics,
    RoutineRow row,
    List<RoutineColumn> columns, {
    required double xStart,
    required double y,
    required double dayColW,
    required List<double> colWidths,
    required double rowH,
    required PdfFont Function(double) serifReg,
    required PdfFont Function(double) serifBold,
    required PdfFont Function(double) sansBold,
  }) async {
    final borderPen = PdfPen(PdfColor(0, 0, 0), width: 0.8);
    var x = xStart;

    final dayRect = Rect.fromLTWH(x, y, dayColW, rowH);
    graphics.drawRectangle(bounds: dayRect, pen: borderPen);

    final hasDate = row.classDate.trim().isNotEmpty;
    if (hasDate) {
      final midY = y + rowH / 2;
      await _drawSmartText(
        graphics,
        row.dayName,
        rect: Rect.fromLTWH(x + 4, midY - 21, dayColW - 8, 20),
        fontSize: 12.0,
        bold: true,
        alignment: PdfTextAlignment.center,
        serifReg: serifReg,
        serifBold: serifBold,
      );
      await _drawSmartText(
        graphics,
        DateFields.normalizeEmbedded(row.classDate),
        rect: Rect.fromLTWH(x + 4, midY + 1, dayColW - 8, 20),
        fontSize: 10.0,
        bold: false,
        colorArgb: 0xFF1E3A8A,
        alignment: PdfTextAlignment.center,
        serifReg: serifReg,
        serifBold: serifBold,
      );
    } else {
      await _drawSmartText(
        graphics,
        row.dayName,
        rect: dayRect.deflate(4),
        fontSize: 12.0,
        bold: true,
        alignment: PdfTextAlignment.center,
        serifReg: serifReg,
        serifBold: serifBold,
      );
    }
    x += dayColW;

    for (var i = 0; i < columns.length; i++) {
      final w = colWidths[i];
      final cellRect = Rect.fromLTWH(x, y, w, rowH);
      final cell = i < row.cells.length ? row.cells[i] : RoutineCell();

      PdfBrush? bgBrush;
      final bgAlpha = (cell.highlightBgArgb >> 24) & 0xFF;
      if (bgAlpha > 0) {
        bgBrush = PdfSolidBrush(
          PdfColor(
            (cell.highlightBgArgb >> 16) & 0xFF,
            (cell.highlightBgArgb >> 8) & 0xFF,
            cell.highlightBgArgb & 0xFF,
          ),
        );
      }
      graphics.drawRectangle(bounds: cellRect, pen: borderPen, brush: bgBrush);

      if (!cell.isEmpty) {
        await _drawCellLines(
          graphics,
          cell,
          rect: cellRect.deflate(3.5),
          serifReg: serifReg,
          serifBold: serifBold,
          sansBold: sansBold,
        );
      }
      x += w;
    }

    return y + rowH;
  }

  static Future<void> _drawCellLines(
    PdfGraphics graphics,
    RoutineCell cell, {
    required Rect rect,
    required PdfFont Function(double) serifReg,
    required PdfFont Function(double) serifBold,
    required PdfFont Function(double) sansBold,
  }) async {
    final entries = <_CellLineSpec>[
      if (cell.timeText.trim().isNotEmpty)
        _CellLineSpec(cell.timeText.trim(), bold: false, colorArgb: 0xFF000000),
      for (final line in cell.bodyLines)
        if (line.trim().isNotEmpty)
          _CellLineSpec(line.trim(), bold: false, colorArgb: 0xFF000000),
      if (cell.statusText.trim().isNotEmpty)
        _CellLineSpec(
          cell.statusText.trim(),
          bold: true,
          colorArgb: cell.statusColorArgb,
        ),
    ];
    if (entries.isEmpty) return;

    final baseFontSize = rect.width < 80 ? 8.5 : 10.8;
    final lineHeight = math.min(
      rect.height / entries.length,
      baseFontSize * 1.48,
    );
    final totalHeight = lineHeight * entries.length;
    var y = rect.top + math.max(0.0, (rect.height - totalHeight) / 2);

    for (final entry in entries) {
      await _drawSmartText(
        graphics,
        entry.text,
        rect: Rect.fromLTWH(rect.left, y, rect.width, lineHeight),
        fontSize: math.min(baseFontSize, lineHeight / 1.45),
        minFontSize: 5.5,
        bold: entry.bold,
        colorArgb: entry.colorArgb,
        alignment: PdfTextAlignment.center,
        serifReg: serifReg,
        serifBold: sansBold,
      );
      y += lineHeight;
    }
  }

  static Future<void> _drawFooter(
    PdfGraphics graphics,
    RoutineModel routine, {
    required double marginX,
    required double contentW,
    required double startY,
    required PdfFont Function(double) serifBold,
  }) async {
    if (routine.noticeText.trim().isNotEmpty) {
      await _drawSmartText(
        graphics,
        routine.noticeText.trim(),
        rect: Rect.fromLTWH(marginX, startY, contentW, 26),
        fontSize: 13.5,
        bold: true,
        colorArgb: routine.noticeColorArgb,
        alignment: PdfTextAlignment.center,
        serifReg: serifBold,
        serifBold: serifBold,
      );
    }

    if (!routine.includeSignatures) return;

    final sigTop = startY + 56.0;
    final leftBytes = await _loadSignatureBytes(
      routine.leftSignaturePath,
      fallbackAsset: 'assets/images/sig_routine_admin.png',
    );
    final rightBytes = await _loadSignatureBytes(
      routine.rightSignaturePath,
      fallbackAsset: 'assets/images/sig_routine_coordinator.png',
    );

    if (leftBytes != null) {
      graphics.drawImage(
        PdfBitmap(leftBytes),
        Rect.fromLTWH(64, sigTop, 88, 72),
      );
    }
    if (rightBytes != null) {
      graphics.drawImage(
        PdfBitmap(rightBytes),
        Rect.fromLTWH(628, sigTop + 8, 145, 52),
      );
    }

    final labelY = sigTop + 76.0;
    if (routine.leftSignerTitle.trim().isNotEmpty) {
      await _drawSmartText(
        graphics,
        routine.leftSignerTitle.trim(),
        rect: Rect.fromLTWH(marginX, labelY, 210, 22),
        fontSize: 12.5,
        bold: true,
        alignment: PdfTextAlignment.center,
        serifReg: serifBold,
        serifBold: serifBold,
      );
    }
    if (routine.rightSignerTitle.trim().isNotEmpty) {
      await _drawSmartText(
        graphics,
        routine.rightSignerTitle.trim(),
        rect: Rect.fromLTWH(marginX + contentW - 210, labelY, 210, 22),
        fontSize: 12.5,
        bold: true,
        alignment: PdfTextAlignment.center,
        serifReg: serifBold,
        serifBold: serifBold,
      );
    }
  }

  static Future<Uint8List?> _loadSignatureBytes(
    String customPath, {
    required String fallbackAsset,
  }) async {
    if (customPath.trim().isNotEmpty) {
      final f = File(customPath.trim());
      if (await f.exists()) {
        return f.readAsBytes();
      }
    }
    try {
      return await _loadAsset(fallbackAsset);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _drawSmartText(
    PdfGraphics graphics,
    String text, {
    required Rect rect,
    required double fontSize,
    double minFontSize = 6.5,
    int colorArgb = 0xFF000000,
    bool bold = false,
    PdfTextAlignment alignment = PdfTextAlignment.left,
    required PdfFont Function(double) serifReg,
    required PdfFont Function(double) serifBold,
  }) async {
    if (text.trim().isEmpty || rect.width <= 1 || rect.height <= 1) return;
    if (BengaliPdfTextRenderer.containsBengali(text)) {
      await BengaliPdfTextRenderer.draw(
        graphics,
        text,
        rect: rect,
        fontSize: fontSize,
        minFontSize: minFontSize,
        colorArgb: colorArgb,
        bold: bold,
        multiline: false,
        autoFit: true,
        alignment: alignment,
        verticalAlignment: PdfVerticalAlignment.middle,
      );
      return;
    }

    var currentSize = fontSize;
    var font = bold ? serifBold(currentSize) : serifReg(currentSize);
    while (currentSize > minFontSize &&
        (font.measureString(text).width > rect.width ||
            font.height > rect.height)) {
      currentSize -= 0.5;
      font = bold ? serifBold(currentSize) : serifReg(currentSize);
    }
    final color = PdfColor(
      (colorArgb >> 16) & 0xFF,
      (colorArgb >> 8) & 0xFF,
      colorArgb & 0xFF,
    );
    graphics.drawString(
      text,
      font,
      brush: PdfSolidBrush(color),
      bounds: rect,
      format: PdfStringFormat(
        alignment: alignment,
        lineAlignment: PdfVerticalAlignment.middle,
      ),
    );
  }
}

class _CellLineSpec {
  final String text;
  final bool bold;
  final int colorArgb;

  const _CellLineSpec(
    this.text, {
    required this.bold,
    required this.colorArgb,
  });
}
