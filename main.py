#!/usr/bin/env python3
"""
====================================================================
 RGEN - Unified Document Generator Studio (CLI)
 All-in-One Generator for:
  1. Internship Completion Certificate (Single & Bulk CSV)
  2. Rabeya Education Family Class Routine (Custom Date)
 Compatible with Linux & Android Termux (Pure English Interface)
====================================================================
"""

import datetime
import os
import sys

from modules import raster
from modules.certificate_engine import BASE_DIR, generate_certificate
from modules.certificate_engine import export_to_device_storage as export_certificate
from modules.routine_engine import export_to_device_storage as export_routine
from modules.routine_engine import generate_routine
from modules.testimonial_engine import FIELD_ORDER as TESTIMONIAL_FIELDS
from modules.testimonial_engine import export_to_device_storage as export_testimonial
from modules.testimonial_engine import generate_testimonial
from modules.testimonial_engine import safe_filename as testimonial_filename


class Colors:
    HEADER = "\033[95m"
    BLUE = "\033[94m"
    CYAN = "\033[96m"
    GREEN = "\033[92m"
    YELLOW = "\033[93m"
    RED = "\033[91m"
    BOLD = "\033[1m"
    UNDERLINE = "\033[4m"
    END = "\033[0m"


def print_banner():
    if sys.stdout.isatty() and os.environ.get("TERM"):
        if os.name == "posix":
            # ANSI clear sequence - no shell dependency, works on
            # Linux & Termux alike.
            print("\033[2J\033[H", end="")
        else:
            os.system("cls")
    banner = f"""
{Colors.CYAN}{Colors.BOLD}╔═══════════════════════════════════════════════════════════════════╗
║              RGEN - UNIFIED DOCUMENT GENERATOR                    ║
║   1. Internship Certificate | 2. Class Routine | 3. Testimonial   ║
║                 (Termux & Linux Terminal Edition)                 ║
╚═══════════════════════════════════════════════════════════════════╝{Colors.END}
"""
    print(banner)


def get_input(prompt_text, default="", required=True):
    if default:
        display_prompt = (
            f"{Colors.BOLD}{prompt_text}{Colors.END} [{Colors.YELLOW}{default}{Colors.END}]: "
        )
    else:
        display_prompt = f"{Colors.BOLD}{prompt_text}{Colors.END}: "

    while True:
        try:
            val = input(display_prompt).strip()
        except (KeyboardInterrupt, EOFError):
            print(f"\n{Colors.RED}[!] Operation cancelled.{Colors.END}")
            sys.exit(0)

        if not val and default:
            return default
        if not val and required:
            print(
                f"{Colors.RED}  [!] This field is required. Please enter a valid value.{Colors.END}"
            )
            continue
        return val


# ==========================================
# SHARED: PNG / JPG IMAGE EXPORT
# ==========================================
def offer_image_export(pdf_path, subfolder, exporter):
    """
    Offer to rasterise a freshly generated PDF to PNG or JPG.

    Shared by all three tools so image export behaves identically
    everywhere. The PDF is already safely on disk by this point, so any
    problem here is reported but never destroys the real output.
    """
    if not raster.is_available():
        print(
            f"  {Colors.YELLOW}[i] Image export unavailable - "
            f"{raster.unavailable_message()}{Colors.END}\n"
        )
        return

    answer = (
        get_input(
            "Also export as image? (n = no / png / jpg)",
            default="n",
            required=False,
        )
        .strip()
        .lower()
    )

    if answer in ("", "n", "no"):
        print()
        return

    if answer in ("jpeg",):
        answer = "jpg"
    if answer not in ("png", "jpg"):
        print(
            f"  {Colors.YELLOW}[i] '{answer}' is not a known format - "
            f"skipping image export.{Colors.END}\n"
        )
        return

    dpi_raw = get_input(
        "Resolution in DPI (150 = web, 200 = default, 300 = print)",
        default=str(raster.DEFAULT_DPI),
        required=False,
    )
    try:
        dpi = max(72, min(600, int(str(dpi_raw).strip())))
    except (TypeError, ValueError):
        dpi = raster.DEFAULT_DPI

    print(f"\n{Colors.CYAN}[*] Rendering {answer.upper()} at {dpi} DPI...{Colors.END}")
    try:
        images = raster.pdf_to_images(pdf_path, fmt=answer, dpi=dpi)
    except Exception as exc:
        print(f"  {Colors.RED}[X] Image export failed: {exc}{Colors.END}")
        print(f"  {Colors.YELLOW}(Your PDF is unaffected.){Colors.END}\n")
        return

    for image in images:
        size_kb = os.path.getsize(image) / 1024.0
        print(
            f"  {Colors.GREEN}{Colors.BOLD}Image      :{Colors.END} "
            f"{Colors.UNDERLINE}{image}{Colors.END} ({size_kb:.1f} KB)"
        )
        phone = exporter(image, subfolder=subfolder, custom_filename=os.path.basename(image))
        if phone:
            print(
                f"  {Colors.GREEN}{Colors.BOLD}Phone Image:{Colors.END} "
                f"{Colors.YELLOW}{Colors.BOLD}{phone}{Colors.END}"
            )
    print()


