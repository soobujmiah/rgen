# 🎓 RGEN - Unified Document Studio
### All-in-One Certificate & Class Routine Generator (Android App + Termux & Linux CLI)

**RGEN** is an ultra-fast, high-precision document generation studio designed to generate official **Internship Completion Certificates** and **Class Routines** with 100% vector design fidelity, original typography, watermarks, emblems, and doctor signatures.

This repository contains **BOTH**:
1. 📱 **Native Android Mobile App (`android_app/`):** Full touch GUI with live PDF preview, form validation, direct WhatsApp/Messenger sharing, printing, and automatic storage export.
2. 💻 **Python CLI Tool (`main.py`):** Ultra-fast, lightweight terminal program for Android Termux and Linux.

---

## 🌟 Available Tools

1. 📜 **Internship Completion Certificate:** Single student step-by-step creation with exact government emblem, watermark, table formatting, and signatures.
2. 📊 **Bulk CSV Batch Generator:** Generate dozens or hundreds of certificates at once in 1 second from a single spreadsheet/CSV file.
3. 📅 **Class Routine Generator:** Update publishing date and generate the official Rabeya Education Family Class Routine PDF instantly.

---

## 📁 Repository Structure

```text
rgen/
├── .github/
│   └── workflows/
│       └── build-apk.yml        # GitHub Actions workflow that auto-builds release APK
├── android_app/                 # Native Android Flutter Mobile App
│   ├── android/                 # Native Gradle & Android Manifest
│   ├── lib/                     # Flutter UI, forms, live preview, PDF engines
│   │   ├── main.dart
│   │   ├── models/
│   │   ├── screens/
│   │   └── services/
│   ├── assets/                  # Bundled vector templates & TTF fonts
│   └── pubspec.yaml
├── assets/
│   ├── fonts/                   # Official TrueType fonts (Noto Serif & Noto Sans)
│   ├── images/                  # Emblems, watermarks, signatures
│   ├── certificate_template.pdf # Vector base certificate template
│   └── routine_template.pdf     # Vector base routine template
├── modules/
│   ├── certificate_engine.py    # Python certificate PDF engine
│   └── routine_engine.py        # Python routine PDF engine
├── output/
│   ├── certificates/            # Local certificate output folder
│   └── routines/                # Local routine output folder
├── main.py                      # Master interactive CLI selection menu
├── batch_certificate.py         # Dedicated CSV bulk certificate generator
├── bulk_students_example.csv    # Example CSV with 12 complete student records
├── students_template.csv        # Template CSV with 5 sample rows
├── empty_template.csv           # Blank CSV template for data entry
├── setup.sh                     # One-click automated setup script for Termux & Linux
├── run.sh                       # Quick launcher script
├── requirements.txt             # Python dependencies
├── DEVELOPER_GUIDE.md           # 🛠️ Complete technical guide for developers
├── .gitignore                   # Git ignore rules
└── README.md                    # User manual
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
║         1. Internship Certificate | 2. Class Routine              ║
║                 (Termux & Linux Terminal Edition)                 ║
╚═══════════════════════════════════════════════════════════════════╝

What would you like to generate?

 [1] Internship Completion Certificate (Step-by-Step Single Mode)
 [2] Bulk Certificates from CSV (Batch Generation)
 [3] Class Routine (Update Publishing Date)
 [4] Create/Reset Sample CSV Template Files
 [0] Exit
```

---

## 💾 Phone Storage Auto-Export Locations

All generated PDF files (from both the Android App and Termux CLI) are automatically saved to your phone's internal storage:
- **Certificates:** `/sdcard/Documents/rgen/certificates/`
- **Class Routines:** `/sdcard/Documents/rgen/routines/`

*(Accessible directly in your phone's default File Manager ➔ Documents ➔ rgen)*

---

## 🛠️ Adding New Tools & Extending the App

Want to add new document templates (e.g. Admit Card, Marks Sheet, ID Card)?  
👉 Read the **[DEVELOPER_GUIDE.md](DEVELOPER_GUIDE.md)** for a complete step-by-step tutorial with code boilerplates for both Python and Flutter!

---

## 📄 License

Open-source under the MIT License.
