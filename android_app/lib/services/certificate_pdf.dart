import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../models/certificate_model.dart';
import 'date_fields.dart';
import 'text_metrics.dart';

class _WordSpan {
  final String text;
  final PdfFont font;
  final double width;

  /// Joins the previous word with no space between them (punctuation that
  /// follows a bold name, e.g. the comma in "Akther, Father's Name").
  final bool glued;
  double x = 0;

  _WordSpan(this.text, this.font, this.width, {this.glued = false});
}

class _SpanItem {
  final String text;
  final PdfFont font;

  _SpanItem(this.text, this.font);
}

class CertificatePdfService {
  static Future<Uint8List> generatePdf(CertificateModel data) async {
    if (data.template == CertificateTemplates.scanUhfpo) {
      return _generateScanPdf(data);
    }

    // 1. Load the pristine vector certificate template
    final ByteData templateData = await rootBundle.load('assets/certificate_template.pdf');
    final PdfDocument document = PdfDocument(inputBytes: templateData.buffer.asUint8List());
    final PdfPage page = document.pages[0];

    // 2. Load custom TrueType fonts
    final ByteData fontItalicData = await rootBundle.load('assets/fonts/NotoSerif-Italic.ttf');
    final ByteData fontBoldItalicData = await rootBundle.load('assets/fonts/NotoSerif-BoldItalic.ttf');
    final ByteData fontSansBoldData = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    final ByteData fontSansRegularData = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');

    final PdfFont fontItalic = PdfTrueTypeFont(fontItalicData.buffer.asUint8List(), 12);
    final PdfFont fontBoldItalic = PdfTrueTypeFont(fontBoldItalicData.buffer.asUint8List(), 12);
    final PdfFont fontSansBold = PdfTrueTypeFont(fontSansBoldData.buffer.asUint8List(), 12);
    final PdfFont fontSansRegular = PdfTrueTypeFont(fontSansRegularData.buffer.asUint8List(), 11);

    // 3. Draw SL NO (Top Left)
    final String slVal = data.slNo.trim();
    if (slVal.isNotEmpty) {
      page.graphics.drawString(
        'SL NO: $slVal',
        fontSansBold,
        brush: PdfBrushes.black,
        bounds: const Rect.fromLTWH(39.55, 135.62, 300, 20),
      );
    } else {
      page.graphics.drawString(
        'SL NO:',
        fontSansBold,
        brush: PdfBrushes.black,
        bounds: const Rect.fromLTWH(39.55, 135.62, 300, 20),
      );
    }

    // 4. Draw Date (Top Right)
    final String dateVal = DateFields.certificateDate(data.date);
    final String dateText = dateVal.isNotEmpty ? 'Date: $dateVal' : 'Date:--------------------';
    final PdfStringFormat rightAlign = PdfStringFormat(alignment: PdfTextAlignment.right);
    page.graphics.drawString(
      dateText,
      fontSansBold,
      brush: PdfBrushes.black,
      bounds: const Rect.fromLTWH(500.0, 119.27, 250.0, 20),
      format: rightAlign,
    );

    // 5. Draw Dynamic Body Paragraph with exact justification & font styling
    final List<_SpanItem> spans = _paragraphSpans(data, fontItalic, fontBoldItalic);

    _drawJustifiedParagraph(page, spans, left: 39.55, top: 185.87, width: 764.55, indent: 34.3, leading: 20.45);

    // 6. Draw Table Dynamic Data
    page.graphics.drawString(
      data.placement.trim().isNotEmpty ? data.placement.trim() : 'Emergency, Indoor & Outdoor',
      fontSansRegular,
      brush: PdfBrushes.black,
      bounds: const Rect.fromLTWH(40.0, 309.59, 170.0, 30.0),
    );

    page.graphics.drawString(
      _orDefault(DateFields.certificateDate(data.fromDate), '03-11-2025'),
      fontSansRegular,
      brush: PdfBrushes.black,
      bounds: const Rect.fromLTWH(220.4, 309.59, 90.0, 30.0),
    );

    page.graphics.drawString(
      _orDefault(DateFields.certificateDate(data.toDate), '02-02-2026'),
      fontSansRegular,
      brush: PdfBrushes.black,
      bounds: const Rect.fromLTWH(317.3, 309.59, 90.0, 30.0),
    );

    page.graphics.drawString(
      data.totalMonths.trim().isNotEmpty ? data.totalMonths.trim() : '03 (Three)',
      fontSansRegular,
      brush: PdfBrushes.black,
      bounds: const Rect.fromLTWH(414.2, 309.59, 90.0, 30.0),
    );

    // 7. Draw Rating Checkmark if specified
    final String rating = data.rating.toLowerCase().trim();
    if (rating.isNotEmpty) {
      final PdfPen checkPen = PdfPen(PdfColor(0, 0, 0), width: 1.3);
      if (rating == 'good') {
        page.graphics.drawLine(checkPen, const Offset(277.5, 381.5), const Offset(279.5, 384.5));
        page.graphics.drawLine(checkPen, const Offset(279.5, 384.5), const Offset(284.0, 377.0));
      } else if (rating.contains('very')) {
        page.graphics.drawLine(checkPen, const Offset(337.0, 381.5), const Offset(339.0, 384.5));
        page.graphics.drawLine(checkPen, const Offset(339.0, 384.5), const Offset(343.5, 377.0));
      } else if (rating.contains('excellent')) {
        page.graphics.drawLine(checkPen, const Offset(425.5, 381.5), const Offset(427.5, 384.5));
        page.graphics.drawLine(checkPen, const Offset(427.5, 384.5), const Offset(432.0, 377.0));
      }
    }

    // 8. Save PDF bytes
    final List<int> bytes = document.saveSync();
    document.dispose();
    return Uint8List.fromList(bytes);
  }

