"""
Tests for the Testimonial engine: content, fonts, filename safety,
reflow (no collapsed words / column overflow), and template guards.
"""

import os
import tempfile
import unittest

import pypdf
from reportlab.pdfgen import canvas as rl_canvas

from modules.testimonial_engine import (
    PAGE_HEIGHT,
    PAGE_WIDTH,
    RIGHT_EDGE,
    TEMPLATE_PDF,
    calligraphy_source,
    format_sl_no,
    generate_testimonial,
    safe_filename,
)
from tests.samples import TESTIMONIAL, TESTIMONIAL_SHORT


class TestimonialEngineTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="rgen_test_testimonial_")
        self.addCleanup(self.tmp.cleanup)

    def output_path(self, name):
        return os.path.join(self.tmp.name, name)

    def extract_text(self, path):
        return pypdf.PdfReader(path).pages[0].extract_text()

    # ------------------------------------------------------------ content

    def test_generates_valid_pdf_with_all_fields(self):
        out = self.output_path("testimonial.pdf")
        path = generate_testimonial(TESTIMONIAL, out)

        self.assertTrue(os.path.exists(path))
        self.assertGreater(os.path.getsize(path), 50_000)

        reader = pypdf.PdfReader(path)
        self.assertEqual(len(reader.pages), 1)
        self.assertAlmostEqual(reader.pages[0].mediabox.width, PAGE_WIDTH, delta=0.5)
        self.assertAlmostEqual(reader.pages[0].mediabox.height, PAGE_HEIGHT, delta=0.5)

        # pypdf breaks the extracted body into one token per line, so
        # normalise whitespace before asserting on phrases.
        text = " ".join(self.extract_text(path).split())
        for expected in (
            "RABEYA COMMUNITY PARAMEDIC INSTITUTE",
            "Testimonial",
            "AEYSHA AKTER",  # name renders upper-case
            "A Salam Mollah",
            "Bagerhat",
            "13192",
            "25901765",
            "2023-2024",
            "RCPI/BNC/PROSA-77/2014/663",
            "Two (02) years",
            "Principal",
            "rabeyaeducation@gmail.com",
        ):
            self.assertIn(expected, text, f"missing {expected!r} in output")

    def test_missing_fields_fall_back_to_defaults(self):
        path = generate_testimonial({}, self.output_path("defaults.pdf"))
        text = self.extract_text(path)
        self.assertIn("OCTOBER-2025", text)  # default held_on
        self.assertIn("2023-2024", text)  # default session

    def test_sl_label_is_added_and_normalised(self):
        cases = {
            "1": "SL- 0001",
            "14": "SL- 0014",
            "0014": "SL- 0014",
            "SL-14": "SL- 0014",
            "SL- 0014": "SL- 0014",
            "sl - 14": "SL- 0014",
            "2024/14": "SL- 2024/14",
        }
        for supplied, expected in cases.items():
            with self.subTest(supplied=supplied):
                self.assertEqual(format_sl_no(supplied), expected)

        self.assertEqual(format_sl_no(""), "")

        data = dict(TESTIMONIAL, sl_no="14")
        path = generate_testimonial(data, self.output_path("sl-prefix.pdf"))
        self.assertIn("SL- 0014", self.extract_text(path))

    def test_calligraphy_font_resolves_to_a_real_face(self):
        # Neither "fallback" (no calligraphic font at all) nor a crash.
        self.assertNotEqual(calligraphy_source(), "fallback")

    # ------------------------------------------------------------ geometry

    def test_short_values_do_not_overflow_the_column(self):
        """Regression guard: short field values used to stretch a
        half-empty line across the full column."""
        try:
            import pymupdf
        except ImportError:
            self.skipTest("pymupdf not installed")

        path = generate_testimonial(TESTIMONIAL_SHORT, self.output_path("short.pdf"))
        page = pymupdf.open(path)[0]
        words = page.get_text("words")
        self.assertTrue(words)

        overflow = [w for w in words if w[2] > RIGHT_EDGE + 2]
        self.assertEqual(overflow, [], f"words escape the column: {overflow[:5]}")

    def test_words_are_never_collapsed(self):
        """Regression guard: every pair of words on a line must keep a
        visible gap (the Syncfusion measureString(' ') trap)."""
        try:
            import pymupdf
        except ImportError:
            self.skipTest("pymupdf not installed")

        path = generate_testimonial(TESTIMONIAL_SHORT, self.output_path("gap.pdf"))
        page = pymupdf.open(path)[0]

        rows = {}
        for x0, _y0, x1, y1, word, *_ in page.get_text("words"):
            rows.setdefault(round(y1, 1), []).append((x0, x1, word))

        checked = 0
        for items in rows.values():
            items.sort()
            for (_, prev_x1, prev_w), (next_x0, _, next_w) in zip(items, items[1:]):
                gap = next_x0 - prev_x1
                self.assertGreaterEqual(
                    gap,
                    0.8,
                    f"words running together: {prev_w!r} + {next_w!r} ({gap:.2f}pt)",
                )
                checked += 1
        self.assertGreater(checked, 10)

    # ------------------------------------------------------------ filename safety

    def test_safe_filename_normal_cases(self):
        # Note: '.' is stripped by design (alphanumerics, space, '_',
        # '-' only), so "Md." becomes "Md_".
        self.assertEqual(safe_filename("Md. Chaleh Ahammad"), "Md_Chaleh_Ahammad_Testimonial.pdf")
        self.assertEqual(safe_filename(""), "Testimonial_Testimonial.pdf")
        self.assertEqual(safe_filename("a/b?c*d"), "abcd_Testimonial.pdf")

    # ------------------------------------------------------------ template guards

    def test_missing_template_raises(self):
        with self.assertRaises(FileNotFoundError):
            generate_testimonial(
                TESTIMONIAL, self.output_path("x.pdf"), template_path=self.output_path("nope.pdf")
            )

    def test_wrong_size_template_rejected(self):
        wrong = self.output_path("wrong.pdf")
        c = rl_canvas.Canvas(wrong, pagesize=(300, 200))
        c.drawString(10, 10, "x")
        c.save()
        with self.assertRaises(ValueError):
            generate_testimonial(TESTIMONIAL, self.output_path("x.pdf"), template_path=wrong)

    def test_bundled_template_passes_validation(self):
        path = generate_testimonial(
            TESTIMONIAL, self.output_path("shipped.pdf"), template_path=TEMPLATE_PDF
        )
        self.assertTrue(os.path.exists(path))


if __name__ == "__main__":
    unittest.main()
