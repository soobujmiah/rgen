#!/usr/bin/env python3
"""
====================================================================
 RGEN - Testimonial Generation Engine
====================================================================
Generates the official **Rabeya Community Paramedic Institute (RCPI)
Testimonial** in A4 landscape (842 x 595 pt) with 100% vector fidelity
to the reference document.

Design notes
------------
* The base canvas (`assets/testimonial_template.pdf`) carries only the
  gold border and the institutional seal. Every glyph on the page is
  drawn here, so this module is the single source of truth for
  typography, colours and coordinates.

* Coordinates below were recovered from the reference PDF by composing
  its content-stream transformation matrices. They are expressed as
  *baseline* positions in top-down space (`Y_TOP`), which is how the
  reference document was authored. `_y()` converts to ReportLab's
  bottom-up space so the numbers stay readable and auditable.

* The body is rendered as an inline flow of styled runs (regular /
  bold) rather than a single string, exactly mirroring the reference,
  which alternates Lucida Calligraphy Regular for prose and Bold for
  the student's data.

Editable fields (14)
--------------------
    name, sd_of, vill, po, ps, dist, held_on,
    issue_date, registration_no, roll, session,
    ref_no, course_duration, sl_no

Public API
----------
    generate_testimonial(data: dict, output_path: str) -> str
    export_to_device_storage(pdf_path, subfolder, custom_filename) -> str|None
    DEFAULTS: dict
    FIELD_ORDER: list[tuple[key, label, default, required]]
====================================================================
"""

import contextlib
import os
import re
import shutil
import warnings

from reportlab.lib.colors import Color
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas

from .pdf_compose import merge_overlay_onto, validate_template

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS_DIR = os.path.join(BASE_DIR, "assets")
FONTS_DIR = os.path.join(ASSETS_DIR, "fonts")
TEMPLATE_PDF = os.path.join(ASSETS_DIR, "testimonial_template.pdf")

PAGE_WIDTH = 842.0
PAGE_HEIGHT = 595.0

# --------------------------------------------------------------------
# Colour palette (sampled from the reference document)
# --------------------------------------------------------------------
CYAN_HEADER = Color(0.0078, 0.6471, 0.8902)  # institute name / "Testimonial"
INK = Color(0.2118, 0.2118, 0.2392)  # body charcoal
BLACK = Color(0.0, 0.0, 0.0)  # meta block (right column)
LINK_BLUE = Color(0.0, 0.0, 1.0)  # email hyperlink

# --------------------------------------------------------------------
# Font registration
#
# The reference document uses Lucida Calligraphy (Regular + Bold),
# a proprietary Microsoft typeface that cannot be redistributed. If the
# real TTFs are dropped into assets/fonts/ they are used verbatim for a
# pixel-identical result. Otherwise we fall back through a list of
# open-licence calligraphic substitutes, and finally to NotoSerif so the
# tool NEVER hard-fails on a missing font.
# --------------------------------------------------------------------
CALLIGRAPHY_CANDIDATES = [
    # (regular filename, bold filename) - highest fidelity first
    #
    # 1. The genuine Lucida Unicode Calligraphy faces. These are the exact
    #    typefaces embedded in the reference document (v1.67, upem 2048),
    #    verified to reproduce its advance widths to within 0.0001%.
    #    Licensed to the operator; see assets/fonts/FONTS.md.
    ("Lucida-Regular.ttf", "Lucida-Bold.ttf"),
    ("LucidaCalligraphy-Regular.ttf", "LucidaCalligraphy-Bold.ttf"),
    ("lucida-calligraphy.ttf", "lucida-calligraphy-bold.ttf"),
    ("LCALLIG.TTF", "LCALLIGB.TTF"),
    #
    # 2. RGEN Calligraphy - bundled, redistributable, metric-compatible.
    #    Chancery outlines from TeX Gyre Chorus (GUST Font License) with
    #    the advance widths recovered from the reference document, so every
    #    line occupies the same space as the original to within 0.1%.
    #    Used automatically wherever the licensed faces are unavailable.
    ("RGENCalligraphy-Regular.ttf", "RGENCalligraphy-Bold.ttf"),
]

FONT_CALLIGRAPHY = "RGEN-Callig"
FONT_CALLIGRAPHY_BOLD = "RGEN-Callig-Bold"
FONT_SERIF = "RGEN-Serif"
FONT_SERIF_BOLD = "RGEN-Serif-Bold"