  // ---------------------------------------------------------------------
  //  UHFPO scan template
  // ---------------------------------------------------------------------
  // The background is a 300 dpi scan of an issued certificate with every
  // student-specific mark removed (see tools/scan_template). Seal and
  // signature are separate transparent layers, so each can be switched off
  // and the space is left empty for a wet seal / signature. The same fields
  // as the classic template are filled in, set in the scan's own typefaces
  // (Times New Roman italic body, Arial bold elsewhere) via their
  // metric-compatible Liberation equivalents.
  static Future<Uint8List> _generateScanPdf(CertificateModel data) async {
    final PdfDocument document = PdfDocument();
    document.pageSettings.orientation = PdfPageOrientation.landscape;
    document.pageSettings.size = PdfPageSize.a4;
    document.pageSettings.margins.all = 0;
    final PdfPage page = document.pages.add();
    final Size pageSize = page.getClientSize();

    page.graphics.drawImage(
      PdfBitmap(await _loadBytes(ScanLayout.backgroundAsset)),
      Rect.fromLTWH(0, 0, pageSize.width, pageSize.height),
    );
    if (data.includeSeal) {
      page.graphics.drawImage(
          PdfBitmap(await _loadBytes(ScanLayout.sealAsset)), ScanLayout.seal);
    }
    if (data.includeSignature) {
      page.graphics.drawImage(
          PdfBitmap(await _loadBytes(ScanLayout.signatureAsset)),
          ScanLayout.signature);
    }

    final Uint8List italicBytes = await _loadBytes(ScanLayout.serifItalicAsset);
    final Uint8List boldItalicBytes = await _loadBytes(ScanLayout.serifBoldItalicAsset);
    final Uint8List sansBoldBytes = await _loadBytes(ScanLayout.sansBoldAsset);

    // Serial number, after the printed "SL. No:" label (optional).
    final String slVal = data.slNo.trim();
    if (data.includeSerial && slVal.isNotEmpty) {
      final PdfFont font = PdfTrueTypeFont(sansBoldBytes, ScanLayout.labelSize);
      page.graphics.drawString(
        slVal,
        font,
        brush: PdfBrushes.black,
        bounds: Rect.fromLTWH(
            ScanLayout.serialLeft,
            ScanLayout.topFor(ScanLayout.serialBaseline, font.size, ScanLayout.sansAscent),
            200,
            font.size * 1.4),
      );
    }

    // Issue date, centred on the dotted rule after the printed "Date :" label (optional).
    final String dateVal = DateFields.certificateDate(data.date);
    if (data.includeDate && dateVal.isNotEmpty) {
      final PdfFont font =
          _fittedFont(sansBoldBytes, dateVal, ScanLayout.dateWidth, ScanLayout.labelSize, 8);
      page.graphics.drawString(
        dateVal,
        font,
        brush: PdfBrushes.black,
        bounds: Rect.fromLTWH(
            ScanLayout.dateLeft,
            ScanLayout.topFor(ScanLayout.dateBaseline, font.size, ScanLayout.sansAscent),
            ScanLayout.dateWidth,
            font.size * 1.4),
        format: PdfStringFormat(alignment: PdfTextAlignment.center),
      );
    }

    // Body paragraph: same wording as the classic template. Shrinks in half-point
    // steps if long names would need a fifth line (it would run into the table).
    double size = ScanLayout.paragraphSize;
    late List<List<_WordSpan>> lines;
    while (true) {
      final PdfFont fontItalic = PdfTrueTypeFont(italicBytes, size);
      final PdfFont fontBoldItalic = PdfTrueTypeFont(boldItalicBytes, size);
      lines = _buildLines(
          _paragraphSpans(data, fontItalic, fontBoldItalic), ScanLayout.paragraphWidth, 0,
          gluePunctuation: true);
      if (lines.length <= ScanLayout.paragraphMaxLines || size <= ScanLayout.paragraphMinSize) break;
      size -= 0.5;
    }
    _drawLines(
      page,
      lines,
      left: ScanLayout.paragraphLeft,
      top: ScanLayout.topFor(ScanLayout.paragraphBaseline, size, ScanLayout.serifAscent),
      width: ScanLayout.paragraphWidth,
      indent: 0,
      leading: ScanLayout.paragraphLeading,
    );

    // Table data row, centred in each cell.
    final PdfFont cellFont = PdfTrueTypeFont(sansBoldBytes, ScanLayout.cellSize);
    final PdfStringFormat centred = PdfStringFormat(
        alignment: PdfTextAlignment.center, lineAlignment: PdfVerticalAlignment.middle);
    final List<String> cells = [
      data.placement.trim().isNotEmpty ? data.placement.trim() : 'Emergency, Indoor & Outdoor',
      _orDefault(DateFields.certificateDate(data.fromDate), '03-11-2025'),
      _orDefault(DateFields.certificateDate(data.toDate), '02-02-2026'),
      data.totalMonths.trim().isNotEmpty ? data.totalMonths.trim() : '03 (Three)',
    ];
    for (int i = 0; i < cells.length; i++) {
      final double left = ScanLayout.tableColumns[i] + ScanLayout.cellPadding;
      final double right = ScanLayout.tableColumns[i + 1] - ScanLayout.cellPadding;
      page.graphics.drawString(
        cells[i],
        cellFont,
        brush: PdfBrushes.black,
        bounds: Rect.fromLTRB(left, ScanLayout.tableTop, right, ScanLayout.tableBottom),
        format: centred,
      );
    }

    // Rating: circle the chosen word of "Good/Satisfactory/Excellent".
    final Rect? mark = ScanLayout.ratingMark(data.rating);
    if (mark != null) {
      page.graphics.drawEllipse(mark, pen: PdfPen(PdfColor(0, 0, 0), width: 1.1 * ScanLayout.labelSize / 12));
    }

    final List<int> bytes = document.saveSync();
    document.dispose();
    return Uint8List.fromList(bytes);
  }

