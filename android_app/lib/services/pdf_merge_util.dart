import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Shared page-geometry handling for the "merge all into one PDF" generators.
///
/// ## Why this exists
///
/// Syncfusion creates every new page from `PdfDocument.pageSettings`. When only
/// `size` is assigned, the document keeps its default `Portrait` orientation and
/// the page is emitted with the width/height swapped — a landscape certificate
/// (842 × 595) came out as a portrait page with the artwork squeezed into it.
///
/// The fix is to always set `orientation` **before** `size`, deriving it from the
/// source page's own geometry. Every merged-PDF path (bulk certificate, bulk
/// testimonial, single form merge, custom template batch merge) goes through
/// [addPageFrom] so no generator can drift back to portrait.
class PdfMergeUtil {
  const PdfMergeUtil._();

  /// Appends a page to [target] whose paper matches [source] exactly.
  ///
  /// The page content is copied as a vector template, so text stays selectable
  /// and the output keeps the source resolution (no rasterisation).
  static PdfPage addPageFrom(PdfDocument target, PdfPage source) {
    final Size size = source.size;

    // Orientation must be applied first: the size setter re-derives page
    // bounds from the current orientation, so setting size first gets the
    // width and height swapped on a portrait default document.
    target.pageSettings.orientation = size.width >= size.height
        ? PdfPageOrientation.landscape
        : PdfPageOrientation.portrait;
    target.pageSettings.size = size;
    target.pageSettings.margins.all = 0;

    final PdfPage page = target.pages.add();
    final PdfTemplate template = source.createTemplate();
    page.graphics.drawPdfTemplate(template, Offset.zero, size);
    return page;
  }

  /// Appends a blank page with an explicit landscape/portrait [size].
  static PdfPage addSizedPage(PdfDocument target, Size size) {
    target.pageSettings.orientation = size.width >= size.height
        ? PdfPageOrientation.landscape
        : PdfPageOrientation.portrait;
    target.pageSettings.size = size;
    target.pageSettings.margins.all = 0;
    return target.pages.add();
  }
}
