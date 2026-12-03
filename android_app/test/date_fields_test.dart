import 'package:flutter_test/flutter_test.dart';

import 'package:rgen_app/models/certificate_model.dart';
import 'package:rgen_app/models/testimonial_model.dart';
import 'package:rgen_app/services/date_fields.dart';

/// ====================================================================
///  Zero-padded dates - batch templates must not lose leading zeros
/// ====================================================================
///
/// Excel rewrites `02/05/2026` as `2/5/2026` as soon as a cell is typed into
/// while the column is "General", and returns ISO `2026-05-02` when the cell
/// was stored as a real date. Both shapes used to reach the PDF verbatim, so
/// the certificate printed `2/05/2026`. These tests pin the normalisation
/// applied at the model boundary and at the PDF layer.
void main() {
  group('DateFields.normalize', () {
    test('padding is restored for single-digit day and month', () {
      expect(DateFields.certificateDate('2/05/2026'), '02-05-2026');
      expect(DateFields.certificateDate('2/5/2026'), '02-05-2026');
      expect(DateFields.certificateDate('02/05/2026'), '02-05-2026');
      expect(DateFields.certificateDate('12/5/2026'), '12-05-2026');
    });

    test('ISO values coming out of XLSX date cells become DD-MM-YYYY', () {
      expect(DateFields.certificateDate('2026-05-02'), '02-05-2026');
      expect(DateFields.certificateDate('2026-05-02T00:00:00'), '02-05-2026');
      expect(DateFields.certificateDate('2026-05-02T00:00:00.000'), '02-05-2026');
    });

    test('testimonial / routine format uses slashes', () {
      expect(DateFields.slashDate('2/5/2026'), '02/05/2026');
      expect(DateFields.slashDate('2026-05-02'), '02/05/2026');
      expect(DateFields.slashDate('2 May 2026'), '02/05/2026');
    });

    test('already padded text is unchanged', () {
      expect(DateFields.slashDate('02/05/2026'), '02/05/2026');
      expect(DateFields.slashDate(' 02/05/2026 '), '02/05/2026');
    });

    test('Excel serial numbers are converted back to dates', () {
      // 46144 = 2026-05-02 in the 1900 date system. Excel produces this when a
      // typed date lands in a General-formatted cell.
      expect(DateFields.certificateDate('46144'), '02-05-2026');
      expect(DateFields.slashDate('46144'), '02/05/2026');
      expect(DateFields.certificateDate('46144.0'), '02-05-2026');
      // Out-of-range numbers stay untouched.
      expect(DateFields.certificateDate('123'), '123');
      expect(DateFields.certificateDate('999999'), '999999');
    });

    test('non-date text is preserved, never corrupted', () {
      expect(DateFields.certificateDate('OCTOBER-2025'), 'OCTOBER-2025');
      expect(DateFields.certificateDate('03 (Three) Months.'), '03 (Three) Months.');
      expect(DateFields.certificateDate('2021-22'), '2021-22');
      expect(DateFields.certificateDate(''), '');
      expect(DateFields.certificateDate('N/A'), 'N/A');
    });

    test('impossible dates fall back to raw input', () {
      expect(DateFields.certificateDate('31/02/2026'), '31/02/2026');
      expect(DateFields.certificateDate('02/13/2026'), '02/13/2026');
    });

    test('custom patterns are honoured', () {
      expect(DateFields.normalize('2/5/2026', targetFormat: 'dd MMM yyyy'),
          '02 May 2026');
      expect(DateFields.normalize('2/5/2026', targetFormat: 'yyyy-MM-dd'),
          '2026-05-02');
    });
  });

  group('DateFields.normalizeEmbedded', () {
    test('pads every date token inside a routine cell', () {
      expect(
        DateFields.normalizeEmbedded('05/01/2026 - 10/01/2026'),
        '05/01/2026 - 10/01/2026',
      );
      expect(
        DateFields.normalizeEmbedded('Friday 5/1/2026'),
        'Friday 05/01/2026',
      );
      expect(
        DateFields.normalizeEmbedded('5/1/2026 - 9/1/2026'),
        '05/01/2026 - 09/01/2026',
      );
    });

    test('leaves unrelated text alone', () {
      expect(DateFields.normalizeEmbedded(''), '');
      expect(DateFields.normalizeEmbedded('2021-22'), '2021-22');
      expect(DateFields.normalizeEmbedded('Class 9-10'), 'Class 9-10');
    });
  });

  group('models normalise on import', () {
    test('CertificateModel.fromMap pads CSV / XLSX dates', () {
      final model = CertificateModel.fromMap({
        'student_name': 'Test Student',
        'from_date': '2/5/2026',
        'to_date': '2026-08-02',
        'date': '2/5/2026',
      });
      expect(model.fromDate, '02-05-2026');
      expect(model.toDate, '02-08-2026');
      expect(model.date, '02-05-2026');
    });

    test('TestimonialModel.fromMap pads the issue date', () {
      final model = TestimonialModel.fromMap({
        'name': 'Test Student',
        'issue_date': '2/4/2026',
      });
      expect(model.issueDate, '02/04/2026');
    });
  });
}
