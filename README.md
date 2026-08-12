# 🎓 RGEN - Unified Document Generator
### All-in-One CLI Studio for Certificates & Class Routines (Termux & Linux)

**RGEN** is a fast, offline, high-precision command-line document studio that allows you to select and generate both **Internship Completion Certificates** and **Class Routines** from a single repository.

Optimized for **Android Termux** and **Linux (Ubuntu, Debian, Kali, Arch, etc.)**, it automatically exports all generated PDF files directly to your phone's storage (`/sdcard/Documents/rgen/`).

---

## 🌟 Available Tools Inside RGEN

1. 📜 **Internship Completion Certificate (Single Mode):** Step-by-step interactive CLI prompt to create pixel-perfect medical/paramedic certificates with 100% exact design, emblems, watermark, and doctor signatures.
2. 📊 **Bulk Certificates from CSV (Batch Mode):** Generate dozens or hundreds of student certificates in 1 second using spreadsheet/CSV files.
3. 📅 **Class Routine Generator:** Instantly update and generate the official **Rabeya Education Family Class Routine** by entering any custom Publishing Date.

---

## 📁 Repository Structure

```text
rgen/
├── assets/
│   ├── fonts/                   # Official TrueType fonts (Noto Serif & Noto Sans)
│   ├── images/                  # Bangladesh emblem, watermark, border, signatures
│   ├── certificate_template.pdf # Base vector template for certificates
│   └── routine_template.pdf     # Base vector template for class routines
├── modules/
│   ├── certificate_engine.py    # Core certificate rendering engine
│   └── routine_engine.py        # Core routine rendering engine
├── output/
│   ├── certificates/            # Local folder for generated certificates
│   └── routines/                # Local folder for generated routines
├── main.py                      # Master interactive CLI selection menu
├── batch_certificate.py         # Dedicated CSV bulk certificate generator
├── bulk_students_example.csv    # Example CSV with 12 complete student records
├── students_template.csv        # Template CSV with 5 sample rows
├── empty_template.csv           # Blank CSV template for data entry
├── setup.sh                     # One-click automated setup script
├── run.sh                       # Quick launcher script
├── requirements.txt             # Python dependencies
├── .gitignore                   # Git ignore configuration
└── README.md                    # Documentation
```

---

## 🚀 Installation Guide

### 1. Android Termux Setup

Open Termux and run:

```bash
# 1. Install prerequisites
pkg update -y && pkg install -y git python python-pip clang libjpeg-turbo libpng freetype

# 2. Clone your private RGEN repository
git clone https://github.com/soobujmiah/rgen.git

# 3. Enter directory and run setup
cd rgen
bash setup.sh

# 4. Launch the generator
python main.py
# or: ./run.sh
```

---

### 2. Linux Setup (Ubuntu / Debian / Kali / Arch / Fedora)

Open terminal and run:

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

## 📖 How to Use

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

Select an option (1/2/3/4/0): 
```

### Option 1: Internship Certificate
Select `1` to enter student information field-by-field. The tool verifies with an in-terminal summary and generates the certificate immediately.

### Option 2: Bulk CSV Certificates
Select `2` or run `python3 batch_certificate.py bulk_students_example.csv` to generate certificates for all students listed in a CSV file.

### Option 3: Class Routine
Select `3` and enter the new publishing date (e.g. `15/08/2026`). The routine PDF will be generated in under 0.2 seconds.

---

## 📱 Automatic Export to Phone Storage

When running on Android Termux, generated files are automatically saved to your phone's Documents directory:
- **Certificates:** `/sdcard/Documents/rgen/certificates/`
- **Class Routines:** `/sdcard/Documents/rgen/routines/`

*(Easily accessible in your phone's default File Manager ➔ Documents ➔ rgen)*

---

## 📄 License

Open-source under the MIT License.
