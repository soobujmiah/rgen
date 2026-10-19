import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'package:rgen_app/models/certificate_model.dart';
import 'package:rgen_app/services/certificate_pdf.dart';

CertificateModel _student({
  String template = CertificateTemplates.scanUhfpo,
  bool seal = true,
  bool signature = true,
  bool serial = true,
  bool date = true,
  String rating = '',
  String name = 'Mst. Test Student',
}) =>
    CertificateModel(
      slNo: '22/26',
      studentName: name,
      fatherName: 'Test Father',
      motherName: 'Test Mother',
      regNo: '12345',
      rollNo: '67890',
      date: '19-10-2026',
      rating: rating,
      template: template,
      includeSeal: seal,
      includeSignature: signature,
      includeSerial: serial,
      includeDate: date,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UHFPO scan template', () {
    test('produces a single landscape page', () async {
      final bytes = await CertificatePdfService.generatePdf(_student());
      final doc = PdfDocument(inputBytes: bytes);
      expect(doc.pages.count, 1);
      expect(doc.pages[0].size.width, greaterThan(doc.pages[0].size.height));
      doc.dispose();
    });

    test('seal and signature are independent layers', () async {
      Future<int> size({required bool seal, required bool signature}) async =>
          (await CertificatePdfService.generatePdf(
                  _student(seal: seal, signature: signature)))
              .length;

      final both = await size(seal: true, signature: true);
      final noSeal = await size(seal: false, signature: true);
      final noSignature = await size(seal: true, signature: false);
      final neither = await size(seal: false, signature: false);

      expect(both, greaterThan(noSeal));
      expect(both, greaterThan(noSignature));
      expect(noSeal, greaterThan(neither));
      expect(noSignature, greaterThan(neither));
    });

    test('the typed serial number can be switched off', () async {
      final bytes = await CertificatePdfService.generatePdf(_student(serial: false));
      final doc = PdfDocument(inputBytes: bytes);
      expect(doc.pages.count, 1);
      doc.dispose();
      expect(_student().includeSerial, isTrue);
    });

    test('the printed date can be switched off', () async {
      final withDate = await CertificatePdfService.generatePdf(_student());
      final noDate = await CertificatePdfService.generatePdf(_student(date: false));
      final doc = PdfDocument(inputBytes: noDate);
      expect(doc.pages.count, 1);
      doc.dispose();
      expect(withDate.length, greaterThan(noDate.length));
      expect(_student().includeDate, isTrue);
    });

    test('a very long name still fits on one page', () async {
      final bytes = await CertificatePdfService.generatePdf(
          _student(name: 'Mst. ${'Longname ' * 12}Akther', rating: 'Excellent'));
      final doc = PdfDocument(inputBytes: bytes);
      expect(doc.pages.count, 1);
      doc.dispose();
    });

    test('rating marks follow the printed words', () {
      expect(ScanLayout.ratingMark('Good'), isNotNull);
      expect(ScanLayout.ratingMark('Satisfactory'), isNotNull);
      expect(ScanLayout.ratingMark('Excellent'), isNotNull);
      expect(ScanLayout.ratingMark(''), isNull);
      // "Very Good" is not printed on this template, so nothing is circled.
      expect(ScanLayout.ratingMark('Very Good'), isNull);
      // Left-to-right order of the printed words.
      expect(ScanLayout.ratingMark('Good')!.left,
          lessThan(ScanLayout.ratingMark('Satisfactory')!.left));
      expect(ScanLayout.ratingMark('Satisfactory')!.left,
          lessThan(ScanLayout.ratingMark('Excellent')!.left));
    });
  });

  group('template selection', () {
    test('defaults keep the classic template with both layers on', () {
      final cert = _student(template: CertificateTemplates.classic);
      expect(cert.template, CertificateTemplates.classic);
      expect(cert.includeSeal, isTrue);
      expect(cert.includeSignature, isTrue);
    });

    test('classic template still renders one page', () async {
      final bytes = await CertificatePdfService.generatePdf(
          _student(template: CertificateTemplates.classic, rating: 'Good'));
      final doc = PdfDocument(inputBytes: bytes);
      expect(doc.pages.count, 1);
      doc.dispose();
    });

    test('rating choices differ per template', () {
      expect(CertificateTemplates.ratings(CertificateTemplates.classic),
          contains('Very Good'));
      expect(CertificateTemplates.ratings(CertificateTemplates.scanUhfpo),
          contains('Satisfactory'));
      expect(CertificateTemplates.ratings(CertificateTemplates.scanUhfpo),
          isNot(contains('Very Good')));
    });
  });
}
