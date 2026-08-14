"""
Tests for the hand-rolled CLI parsers of the two batch scripts.
"""

import io
import unittest
from contextlib import redirect_stdout

import batch_certificate
import batch_testimonial


def _parse(script, argv):
    """Parse args quietly - invalid values print warnings by design."""
    with redirect_stdout(io.StringIO()):
        return script._parse_args(argv)


class CertificateArgsTests(unittest.TestCase):
    def test_plain_csv_path(self):
        self.assertEqual(
            _parse(batch_certificate, ["students.csv"]),
            ("students.csv", None, None),
        )

    def test_image_flags(self):
        self.assertEqual(
            _parse(batch_certificate, ["students.csv", "--png"]),
            ("students.csv", "png", None),
        )
        self.assertEqual(
            _parse(batch_certificate, ["students.csv", "--jpg"]),
            ("students.csv", "jpg", None),
        )
        self.assertEqual(
            _parse(batch_certificate, ["students.csv", "--jpeg"]),
            ("students.csv", "jpg", None),
        )

    def test_dpi_forms(self):
        self.assertEqual(
            _parse(batch_certificate, ["students.csv", "--dpi", "300"]),
            ("students.csv", None, 300),
        )
        self.assertEqual(
            _parse(batch_certificate, ["students.csv", "--dpi=150"]),
            ("students.csv", None, 150),
        )

    def test_invalid_dpi_is_ignored(self):
        self.assertEqual(
            _parse(batch_certificate, ["students.csv", "--dpi", "abc"]),
            ("students.csv", None, None),
        )
        self.assertEqual(
            _parse(batch_certificate, ["students.csv", "--dpi=xyz"]),
            ("students.csv", None, None),
        )

    def test_dpi_is_clamped_to_72_600(self):
        self.assertEqual(_parse(batch_certificate, ["x.csv", "--dpi", "10"])[2], 72)
        self.assertEqual(_parse(batch_certificate, ["x.csv", "--dpi", "9999"])[2], 600)

    def test_unknown_flags_are_ignored(self):
        self.assertEqual(
            _parse(batch_certificate, ["x.csv", "--banana"]),
            ("x.csv", None, None),
        )

    def test_no_arguments(self):
        self.assertEqual(_parse(batch_certificate, []), (None, None, None))


class TestimonialArgsTests(unittest.TestCase):
    def test_plain_csv_path(self):
        self.assertEqual(
            _parse(batch_testimonial, ["students.csv"]),
            ("students.csv", None, None),
        )

    def test_image_flags(self):
        self.assertEqual(
            _parse(batch_testimonial, ["students.csv", "--png"]),
            ("students.csv", "png", None),
        )
        self.assertEqual(
            _parse(batch_testimonial, ["students.csv", "--jpg", "--dpi", "200"]),
            ("students.csv", "jpg", 200),
        )

    def test_invalid_dpi_is_ignored(self):
        self.assertEqual(
            _parse(batch_testimonial, ["students.csv", "--dpi=oops"]),
            ("students.csv", None, None),
        )


if __name__ == "__main__":
    unittest.main()
