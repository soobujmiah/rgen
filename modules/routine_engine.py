"""
Class Routine PDF Generation Engine
Generates official Rabeya Education Family Class Routine with custom publishing date.
"""

import os
import shutil
import pypdf
from reportlab.pdfgen import canvas
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib.colors import HexColor

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS_DIR = os.path.join(BASE_DIR, "assets")
FONTS_DIR = os.path.join(ASSETS_DIR, "fonts")
TEMPLATE_PDF = os.path.join(ASSETS_DIR, "routine_template.pdf")

PAGE_WIDTH = 841.0
PAGE_HEIGHT = 595.0

_FONTS_REGISTERED = False

def register_fonts():
    global _FONTS_REGISTERED
    if _FONTS_REGISTERED:
        return
        
    font_path_regular = os.path.join(FONTS_DIR, "NotoSerif-Regular.ttf")
    font_path_bold = os.path.join(FONTS_DIR, "NotoSerif-Bold.ttf")
    
    if os.path.exists(font_path_regular):
        pdfmetrics.registerFont(TTFont("NotoSerif-Regular", font_path_regular))
    if os.path.exists(font_path_bold):
        pdfmetrics.registerFont(TTFont("NotoSerif-Bold", font_path_bold))
        
    _FONTS_REGISTERED = True


def export_to_device_storage(pdf_path: str, subfolder: str = "routines", custom_filename: str = None) -> str:
    """
    Automatically copies generated PDF to Android phone storage (Documents/rgen/<subfolder>/).
    """
    filename = custom_filename or os.path.basename(pdf_path)
    
    candidate_roots = [
        "/sdcard/Documents/rgen",
        "/sdcard/documents/rgen",
        "/sdcard/Documents/routine",
        "/storage/emulated/0/Documents/rgen",
        os.path.expanduser("~/storage/shared/Documents/rgen"),
        "/sdcard/Download/rgen",
        os.path.expanduser("~/storage/downloads/rgen"),
    ]
    
    for root in candidate_roots:
        target_dir = os.path.join(root, subfolder) if subfolder and not root.endswith("routine") else root
        try:
            os.makedirs(target_dir, exist_ok=True)
            dest_file = os.path.join(target_dir, filename)
            shutil.copy2(pdf_path, dest_file)
            return dest_file
        except Exception:
            continue
            
    return None


def generate_routine(publishing_date: str, output_path: str, template_path: str = TEMPLATE_PDF) -> str:
    """
    Generates a class routine PDF with the specified publishing date.
    
    :param publishing_date: Date string (e.g. '06/08/2026' or '15-08-2026')
    :param output_path: Destination path for the generated PDF
    :param template_path: Path to the base routine template PDF
    :return: Absolute path of the generated PDF file
    """
    register_fonts()
    
    if not os.path.exists(template_path):
        raise FileNotFoundError(f"Routine template PDF not found at: {template_path}")
        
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
    
    # 2. Merge overlay onto pristine vector template PDF
    try:
        reader_tpl = pypdf.PdfReader(template_path)
        reader_ovr = pypdf.PdfReader(temp_overlay_path)
        writer = pypdf.PdfWriter()
        
        page = reader_tpl.pages[0]
        page.merge_page(reader_ovr.pages[0])
        writer.add_page(page)
        
        with open(output_path, "wb") as f:
            writer.write(f)
    finally:
        if os.path.exists(temp_overlay_path):
            try:
                os.remove(temp_overlay_path)
            except Exception:
                pass
                
    return os.path.abspath(output_path)