_FONTS_REGISTERED = False
_CALLIGRAPHY_SOURCE = "fallback"


def _try_register(name, filename):
    path = os.path.join(FONTS_DIR, filename)
    if not os.path.exists(path):
        return False
    try:
        pdfmetrics.registerFont(TTFont(name, path))
        return True
    except Exception:
        return False


def register_fonts():
    """Register all fonts needed by the testimonial engine (idempotent)."""
    global _FONTS_REGISTERED, _CALLIGRAPHY_SOURCE
    if _FONTS_REGISTERED:
        return _CALLIGRAPHY_SOURCE

    # --- Serif family (always available in this repo) ---
    if not _try_register(FONT_SERIF, "NotoSerif-Regular.ttf"):
        raise FileNotFoundError(
            f"Required font not found: {os.path.join(FONTS_DIR, 'NotoSerif-Regular.ttf')}"
        )
    if not _try_register(FONT_SERIF_BOLD, "NotoSerif-Bold.ttf"):
        raise FileNotFoundError(
            f"Required font not found: {os.path.join(FONTS_DIR, 'NotoSerif-Bold.ttf')}"
        )

    # --- Calligraphic family (best available) ---
    _CALLIGRAPHY_SOURCE = "fallback"
    for regular, bold in CALLIGRAPHY_CANDIDATES:
        if _try_register(FONT_CALLIGRAPHY, regular):
            if not _try_register(FONT_CALLIGRAPHY_BOLD, bold):
                # No dedicated bold shipped: reuse the regular face.
                _try_register(FONT_CALLIGRAPHY_BOLD, regular)
            _CALLIGRAPHY_SOURCE = regular
            break
    else:
        # Nothing calligraphic present - degrade gracefully to serif italic.
        warnings.warn(
            "No calligraphic typeface (Lucida or RGEN Calligraphy) is "
            "available; the testimonial body renders in a serif fallback "
            "and will not match the reference document.",
            RuntimeWarning,
            stacklevel=2,
        )
        if not _try_register(FONT_CALLIGRAPHY, "NotoSerif-Italic.ttf"):
            _try_register(FONT_CALLIGRAPHY, "NotoSerif-Regular.ttf")
        if not _try_register(FONT_CALLIGRAPHY_BOLD, "NotoSerif-BoldItalic.ttf"):
            _try_register(FONT_CALLIGRAPHY_BOLD, "NotoSerif-Bold.ttf")

    _FONTS_REGISTERED = True
    return _CALLIGRAPHY_SOURCE


def calligraphy_source():
    """Report which calligraphic face is actually in use (for diagnostics)."""
    register_fonts()
    return _CALLIGRAPHY_SOURCE


# --------------------------------------------------------------------
# Layout constants - baselines in TOP-DOWN space, matching the source doc
# --------------------------------------------------------------------
def _y(top_down_baseline):
    """Convert a top-down baseline to ReportLab's bottom-up Y."""
    return PAGE_HEIGHT - top_down_baseline


LEFT_MARGIN = 49.50
RIGHT_EDGE = 794.05  # measured flush-right limit of the body block
BODY_LEADING = 18.80  # measured line pitch of the body paragraph

Y_INSTITUTE = 72.60  # "RABEYA COMMUNITY PARAMEDIC INSTITUTE"
Y_TAGLINE = 95.60  # "Community Medical & Education Institute"
Y_TITLE = 191.35  # "Testimonial"
Y_CERTIFY = 210.85  # "This is to certify that"
Y_NAME = 244.10  # student name
Y_ADDRESS = 274.20  # S/D of ... Dist ... , is a
# Body baselines are no longer fixed: _draw_paragraph reflows from
# Y_ADDRESS downwards using BODY_LEADING, so the block grows or shrinks
# with the real content instead of assuming five lines.
Y_PRINCIPAL = 479.25  # "Principal"
Y_CONTACT = 521.45  # email + mobile footer
Y_SL = 169.20  # SL no (left, above Ref#)
Y_REF = 188.00  # Ref# (left, above body)
SL_X = 57.60  # measured from the reference document

