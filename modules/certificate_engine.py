"""
Certificate Generation Engine
Generates high-precision Bangladesh Internship Completion Certificates matching official layout.
"""

import os
import shutil
import pypdf
from reportlab.pdfgen import canvas
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib.colors import HexColor
from reportlab.platypus import Paragraph
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.enums import TA_JUSTIFY

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS_DIR = os.path.join(BASE_DIR, "assets")
FONTS_DIR = os.path.join(ASSETS_DIR, "fonts")
TEMPLATE_PDF = os.path.join(ASSETS_DIR, "certificate_template.pdf")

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
    
    for font_name, font_path in font_files.items():
        if os.path.exists(font_path):
            try:
                pdfmetrics.registerFont(TTFont(font_name, font_path))
            except Exception:
                pass
        else:
            raise FileNotFoundError(f"Required font not found: {font_path}")
            
    pdfmetrics.registerFontFamily(
        "NotoSerif-Regular",
        normal="NotoSerif-Regular",
        bold="NotoSerif-Bold",
        italic="NotoSerif-Italic",
        boldItalic="NotoSerif-BoldItalic"
    )
    pdfmetrics.registerFontFamily(
        "NotoSans-Regular",
        normal="NotoSans-Regular",
        bold="NotoSans-Bold",
        italic="NotoSans-Italic",
        boldItalic="NotoSans-BoldItalic"
    )
    _FONTS_REGISTERED = True


def export_to_device_storage(pdf_path: str, subfolder: str = "certificates", custom_filename: str = None) -> str:
    """
    Automatically copies generated PDF to Android phone storage (Documents/rgen/<subfolder>/).
    """
    filename = custom_filename or os.path.basename(pdf_path)
    
    candidate_roots = [
        "/sdcard/Documents/rgen",
        "/sdcard/documents/rgen",
        "/storage/emulated/0/Documents/rgen",
        "/storage/emulated/0/documents/rgen",
        os.path.expanduser("~/storage/shared/Documents/rgen"),
        "/sdcard/Download/rgen",
        os.path.expanduser("~/storage/downloads/rgen"),
    ]
    
    for root in candidate_roots:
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
    
    if not os.path.exists(template_path):
        raise FileNotFoundError(f"Certificate template PDF not found at: {template_path}")
        
    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    temp_overlay_path = output_path + ".tmp.overlay.pdf"
    
    # 1. Create transparent overlay canvas
    c = canvas.Canvas(temp_overlay_path, pagesize=(PAGE_WIDTH, PAGE_HEIGHT))
    
    # --- SL NO (Top Left) ---
    sl_val = str(data.get('sl_no', '')).strip()
    c.setFont("NotoSans-Bold", 12)
    c.setFillColor(HexColor("#000000"))
    if sl_val:
        c.drawString(39.55, PAGE_HEIGHT - 148.5, f"SL NO: {sl_val}")
    else:
        c.drawString(39.55, PAGE_HEIGHT - 148.5, "SL NO:")
        
    # --- Date (Top Right) ---
    date_val = str(data.get('date', '')).strip()
    c.setFont("NotoSans-BoldItalic", 12)
    c.setFillColor(HexColor("#000000"))
    if date_val:
        c.drawRightString(750.0, PAGE_HEIGHT - 132.0, f"Date: {date_val}")
    else:
        c.drawRightString(750.0, PAGE_HEIGHT - 132.0, "Date:--------------------")
        
    # --- Dynamic Body Paragraph ---
    student_name = data.get('student_name', '').strip()
    father_name = data.get('father_name', '').strip()
    mother_name = data.get('mother_name', '').strip()
    reg_no = str(data.get('reg_no', '')).strip()
    roll_no = str(data.get('roll_no', '')).strip()
    session = str(data.get('session', '')).strip()
    institute_name = data.get('institute_name', '').strip()
    course_name = data.get('course_name', '').strip()
    held_date = data.get('held_date', 'NOVEMBER-2023').strip()
    
    period_text = data.get('period_text', '03 (Three) Months.').strip()
    if not period_text.endswith('.'):
        period_text += '.'
        
    styles = getSampleStyleSheet()
    p_style = ParagraphStyle(
        'CertBody',
        fontName='NotoSerif-Regular',
        fontSize=12,
        leading=20.45,
        textColor=HexColor('#000000'),
        alignment=TA_JUSTIFY,
        firstLineIndent=34.3,
    )
    
    html_text = (
        f'<font name="NotoSerif-Italic">This is to Certify that </font>'
        f'<font name="NotoSerif-BoldItalic">{student_name}</font>'
        f'<font name="NotoSerif-Italic">, Father’s Name: </font>'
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
    p_w, p_h = p.wrap(avail_w, 200)
    p.drawOn(c, 39.55, PAGE_HEIGHT - 186.0 - p_h + 12.0)
    
    # --- Table Dynamic Data ---
    placement = data.get('placement', 'Emergency, Indoor & Outdoor').strip()
    from_date = data.get('from_date', '03-11-2025').strip()
    to_date = data.get('to_date', '02-02-2026').strip()
    total_months = data.get('total_months', '03 (Three)').strip()
    
    c.setFont("NotoSans-Regular", 11)
    c.setFillColor(HexColor("#000000"))
    c.drawString(40.0, PAGE_HEIGHT - 321.0, placement)
    c.drawString(220.4, PAGE_HEIGHT - 321.0, from_date)
    c.drawString(317.3, PAGE_HEIGHT - 321.0, to_date)
    c.drawString(414.2, PAGE_HEIGHT - 321.0, total_months)
    
    # --- Rating Checkbox Tick ---
    rating = str(data.get('rating', '')).lower().strip()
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
    
    # 2. Merge overlay onto pristine template PDF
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
