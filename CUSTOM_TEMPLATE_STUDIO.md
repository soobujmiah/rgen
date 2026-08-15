# RGEN Pro — Custom Template Studio

RGEN Pro 2.0 adds a fully offline custom-document system to the Android app. It preserves imported vector PDF pages, supports high-resolution scans and builds reusable data-driven templates directly on the phone.

## Create a template

Open **RGEN Pro → Custom Template Studio** and choose one of:

- **Import PDF / images** — one multi-page PDF or one/more PNG/JPG/WEBP pages.
- **Scan document** — automatic edge detection, perspective correction, crop and enhancement with multi-page camera capture.
- **Blank A4** — portrait or landscape.
- **Import `.rgen`** — restore a portable normal or AES-256 password-protected template package.

Original files are copied into app-controlled storage and never overwritten.

## Professional editor

The editor uses normalized page coordinates, so field placement stays consistent between the phone canvas and PDF output. It includes:

- drag, resize, rotation, opacity, lock/hide;
- grid, center guides, snapping and zoom/pan mode;
- undo/redo, layers, bring-forward/send-back;
- multi-page navigation, reordering, blank/image page insertion;
- English + Bengali offline OCR (`eng+ben` Tesseract models bundled in the APK);
- text, multi-line text, date, serial, image/logo, photo, signature/stamp,
  checkbox, QR code, Code 128 barcode, line, rectangle and ellipse fields;
- Noto Sans, Noto Serif, Bengali and calligraphic fonts plus imported TTF/OTF;
- auto-fit typography, alignment, style, colors and formula patterns.

## Data and formulas

Every editable element has a **data key**, for example `student_name`, `roll` or `issue_date`. A pattern may combine keys:

```text
Ref: {registration_no} / {roll}
```

Serial fields have separate prefix, suffix, start, increment and minimum-digit controls. For example prefix `SL- `, start `1` and four digits produces:

```text
SL- 0001
SL- 0002
SL- 0014
```

## Generate

- **Single mode:** complete the automatically generated form and preview/save/share the PDF.
- **Batch mode:** import CSV or XLSX, map spreadsheet columns to template fields and generate all records. Individual PDFs and a ZIP archive are saved.
- Existing Preview tools export every page as PNG or JPG at 150, 200 or 300 DPI.

PDF backgrounds remain vector. New text and shapes are vector and fonts are embedded. Scanned/image backgrounds retain their original bytes until final PDF creation.

## Privacy

Template design, OCR, scanning and rendering run on-device. No document, signature, spreadsheet or OCR text is uploaded. Portable `.rgen` packages may optionally be encrypted with PBKDF2-HMAC-SHA256 key derivation and AES-256-GCM authenticated encryption.

## Android requirements

The Pro scanner requires Android 7.0 / API 24 or later. The current CI APK uses test signing; uninstall an older test-signed APK if Android reports a signature mismatch during installation.