  static Future<Uint8List> _loadBytes(String asset) async {
    final ByteData data = await rootBundle.load(asset);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  /// Largest size from [start] down to [min] (half-point steps) at which
  /// [text] fits in [maxWidth].
  static PdfFont _fittedFont(
      Uint8List bytes, String text, double maxWidth, double start, double min) {
    double size = start;
    PdfFont font = PdfTrueTypeFont(bytes, size);
    while (size > min && font.measureString(text).width > maxWidth) {
      size -= 0.5;
      font = PdfTrueTypeFont(bytes, size);
    }
    return font;
  }

  /// Body paragraph wording, shared by every template so the fields read
  /// identically whichever layout is chosen.
  static List<_SpanItem> _paragraphSpans(
    CertificateModel data,
    PdfFont fontItalic,
    PdfFont fontBoldItalic,
  ) {
    String periodText = data.periodText.trim();
    if (!periodText.endsWith('.')) periodText += '.';

    return [
      _SpanItem('This is to Certify that ', fontItalic),
      _SpanItem(data.studentName.trim(), fontBoldItalic),
      _SpanItem(', Father’s Name: ', fontItalic),
      _SpanItem(data.fatherName.trim(), fontBoldItalic),
      _SpanItem(', Mother\'s Name: ', fontItalic),
      _SpanItem(data.motherName.trim(), fontBoldItalic),
      _SpanItem(', Reg No: ', fontItalic),
      _SpanItem(data.regNo.trim(), fontBoldItalic),
      _SpanItem('. Roll No: ', fontItalic),
      _SpanItem(data.rollNo.trim(), fontBoldItalic),
      _SpanItem(', Session: ', fontItalic),
      _SpanItem(data.session.trim(), fontBoldItalic),
      _SpanItem(', from Institute of ', fontItalic),
      _SpanItem(data.instituteName.trim(), fontBoldItalic),
      _SpanItem('. He/She has final year of ', fontItalic),
      _SpanItem(data.courseName.trim(), fontBoldItalic),
      _SpanItem(' held of ${data.heldDate.trim()} under the state Bangladesh Nursing & Midwifery Council. Completed his/her Scheduled in internship following Department/Ward for a period of ', fontItalic),
      _SpanItem(periodText, fontBoldItalic),
    ];
  }

  static void _drawJustifiedParagraph(
    PdfPage page,
    List<_SpanItem> spans, {
    required double left,
    required double top,
    required double width,
    required double indent,
    required double leading,
  }) {
    final lines = _buildLines(spans, width, indent);
    _drawLines(page, lines,
        left: left, top: top, width: width, indent: indent, leading: leading);
  }

  /// Word-wraps [spans] into lines no wider than [width] (the first line is
  /// [indent] narrower).
  ///
  /// With [gluePunctuation], a span that starts without a space is joined to
  /// the word before it instead of being spaced out as a separate word.
  static List<List<_WordSpan>> _buildLines(
    List<_SpanItem> spans,
    double width,
    double indent, {
    bool gluePunctuation = false,
  }) {
    // 1. Break spans into individual word tokens
    final List<_WordSpan> words = [];
    bool prevEndsWithSpace = true;
    for (final span in spans) {
      final parts = span.text.split(' ');
      for (int i = 0; i < parts.length; i++) {
        final word = parts[i];
        if (word.isNotEmpty) {
          final w = span.font.measureString(word).width;
          // Glue only when neither side of the span boundary has a space.
          final bool glued = gluePunctuation &&
              i == 0 &&
              words.isNotEmpty &&
              !prevEndsWithSpace &&
              !span.text.startsWith(' ');
          words.add(_WordSpan(word, span.font, w, glued: glued));
        }
      }
      if (span.text.isNotEmpty) prevEndsWithSpace = span.text.endsWith(' ');
    }

    if (words.isEmpty) return [];

    // 2. Build lines with word wrapping
    final List<List<_WordSpan>> lines = [];
    List<_WordSpan> currentLine = [];
    double currentLineWidth = 0;
    bool isFirstLine = true;

    for (final word in words) {
      final double spaceWidth =
          word.glued ? 0 : TextMetrics.spaceWidth(word.font);
      final double maxLineWidth = isFirstLine ? (width - indent) : width;

      if (currentLine.isEmpty) {
        currentLine.add(word);
        currentLineWidth = word.width;
      } else {
        final double testWidth = currentLineWidth + spaceWidth + word.width;
        // Punctuation may overhang the margin by a hair rather than start a line.
        final double slack = word.glued ? 5 : 0;
        if (testWidth <= maxLineWidth + slack) {
          currentLine.add(word);
          currentLineWidth += spaceWidth + word.width;
        } else {
          lines.add(currentLine);
          currentLine = [word];
          currentLineWidth = word.width;
          isFirstLine = false;
        }
      }
    }

    if (currentLine.isNotEmpty) {
      lines.add(currentLine);
    }
    return lines;
  }

  /// Draws wrapped [lines]: justified, except for the last line.
  static void _drawLines(
    PdfPage page,
    List<List<_WordSpan>> lines, {
    required double left,
    required double top,
    required double width,
    required double indent,
    required double leading,
  }) {
    // 3. Render each line with justification
    double currentY = top;
    for (int lineIdx = 0; lineIdx < lines.length; lineIdx++) {
      final line = lines[lineIdx];
      final bool isLineFirst = (lineIdx == 0);
      final bool isLineLast = (lineIdx == lines.length - 1);
      final double lineStartX = isLineFirst ? (left + indent) : left;
      final double maxLineWidth = isLineFirst ? (width - indent) : width;

      if (isLineLast || line.length == 1) {
        // Standard left alignment for the last line
        double curX = lineStartX;
        for (int wIdx = 0; wIdx < line.length; wIdx++) {
          final word = line[wIdx];
          page.graphics.drawString(
            word.text,
            word.font,
            brush: PdfBrushes.black,
            bounds: Rect.fromLTWH(curX, currentY, word.width + 5, leading),
          );
          final bool nextGlued = wIdx + 1 < line.length && line[wIdx + 1].glued;
          curX += word.width + (nextGlued ? 0 : TextMetrics.spaceWidth(word.font));
        }
      } else {
        // Justified spacing between words
        double totalWordsWidth = 0;
        for (final word in line) {
          totalWordsWidth += word.width;
        }

        // Glued words sit against the previous word, so they add no gap.
        int gaps = 0;
        for (int wIdx = 1; wIdx < line.length; wIdx++) {
          if (!line[wIdx].glued) gaps++;
        }
        final double totalSpaceToDistribute = maxLineWidth - totalWordsWidth;
        final double spacePerGap = gaps == 0 ? 0 : totalSpaceToDistribute / gaps;

        double curX = lineStartX;
        for (int wIdx = 0; wIdx < line.length; wIdx++) {
          final word = line[wIdx];
          page.graphics.drawString(
            word.text,
            word.font,
            brush: PdfBrushes.black,
            bounds: Rect.fromLTWH(curX, currentY, word.width + 5, leading),
          );
          final bool nextGlued = wIdx + 1 < line.length && line[wIdx + 1].glued;
          curX += word.width + (nextGlued ? 0 : spacePerGap);
        }
      }

      currentY += leading;
    }
  }
}

/// Geometry of the UHFPO scan template in PDF points (A4 landscape).
/// Measured on the 300 dpi working frame produced by tools/scan_template and
/// mapped onto the final page (which shows the whole printed border) by the
/// scale and offset the tool prints; regenerate both together.
class ScanLayout {
  static const double _s = 0.96154;
  static const double _ox = 1.744;
  static const double _oy = 11.081;