def announce_device_export(exported_path, folder_label):
    """
    Print the phone-export result - or actionable guidance when the
    export was skipped (no writable shared storage found).
    """
    if exported_path:
        print(
            f"  {Colors.GREEN}{Colors.BOLD}Phone Path :{Colors.END} "
            f"{Colors.YELLOW}{Colors.BOLD}{exported_path}{Colors.END}"
        )
        print(
            f"  {Colors.CYAN}(Open File Manager -> Documents -> rgen -> {folder_label}){Colors.END}\n"
        )
        return

    if os.environ.get("RGEN_EXPORT_ROOT"):
        print(
            f"  {Colors.YELLOW}[i] RGEN_EXPORT_ROOT is set, but nothing was copied there. "
            f"Check that the folder is writable.{Colors.END}\n"
        )
    else:
        print(
            f"  {Colors.YELLOW}[i] Phone storage export skipped - no writable /sdcard path found.{Colors.END}"
        )
        print(
            f"  {Colors.YELLOW}     Termux: run 'termux-setup-storage' and grant permission.{Colors.END}"
        )
        print(
            f"  {Colors.YELLOW}     Desktop: set RGEN_EXPORT_ROOT to a writable folder.{Colors.END}\n"
        )


# ==========================================
# 1. INTERNSHIP CERTIFICATE GENERATION FLOW
# ==========================================
def prompt_certificate_data():
    print(
        f"\n{Colors.GREEN}{Colors.BOLD}▶ Step-by-Step Certificate Information Entry:{Colors.END}\n"
    )
    data = {}

    data["sl_no"] = get_input(
        "1. Serial Number (SL NO) [Press Enter to leave blank]", default="", required=False
    )
    data["student_name"] = get_input(
        "2. Student Full Name [e.g. Md. Chaleh Ahammad]", default="", required=True
    )
    data["father_name"] = get_input(
        "3. Father's Name [e.g. Rejaul Karim]", default="", required=True
    )
    data["mother_name"] = get_input(
        "4. Mother's Name [e.g. Chaleha Begum]", default="", required=True
    )
    data["reg_no"] = get_input(
        "5. Registration Number (Reg No) [e.g. 9292]", default="", required=True
    )
    data["roll_no"] = get_input(
        "6. Roll Number (Roll No) [e.g. 23900416]", default="", required=True
    )
    data["session"] = get_input("7. Session [e.g. 2021-22]", default="2021-22", required=True)
    data["institute_name"] = get_input(
        "8. Institute Name & Address",
        default="Rabeya Community Paramedic Institute, Savar, Dhaka, Bangladesh",
        required=True,
    )
    data["course_name"] = get_input(
        "9. Course Name", default="Community Paramedic Training Course", required=True
    )
    data["held_date"] = get_input(
        "10. Course Held Month-Year", default="NOVEMBER-2023", required=True
    )
    data["period_text"] = get_input(
        "11. Internship Period Text", default="03 (Three) Months.", required=True
    )

    print(f"\n{Colors.CYAN}--- Placement & Training Dates ---{Colors.END}")
    data["placement"] = get_input(
        "12. Placement Ward", default="Emergency, Indoor & Outdoor", required=True
    )
    data["from_date"] = get_input(
        "13. Training From Date [DD-MM-YYYY]", default="03-11-2025", required=True
    )
    data["to_date"] = get_input(
        "14. Training To Date [DD-MM-YYYY]", default="02-02-2026", required=True
    )
    data["total_months"] = get_input("15. Total Months", default="03 (Three)", required=True)

    today_str = datetime.datetime.now().strftime("%d-%m-%Y")
    data["date"] = get_input(
        "16. Issue Date [Press Enter for dashed line]", default=today_str, required=False
    )

    print(f"\n{Colors.CYAN}--- Training Evaluation / Rating ---{Colors.END}")
    print("  [1] Good | [2] Very Good | [3] Excellent | [0] None")
    rating_choice = get_input("17. Select Rating (1/2/3/0)", default="0", required=False)
    rating_map = {"1": "Good", "2": "Very Good", "3": "Excellent", "0": ""}
    data["rating"] = rating_map.get(rating_choice.strip(), "")

    return data


