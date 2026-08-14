import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:printing/printing.dart';

/// Supported raster output formats.
enum ImageFormat { png, jpg }

extension ImageFormatX on ImageFormat {
  String get extension => this == ImageFormat.png ? 'png' : 'jpg';
  String get label => this == ImageFormat.png ? 'PNG' : 'JPG';
}

/// A single rendered page, ready to be written to disk.
class ExportedImage {
  final String filename;
  final Uint8List bytes;

  const ExportedImage(this.filename, this.bytes);
}

/// ====================================================================
///  RGEN - Shared PDF -> PNG/JPG Rasteriser (Flutter side)
/// ====================================================================
/// Mirrors modules/raster.py so the app and the Python CLI offer the
/// same image export from the same PDFs.
///
/// Rendering goes through `Printing.raster`, which drives the platform's
/// own PDF rasteriser (Android's PdfRenderer). That matters: the
/// documents carry embedded TrueType subsets, alpha-masked artwork and
/// the soft-masked watermark, and the system renderer reproduces all of
/// it exactly as the on-screen preview does.
class ImageExportService {
  /// Default export resolution. 200 DPI renders the A4-landscape page at
  /// roughly 2338x1653 px - sharp enough to print or post, small enough
  /// to send over a phone connection.
  static const double defaultDpi = 200;

  /// JPEG quality used when [ImageFormat.jpg] is requested.
  static const int jpegQuality = 92;

  /// Rasterise every page of [pdfBytes].
  ///
  /// [baseName] is the filename stem, normally the PDF's name without
  /// its extension. Multi-page documents get a `_p1`, `_p2` suffix;
  /// single-page ones stay clean.
  static Future<List<ExportedImage>> rasterise({
    required Uint8List pdfBytes,
    required String baseName,
    ImageFormat format = ImageFormat.png,
    double dpi = defaultDpi,
  }) async {
    final List<ExportedImage> out = [];
    final String stem = _stripExtension(baseName);

    // Collect first so we know whether to add page suffixes.
    final List<Uint8List> pngPages = [];
    await for (final page in Printing.raster(pdfBytes, dpi: dpi)) {
      pngPages.add(await page.toPng());
    }

    final bool multi = pngPages.length > 1;
    for (int i = 0; i < pngPages.length; i++) {
      final String suffix = multi ? '_p${i + 1}' : '';
      final String filename = '$stem$suffix.${format.extension}';

      Uint8List bytes = pngPages[i];
      if (format == ImageFormat.jpg) {
        bytes = _toJpeg(bytes);
      }
      out.add(ExportedImage(filename, bytes));
    }

    return out;
  }

  /// Re-encode a rendered PNG as JPEG.
  ///
  /// JPEG has no alpha channel. The pages are opaque white anyway, but
  /// compositing onto white explicitly avoids any chance of transparent
  /// pixels being encoded as black.
  static Uint8List _toJpeg(Uint8List pngBytes) {
    final decoded = img.decodePng(pngBytes);
    if (decoded == null) return pngBytes;

    img.Image flattened = decoded;
    if (decoded.numChannels == 4) {
      final canvas = img.Image(width: decoded.width, height: decoded.height);
      img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
      flattened = img.compositeImage(canvas, decoded);
    }

    return Uint8List.fromList(img.encodeJpg(flattened, quality: jpegQuality));
  }

  static String _stripExtension(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.pdf')) {
      return name.substring(0, name.length - 4);
    }
    return name;
  }
}
