"""
Tests for the Internship Completion Certificate engine.

Covers: valid output, template guards (missing / corrupt / wrong
page size), optional fields, rating rendering, and overlay hygiene.
"""

import os
import tempfile
import unittest

import pypdf
from reportlab.pdfgen import canvas as rl_canvas

from modules.certificate_engine import (
    PAGE_HEIGHT,
    PAGE_WIDTH,
    TEMPLATE_PDF,
    generate_certificate,
)
from tests.samples import CERTIFICATE


class CertificateEngineTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="rgen_test_cert_")
        self.addCleanup(self.tmp.cleanup)

    def output_path(self, name):
        return os.path.join(self.tmp.name, name)

    def extract_text(self, path):
        reader = pypdf.PdfReader(path)
        return reader.pages[0].extract_text()

    # ------------------------------------------------------------ happy paths

    def test_generates_valid_pdf(self):
        out = self.output_path("cert.pdf")
        path = generate_certificate(CERTIFICATE, out)

        self.assertTrue(os.path.exists(path))
        self.assertGreater(os.path.getsize(path), 50_000)

        reader = pypdf.PdfReader(path)
        self.assertEqual(len(reader.pages), 1)
        self.assertAlmostEqual(reader.pages[0].mediabox.width, PAGE_WIDTH, delta=0.5)
        self.assertAlmostEqual(reader.pages[0].mediabox.height, PAGE_HEIGHT, delta=0.5)

        text = self.extract_text(path)
        for expected in (
            "SL NO: 2024/001",
            "Date: 12-08-2026",
            "Md. Chaleh Ahammad",
            "Rejaul Karim",
            "Chaleha Begum",
            "9292",
            "23900416",
            "Emergency, Indoor & Outdoor",
            "03-11-2025",
            "02-02-2026",
            "03 (Three)",
        ):
            self.assertIn(expected, text, f"missing {expected!r} in output")

    def test_returns_absolute_path(self):
        path = generate_certificate(CERTIFICATE, self.output_path("abs.pdf"))
        self.assertTrue(os.path.isabs(path))

    def test_blank_optional_fields_render_placeholders(self):
        data = dict(CERTIFICATE)
        data["sl_no"] = ""
        data["date"] = ""
        data["rating"] = ""
        path = generate_certificate(data, self.output_path("blank.pdf"))
        text = self.extract_text(path)
        self.assertIn("SL NO:", text)
        self.assertIn("Date:--------------------", text)

    def test_all_rating_values_render_without_error(self):
        for rating in ("Good", "Very Good", "Excellent", ""):
            data = dict(CERTIFICATE)
            data["rating"] = rating
            path = generate_certificate(data, self.output_path(f"rating_{rating or 'none'}.pdf"))
            self.assertTrue(os.path.exists(path))

    def test_leaves_no_temporary_overlay_behind(self):
        out = self.output_path("clean.pdf")
        generate_certificate(CERTIFICATE, out)
        self.assertFalse(os.path.exists(out + ".tmp.overlay.pdf"))

    def test_creates_missing_output_directories(self):
        out = os.path.join(self.tmp.name, "deep", "nested", "cert.pdf")
        generate_certificate(CERTIFICATE, out)
        self.assertTrue(os.path.exists(out))

    # ------------------------------------------------------- template guards

    def test_missing_template_raises(self):
        with self.assertRaises(FileNotFoundError):
            generate_certificate(
                CERTIFICATE,
                self.output_path("missing.pdf"),
                template_path=self.output_path("no_such_template.pdf"),
            )

    def test_corrupt_template_raises(self):
        bad = self.output_path("corrupt.pdf")
        with open(bad, "wb") as handle:
            handle.write(b"this is not a pdf at all")
        with self.assertRaises(ValueError):
            generate_certificate(CERTIFICATE, self.output_path("out.pdf"), template_path=bad)

    def test_wrong_page_size_template_raises(self):
        wrong = self.output_path("wrong_size.pdf")
        c = rl_canvas.Canvas(wrong, pagesize=(300, 200))
        c.drawString(10, 10, "x")
        c.save()
        with self.assertRaises(ValueError) as ctx:
            generate_certificate(CERTIFICATE, self.output_path("out.pdf"), template_path=wrong)
        self.assertIn("300.00x200.00", str(ctx.exception))

    def test_multi_page_template_rejected(self):
        multi = self.output_path("multi.pdf")
        c = rl_canvas.Canvas(multi, pagesize=(PAGE_WIDTH, PAGE_HEIGHT))
        c.drawString(10, 10, "page one")
        c.showPage()
        c.drawString(10, 10, "page two")
        c.save()
        with self.assertRaises(ValueError):
            generate_certificate(CERTIFICATE, self.output_path("out.pdf"), template_path=multi)

    def test_bundled_template_passes_validation(self):
        # The shipped asset must remain exactly 842x595 pt, single page.
        path = generate_certificate(
            CERTIFICATE, self.output_path("shipped.pdf"), template_path=TEMPLATE_PDF
        )
        self.assertTrue(os.path.exists(path))


if __name__ == "__main__":
    unittest.main()
