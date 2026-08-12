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
9. [Troubleshooting & Common Pitfalls](#9-troubleshooting--common-pitfalls)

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
│       └── build-apk.yml            # CI/CD: Auto-builds release APK on git push
├── assets/                          # Core assets used by Python engine
│   ├── fonts/                       # Noto Serif & Noto Sans TTF fonts
│   ├── images/                      # Emblem, watermark, border, doctor signatures
│   ├── certificate_template.pdf     # Pristine base certificate template (343 KB)
│   └── routine_template.pdf         # Pristine base routine template (196 KB)
├── modules/
│   ├── certificate_engine.py        # Python certificate generator module
│   └── routine_engine.py            # Python routine generator module
├── output/
│   ├── certificates/                # Local output directory for certificates
│   └── routines/                    # Local output directory for routines
├── android_app/                     # Complete Flutter Android native project
│   ├── android/                     # Native Gradle & Android Manifest
│   │   ├── app/build.gradle         # Configured with compileSdk 35, targetSdk 35
│   │   ├── build.gradle             # Subproject compileSdk enforcement
│   │   └── gradle/wrapper/          # Gradle 8.7 distribution
│   ├── assets/                      # Assets mirrored for Android bundle
│   ├── lib/
│   │   ├── models/                  # Certificate & Routine data models
│   │   ├── screens/                 # UI screens (Home, Forms, Preview, CSV)
│   │   ├── services/                # Syncfusion PDF generation & storage
│   │   └── main.dart                # Flutter app entry point
│   └── pubspec.yaml                 # Flutter dependencies & asset registrations
├── main.py                          # Master CLI interactive selection menu
├── batch_certificate.py             # Dedicated bulk CSV certificate generator
├── bulk_students_example.csv        # Ready-to-use sample CSV with 12 records
├── students_template.csv            # Template CSV with 5 sample rows
├── empty_template.csv               # Blank CSV template for data entry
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
    
    # Merge overlay with template
    reader_tpl = pypdf.PdfReader(TEMPLATE_PDF)
    reader_ovr = pypdf.PdfReader(temp_overlay)
    writer = pypdf.PdfWriter()
    
    page = reader_tpl.pages[0]
    page.merge_page(reader_ovr.pages[0])
    writer.add_page(page)
    
    with open(output_path, "wb") as f:
        writer.write(f)
        
    if os.path.exists(temp_overlay):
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
           'student_name': get_input("Enter Student Name"),
           'roll_no': get_input("Enter Roll Number"),
           'exam_date': get_input("Enter Exam Date", default="20-09-2026"),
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

The workflow `.github/workflows/build-apk.yml` triggers on every `git push` to `main`:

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

## 9. Troubleshooting & Common Pitfalls

| Problem | Cause | Solution |
| :--- | :--- | :--- |
| **`AAPT: error: resource android:attr/lStar not found`** | A subproject plugin is compiling with SDK < 31 | In `android_app/android/build.gradle`, add the `subprojects` block forcing `compileSdk = 35`. |
| **`Incompatible version of Kotlin`** | Kotlin version in `settings.gradle` is < 2.0.0 | Update `id "org.jetbrains.kotlin.android" version "2.1.0"` in `android_app/android/settings.gradle`. |
| **`Permission denied: /sdcard/Documents/rgen`** | Termux storage permission not granted | Run `termux-setup-storage` in Termux and tap **Allow**. |
| **`No named parameter with name 'width' in Positioned`** | `pw.Positioned` in Flutter PDF does not accept width | Wrap child in `pw.SizedBox(width: ..., child: ...)` instead. |
| **`Black background in PDF`** | Trying to redraw opaque image mask | Use `syncfusion_flutter_pdf` with pristine vector template `assets/certificate_template.pdf`. |
