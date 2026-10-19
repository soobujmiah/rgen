"""Build the "UHFPO scan" internship-certificate template assets from a scan.

Input : a flatbed scan of an issued internship certificate (JPEG, any size;
        the reference scan was 10200 x 14031 px, text rotated 90 degrees).
Output: three files used by android_app/lib/services/certificate_pdf.dart

    scan_background.jpg  A4 landscape @ 300 dpi (3508 x 2480). Everything that
                         varies per student is removed: handwritten serial and
                         date, the typed paragraph, the table data row, the seal
                         (and the handwritten date inside it), the signature
                         (and the handwritten date beside it).
    scan_seal.png        the seal alone, transparent, handwriting removed,
                         date field in the middle left empty.
    scan_signature.png   the signature alone, transparent, no date beside it.

The seal and signature are separate layers so the app can switch each one on
or off. The coordinates of the layers are printed in PDF points; they are the
constants used in certificate_pdf.dart (ScanLayout).

The source scan holds a real student's personal data and is never committed.
Only the three derived files are.

Requires: Pillow, NumPy.   Usage:
    python3 tools/scan_template/build_scan_template.py SOURCE.jpg OUT_DIR
"""
import json
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

Image.MAX_IMAGE_PIXELS = None

PAGE_PT = (842.0, 595.0)          # A4 landscape, same page as the other templates
PAGE_PX = (3508, 2480)            # 300 dpi
ROTATE_DEG = 90                   # scan text runs top-to-bottom; rotate CCW
DESKEW_DEG = 0.4                  # measured on the reference scan
CROP_HALF = (184, 229, 6684, 4822)  # working frame (text/layout measured here), rotated half-size scan
# The printed border reaches x = 6840 on the scan, beyond the working frame. The final page
# shows the whole border: same A4 aspect, a little larger, centred on the border.
FRAME_HALF = (170, 140, 6930, 4919)

# Regions below are in 300 dpi page pixels, measured on the reference scan.
SERIAL_BOX = (480, 606, 820, 705)          # handwritten serial number (below the printed "Ref." line)
DATE_BOX = (2815, 600, 3215, 703)          # handwritten date (above the dotted rule)
PARAGRAPH_BOX = (225, 805, 3415, 1145)     # typed paragraph
TABLE_CELLS = [(222, 1365, 909, 1536), (922, 1365, 1305, 1536),
               (1319, 1365, 1699, 1536), (1713, 1365, 1984, 1536)]
SEAL_CENTRE, SEAL_RADIUS = (3228, 392), 215
SIGNATURE_BOX = (2330, 1790, 3100, 2098)   # signature + handwritten date beside it
SIGNATURE_LOOP_FOOT = (2455, 2098, 2530, 2112)   # where the loop touches the rule
BORDER_PERIOD_PX = 175                     # vertical period of the right border
DOT_PERIOD_PX = 14                         # period of the dotted rule under "Date :"


# ---------------------------------------------------------------- helpers
def gray(a):
    return 0.299 * a[..., 0] + 0.587 * a[..., 1] + 0.114 * a[..., 2]


def dilate(mask, r):
    if r <= 0:
        return mask
    img = Image.fromarray((mask * 255).astype('uint8')).filter(ImageFilter.MaxFilter(2 * r + 1))
    return np.asarray(img) > 127


def box(a, r):
    """Moving sum over a (2r+1)^2 window (float64 on purpose: float32 cumsums lose counts)."""
    a = a.astype(np.float64)
    k = 2 * r + 1

    def one(x, ax):
        pad = [(r + 1, r) if i == ax else (0, 0) for i in range(2)]
        c = np.cumsum(np.pad(x, pad, mode='constant'), axis=ax)
        n = x.shape[ax]
        return np.take(c, range(k, k + n), axis=ax) - np.take(c, range(n), axis=ax)

    return one(one(a, 0), 1)


