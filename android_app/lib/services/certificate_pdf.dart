import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../models/certificate_model.dart';

class _WordSpan {
  final String text;
  final PdfFont font;
  final double width;
  double x = 0;

  _WordSpan(this.text, this.font, this.width);
}

class _SpanItem {
  final String text;
  final PdfFont font;

  _SpanItem(this.text, this.font);
}

class CertificatePdfService {
  /// Width of a single space in [font].
  ///
  /// Syncfusion's `measureString` TRIMS whitespace, so measuring `' '`
  /// directly returns ~0 and every word runs into the next one.
  /// Measuring the difference between "a a" and "aa" recovers the real
  /// advance width and is immune to that trimming.
  static double _spaceWidthOf(PdfFont font) {
    final double delta =
        font.measureString('a a').width - font.measureString('aa').width;
    if (delta > 0.1) return delta;
    return font.size * 0.25; // last-resort fallback (~1/4 em)
  }

  static Future<Uint8List> generatePdf(CertificateModel data) async {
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
    final String dateVal = data.date.trim();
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
    String periodText = data.periodText.trim();
    if (!periodText.endsWith('.')) periodText += '.';

    final List<_SpanItem> spans = [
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

    _drawJustifiedParagraph(page, spans, left: 39.55, top: 185.87, width: 764.55, indent: 34.3, leading: 20.45);

    // 6. Draw Table Dynamic Data
    page.graphics.drawString(
      data.placement.trim().isNotEmpty ? data.placement.trim() : 'Emergency, Indoor & Outdoor',
      fontSansRegular,
      brush: PdfBrushes.black,
      bounds: const Rect.fromLTWH(40.0, 309.59, 170.0, 30.0),
    );

    page.graphics.drawString(
      data.fromDate.trim().isNotEmpty ? data.fromDate.trim() : '03-11-2025',
      fontSansRegular,
      brush: PdfBrushes.black,
      bounds: const Rect.fromLTWH(220.4, 309.59, 90.0, 30.0),
    );

    page.graphics.drawString(
      data.toDate.trim().isNotEmpty ? data.toDate.trim() : '02-02-2026',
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

  static void _drawJustifiedParagraph(
    PdfPage page,
    List<_SpanItem> spans, {
    required double left,
    required double top,
    required double width,
    required double indent,
    required double leading,
  }) {
    // 1. Break spans into individual word tokens
    final List<_WordSpan> words = [];
    for (final span in spans) {
      final parts = span.text.split(' ');
      for (int i = 0; i < parts.length; i++) {
        final word = parts[i];
        if (word.isNotEmpty) {
          final w = span.font.measureString(word).width;
          words.add(_WordSpan(word, span.font, w));
        }
      }
    }

    if (words.isEmpty) return;

    // 2. Build lines with word wrapping
    final List<List<_WordSpan>> lines = [];
    List<_WordSpan> currentLine = [];
    double currentLineWidth = 0;
    bool isFirstLine = true;

    for (final word in words) {
      final double spaceWidth = _spaceWidthOf(word.font);
      final double maxLineWidth = isFirstLine ? (width - indent) : width;

      if (currentLine.isEmpty) {
        currentLine.add(word);
        currentLineWidth = word.width;
      } else {
        final double testWidth = currentLineWidth + spaceWidth + word.width;
        if (testWidth <= maxLineWidth) {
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
        for (final word in line) {
          page.graphics.drawString(
            word.text,
            word.font,
            brush: PdfBrushes.black,
            bounds: Rect.fromLTWH(curX, currentY, word.width + 5, leading),
          );
          curX += word.width + _spaceWidthOf(word.font);
        }
      } else {
        // Justified spacing between words
        double totalWordsWidth = 0;
        for (final word in line) {
          totalWordsWidth += word.width;
        }

        final double totalSpaceToDistribute = maxLineWidth - totalWordsWidth;
        final double spacePerGap = totalSpaceToDistribute / (line.length - 1);

        double curX = lineStartX;
        for (int wIdx = 0; wIdx < line.length; wIdx++) {
          final word = line[wIdx];
          page.graphics.drawString(
            word.text,
            word.font,
            brush: PdfBrushes.black,
            bounds: Rect.fromLTWH(curX, currentY, word.width + 5, leading),
          );
          curX += word.width + spacePerGap;
        }
      }

      currentY += leading;
    }
  }
}