def review_certificate_data(data):
    while True:
        print_banner()
        print(
            f"{Colors.YELLOW}{Colors.BOLD}══════════════════ [ REVIEW & CONFIRMATION ] ══════════════════{Colors.END}\n"
        )
        fields = [
            ("1. SL NO", data.get("sl_no") or "(Blank)"),
            ("2. Student Name", data.get("student_name")),
            ("3. Father's Name", data.get("father_name")),
            ("4. Mother's Name", data.get("mother_name")),
            ("5. Reg No", data.get("reg_no")),
            ("6. Roll No", data.get("roll_no")),
            ("7. Session", data.get("session")),
            ("8. Institute Name", data.get("institute_name")),
            ("9. Course Name", data.get("course_name")),
            ("10. Held Date", data.get("held_date")),
            ("11. Period Text", data.get("period_text")),
            ("12. Placement", data.get("placement")),
            ("13. From Date", data.get("from_date")),
            ("14. To Date", data.get("to_date")),
            ("15. Total Months", data.get("total_months")),
            ("16. Issue Date", data.get("date") or "(Dashed Line)"),
            ("17. Rating", data.get("rating") or "(None)"),
        ]
        for name, val in fields:
            print(f" {Colors.CYAN}{name:<25}{Colors.END}: {Colors.BOLD}{val}{Colors.END}")

        print(
            f"\n{Colors.YELLOW}─────────────────────────────────────────────────────────────────{Colors.END}"
        )
        print(f"{Colors.GREEN}[1] Confirm & Generate Certificate PDF{Colors.END}")
        print(f"{Colors.BLUE}[2] Edit a Field{Colors.END}")
        print(f"{Colors.RED}[3] Cancel{Colors.END}")

        choice = input(f"\n{Colors.BOLD}Select option (1/2/3): {Colors.END}").strip()
        if choice == "1":
            return True
        elif choice == "2":
            edit_num = input(f"{Colors.BOLD}Enter field number (1-17): {Colors.END}").strip()
            keys = [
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
            try:
                idx = int(edit_num) - 1
                if 0 <= idx < len(keys):
                    k = keys[idx]
                    old_v = data.get(k, "")
                    new_v = get_input(
                        f"Enter new value for [{k}]",
                        default=old_v,
                        required=(k not in ["sl_no", "date", "rating"]),
                    )
                    data[k] = new_v
            except ValueError:
                pass
        elif choice == "3":
            return False


def generate_single_certificate_flow():
    print_banner()
    data = prompt_certificate_data()
    if not review_certificate_data(data):
        print(f"\n{Colors.RED}[!] Cancelled.{Colors.END}")
        return

    clean_name = (
        "".join(c for c in data["student_name"] if c.isalnum() or c in (" ", "_", "-"))
        .strip()
        .replace(" ", "_")
    )
    if not clean_name:
        clean_name = "Certificate"
    filename = f"{clean_name}_Certificate.pdf"

    output_dir = os.path.join(BASE_DIR, "output", "certificates")
    output_path = os.path.join(output_dir, filename)

    print(f"\n{Colors.CYAN}[*] Rendering Certificate PDF... Please wait...{Colors.END}")
    try:
        saved_file = generate_certificate(data, output_path)
        size_kb = os.path.getsize(saved_file) / 1024.0

        print(
            f"\n{Colors.GREEN}{Colors.BOLD}✓ SUCCESS! Certificate generated successfully!{Colors.END}"
        )
        print(f"  {Colors.BOLD}Local Path :{Colors.END} {Colors.UNDERLINE}{saved_file}{Colors.END}")
        print(f"  {Colors.BOLD}File Size  :{Colors.END} {size_kb:.1f} KB")

        exported_path = export_certificate(
            saved_file, subfolder="certificates", custom_filename=filename
        )
        announce_device_export(exported_path, "certificates")

        offer_image_export(saved_file, "certificates", export_certificate)
    except Exception as e:
        print(f"\n{Colors.RED}[X] Error: {e}{Colors.END}\n")


# ==========================================
# 2. CLASS ROUTINE GENERATION FLOW
# ==========================================
def generate_routine_flow():
    print_banner()
    print(
        f"{Colors.GREEN}{Colors.BOLD}▶ Class Routine Generator (Publishing Date Update):{Colors.END}\n"
    )

    today_default = datetime.datetime.now().strftime("%d/%m/%Y")
    date_input = get_input(
        "Enter Publishing Date [DD/MM/YYYY]", default=today_default, required=True
    )

    safe_date = date_input.replace("/", "-").replace("\\", "-").strip()
    filename = f"Class_Routine_{safe_date}.pdf"

    output_dir = os.path.join(BASE_DIR, "output", "routines")
    output_path = os.path.join(output_dir, filename)

    print(f"\n{Colors.CYAN}[*] Rendering Class Routine PDF... Please wait...{Colors.END}")
    try:
        saved_file = generate_routine(date_input, output_path)
        size_kb = os.path.getsize(saved_file) / 1024.0

        print(
            f"\n{Colors.GREEN}{Colors.BOLD}✓ SUCCESS! Class Routine generated successfully!{Colors.END}"
        )
        print(
            f"  {Colors.BOLD}Publishing Date :{Colors.END} {Colors.YELLOW}{date_input}{Colors.END}"
        )
        print(
            f"  {Colors.BOLD}Local Path      :{Colors.END} {Colors.UNDERLINE}{saved_file}{Colors.END}"
        )
        print(f"  {Colors.BOLD}File Size       :{Colors.END} {size_kb:.1f} KB")

        exported_path = export_routine(saved_file, subfolder="routines", custom_filename=filename)
        announce_device_export(exported_path, "routines")

        offer_image_export(saved_file, "routines", export_routine)
    except Exception as e:
        print(f"\n{Colors.RED}[X] Error: {e}{Colors.END}\n")


# ==========================================
# 3. TESTIMONIAL GENERATION FLOW
# ==========================================
def prompt_testimonial_data():
    """Step-by-step entry for all 13 editable Testimonial fields."""
    print(
        f"\n{Colors.GREEN}{Colors.BOLD}▶ Step-by-Step Testimonial Information Entry:{Colors.END}\n"
    )
    print(f"{Colors.CYAN}  (Press Enter to accept the value shown in brackets){Colors.END}\n")

    data = {}
    today_str = datetime.datetime.now().strftime("%d/%m/%Y")

    for idx, (key, label, default, required) in enumerate(TESTIMONIAL_FIELDS, start=1):
        if key == "issue_date" and not default:
            default = today_str
        data[key] = get_input(f"{idx:2d}. {label}", default=default, required=required)

    return data


def review_testimonial_data(data):
    """Review screen with per-field editing before rendering."""
    keys = [k for k, _l, _d, _r in TESTIMONIAL_FIELDS]
    total = len(keys)

    while True:
        print_banner()
        print(
            f"{Colors.YELLOW}{Colors.BOLD}════════════ [ TESTIMONIAL REVIEW & CONFIRMATION ] ════════════{Colors.END}\n"
        )

        for idx, (key, label, _default, _req) in enumerate(TESTIMONIAL_FIELDS, start=1):
            value = data.get(key) or "(Blank)"
            print(
                f" {Colors.CYAN}{idx:2d}. {label:<28}{Colors.END}: {Colors.BOLD}{value}{Colors.END}"
            )

        print(
            f"\n{Colors.YELLOW}─────────────────────────────────────────────────────────────────{Colors.END}"
        )
        print(f"{Colors.GREEN}[1] Confirm & Generate Testimonial PDF{Colors.END}")
        print(f"{Colors.BLUE}[2] Edit a Field{Colors.END}")
        print(f"{Colors.RED}[3] Cancel{Colors.END}")

        choice = input(f"\n{Colors.BOLD}Select option (1/2/3): {Colors.END}").strip()

        if choice == "1":
            return True
        elif choice == "2":
            edit_num = input(f"{Colors.BOLD}Enter field number (1-{total}): {Colors.END}").strip()
            try:
                pos = int(edit_num) - 1
            except ValueError:
                continue
            if 0 <= pos < total:
                key, label, _default, required = TESTIMONIAL_FIELDS[pos]
                data[key] = get_input(
                    f"Enter new value for [{label}]", default=data.get(key, ""), required=required
                )
        elif choice == "3":
            return False


def generate_single_testimonial_flow():
    print_banner()
    data = prompt_testimonial_data()
    if not review_testimonial_data(data):
        print(f"\n{Colors.RED}[!] Cancelled.{Colors.END}")
        return

    filename = testimonial_filename(data.get("name", ""))
    output_dir = os.path.join(BASE_DIR, "output", "testimonials")
    output_path = os.path.join(output_dir, filename)

    print(f"\n{Colors.CYAN}[*] Rendering Testimonial PDF... Please wait...{Colors.END}")
    try:
        saved_file = generate_testimonial(data, output_path)
        size_kb = os.path.getsize(saved_file) / 1024.0

        print(
            f"\n{Colors.GREEN}{Colors.BOLD}✓ SUCCESS! Testimonial generated successfully!{Colors.END}"
        )
        print(
            f"  {Colors.BOLD}Student    :{Colors.END} {Colors.YELLOW}{data.get('name')}{Colors.END}"
        )
        print(f"  {Colors.BOLD}Local Path :{Colors.END} {Colors.UNDERLINE}{saved_file}{Colors.END}")
        print(f"  {Colors.BOLD}File Size  :{Colors.END} {size_kb:.1f} KB")

        exported_path = export_testimonial(
            saved_file, subfolder="testimonials", custom_filename=filename
        )
        announce_device_export(exported_path, "testimonials")

        offer_image_export(saved_file, "testimonials", export_testimonial)
    except Exception as e:
        print(f"\n{Colors.RED}[X] Error: {e}{Colors.END}\n")


# ==========================================
# 4. MASTER MENU
# ==========================================
def main():
    while True:
        print_banner()
        print(f"{Colors.BOLD}What would you like to generate?{Colors.END}\n")
        print(
            f" {Colors.GREEN}[1]{Colors.END} Internship Completion Certificate (Step-by-Step Single Mode)"
        )
        print(f" {Colors.CYAN}[2]{Colors.END} Bulk Certificates from CSV (Batch Generation)")
        print(f" {Colors.YELLOW}[3]{Colors.END} Class Routine (Update Publishing Date)")
        print(f" {Colors.GREEN}[4]{Colors.END} Testimonial (Step-by-Step Single Mode)")
        print(f" {Colors.CYAN}[5]{Colors.END} Bulk Testimonials from CSV (Batch Generation)")
        print(f" {Colors.BLUE}[6]{Colors.END} Create/Reset Sample CSV Template Files")
        print(f" {Colors.RED}[0]{Colors.END} Exit\n")

        choice = input(f"{Colors.BOLD}Select an option (1/2/3/4/5/6/0): {Colors.END}").strip()

        if choice == "1":
            while True:
                generate_single_certificate_flow()
                cont = (
                    input(f"{Colors.BOLD}Generate another certificate? (y/n): {Colors.END}")
                    .strip()
                    .lower()
                )
                if cont != "y":
                    break
        elif choice == "2":
            import batch_certificate

            batch_certificate.run_batch_mode()
            input(f"\n{Colors.BOLD}Press Enter to return to main menu...{Colors.END}")
        elif choice == "3":
            while True:
                generate_routine_flow()
                cont = (
                    input(
                        f"{Colors.BOLD}Generate another routine with different date? (y/n): {Colors.END}"
                    )
                    .strip()
                    .lower()
                )
                if cont != "y":
                    break
        elif choice == "4":
            while True:
                generate_single_testimonial_flow()
                cont = (
                    input(f"{Colors.BOLD}Generate another testimonial? (y/n): {Colors.END}")
                    .strip()
                    .lower()
                )
                if cont != "y":
                    break
        elif choice == "5":
            import batch_testimonial

            batch_testimonial.run_batch_mode()
            input(f"\n{Colors.BOLD}Press Enter to return to main menu...{Colors.END}")
        elif choice == "6":
            import batch_certificate
            import batch_testimonial

            batch_certificate.create_sample_csv()
            batch_testimonial.create_sample_csv()
            input(f"\n{Colors.BOLD}Press Enter to return to main menu...{Colors.END}")
        elif choice == "0":
            print(f"\n{Colors.GREEN}Thank you for using RGEN Studio! Goodbye.{Colors.END}\n")
            break


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print(f"\n{Colors.RED}Program terminated.{Colors.END}")
        sys.exit(0)
