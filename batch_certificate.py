#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Batch Certificate Generator from CSV (Pure English)
Generates bulk certificates and auto-exports to phone storage.
"""

import os
import csv
import sys
from modules.certificate_engine import (
    generate_certificate,
    export_to_device_storage,
    BASE_DIR
)

SAMPLE_CSV_PATH = os.path.join(BASE_DIR, "bulk_students_example.csv")
EMPTY_CSV_PATH = os.path.join(BASE_DIR, "empty_template.csv")

def create_sample_csv():
    """Creates sample CSV files."""
    headers = [
        "sl_no", "student_name", "father_name", "mother_name",
        "reg_no", "roll_no", "session", "institute_name",
        "course_name", "held_date", "period_text", "placement",
        "from_date", "to_date", "total_months", "date", "rating"
    ]
    
    rows = [
        [
            "2024/001", "Md. Chaleh Ahammad", "Rejaul Karim", "Chaleha Begum",
            "9292", "23900416", "2021-22",
            "Rabeya Community Paramedic Institute, Savar, Dhaka, Bangladesh",
            "Community Paramedic Training Course", "NOVEMBER-2023",
            "03 (Three) Months.", "Emergency, Indoor & Outdoor",
            "03-11-2025", "02-02-2026", "03 (Three)", "12-08-2026", "Excellent"
        ],
        [
            "2024/002", "Fatima Tuz Zohra", "Abul Kalam Azad", "Nasima Begum",
            "8841", "23900550", "2021-22",
            "Dhaka Community Paramedic Institute, Mirpur, Dhaka",
            "Community Paramedic Training Course", "NOVEMBER-2023",
            "03 (Three) Months.", "Emergency, Indoor & Outdoor",
            "03-11-2025", "02-02-2026", "03 (Three)", "12-08-2026", "Very Good"
        ],
        [
            "2024/003", "Tanvir Hasan", "Mohammad Ali", "Ruma Akhter",
            "9315", "23900612", "2021-22",
            "Rabeya Community Paramedic Institute, Savar, Dhaka, Bangladesh",
            "Community Paramedic Training Course", "NOVEMBER-2023",
            "03 (Three) Months.", "Emergency, Indoor & Outdoor",
            "03-11-2025", "02-02-2026", "03 (Three)", "12-08-2026", "Good"
        ]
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

def run_batch_mode(csv_path=None):
    """Generates certificates for all rows in the given CSV file."""
    if not csv_path:
        default_csv = os.path.join(BASE_DIR, "bulk_students_example.csv")
        if not os.path.exists(default_csv):
            create_sample_csv()
                
        user_path = input(f"\nEnter path to CSV file [{default_csv}]: ").strip()
        csv_path = user_path if user_path else default_csv
        
    if not os.path.exists(csv_path):
        print(f"\n[X] Error: CSV file not found at: {csv_path}")
        return
        
    output_dir = os.path.join(BASE_DIR, "output", "certificates")
    os.makedirs(output_dir, exist_ok=True)
    
    print(f"\n[*] Reading CSV file: {csv_path}")
    with open(csv_path, "r", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        rows = list(reader)
        
    total = len(rows)
    if total == 0:
        print("[!] Warning: No data found in the CSV file.")
        return
        
    print(f"[*] Found {total} student records. Starting batch rendering...\n")
    
    success_count = 0
    fail_count = 0
    exported_count = 0
    last_exported_dir = None
    
    for idx, row in enumerate(rows, start=1):
        name = row.get("student_name", f"Student_{idx}").strip()
        clean_name = "".join(c for c in name if c.isalnum() or c in (' ', '_', '-')).strip().replace(' ', '_')
        roll = row.get("roll_no", "").strip()
        filename = f"{idx:03d}_{clean_name}_{roll}_Certificate.pdf" if roll else f"{idx:03d}_{clean_name}_Certificate.pdf"
        output_file = os.path.join(output_dir, filename)
        
        try:
            generate_certificate(row, output_file)
            exported = export_to_device_storage(output_file, subfolder="certificates", custom_filename=filename)
            if exported:
                exported_count += 1
                last_exported_dir = os.path.dirname(exported)
            print(f"  [{idx}/{total}] [✓] Success: {name} -> {filename}")
            success_count += 1
        except Exception as e:
            print(f"  [{idx}/{total}] [X] Failed ({name}): {e}")
            fail_count += 1
            
    print(f"\n══════════════════════════════════════════════════")
    print(f" Total Processed: {success_count}/{total} Successful | {fail_count} Failed")
    print(f" Local Output   : {output_dir}")
    if last_exported_dir:
        print(f" Phone Storage  : {last_exported_dir}")
        print(f" (View in File Manager -> Documents -> shc -> certificates)")
    elif os.path.exists("/data/data/com.termux"):
        print(f" Tip: Run 'termux-setup-storage' to auto-save to /sdcard/Documents/shc")
    print(f"══════════════════════════════════════════════════\n")

if __name__ == "__main__":
    if len(sys.argv) > 1:
        arg = sys.argv[1].strip()
        if arg in ["--sample", "-s", "sample", "create-sample"]:
            create_sample_csv()
        else:
            run_batch_mode(arg)
    else:
        run_batch_mode()
