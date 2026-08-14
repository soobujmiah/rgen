import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../models/testimonial_model.dart';

/// ===================================================================
/// RGEN - Testimonial PDF engine (Flutter / Syncfusion)
/// ===================================================================
/// Renders the official RCPI Testimonial in A4 landscape (842 x 595 pt).
///
/// This is the Dart twin of `modules/testimonial_engine.py`; both use
/// the identical baseline table so the phone and the Termux CLI emit
/// byte-comparable layouts.
///
/// COORDINATE MODEL
/// ----------------
/// The reference document was authored in top-down space, so every
/// constant below is a *text baseline measured from the top of the
/// page*. Syncfusion positions a string by the TOP of its line box,
/// therefore each draw call subtracts the font ascent via [_top].
/// ===================================================================

/// One styled fragment of a line (text + the face it is drawn in).
class _Run {
  final String text;
  final PdfFont font;
  const _Run(this.text, this.font);
}

/// A whitespace-delimited word, which may itself span several faces
/// (e.g. a bold value immediately followed by a regular comma). Keeping
/// the fragments welded together stops punctuation drifting away from
/// its word during justification.
class _Word {
  final List<_Run> parts;
  const _Word(this.parts);

  double width() {
    double total = 0;
    for (final part in parts) {
      total += part.font.measureString(part.text).width;
    }
    return total;
  }
}

class TestimonialPdfService {
  // ---------------- page ----------------
  static const double pageWidth = 842.0;
  static const double pageHeight = 595.0;

  // ---------------- palette (sampled from the reference doc) ----------------
  static final PdfColor cyanHeader = PdfColor(2, 165, 227); // 0.0078,0.6471,0.8902
  static final PdfColor ink = PdfColor(54, 54, 61); //        0.2118,0.2118,0.2392
  static final PdfColor black = PdfColor(0, 0, 0);
  static final PdfColor linkBlue = PdfColor(0, 0, 255);

  // ---------------- baselines, measured from the page top ----------------
  static const double leftMargin = 49.50;
  static const double rightEdge = 794.05;

  /// Measured line pitch of the body paragraph. Must stay in step with
  /// BODY_LEADING in modules/testimonial_engine.py.
  static const double bodyLeading = 18.80;

  static const double yInstitute = 72.60;
  static const double yTagline = 95.60;
  static const double yTitle = 191.35;
  static const double yCertify = 210.85;
  static const double yName = 244.10;
  static const double yAddress = 274.20;
  // Body baselines are no longer fixed: the paragraph renderer reflows
  // from yAddress downwards using bodyLeading, so the block grows or
  // shrinks with the real content instead of assuming five lines.
  static const double yPrincipal = 479.25;
  static const double yContact = 521.45;
  static const double yRef = 188.00;

  /// SL no, printed above the Ref# line. Measured from the reference doc.
  static const double ySl = 169.20;
  static const double slX = 57.60;

  // The reference aligns the meta block on the COLONS: labels start at
  // metaX, every colon lands on metaColonX and every value on
  // metaValueX, so the dates and numbers form one clean column however
  // long the individual labels are. Must stay in step with
  // modules/testimonial_engine.py.
  static const double metaX = 571.50;
  static const double metaColonX = 663.50;
  static const double metaValueX = 670.00;
  static const double yMetaIssue = 134.90;
  static const double yMetaReg = 150.90;
  static const double yMetaRoll = 167.30;
  static const double yMetaSession = 183.60;

  // ---------------- decorative rules ----------------
  static const double ruleHeaderX1 = 189.25;
  static const double ruleHeaderX2 = 654.30;
  static const double ruleHeaderY = 75.75;
  static const double ruleTitleX1 = 359.35;
  static const double ruleTitleX2 = 484.15;
  static const double ruleTitleY = 193.80;

  // ---------------- type sizes ----------------
  static const double sizeInstitute = 20.0;
  static const double sizeTitle = 20.0;
  static const double sizeCertify = 14.0;
  static const double sizeBody = 12.0;
  static const double sizePrincipal = 14.0;
  static const double sizeMeta = 12.0;

  /// Ascent as a fraction of the reported line height, used to convert a
  /// baseline into the top edge Syncfusion expects. NotoSerif reports
  /// ascender 1069 / descender -293, giving 1069 / 1362.
  static const double serifAscentRatio = 0.7849;

