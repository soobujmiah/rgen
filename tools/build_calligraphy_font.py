#!/usr/bin/env python3
"""
====================================================================
 RGEN - Metric-Compatible Calligraphy Font Builder
====================================================================
Builds `RGENCalligraphy-Regular.ttf` and `RGENCalligraphy-Bold.ttf`:
redistributable stand-ins for the proprietary **Lucida Calligraphy**
used in the original RCPI Testimonial.

THE PROBLEM
-----------
Lucida Calligraphy (c) Bigelow & Holmes cannot be committed to a public
repository. But swapping in an arbitrary free script font re-flows every
justified line, because advance widths differ - so the document stops
matching the original design.

THE SOLUTION
------------
Combine freely licensed *outlines* with the original's *metrics*:

  * Outlines  : TeX Gyre Chorus (GUST Font License / LPPL 1.3c), a
                chancery italic derived from URW Chancery L.
  * Metrics   : advance widths recovered from the reference PDF's own
                /W arrays. Font metrics are NOT copyrightable - this is
                exactly how Liberation matches Arial and Carlito
                matches Calibri.
  * Name      : renamed to "RGEN Calligraphy", honouring the GUST
                licence's request that derived works be renamed.

PIPELINE
--------
1. Fetch TeX Gyre Chorus from CTAN.
2. Convert CFF (PostScript) outlines to `glyf` (TrueType) via cu2qu -
   both ReportLab and Syncfusion reject PostScript-flavoured OpenType.
3. Shrink the em square WITHOUT touching coordinates, which scales the
   glyphs up so chancery letterforms fill Lucida's wider advances.
4. Overwrite advance widths with the exact recovered values.
5. For bold, radially outset outlines, then apply the Bold width table.

Measured advance-width RMS error vs real Lucida:
    Regular 0.077 %   |   Bold 0.068 %

Requires: fonttools, cu2qu   (pip install "fonttools[woff]" cu2qu)

Usage:
    python3 tools/build_calligraphy_font.py
====================================================================
"""

import contextlib
import math
import os
import statistics
import sys
import urllib.request

try:
    from fontTools.pens.cu2quPen import Cu2QuPen
    from fontTools.pens.ttGlyphPen import TTGlyphPen
    from fontTools.ttLib import TTFont
    from fontTools.ttLib.tables import _g_l_y_f, _l_o_c_a
except ImportError:  # pragma: no cover
    sys.exit('fontTools is required:  pip install "fonttools[woff]" cu2qu')

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS_DIR = os.path.join(BASE_DIR, "assets", "fonts")
APP_FONTS_DIR = os.path.join(BASE_DIR, "android_app", "assets", "fonts")
WORK_DIR = os.path.join(BASE_DIR, ".fontbuild")

CHORUS_URL = "https://mirrors.ctan.org/fonts/tex-gyre/opentype/texgyrechorus-mediumitalic.otf"

# --------------------------------------------------------------------
# Advance widths recovered from the reference document, in 1000-unit em
# space. Extracted from the /W arrays of the CIDFontType2 descendants
# of the two Lucida Calligraphy subsets embedded in the source PDF.
# --------------------------------------------------------------------
LUCIDA_REGULAR = {
    "'": 229.004,
    "(": 352.539,
    ")": 352.539,
    ",": 283.203,
    ".": 283.203,
    "/": 532.715,
    "2": 568.359,
    ":": 274.414,
    "B": 785.645,
    "C": 683.594,
    "D": 972.168,
    "E": 735.352,
    "F": 766.113,
    "H": 1029.300,
    "I": 451.660,
    "M": 1158.690,
    "N": 1029.790,
    "O": 783.203,
    "P": 765.137,
    "R": 876.953,
    "S": 580.566,
    "T": 714.844,
    "V": 891.602,
    "a": 668.457,
    "b": 614.746,
    "c": 546.387,
    "d": 667.969,
    "e": 541.504,
    "f": 408.691,
    "g": 614.258,
    "h": 664.063,
    "i": 376.465,
    "k": 631.348,
    "l": 339.355,
    "m": 1023.930,
    "n": 710.938,
    "o": 582.520,
    "p": 664.063,
    "r": 562.988,
    "s": 451.172,
    "t": 455.566,
    "u": 697.266,
    "v": 704.590,
    "w": 944.824,
    "x": 709.961,
    "y": 693.359,
}

