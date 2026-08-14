import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'package:rgen_app/services/text_metrics.dart';

/// ====================================================================
///  Regression guard for the collapsed-space defect
/// ====================================================================
/// Syncfusion's measureString TRIMS whitespace, so measureString(' ')
/// returns ~0. Sizing word gaps with that value welded every word
/// together ("Toothebestofmyknowledge") and shipped in a release APK.
///
/// These tests pin the real behaviour of the PDF library so the trap
/// cannot be reintroduced silently.
/// ====================================================================
void main() {
  late PdfFont serif;
  late PdfFont calligraphy;

  setUpAll(() {
    Uint8List load(String path) =>
        Uint8List.fromList(File(path).readAsBytesSync());

    serif = PdfTrueTypeFont(load('assets/fonts/NotoSerif-Regular.ttf'), 12);
    calligraphy =
        PdfTrueTypeFont(load('assets/fonts/RGENCalligraphy-Regular.ttf'), 12);
  });

  group('TextMetrics.spaceWidth', () {
    test('returns a usable width for every bundled face', () {
      for (final font in [serif, calligraphy]) {
        final width = TextMetrics.spaceWidth(font);

        expect(width, greaterThan(1.0),
            reason: 'a space must be wider than a hairline');
        expect(width, lessThan(font.size),
            reason: 'a space must be narrower than the point size');
      }
    });

    test('documents the measureString trap it works around', () {
      // If this ever starts returning a real width, Syncfusion changed
      // its semantics - TextMetrics can then be simplified. Until then
      // the trap is real and the workaround is required.
      final trap = serif.measureString(' ').width;
      final actual = TextMetrics.spaceWidth(serif);

      expect(trap, lessThan(actual),
          reason: 'measureString(" ") is expected to under-report');
      expect(actual - trap, greaterThan(1.0),
          reason: 'the workaround must recover meaningful width');
    });

    test('is consistent with measured multi-word strings', () {
      // Compare two probes with the SAME number of 'a' glyphs but a
      // different number of spaces, so only the spaces differ.
      // "a a a a" has 4 a's + 3 spaces; "aaaa" has 4 a's + 0 spaces.
      final spaced = serif.measureString('a a a a').width;
      final packed = serif.measureString('aaaa').width;
      final expected = (spaced - packed) / 3.0;

      expect(TextMetrics.spaceWidth(serif), closeTo(expected, 0.5));
    });

    test('scales with font size', () {
      final small = PdfTrueTypeFont(
          Uint8List.fromList(
              File('assets/fonts/NotoSerif-Regular.ttf').readAsBytesSync()),
          8);
      final large = PdfTrueTypeFont(
          Uint8List.fromList(
              File('assets/fonts/NotoSerif-Regular.ttf').readAsBytesSync()),
          24);

      expect(TextMetrics.spaceWidth(large),
          greaterThan(TextMetrics.spaceWidth(small)));
    });
  });
}
