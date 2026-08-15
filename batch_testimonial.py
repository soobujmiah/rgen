#!/usr/bin/env python3
"""
====================================================================
 RGEN - Bulk Testimonial Generator (CSV Batch Mode)
====================================================================
Generates hundreds of RCPI Testimonials from a single spreadsheet in
seconds, and auto-exports each one to Android shared storage when the
tool is running under Termux.

CSV columns (header row is required, order does not matter):

    name, sd_of, vill, po, ps, dist, held_on, issue_date,
    registration_no, roll, session, ref_no, course_duration

Any column you omit falls back to the engine default, so a minimal
CSV containing just `name` will still produce a valid document.

Usage:
    python3 batch_testimonial.py                     # interactive
    python3 batch_testimonial.py students.csv        # explicit file
    python3 batch_testimonial.py --sample            # write templates
====================================================================
"""

import csv
import os
import sys

from modules import raster
from modules.testimonial_engine import (
    BASE_DIR,
    CSV_COLUMNS,
    DEFAULTS,
    export_to_device_storage,
    generate_testimonial,
    safe_filename,
)

SAMPLE_CSV_PATH = os.path.join(BASE_DIR, "bulk_testimonials_example.csv")
EMPTY_CSV_PATH = os.path.join(BASE_DIR, "empty_testimonial_template.csv")
OUTPUT_DIR = os.path.join(BASE_DIR, "output", "testimonials")


def create_sample_csv():
    """Write a populated example CSV and a blank header-only template."""
    rows = [
        [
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
        ],
        [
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
        ],
        [
            "Farzana Yasmin",
            "Nurul Islam",
            "Ashulia",
            "Ashulia-1341",
            "Ashulia",
            "Dhaka",
            "OCTOBER-2025",
            "02/04/2026",
            "13194",
            "25901767",
            "2023-2024",
            "RCPI/BNC/PROSA-77/2014/665",
            "Two (02) years",
        ],
    ]

    with open(SAMPLE_CSV_PATH, "w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(CSV_COLUMNS)
        writer.writerows(rows)

    with open(EMPTY_CSV_PATH, "w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(CSV_COLUMNS)

    print(f"\n[OK] Sample CSV created      : {SAMPLE_CSV_PATH}")
    print(f"[OK] Blank CSV template made : {EMPTY_CSV_PATH}")


def run_batch_mode(csv_path=None, image_format=None, dpi=None):
    """
    Generate a testimonial for every row of the supplied CSV.

    Parameters
    ----------
    csv_path : str, optional
        Source CSV. Prompted for when omitted.
    image_format : {"png", "jpg"}, optional
        When set, each PDF is additionally rasterised to this format.
    dpi : int, optional
        Raster resolution; defaults to raster.DEFAULT_DPI.
    """
    if not csv_path:
        if not os.path.exists(SAMPLE_CSV_PATH):
            create_sample_csv()
        user_path = input(f"\nEnter path to CSV file [{SAMPLE_CSV_PATH}]: ").strip()
        csv_path = user_path if user_path else SAMPLE_CSV_PATH

    if not os.path.exists(csv_path):
        print(f"\n[X] Error: CSV file not found at: {csv_path}")
        return

    os.makedirs(OUTPUT_DIR, exist_ok=True)

    print(f"\n[*] Reading CSV file: {csv_path}")
    with open(csv_path, encoding="utf-8-sig") as f:
        reader = csv.DictReader(f)
        rows = list(reader)

    total = len(rows)
    if total == 0:
        print("[!] Warning: No data rows found in the CSV file.")
        return

    unknown = set()
    for row in rows:
        for key in row:
            if key and key.strip() not in DEFAULTS:
                unknown.add(key.strip())
    if unknown:
        print(f"[!] Ignoring unrecognised column(s): {', '.join(sorted(unknown))}")

    if image_format and not raster.is_available():
        print(f"[!] {raster.unavailable_message()}")
        print("[!] Continuing with PDF output only.\n")
        image_format = None

    dpi = dpi or raster.DEFAULT_DPI
    if image_format:
        print(f"[*] Image export enabled: {image_format.upper()} @ {dpi} DPI")

    print(f"[*] Found {total} student record(s). Starting batch rendering...\n")

    success_count = 0
    fail_count = 0
    image_count = 0
    last_exported_dir = None

    for idx, row in enumerate(rows, start=1):
        clean = {
            k.strip(): (v or "").strip() for k, v in row.items() if k and k.strip() in DEFAULTS
        }
        name = clean.get("name") or f"Student_{idx}"
        roll = clean.get("roll", "")

        # Without a name the document renders with a blank name line -
        # report the row instead of generating a useless testimonial.
        # (Every other field has a sensible engine default.)
        if not clean.get("name"):
            print(f"  [{idx}/{total}] [X]  Skipped (row {idx}) - missing required field: name")
            fail_count += 1
            continue

        # Auto-number the SL field when the CSV leaves it blank, so a
        # batch comes out as SL- 0001, SL- 0002, ... An explicit value in
        # the spreadsheet always wins.
        if not clean.get("sl_no"):
            clean["sl_no"] = f"SL- {idx:04d}"

        base = safe_filename(name)
        filename = f"{idx:03d}_{base[:-4]}_{roll}.pdf" if roll else f"{idx:03d}_{base}"
        output_file = os.path.join(OUTPUT_DIR, filename)

        try:
            generate_testimonial(clean, output_file)
            exported = export_to_device_storage(
                output_file, subfolder="testimonials", custom_filename=filename
            )
            if exported:
                last_exported_dir = os.path.dirname(exported)

            note = ""
            if image_format:
                # A raster failure must never fail the row - the PDF,
                # which is the document of record, is already written.
                try:
                    images = raster.pdf_to_images(output_file, fmt=image_format, dpi=dpi)
                    for image in images:
                        export_to_device_storage(
                            image,
                            subfolder="testimonials",
                            custom_filename=os.path.basename(image),
                        )
                    image_count += len(images)
                    note = f" (+{image_format})"
                except Exception as img_exc:
                    note = f" (image failed: {img_exc})"

            print(f"  [{idx}/{total}] [OK] {name} -> {filename}{note}")
            success_count += 1
        except Exception as exc:
            print(f"  [{idx}/{total}] [X]  Failed ({name}): {exc}")
            fail_count += 1

    print("\n" + "=" * 58)
    print(f" Total Processed : {success_count}/{total} Successful | {fail_count} Failed")
    if image_format:
        print(f" Images Written  : {image_count} x {image_format.upper()} @ {dpi} DPI")
    print(f" Local Output    : {OUTPUT_DIR}")
    if last_exported_dir:
        print(f" Phone Storage   : {last_exported_dir}")
        print(" (File Manager -> Documents -> rgen -> testimonials)")
    elif os.path.exists("/data/data/com.termux"):
        print(" Tip: run 'termux-setup-storage' to auto-save into /sdcard/Documents/rgen")
    print("=" * 58 + "\n")


def _parse_args(argv):
    """
    Tiny hand-rolled parser so the script keeps working exactly as
    before when called with just a CSV path.

    Usage:
        batch_testimonial.py [CSV] [--png|--jpg] [--dpi N]
        batch_testimonial.py --sample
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