# Right-hand meta column.
# The reference aligns this block on the COLONS: labels start at META_X,
# every colon is painted at META_COLON_X, and every value at META_VALUE_X.
# That keeps the dates and numbers in one clean vertical column however
# long the individual labels are.
META_X = 571.50
META_COLON_X = 663.50
META_VALUE_X = 670.00
Y_META_ISSUE = 134.90
Y_META_REG = 150.90
Y_META_ROLL = 167.30
Y_META_SESSION = 183.60

# Decorative rules (x_start, x_end, y_top_down, colour, line_width)
RULE_HEADER = (189.25, 654.30, 75.75, CYAN_HEADER, 1.90)
RULE_TITLE = (359.35, 484.15, 193.80, CYAN_HEADER, 1.00)
RULE_EMAIL_WIDTH = 0.60  # underline beneath the email address

# Font sizes
SIZE_INSTITUTE = 20.0
SIZE_TAGLINE = 20.0
SIZE_TITLE = 20.0
SIZE_CERTIFY = 14.0
SIZE_BODY = 12.0
SIZE_PRINCIPAL = 14.0
SIZE_META = 12.0

# --------------------------------------------------------------------
# Fixed institutional strings (constants, not user fields)
# --------------------------------------------------------------------
INSTITUTE_NAME = "RABEYA COMMUNITY PARAMEDIC INSTITUTE"
INSTITUTE_TAGLINE = "Community Medical & Education Institute"
DOC_TITLE = "Testimonial"
CERTIFY_LEAD = "This is to certify that"
PRINCIPAL_LABEL = "Principal"
CONTACT_EMAIL = "rabeyaeducation@gmail.com"
CONTACT_MOBILE = ", Mobile: 01400698135, 01747812303"

# --------------------------------------------------------------------
# Editable field definitions
#   (key, human label, default value, required)
# --------------------------------------------------------------------
FIELD_ORDER = [
    ("name", "Student Full Name", "", True),
    ("sd_of", "S/D of (Guardian Name)", "", True),
    ("vill", "Village (Vill)", "", True),
    ("po", "Post Office (P.O)", "", True),
    ("ps", "Police Station (P.S)", "", True),
    ("dist", "District (Dist)", "", True),
    ("held_on", "Final Exam Held On", "OCTOBER-2025", True),
    ("issue_date", "Issue Date [DD/MM/YYYY]", "", True),
    ("registration_no", "Registration No", "", True),
    ("roll", "Roll", "", True),
    ("session", "Session", "2023-2024", True),
    ("ref_no", "Reference No (Ref#)", "RCPI/BNC/PROSA-77/2014/663", True),
    ("course_duration", "Course Duration", "Two (02) years", True),
    ("sl_no", "Serial No (SL) [blank = auto]", "", False),
]

DEFAULTS = {key: default for key, _label, default, _req in FIELD_ORDER}

# CSV column order for bulk generation
CSV_COLUMNS = [key for key, _l, _d, _r in FIELD_ORDER]


# --------------------------------------------------------------------
# Device export (Termux / Android shared storage)
# --------------------------------------------------------------------
# Candidate roots searched in order when auto-exporting to a phone /
# shared storage.  `RGEN_EXPORT_ROOT` (optional) is tried first so
# desktop and Termux users can redirect exports anywhere.
DEVICE_EXPORT_ROOTS = [
    "/sdcard/Documents/rgen",
    "/sdcard/documents/rgen",
    "/storage/emulated/0/Documents/rgen",
    "/storage/emulated/0/documents/rgen",
    os.path.expanduser("~/storage/shared/Documents/rgen"),
    "/sdcard/Download/rgen",
    os.path.expanduser("~/storage/downloads/rgen"),
]


def export_to_device_storage(pdf_path, subfolder="testimonials", custom_filename=None):
    """Copy a generated PDF into Android shared storage when running on Termux."""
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


# --------------------------------------------------------------------
# Inline styled-run helpers
# --------------------------------------------------------------------
def _draw_runs(c, x, y_top_down, runs, size=SIZE_BODY, colour=INK, gap=0.0):
    """
    Draw a sequence of (text, font_name) runs on one baseline, flowing
    left to right. Returns the final pen X position.
    """
    y = _y(y_top_down)
    c.setFillColor(colour)
    cursor = x
    for text, font in runs:
        if not text:
            continue
        c.setFont(font, size)
        c.drawString(cursor, y, text)
        cursor += c.stringWidth(text, font, size) + gap
    return cursor


