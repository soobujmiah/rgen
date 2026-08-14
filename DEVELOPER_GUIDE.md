# 🛠️ RGEN - Complete Developer & Maintenance Guide
> **Comprehensive technical reference for maintaining, extending, and adding new document generation tools to RGEN.**

---

## 📌 Table of Contents
1. [Architecture Overview](#1-architecture-overview)
2. [Dual-Engine Design](#2-dual-engine-design)
3. [Repository Structure](#3-repository-structure)
4. [Python CLI Engine (Termux & Linux)](#4-python-cli-engine-termux--linux)
5. [Flutter Android Engine (Native App)](#5-flutter-android-engine-native-app)
6. [Step-by-Step: How to Add a New Tool](#6-step-by-step-how-to-add-a-new-tool)
   - [Part A: Adding to Python CLI](#part-a-adding-to-python-cli)
   - [Part B: Adding to Flutter Android App](#part-b-adding-to-flutter-android-app)
7. [Android Storage & Auto-Export Mechanics](#7-android-storage--auto-export-mechanics)
8. [GitHub Actions CI/CD Pipeline](#8-github-actions-cicd-pipeline)
   - [Testing & Quality Gates](#8b-testing--quality-gates)
9. [Troubleshooting & Common Pitfalls](#9-troubleshooting--common-pitfalls)
10. [Case Study: The Testimonial Engine](#10-case-study-the-testimonial-engine)

---

## 1. Architecture Overview

RGEN is built as a **cross-platform document generation studio** supporting two complementary environments:
- **Terminal CLI (Python):** Lightweight, zero-dependency on heavy browsers, optimized for Android Termux, Linux servers, and headless environments.
- **Native Android App (Flutter):** Modern touch-based Material 3 GUI with live PDF preview, wireless printing, social sharing, and bulk CSV file picker.

Both engines share the **exact same vector PDF templates and TrueType fonts** stored in `assets/`.

```text
                                  ┌────────────────────────┐
                                  │   Shared Base Assets   │
                                  │  - Vector PDF Templates│
                                  │  - Noto TrueType Fonts │
                                  │  - Logos & Signatures  │
                                  └───────────┬────────────┘
                                              │
                    ┌─────────────────────────┴─────────────────────────┐
                    ▼                                                   ▼
       ┌────────────────────────┐                          ┌────────────────────────┐
       │   Python CLI Engine    │                          │  Flutter Native Engine │
       │ (Termux / Linux / Mac) │                          │   (Android App / APK)  │
       ├────────────────────────┤                          ├────────────────────────┤
       │ - reportlab + pypdf    │                          │ - syncfusion_flutter_pdf│
       │ - main.py CLI Menu     │                          │ - printing live preview│
       │ - batch_certificate.py │                          │ - Material 3 Form UI   │
       │ - Auto /sdcard/ export │                          │ - Scoped Storage export│
       └────────────────────────┘                          └────────────────────────┘
```

---

## 2. Dual-Engine Design

| Feature | Python CLI Engine | Flutter Native Engine |
| :--- | :--- | :--- |
| **Primary Target** | Android Termux & Linux Shell | Android Phones (Standalone APK) |
| **PDF Core** | `reportlab` + `pypdf` overlay | `syncfusion_flutter_pdf` vector modifier |
| **Design Preservation** | 100% vector overlay on template | 100% vector modification of template |
| **Fonts** | Bundled Noto Serif / Noto Sans TTF | Bundled Noto Serif / Noto Sans TTF |
| **Storage Destination** | `/sdcard/Documents/rgen/` | `/sdcard/Documents/rgen/` |
| **Internet Required?** | ❌ No (100% Offline) | ❌ No (100% Offline) |

---

## 3. Repository Structure

```text
rgen/
├── .github/
│   └── workflows/
│       ├── build-apk.yml            # CI/CD: Auto-builds release APK on git push
│       └── verify-testimonial.yml   # CI: Renders sample PDFs + PNG previews
├── assets/                          # Core assets used by Python engine
│   ├── fonts/                       # Noto Serif & Noto Sans TTF fonts
│   ├── images/                      # Emblem, watermarks (incl. old_logo_watermark.png), border, signatures
│   ├── certificate_template.pdf     # Pristine base certificate template (343 KB)
│   ├── routine_template.pdf         # Pristine base routine template (196 KB)
│   └── testimonial_template.pdf     # Text-free testimonial canvas (154 KB)
├── modules/
│   ├── certificate_engine.py        # Python certificate generator module
│   ├── routine_engine.py            # Python routine generator module
│   └── testimonial_engine.py        # Python testimonial generator module
├── tools/
│   └── build_testimonial_template.py # Rebuilds the testimonial base canvas
├── output/
│   ├── certificates/                # Local output directory for certificates
│   ├── routines/                    # Local output directory for routines
│   └── testimonials/                # Local output directory for testimonials
├── android_app/                     # Complete Flutter Android native project
│   ├── android/                     # Native Gradle & Android Manifest
│   │   ├── app/build.gradle         # Configured with compileSdk 35, targetSdk 35
│   │   ├── build.gradle             # Subproject compileSdk enforcement
│   │   └── gradle/wrapper/          # Gradle 8.7 distribution
│   ├── assets/                      # Assets mirrored for Android bundle
│   ├── lib/
│   │   ├── models/                  # Certificate & Testimonial data models
│   │   ├── screens/                 # UI screens (Home, Forms, Preview, CSV)
│   │   ├── services/                # Syncfusion PDF generation & storage
│   │   └── main.dart                # Flutter app entry point
│   └── pubspec.yaml                 # Flutter dependencies & asset registrations
├── main.py                          # Master CLI interactive selection menu
├── batch_certificate.py             # Dedicated bulk CSV certificate generator
├── batch_testimonial.py             # Dedicated bulk CSV testimonial generator
├── bulk_students_example.csv        # Ready-to-use sample CSV with 12 records
├── students_template.csv            # Template CSV with 5 sample rows
├── empty_template.csv               # Blank CSV template for data entry
├── bulk_testimonials_example.csv    # Sample testimonial CSV (3 records)
├── empty_testimonial_template.csv   # Blank testimonial CSV for data entry
├── setup.sh                         # One-click installer for Termux & Linux
├── run.sh                           # Fast execution launcher
├── requirements.txt                 # Python dependencies
├── DEVELOPER_GUIDE.md               # This technical documentation
└── README.md                        # User-facing manual
```

---

## 4. Python CLI Engine (Termux & Linux)

### Coordinate System (Bottom-Up)
ReportLab uses standard PostScript coordinates where `(0, 0)` is the **bottom-left** corner of the page:
- Page Dimensions: `Width = 842.0 pt`, `Height = 595.0 pt` (A4 Landscape).
- To convert top-down `y` to bottom-up PDF `y`: `pdf_y = PAGE_HEIGHT - top_y`.

### How Certificate Generation Works Under the Hood:
1. `modules/certificate_engine.py` registers TrueType fonts from `assets/fonts/`.
2. Creates an in-memory transparent overlay PDF (`overlay.pdf`).
3. Uses `reportlab.platypus.Paragraph` with `TA_JUSTIFY` alignment to render justified rich text:
   - Line 1 indent: `34.3 pt`
   - Leading (line spacing): `20.45 pt`
   - Bounding box width: `764.55 pt` (from `x = 39.55` to `x = 804.1`)
4. Uses `pypdf.PdfReader` to merge the transparent overlay onto `assets/certificate_template.pdf`.
5. Calls `export_to_device_storage()` to automatically save a copy in `/sdcard/Documents/rgen/certificates/`.

---

## 5. Flutter Android Engine (Native App)

### Why Syncfusion PDF Engine is Used:
Earlier Flutter implementations attempted to redraw the entire background, which caused canvas masking issues (black PDF) or broken Bengali fonts. 

The **Syncfusion Flutter PDF (`syncfusion_flutter_pdf`)** engine solves this completely:
1. Loads `assets/certificate_template.pdf` or `assets/routine_template.pdf` directly into memory (`PdfDocument(inputBytes: bytes)`).
2. The original vector layers (watermark soft-mask, emblem, table borders, doctor signatures, and Bengali notice) remain **100% untouched vector curves**.
3. It draws only the dynamic text strings and checkboxes using `PdfTrueTypeFont` on top of the page.
4. Saves the resulting bytes in less than **0.05 seconds**.

---

## 5b. The Testimonial Watermark (RCPI "Old Logo")

The Testimonial carries a ghosted RCPI institutional logo behind the text,
reproducing the reference document `All Merged`.

### Where it lives
It is baked into **`assets/testimonial_template.pdf`**, not painted at
runtime. Both engines therefore inherit it for free:

* `modules/testimonial_engine.py` merges its text overlay **onto** the
  template, so the watermark stays underneath.
* `android_app/lib/services/testimonial_pdf.dart` opens the same template
  with Syncfusion and draws text on top of it.

Neither engine paints an opaque background, so nothing can cover it.

### Geometry and opacity
The numbers are recovered verbatim from the reference document, whose
content stream draws the logo as:

```
q /KSPE1 gs  421 0 0 421 210.5 87 cm  /KSPX1 Do  Q
```

| Property | Value | Notes |
| :--- | :--- | :--- |
| Source art | `assets/images/old_logo_watermark.png` | 1024x1024 RGBA, downsampled from the 3264px original |
| Box | `421 x 421 pt` at `(210.5, 87)` | Centre lands on `(421, 297.5)` = exact page centre |
| Opacity | **10%** (`/ca 0.10 /CA 0.10`) | Reference used 15%; RGEN standardises on 10% |
| Layer | Painted first | Sits under the gold border, the seal and all runtime text |

These live as `WATERMARK_BOX` and `WATERMARK_ALPHA` constants in
`tools/build_testimonial_template.py` — change them there, never by hand-
editing the PDF.

### Changing it
```bash
python3 tools/build_testimonial_template.py
cp assets/testimonial_template.pdf android_app/assets/testimonial_template.pdf
```

The second line is **mandatory**. The Flutter bundle keeps its own copy of
the template, and `build-apk.yml` fails the build if the two drift apart.

### CI guarantees
`verify-testimonial.yml` enforces three invariants on every push:

1. **Not stale** — re-running the builder must reproduce the committed PDF
   byte-for-byte (the builder is deterministic).
2. **Present** — the `ImWatermark` XObject is embedded and actually painted
   via `/GsWatermark gs`.
3. **Correct** — `/ca` and `/CA` equal `0.10`, and the box is centred on the
   page to within 0.5 pt.

---

## 5c. Body Text Reflow (the "blank space" fix)

### The defect
The Testimonial body used to be **hard-split into five fixed lines**,
each force-justified to the full column width. Those line breaks were
pre-computed for reference-length data. Feed it a short village or
father's name and line one carried far less text than the column — but
was still stretched to `RIGHT_EDGE`, so the ~10 word gaps blew open to
**~31 pt** each (a normal 12 pt word space is ~4 pt).

### The fix
Real greedy line-breaking, in `_draw_paragraph`:

1. `_tokenize` splits the styled runs into words, keeping multi-font
   words (a bold value welded to a regular comma) intact.
2. `_wrap_words` packs them into lines using **measured** widths.
3. Each line is justified **except the last**, which is set flush left —
   standard typographic practice, and the thing that actually kills the
   stretched-line look.

The address sentence and the narrative that follows it are now fed in as
**one continuous paragraph**, so text flows across the break naturally
instead of being pinned to a fixed baseline.

Because the block grows and shrinks, the old `Y_BODY1..Y_BODY5`
constants are gone. Layout starts at `Y_ADDRESS` and advances by
`BODY_LEADING` (18.80 pt) per line.

### Keeping the two engines identical
`_wrap_words` / `_draw_paragraph` in `modules/testimonial_engine.py` and
`_wrapWords` / `_drawParagraph` in
`android_app/lib/services/testimonial_pdf.dart` are line-for-line
equivalents. **Change one, change the other**, or the CLI and the APK
will break lines in different places.

CI renders a deliberately short record and a deliberately long one, then
asserts via word-level extraction that no gap exceeds `2 x` the point
size and that no line escapes the column. Use `page.get_text("words")`
for this, never spans: the span API merges adjacent words and hides the
very gaps being tested.

---

## 5d. Image Export (PNG / JPG)

Every tool can emit a picture of the document as well as the PDF.

### Python CLI — `modules/raster.py`
One shared rasteriser, so a new generator gets image output for free.

```python
from modules import raster

raster.pdf_to_images("out.pdf", fmt="png", dpi=200)  # -> ["/abs/out.png"]
```

* Backed by **PyMuPDF**, which is an **optional** dependency. Missing it
  disables image export only — PDFs still generate, and the CLI prints an
  actionable install hint instead of a stack trace. Guard with
  `raster.is_available()`.
* Multi-page documents get `_p1`, `_p2` suffixes; single-page stay clean.
* JPEG output drops the alpha channel first, so transparency can never
  encode as black.

Interactive flows call `offer_image_export()` in `main.py`. Batch scripts
take flags:

```bash
python3 batch_testimonial.py students.csv --jpg --dpi 300
python3 batch_certificate.py students.csv --png
```

Passing no flag keeps the original PDF-only behaviour exactly.

### Flutter — `android_app/lib/services/image_export_service.dart`
Mirrors the Python API. Rendering goes through `Printing.raster`, which
drives Android's own `PdfRenderer`, so the output matches the on-screen
preview — embedded font subsets, alpha-masked artwork and the soft-masked
watermark included. **No new native dependency**: `printing` was already
in `pubspec.yaml`; only `image` (for JPEG re-encoding) was added.

* Single documents: the image icon in `PreviewScreen`'s app bar opens a
  format + resolution sheet (150 / 200 / 300 DPI).
* Bulk screens: an "Also export images" switch with a PNG/JPG selector.

### The rule that matters
**A raster failure must never fail the document.** In every call site the
PDF is written first and is the record of truth; image errors are caught,
reported, and the run continues.

---

## 5e. Text Measurement: the `measureString` Trap

**Read this before touching any layout code in `android_app/`.**

Syncfusion's `PdfFont.measureString` **trims whitespace**. The obvious
call therefore lies to you:

```dart
font.measureString(' ').width   // ~0.0  <-- trap
```

Sizing word gaps with that value collapses every space, rendering
*"To the best of my knowledge"* as *"Toothebestofmyknowledge"*. This
reached a release APK once.

Always use the shared helper:

```dart
import 'text_metrics.dart';
final space = TextMetrics.spaceWidth(font);   // width("a a") - width("aa")
```

Both probes have interior spaces only, so there is nothing to trim.
`certificate_pdf.dart` and `testimonial_pdf.dart` both route through it —
there is exactly one implementation, so a fix lands everywhere.

Note the asymmetry that caused the escape: **reportlab's `stringWidth(' ')`
measures a space correctly**, so the Python CLI was never affected. The
two engines genuinely disagree here, which is why the next section exists.

---

## 5f. Testing Both Engines

RGEN ships **two independent PDF implementations** of the same documents:

| Engine | Library | Tested by |
| :--- | :--- | :--- |
| Python CLI | reportlab + pypdf | `verify-testimonial.yml` |
| Flutter APK | Syncfusion | `flutter test` in `build-apk.yml` |

For a long time only the Python side had tests. That is precisely how the
collapsed-space defect shipped: CI was green because it exercised the
engine that measured text *correctly*, while the engine that actually
runs on the phone was broken.

**Rule: a layout change is not done until both engines are covered.**

`android_app/test/` holds:

* `text_metrics_test.dart` — pins the real behaviour of `measureString`,
  and documents the trap so it cannot silently return.
* `testimonial_layout_test.dart` — reflow, column overflow, colon-column
  clearance, and `TestimonialModel` CSV round-tripping.

`build-apk.yml` runs `flutter analyze` and `flutter test` **before**
building, so a failing test blocks the APK rather than shipping in it.

### Writing a meaningful guard

Every test added for a bug must be checked against the **broken** code
first. A test that passes both before and after the fix is worse than no
test — it manufactures false confidence. Two real examples from this
repo:

* The first justification guard used PyMuPDF's *span* API, which merges
  adjacent words and reported a 7pt gap where the true gap was 31pt. It
  passed on known-broken output. Fixed by extracting at **word** level.
* The space-width guards were validated by simulating `spaceWidth == 0`
  and confirming all three assertions fail.

---

## 6. Step-by-Step: How to Add a New Tool

Suppose you want to add a new tool called **"Admit Card Generator"** (`admit_card`):

### Part A: Adding to Python CLI

#### Step A1: Place Base Template
Create a blank template PDF `admit_template.pdf` and place it in `assets/admit_template.pdf`.

#### Step A2: Create Generator Module
Create `modules/admit_engine.py`:
```python
import os
import pypdf
from reportlab.pdfgen import canvas
from reportlab.lib.colors import HexColor
from modules.certificate_engine import register_fonts, export_to_device_storage, BASE_DIR

PAGE_WIDTH = 842.0
PAGE_HEIGHT = 595.0
TEMPLATE_PDF = os.path.join(BASE_DIR, "assets", "admit_template.pdf")


def generate_admit_card(data: dict, output_path: str) -> str:
    register_fonts()
    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    temp_overlay = output_path + ".tmp.pdf"

    c = canvas.Canvas(temp_overlay, pagesize=(PAGE_WIDTH, PAGE_HEIGHT))
    c.setFont("NotoSans-Bold", 14)
    c.setFillColor(HexColor("#000000"))

    # Draw dynamic fields
    c.drawString(60.0, PAGE_HEIGHT - 120.0, f"Student Name: {data.get('student_name', '')}")
    c.drawString(60.0, PAGE_HEIGHT - 145.0, f"Roll Number : {data.get('roll_no', '')}")
    c.drawString(60.0, PAGE_HEIGHT - 170.0, f"Exam Date   : {data.get('exam_date', '')}")
    c.save()

    # Merge overlay with template (shared, pypdf-7-proof helper)
    from modules.pdf_compose import merge_overlay_onto, validate_template

    validate_template(TEMPLATE_PDF, expected_size=(PAGE_WIDTH, PAGE_HEIGHT))
    merge_overlay_onto(TEMPLATE_PDF, temp_overlay, output_path)

    with contextlib.suppress(OSError):
        os.remove(temp_overlay)

    return os.path.abspath(output_path)
```

#### Step A3: Hook into `main.py`
In `main.py`:
1. Import your engine:
   ```python
   from modules.admit_engine import generate_admit_card
   ```
2. Add flow function:
   ```python
   def generate_admit_flow():
       print_banner()
       data = {
           "student_name": get_input("Enter Student Name"),
           "roll_no": get_input("Enter Roll Number"),
           "exam_date": get_input("Enter Exam Date", default="20-09-2026"),
       }
       filename = f"{data['roll_no']}_AdmitCard.pdf"
       output_path = os.path.join(BASE_DIR, "output", "admits", filename)
       saved_file = generate_admit_card(data, output_path)
       export_to_device_storage(saved_file, subfolder="admits", custom_filename=filename)
       print(f"✓ Saved to: {saved_file}")
   ```
3. Add menu option in `main()`:
   ```python
   print(" [4] Generate Admit Card")
   ```

---

### Part B: Adding to Flutter Android App

#### Step B1: Copy Assets
1. Copy `assets/admit_template.pdf` to `android_app/assets/admit_template.pdf`.
2. Ensure it is listed under `assets:` in `android_app/pubspec.yaml`.

#### Step B2: Create PDF Service
Create `android_app/lib/services/admit_pdf.dart`:
```dart
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

class AdmitPdfService {
  static Future<Uint8List> generatePdf({
    required String studentName,
    required String rollNo,
    required String examDate,
  }) async {
    final ByteData templateData = await rootBundle.load('assets/admit_template.pdf');
    final PdfDocument document = PdfDocument(inputBytes: templateData.buffer.asUint8List());
    final PdfPage page = document.pages[0];

    final ByteData fontData = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    final PdfFont font = PdfTrueTypeFont(fontData.buffer.asUint8List(), 14);

    page.graphics.drawString('Student Name: $studentName', font, bounds: const Rect.fromLTWH(60, 120, 400, 25));
    page.graphics.drawString('Roll Number : $rollNo', font, bounds: const Rect.fromLTWH(60, 145, 400, 25));
    page.graphics.drawString('Exam Date   : $examDate', font, bounds: const Rect.fromLTWH(60, 170, 400, 25));

    final List<int> bytes = document.saveSync();
    document.dispose();
    return Uint8List.fromList(bytes);
  }
}
```

#### Step B3: Create Form Screen
Create `android_app/lib/screens/admit_form.dart`:
```dart
import 'package:flutter/material.dart';
import '../services/admit_pdf.dart';
import 'preview_screen.dart';

class AdmitFormScreen extends StatefulWidget {
  const AdmitFormScreen({super.key});

  @override
  State<AdmitFormScreen> createState() => _AdmitFormScreenState();
}

class _AdmitFormScreenState extends State<AdmitFormScreen> {
  final _nameController = TextEditingController();
  final _rollController = TextEditingController();
  final _dateController = TextEditingController(text: '20-09-2026');

  Future<void> _generate() async {
    final bytes = await AdmitPdfService.generatePdf(
      studentName: _nameController.text.trim(),
      rollNo: _rollController.text.trim(),
      examDate: _dateController.text.trim(),
    );

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PreviewScreen(
          pdfBytes: bytes,
          title: 'Admit Card Preview',
          filename: '${_rollController.text.trim()}_Admit.pdf',
          subfolder: 'admits',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Admit Card Generator')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _nameController, decoration: const InputDecoration(labelText: 'Student Name', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: _rollController, decoration: const InputDecoration(labelText: 'Roll Number', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: _dateController, decoration: const InputDecoration(labelText: 'Exam Date', border: OutlineInputBorder())),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _generate,
            icon: const Icon(Icons.picture_as_pdf),
            label: const Text('Generate & Preview'),
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          ),
        ],
      ),
    );
  }
}
```

#### Step B4: Add Action Card to `home_screen.dart`
In `android_app/lib/screens/home_screen.dart`:
```dart
_buildActionCard(
  context: context,
  title: 'Admit Card Generator',
  subtitle: 'Generate exam admit cards with barcodes',
  icon: Icons.badge_outlined,
  color: Colors.purple.shade700,
  onTap: () => Navigator.push(
    context,
    MaterialPageRoute(builder: (context) => const AdmitFormScreen()),
  ),
),
```

---

## 7. Android Storage & Auto-Export Mechanics

Android 11+ (API 30+) enforces Scoped Storage. To ensure files are easily accessible by users in their default **File Manager app**, RGEN checks the following priority paths:

1. `/sdcard/Documents/rgen/<subfolder>/`
2. `/storage/emulated/0/Documents/rgen/<subfolder>/`
3. `~/storage/shared/Documents/rgen/<subfolder>/`
4. `/sdcard/Download/rgen/<subfolder>/`

### Termux Permission Setup:
Users must run `termux-setup-storage` once. `setup.sh` triggers this automatically.

---

## 8. GitHub Actions CI/CD Pipeline

Four workflows protect `main`:

| Workflow | File | Guards |
| :--- | :--- | :--- |
| Build APK | `.github/workflows/build-apk.yml` | Asserts **every** asset under `android_app/assets/` is byte-identical to `assets/`, then builds the release APK |
| Tests & Lint | `.github/workflows/tests.yml` | 59 stdlib-unittest tests + `ruff check .` on every push/PR |
| Verify Testimonial | `.github/workflows/verify-testimonial.yml` | Renders real PDFs; asserts watermark opacity, font metrics, reflow, colon alignment, image magic bytes |
| Security Scan | `.github/workflows/security.yml` | Gitleaks on every push/PR + weekly full-history sweep |

The APK workflow triggers on every `git push` to `main`:

```yaml
name: Build Android Release APK

on:
  push:
    branches: [ main ]
  workflow_dispatch:

jobs:
  build:
    name: Build APK
    runs-on: ubuntu-latest

    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: 'temurin'
          java-version: '17'
      - uses: subosito/flutter-action@v2
        with:
          channel: 'stable'
          cache: true
      - name: Get Dependencies
        working-directory: android_app
        run: flutter pub get
      - name: Build Android APK
        working-directory: android_app
        run: flutter build apk --release --no-tree-shake-icons --android-skip-build-dependency-validation
      - name: Upload APK Artifact
        uses: actions/upload-artifact@v4
        with:
          name: RGEN-Release-APK
          path: android_app/build/app/outputs/flutter-apk/app-release.apk
          if-no-files-found: error
```

---

## 8b. Testing & Quality Gates

### The unit-test suite (`tests/`)

Every engine and batch flow is covered by a dependency-free suite
(stdlib `unittest` only, so it runs on Termux too):

```bash
python3 -m unittest discover -s tests -v   # or: make test
```

| File | Covers |
| :--- | :--- |
| `test_certificate_engine.py` | Output validity, blank optional fields, all ratings, overlay hygiene, template guards (missing / corrupt / wrong-size / multi-page) |
| `test_routine_engine.py` | Date overlay, **pinned baseline position** (x=803 right-aligned), template guards |
| `test_testimonial_engine.py` | All 13 fields, defaults, calligraphic font resolution, **no-column-overflow** and **no-collapsed-words** reflow guards, filename safety, template guards |
| `test_raster.py` | PNG/JPEG magic bytes, format validation, graceful degradation without PyMuPDF |
| `test_batch_flows.py` | End-to-end CSV batches, auto SL numbering, per-row failure isolation, unknown-column reporting |
| `test_device_export.py` | Export roots, `RGEN_EXPORT_ROOT` override, graceful `None` |
| `test_pdf_compose.py` | Template validation matrix + the merge emits **zero deprecation warnings** |
| `test_cli_args.py` | Hand-rolled argument parsers |

Rules of thumb when adding a tool: mirror `test_certificate_engine.py`
for the engine and `test_batch_flows.py` for its CSV mode; guard any
recovered coordinate with a position test like the routine's.

### Template validation (silent misalignment is forbidden)

`modules/pdf_compose.validate_template()` runs before every render and
fails loudly when the base template is missing, corrupt, multi-page,
or the wrong page size - the overlay coordinates in each engine were
measured against a specific template size, so a drifted template would
mean drifted text. (The certificate/routine templates are 842x595 pt,
the routine template is 841x595 pt - not a typo.)

### Pinned dependencies

`requirements.txt` pins exact versions (`==`). ReportLab 4 → 5 changed
enough that a silent upgrade could shift typography; the header of the
file documents the deliberate upgrade procedure.

### Linting & formatting

`pyproject.toml` configures ruff (E/F/W + bugbear + simplify +
pyupgrade + ...); `ruff format .` normalises style. CI runs
`ruff check .` with the pinned version. Use `make fix` / `make format`
locally.

---

## 9. Troubleshooting & Common Pitfalls

| Problem | Cause | Solution |
| :--- | :--- | :--- |
| **`AAPT: error: resource android:attr/lStar not found`** | A subproject plugin is compiling with SDK < 31 | In `android_app/android/build.gradle`, add the `subprojects` block forcing `compileSdk = 35`. |
| **`Incompatible version of Kotlin`** | Kotlin version in `settings.gradle` is < 2.0.0 | Update `id "org.jetbrains.kotlin.android" version "2.1.0"` in `android_app/android/settings.gradle`. |
| **`Permission denied: /sdcard/Documents/rgen`** | Termux storage permission not granted | Run `termux-setup-storage` in Termux and tap **Allow**. |
| **`No named parameter with name 'width' in Positioned`** | `pw.Positioned` in Flutter PDF does not accept width | Wrap child in `pw.SizedBox(width: ..., child: ...)` instead. |
| **`Black background in PDF`** | Trying to redraw opaque image mask | Use `syncfusion_flutter_pdf` with pristine vector template `assets/certificate_template.pdf`. |
| **Testimonial body text looks upright, not calligraphic** | Both Lucida *and* RGEN Calligraphy are missing, so the NotoSerif fallback engaged | Run `python3 tools/build_calligraphy_font.py` to regenerate the bundled face. Check the CI log line `Calligraphic face in use:`. |
| **Calligraphic glyphs look too small with wide gaps** | Advance widths were widened without scaling the glyphs to match | Shrink `unitsPerEm` instead of only editing `hmtx` — see §10.6 step 3. |
| **`postscript outlines are not supported` from ReportLab** | Font is CFF-flavoured OpenType (.otf) | Convert to `glyf` outlines with `tools/build_calligraphy_font.py`; also fix `sfntVersion` and `maxp.tableVersion`. |
| **Testimonial text sits slightly high/low in the APK only** | Syncfusion positions by line-box top, ReportLab by baseline | Tune `serifAscentRatio` / `calligraphyAscentRatio` in `testimonial_pdf.dart` — never the shared baseline table. |

---

## 10. Case Study: The Testimonial Engine

The Testimonial tool is the newest addition and is the **reference implementation** to copy when adding future documents. It demonstrates the complete pattern end-to-end: reverse-engineered layout, a text-free base canvas, twin engines, a shared CSV contract, and automated visual verification.

### 10.1 Reverse-Engineering the Source Document

The layout was not guessed. It was recovered from the original PDF by decompressing its content stream and composing every transformation matrix:

```python
# For each text-showing operation the PDF applies:
#   cm  -> current transformation matrix  (sx, 0, 0, sy, tx, ty)
#   Td  -> text offset within that matrix (dx, dy)
#   Tf  -> font resource + nominal size
#
# The true page coordinates and visual size are therefore:
absolute_x = tx + dx * sx
baseline_from_top = ty + (-dy) * sx
visual_size = nominal_size * sx
```

Glyph codes were decoded through each font's `/ToUnicode` CMap (`beginbfchar` / `beginbfrange`) to recover readable text. Colours came from the `rg` operators, and the decorative rules from the `m` / `l` path operators combined with each `ExtGState`'s `LW`.

> **Takeaway:** when a client hands you a PDF, extract the geometry instead of eyeballing it. Everything you need is in the content stream.

### 10.2 The Text-Free Base Canvas

`tools/build_testimonial_template.py` writes `assets/testimonial_template.pdf` containing **only** the gold border and the RCPI seal — deliberately **no text at all**.

```bash
python3 tools/build_testimonial_template.py
```

The script is a self-contained raw PDF 1.4 writer (no PDF library required; Pillow is used only to read the PNGs). Both source images were extracted from the reference document as `FlateDecode` RGB streams paired with `DeviceGray` `/SMask` alpha channels.

**Why keep the canvas text-free?**

| Benefit | Explanation |
| :--- | :--- |
| One source of truth | Typography lives only in the engines, never split across a binary and code. |
| No double-embedded fonts | Smaller output PDFs. |
| Future-proof | Any fixed label can be promoted to an editable field without regenerating the binary. |

### 10.3 The Shared Baseline Table

Both engines hard-code the *same* numbers, expressed as **baselines measured from the top of the page** (the space the original was authored in).

| Element | X | Baseline (from top) | Size | Face |
| :--- | ---: | ---: | ---: | :--- |
| Institute name | centred | 72.60 | 20.0 | Serif Bold, cyan |
| Header rule | 189.25 → 654.30 | 75.75 | 1.90 w | cyan |
| Tagline | centred | 95.60 | 20.0 | Serif Bold, cyan |
| `Ref# …` | 55.95 | 188.00 | 12.0 | Serif, black |
| Meta column | 571.50 | 134.50 / 150.85 / 167.20 / 183.55 | 12.0 | Serif, black |
| `Testimonial` | centred | 191.35 | 20.0 | Calligraphy Bold, cyan |
| Title rule | 359.35 → 484.15 | 193.80 | 1.00 w | cyan |
| `This is to certify that` | centred | 210.85 | 14.0 | Calligraphy Bold |
| Student name | centred | 244.10 | 12.0 | Calligraphy Bold |
| Address line | 49.50 → 792.50 | 274.20 | 12.0 | mixed |
| Body lines 1–3 | 49.50 → 792.50 | 293.00 / 311.80 / 330.60 | 12.0 | mixed |
| Body lines 4–5 | 49.50 → 792.50 | 368.20 / 387.00 | 12.0 | Calligraphy |
| `Principal` | 685.55 | 479.25 | 14.0 | Serif |
| Contact footer | centred | 521.45 | 12.0 | Serif + blue link |

Palette: header cyan `rgb(2,165,227)`, body ink `rgb(54,54,61)`, meta black, link blue.

> ⚠️ **Change these numbers in both engines or nowhere.** A drift between `testimonial_engine.py` and `testimonial_pdf.dart` is the single most likely way to break output parity.

### 10.4 Coordinate Conversion — The Critical Difference

The two rendering stacks anchor text differently. This is the classic bug source:

```python
# Python / ReportLab — anchors on the BASELINE, origin bottom-left
def _y(top_down_baseline):
    return PAGE_HEIGHT - top_down_baseline
```

```dart
// Dart / Syncfusion — anchors on the TOP of the line box, origin top-left
static double _top(double baselineFromTop, PdfFont font, double ratio) {
  return baselineFromTop - (font.height * ratio);
}
```

`ratio` is the font's ascent as a fraction of its reported line height (NotoSerif: `1069 / 1362 ≈ 0.7849`). If the app's text sits a hair high or low against the CLI output, **tune the ratio — never the baseline table.**

### 10.5 Multi-Font Justification

The body mixes Regular prose with Bold values on a single justified line. A naive `text.split(' ')` detaches punctuation from its value, producing `Mollah , Vill:` instead of `Mollah, Vill:`.

The fix, implemented identically in both engines, is a tokenizer whose unit of work is a **word that may span several fonts**:

```
runs   = [("S/D of ", REG), ("A Salam Mollah", BOLD), (", Vill: ", REG), …]
words  = [ [("S/D",REG)], [("of",REG)],
           [("A",BOLD)], [("Salam",BOLD)], [("Mollah",BOLD), (",",REG)],   ← welded
           [("Vill:",REG)], … ]
```

Justification then measures whole words and distributes slack across the gaps:

```
space = (x_end - x_start - sum(word_widths)) / (word_count - 1)
space = max(space, width_of_space * 0.62)   # never collapse into mush
```

Python: `_tokenize()` / `_justify_to()`. Dart: `_tokenize()` / `_justify()`.

### 10.6 Proprietary Font Strategy — Metric Compatibility

The document uses **Lucida Calligraphy**, which cannot be redistributed. Rather than accept a visually wrong substitute, RGEN ships a **metric-compatible** font built specifically for this project.

**The insight:** font *outlines* and *names* are protected; font **metrics are not**. This is the legal basis for Liberation↔Arial and Carlito↔Calibri. Since the advance widths were recoverable from the reference PDF's `/W` arrays (§10.1), they can be applied to freely licensed outlines.

`tools/build_calligraphy_font.py` performs the build:

| Step | Detail |
| :--- | :--- |
| 1. Source outlines | **TeX Gyre Chorus** (GUST Font License / LPPL 1.3c) — a chancery italic with the same curly capitals as Lucida |
| 2. CFF → glyf | ReportLab and Syncfusion both **reject PostScript-flavoured OpenType**. `cu2qu` converts cubic curves to quadratic, then `sfntVersion`, `maxp` and `loca` are rewritten |
| 3. Em-square trick | Shrinking `unitsPerEm` from 1000 → 698 **without touching coordinates** scales every glyph up by ≈1.433×, so chancery letterforms fill Lucida's wider advances |
| 4. Exact metrics | `hmtx` advances overwritten with the recovered Lucida values |
| 5. Bold weight | Outlines radially outset from each glyph's centre, then the Lucida **Bold** width table applied |
| 6. Rename | Renamed to *RGEN Calligraphy*, honouring the GUST licence's request that derived works be renamed |

**Verified result:** advance-width RMS error of **0.077 %** (Regular) and **0.068 %** (Bold). Justified lines break in exactly the same place as the original.

> ⚠️ Step 3 is the subtle one. Applying wider advances *without* enlarging the glyphs produces correctly-spaced but visibly undersized letters floating in too much whitespace. Scale the glyphs and the advances together.

Runtime resolution order, identical in both engines:

1. `Lucida-Regular.ttf` + `Lucida-Bold.ttf` — **genuine, currently installed and active**
2. `LucidaCalligraphy-*.ttf` — same font under its alternate filename
3. `RGENCalligraphy-*.ttf` — bundled, metric-compatible standby
4. `NotoSerif-Italic` / `-BoldItalic` — guaranteed fallback, never fails

#### Ascent ratios differ sharply between candidates

Syncfusion anchors text by the **top of the line box**, ReportLab by the **baseline** (§10.4). The conversion needs `ascent / (ascent + |descent|)`, and that number is *not* stable across faces:

| Face | upem | Ascent ratio |
| :--- | ---: | ---: |
| Lucida Unicode Calligraphy | 2048 | **0.7246** |
| RGEN Calligraphy | 698 | 0.7810 |
| Noto Serif | 1000 | 0.7849 |

Hard-coding one value shifts body text by roughly **4 pt** whenever a different face wins resolution. `testimonial_pdf.dart` therefore parses the `hhea` table of whichever font actually loaded:

```dart
calligraphyAscentRatio = _ascentRatioOf(calligRegularBytes, 0.7800);
```

**Never** replace that call with a literal.

#### Validating a newly installed face

Genuine Lucida was confirmed against the reference document before being trusted:

```
advance-width RMS error   0.0001 %   (Regular and Bold)
row-ink profile corr.     0.9999
mean abs pixel diff       2.74 / 255
```

The residual pixel difference is entirely attributable to **typos in the source document** that RGEN silently corrects: `Díst` → `Dist`, `actívity` → `activity` (both use í, i-acute), `(o2)` → `(02)` (letter o for digit zero), and a stray space in `knowledge ,`.

That comparison also exposed a real bug: the body block justifies to **x = 794.05**, not the 792.50 originally estimated. Correcting the constant in both engines cut the mean pixel difference from 10.07 to 2.74 and lifted column-ink correlation from 0.66 to 0.93. **Measure against the source; do not estimate.**

`calligraphy_source()` reports the active face; CI prints it on every run.

```bash
python3 tools/build_calligraphy_font.py   # reproducible rebuild
```

See `assets/fonts/RGENCalligraphy-LICENSE.md` for full provenance.

### 10.7 The Shared CSV Contract

`TestimonialModel.csvColumns` (Dart) and `CSV_COLUMNS` (Python) are the same 13 keys in the same order, so **one spreadsheet drives both platforms**:

```
name, sd_of, vill, po, ps, dist, held_on, issue_date,
registration_no, roll, session, ref_no, course_duration
```

Both readers strip the UTF-8 BOM, tolerate any column order, ignore unknown columns, skip rows with a blank `name`, and fall back to defaults for anything omitted.

### 10.8 Automated Visual Verification

`.github/workflows/verify-testimonial.yml` is the review loop for anyone developing without a local Python or Flutter toolchain. On every relevant push it:

1. Validates that `testimonial_template.pdf` exists, is >50 KB and starts with `%PDF-`.
2. Prints which calligraphic face resolved.
3. Renders one single testimonial plus the full CSV batch.
4. Asserts every page is exactly **842 × 595 pt** and contains the expected strings (`Testimonial`, the institute name, `Principal`).
5. Rasterises each page to PNG at 120 dpi.
6. Uploads PDFs **and** previews as the `Testimonial-Samples` artifact.

Download that artifact from the **Actions** tab to review real output on a phone, with nothing installed locally.

### 10.9 Checklist for the Next Document

- [ ] Extract geometry from the reference PDF (§10.1) rather than estimating it.
- [ ] Build a **text-free** base canvas under `tools/` (§10.2).
- [ ] Write `modules/<doc>_engine.py` with a shared baseline table and a `FIELD_ORDER` list.
- [ ] Write `android_app/lib/services/<doc>_pdf.dart` using the *same* numbers plus `_top()` conversion.
- [ ] Add `<doc>_model.dart` exposing `csvColumns` identical to Python's `CSV_COLUMNS`.
- [ ] Add the form screen, the bulk CSV screen, and two cards on `home_screen.dart`.
- [ ] Register every new asset in `android_app/pubspec.yaml`.
- [ ] Wire the CLI menu, a `batch_<doc>.py`, and `.gitignore` output rules.
- [ ] Extend the verification workflow to render and assert the new document.
- [ ] Document the field table in `README.md`.
