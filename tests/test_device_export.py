"""
Tests for device-storage auto-export across all three engines:
writable root, RGEN_EXPORT_ROOT override, and graceful None.
"""

import os
import tempfile
import unittest
from unittest import mock

from modules import certificate_engine, routine_engine, testimonial_engine


def _make_dummy_pdf(path):
    # A byte-valid PDF is enough - export only copies the file.
    with open(path, "wb") as handle:
        handle.write(b"%PDF-1.4\n1 0 obj<</Type/Catalog>>endobj\n%%EOF")


class DeviceExportTests(unittest.TestCase):
    ENGINES = (
        ("certificates", certificate_engine),
        ("routines", routine_engine),
        ("testimonials", testimonial_engine),
    )

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="rgen_test_export_")
        self.addCleanup(self.tmp.cleanup)
        self.source = os.path.join(self.tmp.name, "source.pdf")
        _make_dummy_pdf(self.source)

    def test_exports_to_first_writable_root(self):
        for subfolder, engine in self.ENGINES:
            root = os.path.join(self.tmp.name, "sdcard")
            with mock.patch.object(engine, "DEVICE_EXPORT_ROOTS", [root]):
                dest = engine.export_to_device_storage(
                    self.source, subfolder=subfolder, custom_filename="out.pdf"
                )
            expected = os.path.join(root, subfolder, "out.pdf")
            self.assertEqual(dest, expected)
            self.assertTrue(os.path.exists(expected), f"{engine.__name__} did not export")

    def test_env_root_is_tried_first(self):
        for subfolder, engine in self.ENGINES:
            env_root = os.path.join(self.tmp.name, "env-export")
            with (
                mock.patch.object(engine, "DEVICE_EXPORT_ROOTS", []),
                mock.patch.dict(os.environ, {"RGEN_EXPORT_ROOT": env_root}),
            ):
                dest = engine.export_to_device_storage(self.source, subfolder=subfolder)
            self.assertTrue(dest.startswith(env_root), f"{engine.__name__} ignored env root")
            self.assertTrue(os.path.exists(dest))

    def test_returns_none_when_nothing_is_writable(self):
        for _subfolder, engine in self.ENGINES:
            with (
                mock.patch.object(
                    engine,
                    "DEVICE_EXPORT_ROOTS",
                    ["/nonexistent-root-xyz"],
                ),
                mock.patch.dict(os.environ, {}, clear=True),
            ):
                self.assertIsNone(engine.export_to_device_storage(self.source))

    def test_uses_pdf_basename_without_custom_filename(self):
        with mock.patch.object(certificate_engine, "DEVICE_EXPORT_ROOTS", [self.tmp.name]):
            dest = certificate_engine.export_to_device_storage(self.source)
        self.assertEqual(os.path.basename(dest), "source.pdf")


if __name__ == "__main__":
    unittest.main()
