import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/certificate_model.dart';

class CertificatePdfService {
  static Future<Uint8List> generatePdf(CertificateModel data) async {
    final pdf = pw.Document();

    // Load custom fonts from assets
    final serifRegular = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSerif-Regular.ttf'));
    final serifBold = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSerif-Bold.ttf'));
    final serifItalic = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSerif-Italic.ttf'));
    final serifBoldItalic = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSerif-BoldItalic.ttf'));

    final sansRegular = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
    final sansBold = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
    final sansBoldItalic = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-BoldItalic.ttf'));

    // Load images
    final govtLogoBytes = await rootBundle.load('assets/images/govt_logo.png');
    final govtLogo = pw.MemoryImage(govtLogoBytes.buffer.asUint8List());

    final watermarkBytes = await rootBundle.load('assets/images/watermark.png');
    final watermark = pw.MemoryImage(watermarkBytes.buffer.asUint8List());

    final borderBytes = await rootBundle.load('assets/images/border.png');
    final border = pw.MemoryImage(borderBytes.buffer.asUint8List());

    final sigRmoBytes = await rootBundle.load('assets/images/sig_rmo.png');
    final sigRmo = pw.MemoryImage(sigRmoBytes.buffer.asUint8List());

    final sigUhfpoBytes = await rootBundle.load('assets/images/sig_uhfpo.png');
    final sigUhfpo = pw.MemoryImage(sigUhfpoBytes.buffer.asUint8List());

    const pageFormat = PdfPageFormat(842.0, 595.0, marginAll: 0);

    pdf.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (pw.Context context) {
          return pw.Stack(
            children: [
              // 1. Outer Border
              pw.Positioned(
                left: 1.05,
                top: 2.2,
                child: pw.Image(border, width: 838.9, height: 589.05),
              ),

              // 2. Center Watermark
              pw.Positioned(
                left: 304.05,
                top: 175.34,
                child: pw.Opacity(
                  opacity: 0.15,
                  child: pw.Image(watermark, width: 232.9, height: 232.9),
                ),
              ),

              // 3. Government Logo
              pw.Positioned(
                left: 17.75,
                top: 19.15,
                child: pw.Image(govtLogo, width: 78.35, height: 78.35),
              ),

              // 4. Header Titles
              pw.Positioned(
                left: 0,
                right: 0,
                top: 37.0,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      "Government of the People's Republic of Bangladesh",
                      style: pw.TextStyle(
                        font: serifBold,
                        fontSize: 22,
                        color: PdfColor.fromHex('#008000'),
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      "OFFICE OF THE UPAZILA HEALTH & FAMILY PLANNING",
                      style: pw.TextStyle(
                        font: sansBold,
                        fontSize: 18,
                        color: PdfColors.black,
                      ),
                    ),
                    pw.SizedBox(height: 1),
                    pw.Text(
                      "50 BEDDED UPAZILA HEALTH COMPLEX",
                      style: pw.TextStyle(
                        font: sansBold,
                        fontSize: 18,
                        color: PdfColors.black,
                      ),
                    ),
                    pw.SizedBox(height: 1),
                    pw.Text(
                      "SAVAR, DHAKA",
                      style: pw.TextStyle(
                        font: sansBold,
                        fontSize: 18,
                        color: PdfColors.black,
                      ),
                    ),
                  ],
                ),
              ),

              // 5. Memo No & Date
              pw.Positioned(
                left: 39.55,
                top: 119.3,
                child: pw.Text(
                  "Memo No: UHC/SAVAR",
                  style: pw.TextStyle(font: sansBold, fontSize: 12),
                ),
              ),
              pw.Positioned(
                right: 92.0,
                top: 119.3,
                child: pw.Text(
                  data.date.isNotEmpty ? "Date: ${data.date}" : "Date:--------------------",
                  style: pw.TextStyle(font: sansBoldItalic, fontSize: 12),
                ),
              ),
              pw.Positioned(
                left: 39.55,
                top: 135.6,
                child: pw.Text(
                  data.slNo.isNotEmpty ? "SL NO: ${data.slNo}" : "SL NO:",
                  style: pw.TextStyle(font: sansBold, fontSize: 12),
                ),
              ),

              // 6. Blue Badge "Internship Completion Certificate"
              pw.Positioned(
                left: 258.65,
                top: 134.65,
                child: pw.Container(
                  width: 321.0,
                  height: 37.6,
                  decoration: pw.BoxDecoration(
                    color: PdfColor.fromHex('#0070c0'),
                    borderRadius: pw.BorderRadius.circular(6.26),
                    border: pw.Border.all(color: PdfColor.fromHex('#f2f2f2'), width: 1),
                  ),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    "Internship Completion Certificate",
                    style: pw.TextStyle(
                      font: sansBoldItalic,
                      fontSize: 18,
                      color: PdfColors.white,
                    ),
                  ),
                ),
              ),

              // 7. Body Paragraph
              pw.Positioned(
                left: 39.55,
                top: 185.87,
                child: pw.SizedBox(
                  width: 764.55,
                  child: pw.RichText(
                    textAlign: pw.TextAlign.justify,
                    text: pw.TextSpan(
                      style: pw.TextStyle(font: serifItalic, fontSize: 12, lineSpacing: 4.5),
                      children: [
                        const pw.TextSpan(text: "       This is to Certify that "),
                        pw.TextSpan(text: data.studentName, style: pw.TextStyle(font: serifBoldItalic)),
                        const pw.TextSpan(text: ", Father’s Name: "),
                        pw.TextSpan(text: data.fatherName, style: pw.TextStyle(font: serifBoldItalic)),
                        const pw.TextSpan(text: ", Mother's Name: "),
                        pw.TextSpan(text: data.motherName, style: pw.TextStyle(font: serifBoldItalic)),
                        const pw.TextSpan(text: ", Reg No: "),
                        pw.TextSpan(text: data.regNo, style: pw.TextStyle(font: serifBoldItalic)),
                        const pw.TextSpan(text: ". Roll No: "),
                        pw.TextSpan(text: data.rollNo, style: pw.TextStyle(font: serifBoldItalic)),
                        const pw.TextSpan(text: ", Session: "),
                        pw.TextSpan(text: data.session, style: pw.TextStyle(font: serifBoldItalic)),
                        const pw.TextSpan(text: ", from Institute of "),
                        pw.TextSpan(text: data.instituteName, style: pw.TextStyle(font: serifBoldItalic)),
                        const pw.TextSpan(text: ". He/She has final year of "),
                        pw.TextSpan(text: data.courseName, style: pw.TextStyle(font: serifBoldItalic)),
                        pw.TextSpan(text: " held of ${data.heldDate} under the state Bangladesh Nursing & Midwifery Council. Completed his/her Scheduled in internship following Department/Ward for a period of "),
                        pw.TextSpan(text: data.periodText, style: pw.TextStyle(font: serifBoldItalic)),
                      ],
                    ),
                  ),
                ),
              ),

              // 8. Table Structure
              pw.Positioned(
                left: 34.6,
                top: 278.35,
                child: _buildTable(data, sansBold, sansRegular),
              ),

              // 9. Post-Table Text
              pw.Positioned(
                left: 39.55,
                top: 356.82,
                child: pw.Text(
                  "His/Her training was whole time and residential under direct supervision of the Medical Officer, In-Charge (RMO) of the respective",
                  style: pw.TextStyle(font: serifItalic, fontSize: 12),
                ),
              ),
              pw.Positioned(
                left: 39.55,
                top: 377.27,
                child: pw.Row(
                  children: [
                    pw.Text("Department. His/Her Training Was found  ", style: pw.TextStyle(font: serifItalic, fontSize: 12)),
                    _buildCheckbox("Good", data.rating.toLowerCase() == "good", serifItalic),
                    pw.SizedBox(width: 15),
                    _buildCheckbox("Very Good", data.rating.toLowerCase().contains("very"), serifItalic),
                    pw.SizedBox(width: 15),
                    _buildCheckbox("Excellent.", data.rating.toLowerCase().contains("excellent"), serifItalic),
                  ],
                ),
              ),
              pw.Positioned(
                left: 39.55,
                top: 406.67,
                child: pw.Text(
                  "I Wish His/Her brilliant Success in life.",
                  style: pw.TextStyle(font: serifItalic, fontSize: 12),
                ),
              ),

              // 10. Left Doctor (RMO)
              pw.Positioned(
                left: 98.6,
                top: 426.45,
                child: pw.Image(sigRmo, width: 99.3, height: 59.55),
              ),
              pw.Positioned(
                left: 84.5,
                top: 492.0,
                child: pw.SizedBox(
                  width: 144.3,
                  child: pw.Container(height: 1.5, color: PdfColors.black),
                ),
              ),
              pw.Positioned(
                left: 49.4,
                top: 495.32,
                child: pw.SizedBox(
                  width: 216.5,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text("Dr. Md. Sydul Islam", style: pw.TextStyle(font: serifBoldItalic, fontSize: 12)),
                      pw.Text("Residential Medical Officer (RMO)", style: pw.TextStyle(font: serifItalic, fontSize: 12)),
                      pw.Text("Upazila Health Complex, Savar.", style: pw.TextStyle(font: serifItalic, fontSize: 12)),
                      pw.Text("Dhaka-1340,Bangladesh", style: pw.TextStyle(font: serifItalic, fontSize: 12)),
                    ],
                  ),
                ),
              ),

              // 11. Right Doctor (UH&FPO)
              pw.Positioned(
                left: 658.4,
                top: 451.77,
                child: pw.Transform.rotate(
                  angle: -0.15,
                  child: pw.Image(sigUhfpo, width: 72.0, height: 25.0),
                ),
              ),
              pw.Positioned(
                left: 610.15,
                top: 494.8,
                child: pw.SizedBox(
                  width: 169.3,
                  child: pw.Container(height: 1.5, color: PdfColors.black),
                ),
              ),
              pw.Positioned(
                left: 579.55,
                top: 497.12,
                child: pw.SizedBox(
                  width: 230.0,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text("Dr. Md. Tauhid-Al-Hasan", style: pw.TextStyle(font: serifBoldItalic, fontSize: 12)),
                      pw.Text("Upazila Health & Family Planning Officer", style: pw.TextStyle(font: serifItalic, fontSize: 11)),
                      pw.Text("Upazila Health Complex, Savar.", style: pw.TextStyle(font: serifItalic, fontSize: 12)),
                      pw.Text("Dhaka-1340,Bangladesh", style: pw.TextStyle(font: serifItalic, fontSize: 12)),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildTable(CertificateModel data, pw.Font sansBold, pw.Font sansRegular) {
    return pw.Container(
      width: 769.0,
      height: 76.5,
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.black, width: 0.5),
      ),
      child: pw.Row(
        children: [
          // Column 1: Placement
          pw.Container(
            width: 180.4,
            decoration: const pw.BoxDecoration(border: pw.Border(right: pw.BorderSide(width: 0.5))),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  height: 31.0,
                  alignment: pw.Alignment.centerLeft,
                  padding: const pw.EdgeInsets.only(left: 5),
                  child: pw.Text("Placement", style: pw.TextStyle(font: sansBold, fontSize: 12)),
                ),
                pw.Container(
                  height: 45.0,
                  alignment: pw.Alignment.centerLeft,
                  padding: const pw.EdgeInsets.only(left: 5),
                  decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(width: 0.5))),
                  child: pw.Text(data.placement, style: pw.TextStyle(font: sansRegular, fontSize: 11)),
                ),
              ],
            ),
          ),

          // Column 2: Duration (From / To)
          pw.Container(
            width: 193.8,
            decoration: const pw.BoxDecoration(border: pw.Border(right: pw.BorderSide(width: 0.5))),
            child: pw.Column(
              children: [
                pw.Container(
                  height: 15.5,
                  alignment: pw.Alignment.centerLeft,
                  padding: const pw.EdgeInsets.only(left: 5),
                  child: pw.Text("Duration of Training", style: pw.TextStyle(font: sansBold, fontSize: 11)),
                ),
                pw.Container(
                  height: 15.5,
                  decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(width: 0.5))),
                  child: pw.Row(
                    children: [
                      pw.Expanded(child: pw.Padding(padding: const pw.EdgeInsets.only(left: 5), child: pw.Text("From", style: pw.TextStyle(font: sansBold, fontSize: 11)))),
                      pw.Container(width: 0.5, color: PdfColors.black),
                      pw.Expanded(child: pw.Padding(padding: const pw.EdgeInsets.only(left: 5), child: pw.Text("To", style: pw.TextStyle(font: sansBold, fontSize: 11)))),
                    ],
                  ),
                ),
                pw.Container(
                  height: 45.0,
                  decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(width: 0.5))),
                  child: pw.Row(
                    children: [
                      pw.Expanded(child: pw.Padding(padding: const pw.EdgeInsets.only(left: 5), child: pw.Text(data.fromDate, style: pw.TextStyle(font: sansRegular, fontSize: 11)))),
                      pw.Container(width: 0.5, color: PdfColors.black),
                      pw.Expanded(child: pw.Padding(padding: const pw.EdgeInsets.only(left: 5), child: pw.Text(data.toDate, style: pw.TextStyle(font: sansRegular, fontSize: 11)))),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Column 3: Total Months
          pw.Container(
            width: 99.75,
            decoration: const pw.BoxDecoration(border: pw.Border(right: pw.BorderSide(width: 0.5))),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  height: 31.0,
                  alignment: pw.Alignment.centerLeft,
                  padding: const pw.EdgeInsets.only(left: 5),
                  child: pw.Text("Total Months", style: pw.TextStyle(font: sansBold, fontSize: 11)),
                ),
                pw.Container(
                  height: 45.0,
                  alignment: pw.Alignment.centerLeft,
                  padding: const pw.EdgeInsets.only(left: 5),
                  decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(width: 0.5))),
                  child: pw.Text(data.totalMonths, style: pw.TextStyle(font: sansRegular, fontSize: 11)),
                ),
              ],
            ),
          ),

          // Column 4: Superintendent
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  height: 31.0,
                  alignment: pw.Alignment.centerLeft,
                  padding: const pw.EdgeInsets.only(left: 5),
                  child: pw.Text("Name of Designation of the Superintendent", style: pw.TextStyle(font: sansBold, fontSize: 11)),
                ),
                pw.Container(
                  height: 45.0,
                  alignment: pw.Alignment.centerLeft,
                  padding: const pw.EdgeInsets.only(left: 5),
                  decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(width: 0.5))),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    mainAxisAlignment: pw.MainAxisAlignment.center,
                    children: [
                      pw.Text("DR MD. TAUHID-AL-HASAN", style: pw.TextStyle(font: sansBold, fontSize: 11)),
                      pw.Text("Upazila Health & Family Planning Office", style: pw.TextStyle(font: sansRegular, fontSize: 11)),
                      pw.Text("Upazila Health Complex, Savar, Dhaka", style: pw.TextStyle(font: sansRegular, fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildCheckbox(String label, bool isChecked, pw.Font font) {
    return pw.Row(
      children: [
        pw.Container(
          width: 10,
          height: 10,
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.black, width: 1),
          ),
          alignment: pw.Alignment.center,
          child: isChecked
              ? pw.Text("✓", style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold))
              : null,
        ),
        pw.SizedBox(width: 4),
        pw.Text(label, style: pw.TextStyle(font: font, fontSize: 12)),
      ],
    );
  }
}
