#!/usr/bin/env python3
"""
Batch Certificate Generator from CSV (Pure English)
Generates bulk certificates and auto-exports to phone storage.
"""

import csv
import os
import sys

from modules import raster
from modules.certificate_engine import BASE_DIR, export_to_device_storage, generate_certificate

SAMPLE_CSV_PATH = os.path.join(BASE_DIR, "bulk_students_example.csv")
EMPTY_CSV_PATH = os.path.join(BASE_DIR, "empty_template.csv")
OUTPUT_DIR = os.path.join(BASE_DIR, "output", "certificates")

# A row missing any of these would render a blank certificate, so it is
# reported as a failure instead of generating a useless document.
REQUIRED_FIELDS = ("student_name", "father_name", "mother_name", "reg_no", "roll_no")


def create_sample_csv():
    """Creates sample CSV files."""
    headers = [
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

    rows = [
        [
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
        ],
        [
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
        ],
        [
            "2024/003",
            "Tanvir Hasan",
            "Mohammad Ali",
            "Ruma Akhter",
            "9315",
            "23900612",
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
            "Good",
        ],
    ]

    with open(SAMPLE_CSV_PATH, "w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(headers)
        writer.writerows(rows)

    with open(EMPTY_CSV_PATH, "w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(headers)

    print(f"\n[✓] Sample CSV created: {SAMPLE_CSV_PATH}")
    print(f"[✓] Blank CSV template created: {EMPTY_CSV_PATH}")


def run_batch_mode(csv_path=None, image_format=None, dpi=None):
    """
    Generates certificates for all rows in the given CSV file.

    Set `image_format` to "png" or "jpg" to additionally rasterise every
    generated PDF at `dpi` (default raster.DEFAULT_DPI).
    """
    if not csv_path:
        default_csv = os.path.join(BASE_DIR, "bulk_students_example.csv")
        if not os.path.exists(default_csv):
            create_sample_csv()

        user_path = input(f"\nEnter path to CSV file [{default_csv}]: ").strip()
        csv_path = user_path if user_path else default_csv

    if not os.path.exists(csv_path):
        print(f"\n[X] Error: CSV file not found at: {csv_path}")
        return

    output_dir = OUTPUT_DIR
    os.makedirs(output_dir, exist_ok=True)

    print(f"\n[*] Reading CSV file: {csv_path}")
    with open(csv_path, encoding="utf-8") as f:
        reader = csv.DictReader(f)
        rows = list(reader)

    total = len(rows)
    if total == 0:
        print("[!] Warning: No data found in the CSV file.")
        return

    if image_format and not raster.is_available():
        print(f"[!] {raster.unavailable_message()}")
        print("[!] Continuing with PDF output only.\n")
        image_format = None

    dpi = dpi or raster.DEFAULT_DPI
    if image_format:
        print(f"[*] Image export enabled: {image_format.upper()} @ {dpi} DPI")

    print(f"[*] Found {total} student records. Starting batch rendering...\n")

    success_count = 0
    fail_count = 0
    exported_count = 0
    image_count = 0
    last_exported_dir = None

    for idx, row in enumerate(rows, start=1):
        name = row.get("student_name", f"Student_{idx}").strip()
        missing = [field for field in REQUIRED_FIELDS if not (row.get(field) or "").strip()]
        if missing:
            print(
                f"  [{idx}/{total}] [X] Skipped ({name or 'unknown'}) - "
                f"missing required field(s): {', '.join(missing)}"
            )
            fail_count += 1
            continue
        clean_name = (
            "".join(c for c in name if c.isalnum() or c in (" ", "_", "-"))
            .strip()
            .replace(" ", "_")
        )
        roll = row.get("roll_no", "").strip()
        filename = (
            f"{idx:03d}_{clean_name}_{roll}_Certificate.pdf"
            if roll
            else f"{idx:03d}_{clean_name}_Certificate.pdf"
        )
        output_file = os.path.join(output_dir, filename)

        try:
            generate_certificate(row, output_file)
            exported = export_to_device_storage(
                output_file, subfolder="certificates", custom_filename=filename
            )
            if exported:
                exported_count += 1
                last_exported_dir = os.path.dirname(exported)

            note = ""
            if image_format:
                # Never let a raster failure fail the row; the PDF is
                # already safely written and is the document of record.
                try:
                    images = raster.pdf_to_images(output_file, fmt=image_format, dpi=dpi)
                    for image in images:
                        export_to_device_storage(
                            image,
                            subfolder="certificates",
                            custom_filename=os.path.basename(image),
                        )
                    image_count += len(images)
                    note = f" (+{image_format})"
                except Exception as img_exc:
                    note = f" (image failed: {img_exc})"

            print(f"  [{idx}/{total}] [✓] Success: {name} -> {filename}{note}")
            success_count += 1
        except Exception as e:
            print(f"  [{idx}/{total}] [X] Failed ({name}): {e}")
            fail_count += 1

    print("\n══════════════════════════════════════════════════")
    print(f" Total Processed: {success_count}/{total} Successful | {fail_count} Failed")
    if image_format:
        print(f" Images Written : {image_count} x {image_format.upper()} @ {dpi} DPI")
    print(f" Local Output   : {output_dir}")
    if last_exported_dir:
        print(f" Phone Storage  : {last_exported_dir}")
        print(" (View in File Manager -> Documents -> rgen -> certificates)")
    elif os.path.exists("/data/data/com.termux"):
        print(" Tip: Run 'termux-setup-storage' to auto-save to /sdcard/Documents/rgen")
    print("══════════════════════════════════════════════════\n")


def _parse_args(argv):
    """
    Tiny hand-rolled parser so the script keeps working exactly as before
    when called with just a CSV path.

    Usage:
        batch_certificate.py [CSV] [--png|--jpg] [--dpi N]
        batch_certificate.py --sample
    """
    csv_path = None
    image_format = None
    dpi = None

    index = 0
    while index < len(argv):
        arg = argv[index].strip()
        low = arg.lower()

        if low in ("--png", "--jpg", "--jpeg"):
            image_format = "jpg" if low in ("--jpg", "--jpeg") else "png"
        elif low in ("--images", "--image"):
            image_format = "png"
        elif low == "--dpi":
            index += 1
            if index < len(argv):
                try:
                    dpi = max(72, min(600, int(argv[index])))
                except ValueError:
                    print(f"[!] Ignoring invalid --dpi value: {argv[index]}")
        elif low.startswith("--dpi="):
            try:
                dpi = max(72, min(600, int(low.split("=", 1)[1])))
            except ValueError:
                print(f"[!] Ignoring invalid {arg}")
        elif not low.startswith("-"):
            csv_path = arg

        index += 1

    return csv_path, image_format, dpi


if __name__ == "__main__":
    args = [a.strip() for a in sys.argv[1:]]

    if args and args[0].lower() in ("--sample", "-s", "sample", "create-sample"):
        create_sample_csv()
    else:
        path, fmt, resolution = _parse_args(args)
        run_batch_mode(path, image_format=fmt, dpi=resolution)
