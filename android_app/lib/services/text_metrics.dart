import 'package:syncfusion_flutter_pdf/pdf.dart';

/// ====================================================================
///  RGEN - Shared text measurement helpers
/// ====================================================================
/// One home for the font-metric quirks every PDF service has to deal
/// with, so a fix lands everywhere at once instead of being copied
/// (and later missed) in each generator.
/// ====================================================================
class TextMetrics {
  /// Width of a single space in [font].
  ///
  /// ## Why this exists
  ///
  /// Syncfusion's `PdfFont.measureString` **trims whitespace**, so the
  /// obvious call returns roughly zero:
  ///
  /// ```dart
  /// font.measureString(' ').width   // ~0.0  <-- trap
  /// ```
  ///
  /// Any layout code that sizes word gaps with that value collapses
  /// every space, rendering "To the best of my knowledge" as
  /// "Toothebestofmyknowledge". This shipped once; see
  /// `text_metrics_test.dart`, which fails if the trap is reintroduced.
  ///
  /// Measuring the *difference* between a string with an interior space
  /// and the same string without one recovers the true advance width and
  /// is immune to trimming, because neither probe has leading or
  /// trailing whitespace to trim.
  static double spaceWidth(PdfFont font) {
    final double withSpace = font.measureString('a a').width;
    final double without = font.measureString('aa').width;
    final double delta = withSpace - without;

    if (delta > 0.1) return delta;

    // Defensive fallback: if a future Syncfusion release changed
    // measureString semantics again, a quarter-em keeps text readable
    // rather than welding it together.
    return font.size * 0.25;
  }
}