  static const String backgroundAsset = 'assets/certificate_scan/scan_background.jpg';
  static const String sealAsset = 'assets/certificate_scan/scan_seal.png';
  static const String signatureAsset = 'assets/certificate_scan/scan_signature.png';

  static const Rect seal = Rect.fromLTWH(728.1 * _s + _ox, 44.9 * _s + _oy, 95.5 * _s, 96.6 * _s);
  static const Rect signature = Rect.fromLTWH(566.0 * _s + _ox, 436.7 * _s + _oy, 112.0 * _s, 70.3 * _s);

  static const String serifItalicAsset = 'assets/fonts/LiberationSerif-Italic.ttf';
  static const String serifBoldItalicAsset = 'assets/fonts/LiberationSerif-BoldItalic.ttf';
  static const String sansBoldAsset = 'assets/fonts/LiberationSans-Bold.ttf';

  /// In a drawString box the baseline sits (hhea ascender + line gap) em below
  /// the top; Syncfusion lays TrueType text out that way.
  static const double serifAscent = 0.934;
  static const double sansAscent = 0.938;
  static double topFor(double baseline, double fontSize, double ascent) =>
      baseline - ascent * fontSize;

  /// Sizes matched to the scan (text widths measured against the original).
  static const double labelSize = 12 * _s;
  static const double cellSize = 15 * _s;