def fill(rgb, mask, allowed=None, radii=(6, 12, 24, 48, 96, 192)):
    """Replace masked pixels by the mean of nearby known (and `allowed`) pixels."""
    known = ~mask
    if allowed is not None:
        known = known & allowed
    kf = known.astype(np.float64)
    out = rgb.astype(np.float32).copy()
    remaining = mask.copy()
    for r in radii:
        w = box(kf, r)
        ok = remaining & (w > 0.04 * (2 * r + 1) ** 2)
        if ok.any():
            for c in range(3):
                num = box(out[..., c] * kf, r)
                out[..., c][ok] = (num[ok] / w[ok]).astype(np.float32)
            remaining &= ~ok
        if not remaining.any():
            break
    return out


def paper_level(g, blk=8, win=9):
    """Local paper brightness: block means, max over a window, smoothed, upsampled."""
    h, w = g.shape
    h8, w8 = h // blk, w // blk
    gs = g[:h8 * blk, :w8 * blk].reshape(h8, blk, w8, blk).mean((1, 3)).astype(np.float32)
    mx = np.asarray(Image.fromarray(np.clip(gs, 0, 255).astype('uint8'))
                    .filter(ImageFilter.MaxFilter(win)), dtype=np.float32)
    mx = (box(mx, 2) / 25.0).astype(np.float32)
    return np.asarray(Image.fromarray(mx, mode='F').resize((w, h), Image.BILINEAR), dtype=np.float32)


def label(mask):
    """8-connected component labelling (small masks only)."""
    h, w = mask.shape
    lab = np.zeros((h, w), np.int32)
    n = 0
    for y, x in zip(*np.nonzero(mask)):
        if lab[y, x]:
            continue
        n += 1
        q = deque([(y, x)])
        lab[y, x] = n
        while q:
            cy, cx = q.popleft()
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not lab[ny, nx]:
                        lab[ny, nx] = n
                        q.append((ny, nx))
    return lab, n


def up2(a):
    return np.asarray(Image.fromarray(a.astype(np.float32), mode='F')
                      .resize((a.shape[1] * 2, a.shape[0] * 2), Image.BILINEAR))


