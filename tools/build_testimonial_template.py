#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
====================================================================
 RGEN - Testimonial Base Template Builder
====================================================================
Builds `assets/testimonial_template.pdf` : the pristine A4-landscape
base canvas for the Testimonial generator.

The base template intentionally contains ONLY the static artwork:
    * the gold decorative border (full-bleed raster, 1512x992 RGBA)
    * the RCPI institutional seal (233x233 RGBA)

Every single piece of text - including the fixed institute header and
the fully editable student fields - is painted at runtime by
`modules/testimonial_engine.py` (Python) and
`android_app/lib/services/testimonial_pdf.dart` (Flutter).

Keeping the template text-free means:
    1. There is exactly ONE source of truth for typography/coordinates.
    2. Fonts never get double-embedded (smaller PDFs).
    3. Any label can be promoted to an editable field later without
       ever having to regenerate this binary again.

This writer emits raw PDF 1.4 bytes with no third-party PDF library,
so it runs on a bare Python install. Pillow is used only to read the
two source PNGs.

Usage:
    python3 tools/build_testimonial_template.py
====================================================================
"""

import os
import sys
import zlib

try:
    from PIL import Image
except ImportError:  # pragma: no cover
    sys.exit("Pillow is required to build the template: pip install pillow")

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IMAGES_DIR = os.path.join(BASE_DIR, "assets", "images")
OUT_PDF = os.path.join(BASE_DIR, "assets", "testimonial_template.pdf")

PAGE_WIDTH = 842.0
PAGE_HEIGHT = 595.0

# Placement of the artwork, in PDF user space (origin = bottom-left).
# These numbers were recovered from the original reference document by
# composing its content-stream CTMs, so the output is pixel-faithful.
BORDER_BOX = (-3.65, -1.95, 845.85, 599.05)   # x, y, width, height (full bleed)
SEAL_BOX = (385.35, 422.20, 72.85, 72.85)     # x, y, width, height


def load_rgba(path):
    """Return (width, height, rgb_bytes, alpha_bytes) for a PNG."""
    with Image.open(path) as im:
        im = im.convert("RGBA")
        w, h = im.size
        rgb = im.convert("RGB").tobytes()
        alpha = im.getchannel("A").tobytes()
    return w, h, rgb, alpha


class PdfWriter:
    """Minimal sequential PDF object writer."""

    def __init__(self):
        self.objects = [None]  # 1-indexed

    def reserve(self):
        self.objects.append(None)
        return len(self.objects) - 1

    def put(self, num, payload):
        self.objects[num] = payload

    def add(self, payload):
        num = self.reserve()
        self.put(num, payload)
        return num

    def build(self):
        out = bytearray(b"%PDF-1.4\n%\xa1\xb3\xc5\xd7\n")
        offsets = [0] * (len(self.objects))
        for num in range(1, len(self.objects)):
            offsets[num] = len(out)
            out += f"{num} 0 obj\n".encode("latin-1")
            out += self.objects[num]
            out += b"\nendobj\n"
        xref_pos = len(out)
        count = len(self.objects)
        out += f"xref\n0 {count}\n".encode("latin-1")
        out += b"0000000000 65535 f \n"
        for num in range(1, count):
            out += f"{offsets[num]:010d} 00000 n \n".encode("latin-1")
        out += (
            f"trailer\n<< /Size {count} /Root 1 0 R >>\n"
            f"startxref\n{xref_pos}\n%%EOF\n"
        ).encode("latin-1")
        return bytes(out)


def image_pair(writer, path):
    """Embed a PNG as an Image XObject plus its DeviceGray SMask."""
    w, h, rgb, alpha = load_rgba(path)

    smask_num = writer.reserve()
    smask_data = zlib.compress(alpha, 9)
    writer.put(
        smask_num,
        (
            f"<< /Type /XObject /Subtype /Image /Width {w} /Height {h} "
            f"/ColorSpace /DeviceGray /BitsPerComponent 8 /Filter /FlateDecode "
            f"/Length {len(smask_data)} >>\nstream\n"
        ).encode("latin-1")
        + smask_data
        + b"\nendstream",
    )

    img_num = writer.reserve()
    img_data = zlib.compress(rgb, 9)
    writer.put(
        img_num,
        (
            f"<< /Type /XObject /Subtype /Image /Width {w} /Height {h} "
            f"/ColorSpace /DeviceRGB /SMask {smask_num} 0 R /BitsPerComponent 8 "
            f"/Filter /FlateDecode /Length {len(img_data)} >>\nstream\n"
        ).encode("latin-1")
        + img_data
        + b"\nendstream",
    )
    return img_num


def main():
    border_png = os.path.join(IMAGES_DIR, "testimonial_border.png")
    seal_png = os.path.join(IMAGES_DIR, "rcpi_seal.png")
    for p in (border_png, seal_png):
        if not os.path.exists(p):
            sys.exit(f"Missing required artwork: {p}")

    writer = PdfWriter()
    catalog = writer.reserve()
    pages = writer.reserve()
    page = writer.reserve()

    border_obj = image_pair(writer, border_png)
    seal_obj = image_pair(writer, seal_png)

    bx, by, bw, bh = BORDER_BOX
    sx, sy, sw, sh = SEAL_BOX
    content = (
        # opaque white paper
        "q 1 1 1 rg 0 0 {pw} {ph} re f Q\n"
        # full-bleed gold border
        "q {bw} 0 0 {bh} {bx} {by} cm /ImBorder Do Q\n"
        # institutional seal
        "q {sw} 0 0 {sh} {sx} {sy} cm /ImSeal Do Q\n"
    ).format(
        pw=PAGE_WIDTH, ph=PAGE_HEIGHT,
        bw=bw, bh=bh, bx=bx, by=by,
        sw=sw, sh=sh, sx=sx, sy=sy,
    ).encode("latin-1")

    content_z = zlib.compress(content, 9)
    contents = writer.add(
        (
            f"<< /Length {len(content_z)} /Filter /FlateDecode >>\nstream\n"
        ).encode("latin-1")
        + content_z
        + b"\nendstream"
    )

    writer.put(catalog, f"<< /Type /Catalog /Pages {pages} 0 R >>".encode("latin-1"))
    writer.put(
        pages,
        f"<< /Type /Pages /Kids [{page} 0 R] /Count 1 >>".encode("latin-1"),
    )
    writer.put(
        page,
        (
            f"<< /Type /Page /Parent {pages} 0 R "
            f"/MediaBox [0 0 {PAGE_WIDTH} {PAGE_HEIGHT}] "
            f"/Resources << /XObject << /ImBorder {border_obj} 0 R "
            f"/ImSeal {seal_obj} 0 R >> >> "
            f"/Contents {contents} 0 R >>"
        ).encode("latin-1"),
    )

    data = writer.build()
    os.makedirs(os.path.dirname(OUT_PDF), exist_ok=True)
    with open(OUT_PDF, "wb") as f:
        f.write(data)

    print(f"[OK] Wrote {OUT_PDF} ({len(data) / 1024.0:.1f} KB)")


if __name__ == "__main__":
    main()
