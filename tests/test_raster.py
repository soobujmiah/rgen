"""
Tests for the shared PNG/JPG rasteriser.

PyMuPDF is an optional dependency, so image-export tests skip cleanly
when it is absent - matching the runtime behaviour of the CLI.
"""

import os
import tempfile
import unittest

from modules import raster
from modules.certificate_engine import generate_certificate
from tests.samples import CERTIFICATE

PNG_MAGIC = bytes([0x89, 0x50, 0x4E, 0x47])
JPEG_MAGIC = bytes([0xFF, 0xD8])


@unittest.skipUnless(raster.is_available(), "pymupdf not installed")
class RasterTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="rgen_test_raster_")
        self.addCleanup(self.tmp.cleanup)
        self.pdf = generate_certificate(CERTIFICATE, os.path.join(self.tmp.name, "source.pdf"))

    def test_png_export_is_a_real_png(self):
        images = raster.pdf_to_images(self.pdf, out_dir=self.tmp.name, fmt="png", dpi=150)
        self.assertEqual(len(images), 1)
        path = images[0]
        self.assertTrue(path.endswith(".png"))
        with open(path, "rb") as handle:
            self.assertEqual(handle.read(4), PNG_MAGIC)
        self.assertGreater(os.path.getsize(path) / 1024, 20, "PNG suspiciously small")

    def test_jpg_export_is_a_real_jpeg(self):
        images = raster.pdf_to_images(self.pdf, out_dir=self.tmp.name, fmt="jpg", dpi=150)
        path = images[0]
        self.assertTrue(path.endswith(".jpg"))
        with open(path, "rb") as handle:
            self.assertEqual(handle.read(2), JPEG_MAGIC)
        self.assertGreater(os.path.getsize(path) / 1024, 10, "JPEG suspiciously small")

    def test_jpeg_alias_is_accepted(self):
        images = raster.pdf_to_images(self.pdf, out_dir=self.tmp.name, fmt="jpeg", dpi=150)
        self.assertTrue(images[0].endswith(".jpg"))

    def test_unsupported_format_raises(self):
        with self.assertRaises(ValueError):
            raster.pdf_to_images(self.pdf, fmt="gif")

    def test_missing_pdf_raises(self):
        with self.assertRaises(FileNotFoundError):
            raster.pdf_to_images(os.path.join(self.tmp.name, "nope.pdf"))

    def test_export_alongside_writes_next_to_the_pdf(self):
        images = raster.export_alongside(self.pdf, fmt="png", dpi=120)
        self.assertEqual(len(images), 1)
        self.assertEqual(os.path.dirname(images[0]), os.path.dirname(self.pdf))


@unittest.skipIf(raster.is_available(), "pymupdf installed")
class RasterUnavailableTests(unittest.TestCase):
    def test_export_alongside_degrades_gracefully(self):
        self.assertEqual(raster.export_alongside("anything.pdf"), [])


if __name__ == "__main__":
    unittest.main()