  /// Ascent ratio of the calligraphic face currently resolved.
  ///
  /// This is NOT a constant, because the candidate faces differ sharply:
  ///
  ///   Lucida Unicode Calligraphy  ascender 1484 / descender -564 -> 0.7246
  ///   RGEN Calligraphy                                           -> 0.7810
  ///   NotoSerif italics                                          -> 0.7849
  ///
  /// Hard-coding one value would push text roughly 4 pt off the baseline
  /// whenever a different face won resolution. [_ascentRatioOf] reads the
  /// real numbers out of the font file, so every candidate lands on the
  /// exact same baseline as the Python engine.
  static double calligraphyAscentRatio = 0.7800;

  /// Derive ascent / (ascent + |descent|) straight from a font's `hhea`
  /// table. Falls back to [fallback] if the bytes cannot be parsed.
  static double _ascentRatioOf(Uint8List bytes, double fallback) {
    try {
      final ByteData view = ByteData.sublistView(bytes);
      final int numTables = view.getUint16(4);
      for (int i = 0; i < numTables; i++) {
        final int rec = 12 + 16 * i;
        final tag = String.fromCharCodes(bytes.sublist(rec, rec + 4));
        if (tag == 'hhea') {
          final int offset = view.getUint32(rec + 8);
          // hhea: version(4) ascender(int16) descender(int16)
          final int ascender = view.getInt16(offset + 4);
          final int descender = view.getInt16(offset + 6);
          final int span = ascender - descender;
          if (span > 0) return ascender / span;
        }
      }
    } catch (_) {
      // fall through
    }
    return fallback;
  }

  // ---------------- fixed institutional strings ----------------
  static const String instituteName = 'RABEYA COMMUNITY PARAMEDIC INSTITUTE';
  static const String instituteTagline = 'Community Medical & Education Institute';
  static const String docTitle = 'Testimonial';
  static const String certifyLead = 'This is to certify that';
  static const String principalLabel = 'Principal';
  static const String contactEmail = 'rabeyaeducation@gmail.com';
  static const String contactMobile = ', Mobile: 01400698135, 01747812303';

  /// Candidate calligraphic faces, best first.
  ///
  /// 1. Genuine **Lucida Unicode Calligraphy** (v1.67) - the exact
  ///    typefaces embedded in the reference document, licensed to the
  ///    operator. Verified to reproduce its advance widths to within
  ///    0.0001%, so output is indistinguishable from the original.
  /// 2. RGEN Calligraphy - bundled and redistributable. Chancery outlines
  ///    from TeX Gyre Chorus (GUST Font License) carrying the advance
  ///    widths recovered from the reference document, so justified lines
  ///    break exactly where the original did (width RMS error < 0.1%).
  ///    See assets/fonts/RGENCalligraphy-LICENSE.md.
  /// 3. NotoSerif italics - last-resort guarantee that rendering never
  ///    fails, at the cost of the calligraphic look.
  static const List<List<String>> calligraphyCandidates = [
    ['assets/fonts/Lucida-Regular.ttf', 'assets/fonts/Lucida-Bold.ttf'],
    ['assets/fonts/LucidaCalligraphy-Regular.ttf', 'assets/fonts/LucidaCalligraphy-Bold.ttf'],
    ['assets/fonts/RGENCalligraphy-Regular.ttf', 'assets/fonts/RGENCalligraphy-Bold.ttf'],
    ['assets/fonts/NotoSerif-Italic.ttf', 'assets/fonts/NotoSerif-BoldItalic.ttf'],
  ];

  /// Convert a top-down baseline into the top edge of a Syncfusion text box.
  static double _top(double baselineFromTop, PdfFont font, double ratio) {
    return baselineFromTop - (font.height * ratio);
  }