# ---------------------------------------------------------------- stage 1: page
def load_pages(src):
    """Return (page 300 dpi, page 600 dpi) as PIL images, upright, deskewed, cropped."""
    im = Image.open(src)
    im.draft('RGB', (im.width // 2, im.height // 2))
    im = im.convert('RGB').rotate(ROTATE_DEG, expand=True)
    im = im.rotate(DESKEW_DEG, resample=Image.BICUBIC, fillcolor=(255, 255, 255))
    p2 = im.crop(CROP_HALF).resize((PAGE_PX[0] * 2, PAGE_PX[1] * 2), Image.LANCZOS)
    return p2.resize(PAGE_PX, Image.LANCZOS), p2


# ---------------------------------------------------------------- stage 2: background
def clean_background(page_img):
    page = np.asarray(page_img).astype(np.float32)
    h, w, _ = page.shape
    g = gray(page)
    r_, g_, b_ = page[..., 0], page[..., 1], page[..., 2]
    sat = page.max(2) - page.min(2)
    pl = paper_level(g)
    ink = (g < pl - 11) & (sat < 30)              # neutral dark ink + its halo
    paper = (g > pl - 16) & (sat < 40)

    def noise_from(y0, y1, x0, x1, oy, ox):
        t = page[y0:y1, x0:x1, :].mean(2)
        t = np.clip(t - t.mean(), -30, 30)
        th, tw = t.shape
        return np.tile(t, (h // th + 2, w // tw + 2))[oy:oy + h, ox:ox + w]

    noise = noise_from(1800, 1950, 2000, 2300, 37, 91)       # real paper grain near the signature
    noise_seal = noise_from(430, 560, 2500, 2990, 11, 53)    # and beside the seal

    def inbox(x0, y0, x1, y1, base):
        m = np.zeros((h, w), bool)
        m[y0:y1, x0:x1] = base[y0:y1, x0:x1]
        return m

    jobs = []

    def job(y0, y1, x0, x1, m, paper_only, r):
        jobs.append((y0, y1, x0, x1, dilate(m[y0:y1, x0:x1], r), paper_only))

    job(560, 740, 420, 880, inbox(*SERIAL_BOX, ink), True, 3)
    job(560, 740, 2760, 3260, inbox(*DATE_BOX, ink), True, 3)
    job(780, 1170, 200, 3430, inbox(*PARAGRAPH_BOX, ink), False, 2)
    for x0, y0, x1, y1 in TABLE_CELLS:
        job(y0 - 3, y1 + 2, x0 - 3, x1 + 3, inbox(x0, y0, x1, y1, ink), False, 2)
    sx0, sy0, sx1, sy1 = SIGNATURE_BOX
    sig_mask = inbox(sx0, sy0, sx1, sy1, ink) | inbox(*SIGNATURE_LOOP_FOOT, ink)
    job(1770, 2130, 2300, 3150, sig_mask, True, 3)

    out = page.copy()
    done = np.zeros((h, w), bool)
    for y0, y1, x0, x1, m, paper_only in jobs:
        if y0 == 560 and x0 == 2760:
            m[703 - y0:, :] = False               # keep the dotted rule under "Date :"
        if y0 == 560 and x0 == 420:
            m[:SERIAL_BOX[1] - y0, :] = False     # keep the printed "Ref. UHC/SAVAR" line intact
        f = fill(page[y0:y1, x0:x1], m, paper[y0:y1, x0:x1] if paper_only else None)
        o = out[y0:y1, x0:x1]
        o[m] = (f + noise[y0:y1, x0:x1, None])[m]
        done[y0:y1, x0:x1] |= m

    # seal: the whole disk becomes plain paper (the green "h" and the brown border survive)
    cx, cy = SEAL_CENTRE
    yy, xx = np.mgrid[0:h, 0:w]
    dist = np.hypot(xx - cx, yy - cy)
    disk = (dist < SEAL_RADIUS + 8) & ~((g_ > r_ + 20) | (r_ > b_ + 45))
    y0, y1, x0, x1 = 150, 640, 2990, 3470
    m = disk[y0:y1, x0:x1]
    f = fill(page[y0:y1, x0:x1], m, (paper & (dist > SEAL_RADIUS + 8))[y0:y1, x0:x1])
    o = out[y0:y1, x0:x1]
    o[m] = (f + noise_seal[y0:y1, x0:x1, None])[m]

    # handwriting that ran onto the right border: copy the border one pattern period lower
    tm = np.zeros((h, w), bool)
    tm[330:430, 3425:3508] = ((g < 200) & (sat < 40))[330:430, 3425:3508]
    tm = dilate(tm, 4)
    ty, tx = np.nonzero(tm)
    out[ty, tx] = page[ty + BORDER_PERIOD_PX, tx]

    # dotted rule under "Date :": repair the stub left by the handwritten 9
    out[698:718, 2950:3045] = out[698:718, 2950 - 7 * DOT_PERIOD_PX:3045 - 7 * DOT_PERIOD_PX]
    # signature rule: restore the part that sat under the loop
    out[2100:2112, 2446:2540] = out[2100:2112, 2326:2420]
    return Image.fromarray(np.clip(out, 0, 255).astype('uint8'))


# ---------------------------------------------------------------- stage 3: layers
def _trim(rgba):
    img = Image.fromarray(rgba, 'RGBA')
    bb = img.getchannel('A').point(lambda v: 255 if v > 6 else 0).getbbox()
    return img.crop(bb), bb


def extract_signature(page_img, p2_img):
    page = np.asarray(page_img).astype(np.float32)
    g1 = gray(page)
    sat1 = page.max(2) - page.min(2)
    pl1 = paper_level(g1)
    x0, y0, x1, y1 = 2300, 1780, 3150, 2110
    m = ((g1 < pl1 - 40) & (sat1 < 45))[y0:y1, x0:x1]
    m[2104 - y0:, :] = False                       # the rule itself is not part of the signature
    lab, _ = label(dilate(m, 7))
    # the signature is the component holding its darkest left-hand stroke
    seed_zone = g1[y0:y1, x0:x1].copy()
    seed_zone[:, :2380 - x0] = 255
    seed_zone[:, 2440 - x0:] = 255
    seed_zone[~m] = 255
    sy, sx = np.unravel_index(np.argmin(seed_zone), seed_zone.shape)
    sig1 = lab == lab[sy, sx]

    bx0, bx1, by0, by1 = 2358, 2826, 1814, 2113
    crop = np.asarray(p2_img.crop((2 * bx0, 2 * by0, 2 * bx1, 2 * by1))).astype(np.float32)
    g = gray(crop)
    sat = crop.max(2) - crop.min(2)
    pl = up2(pl1[by0:by1, bx0:bx1])
    m1 = np.zeros((by1 - by0, bx1 - bx0), bool)
    fx0, fy0, fx1, _ = SIGNATURE_LOOP_FOOT
    m1[fy0 - by0:, fx0 - bx0:fx1 - bx0] = True
    ys, xs = np.nonzero(sig1)
    ok = (ys + y0 - by0 < m1.shape[0]) & (xs + x0 - bx0 < m1.shape[1])
    m1[ys[ok] + y0 - by0, xs[ok] + x0 - bx0] = True
    m2 = np.kron(dilate(m1, 4), np.ones((2, 2), bool))
    alpha = np.clip((pl - g - 14) / (pl - 40 - 14), 0, 1) * m2 * (sat < 60)
    ink = np.median(crop[alpha > 0.9], axis=0).astype(np.uint8)
    rgba = np.zeros(crop.shape[:2] + (4,), np.uint8)
    rgba[..., :3] = ink
    rgba[..., 3] = (alpha * 255).astype(np.uint8)
    img, bb = _trim(rgba)
    pos = {'x': bx0 + bb[0] / 2, 'y': by0 + bb[1] / 2,
           'w': (bb[2] - bb[0]) / 2, 'h': (bb[3] - bb[1]) / 2}
    return img, pos


def extract_seal(p2_img):
    cx, cy = SEAL_CENTRE
    rad = SEAL_RADIUS
    crop = np.asarray(p2_img.crop((2 * (cx - rad - 12), 2 * (cy - rad - 12),
                                   2 * (cx + rad + 12), 2 * (cy + rad + 12)))).astype(np.float32)
    h2, w2, _ = crop.shape
    g = gray(crop)
    sat = crop.max(2) - crop.min(2)
    yy, xx = np.mgrid[0:h2, 0:w2]
    d = np.hypot(xx - w2 / 2, yy - h2 / 2)
    bg = crop[..., 2] - crop[..., 1]
    paper_bg = np.median(bg[d > w2 / 2 - 6])
    a = np.clip((bg - paper_bg - 10) / (115 - paper_bg - 10), 0, 1)   # purple strength
    hw = dilate((g < 150) & (sat < 55) & (d < 2 * rad - 30), 4)        # black handwriting

    # rebuild the rings where handwriting crossed them: interpolate along each circle
    na, nr = 4096, int(2 * rad + 40)
    th = np.linspace(0, 2 * np.pi, na, endpoint=False)
    rr = np.arange(nr)
    py = np.clip(np.rint(h2 / 2 + rr[:, None] * np.sin(th)[None, :]).astype(int), 0, h2 - 1)
    px = np.clip(np.rint(w2 / 2 + rr[:, None] * np.cos(th)[None, :]).astype(int), 0, w2 - 1)
    polar = a[py, px].copy()
    pm = hw[py, px]
    for r in range(nr):
        mr = pm[r]
        if not mr.any() or mr.all():
            continue
        idx = np.nonzero(~mr)[0]
        ext = np.concatenate([idx - na, idx, idx + na])
        val = np.concatenate([polar[r, idx]] * 3)
        polar[r, mr] = np.interp(np.nonzero(mr)[0], ext, val)
    ys, xs = np.nonzero(hw)
    rv = np.clip(np.rint(np.hypot(xs - w2 / 2, ys - h2 / 2)).astype(int), 0, nr - 1)
    ti = np.clip(np.rint((np.arctan2(ys - h2 / 2, xs - w2 / 2) % (2 * np.pi)) / (2 * np.pi) * na)
                 .astype(int), 0, na - 1)
    a[ys, xs] = polar[rv, ti]
    a[d > 2 * rad + 10] = 0
    a[d < 225] = 0                    # empty centre: the seal's own date line and marks

    rgba = np.zeros((h2, w2, 4), np.uint8)
    rgba[..., 0], rgba[..., 1], rgba[..., 2] = 98, 45, 160
    rgba[..., 3] = (a * 255).astype(np.uint8)
    img, bb = _trim(rgba)
    ox, oy = cx - rad - 12, cy - rad - 12
    pos = {'x': ox + bb[0] / 2, 'y': oy + bb[1] / 2,
           'w': (bb[2] - bb[0]) / 2, 'h': (bb[3] - bb[1]) / 2}
    return img, pos


def to_pt(pos):
    fx, fy = PAGE_PT[0] / PAGE_PX[0], PAGE_PT[1] / PAGE_PX[1]
    return {'x': round(pos['x'] * fx, 1), 'y': round(pos['y'] * fy, 1),
            'w': round(pos['w'] * fx, 1), 'h': round(pos['h'] * fy, 1)}


def compose_frame(src, clean):
    """Full-border page: source resampled to FRAME_HALF, cleaned working frame pasted over it.

    Returns the page image and the placement of the working frame inside it as
    (scale, offset_x_px, offset_y_px) in 300 dpi page pixels.
    """
    im = Image.open(src)
    im.draft('RGB', (im.width // 2, im.height // 2))
    im = im.convert('RGB').rotate(ROTATE_DEG, expand=True)
    im = im.rotate(DESKEW_DEG, resample=Image.BICUBIC, fillcolor=(255, 255, 255))
    page = im.crop(FRAME_HALF).resize(PAGE_PX, Image.LANCZOS)
    scale = (CROP_HALF[2] - CROP_HALF[0]) / (FRAME_HALF[2] - FRAME_HALF[0])
    ox = (CROP_HALF[0] - FRAME_HALF[0]) * PAGE_PX[0] / (FRAME_HALF[2] - FRAME_HALF[0])
    oy = (CROP_HALF[1] - FRAME_HALF[1]) * PAGE_PX[1] / (FRAME_HALF[3] - FRAME_HALF[1])
    w, h = round(PAGE_PX[0] * scale), round(PAGE_PX[1] * scale)
    inner = clean.resize((w, h), Image.LANCZOS)
    cut = w - round(8 * scale)                 # keep the source's own pixels at the frame edge
    page.paste(inner.crop((0, 0, cut, h)), (round(ox), round(oy)))
    return page, (scale, ox, oy)


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    src, out_dir = Path(sys.argv[1]), Path(sys.argv[2])
    out_dir.mkdir(parents=True, exist_ok=True)
    page, page2 = load_pages(src)
    clean = clean_background(page)
    final, (scale, ox, oy) = compose_frame(src, clean)
    final.save(out_dir / 'scan_background.jpg', quality=82, optimize=True, dpi=(300, 300))
    sig, sig_pos = extract_signature(page, page2)
    sig.save(out_dir / 'scan_signature.png', optimize=True)
    seal, seal_pos = extract_seal(page2)
    seal.save(out_dir / 'scan_seal.png', optimize=True)
    print(json.dumps({'signature_pt': to_pt(sig_pos), 'seal_pt': to_pt(seal_pos),
                      'frame_scale': round(scale, 5),
                      'frame_offset_pt': [round(ox * PAGE_PT[0] / PAGE_PX[0], 3),
                                          round(oy * PAGE_PT[1] / PAGE_PX[1], 3)]}, indent=2))


if __name__ == '__main__':
    main()
