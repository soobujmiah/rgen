"""
Tests for the Class Routine engine (publishing date overlay).
"""

import os
import tempfile
import unittest

import pypdf
from reportlab.pdfgen import canvas as rl_canvas

from modules.routine_engine import PAGE_HEIGHT, PAGE_WIDTH, TEMPLATE_PDF, generate_routine


class RoutineEngineTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="rgen_test_routine_")
        self.addCleanup(self.tmp.cleanup)

    def output_path(self, name):
        return os.path.join(self.tmp.name, name)

    def test_generates_pdf_with_publishing_date(self):
        out = self.output_path("routine.pdf")
        path = generate_routine("14/08/2026", out)

        self.assertTrue(os.path.exists(path))
        self.assertGreater(os.path.getsize(path), 50_000)

        reader = pypdf.PdfReader(path)
        self.assertEqual(len(reader.pages), 1)
        # NOTE: the routine template is 841x595 pt, unlike the other two
        # templates (842x595).  The engine's constants must keep matching.
        self.assertAlmostEqual(reader.pages[0].mediabox.width, PAGE_WIDTH, delta=0.5)
        self.assertAlmostEqual(reader.pages[0].mediabox.height, PAGE_HEIGHT, delta=0.5)
        self.assertIn("Publishing Date: 14/08/2026", reader.pages[0].extract_text())

    def test_blank_date_renders_placeholder(self):
        path = generate_routine("", self.output_path("blank.pdf"))
        text = pypdf.PdfReader(path).pages[0].extract_text()
        self.assertIn("Publishing Date: ------------------", text)

    def test_publishing_date_position_is_unchanged(self):
        """The date must stay right-aligned at x=803, baseline y=443.12
        (recovered from the reference document)."""
        try:
            import pymupdf
        except ImportError:
            self.skipTest("pymupdf not installed")

        path = generate_routine("14/08/2026", self.output_path("pos.pdf"))
        page = pymupdf.open(path)[0]
        # drawRightString(803, ...) ends the *whole* string at x=803, so
        # the date value - the last word - must terminate there.
        words = [w for w in page.get_text("words") if w[4] == "14/08/2026"]
        self.assertTrue(words, "date value missing")
        _x0, _y0, x1, y1 = words[0][:4]
        self.assertAlmostEqual(x1, 803.0, delta=2.0, msg="date is not right-aligned at 803")
        self.assertAlmostEqual(y1, 595.0 - 443.12, delta=20.0, msg="date baseline drifted")

    def test_wrong_size_template_rejected(self):
        wrong = self.output_path("wrong.pdf")
        c = rl_canvas.Canvas(wrong, pagesize=(300, 200))
        c.drawString(10, 10, "x")
        c.save()
        with self.assertRaises(ValueError):
            generate_routine("14/08/2026", self.output_path("out.pdf"), template_path=wrong)

    def test_bundled_template_passes_validation(self):
        path = generate_routine(
            "14/08/2026", self.output_path("shipped.pdf"), template_path=TEMPLATE_PDF
        )
        self.assertTrue(os.path.exists(path))


if __name__ == "__main__":
    unittest.main()
