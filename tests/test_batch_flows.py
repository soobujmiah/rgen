"""
End-to-end tests for both CSV batch pipelines.

The batch scripts write into module-level OUTPUT_DIR and try to copy
every result into phone storage; both are redirected here so the tests
run hermetically in a temp directory.
"""

import csv
import io
import os
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest import mock

import batch_certificate
import batch_testimonial
from modules.testimonial_engine import CSV_COLUMNS

CERT_HEADERS = [
    "sl_no",
    "student_name",
    "father_name",
    "mother_name",
    "reg_no",
    "roll_no",
    "session",
    "institute_name",
    "course_name",
    "held_date",
    "period_text",
    "placement",
    "from_date",
    "to_date",
    "total_months",
    "date",
    "rating",
]


class _SilentBatchBase(unittest.TestCase):
    """Common plumbing: temp outputs, muted printing, export stubbed."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="rgen_test_batch_")
        self.addCleanup(self.tmp.cleanup)
        self.out = os.path.join(self.tmp.name, "out")
        os.makedirs(self.out)
        self.stdout = io.StringIO()

    def run_silently(self, func, *args, **kwargs):
        with redirect_stdout(self.stdout):
            return func(*args, **kwargs)

    def stub_exports(self, module):
        # Phone-storage copies are a no-op in tests (and the PDF, which
        # is the document of record, is already written by then).
        return mock.patch.object(module, "export_to_device_storage", return_value=None)

    def write_csv(self, name, headers, rows):
        path = os.path.join(self.tmp.name, name)
        with open(path, "w", newline="", encoding="utf-8") as handle:
            writer = csv.writer(handle)
            writer.writerow(headers)
            writer.writerows(rows)
        return path

    def list_pdfs(self):
        return sorted(name for name in os.listdir(self.out) if name.endswith(".pdf"))


class CertificateBatchTests(_SilentBatchBase):
    ROW_A = (
        "2024/001",
        "Md. Chaleh Ahammad",
        "Rejaul Karim",
        "Chaleha Begum",
        "9292",
        "23900416",
        "2021-22",
        "Rabeya Community Paramedic Institute, Savar, Dhaka, Bangladesh",
        "Community Paramedic Training Course",
        "NOVEMBER-2023",
        "03 (Three) Months.",
        "Emergency, Indoor & Outdoor",
        "03-11-2025",
        "02-02-2026",
        "03 (Three)",
        "12-08-2026",
        "Excellent",
    )
    ROW_B = (
        "2024/002",
        "Fatima Tuz Zohra",
        "Abul Kalam Azad",
        "Nasima Begum",
        "8841",
        "23900550",
        "2021-22",
        "Dhaka Community Paramedic Institute, Mirpur, Dhaka",
        "Community Paramedic Training Course",
        "NOVEMBER-2023",
        "03 (Three) Months.",
        "Emergency, Indoor & Outdoor",
        "03-11-2025",
        "02-02-2026",
        "03 (Three)",
        "12-08-2026",
        "Very Good",
    )

    def test_generates_one_pdf_per_row(self):
        csv_path = self.write_csv("students.csv", CERT_HEADERS, [self.ROW_A, self.ROW_B])
        with (
            mock.patch.object(batch_certificate, "OUTPUT_DIR", self.out),
            self.stub_exports(batch_certificate),
        ):
            self.run_silently(batch_certificate.run_batch_mode, csv_path=csv_path)

        pdfs = self.list_pdfs()
        self.assertEqual(len(pdfs), 2)
        self.assertTrue(pdfs[0].startswith("001_"), pdfs)
        self.assertTrue(pdfs[1].startswith("002_"), pdfs)
        # No stray overlay temp files may remain.
        leftovers = [n for n in os.listdir(self.out) if "tmp.overlay" in n]
        self.assertEqual(leftovers, [])

    def test_reports_failures_without_aborting_the_batch(self):
        # One corrupt row (missing student name) must fail alone, not
        # kill the rest of the batch.
        bad_row = [""] * len(CERT_HEADERS)
        csv_path = self.write_csv("mixed.csv", CERT_HEADERS, [self.ROW_A, bad_row])
        with (
            mock.patch.object(batch_certificate, "OUTPUT_DIR", self.out),
            self.stub_exports(batch_certificate),
        ):
            self.run_silently(batch_certificate.run_batch_mode, csv_path=csv_path)
        self.assertEqual(len(self.list_pdfs()), 1)

    def test_missing_csv_is_reported_not_crashed(self):
        with self.stub_exports(batch_certificate):
            self.run_silently(
                batch_certificate.run_batch_mode,
                csv_path=os.path.join(self.tmp.name, "nope.csv"),
            )
        self.assertIn("CSV file not found", self.stdout.getvalue())


class TestimonialBatchTests(_SilentBatchBase):
    ROW_A = (
        "Aeysha Akter",
        "A Salam Mollah",
        "Horinkhana",
        "Bagerhat Sadar-9300",
        "Bagerhat Sadar",
        "Bagerhat",
        "OCTOBER-2025",
        "02/04/2026",
        "13192",
        "25901765",
        "2023-2024",
        "RCPI/BNC/PROSA-77/2014/663",
        "Two (02) years",
    )
    ROW_B = (
        "Md. Rakibul Hasan",
        "Abdul Karim",
        "Kolatia",
        "Savar-1340",
        "Savar",
        "Dhaka",
        "OCTOBER-2025",
        "02/04/2026",
        "13193",
        "25901766",
        "2023-2024",
        "RCPI/BNC/PROSA-77/2014/664",
        "Two (02) years",
    )

    def test_generates_one_pdf_per_row_with_auto_sl_numbering(self):
        csv_path = self.write_csv("students.csv", CSV_COLUMNS, [self.ROW_A, self.ROW_B])
        with (
            mock.patch.object(batch_testimonial, "OUTPUT_DIR", self.out),
            self.stub_exports(batch_testimonial),
        ):
            self.run_silently(batch_testimonial.run_batch_mode, csv_path=csv_path)

        pdfs = self.list_pdfs()
        self.assertEqual(len(pdfs), 2)
        self.assertTrue(pdfs[0].startswith("001_"), pdfs)

        import pypdf

        text = pypdf.PdfReader(os.path.join(self.out, pdfs[0])).pages[0].extract_text()
        self.assertIn("SL- 0001", text)  # blank SL column auto-numbers

    def test_minimal_csv_with_name_only_still_renders(self):
        csv_path = self.write_csv("min.csv", CSV_COLUMNS, [["Only Name"] + [""] * 13])
        with (
            mock.patch.object(batch_testimonial, "OUTPUT_DIR", self.out),
            self.stub_exports(batch_testimonial),
        ):
            self.run_silently(batch_testimonial.run_batch_mode, csv_path=csv_path)
        self.assertEqual(len(self.list_pdfs()), 1)

    def test_unrecognised_columns_are_reported(self):
        headers = [*CSV_COLUMNS, "phone_number"]
        row = [*self.ROW_A, "01700000000"]
        csv_path = self.write_csv("extra.csv", headers, [row])
        with (
            mock.patch.object(batch_testimonial, "OUTPUT_DIR", self.out),
            self.stub_exports(batch_testimonial),
        ):
            self.run_silently(batch_testimonial.run_batch_mode, csv_path=csv_path)
        self.assertIn("phone_number", self.stdout.getvalue())
        self.assertEqual(len(self.list_pdfs()), 1)


if __name__ == "__main__":
    unittest.main()
