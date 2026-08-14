"""
Certificate Generation Engine
Generates high-precision Bangladesh Internship Completion Certificates matching official layout.
"""

import contextlib
import os
import shutil
import warnings
from typing import Optional

from reportlab.lib.colors import HexColor
from reportlab.lib.enums import TA_JUSTIFY
from reportlab.lib.styles import ParagraphStyle
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas
from reportlab.platypus import Paragraph

from .pdf_compose import merge_overlay_onto, validate_template

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS_DIR = os.path.join(BASE_DIR, "assets")
FONTS_DIR = os.path.join(ASSETS_DIR, "fonts")
TEMPLATE_PDF = os.path.join(ASSETS_DIR, "certificate_template.pdf")

# Overlay canvas size.  Must match assets/certificate_template.pdf
# exactly - `validate_template` enforces this before anything renders.
PAGE_WIDTH = 842.0
PAGE_HEIGHT = 595.0

_FONTS_REGISTERED = False


def register_fonts():
    global _FONTS_REGISTERED
    if _FONTS_REGISTERED:
        return

    font_files = {
        "NotoSerif-Regular": os.path.join(FONTS_DIR, "NotoSerif-Regular.ttf"),
        "NotoSerif-Bold": os.path.join(FONTS_DIR, "NotoSerif-Bold.ttf"),
        "NotoSerif-Italic": os.path.join(FONTS_DIR, "NotoSerif-Italic.ttf"),
        "NotoSerif-BoldItalic": os.path.join(FONTS_DIR, "NotoSerif-BoldItalic.ttf"),
        "NotoSans-Regular": os.path.join(FONTS_DIR, "NotoSans-Regular.ttf"),
        "NotoSans-Bold": os.path.join(FONTS_DIR, "NotoSans-Bold.ttf"),
        "NotoSans-Italic": os.path.join(FONTS_DIR, "NotoSans-Italic.ttf"),
        "NotoSans-BoldItalic": os.path.join(FONTS_DIR, "NotoSans-BoldItalic.ttf"),
    }

    missing = [path for path in font_files.values() if not os.path.exists(path)]

    for font_name, font_path in font_files.items():
        if not os.path.exists(font_path):
            continue
        try:
            pdfmetrics.registerFont(TTFont(font_name, font_path))
        except Exception as exc:
            # Never render silently in the wrong face: a registration
            # failure here means the certificate body would fall back to
            # Helvetica, which destroys the layout fidelity.
            warnings.warn(
                f"Could not register font {font_name!r} from {font_path}: "
                f"{exc} - the document will render with a substituted "
                f"typeface",
                RuntimeWarning,
                stacklevel=2,
            )

    if missing:
        raise FileNotFoundError("Required font file(s) not found:\n  " + "\n  ".join(missing))

    pdfmetrics.registerFontFamily(
        "NotoSerif-Regular",
        normal="NotoSerif-Regular",
        bold="NotoSerif-Bold",
        italic="NotoSerif-Italic",
        boldItalic="NotoSerif-BoldItalic",
    )
    pdfmetrics.registerFontFamily(
        "NotoSans-Regular",
        normal="NotoSans-Regular",
        bold="NotoSans-Bold",
        italic="NotoSans-Italic",
        boldItalic="NotoSans-BoldItalic",
    )
    _FONTS_REGISTERED = True


# Candidate roots searched in order when auto-exporting to a phone /
# shared storage.  `RGEN_EXPORT_ROOT` (optional) is tried first so
# desktop and Termux users can redirect exports anywhere, e.g.
#   RGEN_EXPORT_ROOT="$HOME/Documents" python3 main.py
DEVICE_EXPORT_ROOTS = [
    "/sdcard/Documents/rgen",
    "/sdcard/documents/rgen",
    "/storage/emulated/0/Documents/rgen",
    "/storage/emulated/0/documents/rgen",
    os.path.expanduser("~/storage/shared/Documents/rgen"),
    "/sdcard/Download/rgen",
    os.path.expanduser("~/storage/downloads/rgen"),
]


def export_to_device_storage(
    pdf_path: str,
    subfolder: str = "certificates",
    custom_filename: Optional[str] = None,
) -> Optional[str]:
    """
    Automatically copies generated PDF to Android phone storage (Documents/rgen/<subfolder>/).
    Returns the destination path, or None when no candidate root is writable.
    """
    filename = custom_filename or os.path.basename(pdf_path)

    roots = list(DEVICE_EXPORT_ROOTS)
    env_root = os.environ.get("RGEN_EXPORT_ROOT", "").strip()
    if env_root:
        roots.insert(0, env_root)

    for root in roots:
        target_dir = os.path.join(root, subfolder) if subfolder else root
        try:
            os.makedirs(target_dir, exist_ok=True)
            dest_file = os.path.join(target_dir, filename)
            shutil.copy2(pdf_path, dest_file)
            return dest_file
        except Exception:
            continue

    return None