def _draw_centered(c, y_top_down, text, font, size, colour, rule=None):
    """Draw a horizontally centred string, optionally with an underline rule."""
    y = _y(y_top_down)
    c.setFont(font, size)
    c.setFillColor(colour)
    width = c.stringWidth(text, font, size)
    x = (PAGE_WIDTH - width) / 2.0
    c.drawString(x, y, text)
    return x, width


def _draw_rule(c, x1, x2, y_top_down, colour, width):
    c.setStrokeColor(colour)
    c.setLineWidth(width)
    c.line(x1, _y(y_top_down), x2, _y(y_top_down))


def _tokenize(runs):
    """
    Split styled runs into whitespace-delimited words.

    A single word may span several fonts (e.g. a bold value immediately
    followed by a regular comma), so each word is itself a list of
    (text, font) fragments. This keeps punctuation welded to the token
    it belongs to instead of drifting off as a separate "word".
    """
    words = []
    current = []
    for text, font in runs:
        if not text:
            continue
        parts = text.split(" ")
        for idx, part in enumerate(parts):
            # A space was consumed here -> close the running word.
            if idx > 0 and current:
                words.append(current)
                current = []
            if part:
                current.append((part, font))
    if current:
        words.append(current)
    return words


def _word_width(c, word, size):
    return sum(c.stringWidth(t, f, size) for t, f in word)


def _draw_word(c, x, y, word, size):
    cursor = x
    for text, font in word:
        c.setFont(font, size)
        c.drawString(cursor, y, text)
        cursor += c.stringWidth(text, font, size)
    return cursor


def _wrap_words(c, words, max_width, size, space_width):
    """
    Greedy line-breaker. Packs `words` into lines no wider than
    `max_width` at natural spacing, returning a list of word-lists.
    """
    lines = []
    current = []
    current_w = 0.0

    for word in words:
        w = _word_width(c, word, size)
        tentative = w if not current else current_w + space_width + w
        if current and tentative > max_width:
            lines.append(current)
            current = [word]
            current_w = w
        else:
            current = [*current, word]
            current_w = tentative

    if current:
        lines.append(current)
    return lines


def _draw_paragraph(c, x_start, x_end, y_first, runs, size=SIZE_BODY, colour=INK, leading=None):
    """
    Reflow styled runs into as many justified lines as the content needs.

    This is the heart of the layout: line breaks are computed from the
    ACTUAL measured text, so short field values no longer leave a line
    stretched across the full column. Every line is justified except the
    last, which is set flush left in the normal typographic manner.

    Returns the top-down baseline that the NEXT block should start on.
    """
    leading = BODY_LEADING if leading is None else leading
    words = _tokenize(runs)
    if not words:
        return y_first

    space_width = c.stringWidth(" ", words[0][0][1], size)
    lines = _wrap_words(c, words, x_end - x_start, size, space_width)

    y = y_first
    for idx, line in enumerate(lines):
        is_last = idx == len(lines) - 1
        # Hand the pre-split words straight to the renderer; re-tokenising
        # a flattened run list would weld them back together.
        _draw_line_words(
            c, x_start, x_end, y, line, size, colour, justify=not is_last, space_width=space_width
        )
        y += leading

    return y


def _draw_line_words(c, x_start, x_end, y_top_down, words, size, colour, justify, space_width):
    """Draw one already-broken line of words."""
    y = _y(y_top_down)
    c.setFillColor(colour)

    if not words:
        return

    if not justify or len(words) == 1:
        cursor = x_start
        for word in words:
            cursor = _draw_word(c, cursor, y, word, size)
            cursor += space_width
        return

    natural = sum(_word_width(c, w, size) for w in words)
    gaps = len(words) - 1
    space = (x_end - x_start - natural) / gaps
    min_space = space_width * 0.62
    if space < min_space:
        space = min_space

    cursor = x_start
    for word in words:
        cursor = _draw_word(c, cursor, y, word, size)
        cursor += space


