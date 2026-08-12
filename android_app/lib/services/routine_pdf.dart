import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

class RoutinePdfService {
  static Future<Uint8List> generatePdf(String publishingDate) async {
    // 1. Load the pristine vector routine template
    // This base template already contains the entire routine table,
    // authentic Bengali notices, and signatures in native vector curves.
    final ByteData templateData = await rootBundle.load('assets/routine_template.pdf');
    final PdfDocument document = PdfDocument(inputBytes: templateData.buffer.asUint8List());
    final PdfPage page = document.pages[0];

    // 2. Load custom TrueType font
    final ByteData fontData = await rootBundle.load('assets/fonts/NotoSerif-Regular.ttf');
    final PdfFont font = PdfTrueTypeFont(fontData.buffer.asUint8List(), 15.98);

    // 3. Draw the updated Publishing Date
    final String cleanDate = publishingDate.trim();
    final String dateText = cleanDate.isNotEmpty ? 'Publishing Date: $cleanDate' : 'Publishing Date: ------------------';

    final PdfStringFormat rightAlign = PdfStringFormat(alignment: PdfTextAlignment.right);
    page.graphics.drawString(
      dateText,
      font,
      brush: PdfBrushes.black,
      bounds: const Rect.fromLTWH(550.0, 137.64, 253.0, 22.0),
      format: rightAlign,
    );

    // 4. Save and return bytes
    final List<int> bytes = document.saveSync();
    document.dispose();
    return Uint8List.fromList(bytes);
  }
}
