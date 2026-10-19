# RGEN — Font Inventory

How the Testimonial engine chooses a typeface, and what each file is for.

---

## Resolution order

Both engines (`modules/testimonial_engine.py` and
`android_app/lib/services/testimonial_pdf.dart`) walk the same ordered
candidate list at runtime and use the first pair that is present:

| # | Regular / Bold | Status | Fidelity |
| :-- | :--- | :--- | :--- |
| **1** | `Lucida-Regular.ttf` / `Lucida-Bold.ttf` | ✅ **installed — currently active** | Exact. Identical to the reference document. |
| 2 | `LucidaCalligraphy-Regular.ttf` / `-Bold.ttf` | not present | Exact (alternate filename) |
| 3 | `RGENCalligraphy-Regular.ttf` / `-Bold.ttf` | ✅ present (standby) | Metric-compatible, ≈0.07 % width error |
| 4 | `NotoSerif-Italic.ttf` / `-BoldItalic.ttf` | ✅ present (standby) | Legible, not calligraphic — guarantees rendering never fails |

Confirm which face is live at any time:

```python
from modules.testimonial_engine import calligraphy_source

print(calligraphy_source())  # -> Lucida-Regular.ttf
```

The **Verify Testimonial Engine** CI workflow prints this on every run.

---

## 1. Lucida Unicode Calligraphy — the genuine article

| | |
| :--- | :--- |
| Files | `Lucida-Regular.ttf`, `Lucida-Bold.ttf` |
| Family | Lucida Unicode Calligraphy, version 1.67 |
| Units per em | 2048 |
| Copyright | © 1991 Bigelow & Holmes · © 1990-1991 Type Solutions, Inc. |

These are the exact typefaces embedded in the original RCPI Testimonial —
the PDF's `BaseFont` entries read `LucidaUnicodeCalligraphy` and
`LucidaUnicodeCalligraphy-Bold`.

**Verified against the reference document:** advance-width RMS error of
**0.0001 %** for both weights. Rendered output is pixel-indistinguishable
from the original.

> ⚖️ **Licensing.** Lucida is proprietary and is included here on the
> basis that the repository owner holds a licence to it. If you fork or
> redistribute RGEN without that licence, delete both files — the engines
> will fall through to RGEN Calligraphy automatically, with no code
> changes and no loss of layout accuracy.

---

## 2. RGEN Calligraphy — the redistributable standby

| | |
| :--- | :--- |
| Files | `RGENCalligraphy-Regular.ttf`, `RGENCalligraphy-Bold.ttf` |
| Built by | `tools/build_calligraphy_font.py` |
| Outlines | TeX Gyre Chorus (GUST Font License / LPPL 1.3c) |
| Metrics | Advance widths recovered from the reference PDF |
| Accuracy | 0.077 % (Regular) · 0.068 % (Bold) width RMS error |

Retained deliberately as the fallback for anyone building RGEN without a
Lucida licence. Full provenance in
[`RGENCalligraphy-LICENSE.md`](RGENCalligraphy-LICENSE.md).

---

## 3. Noto Serif / Noto Sans

| | |
| :--- | :--- |
| Licence | SIL Open Font License 1.1 |
| Role | Institute header, meta column, `Principal`, contact footer — and the last-resort calligraphic fallback |

---

## A note on ascent ratios

Syncfusion anchors text by the **top of the line box**, while ReportLab
anchors by the **baseline**. The Dart engine therefore converts using
`ascent / (ascent + |descent|)`, read live from each font's `hhea` table:

| Face | Ratio |
| :--- | ---: |
| Lucida Unicode Calligraphy | 0.7246 |
| RGEN Calligraphy | 0.7810 |
| Noto Serif | 0.7849 |

Hard-coding a single value would shift body text by roughly 4 pt whenever
a different face won resolution, so `_ascentRatioOf()` derives it per
font. Never replace that call with a constant.

---

## UHFPO scan template

The internship-certificate "UHFPO scan" layout is set in the scan's own
typefaces, using their metric-compatible Liberation equivalents
(SIL Open Font License 1.1, from `fonts-liberation`):

| File | Used for | Matches |
| :--- | :--- | :--- |
| `LiberationSerif-Italic.ttf` | body paragraph | Times New Roman Italic |
| `LiberationSerif-BoldItalic.ttf` | names / values in the paragraph | Times New Roman Bold Italic |
| `LiberationSans-Bold.ttf` | serial, date, table row | Arial Bold |