# --------------------------------------------------------------------
# Main generator
# --------------------------------------------------------------------
def format_sl_no(value):
    """Return a non-blank serial in canonical four-digit form.

    Forms and spreadsheets commonly provide only the number. Existing
    ``SL-`` prefixes are accepted and normalised so the label is never
    missing or duplicated. Numeric serials are padded to four digits:
    ``1`` becomes ``SL- 0001`` and ``14`` becomes ``SL- 0014``.
    """
    raw = str(value or "").strip()
    if not raw:
        return ""
    serial = re.sub(r"^SL\s*-\s*", "", raw, flags=re.IGNORECASE).strip()
    if not serial:
        return ""
    if serial.isdigit():
        serial = serial.zfill(4)
    return f"SL- {serial}"


def generate_testimonial(data, output_path, template_path=TEMPLATE_PDF):
    """
    Render a Testimonial PDF.

    Parameters
    ----------
    data : dict
        Any subset of the 13 editable keys; missing keys fall back to DEFAULTS.
    output_path : str
        Destination .pdf path (parent directories are created).
    template_path : str
        Base canvas carrying the border + seal artwork.

    Returns
    -------
    str : absolute path of the written PDF.
    """
    register_fonts()

    validate_template(template_path, expected_size=(PAGE_WIDTH, PAGE_HEIGHT))

    values = dict(DEFAULTS)
    for key, val in (data or {}).items():
        if val is not None:
            values[key] = str(val).strip()

    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    temp_overlay_path = output_path + ".tmp.overlay.pdf"

    c = canvas.Canvas(temp_overlay_path, pagesize=(PAGE_WIDTH, PAGE_HEIGHT))

    # ---------------- Header block ----------------
    _draw_centered(c, Y_INSTITUTE, INSTITUTE_NAME, FONT_SERIF_BOLD, SIZE_INSTITUTE, CYAN_HEADER)
    _draw_rule(c, *RULE_HEADER)
    _draw_centered(c, Y_TAGLINE, INSTITUTE_TAGLINE, FONT_SERIF_BOLD, SIZE_TAGLINE, CYAN_HEADER)

    # ---------------- SL no (left, above Ref#) ----------------
    # Add/normalise the label and four-digit number at the rendering
    # boundary. A form or CSV value of "14" becomes "SL- 0014".
    sl_no = format_sl_no(values.get("sl_no", ""))
    if sl_no:
        c.setFont(FONT_SERIF, SIZE_META)
        c.setFillColor(BLACK)
        c.drawString(SL_X, _y(Y_SL), sl_no)

    # ---------------- Ref # (left, above the title band) ----------------
    ref_no = values["ref_no"]
    if ref_no:
        c.setFont(FONT_SERIF, SIZE_META)
        c.setFillColor(BLACK)
        c.drawString(55.95, _y(Y_REF), f"Ref# {ref_no}")

    # ---------------- Right-hand meta column (colon-aligned) ------------
    c.setFont(FONT_SERIF, SIZE_META)
    c.setFillColor(BLACK)
    for y_pos, label, value in (
        (Y_META_ISSUE, "Issue Date", values["issue_date"]),
        (Y_META_REG, "Registration No", values["registration_no"]),
        (Y_META_ROLL, "Roll", values["roll"]),
        (Y_META_SESSION, "Session", values["session"]),
    ):
        baseline = _y(y_pos)
        c.drawString(META_X, baseline, label)
        c.drawString(META_COLON_X, baseline, ":")
        c.drawString(META_VALUE_X, baseline, str(value))

    # ---------------- Title ----------------
    _draw_centered(c, Y_TITLE, DOC_TITLE, FONT_CALLIGRAPHY_BOLD, SIZE_TITLE, CYAN_HEADER)
    _draw_rule(c, *RULE_TITLE)

    _draw_centered(c, Y_CERTIFY, CERTIFY_LEAD, FONT_CALLIGRAPHY_BOLD, SIZE_CERTIFY, INK)

    # ---------------- Student name (centred, bold) ----------------
    name = values["name"].upper()
    _draw_centered(c, Y_NAME, name, FONT_CALLIGRAPHY_BOLD, SIZE_BODY, INK)

    # ---------------- Address + narrative (one reflowing paragraph) --------
    address_runs = [
        ("S/D of ", FONT_CALLIGRAPHY),
        (values["sd_of"], FONT_CALLIGRAPHY_BOLD),
        (", Vill: ", FONT_CALLIGRAPHY),
        (values["vill"] + ",", FONT_CALLIGRAPHY_BOLD),
        (" P.O: ", FONT_CALLIGRAPHY),
        (values["po"] + ",", FONT_CALLIGRAPHY_BOLD),
        (" P.S: ", FONT_CALLIGRAPHY),
        (values["ps"] + ",", FONT_CALLIGRAPHY_BOLD),
        (" Dist: ", FONT_CALLIGRAPHY),
        (values["dist"], FONT_CALLIGRAPHY_BOLD),
        (", is a", FONT_CALLIGRAPHY),
    ]
    # ---------------- Body paragraph ----------------
    # The address sentence and the narrative that follows are ONE continuous
    # paragraph in the reference document. Treating them as such lets the
    # line-breaker reflow around however long the student's real details
    # are, instead of forcing pre-baked breaks that only suit reference-
    # length data.
    duration = values["course_duration"]
    para1 = [
        *address_runs,
        (
            (
                f" regular Student of Rabeya Community Paramedic Institute. "
                f"He/She has completed {duration} Community Paramedic Course. "
                f"He/She appeared at the Final Examination, held on "
            ),
            FONT_CALLIGRAPHY,
        ),
        (
            values["held_on"],
            FONT_CALLIGRAPHY_BOLD,
        ),
        (
            ". His/her Registration was issued by Bangladesh Nursing and Midwifery Council (BNMC).",
            FONT_CALLIGRAPHY,
        ),
    ]
    y_next = _draw_paragraph(c, LEFT_MARGIN, RIGHT_EDGE, Y_ADDRESS, para1)

    # Blank line between the two paragraphs, as in the reference.
    y_next += BODY_LEADING

    para2 = [
        (
            (
                "To the best of my knowledge, he/she didn't take part of any "
                "activity subversive of the state or discipline of this "
                "institute during his/her study, I wish his/her every "
                "Success in life."
            ),
            FONT_CALLIGRAPHY,
        )
    ]
    _draw_paragraph(c, LEFT_MARGIN, RIGHT_EDGE, y_next, para2)

    # ---------------- Principal ----------------
    c.setFont(FONT_SERIF, SIZE_PRINCIPAL)
    c.setFillColor(INK)
    c.drawString(685.55, _y(Y_PRINCIPAL), PRINCIPAL_LABEL)

    # ---------------- Contact footer (centred group) ----------------
    label = "Email: "
    c.setFont(FONT_SERIF, SIZE_META)
    w_label = c.stringWidth(label, FONT_SERIF, SIZE_META)
    w_email = c.stringWidth(CONTACT_EMAIL, FONT_SERIF, SIZE_META)
    w_mobile = c.stringWidth(CONTACT_MOBILE, FONT_SERIF, SIZE_META)
    total = w_label + w_email + w_mobile
    start_x = (PAGE_WIDTH - total) / 2.0
    y_contact = _y(Y_CONTACT)

    c.setFillColor(INK)
    c.drawString(start_x, y_contact, label)

    email_x = start_x + w_label
    c.setFillColor(LINK_BLUE)
    c.drawString(email_x, y_contact, CONTACT_EMAIL)
    # underline the address, as in the reference
    c.setStrokeColor(LINK_BLUE)
    c.setLineWidth(RULE_EMAIL_WIDTH)
    c.line(email_x, y_contact - 2.2, email_x + w_email, y_contact - 2.2)
    c.linkURL(
        f"mailto:{CONTACT_EMAIL}",
        (email_x, y_contact - 3, email_x + w_email, y_contact + 11),
        relative=0,
    )

    c.setFillColor(INK)
    c.drawString(email_x + w_email, y_contact, CONTACT_MOBILE)

    c.save()

    # ---------------- Merge overlay onto the pristine base ----------------
    # pypdf-7-proof pattern, shared with the other engines via
    # modules/pdf_compose.py
    try:
        merge_overlay_onto(template_path, temp_overlay_path, output_path)
    finally:
        # The overlay is never part of the output; a missing file is fine.
        with contextlib.suppress(OSError):
            os.remove(temp_overlay_path)

    return os.path.abspath(output_path)


def safe_filename(name, suffix="Testimonial"):
    """Build a filesystem-safe output filename from a student name."""
    clean = "".join(ch for ch in (name or "") if ch.isalnum() or ch in (" ", "_", "-")).strip()
    clean = clean.replace(" ", "_") or suffix
    return f"{clean}_{suffix}.pdf"
