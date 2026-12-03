import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'package:rgen_app/models/certificate_model.dart';
import 'package:rgen_app/models/testimonial_model.dart';
import 'package:rgen_app/services/certificate_pdf.dart';
import 'package:rgen_app/services/pdf_merge_util.dart';
import 'package:rgen_app/services/testimonial_pdf.dart';

/// ====================================================================
///  Merged PDFs must keep the orientation of the pages they combine
/// ====================================================================
///
/// Syncfusion builds every new page from `PdfDocument.pageSettings`, whose
/// default orientation is portrait. Setting only `size` therefore emitted a
/// landscape certificate as a portrait page (artwork squeezed into the middle
/// of an upright sheet). [PdfMergeUtil] sets the orientation first, and every
/// merge path in the app goes through it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  CertificateModel _certificate(String name) => CertificateModel(
        slNo: '22/26',
        studentName: name,
        fatherName: 'Test Father',
        motherName: 'Test Mother',
        regNo: '12345',
        rollNo: '67890',
        date: '19-10-2026',
        template: CertificateTemplates.scanUhfpo,
      );

  TestimonialModel _testimonial(String name) => TestimonialModel(
        slNo: '01',
        name: name,
        sdOf: 'Test Father',
        vill: 'Savar',
        po: 'Savar',
        ps: 'Savar',
        dist: 'Dhaka',
        heldOn: 'OCTOBER-2025',
        issueDate: '02/04/2026',
        registrationNo: '12345',
        roll: '67890',
        session: '2023-2024',
      );

  group('PdfMergeUtil', () {
    test('keeps landscape certificate pages landscape', () async {
      final merged = PdfDocument();
      for (final name in const ['First Student', 'Second Student']) {
        final bytes = await CertificatePdfService.generatePdf(_certificate(name));
        final source = PdfDocument(inputBytes: bytes);
        for (var p = 0; p < source.pages.count; p++) {
          PdfMergeUtil.addPageFrom(merged, source.pages[p]);
        }
        source.dispose();
      }

      expect(merged.pages.count, 2);
      for (var i = 0; i < merged.pages.count; i++) {
        final page = merged.pages[i];
        expect(page.size.width, greaterThan(page.size.height),
            reason: 'merged certificate pages must stay landscape');
        // A4 landscape in PDF points, matching the source certificate.
        expect(page.size.width, closeTo(842, 1));
        expect(page.size.height, closeTo(595, 1));
      }

      final reopened = PdfDocument(inputBytes: merged.saveSync());
      for (var i = 0; i < reopened.pages.count; i++) {
        expect(reopened.pages[i].size.width,
            greaterThan(reopened.pages[i].size.height));
      }
      reopened.dispose();
      merged.dispose();
    });

    test('keeps landscape testimonial pages landscape', () async {
      final merged = PdfDocument();
      final bytes = await TestimonialPdfService.generatePdf(_testimonial('Test Student'));
      final source = PdfDocument(inputBytes: bytes);
      for (var p = 0; p < source.pages.count; p++) {
        PdfMergeUtil.addPageFrom(merged, source.pages[p]);
      }
      source.dispose();

      expect(merged.pages.count, 1);
      expect(merged.pages[0].size.width, greaterThan(merged.pages[0].size.height));
      expect(merged.pages[0].size.width, closeTo(842, 1));
      expect(merged.pages[0].size.height, closeTo(595, 1));
      merged.dispose();
    });

    test('addSizedPage honours explicit portrait and landscape sizes', () {
      final doc = PdfDocument();
      PdfMergeUtil.addSizedPage(doc, const Size(595, 842));
      PdfMergeUtil.addSizedPage(doc, const Size(842, 595));
      expect(doc.pages.count, 2);
      expect(doc.pages[0].size.width, closeTo(595, 1));
      expect(doc.pages[0].size.height, closeTo(842, 1));
      expect(doc.pages[1].size.width, closeTo(842, 1));
      expect(doc.pages[1].size.height, closeTo(595, 1));
      doc.dispose();
    });
  });
}