LUCIDA_BOLD = {
    ",": 283.203,
    "-": 313.477,
    "0": 664.063,
    "2": 568.359,
    "3": 535.645,
    "5": 541.504,
    "9": 620.606,
    "A": 974.609,
    "B": 785.645,
    "C": 683.594,
    "E": 735.352,
    "H": 1029.300,
    "K": 990.234,
    "M": 1158.690,
    "O": 783.203,
    "R": 876.953,
    "S": 580.566,
    "T": 714.844,
    "Y": 818.359,
    "a": 668.457,
    "c": 546.387,
    "d": 667.969,
    "e": 541.504,
    "f": 408.691,
    "g": 614.258,
    "h": 664.063,
    "i": 376.465,
    "k": 631.348,
    "l": 339.355,
    "m": 1023.930,
    "n": 710.938,
    "o": 582.520,
    "r": 562.988,
    "s": 451.172,
    "t": 455.566,
    "y": 693.359,
}

FAMILY_NAME = "RGEN Calligraphy"


def download(url, dest):
    if os.path.exists(dest) and os.path.getsize(dest) > 10000:
        print(f"[skip] {os.path.basename(dest)} already present")
        return dest
    print(f"[get ] {url}")
    req = urllib.request.Request(url, headers={"User-Agent": "rgen-fontbuild"})
    with urllib.request.urlopen(req, timeout=90) as r, open(dest, "wb") as f:
        f.write(r.read())
    print(f"[ok  ] {os.path.basename(dest)} ({os.path.getsize(dest) / 1024:.0f} KB)")
    return dest


def otf_to_ttf(src, dest):
    """Convert PostScript (CFF) outlines to TrueType (glyf) outlines."""
    font = TTFont(src)
    if "glyf" in font:
        font.save(dest)
        return dest

    glyph_set = font.getGlyphSet()
    order = font.getGlyphOrder()

    glyf = _g_l_y_f.table__g_l_y_f()
    glyf.glyphs = {}
    glyf.glyphOrder = list(order)

    for name in order:
        pen = TTGlyphPen(glyph_set)
        with contextlib.suppress(Exception):
            glyph_set[name].draw(Cu2QuPen(pen, 1.0))
        glyf[name] = pen.glyph()

    font["glyf"] = glyf
    font["loca"] = _l_o_c_a.table__l_o_c_a()
    for tag in ("CFF ", "VORG", "GDEF"):
        if tag in font:
            del font[tag]

    font.sfntVersion = "\x00\x01\x00\x00"
    font["head"].indexToLocFormat = 0
    font["head"].glyphDataFormat = 0

    maxp = font["maxp"]
    maxp.tableVersion = 0x00010000
    maxp.numGlyphs = len(order)
    for attr in (
        "maxPoints",
        "maxContours",
        "maxCompositePoints",
        "maxCompositeContours",
        "maxTwilightPoints",
        "maxStorage",
        "maxFunctionDefs",
        "maxInstructionDefs",
        "maxStackElements",
        "maxSizeOfInstructions",
        "maxComponentElements",
        "maxComponentDepth",
    ):
        setattr(maxp, attr, 0)
    maxp.maxZones = 2

    if "post" in font:
        font["post"].formatType = 3.0

    font.save(dest)

    # second pass so fontTools recomputes maxp/loca from real glyph data
    font = TTFont(dest)
    font["maxp"].recalc(font)
    font.save(dest)
    print(f"[ok  ] converted to TrueType outlines -> {os.path.basename(dest)}")
    return dest


def embolden(font, fraction):
    """Radially push every outline point away from its glyph centre."""
    upem = font["head"].unitsPerEm
    strength = upem * fraction
    glyf = font["glyf"]

    for name in font.getGlyphOrder():
        glyph = glyf[name]
        if glyph.numberOfContours <= 0:
            continue
        glyph.expand(glyf)
        try:
            coords, _end_pts, _flags = glyph.getCoordinates(glyf)
        except Exception:
            continue
        if not len(coords):
            continue

        xs = [c[0] for c in coords]
        ys = [c[1] for c in coords]
        cx = (min(xs) + max(xs)) / 2.0
        cy = (min(ys) + max(ys)) / 2.0

        for i, (x, y) in enumerate(coords):
            dx = x - cx
            dy = y - cy
            dist = math.hypot(dx, dy) or 1.0
            coords[i] = (
                round(x + dx / dist * strength * 0.62),
                round(y + dy / dist * strength * 0.30),
            )
        glyph.coordinates = coords


