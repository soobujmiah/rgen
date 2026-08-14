"""
Class Routine PDF Generation Engine
Generates official Rabeya Education Family Class Routine with custom publishing date.
"""

import contextlib
import os
import shutil
import warnings
from typing import Optional

from reportlab.lib.colors import HexColor
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas

from .pdf_compose import merge_overlay_onto, validate_template

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS_DIR = os.path.join(BASE_DIR, "assets")
FONTS_DIR = os.path.join(ASSETS_DIR, "fonts")
TEMPLATE_PDF = os.path.join(ASSETS_DIR, "routine_template.pdf")

# Overlay canvas size.  NOTE: the routine template is 841x595 pt while
# the certificate/testimonial templates are 842x595 pt - this is not a
# typo.  `validate_template` enforces the match before anything renders.
PAGE_WIDTH = 841.0
PAGE_HEIGHT = 595.0

_FONTS_REGISTERED = False


def register_fonts():
    global _FONTS_REGISTERED
    if _FONTS_REGISTERED:
        return

    font_path_regular = os.path.join(FONTS_DIR, "NotoSerif-Regular.ttf")
    font_path_bold = os.path.join(FONTS_DIR, "NotoSerif-Bold.ttf")

    missing = [path for path in (font_path_regular, font_path_bold) if not os.path.exists(path)]

    if os.path.exists(font_path_regular):
        try:
            pdfmetrics.registerFont(TTFont("NotoSerif-Regular", font_path_regular))
        except Exception as exc:
            warnings.warn(
                f"Could not register font 'NotoSerif-Regular' from "
                f"{font_path_regular}: {exc} - the publishing date will "
                f"render with a substituted typeface",
                RuntimeWarning,
                stacklevel=2,
            )
    if os.path.exists(font_path_bold):
        try:
            pdfmetrics.registerFont(TTFont("NotoSerif-Bold", font_path_bold))
        except Exception as exc:
            warnings.warn(
                f"Could not register font 'NotoSerif-Bold' from {font_path_bold}: {exc}",
                RuntimeWarning,
                stacklevel=2,
            )

    if missing:
        raise FileNotFoundError("Required font file(s) not found:\n  " + "\n  ".join(missing))

    _FONTS_REGISTERED = True


# Candidate roots searched in order when auto-exporting to a phone /
# shared storage.  `RGEN_EXPORT_ROOT` (optional) is tried first so
# desktop and Termux users can redirect exports anywhere.
DEVICE_EXPORT_ROOTS = [
    "/sdcard/Documents/rgen",
    "/sdcard/documents/rgen",
    "/sdcard/Documents/routine",
    "/storage/emulated/0/Documents/rgen",
    os.path.expanduser("~/storage/shared/Documents/rgen"),
    "/sdcard/Download/rgen",
    os.path.expanduser("~/storage/downloads/rgen"),
]


def export_to_device_storage(
    pdf_path: str,
    subfolder: str = "routines",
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
        target_dir = (
            os.path.join(root, subfolder) if subfolder and not root.endswith("routine") else root
        )
        try:
            os.makedirs(target_dir, exist_ok=True)
            dest_file = os.path.join(target_dir, filename)
            shutil.copy2(pdf_path, dest_file)
            return dest_file
        except Exception:
            continue

    return None


def generate_routine(
    publishing_date: str, output_path: str, template_path: str = TEMPLATE_PDF
) -> str:
    """
    Generates a class routine PDF with the specified publishing date.

    :param publishing_date: Date string (e.g. '06/08/2026' or '15-08-2026')
    :param output_path: Destination path for the generated PDF
    :param template_path: Path to the base routine template PDF
    :return: Absolute path of the generated PDF file
    """
    register_fonts()

    validate_template(template_path, expected_size=(PAGE_WIDTH, PAGE_HEIGHT))

    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    temp_overlay_path = output_path + ".tmp.overlay.pdf"

    # 1. Create transparent overlay canvas
    c = canvas.Canvas(temp_overlay_path, pagesize=(PAGE_WIDTH, PAGE_HEIGHT))
    c.setFont("NotoSerif-Regular", 16)
    c.setFillColor(HexColor("#000000"))

    clean_date = str(publishing_date).strip()
    if clean_date:
        date_text = f"Publishing Date: {clean_date}"
    else:
        date_text = "Publishing Date: ------------------"

    # Baseline at y = 595.0 - 151.88 = 443.12, right aligned at x = 803.0
    c.drawRightString(803.0, 443.12, date_text)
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
