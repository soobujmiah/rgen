#!/usr/bin/env bash
# Enhance the scanned UHFPO certificate background WITHOUT changing its design.
#
# Why: scan_background.jpg came out of `build_scan_template.py` as a 300 dpi
# JPEG at quality 82. That left JPEG mosquito noise around the green header and
# the brown border, colour speckle inside the red seal, and slightly soft
# printed text. The page itself (border artwork, banners, table, watermark,
# signature block) is untouched — only noise is removed and edges are restored.
#
# What each step does:
#   -colorspace LAB / -channel A,B -blur  ->  blur only the colour channels, so
#       colour speckle and chroma fringing disappear while every luminance
#       detail (the printed strokes) stays intact.
#   -colorspace sRGB -gaussian-blur 0x0.35  ->  tiny deblocking pass that
#       softens 8x8 JPEG block edges without touching glyph shapes.
#   -unsharp 0x0.9+1.0+0.008  ->  restores the edge contrast the blur removed,
#       which is what makes the printed text look crisp again.
#   -quality 88 -sampling-factor 4:4:4  ->  full chroma resolution so the
#       border's brown/orange pattern keeps its colour on print.
#
# The geometry stays 3508 x 2480 px (A4 landscape @ 300 dpi). The source scan
# has no more real detail than that, so upscaling would only inflate the APK and
# every generated PDF without adding information.
#
# Usage:
#   tools/scan_template/enhance_scan_assets.sh            # rewrites both copies
#   tools/scan_template/enhance_scan_assets.sh --check    # verify copies match
#
# Requires ImageMagick 6 (`convert`) or 7 (`magick`).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC_ROOT="$ROOT/assets/certificate_scan"
SRC_APP="$ROOT/android_app/assets/certificate_scan"

if command -v magick >/dev/null 2>&1; then
  IM=magick
else
  IM=convert
fi

if [[ "${1:-}" == "--check" ]]; then
  status=0
  for f in scan_background.jpg scan_seal.png scan_signature.png; do
    if cmp -s "$SRC_ROOT/$f" "$SRC_APP/$f"; then
      echo "ok      $f"
    else
      echo "DIFFERS $f"
      status=1
    fi
  done
  exit $status
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "==> cleaning $SRC_ROOT/scan_background.jpg"
"$IM" "$SRC_ROOT/scan_background.jpg" \
  -colorspace LAB \
  -channel A -blur 0x2.5 \
  -channel B -blur 0x2.5 \
  +channel -colorspace sRGB \
  -gaussian-blur 0x0.35 \
  -unsharp 0x0.9+1.0+0.008 \
  -quality 88 -sampling-factor 4:4:4 -strip \
  -density 300 -units PixelsPerInch \
  "$WORK/scan_background.jpg"

identify -format '    -> %wx%h  %b\n' "$WORK/scan_background.jpg"

# Keep the derived seal / signature layers exactly as the builder produced
# them: they are already transparent PNGs and only get a lossless recompress.
"$IM" "$SRC_ROOT/scan_seal.png" -strip "$WORK/scan_seal.png"
"$IM" "$SRC_ROOT/scan_signature.png" -strip "$WORK/scan_signature.png"

for f in scan_background.jpg scan_seal.png scan_signature.png; do
  cp "$WORK/$f" "$SRC_ROOT/$f"
  cp "$WORK/$f" "$SRC_APP/$f"
done

echo "==> both asset copies updated (root + android_app)."
"$0" --check