  static Future<Uint8List?> _tryLoad(String assetPath) async {
    try {
      final ByteData data = await rootBundle.load(assetPath);
      return data.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  /// Render a Testimonial and return the finished PDF bytes.
  static Future<Uint8List> generatePdf(TestimonialModel data) async {
    // 1. Load the pristine base canvas (gold border + institutional seal).
    final ByteData templateData = await rootBundle.load('assets/testimonial_template.pdf');
    final PdfDocument document =
        PdfDocument(inputBytes: templateData.buffer.asUint8List());
    final PdfPage page = document.pages[0];
    final PdfGraphics g = page.graphics;

    // 2. Fonts. Serif is guaranteed; the calligraphic face degrades
    //    gracefully through the candidate list above.
    final Uint8List serifRegularBytes =
        (await _tryLoad('assets/fonts/NotoSerif-Regular.ttf'))!;
    final Uint8List serifBoldBytes =
        (await _tryLoad('assets/fonts/NotoSerif-Bold.ttf'))!;

    Uint8List? calligRegularBytes;
    Uint8List? calligBoldBytes;
    for (final pair in calligraphyCandidates) {
      final regular = await _tryLoad(pair[0]);
      if (regular == null) continue;
      calligRegularBytes = regular;
      calligBoldBytes = await _tryLoad(pair[1]) ?? regular;
      break;
    }
    calligRegularBytes ??= serifRegularBytes;
    calligBoldBytes ??= serifBoldBytes;

    // Whichever calligraphic face won, read its true ascent ratio so the
    // baselines match the Python engine exactly. Lucida (0.7246) and
    // NotoSerif (0.7849) differ by enough to shift text ~4 pt otherwise.
    calligraphyAscentRatio = _ascentRatioOf(calligRegularBytes, 0.7800);

    final PdfFont serifHeader = PdfTrueTypeFont(serifBoldBytes, sizeInstitute);
    final PdfFont serifMeta = PdfTrueTypeFont(serifRegularBytes, sizeMeta);
    final PdfFont serifPrincipal = PdfTrueTypeFont(serifRegularBytes, sizePrincipal);

    final PdfFont calligTitle = PdfTrueTypeFont(calligBoldBytes, sizeTitle);
    final PdfFont calligCertify = PdfTrueTypeFont(calligBoldBytes, sizeCertify);
    final PdfFont calligRegular = PdfTrueTypeFont(calligRegularBytes, sizeBody);
    final PdfFont calligBold = PdfTrueTypeFont(calligBoldBytes, sizeBody);

    final PdfBrush brushCyan = PdfSolidBrush(cyanHeader);
    final PdfBrush brushInk = PdfSolidBrush(ink);
    final PdfBrush brushBlack = PdfSolidBrush(black);
    final PdfBrush brushLink = PdfSolidBrush(linkBlue);

    // ---------------- header ----------------
    _drawCentered(g, instituteName, serifHeader, brushCyan, yInstitute,
        serifAscentRatio);
    _drawRule(g, ruleHeaderX1, ruleHeaderX2, ruleHeaderY, cyanHeader, 1.90);
    _drawCentered(g, instituteTagline, serifHeader, brushCyan, yTagline,
        serifAscentRatio);

    // ---------------- SL no (above Ref#) ----------------
    if (data.slNo.trim().isNotEmpty) {
      _drawAt(g, data.slNo.trim(), serifMeta, brushBlack, slX, ySl,
          serifAscentRatio, 200);
    }

    // ---------------- Ref# ----------------
    if (data.refNo.trim().isNotEmpty) {
      _drawAt(g, 'Ref# ${data.refNo.trim()}', serifMeta, brushBlack, 55.95,
          yRef, serifAscentRatio, 400);
    }

    // ---------------- right-hand meta column (colon-aligned) ----------
    for (final row in <List<dynamic>>[
      [yMetaIssue, 'Issue Date', data.issueDate.trim()],
      [yMetaReg, 'Registration No', data.registrationNo.trim()],
      [yMetaRoll, 'Roll', data.roll.trim()],
      [yMetaSession, 'Session', data.session.trim()],
    ]) {
      final double y = row[0] as double;
      _drawAt(g, row[1] as String, serifMeta, brushBlack, metaX, y,
          serifAscentRatio, 120);
      _drawAt(g, ':', serifMeta, brushBlack, metaColonX, y,
          serifAscentRatio, 12);
      _drawAt(g, row[2] as String, serifMeta, brushBlack, metaValueX, y,
          serifAscentRatio, 160);
    }

    // ---------------- title ----------------
    _drawCentered(g, docTitle, calligTitle, brushCyan, yTitle,
        calligraphyAscentRatio);
    _drawRule(g, ruleTitleX1, ruleTitleX2, ruleTitleY, cyanHeader, 1.00);
    _drawCentered(g, certifyLead, calligCertify, brushInk, yCertify,
        calligraphyAscentRatio);

    // ---------------- student name ----------------
    _drawCentered(g, data.name.trim().toUpperCase(), calligBold, brushInk,
        yName, calligraphyAscentRatio);

    // ---------------- address + narrative (one reflowing paragraph) ----
    final List<_Run> addressRuns = [
      _Run('S/D of ', calligRegular),
      _Run(data.sdOf.trim(), calligBold),
      _Run(', Vill: ', calligRegular),
      _Run('${data.vill.trim()},', calligBold),
      _Run(' P.O: ', calligRegular),
      _Run('${data.po.trim()},', calligBold),
      _Run(' P.S: ', calligRegular),
      _Run('${data.ps.trim()},', calligBold),
      _Run(' Dist: ', calligRegular),
      _Run(data.dist.trim(), calligBold),
      _Run(', is a', calligRegular),
    ];
    // ---------------- body ----------------
    // The address sentence and the narrative that follows are ONE
    // continuous paragraph in the reference document. Treating them as
    // such lets the line-breaker reflow around however long the
    // student's real details are, instead of forcing pre-baked breaks
    // that only suit reference-length data.
    final String duration = data.courseDuration.trim().isEmpty
        ? TestimonialModel.defaultCourseDuration
        : data.courseDuration.trim();

    final List<_Run> paragraph1 = [
      ...addressRuns,
      _Run(
        ' regular Student of Rabeya Community Paramedic Institute. '
        'He/She has completed $duration Community Paramedic Course. '
        'He/She appeared at the Final Examination, held on ',
        calligRegular,
      ),
      _Run(data.heldOn.trim(), calligBold),
      _Run(
        '. His/her Registration was issued by Bangladesh Nursing and '
        'Midwifery Council (BNMC).',
        calligRegular,
      ),
    ];

    double yNext = _drawParagraph(g, paragraph1, leftMargin, rightEdge,
        yAddress, brushInk, calligraphyAscentRatio);

    // Blank line between the two paragraphs, as in the reference.
    yNext += bodyLeading;

    final List<_Run> paragraph2 = [
      _Run(
        "To the best of my knowledge, he/she didn't take part of any "
        'activity subversive of the state or discipline of this institute '
        'during his/her study, I wish his/her every Success in life.',
        calligRegular,
      ),
    ];

    _drawParagraph(g, paragraph2, leftMargin, rightEdge, yNext, brushInk,
        calligraphyAscentRatio);

    // ---------------- principal ----------------
    _drawAt(g, principalLabel, serifPrincipal, brushInk, 685.55, yPrincipal,
        serifAscentRatio, 140);

    // ---------------- contact footer ----------------
    const String emailLabel = 'Email: ';
    // measureString trims the trailing space, so add it back explicitly -
    // otherwise the label collides with the address ("Email:rabeya...").
    final double wLabel =
        serifMeta.measureString(emailLabel.trimRight()).width +
            _spaceWidthOf(serifMeta);
    final double wEmail = serifMeta.measureString(contactEmail).width;
    final double wMobile = serifMeta.measureString(contactMobile).width;
    final double startX = (pageWidth - (wLabel + wEmail + wMobile)) / 2.0;
    final double contactTop = _top(yContact, serifMeta, serifAscentRatio);

    g.drawString(emailLabel, serifMeta,
        brush: brushInk,
        bounds: Rect.fromLTWH(startX, contactTop, wLabel + 4, serifMeta.height));

    final double emailX = startX + wLabel;
    g.drawString(contactEmail, serifMeta,
        brush: brushLink,
        bounds: Rect.fromLTWH(emailX, contactTop, wEmail + 4, serifMeta.height));

    // underline the address, exactly as the reference does
    g.drawLine(
      PdfPen(linkBlue, width: 0.60),
      Offset(emailX, yContact + 2.2),
      Offset(emailX + wEmail, yContact + 2.2),
    );

    g.drawString(contactMobile, serifMeta,
        brush: brushInk,
        bounds: Rect.fromLTWH(
            emailX + wEmail, contactTop, wMobile + 6, serifMeta.height));

    // 3. Serialise.
    final List<int> bytes = document.saveSync();
    document.dispose();
    return Uint8List.fromList(bytes);
  }

  // ------------------------------------------------------------------
  // drawing helpers
  // ------------------------------------------------------------------

  static void _drawAt(PdfGraphics g, String text, PdfFont font, PdfBrush brush,
      double x, double baselineFromTop, double ratio, double width) {
    if (text.isEmpty) return;
    g.drawString(text, font,
        brush: brush,
        bounds: Rect.fromLTWH(
            x, _top(baselineFromTop, font, ratio), width, font.height + 4));
  }

  static void _drawCentered(PdfGraphics g, String text, PdfFont font,
      PdfBrush brush, double baselineFromTop, double ratio) {
    if (text.isEmpty) return;
    final double width = font.measureString(text).width;
    final double x = (pageWidth - width) / 2.0;
    g.drawString(text, font,
        brush: brush,
        bounds: Rect.fromLTWH(x, _top(baselineFromTop, font, ratio), width + 6,
            font.height + 4));
  }

  static void _drawRule(PdfGraphics g, double x1, double x2, double y,
      PdfColor colour, double width) {
    g.drawLine(PdfPen(colour, width: width), Offset(x1, y), Offset(x2, y));
  }

  /// Split styled runs into words, keeping multi-font words intact.
  static List<_Word> _tokenize(List<_Run> runs) {
    final List<_Word> words = [];
    List<_Run> current = [];

    for (final run in runs) {
      if (run.text.isEmpty) continue;
      final parts = run.text.split(' ');
      for (int i = 0; i < parts.length; i++) {
        if (i > 0 && current.isNotEmpty) {
          words.add(_Word(List<_Run>.from(current)));
          current = [];
        }
        if (parts[i].isNotEmpty) {
          current.add(_Run(parts[i], run.font));
        }
      }
    }
    if (current.isNotEmpty) words.add(_Word(current));
    return words;
  }

  /// Width of a single space in [font].
  ///
  /// Syncfusion's `measureString` TRIMS whitespace, so measuring `' '`
  /// directly returns ~0 and every word gap collapses (the words run
  /// together as "Toothebestofmyknowledge"). Measuring the difference
  /// between "a a" and "aa" recovers the real advance width and is
  /// immune to that trimming.
  static double _spaceWidthOf(PdfFont font) {
    final double withSpace = font.measureString('a a').width;
    final double without = font.measureString('aa').width;
    final double delta = withSpace - without;
    if (delta > 0.1) return delta;
    // Last-resort fallback: a space is ~1/4 em in these faces.
    return font.size * 0.25;
  }

  /// Greedy line-breaker. Packs [words] into lines no wider than
  /// [maxWidth] at natural spacing.
  ///
  /// This mirrors `_wrap_words` in modules/testimonial_engine.py exactly,
  /// so the Python CLI and this app break lines in the same places.
  static List<List<_Word>> _wrapWords(
      List<_Word> words, double maxWidth, double spaceWidth) {
    final List<List<_Word>> lines = [];
    List<_Word> current = [];
    double currentWidth = 0;

    for (final word in words) {
      final double w = word.width();
      final double tentative =
          current.isEmpty ? w : currentWidth + spaceWidth + w;

      if (current.isNotEmpty && tentative > maxWidth) {
        lines.add(current);
        current = [word];
        currentWidth = w;
      } else {
        current.add(word);
        currentWidth = tentative;
      }
    }

    if (current.isNotEmpty) lines.add(current);
    return lines;
  }

  /// Reflow styled runs into as many justified lines as the content needs.
  ///
  /// Line breaks are computed from the ACTUAL measured text, so short
  /// field values no longer leave a line stretched across the full
  /// column. Every line is justified except the last, which is set flush
  /// left in the normal typographic manner.
  ///
  /// Returns the top-down baseline the NEXT block should start on.
  static double _drawParagraph(
      PdfGraphics g,
      List<_Run> runs,
      double xStart,
      double xEnd,
      double yFirst,
      PdfBrush brush,
      double ratio,
      {double leading = bodyLeading}) {
    final words = _tokenize(runs);
    if (words.isEmpty) return yFirst;

    final double spaceWidth = _spaceWidthOf(words.first.parts.first.font);
    final lines = _wrapWords(words, xEnd - xStart, spaceWidth);

    double y = yFirst;
    for (int i = 0; i < lines.length; i++) {
      _drawLineWords(g, lines[i], xStart, xEnd, y, brush, ratio,
          justify: i != lines.length - 1, spaceWidth: spaceWidth);
      y += leading;
    }
    return y;
  }

  /// Draw one already-broken line of words.
  static void _drawLineWords(PdfGraphics g, List<_Word> words, double xStart,
      double xEnd, double baselineFromTop, PdfBrush brush, double ratio,
      {required bool justify, required double spaceWidth}) {
    if (words.isEmpty) return;

    double space;
    if (!justify || words.length == 1) {
      space = spaceWidth;
    } else {
      double natural = 0;
      for (final word in words) {
        natural += word.width();
      }
      space = (xEnd - xStart - natural) / (words.length - 1);
      final double minSpace = spaceWidth * 0.62;
      if (space < minSpace) space = minSpace;
    }

    double cursor = xStart;
    for (final word in words) {
      for (final part in word.parts) {
        final double w = part.font.measureString(part.text).width;
        g.drawString(part.text, part.font,
            brush: brush,
            bounds: Rect.fromLTWH(cursor, _top(baselineFromTop, part.font, ratio),
                w + 4, part.font.height + 4));
        cursor += w;
      }
      cursor += space;
    }
  }
}
