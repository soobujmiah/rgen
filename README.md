# 🎓 RGEN - Unified Document Studio
### All-in-One Certificate & Class Routine Generator (Android App + Termux & Linux CLI)

[![Build APK](https://github.com/soobujmiah/rgen/actions/workflows/build-apk.yml/badge.svg)](https://github.com/soobujmiah/rgen/actions/workflows/build-apk.yml)
[![Tests & Lint](https://github.com/soobujmiah/rgen/actions/workflows/tests.yml/badge.svg)](https://github.com/soobujmiah/rgen/actions/workflows/tests.yml)
[![Verify Testimonial](https://github.com/soobujmiah/rgen/actions/workflows/verify-testimonial.yml/badge.svg)](https://github.com/soobujmiah/rgen/actions/workflows/verify-testimonial.yml)
[![Security Scan](https://github.com/soobujmiah/rgen/actions/workflows/security.yml/badge.svg)](https://github.com/soobujmiah/rgen/actions/workflows/security.yml)

**RGEN** is an ultra-fast, high-precision document generation studio designed to generate official **Internship Completion Certificates**, **Class Routines**, and **Testimonials** with 100% vector design fidelity, original typography, watermarks, emblems, and doctor signatures.

This repository contains **BOTH**:
1. 📱 **Native Android Mobile App (`android_app/`):** Full touch GUI with live PDF preview, form validation, direct WhatsApp/Messenger sharing, printing, and automatic storage export.
2. 💻 **Python CLI Tool (`main.py`):** Ultra-fast, lightweight terminal program for Android Termux and Linux.

---

## 🌟 Available Tools

1. 📜 **Internship Completion Certificate:** Single student step-by-step creation with exact government emblem, watermark, table formatting, and signatures.
2. 📊 **Bulk CSV Batch Generator:** Generate dozens or hundreds of certificates at once in 1 second from a single spreadsheet/CSV file.
3. 📅 **Class Routine Generator:** Update publishing date and generate the official Rabeya Education Family Class Routine PDF instantly.
4. 🏅 **Testimonial Generator:** Official RCPI Testimonial with **13 fully editable fields** — name, guardian, full address, examination and registration details. Available as single step-by-step entry **and** CSV batch mode.
5. 🖼️ **PNG / JPG Export (all tools):** Save any document as a picture as well as a PDF — handy for WhatsApp, Messenger or printing from a phone. Choose 150 / 200 / 300 DPI, single or bulk.
6. ✨ **RGEN Pro Custom Template Studio (Android):** Import vector PDFs or images, scan multi-page documents, run offline English + Bengali OCR, position professional text/image/signature/QR/barcode fields, save reusable encrypted templates, and generate CSV/XLSX batches. See [CUSTOM_TEMPLATE_STUDIO.md](CUSTOM_TEMPLATE_STUDIO.md).

---

## 🖼️ Exporting Images

Every generated document can also be saved as a **PNG** (lossless, sharpest text) or **JPG** (smaller, easier to share).

**In the Android app:** tap the 🖼️ icon on the preview screen and pick a format and resolution. On the bulk screens, flip **"Also export images"** on before generating.

**In the CLI:** you are asked after each document is rendered. For batches, pass a flag:

```bash
python3 batch_testimonial.py students.csv --jpg --dpi 300
python3 batch_certificate.py students.csv --png
```

Images are written right next to the PDF, in the same `Documents/rgen/...` folder. Image export needs `pymupdf` (included in `requirements.txt`); without it PDFs still generate exactly as before.

---

## 📁 Repository Structure

```text
rgen/
├── .github/
│   ├── workflows/
│   │   ├── build-apk.yml        # Builds the release APK (asserts asset parity first)
│   │   ├── tests.yml            # Unit tests + ruff lint on every push/PR
│   │   ├── verify-testimonial.yml  # Renders sample PDFs + PNG previews as artifacts
│   │   └── security.yml         # Gitleaks secret scan (push/PR + weekly)
│   └── pull_request_template.md # PR checklist
├── android_app/                 # Native Android Flutter Mobile App
│   ├── android/                 # Native Gradle & Android Manifest
│   ├── lib/                     # Flutter UI, forms, live preview, PDF engines
│   │   ├── main.dart
│   │   ├── models/              # certificate_model.dart, testimonial_model.dart
│   │   ├── screens/             # forms + bulk CSV screens for every tool
│   │   └── services/            # certificate_pdf, routine_pdf, testimonial_pdf
│   ├── assets/                  # Bundled vector templates & TTF fonts (mirror of assets/)
│   ├── analysis_options.yaml    # Flutter static analysis configuration
│   └── pubspec.yaml
├── assets/
│   ├── fonts/                   # Official TrueType fonts (Noto Serif & Noto Sans)
│   ├── images/                  # Emblems, watermarks, signatures
│   ├── certificate_template.pdf # Vector base certificate template
│   ├── routine_template.pdf     # Vector base routine template
│   └── testimonial_template.pdf # Vector base testimonial canvas (border + seal)
├── modules/
│   ├── certificate_engine.py    # Python certificate PDF engine
│   ├── routine_engine.py        # Python routine PDF engine
│   ├── testimonial_engine.py    # Python testimonial PDF engine
│   ├── pdf_compose.py           # Shared template validation + overlay merge
│   └── raster.py                # Shared PDF -> PNG/JPG rasteriser
├── tests/                       # stdlib-unittest suite (59 tests, zero extra deps)
│   ├── test_certificate_engine.py
│   ├── test_routine_engine.py
│   ├── test_testimonial_engine.py
│   ├── test_raster.py
│   ├── test_batch_flows.py
│   ├── test_device_export.py
│   ├── test_pdf_compose.py
│   └── test_cli_args.py
├── tools/
│   ├── build_testimonial_template.py  # Rebuilds the testimonial base canvas
│   └── build_calligraphy_font.py      # Rebuilds the RGEN Calligraphy fonts
├── output/
│   ├── certificates/            # Local certificate output folder
│   ├── routines/                # Local routine output folder
│   └── testimonials/            # Local testimonial output folder
├── main.py                      # Master interactive CLI selection menu
├── batch_certificate.py         # Dedicated CSV bulk certificate generator
├── batch_testimonial.py         # Dedicated CSV bulk testimonial generator
├── bulk_students_example.csv    # Example CSV with 12 complete student records
├── students_template.csv        # Template CSV with 5 sample rows
├── empty_template.csv           # Blank CSV template for data entry
├── bulk_testimonials_example.csv     # Example testimonial CSV (3 records)
├── empty_testimonial_template.csv    # Blank testimonial CSV for data entry
├── setup.sh                     # One-click automated setup script for Termux & Linux
├── run.sh                       # Quick launcher script
├── requirements.txt             # Python dependencies (pinned for reproducible fidelity)
├── pyproject.toml               # Ruff lint configuration
├── Makefile                     # Developer shortcuts (make test / lint / check)
├── DEVELOPER_GUIDE.md           # 🛠️ Complete technical guide for developers
├── CONTRIBUTING.md              # Contribution guide & CI overview
├── SECURITY.md                  # Vulnerability reporting & secret hygiene
├── .gitignore                   # Git ignore rules
└── README.md                    # User manual
```
```

---

## 📱 Option A: Native Android App (.APK)

### ⬇️ Download Pre-Built APK from GitHub:
1. Open this repository on GitHub: **[https://github.com/soobujmiah/rgen](https://github.com/soobujmiah/rgen)**
2. Click on the **Actions** tab at the top.
3. Click on the latest **Build Android Release APK** workflow run (with the green checkmark).
4. Under **Artifacts**, download `RGEN-Release-APK` and install it on your phone!

### 🛠️ Build APK Locally (Using Flutter):
```bash
cd android_app
flutter pub get
flutter build apk --release
```
The APK installer will be generated at `android_app/build/app/outputs/flutter-apk/app-release.apk`.

---

## 💻 Option B: Termux (Android) & Linux CLI

### 1. Android Termux Quick Start:
```bash
# 1. Update and install packages
pkg update -y && pkg install -y git python python-pip clang libjpeg-turbo libpng freetype

# 2. Clone repository
git clone https://github.com/soobujmiah/rgen.git

# 3. Enter directory and run setup
cd rgen
bash setup.sh

# 4. Launch the generator
python main.py
# or: ./run.sh
```

---

### 2. Linux Setup (Ubuntu / Debian / Kali / Arch / Fedora):
```bash
# 1. Clone repository
git clone https://github.com/soobujmiah/rgen.git

# 2. Enter directory and run setup
cd rgen
bash setup.sh

# 3. Launch generator
python3 main.py
# or: ./run.sh
```

---

## 📖 CLI Usage Menu

When you run `python3 main.py`, the master menu appears:

```text
╔═══════════════════════════════════════════════════════════════════╗
║              RGEN - UNIFIED DOCUMENT GENERATOR                    ║
║   1. Internship Certificate | 2. Class Routine | 3. Testimonial   ║
║                 (Termux & Linux Terminal Edition)                 ║
╚═══════════════════════════════════════════════════════════════════╝

What would you like to generate?

 [1] Internship Completion Certificate (Step-by-Step Single Mode)
 [2] Bulk Certificates from CSV (Batch Generation)
 [3] Class Routine (Update Publishing Date)
 [4] Testimonial (Step-by-Step Single Mode)
 [5] Bulk Testimonials from CSV (Batch Generation)
 [6] Create/Reset Sample CSV Template Files
 [0] Exit
```

---

## 💾 Phone Storage Auto-Export Locations

All generated PDF files (from both the Android App and Termux CLI) are automatically saved to your phone's internal storage:
- **Certificates:** `/sdcard/Documents/rgen/certificates/`
- **Class Routines:** `/sdcard/Documents/rgen/routines/`
- **Testimonials:** `/sdcard/Documents/rgen/testimonials/`

*(Accessible directly in your phone's default File Manager ➔ Documents ➔ rgen)*

---

## 🏅 Testimonial Generator — Complete Guide

The Testimonial tool reproduces the official **Rabeya Community Paramedic Institute (RCPI) Testimonial** in A4 landscape (842 × 595 pt), with the gold decorative border and institutional seal preserved as embedded artwork.

### ✏️ The 13 Editable Fields

| # | Field | CSV column | Example | Where it appears |
|---|-------|-----------|---------|------------------|
| 1 | Student Full Name | `name` | `Aeysha Akter` | Centred, bold, upper-cased |
| 2 | S/D of (Guardian) | `sd_of` | `A Salam Mollah` | After the `S/D of` label |
| 3 | Village | `vill` | `Horinkhana` | After `Vill:` |
| 4 | Post Office | `po` | `Bagerhat Sadar-9300` | After `P.O:` |
| 5 | Police Station | `ps` | `Bagerhat Sadar` | After `P.S:` |
| 6 | District | `dist` | `Bagerhat` | After `Dist:` |
| 7 | Final Exam Held On | `held_on` | `OCTOBER-2025` | Bold, inside the body paragraph |
| 8 | Issue Date | `issue_date` | `02/04/2026` | Right-hand meta column |
| 9 | Registration No | `registration_no` | `13192` | Right-hand meta column |
| 10 | Roll | `roll` | `25901765` | Right-hand meta column |
| 11 | Session | `session` | `2023-2024` | Right-hand meta column |
| 12 | Reference No | `ref_no` | `RCPI/BNC/PROSA-77/2014/663` | Printed as `Ref# …` (top-left) |
| 13 | Course Duration | `course_duration` | `Two (02) years` | Woven into the body paragraph |

> Fields 7, 11, 12 and 13 ship with sensible defaults, so you normally only type the nine student-specific values.

### 📱 In the Android App

1. Open **RGEN Studio → Testimonial**.
2. Fill the four grouped sections: *Student*, *Address*, *Examination & Registration*, *Document Details*. The Issue Date opens a native date-picker.
3. Tap **Generate Testimonial PDF** → a live preview opens.
4. Share, print, or find the file at `/sdcard/Documents/rgen/testimonials/`.

For a whole class at once, use **Bulk CSV Testimonials** and pick your spreadsheet.

### 💻 In the Termux / Linux CLI

```bash
python3 main.py
# choose [4] Testimonial  →  answer the 13 prompts
#        review screen → [2] to edit any single field → [1] to render
```

Batch mode, straight from a spreadsheet:

```bash
# generate the sample + blank CSV templates first
python3 batch_testimonial.py --sample

# then render every row
python3 batch_testimonial.py bulk_testimonials_example.csv
```

### 📊 CSV Format

Header row is required; column order does not matter and unknown columns are ignored. Any column you leave out falls back to its default.

```csv
name,sd_of,vill,po,ps,dist,held_on,issue_date,registration_no,roll,session,ref_no,course_duration
Aeysha Akter,A Salam Mollah,Horinkhana,Bagerhat Sadar-9300,Bagerhat Sadar,Bagerhat,OCTOBER-2025,02/04/2026,13192,25901765,2023-2024,RCPI/BNC/PROSA-77/2014/663,Two (02) years
```

The **exact same CSV file works in both the app and the CLI**.

### 🔤 Fonts

The Testimonial is typeset in **Lucida Unicode Calligraphy** — the exact typeface used in the original document. Both engines resolve the calligraphic face at runtime and use the best one available:

| Priority | Font | Status | Fidelity |
| :-- | :--- | :--- | :--- |
| 1 | **Lucida Unicode Calligraphy** v1.67 | ✅ **installed & active** | **Exact** — 0.0001 % width error vs the reference |
| 2 | RGEN Calligraphy (bundled) | standby | Metric-compatible, ~0.07 % error |
| 3 | Noto Serif italics | standby | Guarantees rendering never fails |

Output is currently **pixel-indistinguishable from the original document**. Nothing to install or configure.

> ⚖️ Lucida is proprietary and included on the basis that the repository owner licenses it. Anyone forking RGEN without that licence can simply delete `assets/fonts/Lucida-*.ttf`; the engines fall through to the bundled **RGEN Calligraphy** automatically — no code changes, no layout drift. That font pairs freely licensed TeX Gyre Chorus outlines with advance widths recovered from the reference PDF, and can be rebuilt with `python3 tools/build_calligraphy_font.py`.

Full inventory and licensing: [`assets/fonts/FONTS.md`](assets/fonts/FONTS.md).

### ✅ Automated Verification

Every push that touches the testimonial engine triggers the **Verify Testimonial Engine** workflow, which renders real PDFs on GitHub's runners, asserts page geometry and required text, and uploads both the PDFs and **PNG previews** as the `Testimonial-Samples` artifact — so you can eyeball the output from your phone without installing anything.

---

## 🧪 Development & Testing

Every push and pull request runs four quality gates on GitHub:

| Workflow | Guards |
|---|---|
| **Python CLI - Tests & Lint** | 59 unit tests + ruff lint |
| **Verify Testimonial Engine** | Pixel checks: watermark opacity, font metrics, line reflow, colon alignment, image magic bytes |
| **Build Android Release APK** | Asserts every APK asset is byte-identical to `assets/`, then builds |
| **Security Scan** | Gitleaks secret scan on every push + weekly full-history sweep |

Run the same checks locally:

```bash
make check      # tests + lint (what CI runs)
make test       # python3 -m unittest discover -s tests -v
make lint       # ruff check .
```

The test suite uses only the Python standard library (`unittest`), so
it runs on Termux too — no extra installs. See
[`CONTRIBUTING.md`](CONTRIBUTING.md) for the full workflow.

> 💡 Desktop users: set `RGEN_EXPORT_ROOT=/some/folder` and generated
> documents are copied there automatically, just like on a phone.

---

## 🛠️ Adding New Tools & Extending the App

Want to add new document templates (e.g. Admit Card, Marks Sheet, ID Card)?  
👉 Read the **[DEVELOPER_GUIDE.md](DEVELOPER_GUIDE.md)** for a complete step-by-step tutorial with code boilerplates for both Python and Flutter!

---

## 📄 License

Open-source under the MIT License.