def generate_certificate(data: dict, output_path: str, template_path: str = TEMPLATE_PDF) -> str:
    """
    Generate a certificate PDF using the pristine vector template and exact typography.
    """
    register_fonts()

    validate_template(template_path, expected_size=(PAGE_WIDTH, PAGE_HEIGHT))

    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    temp_overlay_path = output_path + ".tmp.overlay.pdf"

    # 1. Create transparent overlay canvas
    c = canvas.Canvas(temp_overlay_path, pagesize=(PAGE_WIDTH, PAGE_HEIGHT))

    # --- SL NO (Top Left) ---
    sl_val = str(data.get("sl_no", "")).strip()
    c.setFont("NotoSans-Bold", 12)
    c.setFillColor(HexColor("#000000"))
    if sl_val:
        c.drawString(39.55, PAGE_HEIGHT - 148.5, f"SL NO: {sl_val}")
    else:
        c.drawString(39.55, PAGE_HEIGHT - 148.5, "SL NO:")

    # --- Date (Top Right) ---
    date_val = str(data.get("date", "")).strip()
    c.setFont("NotoSans-BoldItalic", 12)
    c.setFillColor(HexColor("#000000"))
    if date_val:
        c.drawRightString(750.0, PAGE_HEIGHT - 132.0, f"Date: {date_val}")
    else:
        c.drawRightString(750.0, PAGE_HEIGHT - 132.0, "Date:--------------------")

    # --- Dynamic Body Paragraph ---
    student_name = data.get("student_name", "").strip()
    father_name = data.get("father_name", "").strip()
    mother_name = data.get("mother_name", "").strip()
    reg_no = str(data.get("reg_no", "")).strip()
    roll_no = str(data.get("roll_no", "")).strip()
    session = str(data.get("session", "")).strip()
    institute_name = data.get("institute_name", "").strip()
    course_name = data.get("course_name", "").strip()
    held_date = data.get("held_date", "NOVEMBER-2023").strip()

    period_text = data.get("period_text", "03 (Three) Months.").strip()
    if not period_text.endswith("."):
        period_text += "."

    p_style = ParagraphStyle(
        "CertBody",
        fontName="NotoSerif-Regular",
        fontSize=12,
        leading=20.45,
        textColor=HexColor("#000000"),
        alignment=TA_JUSTIFY,
        firstLineIndent=34.3,
    )

    html_text = (
        f'<font name="NotoSerif-Italic">This is to Certify that </font>'
        f'<font name="NotoSerif-BoldItalic">{student_name}</font>'
        f'<font name="NotoSerif-Italic">, Father’s Name: </font>'  # noqa: RUF001 (document text uses U+2019 by design)
        f'<font name="NotoSerif-BoldItalic">{father_name}</font>'
        f'<font name="NotoSerif-Italic">, Mother\'s Name: </font>'
        f'<font name="NotoSerif-BoldItalic">{mother_name}</font>'
        f'<font name="NotoSerif-Italic">, Reg No: </font>'
        f'<font name="NotoSerif-BoldItalic">{reg_no}</font>'
        f'<font name="NotoSerif-Italic">. Roll No: </font>'
        f'<font name="NotoSerif-BoldItalic">{roll_no}</font>'
        f'<font name="NotoSerif-Italic">, Session: </font>'
        f'<font name="NotoSerif-BoldItalic">{session}</font>'
        f'<font name="NotoSerif-Italic">, from Institute of </font>'
        f'<font name="NotoSerif-BoldItalic">{institute_name}</font>'
        f'<font name="NotoSerif-Italic">. He/She has final year of </font>'
        f'<font name="NotoSerif-BoldItalic">{course_name}</font>'
        f'<font name="NotoSerif-Italic"> held of {held_date} under the state Bangladesh Nursing & Midwifery Council. Completed his/her Scheduled in internship following Department/Ward for a period of </font>'
        f'<font name="NotoSerif-BoldItalic">{period_text}</font>'
    )

    p = Paragraph(html_text, p_style)
    avail_w = 804.1 - 39.55  # 764.55 pt
    _, p_h = p.wrap(avail_w, 200)
    p.drawOn(c, 39.55, PAGE_HEIGHT - 186.0 - p_h + 12.0)

    # --- Table Dynamic Data ---
    placement = data.get("placement", "Emergency, Indoor & Outdoor").strip()
    from_date = data.get("from_date", "03-11-2025").strip()
    to_date = data.get("to_date", "02-02-2026").strip()
    total_months = data.get("total_months", "03 (Three)").strip()

    c.setFont("NotoSans-Regular", 11)
    c.setFillColor(HexColor("#000000"))
    c.drawString(40.0, PAGE_HEIGHT - 321.0, placement)
    c.drawString(220.4, PAGE_HEIGHT - 321.0, from_date)
    c.drawString(317.3, PAGE_HEIGHT - 321.0, to_date)
    c.drawString(414.2, PAGE_HEIGHT - 321.0, total_months)

    # --- Rating Checkbox Tick ---
    rating = str(data.get("rating", "")).lower().strip()
    if rating:
        c.setStrokeColor(HexColor("#000000"))
        c.setLineWidth(1.3)
        if "good" in rating and "very" not in rating:
            c.line(277.5, PAGE_HEIGHT - 384.5, 279.5, PAGE_HEIGHT - 387.5)
            c.line(279.5, PAGE_HEIGHT - 387.5, 284.0, PAGE_HEIGHT - 380.0)
        elif "very" in rating:
            c.line(337.0, PAGE_HEIGHT - 384.5, 339.0, PAGE_HEIGHT - 387.5)
            c.line(339.0, PAGE_HEIGHT - 387.5, 343.5, PAGE_HEIGHT - 380.0)
        elif "excellent" in rating:
            c.line(425.5, PAGE_HEIGHT - 384.5, 427.5, PAGE_HEIGHT - 387.5)
            c.line(427.5, PAGE_HEIGHT - 387.5, 432.0, PAGE_HEIGHT - 380.0)

    c.save()

    # 2. Merge overlay onto pristine template PDF (pypdf-7-proof pattern,
    #    shared with the other engines via modules/pdf_compose.py)
    try:
        merge_overlay_onto(template_path, temp_overlay_path, output_path)
    finally:
        # The overlay is never part of the output; a missing file is fine.
        with contextlib.suppress(OSError):
            os.remove(temp_overlay_path)

    return os.path.abspath(output_path)