  static const double serialLeft = 115.2 * _s + _ox;
  static const double serialBaseline = 157.4 * _s + _oy;

  static const double dateLeft = 669.7 * _s + _ox;
  static const double dateWidth = 82.8 * _s;
  static const double dateBaseline = 167.9 * _s + _oy;

  static const double paragraphLeft = 56.9 * _s + _ox;
  static const double paragraphWidth = 759.4 * _s;
  static const double paragraphBaseline = 207.3 * _s + _oy;
  static const double paragraphLeading = 19.91 * _s;
  static const double paragraphSize = 15 * _s;
  static const double paragraphMinSize = 11 * _s;
  static const int paragraphMaxLines = 4;

  /// Vertical rules of the table (left edge of Placement, From, To, Months, end of Months).
  static const List<double> tableColumns = [
    51.6 * _s + _ox,
    219.6 * _s + _ox,
    314.9 * _s + _ox,
    409.5 * _s + _ox,
    477.6 * _s + _ox,
  ];
  static const double tableTop = 326.1 * _s + _oy;
  static const double tableBottom = 370.0 * _s + _oy;
  static const double cellPadding = 3 * _s;

  static const Rect _good = Rect.fromLTWH(327.8 * _s + _ox, 396.8 * _s + _oy, 39.5 * _s, 24.0 * _s);
  static const Rect _satisfactory = Rect.fromLTWH(364.3 * _s + _ox, 396.8 * _s + _oy, 73.1 * _s, 24.0 * _s);
  static const Rect _excellent = Rect.fromLTWH(435.8 * _s + _ox, 396.8 * _s + _oy, 59.6 * _s, 24.0 * _s);

  /// Ellipse around the printed word for [rating], or null when none matches
  /// ("Very Good" has no printed word on this template).
  static Rect? ratingMark(String rating) {
    final String r = rating.toLowerCase().trim();
    if (r == 'good') return _good;
    if (r.contains('satisf')) return _satisfactory;
    if (r.contains('excellent')) return _excellent;
    return null;
  }
}

/// Zero-padded date, or the template's printed default when the field is blank.
String _orDefault(String value, String fallback) =>
    value.trim().isNotEmpty ? value.trim() : fallback;
