import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class RoutinePdfService {
  static Future<Uint8List> generatePdf(String publishingDate) async {
    final pdf = pw.Document();

    final serifRegular = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSerif-Regular.ttf'));
    final serifBold = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSerif-Bold.ttf'));

    const pageFormat = PdfPageFormat(841.0, 595.0, marginAll: 0);

    pdf.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (pw.Context context) {
          return pw.Stack(
            children: [
              // Header Titles
              pw.Positioned(
                left: 0,
                right: 0,
                top: 42.0,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      "Rabeya Education Family",
                      style: pw.TextStyle(font: serifBold, fontSize: 24, color: PdfColors.black),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text("Savar, Dhaka", style: pw.TextStyle(font: serifRegular, fontSize: 16)),
                    pw.SizedBox(height: 2),
                    pw.Text("Class Routine", style: pw.TextStyle(font: serifRegular, fontSize: 16)),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      "Course: Community Paramedic (C.P) & Caregiver (Old & Child)",
                      style: pw.TextStyle(font: serifBold, fontSize: 16),
                    ),
                  ],
                ),
              ),

              // Publishing Date
              pw.Positioned(
                right: 38.0,
                top: 137.64,
                child: pw.Text(
                  publishingDate.isNotEmpty ? "Publishing Date: $publishingDate" : "Publishing Date: ------------------",
                  style: pw.TextStyle(font: serifRegular, fontSize: 16, color: PdfColors.black),
                ),
              ),

              // Routine Table
              pw.Positioned(
                left: 38.0,
                top: 159.0,
                child: _buildRoutineTable(serifRegular, serifBold),
              ),

              // Red Bangla Notice
              pw.Positioned(
                left: 38.0,
                top: 368.0,
                child: pw.Text(
                  "বিঃদ্রঃ ক্লাস রুটিন কর্তৃপক্ষ পরিবর্তন/সংযোজন/বিয়োজন করিতে পারিবে।",
                  style: pw.TextStyle(fontSize: 14, color: PdfColors.red),
                ),
              ),

              // Signatures
              pw.Positioned(
                left: 60.0,
                bottom: 45.0,
                child: pw.Column(
                  children: [
                    pw.Text("সবুজ", style: pw.TextStyle(fontSize: 22, font: serifBold)),
                    pw.SizedBox(height: 4),
                    pw.Text("অফিস এডমিন", style: const pw.TextStyle(fontSize: 14)),
                  ],
                ),
              ),
              pw.Positioned(
                right: 60.0,
                bottom: 45.0,
                child: pw.Column(
                  children: [
                    pw.Text("sobooj", style: pw.TextStyle(fontSize: 22, font: serifItalic(serifBold))),
                    pw.SizedBox(height: 4),
                    pw.Text("কর্ডিনেটর", style: const pw.TextStyle(fontSize: 14)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Font serifItalic(pw.Font font) => font;

  static pw.Widget _buildRoutineTable(pw.Font reg, pw.Font bold) {
    return pw.Container(
      width: 765.0,
      decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 0.5)),
      child: pw.Table(
        border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
        columnWidths: {
          0: const pw.FixedColumnWidth(110),
          1: const pw.FixedColumnWidth(160),
          2: const pw.FixedColumnWidth(160),
          3: const pw.FixedColumnWidth(85),
          4: const pw.FixedColumnWidth(160),
          5: const pw.FixedColumnWidth(90),
        },
        children: [
          // Header Row
          pw.TableRow(
            children: [
              _cell("Day", bold, isHeader: true),
              _cell("Time", bold, isHeader: true),
              _cell("Time", bold, isHeader: true),
              _cell("Break", bold, isHeader: true),
              _cell("Time", bold, isHeader: true),
              _cell("Break Time", bold, isHeader: true),
            ],
          ),
          // Friday Row
          pw.TableRow(
            children: [
              _cell("Friday", reg, height: 85),
              _routineSlot("10.00 am - 11.00 am\nSession 2024/2025\nSession 2025-2026", "Class", reg),
              _routineSlot("11.00 am - 12.00 pm\nSession 2024/2025\nSession 2025-2026", "Class", reg),
              _cell("", reg),
              _routineSlot("12.30 pm - 01.30 pm\nCaregiver", "Class", reg),
              _cell("", reg),
            ],
          ),
          // Saturday Row
          pw.TableRow(
            children: [
              _cell("Saturday", reg, height: 85),
              _routineSlot("10.00 am - 11.00 am\nSession 2024/2025\nSession 2025-2026", "Class", reg),
              _routineSlot("11.00 am - 12.00 pm\nSession 2024/2025\nSession 2025-2026", "Class", reg),
              _cell("", reg),
              _cell("", reg),
              _cell("", reg),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _cell(String text, pw.Font font, {bool isHeader = false, double? height}) {
    return pw.Container(
      height: height ?? (isHeader ? 28.0 : 40.0),
      alignment: pw.Alignment.center,
      padding: const pw.EdgeInsets.all(3),
      child: pw.Text(
        text,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(font: font, fontSize: isHeader ? 14 : 13),
      ),
    );
  }

  static pw.Widget _routineSlot(String details, String label, pw.Font font) {
    return pw.Container(
      height: 85.0,
      padding: const pw.EdgeInsets.all(4),
      alignment: pw.Alignment.center,
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          pw.Text(details, textAlign: pw.TextAlign.center, style: pw.TextStyle(font: font, fontSize: 11)),
          pw.SizedBox(height: 2),
          pw.Text(label, style: pw.TextStyle(font: font, fontSize: 11, color: PdfColors.red)),
        ],
      ),
    );
  }
}
