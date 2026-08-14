"""
====================================================================
 RGEN - Shared PDF Composition Helpers
====================================================================
Every generator draws its dynamic text onto a transparent ReportLab
overlay canvas and then merges that overlay onto the pristine vector
template.  This module is the *single* implementation of that merge,
so a future pypdf release only ever needs one code path updated.

Why `PdfWriter(clone_from=...)`?
--------------------------------
pypdf >= 6 deprecates - and pypdf 7 will remove - merging onto a page
*before* it has been attached to a writer.  The supported pattern is
to clone the template into a writer first and merge onto the
writer-owned page.  All three engines were migrated to this pattern
at once so their output stays byte-identical.

Template validation
-------------------
`validate_template()` turns a silently misaligned document (wrong page
size, truncated file, accidentally regenerated template) into a loud
error *before* any overlay is drawn.  The overlay coordinates in each
engine were measured against a specific template page size; if the
template drifts, the text would drift, so we refuse to run.
====================================================================
"""

import os

import pypdf


def validate_template(template_path, expected_size, max_pages=1):
    """
    Assert the base template is a healthy PDF whose page size matches
    what the engine's overlay coordinates were measured against.

    Parameters
    ----------
    template_path : str
        Path to the base template PDF.
    expected_size : tuple[float, float]
        (width, height) in points the overlay coordinates assume.
    max_pages : int
        Maximum acceptable page count (all current templates have 1).

    Raises
    ------
    FileNotFoundError
        Template missing.
    ValueError
        Template corrupt, multi-page, or the wrong page size.
    """
    if not os.path.exists(template_path):
        raise FileNotFoundError(f"Template PDF not found at: {template_path}")

    with open(template_path, "rb") as handle:
        head = handle.read(8)
    if not head.startswith(b"%PDF-"):
        raise ValueError(f"{template_path} is not a valid PDF (bad header: {head!r})")

    reader = pypdf.PdfReader(template_path)
    if len(reader.pages) > max_pages:
        raise ValueError(
            f"{template_path} has {len(reader.pages)} page(s); expected at most {max_pages}"
        )

    width = float(reader.pages[0].mediabox.width)
    height = float(reader.pages[0].mediabox.height)
    expected_w, expected_h = (float(v) for v in expected_size)
    if abs(width - expected_w) > 0.5 or abs(height - expected_h) > 0.5:
        raise ValueError(
            f"{template_path} is {width:.2f}x{height:.2f}pt, but the engine's "
            f"overlay coordinates were measured against "
            f"{expected_w:.2f}x{expected_h:.2f}pt - refusing to render "
            f"misaligned output"
        )


def merge_overlay_onto(template_path, overlay_path, output_path):
    """
    Merge a transparent overlay PDF onto the template and write the
    result to `output_path`.  Returns the absolute output path.

    The overlay must share the template's page size - it is produced
    by the engine's own canvas, which uses the exact template
    dimensions (see each engine's PAGE_WIDTH / PAGE_HEIGHT).
    """
    template = pypdf.PdfReader(template_path)
    overlay = pypdf.PdfReader(overlay_path)

    # pypdf-7-proof merge: clone the template into the writer first,
    # then merge onto the writer-owned page (no deprecation path).
    writer = pypdf.PdfWriter(clone_from=template)
    writer.pages[0].merge_page(overlay.pages[0])

    with open(output_path, "wb") as handle:
        writer.write(handle)

    return os.path.abspath(output_path)
