import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'package:rgen_app/models/testimonial_model.dart';
import 'package:rgen_app/services/text_metrics.dart';

/// ====================================================================
///  Dart layout tests - the engine that actually ships in the APK
/// ====================================================================
/// The Python CLI was already covered by CI, but the Flutter engine was
/// not, which is precisely how the collapsed-space defect reached a
/// release build: reportlab measures a space correctly, Syncfusion does
/// not, so the two engines disagreed and only the tested one was right.
///
/// TestimonialPdfService itself needs rootBundle (a real Flutter asset
/// bundle), so these tests reimplement its measurement contract against
/// the same fonts and the same helpers. That still catches the class of
/// bug that hurt: text that measures to zero-width gaps.
/// ====================================================================
void main() {
  late PdfFont calligRegular;
  late PdfFont calligBold;
  late PdfFont serifMeta;

  setUpAll(() {
    Uint8List load(String p) => Uint8List.fromList(File(p).readAsBytesSync());
    calligRegular =
        PdfTrueTypeFont(load('assets/fonts/RGENCalligraphy-Regular.ttf'), 12);
    calligBold =
        PdfTrueTypeFont(load('assets/fonts/RGENCalligraphy-Bold.ttf'), 12);
    serifMeta = PdfTrueTypeFont(load('assets/fonts/NotoSerif-Regular.ttf'), 11);
  });

  /// Mirrors the greedy wrap in TestimonialPdfService._wrapWords.
  List<List<String>> wrap(
      List<String> words, PdfFont font, double maxWidth) {
    final space = TextMetrics.spaceWidth(font);
    final lines = <List<String>>[];
    var current = <String>[];
    double width = 0;

    for (final w in words) {
      final ww = font.measureString(w).width;
      final tentative = current.isEmpty ? ww : width + space + ww;
      if (current.isNotEmpty && tentative > maxWidth) {
        lines.add(current);
        current = [w];
        width = ww;
      } else {
        current.add(w);
        width = tentative;
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines;
  }

  group('body reflow', () {
    const double column = 794.05 - 49.50; // rightEdge - leftMargin

    test('short field values do not produce a stretched line', () {
      // The exact values from the bug report.
      final model = TestimonialModel(
        name: 'Ufjfkgk',
        sdOf: 'Jfjvkbi',
        vill: 'Bcjv',
        po: 'Jvjvvj',
        ps: 'Jfhc',
        dist: 'Jv M',
        registrationNo: 'Jvjv',
        roll: 'Nvnvj',
      );

      final sentence =
          'S/D of ${model.sdOf}, Vill: ${model.vill}, P.O: ${model.po}, '
          'P.S: ${model.ps}, Dist: ${model.dist}, is a regular Student of '
          'Rabeya Community Paramedic Institute. He/She has completed '
          '${model.courseDuration} Community Paramedic Course.';

      final lines = wrap(sentence.split(' '), calligRegular, column);
      expect(lines.length, greaterThan(1),
          reason: 'this sentence must wrap, not sit on one line');

      final space = TextMetrics.spaceWidth(calligRegular);

      // Every line except the last must be reasonably full, so
      // justification only has to add a little to each gap.
      for (var i = 0; i < lines.length - 1; i++) {
        double natural = 0;
        for (final w in lines[i]) {
          natural += calligRegular.measureString(w).width;
        }
        natural += space * (lines[i].length - 1);

        final gaps = lines[i].length - 1;
        final stretchPerGap = (column - natural) / gaps;

        expect(stretchPerGap, lessThan(space * 2),
            reason: 'line $i would need a ${stretchPerGap.toStringAsFixed(1)}pt '
                'stretch per gap - that is the "blank space" defect');
      }
    });

    test('long field values still fit inside the column', () {
      final sentence =
          'S/D of Muhammad Abdur Rahman Chowdhury, '
          'Vill: Uttar Char Bhabanipur Purba Para, '
          'P.O: Chandanaish Pourashava-4380, P.S: Chandanaish, '
          'Dist: Chattogram, is a regular Student of Rabeya Community '
          'Paramedic Institute.';

      final space = TextMetrics.spaceWidth(calligRegular);
      for (final line in wrap(sentence.split(' '), calligRegular, column)) {
        double natural = 0;
        for (final w in line) {
          natural += calligRegular.measureString(w).width;
        }
        natural += space * (line.length - 1);
        expect(natural, lessThanOrEqualTo(column + 0.5),
            reason: 'a wrapped line must never exceed the column');
      }
    });

    test('words are never measured as touching', () {
      // The defect in one assertion: if the space width collapses, a
      // line of N words measures the same as those words concatenated.
      const words = ['To', 'the', 'best', 'of', 'my', 'knowledge'];
      final space = TextMetrics.spaceWidth(calligRegular);

      double spaced = 0;
      for (final w in words) {
        spaced += calligRegular.measureString(w).width;
      }
      final concatenated = spaced;
      spaced += space * (words.length - 1);

      expect(spaced - concatenated, greaterThan(5.0),
          reason: 'six words must be measurably wider than their '
              'concatenation, or the spaces have collapsed');
    });
  });

  group('meta column', () {
    test('labels never overrun the colon position', () {
      // Colon-aligned block: labels start at 571.5, colons sit at 663.5.
      // The longest label must still clear the colon.
      const metaX = 571.50;
      const metaColonX = 663.50;

      for (final label in [
        'Issue Date',
        'Registration No',
        'Roll',
        'Session',
      ]) {
        final end = metaX + serifMeta.measureString(label).width;
        expect(end, lessThan(metaColonX),
            reason: '"$label" runs into the colon column');
      }
    });

    test('email label keeps its trailing space', () {
      // measureString trims it, so the renderer adds it back explicitly.
      const label = 'Email: ';
      final trimmed = serifMeta.measureString(label.trimRight()).width;
      final corrected = trimmed + TextMetrics.spaceWidth(serifMeta);

      expect(corrected, greaterThan(trimmed + 1.0),
          reason: 'without the correction the label welds to the address');
    });
  });

  group('TestimonialModel', () {
    test('round-trips through a CSV map including sl_no', () {
      final original = TestimonialModel(
        name: 'Saiod Owaliullah',
        sdOf: 'Mostafa',
        vill: 'Hafiz Mida Kanfi',
        po: 'Balarhat',
        ps: 'Bhedarganj',
        dist: 'Shariatpur',
        registrationNo: '13198',
        roll: '25901772',
        slNo: 'SL-0001',
      );

      final restored = TestimonialModel.fromMap(original.toMap());

      expect(restored.slNo, 'SL-0001');
      expect(restored.name, original.name);
      expect(restored.dist, original.dist);
      expect(TestimonialModel.csvColumns, contains('sl_no'));
    });

    test('always adds and normalises the SL label before rendering', () {
      TestimonialModel modelWith(String value) => TestimonialModel(
            name: 'Jubair Hasan',
            sdOf: 'Muhammad Zakaria',
            vill: 'Kudabo',
            po: 'Pubail',
            ps: 'Gazipur Sadar',
            dist: 'Gazipur',
            registrationNo: '11503',
            roll: '24901721',
            slNo: value,
          );

      expect(modelWith('1').formattedSlNo, 'SL- 0001');
      expect(modelWith('14').formattedSlNo, 'SL- 0014');
      expect(modelWith('0014').formattedSlNo, 'SL- 0014');
      expect(modelWith('SL-14').formattedSlNo, 'SL- 0014');
      expect(modelWith('SL- 0014').formattedSlNo, 'SL- 0014');
      expect(modelWith('sl - 14').formattedSlNo, 'SL- 0014');
      expect(modelWith('2024/14').formattedSlNo, 'SL- 2024/14');
      expect(modelWith('').formattedSlNo, isEmpty);
    });

    test('missing keys fall back to defaults', () {
      final sparse = TestimonialModel.fromMap({'name': 'X'});

      expect(sparse.heldOn, TestimonialModel.defaultHeldOn);
      expect(sparse.session, TestimonialModel.defaultSession);
      expect(sparse.refNo, TestimonialModel.defaultRefNo);
      expect(sparse.courseDuration, TestimonialModel.defaultCourseDuration);
      expect(sparse.slNo, isEmpty, reason: 'blank SL must hide the line');
    });
  });
}