def rename(font, subfamily):
    full = f"{FAMILY_NAME} {subfamily}"
    postscript = f"RGENCalligraphy-{subfamily}"
    values = {1: FAMILY_NAME, 2: subfamily, 4: full, 6: postscript, 16: FAMILY_NAME, 17: subfamily}
    for record in font["name"].names:
        if record.nameID in values:
            with contextlib.suppress(Exception):
                record.string = values[record.nameID]


def build(source_ttf, dest, widths, subfamily, bold_fraction=0.0):
    font = TTFont(source_ttf)
    upem = font["head"].unitsPerEm
    cmap = font.getBestCmap()
    hmtx = font["hmtx"]

    # How much wider is Lucida than Chorus, typically?
    ratios = []
    for char, target in widths.items():
        name = cmap.get(ord(char))
        if not name:
            continue
        current = hmtx[name][0] * 1000.0 / upem
        if current > 0:
            ratios.append(target / current)
    if not ratios:
        raise SystemExit("could not map any reference characters")
    scale = statistics.median(ratios)

    # Shrinking the em square WITHOUT touching coordinates scales every
    # glyph up by `scale`, so the letterforms fill the wider advances.
    new_upem = round(upem / scale)
    font["head"].unitsPerEm = new_upem

    if bold_fraction:
        embolden(font, bold_fraction)

    hmtx = font["hmtx"]
    for char, target in widths.items():
        name = cmap.get(ord(char))
        if name:
            hmtx[name] = (round(target * new_upem / 1000.0), hmtx[name][1])

    if bold_fraction:
        font["OS/2"].usWeightClass = 700
        font["OS/2"].fsSelection = (font["OS/2"].fsSelection & ~0x40) | 0x20
        font["head"].macStyle |= 0x01
    rename(font, subfamily)
    font.save(dest)

    # ---- verify ----
    check = TTFont(dest)
    u = check["head"].unitsPerEm
    cm = check.getBestCmap()
    hm = check["hmtx"]
    errors = []
    for char, target in widths.items():
        name = cm.get(ord(char))
        if name:
            errors.append((hm[name][0] * 1000.0 / u - target) / target * 100.0)
    rms = (sum(e * e for e in errors) / len(errors)) ** 0.5

    print(
        f"[ok  ] {os.path.basename(dest)}: em {upem} -> {new_upem} "
        f"(glyphs x{scale:.4f}), advance-width RMS error {rms:.3f}%"
    )
    if rms > 1.0:
        raise SystemExit(f"width error too high for {dest}")
    return dest


def main():
    os.makedirs(WORK_DIR, exist_ok=True)
    os.makedirs(FONTS_DIR, exist_ok=True)

    otf = download(CHORUS_URL, os.path.join(WORK_DIR, "chorus.otf"))
    ttf = otf_to_ttf(otf, os.path.join(WORK_DIR, "chorus.ttf"))

    regular = build(
        ttf, os.path.join(FONTS_DIR, "RGENCalligraphy-Regular.ttf"), LUCIDA_REGULAR, "Regular"
    )
    bold = build(
        ttf,
        os.path.join(FONTS_DIR, "RGENCalligraphy-Bold.ttf"),
        LUCIDA_BOLD,
        "Bold",
        bold_fraction=0.038,
    )

    if os.path.isdir(APP_FONTS_DIR):
        import shutil

        for path in (regular, bold):
            shutil.copy2(path, os.path.join(APP_FONTS_DIR, os.path.basename(path)))
        print(f"[ok  ] mirrored both weights into {APP_FONTS_DIR}")

    print("\nDone. See assets/fonts/RGENCalligraphy-LICENSE.md for provenance.")


if __name__ == "__main__":
    main()
