"""
Tests for the shared composition helpers (modules/pdf_compose.py):
template validation and the pypdf-7-proof overlay merge.
"""

import os
import tempfile
import unittest

import pypdf
from reportlab.pdfgen import canvas as rl_canvas

from modules import pdf_compose
from modules.certificate_engine import TEMPLATE_PDF


class ValidateTemplateTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="rgen_test_compose_")
        self.addCleanup(self.tmp.cleanup)

    def make_pdf(self, name, size=(842, 595), pages=1):
        path = os.path.join(self.tmp.name, name)
        c = rl_canvas.Canvas(path, pagesize=size)
        for index in range(pages):
            c.drawString(10, 10, f"page {index + 1}")
            if index < pages - 1:
                c.showPage()
        c.save()
        return path

    def test_bundled_templates_all_validate(self):
        for asset in (
            "certificate_template.pdf",
            "routine_template.pdf",
            "testimonial_template.pdf",
        ):
            path = os.path.join(os.path.dirname(TEMPLATE_PDF), asset)
            reader = pypdf.PdfReader(path)
            size = (float(reader.pages[0].mediabox.width), float(reader.pages[0].mediabox.height))
            pdf_compose.validate_template(path, expected_size=size)  # must not raise

    def test_missing_template_raises_file_not_found(self):
        with self.assertRaises(FileNotFoundError):
            pdf_compose.validate_template(
                os.path.join(self.tmp.name, "none.pdf"), expected_size=(842, 595)
            )

    def test_corrupt_template_raises_value_error(self):
        bad = os.path.join(self.tmp.name, "corrupt.pdf")
        with open(bad, "wb") as handle:
            handle.write(b"garbage")
        with self.assertRaises(ValueError):
            pdf_compose.validate_template(bad, expected_size=(842, 595))

    def test_wrong_size_raises_value_error(self):
        wrong = self.make_pdf("wrong.pdf", size=(300, 200))
        with self.assertRaises(ValueError) as ctx:
            pdf_compose.validate_template(wrong, expected_size=(842, 595))
        self.assertIn("300.00x200.00", str(ctx.exception))

    def test_multi_page_raises_value_error(self):
        multi = self.make_pdf("multi.pdf", pages=2)
        with self.assertRaises(ValueError):
            pdf_compose.validate_template(multi, expected_size=(842, 595), max_pages=1)


class MergeOverlayTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="rgen_test_merge_")
        self.addCleanup(self.tmp.cleanup)

    def test_merge_preserves_template_and_adds_overlay_text(self):
        overlay = os.path.join(self.tmp.name, "overlay.pdf")
        c = rl_canvas.Canvas(overlay, pagesize=(842, 595))
        c.drawString(100, 100, "OVERLAY-MARKER-42")
        c.save()

        out = os.path.join(self.tmp.name, "merged.pdf")
        result = pdf_compose.merge_overlay_onto(TEMPLATE_PDF, overlay, out)

        self.assertEqual(result, os.path.abspath(out))
        reader = pypdf.PdfReader(out)
        self.assertEqual(len(reader.pages), 1)
        self.assertAlmostEqual(reader.pages[0].mediabox.width, 842.0, delta=0.5)
        self.assertIn("OVERLAY-MARKER-42", reader.pages[0].extract_text())

    def test_merge_does_not_emit_pypdf_deprecation_warnings(self):
        import warnings

        overlay = os.path.join(self.tmp.name, "overlay.pdf")
        c = rl_canvas.Canvas(overlay, pagesize=(842, 595))
        c.drawString(100, 100, "x")
        c.save()

        with warnings.catch_warnings():
            warnings.simplefilter("error")  # any warning fails the test
            pdf_compose.merge_overlay_onto(
                TEMPLATE_PDF, overlay, os.path.join(self.tmp.name, "merged.pdf")
            )


if __name__ == "__main__":
    unittest.main()
