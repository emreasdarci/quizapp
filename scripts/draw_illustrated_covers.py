#!/usr/bin/env python3
"""
High-Craft 2D Editorial / Vector Illustrated Cover Artist for d:\dizi-film-quiz
Renders ALL 473 show/movie/cartoon covers (960x540 -> LANCZOS 480x270 JPEG q=90),
all 16 category 2x2 collages (640x360 JPEG q=92), and panoramic hero_banner.jpg
(1200x360 JPEG q=92) in the exact 100% original, copyright-safe 2D illustration
style of scripts/draw_illustrated_avatars.py.

Zero studio posters, zero photos, zero text/letters/watermarks.
"""

import hashlib
import json
import math
import os
import random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(r"d:\dizi-film-quiz")
PACK_PATH = ROOT / "assets" / "data" / "quiz_pack.json"
OUT_DIR = ROOT / "assets" / "images" / "covers"

W, H = 960, 540       # 2x supersampled 16:9 canvas
FINAL_W, FINAL_H = 480, 270
INK = (26, 20, 28, 255)
INK_SOFT = (42, 32, 44, 200)


# ---------------------------------------------------------------------------
# Color & Geometry Primitives (shared editorial language with avatars)
# ---------------------------------------------------------------------------

def hex_rgb(h: str, alpha: int = 255):
    h = (h or "#888888").strip().lstrip("#")
    if len(h) == 3:
        h = "".join(c * 2 for c in h)
    try:
        r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    except Exception:
        r, g, b = 120, 120, 140
    return (r, g, b, alpha)


def shade(rgba, factor: float, alpha=None):
    r, g, b = rgba[0], rgba[1], rgba[2]
    a = rgba[3] if alpha is None else alpha
    if factor < 1.0:
        r = max(0, int(r * factor))
        g = max(0, int(g * (factor * 0.96)))
        b = max(0, int(b * min(1.0, factor * 1.04)))
    else:
        r = min(255, int(r + (255 - r) * (factor - 1.0)))
        g = min(255, int(g + (255 - g) * (factor - 1.0)))
        b = min(255, int(b + (255 - b) * (factor - 1.0)))
    return (r, g, b, a)


def blend_rgba(c1, c2, t: float, alpha=None):
    t = max(0.0, min(1.0, t))
    a = int(c1[3] * (1 - t) + c2[3] * t) if alpha is None else alpha
    return (
        int(c1[0] * (1 - t) + c2[0] * t),
        int(c1[1] * (1 - t) + c2[1] * t),
        int(c1[2] * (1 - t) + c2[2] * t),
        a,
    )


def shift_color(rgba, dr, dg, db):
    return (
        max(0, min(255, rgba[0] + dr)),
        max(0, min(255, rgba[1] + dg)),
        max(0, min(255, rgba[2] + db)),
        rgba[3],
    )


def cubic_bezier(p0, p1, p2, p3, steps=20):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        x = mt**3 * p0[0] + 3 * mt**2 * t * p1[0] + 3 * mt * t**2 * p2[0] + t**3 * p3[0]
        y = mt**3 * p0[1] + 3 * mt**2 * t * p1[1] + 3 * mt * t**2 * p2[1] + t**3 * p3[1]
        pts.append((x, y))
    return pts


def smooth_closed(points, tension=0.22, steps=10):
    n = len(points)
    out = []
    for i in range(n):
        p0 = points[(i - 1) % n]
        p1 = points[i]
        p2 = points[(i + 1) % n]
        p3 = points[(i + 2) % n]
        c1 = (p1[0] + (p2[0] - p0[0]) * tension, p1[1] + (p2[1] - p0[1]) * tension)
        c2 = (p2[0] - (p3[0] - p1[0]) * tension, p2[1] - (p3[1] - p1[1]) * tension)
        out.extend(cubic_bezier(p1, c1, c2, p2, steps)[:-1])
    return out


def add_soft_layer(base_img, draw_fn, blur=12):
    layer = Image.new("RGBA", base_img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    draw_fn(d)
    if blur > 0:
        layer = layer.filter(ImageFilter.GaussianBlur(blur))
    base_img.alpha_composite(layer)


def draw_poly_outline(draw, pts, fill, outline=INK, width=5):
    if fill is not None:
        draw.polygon(pts, fill=fill)
    if outline is not None and width > 0:
        closed = list(pts) + [pts[0]]
        draw.line(closed, fill=outline, width=width, joint="curve")


def draw_star(draw, cx, cy, r_out, r_in, points=5, fill=(255, 240, 180, 255), outline=None, width=0, rot=-math.pi / 2):
    pts = []
    for i in range(points * 2):
        r = r_out if i % 2 == 0 else r_in
        a = rot + i * math.pi / points
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    if outline and width > 0:
        draw_poly_outline(draw, pts, fill=fill, outline=outline, width=width)
    else:
        draw.polygon(pts, fill=fill)


def make_gradient_bg(c_top, c_mid, c_bot, glow_c=None, glow_pos=(0.5, 0.42), glow_r=0.45):
    gw, gh = 96, 54
    grad = Image.new("RGBA", (gw, gh))
    px = grad.load()
    for y in range(gh):
        ty = y / (gh - 1)
        base = blend_rgba(c_top, c_mid, ty * 2.0, 255) if ty < 0.5 else blend_rgba(c_mid, c_bot, (ty - 0.5) * 2.0, 255)
        for x in range(gw):
            tx = x / (gw - 1)
            col = base
            if glow_c is not None:
                d = math.hypot((tx - glow_pos[0]) * 1.4, (ty - glow_pos[1]))
                if d < glow_r:
                    t = (1.0 - d / glow_r) ** 2 * 0.55
                    col = blend_rgba(col, glow_c, t, 255)
            px[x, y] = col
    return grad.resize((W, H), Image.Resampling.BICUBIC)


def add_editorial_frame(img, accent_rgba, rng=None):
    """Signature editorial border + subtle vignette & corner bokeh matching avatars."""
    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    # Subtle outer darkening border
    od.rectangle((0, 0, W - 1, H - 1), outline=(14, 10, 18, 160), width=14)
    # Crisp inner accent frame (signature look of draw_illustrated_avatars.py)
    od.rectangle((18, 18, W - 19, H - 19), outline=(accent_rgba[0], accent_rgba[1], accent_rgba[2], 145), width=4)
    od.rectangle((26, 26, W - 27, H - 27), outline=(255, 255, 255, 34), width=2)
    img.alpha_composite(ov)


def add_stars(img, rng, count=45, y_max=340, color=(255, 252, 235, 220)):
    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    for _ in range(count):
        x = rng.randint(24, W - 24)
        y = rng.randint(24, y_max)
        r = rng.choice([1.5, 2.0, 2.5, 3.2])
        a = rng.randint(110, 240)
        d.ellipse((x - r, y - r, x + r, y + r), fill=(color[0], color[1], color[2], a))
        if r >= 3.0 and rng.random() < 0.45:
            d.line([(x - 8, y), (x + 8, y)], fill=(color[0], color[1], color[2], a // 2), width=2)
            d.line([(x, y - 8), (x, y + 8)], fill=(color[0], color[1], color[2], a // 2), width=2)
    img.alpha_composite(ov)


def add_rain(img, rng, count=75, color=(190, 225, 255, 95), slant=-14):
    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    for _ in range(count):
        x = rng.randint(0, W)
        y = rng.randint(0, H)
        l = rng.randint(22, 58)
        d.line([(x, y), (x + slant, y + l)], fill=color, width=2)
    img.alpha_composite(ov)


def add_clouds(img, rng, count=5, y_min=55, y_max=210, fill=(255, 250, 244, 235), outline=INK):
    d = ImageDraw.Draw(img)
    for _ in range(count):
        cx = rng.randint(70, W - 70)
        cy = rng.randint(y_min, y_max)
        s = rng.uniform(0.7, 1.35)
        puffs = [
            (cx - 48 * s, cy + 8 * s, 32 * s),
            (cx - 18 * s, cy - 12 * s, 40 * s),
            (cx + 22 * s, cy - 6 * s, 36 * s),
            (cx + 52 * s, cy + 10 * s, 28 * s),
        ]
        if outline:
            for px, py, pr in puffs:
                d.ellipse((px - pr - 3, py - pr - 3, px + pr + 3, py + pr + 3), fill=outline)
            d.rounded_rectangle((cx - 72 * s - 3, cy + 2 * s, cx + 74 * s + 3, cy + 36 * s + 3), radius=14, fill=outline)
        for px, py, pr in puffs:
            d.ellipse((px - pr, py - pr, px + pr, py + pr), fill=fill)
        d.rounded_rectangle((cx - 72 * s, cy + 4 * s, cx + 74 * s, cy + 36 * s), radius=14, fill=fill)


def add_bokeh(img, rng, color, count=12):
    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    for _ in range(count):
        x = rng.randint(40, W - 40)
        y = rng.randint(40, H - 40)
        r = rng.randint(8, 30)
        d.ellipse((x - r, y - r, x + r, y + r), fill=(color[0], color[1], color[2], rng.randint(25, 75)))
    img.alpha_composite(ov.filter(ImageFilter.GaussianBlur(5)))


def draw_crescent_moon(img, cx, cy, r, fill=(254, 243, 199, 255), sky_col=None, glow=True):
    if glow:
        add_soft_layer(img, lambda d: d.ellipse((cx - r * 1.9, cy - r * 1.9, cx + r * 1.9, cy + r * 1.9),
                                                fill=(fill[0], fill[1], fill[2], 95)), blur=26)
    moon = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    md = ImageDraw.Draw(moon)
    md.ellipse((cx - r, cy - r, cx + r, cy + r), fill=fill, outline=INK, width=4)
    # Carve crescent by erasing offset circle
    mask = Image.new("L", (W, H), 255)
    mkd = ImageDraw.Draw(mask)
    mkd.ellipse((cx - r * 0.45, cy - r * 1.12, cx + r * 1.45, cy + r * 0.78), fill=0)
    moon.putalpha(Image.composite(moon.split()[3], Image.new("L", (W, H), 0), mask))
    img.alpha_composite(moon)


def draw_sun_disc(img, cx, cy, r, fill=(253, 224, 71, 255), halo=(249, 115, 22, 130)):
    add_soft_layer(img, lambda d: d.ellipse((cx - r * 2.1, cy - r * 2.1, cx + r * 2.1, cy + r * 2.1), fill=halo), blur=36)
    d = ImageDraw.Draw(img)
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=fill, outline=INK, width=4)
    d.ellipse((cx - r * 0.75, cy - r * 0.75, cx + r * 0.25, cy + r * 0.25), fill=shade(fill, 1.35))


def draw_mountain_range(d, y_base, heights, fill, outline=INK, snow_cap=None):
    pts = [(0, H), (0, y_base)]
    step = W / (len(heights) - 1)
    for i, hh in enumerate(heights):
        pts.append((i * step, y_base - hh))
    pts.append((W, H))
    draw_poly_outline(d, pts, fill=fill, outline=outline, width=5)
    if snow_cap:
        for i in range(1, len(heights) - 1):
            if heights[i] > heights[i - 1] and heights[i] > heights[i + 1] and heights[i] > 70:
                px, py = i * step, y_base - heights[i]
                cap = [(px, py), (px - 42, py + 44), (px - 14, py + 32), (px + 8, py + 48), (px + 42, py + 42)]
                draw_poly_outline(d, cap, fill=snow_cap, outline=outline, width=3)


def draw_water_waves(d, y_top, fill, highlight, rng, lines=14):
    d.rectangle((0, y_top, W, H), fill=fill)
    d.line([(0, y_top), (W, y_top)], fill=INK, width=5)
    for i in range(lines):
        yy = y_top + 14 + i * ((H - y_top - 20) / max(1, lines))
        x0 = rng.randint(20, W - 220)
        wl = rng.randint(60, 190)
        d.line([(x0, yy), (x0 + wl, yy)], fill=highlight, width=4)


# ---------------------------------------------------------------------------
# BESPOKE FLAGSHIP SCENES (Handcrafted, immediately recognizable 2D art!)
# ---------------------------------------------------------------------------

def scene_prens(rng):
    # Royal purple castle parapet, gold tapestry banner, tilted jeweled golden crown & goblet
    img = make_gradient_bg(hex_rgb("#1E1042"), hex_rgb("#3B1768"), hex_rgb("#160A2E"),
                           glow_c=hex_rgb("#F59E0B"), glow_pos=(0.5, 0.44), glow_r=0.45)
    add_stars(img, rng, count=42, y_max=290)
    draw_crescent_moon(img, 165, 115, 44)
    d = ImageDraw.Draw(img)

    # Distant castle battlements
    batt = [(0, 440)]
    for x in range(0, W + 60, 60):
        batt.extend([(x, 340), (x + 32, 340), (x + 32, 368), (x + 60, 368)])
    batt.extend([(W, H), (0, H)])
    draw_poly_outline(d, batt, fill=hex_rgb("#261547"), outline=INK, width=5)

    # Side castle towers
    for tx in (70, 820):
        d.rectangle((tx, 200, tx + 86, 460), fill=hex_rgb("#2E1A59"), outline=INK, width=5)
        draw_poly_outline(d, [(tx - 12, 200), (tx + 43, 120), (tx + 98, 200)], fill=hex_rgb("#6D28D9"), outline=INK, width=5)
        d.rounded_rectangle((tx + 28, 240, tx + 58, 295), radius=14, fill=hex_rgb("#FBBF24"), outline=INK, width=4)

    # Center hanging royal purple & gold banner
    banner = [(350, 90), (610, 90), (610, 430), (480, 495), (350, 430)]
    draw_poly_outline(d, banner, fill=hex_rgb("#581C87"), outline=INK, width=6)
    inner_b = [(372, 112), (588, 112), (588, 415), (480, 468), (372, 415)]
    draw_poly_outline(d, inner_b, fill=hex_rgb("#6B21A8"), outline=hex_rgb("#F59E0B"), width=5)
    # Banner rod
    d.rounded_rectangle((318, 76, 642, 100), radius=10, fill=hex_rgb("#F59E0B"), outline=INK, width=5)
    for rx in (318, 642):
        d.ellipse((rx - 18, 70, rx + 18, 106), fill=hex_rgb("#FDE047"), outline=INK, width=4)

    # Tilted iconic Prens golden crown!
    cx, cy = 482, 255
    ang = math.radians(-10)
    def rot(px, py):
        dx, dy = px - cx, py - cy
        return (cx + dx * math.cos(ang) - dy * math.sin(ang), cy + dx * math.sin(ang) + dy * math.cos(ang))

    add_soft_layer(img, lambda ld: ld.ellipse((cx - 150, cy - 110, cx + 150, cy + 110), fill=(250, 204, 21, 110)), blur=26)
    d = ImageDraw.Draw(img)
    crown_pts = [rot(*p) for p in [
        (cx - 102, cy + 44), (cx - 122, cy - 48), (cx - 48, cy + 4),
        (cx, cy - 76), (cx + 48, cy + 4), (cx + 122, cy - 48), (cx + 102, cy + 44)
    ]]
    draw_poly_outline(d, crown_pts, fill=hex_rgb("#FACC15"), outline=INK, width=6)
    band_pts = [rot(*p) for p in [(cx - 102, cy + 44), (cx + 102, cy + 44), (cx + 96, cy + 74), (cx - 96, cy + 74)]]
    draw_poly_outline(d, band_pts, fill=hex_rgb("#D97706"), outline=INK, width=5)
    # Crown gems & tip pearls
    for gx, gy, gc in [(-56, 58, "#EF4444"), (0, 58, "#38BDF8"), (56, 58, "#EF4444")]:
        p = rot(cx + gx, cy + gy)
        d.ellipse((p[0] - 11, p[1] - 11, p[0] + 11, p[1] + 11), fill=hex_rgb(gc), outline=INK, width=3)
    for tx, ty in [(-122, -48), (0, -76), (122, -48)]:
        p = rot(cx + tx, cy + ty)
        d.ellipse((p[0] - 12, p[1] - 12, p[0] + 12, p[1] + 12), fill=hex_rgb("#FEF08A"), outline=INK, width=4)

    # Golden royal goblet bottom-right of banner
    gx, gy = 685, 365
    draw_poly_outline(d, [(gx - 38, gy - 48), (gx + 38, gy - 48), (gx + 24, gy + 12), (gx - 24, gy + 12)],
                      fill=hex_rgb("#FACC15"), outline=INK, width=5)
    d.rectangle((gx - 10, gy + 12, gx + 10, gy + 66), fill=hex_rgb("#D97706"), outline=INK, width=4)
    d.rounded_rectangle((gx - 36, gy + 62, gx + 36, gy + 82), radius=8, fill=hex_rgb("#FACC15"), outline=INK, width=4)
    d.ellipse((gx - 12, gy - 32, gx + 12, gy - 8), fill=hex_rgb("#DC2626"), outline=INK, width=3)

    add_editorial_frame(img, hex_rgb("#F59E0B"), rng)
    return img


def scene_sahsiyet(rng):
    # Rainy Beyoğlu nocturnal alley, warm streetlamp, crimson aura, iconic white cat mask!
    img = make_gradient_bg(hex_rgb("#120912"), hex_rgb("#2C0F1D"), hex_rgb("#0B0A10"),
                           glow_c=hex_rgb("#DC2626"), glow_pos=(0.55, 0.45), glow_r=0.48)
    d = ImageDraw.Draw(img)
    # Perspective Beyoğlu buildings left & right
    draw_poly_outline(d, [(0, 40), (340, 165), (340, 390), (0, 480)], fill=hex_rgb("#1C1520"), outline=INK, width=5)
    draw_poly_outline(d, [(W, 40), (620, 165), (620, 390), (W, 480)], fill=hex_rgb("#19121D"), outline=INK, width=5)
    # Warm lit arched windows
    for wx, wy, ww, wh in [(55, 160, 42, 68), (145, 195, 38, 60), (235, 225, 32, 52),
                           (840, 160, 42, 68), (745, 195, 38, 60), (665, 225, 32, 52)]:
        d.rounded_rectangle((wx, wy, wx + ww, wy + wh), radius=10, fill=hex_rgb("#F59E0B"), outline=INK, width=4)
    # Wet cobblestone road
    draw_poly_outline(d, [(0, 480), (340, 388), (620, 388), (W, 480), (W, H), (0, H)], fill=hex_rgb("#15131B"), outline=INK, width=5)
    # Warm lamp reflection on wet cobbles
    add_soft_layer(img, lambda ld: ld.polygon([(410, 395), (550, 395), (640, 540), (320, 540)], fill=(220, 38, 38, 85)), blur=18)

    # Classic Beyoğlu streetlamp on left
    d = ImageDraw.Draw(img)
    d.rectangle((275, 150, 289, 435), fill=hex_rgb("#0F0E14"), outline=INK, width=4)
    d.line([(282, 162), (345, 162)], fill=INK, width=8)
    add_soft_layer(img, lambda ld: ld.ellipse((280, 125, 415, 255), fill=(251, 191, 36, 130)), blur=24)
    d = ImageDraw.Draw(img)
    draw_poly_outline(d, [(326, 162), (366, 162), (356, 204), (336, 204)], fill=hex_rgb("#FEF08A"), outline=INK, width=4)

    # Iconic White Cat Mask floating dramatically center-right
    mx, my = 505, 258
    add_soft_layer(img, lambda ld: ld.ellipse((mx - 140, my - 135, mx + 140, my + 135), fill=(220, 38, 38, 110)), blur=30)
    d = ImageDraw.Draw(img)
    cat_pts = smooth_closed([
        (mx - 88, my - 20), (mx - 92, my - 118), (mx - 26, my - 66),
        (mx, my - 72), (mx + 26, my - 66), (mx + 92, my - 118), (mx + 88, my - 20),
        (mx + 82, my + 58), (mx + 38, my + 104), (mx, my + 114),
        (mx - 38, my + 104), (mx - 82, my + 58),
    ], tension=0.14, steps=8)
    draw_poly_outline(d, cat_pts, fill=(248, 248, 252, 255), outline=INK, width=6)
    # Inner ear shading
    draw_poly_outline(d, [(mx - 74, my - 46), (mx - 76, my - 92), (mx - 42, my - 62)], fill=hex_rgb("#E2E8F0"), outline=INK, width=3)
    draw_poly_outline(d, [(mx + 74, my - 46), (mx + 76, my - 92), (mx + 42, my - 62)], fill=hex_rgb("#E2E8F0"), outline=INK, width=3)
    # Sharp noir cat eyes
    draw_poly_outline(d, [(mx - 58, my - 6), (mx - 16, my + 6), (mx - 36, my + 24)], fill=INK, outline=INK, width=2)
    draw_poly_outline(d, [(mx + 58, my - 6), (mx + 16, my + 6), (mx + 36, my + 24)], fill=INK, outline=INK, width=2)
    # Crimson nose + whiskers
    draw_poly_outline(d, [(mx - 12, my + 34), (mx + 12, my + 34), (mx, my + 48)], fill=hex_rgb("#DC2626"), outline=INK, width=3)
    for side in (-1, 1):
        d.line([(mx + side * 26, my + 44), (mx + side * 78, my + 36)], fill=INK, width=4)
        d.line([(mx + side * 26, my + 56), (mx + side * 76, my + 58)], fill=INK, width=4)

    add_rain(img, rng, count=80, color=(200, 215, 240, 80))
    add_editorial_frame(img, hex_rgb("#DC2626"), rng)
    return img


def scene_leyla_mecnun(rng):
    # Starry Kireçburnu pier, crescent moon, sparkling Bosphorus & distant glowing ship!
    img = make_gradient_bg(hex_rgb("#071330"), hex_rgb("#0E2A5C"), hex_rgb("#0B3B66"),
                           glow_c=hex_rgb("#38BDF8"), glow_pos=(0.68, 0.42), glow_r=0.42)
    add_stars(img, rng, count=65, y_max=275)
    draw_crescent_moon(img, 210, 112, 48)
    d = ImageDraw.Draw(img)

    # Distant Anatolian shore hills
    draw_mountain_range(d, 305, [28, 52, 36, 62, 44, 24, 18], fill=hex_rgb("#0D1E3A"))
    # Sparkling Bosphorus sea
    draw_water_waves(d, 305, hex_rgb("#0B2A4A"), (125, 211, 252, 130), rng, lines=16)

    # Glowing ship on the horizon ("O gemi bir gün gelecek!")
    sx, sy = 690, 286
    add_soft_layer(img, lambda ld: ld.ellipse((sx - 125, sy - 85, sx + 125, sy + 75), fill=(251, 191, 36, 115)), blur=26)
    d = ImageDraw.Draw(img)
    draw_poly_outline(d, [(sx - 92, sy + 20), (sx + 96, sy + 20), (sx + 74, sy + 52), (sx - 74, sy + 52)],
                      fill=hex_rgb("#F8FAFC"), outline=INK, width=5)
    d.rectangle((sx - 78, sy + 36, sx + 80, sy + 46), fill=hex_rgb("#DC2626"))
    d.rectangle((sx - 56, sy - 10, sx + 52, sy + 20), fill=hex_rgb("#E2E8F0"), outline=INK, width=4)
    # Glowing ship portholes
    for px in range(sx - 42, sx + 45, 22):
        d.ellipse((px - 6, sy, px + 6, sy + 12), fill=hex_rgb("#FDE047"), outline=INK, width=2)
    # Smokestack + puff
    d.rectangle((sx - 16, sy - 44, sx + 14, sy - 10), fill=hex_rgb("#F59E0B"), outline=INK, width=4)
    for cx, cy, cr in [(sx + 10, sy - 64, 14), (sx + 34, sy - 78, 18), (sx + 62, sy - 88, 14)]:
        d.ellipse((cx - cr, cy - cr, cx + cr, cy + cr), fill=(241, 245, 249, 175))

    # Kireçburnu wooden pier in left-center foreground
    draw_poly_outline(d, [(0, 410), (410, 345), (495, 362), (240, 540), (0, 540)], fill=hex_rgb("#78350F"), outline=INK, width=6)
    # Wooden planks & bollards
    for i in range(6):
        t = i / 6.0
        x1, y1 = int(40 + t * 340), int(410 - t * 62)
        d.line([(x1, y1), (x1 + 95, y1 + 44)], fill=INK, width=4)
    # Pier lamp post
    d.rectangle((392, 210, 404, 355), fill=hex_rgb("#1E293B"), outline=INK, width=4)
    add_soft_layer(img, lambda ld: ld.ellipse((345, 165, 455, 265), fill=(253, 224, 71, 140)), blur=22)
    d = ImageDraw.Draw(img)
    d.ellipse((382, 198, 414, 230), fill=hex_rgb("#FEF08A"), outline=INK, width=4)

    # Cozy red-white knit scarf & glittering sequin bokeh
    add_bokeh(img, rng, hex_rgb("#F472B6"), count=8)
    add_bokeh(img, rng, hex_rgb("#38BDF8"), count=8)
    add_editorial_frame(img, hex_rgb("#38BDF8"), rng)
    return img


def scene_gibi(rng):
    # Warm mustard-and-crimson Istanbul street corner, 3 iconic sidewalk chairs & red collar motif!
    img = make_gradient_bg(hex_rgb("#450A0A"), hex_rgb("#991B1B"), hex_rgb("#1C1917"),
                           glow_c=hex_rgb("#F59E0B"), glow_pos=(0.5, 0.38), glow_r=0.52)
    d = ImageDraw.Draw(img)
    # Retro Istanbul apartment facade backdrop
    d.rectangle((40, 40, W - 40, 355), fill=hex_rgb("#F59E0B"), outline=INK, width=5)
    # Subtle warm plaster shadow
    d.rectangle((40, 40, 300, 355), fill=hex_rgb("#D97706"), outline=INK, width=4)
    # Apartment windows with shutters
    for wx in (105, 320, 560, 760):
        d.rectangle((wx, 92, wx + 92, 218), fill=hex_rgb("#1E293B"), outline=INK, width=5)
        d.line([(wx + 46, 92), (wx + 46, 218)], fill=hex_rgb("#FEF3C7"), width=4)
        d.line([(wx, 155), (wx + 92, 155)], fill=hex_rgb("#FEF3C7"), width=4)
    # Sidewalk pavement
    d.rectangle((0, 355, W, H), fill=hex_rgb("#44403C"), outline=INK, width=5)
    d.line([(0, 425), (W, 425)], fill=hex_rgb("#78716C"), width=4)

    # 3 iconic sidewalk café chairs (Yılmaz, İlkkan, Ersoy!)
    chair_specs = [(235, 325, "#DC2626"), (480, 315, "#FACC15"), (725, 325, "#2563EB")]
    for cx, cy, col in chair_specs:
        c = hex_rgb(col)
        # Legs
        d.line([(cx - 46, cy + 72), (cx - 54, cy + 158)], fill=INK, width=8)
        d.line([(cx + 46, cy + 72), (cx + 54, cy + 158)], fill=INK, width=8)
        d.line([(cx - 32, cy + 72), (cx - 34, cy + 145)], fill=INK, width=6)
        d.line([(cx + 32, cy + 72), (cx + 34, cy + 145)], fill=INK, width=6)
        # Backrest
        d.rounded_rectangle((cx - 54, cy - 34, cx + 54, cy + 52), radius=14, fill=c, outline=INK, width=5)
        d.rounded_rectangle((cx - 36, cy - 16, cx + 36, cy + 18), radius=8, fill=shade(c, 0.8), outline=INK, width=3)
        # Seat
        d.rounded_rectangle((cx - 60, cy + 52, cx + 60, cy + 78), radius=10, fill=shade(c, 1.1), outline=INK, width=5)

    # Tiny wooden stool + steaming tulip tea glass in center foreground
    sx, sy = 480, 435
    d.rounded_rectangle((sx - 44, sy, sx + 44, sy + 18), radius=6, fill=hex_rgb("#92400E"), outline=INK, width=4)
    d.line([(sx - 32, sy + 18), (sx - 38, sy + 72)], fill=INK, width=6)
    d.line([(sx + 32, sy + 18), (sx + 38, sy + 72)], fill=INK, width=6)
    # Tulip tea glass
    draw_poly_outline(d, [(sx - 16, sy - 42), (sx + 16, sy - 42), (sx + 12, sy - 18), (sx + 18, sy), (sx - 18, sy), (sx - 12, sy - 18)],
                      fill=hex_rgb("#B91C1C"), outline=INK, width=4)
    d.ellipse((sx - 24, sy - 4, sx + 24, sy + 6), fill=hex_rgb("#F8FAFC"), outline=INK, width=3)

    add_editorial_frame(img, hex_rgb("#F59E0B"), rng)
    return img


def scene_bir_baskadir(rng):
    # Misty Anatolian/Istanbul hills at dusk, solitary upright piano, warm glowing cottage window
    img = make_gradient_bg(hex_rgb("#1E1B3A"), hex_rgb("#4C3559"), hex_rgb("#9D5C63"),
                           glow_c=hex_rgb("#FDBA74"), glow_pos=(0.5, 0.52), glow_r=0.45)
    d = ImageDraw.Draw(img)
    # Soft dusk sun behind mist
    draw_sun_disc(img, 480, 250, 74, fill=hex_rgb("#FDE68A"), halo=(251, 146, 60, 120))
    d = ImageDraw.Draw(img)
    # Layered misty hills
    draw_mountain_range(d, 350, [60, 110, 75, 130, 88, 105, 65], fill=hex_rgb("#3B2D4D"))
    add_soft_layer(img, lambda ld: ld.rectangle((0, 290, W, 400), fill=(253, 186, 116, 65)), blur=24)
    d = ImageDraw.Draw(img)
    draw_mountain_range(d, 415, [45, 78, 52, 65, 92, 58, 40], fill=hex_rgb("#231B33"))
    d.rectangle((0, 415, W, H), fill=hex_rgb("#1A1426"))

    # Solitary retro upright piano center stage
    px, py = 480, 325
    d.rounded_rectangle((px - 115, py - 88, px + 115, py + 115), radius=10, fill=hex_rgb("#451A03"), outline=INK, width=6)
    d.rectangle((px - 102, py - 74, px + 102, py - 4), fill=hex_rgb("#78350F"), outline=INK, width=4)
    # Ivory & ebony keyboard
    d.rectangle((px - 118, py + 6, px + 118, py + 44), fill=hex_rgb("#FEFCE8"), outline=INK, width=5)
    for kx in range(px - 102, px + 105, 16):
        d.line([(kx, py + 6), (kx, py + 44)], fill=INK, width=2)
        if ((kx - px) // 16) % 7 not in (2, 6):
            d.rectangle((kx - 5, py + 6, kx + 5, py + 28), fill=INK)
    # Warm floating musical glow / scarf ribbon accent
    d.rounded_rectangle((px - 36, py - 108, px + 36, py - 88), radius=6, fill=hex_rgb("#E879F9"), outline=INK, width=4)
    add_bokeh(img, rng, hex_rgb("#FDE68A"), count=10)
    add_editorial_frame(img, hex_rgb("#FDBA74"), rng)
    return img


def scene_behzat_c(rng):
    # Rainy Ankara boulevard at night, crimson/blue police siren glow, steaming tulip tea glass & detective fedora/coat
    img = make_gradient_bg(hex_rgb("#090D16"), hex_rgb("#172033"), hex_rgb("#0A0C12"),
                           glow_c=hex_rgb("#EF4444"), glow_pos=(0.3, 0.45), glow_r=0.42)
    add_soft_layer(img, lambda ld: ld.ellipse((550, 120, 880, 410), fill=(59, 130, 246, 95)), blur=42)
    d = ImageDraw.Draw(img)
    # Ankara modernist skyline silhouettes
    buildings = [(30, 175, 125), (155, 130, 110), (265, 200, 95), (610, 185, 110), (720, 125, 120), (840, 170, 100)]
    for bx, by, bw in buildings:
        d.rectangle((bx, by, bx + bw, 395), fill=hex_rgb("#111827"), outline=INK, width=5)
        for wy in range(by + 24, 355, 34):
            for wx in range(bx + 18, bx + bw - 20, 28):
                if rng.random() < 0.45:
                    d.rectangle((wx, wy, wx + 14, wy + 18), fill=hex_rgb("#FBBF24"))
    # Wet Ankara boulevard
    d.rectangle((0, 385, W, H), fill=hex_rgb("#0F172A"), outline=INK, width=5)
    # Glowing headlights & siren reflections
    add_soft_layer(img, lambda ld: (
        ld.ellipse((240, 395, 420, 495), fill=(239, 68, 68, 120)),
        ld.ellipse((540, 395, 720, 495), fill=(59, 130, 246, 120)),
    ), blur=22)

    # Iconic steaming tulip tea glass & police badge in center
    tx, ty = 480, 335
    add_soft_layer(img, lambda ld: ld.ellipse((tx - 120, ty - 120, tx + 120, ty + 120), fill=(245, 158, 11, 105)), blur=28)
    d = ImageDraw.Draw(img)
    # Saucer
    d.ellipse((tx - 90, ty + 62, tx + 90, ty + 96), fill=hex_rgb("#E2E8F0"), outline=INK, width=5)
    # Glass body (curved ince belli)
    glass = smooth_closed([
        (tx - 52, ty - 88), (tx + 52, ty - 88), (tx + 38, ty - 22),
        (tx + 58, ty + 54), (tx + 44, ty + 78), (tx - 44, ty + 78),
        (tx - 58, ty + 54), (tx - 38, ty - 22),
    ], tension=0.22, steps=8)
    draw_poly_outline(d, glass, fill=hex_rgb("#991B1B"), outline=INK, width=6)
    # Glass highlight
    d.line([(tx - 34, ty - 64), (tx - 24, ty - 18), (tx - 36, ty + 48)], fill=(255, 255, 255, 175), width=6)
    # Steam curls
    for sx in (tx - 22, tx + 4, tx + 26):
        pts = cubic_bezier((sx, ty - 102), (sx - 18, ty - 134), (sx + 18, ty - 164), (sx - 6, ty - 196))
        d.line(pts, fill=(226, 232, 240, 170), width=5)

    add_rain(img, rng, count=95, color=(186, 230, 253, 95))
    add_editorial_frame(img, hex_rgb("#EF4444"), rng)
    return img


def scene_breaking_bad(rng):
    # Scorching New Mexico desert mesa, vintage tan RV with greenish-amber smoke, glowing cyan crystal cluster!
    img = make_gradient_bg(hex_rgb("#92400E"), hex_rgb("#D97706"), hex_rgb("#FDE047"),
                           glow_c=hex_rgb("#FEF08A"), glow_pos=(0.74, 0.28), glow_r=0.4)
    draw_sun_disc(img, 740, 130, 62, fill=hex_rgb("#FEF9C3"), halo=(251, 146, 60, 140))
    d = ImageDraw.Draw(img)
    # Red desert mesas
    draw_poly_outline(d, [(0, 365), (90, 240), (265, 240), (335, 345), (560, 345), (630, 260), (790, 260), (860, 340), (W, 340), (W, H), (0, H)],
                      fill=hex_rgb("#B45309"), outline=INK, width=5)
    # Desert floor
    d.rectangle((0, 365, W, H), fill=hex_rgb("#D97706"), outline=INK, width=5)

    # Billowing greenish-amber smoke from RV roof
    for cx, cy, cr in [(310, 200, 32), (340, 152, 42), (392, 118, 48), (455, 96, 40)]:
        d.ellipse((cx - cr, cy - cr, cx + cr, cy + cr), fill=(163, 230, 53, 185), outline=INK, width=4)

    # Iconic vintage desert RV
    rx, ry = 175, 265
    d.rounded_rectangle((rx, ry, rx + 345, ry + 132), radius=20, fill=hex_rgb("#FEF3C7"), outline=INK, width=6)
    # Retro horizontal stripes
    d.rectangle((rx + 4, ry + 58, rx + 341, ry + 78), fill=hex_rgb("#B45309"))
    d.rectangle((rx + 4, ry + 78, rx + 341, ry + 92), fill=hex_rgb("#F59E0B"))
    # Windshield & side windows
    draw_poly_outline(d, [(rx + 275, ry + 16), (rx + 332, ry + 16), (rx + 342, ry + 54), (rx + 275, ry + 54)],
                      fill=hex_rgb("#38BDF8"), outline=INK, width=4)
    d.rounded_rectangle((rx + 34, ry + 18, rx + 124, ry + 54), radius=8, fill=hex_rgb("#38BDF8"), outline=INK, width=4)
    d.rounded_rectangle((rx + 150, ry + 18, rx + 232, ry + 54), radius=8, fill=hex_rgb("#38BDF8"), outline=INK, width=4)
    # Wheels
    for wx in (rx + 78, rx + 276):
        d.ellipse((wx - 30, ry + 104, wx + 30, ry + 164), fill=hex_rgb("#1E293B"), outline=INK, width=5)
        d.ellipse((wx - 13, ry + 121, wx + 13, ry + 147), fill=hex_rgb("#CBD5E1"), outline=INK, width=3)

    # Glowing blue crystal cluster foreground right!
    gx, gy = 735, 385
    add_soft_layer(img, lambda ld: ld.ellipse((gx - 130, gy - 130, gx + 130, gy + 110), fill=(56, 189, 248, 165)), blur=26)
    d = ImageDraw.Draw(img)
    crystals = [
        ([(gx - 35, gy + 70), (gx - 68, gy - 30), (gx - 28, gy - 82), (gx + 10, gy - 18), (gx + 8, gy + 70)], "#38BDF8"),
        ([(gx - 12, gy + 78), (gx + 14, gy - 115), (gx + 58, gy - 72), (gx + 44, gy + 78)], "#7DD3FC"),
        ([(gx + 34, gy + 74), (gx + 72, gy - 44), (gx + 104, gy - 6), (gx + 76, gy + 74)], "#0284C7"),
    ]
    for pts, col in crystals:
        draw_poly_outline(d, pts, fill=hex_rgb(col), outline=INK, width=5)

    add_editorial_frame(img, hex_rgb("#38BDF8"), rng)
    return img


def scene_chernobyl(rng):
    # Stark Soviet power plant silhouette, tall red-white chimney, intense radioactive cyan beam
    img = make_gradient_bg(hex_rgb("#0A1614"), hex_rgb("#16302B"), hex_rgb("#0A1214"),
                           glow_c=hex_rgb("#22D3EE"), glow_pos=(0.5, 0.45), glow_r=0.48)
    # Ionizing cyan sky beam!
    add_soft_layer(img, lambda ld: ld.polygon([(415, 355), (545, 355), (645, 0), (315, 0)], fill=(34, 211, 238, 145)), blur=24)
    add_soft_layer(img, lambda ld: ld.polygon([(448, 355), (512, 355), (555, 0), (405, 0)], fill=(207, 250, 254, 170)), blur=10)
    d = ImageDraw.Draw(img)

    # Plant turbine hall & reactor block
    d.rectangle((120, 320, 840, 465), fill=hex_rgb("#1E293B"), outline=INK, width=6)
    d.rectangle((345, 255, 615, 465), fill=hex_rgb("#334155"), outline=INK, width=6)
    # Tall red & white vent stack
    draw_poly_outline(d, [(555, 255), (595, 255), (585, 88), (565, 88)], fill=hex_rgb("#F8FAFC"), outline=INK, width=5)
    for sy in (106, 146, 186, 224):
        d.rectangle((562, sy, 588, sy + 18), fill=hex_rgb("#DC2626"))
    # Glowing core breach
    add_soft_layer(img, lambda ld: ld.ellipse((390, 270, 565, 390), fill=(34, 211, 238, 190)), blur=18)
    d = ImageDraw.Draw(img)
    d.rectangle((0, 455, W, H), fill=hex_rgb("#0F172A"), outline=INK, width=5)
    # Radioactive warning trefoil subtly glowing in foreground
    add_bokeh(img, rng, hex_rgb("#22D3EE"), count=14)
    add_editorial_frame(img, hex_rgb("#22D3EE"), rng)
    return img


def scene_sopranos(rng):
    # Sunlit New Jersey backyard turquoise pool & illustrated mallard ducks!
    img = make_gradient_bg(hex_rgb("#38BDF8"), hex_rgb("#7DD3FC"), hex_rgb("#BAE6FD"),
                           glow_c=hex_rgb("#FEF08A"), glow_pos=(0.8, 0.2), glow_r=0.35)
    add_clouds(img, rng, count=4, y_min=55, y_max=145)
    d = ImageDraw.Draw(img)
    # Lush suburban hedges & brick house silhouette
    draw_poly_outline(d, [(0, 275), (90, 220), (220, 235), (340, 190), (500, 230), (650, 195), (810, 230), (W, 210), (W, 330), (0, 330)],
                      fill=hex_rgb("#15803D"), outline=INK, width=5)
    # Stone pool deck
    d.rectangle((0, 295, W, H), fill=hex_rgb("#E7E5E4"), outline=INK, width=5)
    # Turquoise swimming pool
    pool = smooth_closed([(120, 335), (840, 335), (890, 485), (70, 485)], tension=0.12, steps=8)
    draw_poly_outline(d, pool, fill=hex_rgb("#06B6D4"), outline=INK, width=6)
    # Pool ripples
    for rx, ry, rw in [(230, 395, 110), (520, 430, 140), (670, 380, 90), (350, 455, 120)]:
        d.line([(rx, ry), (rx + rw, ry)], fill=(207, 250, 254, 195), width=5)

    # Mallard duck & 2 ducklings!
    for dx, dy, s, head_c, body_c in [
        (360, 385, 1.0, "#15803D", "#78716C"),
        (515, 408, 0.65, "#FACC15", "#FACC15"),
        (605, 422, 0.62, "#FACC15", "#FACC15"),
    ]:
        # Ripple ring
        d.ellipse((dx - 64 * s, dy + 12 * s, dx + 64 * s, dy + 38 * s), outline=(255, 255, 255, 200), width=4)
        # Body
        d.ellipse((dx - 52 * s, dy - 18 * s, dx + 46 * s, dy + 28 * s), fill=hex_rgb(body_c), outline=INK, width=5)
        # Head
        d.ellipse((dx + 18 * s, dy - 56 * s, dx + 62 * s, dy - 14 * s), fill=hex_rgb(head_c), outline=INK, width=5)
        # Beak
        draw_poly_outline(d, [(dx + 58 * s, dy - 38 * s), (dx + 84 * s, dy - 30 * s), (dx + 56 * s, dy - 22 * s)],
                          fill=hex_rgb("#F59E0B"), outline=INK, width=4)
        # Eye
        d.ellipse((dx + 40 * s, dy - 42 * s, dx + 48 * s, dy - 34 * s), fill=INK)

    add_editorial_frame(img, hex_rgb("#06B6D4"), rng)
    return img


def scene_shawshank(rng):
    # Tall prison bars with radiant golden sunlight pouring through rain & soaring bird!
    img = make_gradient_bg(hex_rgb("#0F172A"), hex_rgb("#1E293B"), hex_rgb("#090D16"),
                           glow_c=hex_rgb("#F59E0B"), glow_pos=(0.5, 0.36), glow_r=0.52)
    # Radiant golden light shaft from upper window
    add_soft_layer(img, lambda ld: ld.polygon([(350, 95), (610, 95), (810, 540), (150, 540)], fill=(251, 191, 36, 130)), blur=26)
    add_soft_layer(img, lambda ld: ld.polygon([(400, 105), (560, 105), (670, 540), (290, 540)], fill=(254, 240, 138, 130)), blur=14)
    d = ImageDraw.Draw(img)
    # Stone prison arch window
    d.rounded_rectangle((330, 72, 630, 355), radius=145, fill=hex_rgb("#FEF08A"), outline=INK, width=8)
    # Soaring freedom bird silhouette inside golden light
    bx, by = 480, 195
    draw_poly_outline(d, [(bx - 64, by - 12), (bx - 22, by - 26), (bx, by - 4), (bx + 22, by - 26), (bx + 64, by - 12),
                          (bx + 24, by + 4), (bx, by + 16), (bx - 24, by + 4)], fill=hex_rgb("#1E293B"), outline=INK, width=4)
    # Heavy vertical iron bars
    for x in range(365, 605, 46):
        d.rectangle((x - 7, 72, x + 7, 355), fill=hex_rgb("#1E293B"), outline=INK, width=4)
    d.rectangle((330, 210, 630, 224), fill=hex_rgb("#1E293B"), outline=INK, width=4)
    add_rain(img, rng, count=60, color=(254, 243, 199, 95))
    add_editorial_frame(img, hex_rgb("#F59E0B"), rng)
    return img


def scene_godfather(rng):
    # Deep noir vignette, crisp tuxedo lapel, cel-shaded crimson rose & golden puppet strings
    img = make_gradient_bg(hex_rgb("#09090B"), hex_rgb("#1F0A0E"), hex_rgb("#09090B"),
                           glow_c=hex_rgb("#DC2626"), glow_pos=(0.5, 0.52), glow_r=0.45)
    d = ImageDraw.Draw(img)
    # Golden puppet crossbar & strings at top
    d.line([(310, 74), (650, 74)], fill=hex_rgb("#F59E0B"), width=8)
    for sx in (340, 430, 530, 620):
        d.line([(sx, 74), (sx + (480 - sx) * 0.25, 255)], fill=(251, 191, 36, 175), width=3)

    # Sharp tuxedo lapel backdrop
    draw_poly_outline(d, [(250, 540), (355, 255), (480, 420), (605, 255), (710, 540)], fill=hex_rgb("#18181B"), outline=INK, width=6)
    draw_poly_outline(d, [(395, 255), (565, 255), (480, 415)], fill=hex_rgb("#F8FAFC"), outline=INK, width=5)
    # Bowtie
    draw_poly_outline(d, [(480, 288), (432, 266), (432, 310)], fill=hex_rgb("#18181B"), outline=INK, width=4)
    draw_poly_outline(d, [(480, 288), (528, 266), (528, 310)], fill=hex_rgb("#18181B"), outline=INK, width=4)

    # Lush cel-shaded crimson rose center-stage
    rx, ry = 480, 325
    add_soft_layer(img, lambda ld: ld.ellipse((rx - 130, ry - 130, rx + 130, ry + 130), fill=(220, 38, 38, 120)), blur=26)
    d = ImageDraw.Draw(img)
    # Leaves
    for side in (-1, 1):
        draw_poly_outline(d, [(rx, ry + 48), (rx + side * 86, ry + 26), (rx + side * 105, ry + 64), (rx + side * 40, ry + 78)],
                          fill=hex_rgb("#15803D"), outline=INK, width=5)
    # Layered rose petals
    for ang_deg in range(0, 360, 60):
        a = math.radians(ang_deg)
        px, py = rx + math.cos(a) * 42, ry + math.sin(a) * 38
        d.ellipse((px - 44, py - 44, px + 44, py + 44), fill=hex_rgb("#B91C1C"), outline=INK, width=5)
    for ang_deg in range(30, 390, 72):
        a = math.radians(ang_deg)
        px, py = rx + math.cos(a) * 24, ry + math.sin(a) * 22
        d.ellipse((px - 32, py - 32, px + 32, py + 32), fill=hex_rgb("#DC2626"), outline=INK, width=4)
    d.ellipse((rx - 22, ry - 22, rx + 22, ry + 22), fill=hex_rgb("#EF4444"), outline=INK, width=4)

    add_editorial_frame(img, hex_rgb("#DC2626"), rng)
    return img


def scene_dark_knight(rng):
    # Gothic rain-soaked skyscrapers & dramatic searchlight projecting iconic bat-emblem!
    img = make_gradient_bg(hex_rgb("#070B14"), hex_rgb("#13203A"), hex_rgb("#0B1120"),
                           glow_c=hex_rgb("#38BDF8"), glow_pos=(0.5, 0.34), glow_r=0.45)
    # Dramatic searchlight cone
    add_soft_layer(img, lambda ld: ld.polygon([(445, 540), (515, 540), (685, 175), (275, 175)], fill=(253, 224, 71, 95)), blur=24)
    add_soft_layer(img, lambda ld: ld.ellipse((330, 65, 630, 295), fill=(254, 240, 138, 170)), blur=20)
    d = ImageDraw.Draw(img)
    # Crisp searchlight disc
    d.ellipse((365, 90, 595, 270), fill=hex_rgb("#FEF08A"), outline=INK, width=5)
    # Iconic bat silhouette emblem
    bx, by = 480, 182
    bat = [
        (bx, by - 36), (bx + 14, by - 16), (bx + 42, by - 38), (bx + 98, by - 18),
        (bx + 68, by + 18), (bx + 36, by + 12), (bx + 20, by + 34), (bx, by + 48),
        (bx - 20, by + 34), (bx - 36, by + 12), (bx - 68, by + 18), (bx - 98, by - 18),
        (bx - 42, by - 38), (bx - 14, by - 16),
    ]
    draw_poly_outline(d, bat, fill=INK, outline=INK, width=3)

    # Gothic skyline towers
    towers = [(0, 230, 115), (115, 185, 95), (210, 290, 100), (650, 270, 105), (755, 175, 105), (860, 225, 100)]
    for tx, ty, tw in towers:
        d.rectangle((tx, ty, tx + tw, H), fill=hex_rgb("#0F172A"), outline=INK, width=5)
        draw_poly_outline(d, [(tx + tw * 0.25, ty), (tx + tw * 0.5, ty - 45), (tx + tw * 0.75, ty)],
                          fill=hex_rgb("#0F172A"), outline=INK, width=4)
        for wy in range(ty + 28, H - 30, 32):
            for wx in range(tx + 18, tx + tw - 18, 24):
                if rng.random() < 0.32:
                    d.rectangle((wx, wy, wx + 10, wy + 16), fill=hex_rgb("#38BDF8"))

    add_rain(img, rng, count=90, color=(186, 230, 253, 85))
    add_editorial_frame(img, hex_rgb("#FACC15"), rng)
    return img


def scene_pulp_fiction(rng):
    # Neon-pink & teal 50s diner, open briefcase radiating intense golden light!
    img = make_gradient_bg(hex_rgb("#2E1065"), hex_rgb("#831843"), hex_rgb("#1E1B4B"),
                           glow_c=hex_rgb("#FACC15"), glow_pos=(0.5, 0.52), glow_r=0.5)
    d = ImageDraw.Draw(img)
    # Checkered 50s diner floor
    for row in range(4):
        for col in range(12):
            x0, y0 = col * 80, 390 + row * 40
            c = hex_rgb("#F8FAFC") if (row + col) % 2 == 0 else hex_rgb("#18181B")
            d.rectangle((x0, y0, x0 + 80, y0 + 40), fill=c)
    # Neon teal & pink diner strips
    d.line([(40, 110), (W - 40, 110)], fill=hex_rgb("#2DD4BF"), width=10)
    d.line([(40, 134), (W - 40, 134)], fill=hex_rgb("#F472B6"), width=8)

    # Golden light explosion from open briefcase!
    add_soft_layer(img, lambda ld: ld.polygon([(340, 360), (620, 360), (770, 50), (190, 50)], fill=(250, 204, 21, 185)), blur=26)
    add_soft_layer(img, lambda ld: ld.polygon([(380, 360), (580, 360), (650, 90), (310, 90)], fill=(254, 249, 195, 195)), blur=12)
    d = ImageDraw.Draw(img)
    # Open briefcase lid & base
    draw_poly_outline(d, [(320, 360), (640, 360), (610, 230), (350, 230)], fill=hex_rgb("#18181B"), outline=INK, width=6)
    draw_poly_outline(d, [(310, 360), (650, 360), (670, 445), (290, 445)], fill=hex_rgb("#27272A"), outline=INK, width=6)
    # Golden glow slit
    d.rectangle((335, 342, 625, 366), fill=hex_rgb("#FEF08A"), outline=INK, width=4)
    # Brass latches
    d.rectangle((370, 366, 398, 392), fill=hex_rgb("#F59E0B"), outline=INK, width=3)
    d.rectangle((562, 366, 590, 392), fill=hex_rgb("#F59E0B"), outline=INK, width=3)

    add_editorial_frame(img, hex_rgb("#FACC15"), rng)
    return img


def scene_matrix(rng):
    # Cascading emerald digital rain bars (pure geometric, zero letters) & glossy red/blue pills!
    img = make_gradient_bg(hex_rgb("#020D08"), hex_rgb("#052E16"), hex_rgb("#020806"),
                           glow_c=hex_rgb("#22C55E"), glow_pos=(0.5, 0.45), glow_r=0.52)
    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    for col in range(28, W - 28, 30):
        y0 = rng.randint(10, 200)
        n = rng.randint(6, 14)
        for k in range(n):
            yy = y0 + k * 24
            if yy > H - 24:
                break
            bright = 255 if k == n - 1 else rng.randint(70, 195)
            c = (180, 255, 200, 230) if k == n - 1 else (34, 197, 94, bright)
            od.rounded_rectangle((col, yy, col + 10, yy + 16), radius=3, fill=c)
    img.alpha_composite(ov)

    # Glossy floating Red Pill & Blue Pill!
    for px, py, col, ang_deg in [(340, 290, "#EF4444", -25), (620, 290, "#2563EB", 25)]:
        c = hex_rgb(col)
        add_soft_layer(img, lambda ld, px=px, py=py, c=c: ld.ellipse((px - 110, py - 90, px + 110, py + 90),
                                                                     fill=(c[0], c[1], c[2], 125)), blur=26)
        pill = Image.new("RGBA", (220, 120), (0, 0, 0, 0))
        pd = ImageDraw.Draw(pill)
        pd.rounded_rectangle((20, 24, 200, 96), radius=36, fill=c, outline=INK, width=6)
        pd.rounded_rectangle((110, 24, 200, 96), radius=36, fill=shade(c, 0.72), outline=INK, width=5)
        pd.line([(110, 26), (110, 94)], fill=INK, width=5)
        pd.rounded_rectangle((42, 36, 155, 52), radius=8, fill=(255, 255, 255, 165))
        rot_pill = pill.rotate(ang_deg, resample=Image.Resampling.BICUBIC, expand=True)
        img.alpha_composite(rot_pill, (px - rot_pill.width // 2, py - rot_pill.height // 2))

    add_editorial_frame(img, hex_rgb("#22C55E"), rng)
    return img


def scene_lotr(rng):
    # Jagged volcanic Mordor mountains, fiery horizon & gleaming golden One Ring!
    img = make_gradient_bg(hex_rgb("#1C0707"), hex_rgb("#7C2D12"), hex_rgb("#EA580C"),
                           glow_c=hex_rgb("#FACC15"), glow_pos=(0.5, 0.52), glow_r=0.52)
    d = ImageDraw.Draw(img)
    draw_mountain_range(d, 420, [95, 165, 110, 225, 125, 180, 90], fill=hex_rgb("#2A0F0E"))
    draw_mountain_range(d, 470, [65, 115, 70, 95, 145, 85, 55], fill=hex_rgb("#18090B"))

    # Glowing One Ring center-stage!
    cx, cy, r_out, r_in = 480, 255, 128, 92
    add_soft_layer(img, lambda ld: ld.ellipse((cx - 175, cy - 175, cx + 175, cy + 175), fill=(251, 146, 60, 155)), blur=32)
    ring = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring)
    rd.ellipse((cx - r_out, cy - r_out, cx + r_out, cy + r_out), fill=hex_rgb("#FACC15"), outline=INK, width=6)
    rd.ellipse((cx - r_out + 10, cy - r_out + 10, cx + r_out - 10, cy + r_out - 10), outline=hex_rgb("#FEF08A"), width=8)
    # Cut inner hole
    mask = Image.new("L", (W, H), 255)
    ImageDraw.Draw(mask).ellipse((cx - r_in, cy - r_in, cx + r_in, cy + r_in), fill=0)
    ring.putalpha(Image.composite(ring.split()[3], Image.new("L", (W, H), 0), mask))
    img.alpha_composite(ring)
    d = ImageDraw.Draw(img)
    d.ellipse((cx - r_in, cy - r_in, cx + r_in, cy + r_in), outline=INK, width=6)
    # Subtle fiery embers
    add_bokeh(img, rng, hex_rgb("#FDE047"), count=14)
    add_editorial_frame(img, hex_rgb("#F59E0B"), rng)
    return img


def scene_interstellar(rng):
    # Breathtaking glowing golden accretion-disk black hole (Gargantua) in deep space!
    img = make_gradient_bg(hex_rgb("#030712"), hex_rgb("#0B1120"), hex_rgb("#020617"),
                           glow_c=hex_rgb("#F59E0B"), glow_pos=(0.5, 0.5), glow_r=0.46)
    add_stars(img, rng, count=85, y_max=H - 24)
    cx, cy = 480, 270
    # Upper & lower gravitational-lensed light arches
    add_soft_layer(img, lambda ld: (
        ld.ellipse((cx - 175, cy - 160, cx + 175, cy + 160), fill=(251, 146, 60, 165)),
        ld.ellipse((cx - 380, cy - 42, cx + 380, cy + 42), fill=(253, 224, 71, 210)),
    ), blur=22)
    d = ImageDraw.Draw(img)
    # Crisp lensed upper ring
    d.ellipse((cx - 138, cy - 138, cx + 138, cy + 138), outline=hex_rgb("#FEF08A"), width=14)
    # Black event horizon
    d.ellipse((cx - 112, cy - 112, cx + 112, cy + 112), fill=(5, 5, 8, 255), outline=INK, width=5)
    # Blazing front accretion disk belt crossing in front
    d.ellipse((cx - 360, cy - 26, cx + 360, cy + 26), fill=hex_rgb("#FEF9C3"), outline=hex_rgb("#F59E0B"), width=6)
    d.ellipse((cx - 310, cy - 12, cx + 310, cy + 12), fill=(255, 255, 255, 240))

    add_editorial_frame(img, hex_rgb("#F59E0B"), rng)
    return img


def scene_star_wars(rng):
    # Deep starfield, armored moon silhouette & crossed glowing cyan & crimson lightsabers!
    img = make_gradient_bg(hex_rgb("#020617"), hex_rgb("#0F172A"), hex_rgb("#1E1B4B"),
                           glow_c=hex_rgb("#38BDF8"), glow_pos=(0.5, 0.45), glow_r=0.48)
    add_stars(img, rng, count=90, y_max=H - 24)
    d = ImageDraw.Draw(img)
    # Armored moon in upper center
    d.ellipse((390, 56, 570, 236), fill=hex_rgb("#334155"), outline=INK, width=5)
    d.line([(390, 146), (570, 146)], fill=INK, width=5)
    d.ellipse((430, 84, 482, 136), fill=hex_rgb("#1E293B"), outline=INK, width=4)

    # Crossed glowing lightsabers!
    for p1, p2, glow_c in [
        ((270, 445), (690, 95), (56, 189, 248, 235)),
        ((690, 445), (270, 95), (239, 68, 68, 235)),
    ]:
        add_soft_layer(img, lambda ld, p1=p1, p2=p2, glow_c=glow_c: ld.line([p1, p2], fill=glow_c, width=32), blur=14)
        d = ImageDraw.Draw(img)
        d.line([p1, p2], fill=(255, 255, 255, 255), width=11)
        # Metallic hilt
        dx, dy = p2[0] - p1[0], p2[1] - p1[1]
        hx, hy = p1[0] + dx * 0.16, p1[1] + dy * 0.16
        d.line([p1, (hx, hy)], fill=hex_rgb("#94A3B8"), width=22)
        d.line([p1, (hx, hy)], fill=INK, width=5)

    # Clash spark at center!
    add_soft_layer(img, lambda ld: ld.ellipse((425, 215, 535, 325), fill=(255, 255, 255, 230)), blur=14)
    add_editorial_frame(img, hex_rgb("#38BDF8"), rng)
    return img


def scene_got(rng):
    # Iron Throne of interlocking swords, icy blue mist left & fiery dragon glow right!
    img = make_gradient_bg(hex_rgb("#0F172A"), hex_rgb("#1E293B"), hex_rgb("#090D16"))
    add_soft_layer(img, lambda ld: (
        ld.ellipse((-60, 40, 480, 520), fill=(56, 189, 248, 120)),
        ld.ellipse((480, 40, 1020, 520), fill=(234, 88, 12, 130)),
    ), blur=46)
    d = ImageDraw.Draw(img)
    # Radiating fan of forged swords forming the Iron Throne backrest
    cx, cy = 480, 355
    for ang_deg in range(-65, 66, 13):
        a = math.radians(ang_deg - 90)
        l = 235 + (abs(ang_deg) % 26)
        tx, ty = cx + math.cos(a) * l, cy + math.sin(a) * l
        nx, ny = -math.sin(a) * 10, math.cos(a) * 10
        blade = [(cx + nx, cy + ny), (tx + nx * 0.4, ty + ny * 0.4), (tx + math.cos(a) * 26, ty + math.sin(a) * 26),
                 (tx - nx * 0.4, ty - ny * 0.4), (cx - nx, cy - ny)]
        draw_poly_outline(d, blade, fill=hex_rgb("#64748B"), outline=INK, width=4)
    # Throne seat & stone dais steps
    draw_poly_outline(d, [(375, 345), (585, 345), (605, 435), (355, 435)], fill=hex_rgb("#334155"), outline=INK, width=6)
    d.rectangle((270, 435, 690, 472), fill=hex_rgb("#1E293B"), outline=INK, width=5)
    d.rectangle((210, 472, 750, 515), fill=hex_rgb("#0F172A"), outline=INK, width=5)
    add_editorial_frame(img, hex_rgb("#F59E0B"), rng)
    return img


def scene_friends(rng):
    # Iconic lavender-purple door, ornate golden peephole frame & cozy steaming coffee cup!
    img = make_gradient_bg(hex_rgb("#581C87"), hex_rgb("#7E22CE"), hex_rgb("#4C1D95"),
                           glow_c=hex_rgb("#FACC15"), glow_pos=(0.5, 0.46), glow_r=0.45)
    d = ImageDraw.Draw(img)
    # Recessed apartment door panels
    for x0, y0, x1, y1 in [(135, 55, 415, 245), (545, 55, 825, 245), (135, 295, 415, 485), (545, 295, 825, 485)]:
        d.rounded_rectangle((x0, y0, x1, y1), radius=10, fill=hex_rgb("#6B21A8"), outline=INK, width=5)

    # Ornate golden peephole frame center-stage!
    cx, cy = 480, 265
    add_soft_layer(img, lambda ld: ld.ellipse((cx - 150, cy - 165, cx + 150, cy + 165), fill=(250, 204, 21, 100)), blur=26)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((cx - 102, cy - 126, cx + 102, cy + 126), radius=24, fill=hex_rgb("#FACC15"), outline=INK, width=6)
    d.rounded_rectangle((cx - 68, cy - 90, cx + 68, cy + 90), radius=14, fill=hex_rgb("#7E22CE"), outline=INK, width=5)
    # Brass peephole in center
    d.ellipse((cx - 22, cy - 22, cx + 22, cy + 22), fill=hex_rgb("#D97706"), outline=INK, width=4)
    d.ellipse((cx - 10, cy - 10, cx + 10, cy + 10), fill=hex_rgb("#1E293B"), outline=INK, width=3)
    # Ornate corner medallions
    for ox, oy in [(-96, -120), (96, -120), (-96, 120), (96, 120)]:
        d.ellipse((cx + ox - 18, cy + oy - 18, cx + ox + 18, cy + oy + 18), fill=hex_rgb("#FDE047"), outline=INK, width=4)

    add_editorial_frame(img, hex_rgb("#FACC15"), rng)
    return img


def scene_sherlock(rng):
    # Foggy Victorian London streetlamp, brass magnifying glass & wooden violin!
    img = make_gradient_bg(hex_rgb("#0F172A"), hex_rgb("#1E3A5F"), hex_rgb("#0B132B"),
                           glow_c=hex_rgb("#F59E0B"), glow_pos=(0.35, 0.35), glow_r=0.45)
    d = ImageDraw.Draw(img)
    # London rooftop & clock tower silhouette
    draw_poly_outline(d, [(0, 385), (140, 325), (280, 365), (420, 315), (690, 345), (725, 130), (765, 70), (805, 130), (835, 345), (W, 335), (W, H), (0, H)],
                      fill=hex_rgb("#0F172A"), outline=INK, width=5)
    d.ellipse((742, 165, 788, 211), fill=hex_rgb("#FEF08A"), outline=INK, width=4)

    # Wooden violin leaning right
    vx, vy = 610, 285
    d.ellipse((vx - 62, vy - 18, vx + 62, vy + 105), fill=hex_rgb("#92400E"), outline=INK, width=6)
    d.ellipse((vx - 46, vy - 95, vx + 46, vy + 10), fill=hex_rgb("#B45309"), outline=INK, width=6)
    d.rectangle((vx - 10, vy - 185, vx + 10, vy - 55), fill=hex_rgb("#451A03"), outline=INK, width=4)
    d.line([(vx - 5, vy - 175), (vx - 5, vy + 68)], fill=hex_rgb("#FDE68A"), width=2)
    d.line([(vx + 5, vy - 175), (vx + 5, vy + 68)], fill=hex_rgb("#FDE68A"), width=2)

    # Gleaming brass magnifying glass left-center
    mx, my = 365, 245
    d.line([(mx + 68, my + 68), (mx + 155, my + 160)], fill=hex_rgb("#78350F"), width=26)
    d.line([(mx + 68, my + 68), (mx + 155, my + 160)], fill=INK, width=6)
    d.ellipse((mx - 102, my - 102, mx + 102, my + 102), fill=hex_rgb("#F59E0B"), outline=INK, width=6)
    d.ellipse((mx - 82, my - 82, mx + 82, my + 82), fill=(186, 230, 253, 195), outline=INK, width=5)
    d.arc((mx - 64, my - 64, mx + 64, my + 64), 200, 260, fill=(255, 255, 255, 235), width=8)

    add_editorial_frame(img, hex_rgb("#F59E0B"), rng)
    return img


def scene_squid_game(rng):
    # Stark teal & hot-pink geometric staircase maze + golden dalgona disk + circle/triangle/square!
    img = make_gradient_bg(hex_rgb("#0F766E"), hex_rgb("#115E59"), hex_rgb("#134E4A"),
                           glow_c=hex_rgb("#EC4899"), glow_pos=(0.5, 0.48), glow_r=0.52)
    d = ImageDraw.Draw(img)
    # Pastel geometric stair blocks
    draw_poly_outline(d, [(40, 480), (260, 280), (420, 280), (200, 480)], fill=hex_rgb("#F472B6"), outline=INK, width=5)
    draw_poly_outline(d, [(540, 280), (700, 280), (920, 480), (760, 480)], fill=hex_rgb("#FBBF24"), outline=INK, width=5)
    draw_poly_outline(d, [(260, 120), (700, 120), (700, 185), (260, 185)], fill=hex_rgb("#EC4899"), outline=INK, width=5)

    # Golden honeycomb dalgona tin center-stage
    cx, cy = 480, 315
    d.ellipse((cx - 135, cy - 135, cx + 135, cy + 135), fill=hex_rgb("#E2E8F0"), outline=INK, width=6)
    d.ellipse((cx - 112, cy - 112, cx + 112, cy + 112), fill=hex_rgb("#F59E0B"), outline=INK, width=5)
    # Carved star inside dalgona
    draw_star(d, cx, cy, 62, 26, points=5, fill=hex_rgb("#D97706"), outline=INK, width=4)

    # Three iconic pink/white shapes across top
    # Circle
    d.ellipse((295, 118, 365, 188), outline=(255, 255, 255, 245), width=10)
    # Triangle
    d.polygon([(480, 116), (442, 186), (518, 186)], outline=(255, 255, 255, 245), width=10)
    # Square
    d.rectangle((595, 118, 665, 188), outline=(255, 255, 255, 245), width=10)

    add_editorial_frame(img, hex_rgb("#EC4899"), rng)
    return img


def scene_one_piece(rng):
    # Azure ocean waves, sunlit clouds & heroic yellow straw hat with crimson band!
    img = make_gradient_bg(hex_rgb("#0284C7"), hex_rgb("#38BDF8"), hex_rgb("#BAE6FD"),
                           glow_c=hex_rgb("#FEF08A"), glow_pos=(0.5, 0.38), glow_r=0.45)
    add_clouds(img, rng, count=5, y_min=52, y_max=170)
    d = ImageDraw.Draw(img)
    draw_water_waves(d, 355, hex_rgb("#0369A1"), (186, 230, 253, 185), rng, lines=12)

    # Iconic Straw Hat center-stage!
    cx, cy = 480, 295
    add_soft_layer(img, lambda ld: ld.ellipse((cx - 210, cy - 140, cx + 210, cy + 130), fill=(254, 240, 138, 125)), blur=26)
    d = ImageDraw.Draw(img)
    # Wide brim
    d.ellipse((cx - 215, cy - 18, cx + 215, cy + 92), fill=hex_rgb("#FACC15"), outline=INK, width=7)
    # Crown dome
    d.pieslice((cx - 122, cy - 132, cx + 122, cy + 68), 180, 360, fill=hex_rgb("#FDE047"), outline=INK, width=7)
    # Crimson ribbon band
    d.rectangle((cx - 120, cy - 34, cx + 120, cy + 2), fill=hex_rgb("#DC2626"), outline=INK, width=5)
    # Woven straw texture lines
    for rx in range(cx - 175, cx + 176, 36):
        d.line([(rx, cy + 26), (rx + 12, cy + 68)], fill=hex_rgb("#CA8A04"), width=4)

    add_editorial_frame(img, hex_rgb("#FACC15"), rng)
    return img


def scene_smurfs(rng):
    # Enchanted sunlit woodland clearing & red-and-white spotted mushroom house!
    img = make_gradient_bg(hex_rgb("#0EA5E9"), hex_rgb("#38BDF8"), hex_rgb("#86EFAC"),
                           glow_c=hex_rgb("#FEF08A"), glow_pos=(0.25, 0.22), glow_r=0.42)
    add_clouds(img, rng, count=4, y_min=55, y_max=135)
    d = ImageDraw.Draw(img)
    # Rolling green forest hills
    draw_mountain_range(d, 385, [60, 105, 72, 85, 110, 68, 55], fill=hex_rgb("#16A34A"))
    d.rectangle((0, 385, W, H), fill=hex_rgb("#22C55E"), outline=INK, width=5)

    # Charming Mushroom House center-stage!
    cx, cy = 480, 330
    # Chimney + smoke
    d.rectangle((cx + 76, cy - 155, cx + 112, cy - 75), fill=hex_rgb("#94A3B8"), outline=INK, width=5)
    for sx, sy, sr in [(cx + 104, cy - 180, 16), (cx + 124, cy - 208, 20)]:
        d.ellipse((sx - sr, sy - sr, sx + sr, sy + sr), fill=(255, 255, 255, 210), outline=INK, width=3)
    # Creamy stem cottage body
    d.rounded_rectangle((cx - 102, cy - 35, cx + 102, cy + 122), radius=34, fill=hex_rgb("#FEF9C3"), outline=INK, width=6)
    # Arched wooden door & round window
    d.pieslice((cx - 34, cy + 15, cx + 34, cy + 125), 180, 360, fill=hex_rgb("#92400E"), outline=INK, width=5)
    d.rectangle((cx - 34, cy + 68, cx + 34, cy + 122), fill=hex_rgb("#92400E"), outline=INK, width=5)
    d.ellipse((cx - 78, cy + 20, cx - 44, cy + 54), fill=hex_rgb("#38BDF8"), outline=INK, width=4)
    d.ellipse((cx + 44, cy + 20, cx + 78, cy + 54), fill=hex_rgb("#38BDF8"), outline=INK, width=4)
    # Red spotted mushroom cap roof!
    d.pieslice((cx - 168, cy - 195, cx + 168, cy + 62), 180, 360, fill=hex_rgb("#EF4444"), outline=INK, width=7)
    d.ellipse((cx - 168, cy - 82, cx + 168, cy - 42), fill=hex_rgb("#DC2626"), outline=INK, width=5)
    for sx, sy, sr in [(cx - 88, cy - 115, 22), (cx - 10, cy - 152, 26), (cx + 76, cy - 122, 20), (cx + 22, cy - 95, 16)]:
        d.ellipse((sx - sr, sy - sr, sx + sr, sy + sr), fill=hex_rgb("#FFFFFF"), outline=INK, width=4)

    # Blue woodland flowers
    for fx in (190, 265, 705, 780):
        d.ellipse((fx - 14, 435, fx + 14, 463), fill=hex_rgb("#2563EB"), outline=INK, width=3)
        d.ellipse((fx - 5, 444, fx + 5, 454), fill=hex_rgb("#FACC15"))

    add_editorial_frame(img, hex_rgb("#38BDF8"), rng)
    return img


def scene_pokemon(rng):
    # Electric-gold & sky-blue burst, crisp red-white Pokéball orb & golden lightning bolts!
    img = make_gradient_bg(hex_rgb("#1D4ED8"), hex_rgb("#0EA5E9"), hex_rgb("#FACC15"),
                           glow_c=hex_rgb("#FEF08A"), glow_pos=(0.5, 0.5), glow_r=0.52)
    # Electric lightning bolts left & right
    d = ImageDraw.Draw(img)
    for side in (-1, 1):
        bx = 480 + side * 255
        bolt = [(bx + side * 35, 95), (bx - side * 25, 235), (bx + side * 20, 235),
                (bx - side * 42, 415), (bx + side * 52, 262), (bx + side * 6, 262)]
        draw_poly_outline(d, bolt, fill=hex_rgb("#FACC15"), outline=INK, width=6)

    # Iconic Pokéball center-stage!
    cx, cy, r = 480, 270, 142
    add_soft_layer(img, lambda ld: ld.ellipse((cx - 185, cy - 185, cx + 185, cy + 185), fill=(254, 240, 138, 165)), blur=26)
    d = ImageDraw.Draw(img)
    d.pieslice((cx - r, cy - r, cx + r, cy + r), 180, 360, fill=hex_rgb("#EF4444"), outline=INK, width=7)
    d.pieslice((cx - r, cy - r, cx + r, cy + r), 0, 180, fill=hex_rgb("#F8FAFC"), outline=INK, width=7)
    d.rectangle((cx - r, cy - 16, cx + r, cy + 16), fill=INK)
    d.ellipse((cx - 42, cy - 42, cx + 42, cy + 42), fill=hex_rgb("#F8FAFC"), outline=INK, width=9)
    d.ellipse((cx - 20, cy - 20, cx + 20, cy + 20), fill=hex_rgb("#E2E8F0"), outline=INK, width=4)
    # Specular highlight
    d.arc((cx - 108, cy - 108, cx + 108, cy + 108), 205, 248, fill=(255, 255, 255, 210), width=12)

    add_editorial_frame(img, hex_rgb("#FACC15"), rng)
    return img


def scene_hababam(rng):
    # Warm nostalgic mansion school courtyard, gleaming brass school bell ringing & chalkboard!
    img = make_gradient_bg(hex_rgb("#78350F"), hex_rgb("#B45309"), hex_rgb("#451A03"),
                           glow_c=hex_rgb("#FDE047"), glow_pos=(0.5, 0.45), glow_r=0.48)
    d = ImageDraw.Draw(img)
    # Historic wooden school mansion facade
    d.rectangle((80, 135, 880, 440), fill=hex_rgb("#FEF3C7"), outline=INK, width=6)
    draw_poly_outline(d, [(50, 140), (480, 45), (910, 140)], fill=hex_rgb("#991B1B"), outline=INK, width=6)
    for wx in (145, 275, 610, 740):
        d.rectangle((wx, 195, wx + 76, 315), fill=hex_rgb("#1E3A5F"), outline=INK, width=5)

    # Gleaming brass school bell ringing center-stage!
    cx, cy = 480, 295
    add_soft_layer(img, lambda ld: ld.ellipse((cx - 150, cy - 150, cx + 150, cy + 150), fill=(250, 204, 21, 140)), blur=26)
    d = ImageDraw.Draw(img)
    # Sound rings
    for side in (-1, 1):
        d.arc((cx + side * 80 - 45, cy - 75, cx + side * 80 + 45, cy + 55),
              -45 if side == 1 else 135, 45 if side == 1 else 225, fill=hex_rgb("#FEF08A"), width=7)
    # Bell handle
    d.rounded_rectangle((cx - 22, cy - 158, cx + 22, cy - 72), radius=14, fill=hex_rgb("#451A03"), outline=INK, width=5)
    # Brass dome
    bell = smooth_closed([
        (cx - 52, cy - 76), (cx + 52, cy - 76), (cx + 82, cy + 32), (cx + 112, cy + 78),
        (cx - 112, cy + 78), (cx - 82, cy + 32),
    ], tension=0.18, steps=8)
    draw_poly_outline(d, bell, fill=hex_rgb("#FACC15"), outline=INK, width=6)
    d.ellipse((cx - 22, cy + 68, cx + 22, cy + 108), fill=hex_rgb("#D97706"), outline=INK, width=5)
    # Warm school tie stripe badge bottom
    d.rectangle((0, 435, W, H), fill=hex_rgb("#1E293B"), outline=INK, width=5)
    add_editorial_frame(img, hex_rgb("#FACC15"), rng)
    return img


def scene_gora(rng):
    # Neon-violet alien planet skyline, glowing saucer UFO beaming cyan light onto Anatolian flying carpet!
    img = make_gradient_bg(hex_rgb("#1E1B4B"), hex_rgb("#4C1D95"), hex_rgb("#312E81"),
                           glow_c=hex_rgb("#22D3EE"), glow_pos=(0.5, 0.35), glow_r=0.48)
    add_stars(img, rng, count=60, y_max=290)
    d = ImageDraw.Draw(img)
    # Twin alien moons
    d.ellipse((115, 72, 195, 152), fill=hex_rgb("#F472B6"), outline=INK, width=4)
    d.ellipse((785, 86, 845, 146), fill=hex_rgb("#FACC15"), outline=INK, width=4)
    # Alien purple mesa horizon
    draw_mountain_range(d, 440, [48, 92, 58, 108, 72, 85, 45], fill=hex_rgb("#2E1065"))

    # Glowing cyan tractor beam
    add_soft_layer(img, lambda ld: ld.polygon([(415, 195), (545, 195), (675, 455), (285, 455)], fill=(34, 211, 238, 120)), blur=18)
    d = ImageDraw.Draw(img)
    # Saucer UFO!
    ux, uy = 480, 170
    d.pieslice((ux - 76, uy - 78, ux + 76, uy + 24), 180, 360, fill=hex_rgb("#7DD3FC"), outline=INK, width=5)
    d.ellipse((ux - 148, uy - 24, ux + 148, uy + 34), fill=hex_rgb("#94A3B8"), outline=INK, width=6)
    for lx in range(ux - 104, ux + 108, 52):
        d.ellipse((lx - 10, uy - 4, lx + 10, uy + 16), fill=hex_rgb("#FACC15"), outline=INK, width=3)

    # Ornate floating Anatolian flying carpet!
    cx, cy = 480, 385
    carpet = [(cx - 165, cy + 12), (cx - 115, cy - 38), (cx + 125, cy - 38), (cx + 175, cy + 12),
              (cx + 120, cy + 44), (cx - 120, cy + 44)]
    draw_poly_outline(d, carpet, fill=hex_rgb("#DC2626"), outline=INK, width=6)
    inner_c = [(cx - 122, cy + 8), (cx - 88, cy - 22), (cx + 92, cy - 22), (cx + 128, cy + 8),
               (cx + 88, cy + 28), (cx - 88, cy + 28)]
    draw_poly_outline(d, inner_c, fill=hex_rgb("#F59E0B"), outline=INK, width=4)
    draw_poly_outline(d, [(cx, cy - 16), (cx + 42, cy + 4), (cx, cy + 22), (cx - 42, cy + 4)],
                      fill=hex_rgb("#1E3A8A"), outline=INK, width=3)
    # Tassels
    for tx, ty in [(cx - 165, cy + 12), (cx + 175, cy + 12), (cx - 120, cy + 44), (cx + 120, cy + 44)]:
        d.line([(tx, ty), (tx, ty + 24)], fill=hex_rgb("#FDE047"), width=6)

    add_editorial_frame(img, hex_rgb("#22D3EE"), rng)
    return img


def scene_inception(rng):
    # Surreal folding city skyline & gleaming silver spinning top!
    img = make_gradient_bg(hex_rgb("#0F172A"), hex_rgb("#1E3A5F"), hex_rgb("#334155"),
                           glow_c=hex_rgb("#38BDF8"), glow_pos=(0.5, 0.48), glow_r=0.45)
    d = ImageDraw.Draw(img)
    # Upper inverted city buildings folding overhead
    for bx, bh, bw in [(60, 120, 75), (150, 165, 85), (255, 110, 70), (620, 130, 80), (720, 175, 85), (825, 115, 75)]:
        d.rectangle((bx, 0, bx + bw, bh), fill=hex_rgb("#0F172A"), outline=INK, width=5)
    # Lower horizon table surface
    d.rectangle((0, 395, W, H), fill=hex_rgb("#1E293B"), outline=INK, width=6)
    # Gleaming spinning top center-stage
    cx, cy = 480, 315
    add_soft_layer(img, lambda ld: ld.ellipse((cx - 130, cy - 110, cx + 130, cy + 110), fill=(56, 189, 248, 120)), blur=24)
    d = ImageDraw.Draw(img)
    d.ellipse((cx - 88, cy + 72, cx + 88, cy + 104), outline=(148, 163, 184, 170), width=4)
    draw_poly_outline(d, [(cx - 14, cy - 115), (cx + 14, cy - 115), (cx + 22, cy - 32), (cx + 108, cy + 8),
                          (cx, cy + 92), (cx - 108, cy + 8), (cx - 22, cy - 32)], fill=hex_rgb("#CBD5E1"), outline=INK, width=6)
    d.line([(cx - 96, cy + 8), (cx + 96, cy + 8)], fill=INK, width=5)
    add_editorial_frame(img, hex_rgb("#38BDF8"), rng)
    return img


def scene_stranger_things(rng):
    # Retro 80s twilight forest, glowing red Upside-Down rift & colorful string of bulbs!
    img = make_gradient_bg(hex_rgb("#09091A"), hex_rgb("#3B0764"), hex_rgb("#7F1D1D"),
                           glow_c=hex_rgb("#EF4444"), glow_pos=(0.5, 0.58), glow_r=0.52)
    add_stars(img, rng, count=45, y_max=240)
    # Glowing crimson rift
    add_soft_layer(img, lambda ld: ld.ellipse((340, 175, 620, 445), fill=(239, 68, 68, 170)), blur=26)
    d = ImageDraw.Draw(img)
    # Dark pine tree silhouettes framing sides
    for tx in (65, 155, 245, 715, 805, 895):
        draw_poly_outline(d, [(tx, 165), (tx - 58, 420), (tx + 58, 420)], fill=hex_rgb("#09090B"), outline=INK, width=4)
    d.rectangle((0, 405, W, H), fill=hex_rgb("#09090B"), outline=INK, width=5)
    # String of glowing retro Christmas lights across top!
    pts = cubic_bezier((60, 125), (320, 225), (640, 225), (900, 125), steps=14)
    d.line(pts, fill=INK, width=5)
    bulb_cols = ["#EF4444", "#FACC15", "#38BDF8", "#22C55E", "#F472B6"]
    for i in range(1, len(pts) - 1, 2):
        bx, by = pts[i]
        bc = hex_rgb(bulb_cols[i % len(bulb_cols)])
        add_soft_layer(img, lambda ld, bx=bx, by=by, bc=bc: ld.ellipse((bx - 24, by - 14, bx + 24, by + 34),
                                                                       fill=(bc[0], bc[1], bc[2], 145)), blur=10)
        d = ImageDraw.Draw(img)
        d.ellipse((bx - 11, by + 2, bx + 11, by + 26), fill=bc, outline=INK, width=3)
    add_editorial_frame(img, hex_rgb("#EF4444"), rng)
    return img


def scene_rick_morty(rng):
    # Swirling neon-green interdimensional portal in starry space!
    img = make_gradient_bg(hex_rgb("#09091A"), hex_rgb("#1E1B4B"), hex_rgb("#0F172A"),
                           glow_c=hex_rgb("#22C55E"), glow_pos=(0.5, 0.5), glow_r=0.5)
    add_stars(img, rng, count=70, y_max=H - 24)
    cx, cy = 480, 270
    add_soft_layer(img, lambda ld: ld.ellipse((cx - 210, cy - 210, cx + 210, cy + 210), fill=(34, 197, 94, 170)), blur=30)
    d = ImageDraw.Draw(img)
    for r, col in [(170, "#15803D"), (136, "#22C55E"), (96, "#86EFAC"), (52, "#FEF08A")]:
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=hex_rgb(col), outline=INK, width=5)
    # Swirl blobs
    for ang_deg in range(0, 360, 45):
        a = math.radians(ang_deg)
        px, py = cx + math.cos(a) * 142, cy + math.sin(a) * 142
        d.ellipse((px - 22, py - 22, px + 22, py + 22), fill=hex_rgb("#4ADE80"), outline=INK, width=4)
    add_editorial_frame(img, hex_rgb("#4ADE80"), rng)
    return img


def scene_dragon_ball(rng):
    # Golden ki mountain aura & gleaming orange 4-star Dragon Ball!
    img = make_gradient_bg(hex_rgb("#7C2D12"), hex_rgb("#EA580C"), hex_rgb("#FACC15"),
                           glow_c=hex_rgb("#FEF08A"), glow_pos=(0.5, 0.48), glow_r=0.52)
    d = ImageDraw.Draw(img)
    draw_mountain_range(d, 445, [70, 145, 95, 165, 105, 130, 65], fill=hex_rgb("#9A3412"))
    cx, cy, r = 480, 265, 140
    add_soft_layer(img, lambda ld: ld.ellipse((cx - 195, cy - 195, cx + 195, cy + 195), fill=(254, 240, 138, 175)), blur=28)
    d = ImageDraw.Draw(img)
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=hex_rgb("#F97316"), outline=INK, width=7)
    d.ellipse((cx - r + 18, cy - r + 18, cx + r - 18, cy + r - 18), fill=hex_rgb("#FB923C"))
    d.ellipse((cx - 88, cy - 96, cx - 18, cy - 42), fill=(255, 255, 255, 180))
    for sx, sy in [(cx - 38, cy - 28), (cx + 38, cy - 28), (cx - 26, cy + 36), (cx + 28, cy + 38)]:
        draw_star(d, sx, sy, 24, 10, fill=hex_rgb("#DC2626"), outline=INK, width=3)
    add_editorial_frame(img, hex_rgb("#FACC15"), rng)
    return img


def scene_tsubasa(rng):
    # Floodlit green stadium pitch & blazing soccer ball streaking across!
    img = make_gradient_bg(hex_rgb("#0F172A"), hex_rgb("#1E3A8A"), hex_rgb("#0369A1"),
                           glow_c=hex_rgb("#FACC15"), glow_pos=(0.55, 0.45), glow_r=0.45)
    d = ImageDraw.Draw(img)
    d.rectangle((0, 355, W, H), fill=hex_rgb("#16A34A"), outline=INK, width=5)
    d.line([(0, 415), (W, 415)], fill=(255, 255, 255, 185), width=6)
    # Blazing fire trail
    add_soft_layer(img, lambda ld: ld.polygon([(120, 340), (490, 175), (535, 325), (140, 430)], fill=(251, 146, 60, 175)), blur=18)
    d = ImageDraw.Draw(img)
    cx, cy, r = 535, 255, 118
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=hex_rgb("#F8FAFC"), outline=INK, width=7)
    # Classic soccer pentagons
    for px, py, pr in [(cx, cy, 34), (cx - 72, cy - 48, 24), (cx + 74, cy - 42, 24), (cx - 64, cy + 62, 24), (cx + 68, cy + 58, 24)]:
        pts = [(px + math.cos(math.radians(a)) * pr, py + math.sin(math.radians(a)) * pr) for a in range(-90, 270, 72)]
        draw_poly_outline(d, pts, fill=INK, outline=INK, width=3)
    add_editorial_frame(img, hex_rgb("#FACC15"), rng)
    return img


def scene_spongebob(rng):
    # Tropical underwater sky with floral clouds & cheerful golden pineapple house!
    img = make_gradient_bg(hex_rgb("#0284C7"), hex_rgb("#38BDF8"), hex_rgb("#7DD3FC"),
                           glow_c=hex_rgb("#FACC15"), glow_pos=(0.5, 0.55), glow_r=0.45)
    d = ImageDraw.Draw(img)
    # Sandy ocean floor
    d.rectangle((0, 410, W, H), fill=hex_rgb("#FDE68A"), outline=INK, width=5)
    # Pineapple leafy crown
    cx, cy = 480, 320
    for ang_deg in (-48, -22, 0, 22, 48):
        a = math.radians(ang_deg - 90)
        tx, ty = cx + math.cos(a) * 190, (cy - 65) + math.sin(a) * 190
        draw_poly_outline(d, [(cx - 24, cy - 75), (tx, ty), (cx + 24, cy - 75)], fill=hex_rgb("#16A34A"), outline=INK, width=5)
    # Golden pineapple body
    d.ellipse((cx - 118, cy - 105, cx + 118, cy + 125), fill=hex_rgb("#F97316"), outline=INK, width=7)
    # Crosshatch lines
    for dx in range(-80, 85, 40):
        d.line([(cx + dx - 30, cy - 75), (cx + dx + 50, cy + 95)], fill=hex_rgb("#C2410C"), width=4)
        d.line([(cx + dx + 30, cy - 75), (cx + dx - 50, cy + 95)], fill=hex_rgb("#C2410C"), width=4)
    # Steel porthole windows & door
    d.ellipse((cx - 72, cy - 42, cx - 22, cy + 8), fill=hex_rgb("#7DD3FC"), outline=hex_rgb("#64748B"), width=8)
    d.ellipse((cx + 22, cy - 42, cx + 72, cy + 8), fill=hex_rgb("#7DD3FC"), outline=hex_rgb("#64748B"), width=8)
    d.rounded_rectangle((cx - 34, cy + 28, cx + 34, cy + 118), radius=30, fill=hex_rgb("#64748B"), outline=INK, width=5)
    add_editorial_frame(img, hex_rgb("#FACC15"), rng)
    return img


def scene_parasite(rng):
    # Minimalist modernist glass house on green lawn split with moody semi-basement window below!
    img = make_gradient_bg(hex_rgb("#0EA5E9"), hex_rgb("#BAE6FD"), hex_rgb("#1E293B"))
    d = ImageDraw.Draw(img)
    # Top sunlit modernist house
    d.rectangle((0, 0, W, 285), fill=hex_rgb("#BAE6FD"))
    d.rectangle((140, 75, 820, 265), fill=hex_rgb("#E2E8F0"), outline=INK, width=6)
    d.rectangle((175, 105, 785, 245), fill=hex_rgb("#FEF08A"), outline=INK, width=5)
    d.rectangle((0, 255, W, 315), fill=hex_rgb("#16A34A"), outline=INK, width=5)
    # Bottom moody concrete semi-basement
    d.rectangle((0, 315, W, H), fill=hex_rgb("#1E293B"), outline=INK, width=6)
    d.rectangle((270, 355, 690, 475), fill=hex_rgb("#334155"), outline=INK, width=6)
    for bx in range(320, 660, 58):
        d.line([(bx, 355), (bx, 475)], fill=INK, width=6)
    add_editorial_frame(img, hex_rgb("#16A34A"), rng)
    return img


def scene_selvi_boylum(rng):
    # Golden sunset highway, vintage red truck & flowing crimson scarf waving in the wind!
    img = make_gradient_bg(hex_rgb("#7C2D12"), hex_rgb("#EA580C"), hex_rgb("#FDE047"),
                           glow_c=hex_rgb("#FEF08A"), glow_pos=(0.5, 0.42), glow_r=0.45)
    draw_sun_disc(img, 480, 225, 68, fill=hex_rgb("#FEF9C3"), halo=(249, 115, 22, 130))
    d = ImageDraw.Draw(img)
    draw_mountain_range(d, 355, [42, 78, 52, 65, 82, 48, 35], fill=hex_rgb("#78350F"))
    d.rectangle((0, 355, W, H), fill=hex_rgb("#451A03"), outline=INK, width=5)
    # Flowing crimson scarf wave across sky!
    scarf = smooth_closed([
        (110, 215), (320, 155), (560, 210), (850, 130),
        (835, 195), (555, 275), (325, 222), (125, 270)
    ], tension=0.22, steps=10)
    draw_poly_outline(d, scarf, fill=hex_rgb("#DC2626"), outline=INK, width=6)
    # Vintage red truck silhouette below
    tx, ty = 325, 315
    d.rounded_rectangle((tx, ty, tx + 185, ty + 95), radius=10, fill=hex_rgb("#991B1B"), outline=INK, width=5)
    d.rounded_rectangle((tx + 185, ty + 22, tx + 295, ty + 95), radius=14, fill=hex_rgb("#DC2626"), outline=INK, width=5)
    d.rectangle((tx + 205, ty + 34, tx + 265, ty + 66), fill=hex_rgb("#FEF08A"), outline=INK, width=4)
    for wx in (tx + 55, tx + 245):
        d.ellipse((wx - 28, ty + 74, wx + 28, ty + 130), fill=hex_rgb("#18181B"), outline=INK, width=5)
        d.ellipse((wx - 11, ty + 91, wx + 11, ty + 113), fill=hex_rgb("#E2E8F0"))
    add_editorial_frame(img, hex_rgb("#DC2626"), rng)
    return img


def scene_muhtesem_yuzyil(rng):
    # Golden Ottoman palace domes & emerald jewel medallion at sunset!
    img = make_gradient_bg(hex_rgb("#450A0A"), hex_rgb("#991B1B"), hex_rgb("#D97706"),
                           glow_c=hex_rgb("#FACC15"), glow_pos=(0.5, 0.44), glow_r=0.48)
    d = ImageDraw.Draw(img)
    # Ottoman palace domes silhouette
    d.pieslice((315, 225, 645, 515), 180, 360, fill=hex_rgb("#2A0A10"), outline=INK, width=5)
    d.pieslice((125, 295, 345, 515), 180, 360, fill=hex_rgb("#2A0A10"), outline=INK, width=5)
    d.pieslice((615, 295, 835, 515), 180, 360, fill=hex_rgb("#2A0A10"), outline=INK, width=5)
    for mx in (190, 770):
        d.rectangle((mx - 12, 125, mx + 12, 420), fill=hex_rgb("#2A0A10"), outline=INK, width=4)
        draw_poly_outline(d, [(mx - 16, 125), (mx, 68), (mx + 16, 125)], fill=hex_rgb("#2A0A10"), outline=INK, width=4)
    # Gleaming emerald-and-gold sultana ring/medallion
    cx, cy = 480, 265
    add_soft_layer(img, lambda ld: ld.ellipse((cx - 140, cy - 140, cx + 140, cy + 140), fill=(16, 185, 129, 130)), blur=26)
    d = ImageDraw.Draw(img)
    d.ellipse((cx - 98, cy - 118, cx + 98, cy + 118), fill=hex_rgb("#FACC15"), outline=INK, width=6)
    gem = [(cx, cy - 88), (cx + 68, cy - 22), (cx + 46, cy + 78), (cx, cy + 92), (cx - 46, cy + 78), (cx - 68, cy - 22)]
    draw_poly_outline(d, gem, fill=hex_rgb("#10B981"), outline=INK, width=5)
    draw_poly_outline(d, [(cx, cy - 52), (cx + 34, cy - 10), (cx, cy + 52), (cx - 34, cy - 10)],
                      fill=hex_rgb("#6EE7B7"), outline=INK, width=3)
    add_editorial_frame(img, hex_rgb("#FACC15"), rng)
    return img


def scene_peaky_blinders(rng):
    # Industrial Birmingham brick canal, glowing furnace sparks & flat-cap + golden pocket watch!
    img = make_gradient_bg(hex_rgb("#0C0A09"), hex_rgb("#292524"), hex_rgb("#1C1917"),
                           glow_c=hex_rgb("#F59E0B"), glow_pos=(0.5, 0.48), glow_r=0.48)
    d = ImageDraw.Draw(img)
    # Factory smokestacks
    for sx in (110, 220, 725, 830):
        d.rectangle((sx, 115, sx + 42, 415), fill=hex_rgb("#1C1917"), outline=INK, width=5)
    d.rectangle((0, 385, W, H), fill=hex_rgb("#0C0A09"), outline=INK, width=5)
    # Golden pocket watch center-stage
    cx, cy = 480, 285
    add_soft_layer(img, lambda ld: ld.ellipse((cx - 145, cy - 145, cx + 145, cy + 145), fill=(245, 158, 11, 110)), blur=26)
    d = ImageDraw.Draw(img)
    d.ellipse((cx - 26, cy - 165, cx + 26, cy - 115), outline=hex_rgb("#F59E0B"), width=10)
    d.ellipse((cx - 118, cy - 118, cx + 118, cy + 118), fill=hex_rgb("#D97706"), outline=INK, width=6)
    d.ellipse((cx - 94, cy - 94, cx + 94, cy + 94), fill=hex_rgb("#FEF3C7"), outline=INK, width=5)
    for ang_deg in range(0, 360, 30):
        a = math.radians(ang_deg)
        d.line([(cx + math.cos(a) * 72, cy + math.sin(a) * 72), (cx + math.cos(a) * 86, cy + math.sin(a) * 86)], fill=INK, width=4)
    d.line([(cx, cy), (cx, cy - 62)], fill=INK, width=7)
    d.line([(cx, cy), (cx + 46, cy + 18)], fill=INK, width=6)
    add_bokeh(img, rng, hex_rgb("#F97316"), count=14)
    add_editorial_frame(img, hex_rgb("#F59E0B"), rng)
    return img


def scene_spirited_away(rng):
    # Enchanted crimson Japanese bathhouse bridge over glowing lantern-lit river at twilight!
    img = make_gradient_bg(hex_rgb("#1E1B4B"), hex_rgb("#5B21B6"), hex_rgb("#9D174D"),
                           glow_c=hex_rgb("#FBBF24"), glow_pos=(0.5, 0.52), glow_r=0.48)
    add_stars(img, rng, count=42, y_max=220)
    d = ImageDraw.Draw(img)
    draw_water_waves(d, 370, hex_rgb("#1E1B4B"), (251, 191, 36, 130), rng, lines=12)
    # Layered pagoda roof silhouettes
    for ry, rw in [(230, 320), (165, 240), (112, 165)]:
        draw_poly_outline(d, [(480 - rw, ry + 42), (480 - rw * 0.72, ry), (480 + rw * 0.72, ry), (480 + rw, ry + 42)],
                          fill=hex_rgb("#7F1D1D"), outline=INK, width=5)
    # Warm lit windows
    d.rectangle((355, 272, 605, 360), fill=hex_rgb("#F59E0B"), outline=INK, width=5)
    # Iconic arched crimson bridge
    d.arc((110, 295, 850, 560), 180, 360, fill=hex_rgb("#DC2626"), width=26)
    d.arc((110, 295, 850, 560), 180, 360, fill=INK, width=6)
    # Floating glowing paper lanterns
    for lx, ly in [(215, 240), (745, 240), (310, 315), (650, 315)]:
        add_soft_layer(img, lambda ld, lx=lx, ly=ly: ld.ellipse((lx - 44, ly - 44, lx + 44, ly + 44), fill=(251, 191, 36, 135)), blur=14)
        d = ImageDraw.Draw(img)
        d.ellipse((lx - 18, ly - 24, lx + 18, ly + 24), fill=hex_rgb("#EF4444"), outline=INK, width=4)
        d.ellipse((lx - 8, ly - 10, lx + 8, ly + 10), fill=hex_rgb("#FEF08A"))
    add_editorial_frame(img, hex_rgb("#FBBF24"), rng)
    return img


def scene_totoro(rng):
    # Lush rainy emerald forest bus stop, glowing yellow lamp & bright red umbrella!
    img = make_gradient_bg(hex_rgb("#064E3B"), hex_rgb("#047857"), hex_rgb("#065F46"),
                           glow_c=hex_rgb("#FEF08A"), glow_pos=(0.35, 0.35), glow_r=0.42)
    d = ImageDraw.Draw(img)
    # Tall misty forest tree trunks
    for tx, tw in [(55, 48), (180, 38), (740, 42), (855, 52)]:
        d.rectangle((tx, 0, tx + tw, 440), fill=hex_rgb("#022C22"), outline=INK, width=5)
    d.rectangle((0, 420, W, H), fill=hex_rgb("#064E3B"), outline=INK, width=5)
    # Glowing woodland bus stop sign
    d.rectangle((275, 215, 289, 435), fill=hex_rgb("#94A3B8"), outline=INK, width=4)
    add_soft_layer(img, lambda ld: ld.ellipse((215, 135, 355, 275), fill=(253, 224, 71, 145)), blur=22)
    d = ImageDraw.Draw(img)
    d.ellipse((242, 162, 322, 242), fill=hex_rgb("#FEF08A"), outline=INK, width=5)
    # Bright red umbrella!
    ux, uy = 540, 285
    d.pieslice((ux - 142, uy - 95, ux + 142, uy + 85), 180, 360, fill=hex_rgb("#EF4444"), outline=INK, width=6)
    d.line([(ux, uy - 108), (ux, uy + 135)], fill=INK, width=8)
    d.arc((ux, uy + 112, ux + 34, uy + 148), 0, 180, fill=INK, width=8)
    add_rain(img, rng, count=85, color=(209, 250, 229, 95))
    add_editorial_frame(img, hex_rgb("#FEF08A"), rng)
    return img


def scene_naruto(rng):
    # Warm sunset over cliffside village & glowing cyan swirling energy orb!
    img = make_gradient_bg(hex_rgb("#7C2D12"), hex_rgb("#F97316"), hex_rgb("#FACC15"),
                           glow_c=hex_rgb("#38BDF8"), glow_pos=(0.5, 0.5), glow_r=0.42)
    d = ImageDraw.Draw(img)
    draw_mountain_range(d, 415, [85, 135, 125, 165, 130, 110, 75], fill=hex_rgb("#78350F"))
    cx, cy = 480, 270
    add_soft_layer(img, lambda ld: ld.ellipse((cx - 175, cy - 175, cx + 175, cy + 175), fill=(56, 189, 248, 175)), blur=26)
    d = ImageDraw.Draw(img)
    d.ellipse((cx - 118, cy - 118, cx + 118, cy + 118), fill=hex_rgb("#38BDF8"), outline=INK, width=6)
    for r in (90, 62, 34):
        d.arc((cx - r, cy - r, cx + r, cy + r), 20, 260, fill=hex_rgb("#E0F2FE"), width=7)
    d.ellipse((cx - 24, cy - 24, cx + 24, cy + 24), fill=(255, 255, 255, 240))
    add_editorial_frame(img, hex_rgb("#38BDF8"), rng)
    return img


def scene_demon_slayer(rng):
    # Moonlit bamboo forest, crashing turquoise wave arc & green-black checkered haori border!
    img = make_gradient_bg(hex_rgb("#022C22"), hex_rgb("#065F46"), hex_rgb("#0F172A"),
                           glow_c=hex_rgb("#38BDF8"), glow_pos=(0.5, 0.45), glow_r=0.48)
    draw_crescent_moon(img, 760, 118, 48)
    d = ImageDraw.Draw(img)
    # Bamboo stalks
    for bx in (85, 155, 235, 740, 825, 890):
        d.rectangle((bx, 0, bx + 20, H), fill=hex_rgb("#064E3B"), outline=INK, width=4)
        for ky in range(60, H, 95):
            d.line([(bx - 2, ky), (bx + 22, ky)], fill=INK, width=5)
    # Dramatic crashing turquoise water wave!
    wave = smooth_closed([
        (160, 445), (310, 275), (495, 175), (655, 225), (605, 285),
        (510, 245), (415, 315), (685, 375), (810, 465), (160, 465)
    ], tension=0.22, steps=10)
    draw_poly_outline(d, wave, fill=hex_rgb("#06B6D4"), outline=INK, width=6)
    # Checkered haori strip bottom
    sq = 32
    for x in range(0, W, sq):
        c = hex_rgb("#10B981") if (x // sq) % 2 == 0 else hex_rgb("#18181B")
        d.rectangle((x, H - 46, x + sq, H), fill=c, outline=INK, width=3)
    add_editorial_frame(img, hex_rgb("#10B981"), rng)
    return img


def scene_ezel(rng):
    # Emerald velvet poker table, golden chips, playing cards & dark crimson rose!
    img = make_gradient_bg(hex_rgb("#052E16"), hex_rgb("#14532D"), hex_rgb("#022C22"),
                           glow_c=hex_rgb("#F59E0B"), glow_pos=(0.5, 0.45), glow_r=0.45)
    d = ImageDraw.Draw(img)
    # Tilted playing cards (no letters, pure crimson diamond & black spade emblems!)
    for cx, cy, ang, sym in [(420, 255, -14, "spade"), (545, 255, 14, "diamond")]:
        card = Image.new("RGBA", (170, 235), (0, 0, 0, 0))
        cd = ImageDraw.Draw(card)
        cd.rounded_rectangle((8, 8, 162, 227), radius=18, fill=hex_rgb("#FEFCE8"), outline=INK, width=6)
        if sym == "diamond":
            draw_poly_outline(cd, [(85, 62), (128, 118), (85, 174), (42, 118)], fill=hex_rgb("#DC2626"), outline=INK, width=4)
        else:
            draw_poly_outline(cd, [(85, 58), (126, 114), (108, 146), (85, 126), (62, 146), (44, 114)], fill=INK, outline=INK, width=3)
            draw_poly_outline(cd, [(85, 122), (104, 172), (66, 172)], fill=INK, outline=INK, width=3)
        rc = card.rotate(ang, resample=Image.Resampling.BICUBIC, expand=True)
        img.alpha_composite(rc, (cx - rc.width // 2, cy - rc.height // 2))
    # Poker chips foreground
    d = ImageDraw.Draw(img)
    for px, py, col in [(310, 415, "#DC2626"), (385, 435, "#F59E0B"), (620, 425, "#1E293B")]:
        d.ellipse((px - 44, py - 24, px + 44, py + 24), fill=hex_rgb(col), outline=INK, width=5)
        d.ellipse((px - 26, py - 13, px + 26, py + 13), outline=hex_rgb("#F8FAFC"), width=4)
    add_editorial_frame(img, hex_rgb("#F59E0B"), rng)
    return img


def scene_kurtlar_vadisi(rng):
    # Moonlit Bosphorus bridge silhouette & howling wolf on rocky cliff!
    img = make_gradient_bg(hex_rgb("#090D16"), hex_rgb("#1E293B"), hex_rgb("#0F172A"),
                           glow_c=hex_rgb("#F59E0B"), glow_pos=(0.5, 0.36), glow_r=0.44)
    add_stars(img, rng, count=48, y_max=250)
    draw_sun_disc(img, 480, 190, 96, fill=hex_rgb("#FEF3C7"), halo=(245, 158, 11, 125))
    d = ImageDraw.Draw(img)
    # Suspension bridge towers distant
    for tx in (210, 750):
        d.rectangle((tx - 10, 210, tx + 10, 395), fill=hex_rgb("#1E293B"), outline=INK, width=4)
    d.arc((210, 175, 750, 395), 0, 180, fill=INK, width=5)
    d.line([(0, 345), (W, 345)], fill=INK, width=8)
    # Rocky cliff & howling wolf silhouette center
    draw_poly_outline(d, [(265, 540), (355, 395), (605, 395), (695, 540)], fill=hex_rgb("#0F172A"), outline=INK, width=6)
    wolf = [
        (430, 398), (442, 315), (465, 265), (478, 222), (492, 238),
        (518, 206), (528, 224), (504, 262), (512, 310), (545, 365), (538, 398)
    ]
    draw_poly_outline(d, wolf, fill=INK, outline=hex_rgb("#F59E0B"), width=3)
    add_editorial_frame(img, hex_rgb("#F59E0B"), rng)
    return img


def scene_avrupa_yakasi(rng):
    # Vibrant Nişantaşı art-deco facade, cozy café awning & iconic blue-white striped balcony!
    img = make_gradient_bg(hex_rgb("#1E3A8A"), hex_rgb("#2563EB"), hex_rgb("#1E1B4B"),
                           glow_c=hex_rgb("#FBBF24"), glow_pos=(0.5, 0.45), glow_r=0.45)
    d = ImageDraw.Draw(img)
    d.rectangle((140, 58, 820, 480), fill=hex_rgb("#FEF3C7"), outline=INK, width=6)
    # Blue-and-white vertical striped Gaffur tribute balcony curtain center!
    for x in range(365, 595, 24):
        c = hex_rgb("#2563EB") if ((x - 365) // 24) % 2 == 0 else hex_rgb("#F8FAFC")
        d.rectangle((x, 125, x + 24, 305), fill=c)
    d.rectangle((365, 125, 595, 305), outline=INK, width=5)
    # Red-and-white café awning bottom
    for i, x in enumerate(range(140, 820, 68)):
        c = hex_rgb("#DC2626") if i % 2 == 0 else hex_rgb("#F8FAFC")
        d.rectangle((x, 345, x + 68, 412), fill=c, outline=INK, width=4)
    # Warm café windows
    for wx in (190, 665):
        d.rounded_rectangle((wx, 135, wx + 105, 285), radius=16, fill=hex_rgb("#F59E0B"), outline=INK, width=5)
    add_editorial_frame(img, hex_rgb("#FBBF24"), rng)
    return img


def scene_tosun_pasa(rng):
    # Golden desert dunes, oasis palms & jeweled Ottoman Pasha turban!
    img = make_gradient_bg(hex_rgb("#78350F"), hex_rgb("#D97706"), hex_rgb("#FDE047"),
                           glow_c=hex_rgb("#FEF08A"), glow_pos=(0.5, 0.36), glow_r=0.46)
    draw_crescent_moon(img, 765, 112, 44)
    d = ImageDraw.Draw(img)
    draw_mountain_range(d, 415, [45, 95, 60, 85, 105, 55, 40], fill=hex_rgb("#B45309"))
    d.rectangle((0, 410, W, H), fill=hex_rgb("#92400E"), outline=INK, width=5)
    # Ornate white-and-gold Pasha turban with crimson feather plume!
    cx, cy = 480, 295
    # Plume feather
    draw_poly_outline(d, [(cx, cy - 95), (cx - 28, cy - 185), (cx + 12, cy - 205), (cx + 32, cy - 155), (cx + 14, cy - 95)],
                      fill=hex_rgb("#DC2626"), outline=INK, width=5)
    # Wrapped turban dome
    d.ellipse((cx - 135, cy - 95, cx + 135, cy + 72), fill=hex_rgb("#F8FAFC"), outline=INK, width=6)
    d.arc((cx - 125, cy - 65, cx + 125, cy + 55), 10, 170, fill=hex_rgb("#CBD5E1"), width=8)
    d.rounded_rectangle((cx - 115, cy + 12, cx + 115, cy + 62), radius=24, fill=hex_rgb("#FACC15"), outline=INK, width=5)
    # Ruby brooch
    d.ellipse((cx - 22, cy - 88, cx + 22, cy - 38), fill=hex_rgb("#DC2626"), outline=hex_rgb("#FACC15"), width=6)
    add_editorial_frame(img, hex_rgb("#FACC15"), rng)
    return img


def scene_forrest_gump(rng):
    # Sunlit park bench under oak sky & floating white feather!
    img = make_gradient_bg(hex_rgb("#0284C7"), hex_rgb("#38BDF8"), hex_rgb("#FEF08A"),
                           glow_c=hex_rgb("#FEF9C3"), glow_pos=(0.5, 0.35), glow_r=0.45)
    add_clouds(img, rng, count=4, y_min=55, y_max=150)
    d = ImageDraw.Draw(img)
    d.rectangle((0, 375, W, H), fill=hex_rgb("#16A34A"), outline=INK, width=5)
    # Classic wooden park bench
    for by in (305, 342, 385):
        d.rounded_rectangle((225, by, 735, by + 26), radius=6, fill=hex_rgb("#92400E"), outline=INK, width=5)
    for bx in (265, 695):
        d.rectangle((bx - 12, 300, bx + 12, 465), fill=hex_rgb("#1E293B"), outline=INK, width=4)
    # Drifting white feather center sky
    fx, fy = 480, 185
    feather = smooth_closed([(fx - 95, fy + 25), (fx - 25, fy - 35), (fx + 95, fy - 42), (fx + 45, fy + 18), (fx - 40, fy + 38)],
                            tension=0.22, steps=10)
    draw_poly_outline(d, feather, fill=hex_rgb("#FFFFFF"), outline=INK, width=5)
    d.line([(fx - 108, fy + 32), (fx + 86, fy - 34)], fill=INK, width=4)
    add_editorial_frame(img, hex_rgb("#FEF08A"), rng)
    return img


def scene_fight_club(rng):
    # Neon-grunge night alley & iconic glossy pink bar of soap!
    img = make_gradient_bg(hex_rgb("#18181B"), hex_rgb("#3F0D26"), hex_rgb("#09090B"),
                           glow_c=hex_rgb("#F472B6"), glow_pos=(0.5, 0.5), glow_r=0.48)
    add_bokeh(img, rng, hex_rgb("#F472B6"), count=14)
    add_bokeh(img, rng, hex_rgb("#38BDF8"), count=8)
    # Glossy pink soap bar tilted
    soap = Image.new("RGBA", (360, 220), (0, 0, 0, 0))
    sd = ImageDraw.Draw(soap)
    sd.rounded_rectangle((24, 34, 336, 194), radius=46, fill=hex_rgb("#EC4899"), outline=INK, width=7)
    sd.rounded_rectangle((44, 52, 316, 176), radius=34, fill=hex_rgb("#F472B6"), outline=INK, width=5)
    sd.rounded_rectangle((70, 72, 230, 92), radius=10, fill=(255, 255, 255, 165))
    rs = soap.rotate(-12, resample=Image.Resampling.BICUBIC, expand=True)
    img.alpha_composite(rs, (480 - rs.width // 2, 270 - rs.height // 2))
    add_editorial_frame(img, hex_rgb("#F472B6"), rng)
    return img


def scene_the_office(rng):
    # Sunlit venetian blinds, steaming mug & amber jelly stapler!
    img = make_gradient_bg(hex_rgb("#0EA5E9"), hex_rgb("#38BDF8"), hex_rgb("#E2E8F0"))
    d = ImageDraw.Draw(img)
    # Office venetian blinds
    for y in range(45, 345, 28):
        d.rectangle((80, y, 880, y + 14), fill=hex_rgb("#F8FAFC"), outline=INK, width=3)
    # Desk
    d.rectangle((0, 345, W, H), fill=hex_rgb("#D97706"), outline=INK, width=6)
    # Steaming white mug center
    mx, my = 480, 325
    d.arc((mx + 42, my - 42, mx + 112, my + 38), 270, 90, fill=hex_rgb("#F8FAFC"), width=18)
    d.arc((mx + 42, my - 42, mx + 112, my + 38), 270, 90, fill=INK, width=5)
    d.rounded_rectangle((mx - 64, my - 68, mx + 64, my + 68), radius=18, fill=hex_rgb("#F8FAFC"), outline=INK, width=6)
    d.ellipse((mx - 24, my - 24, mx + 24, my + 24), fill=hex_rgb("#FACC15"), outline=INK, width=4)
    # Paper airplane flying top-left
    draw_poly_outline(d, [(180, 155), (345, 110), (245, 205)], fill=hex_rgb("#FFFFFF"), outline=INK, width=5)
    add_editorial_frame(img, hex_rgb("#FACC15"), rng)
    return img


def scene_death_note(rng):
    # Gothic crimson moon, dark notebook, glossy red apple & drifting white feather!
    img = make_gradient_bg(hex_rgb("#09090B"), hex_rgb("#2C0A14"), hex_rgb("#09090B"),
                           glow_c=hex_rgb("#DC2626"), glow_pos=(0.5, 0.45), glow_r=0.45)
    d = ImageDraw.Draw(img)
    # Dark hardcover notebook
    d.rounded_rectangle((315, 115, 585, 445), radius=14, fill=hex_rgb("#18181B"), outline=INK, width=6)
    d.rectangle((315, 115, 355, 445), fill=hex_rgb("#27272A"), outline=INK, width=5)
    d.rectangle((385, 175, 545, 205), fill=hex_rgb("#E2E8F0"), outline=INK, width=3)
    # Glossy crimson apple foreground right
    ax, ay = 610, 345
    add_soft_layer(img, lambda ld: ld.ellipse((ax - 95, ay - 95, ax + 95, ay + 95), fill=(220, 38, 38, 130)), blur=20)
    d = ImageDraw.Draw(img)
    d.ellipse((ax - 62, ay - 54, ax + 62, ay + 64), fill=hex_rgb("#DC2626"), outline=INK, width=6)
    d.line([(ax, ay - 52), (ax + 12, ay - 86)], fill=hex_rgb("#78350F"), width=7)
    d.ellipse((ax - 38, ay - 32, ax - 12, ay - 8), fill=(255, 255, 255, 175))
    add_editorial_frame(img, hex_rgb("#DC2626"), rng)
    return img


def scene_simpsons(rng):
    # Bright cartoon blue sky, puffy clouds & iconic pink sprinkle donut!
    img = make_gradient_bg(hex_rgb("#0EA5E9"), hex_rgb("#38BDF8"), hex_rgb("#7DD3FC"),
                           glow_c=hex_rgb("#FEF08A"), glow_pos=(0.5, 0.5), glow_r=0.45)
    add_clouds(img, rng, count=6, y_min=55, y_max=430)
    cx, cy = 480, 270
    donut = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    dd = ImageDraw.Draw(donut)
    dd.ellipse((cx - 142, cy - 142, cx + 142, cy + 142), fill=hex_rgb("#F59E0B"), outline=INK, width=7)
    dd.ellipse((cx - 126, cy - 126, cx + 126, cy + 126), fill=hex_rgb("#F472B6"), outline=INK, width=5)
    # Colorful sprinkles
    spr_cols = ["#FACC15", "#38BDF8", "#22C55E", "#FFFFFF", "#EF4444"]
    for i in range(18):
        a = math.radians(i * 20)
        r = 78 + (i % 3) * 16
        sx, sy = cx + math.cos(a) * r, cy + math.sin(a) * r
        dd.line([(sx - 9, sy - 4), (sx + 9, sy + 4)], fill=hex_rgb(spr_cols[i % len(spr_cols)]), width=7)
    # Cut center hole
    mask = Image.new("L", (W, H), 255)
    ImageDraw.Draw(mask).ellipse((cx - 48, cy - 48, cx + 48, cy + 48), fill=0)
    donut.putalpha(Image.composite(donut.split()[3], Image.new("L", (W, H), 0), mask))
    img.alpha_composite(donut)
    d = ImageDraw.Draw(img)
    d.ellipse((cx - 48, cy - 48, cx + 48, cy + 48), outline=INK, width=6)
    add_editorial_frame(img, hex_rgb("#FACC15"), rng)
    return img


def scene_tom_jerry(rng):
    # Warm wooden baseboard, cozy arched mouse hole & golden Swiss cheese wedge!
    img = make_gradient_bg(hex_rgb("#FEF3C7"), hex_rgb("#FDE68A"), hex_rgb("#D97706"))
    d = ImageDraw.Draw(img)
    d.rectangle((0, 375, W, H), fill=hex_rgb("#92400E"), outline=INK, width=6)
    # Arched mouse hole
    d.pieslice((165, 195, 365, 455), 180, 360, fill=hex_rgb("#18181B"), outline=INK, width=6)
    d.rectangle((165, 325, 365, 385), fill=hex_rgb("#18181B"), outline=INK, width=6)
    # Golden Swiss cheese wedge right
    cx, cy = 605, 345
    draw_poly_outline(d, [(cx - 125, cy + 45), (cx + 125, cy + 45), (cx + 125, cy - 55), (cx - 125, cy - 8)],
                      fill=hex_rgb("#FACC15"), outline=INK, width=6)
    draw_poly_outline(d, [(cx - 125, cy - 8), (cx + 125, cy - 55), (cx + 25, cy - 110)],
                      fill=hex_rgb("#FEF08A"), outline=INK, width=6)
    for hx, hy, hr in [(cx - 32, cy + 12, 16), (cx + 42, cy - 4, 22), (cx + 84, cy + 20, 12)]:
        d.ellipse((hx - hr, hy - hr, hx + hr, hy + hr), fill=hex_rgb("#D97706"), outline=INK, width=4)
    add_editorial_frame(img, hex_rgb("#F59E0B"), rng)
    return img


def scene_seventh_seal(rng):
    # Art-house monochrome Baltic shore at dusk & crisp chess board!
    img = make_gradient_bg(hex_rgb("#18181B"), hex_rgb("#3F3F46"), hex_rgb("#09090B"),
                           glow_c=hex_rgb("#E4E4E7"), glow_pos=(0.5, 0.35), glow_r=0.45)
    d = ImageDraw.Draw(img)
    draw_water_waves(d, 315, hex_rgb("#27272A"), (228, 228, 231, 120), rng, lines=10)
    # Perspective chessboard foreground
    for row in range(4):
        for col in range(6):
            x0 = 240 + col * 80
            y0 = 335 + row * 42
            c = hex_rgb("#F4F4F5") if (row + col) % 2 == 0 else hex_rgb("#18181B")
            d.rectangle((x0, y0, x0 + 80, y0 + 42), fill=c, outline=INK, width=3)
    # King & Knight chess pieces
    for px, py, col in [(395, 295, "#F4F4F5"), (565, 295, "#18181B")]:
        c = hex_rgb(col)
        draw_poly_outline(d, [(px - 36, py + 85), (px + 36, py + 85), (px + 20, py - 25), (px - 20, py - 25)],
                          fill=c, outline=INK, width=5)
        d.ellipse((px - 28, py - 68, px + 28, py - 18), fill=c, outline=INK, width=5)
        d.line([(px, py - 95), (px, py - 62)], fill=hex_rgb("#E4E4E7"), width=7)
        d.line([(px - 14, py - 82), (px + 14, py - 82)], fill=hex_rgb("#E4E4E7"), width=7)
    add_editorial_frame(img, hex_rgb("#E4E4E7"), rng)
    return img


def scene_planet_earth(rng):
    # Sweeping alpine mountain peaks, turquoise river & soaring golden sun!
    img = make_gradient_bg(hex_rgb("#0284C7"), hex_rgb("#38BDF8"), hex_rgb("#BAE6FD"),
                           glow_c=hex_rgb("#FEF08A"), glow_pos=(0.5, 0.25), glow_r=0.42)
    draw_sun_disc(img, 480, 128, 56)
    d = ImageDraw.Draw(img)
    draw_mountain_range(d, 375, [110, 195, 130, 235, 155, 205, 115], fill=hex_rgb("#334155"), snow_cap=hex_rgb("#F8FAFC"))
    draw_mountain_range(d, 440, [65, 115, 85, 105, 125, 78, 55], fill=hex_rgb("#15803D"))
    # Winding turquoise river
    draw_poly_outline(d, [(440, 385), (520, 385), (620, 540), (340, 540)], fill=hex_rgb("#06B6D4"), outline=INK, width=5)
    add_editorial_frame(img, hex_rgb("#38BDF8"), rng)
    return img


def scene_blue_planet(rng):
    # Deep bioluminescent ocean abyss & majestic whale silhouette!
    img = make_gradient_bg(hex_rgb("#0284C7"), hex_rgb("#0369A1"), hex_rgb("#082F49"),
                           glow_c=hex_rgb("#22D3EE"), glow_pos=(0.5, 0.2), glow_r=0.48)
    add_soft_layer(img, lambda ld: ld.polygon([(340, 0), (620, 0), (740, 480), (220, 480)], fill=(125, 211, 252, 85)), blur=24)
    d = ImageDraw.Draw(img)
    # Majestic whale silhouette
    whale = smooth_closed([
        (210, 295), (340, 205), (555, 210), (685, 265), (760, 215), (735, 285),
        (785, 335), (670, 315), (535, 355), (320, 345)
    ], tension=0.22, steps=10)
    draw_poly_outline(d, whale, fill=hex_rgb("#0F172A"), outline=INK, width=6)
    add_bokeh(img, rng, hex_rgb("#7DD3FC"), count=18)
    add_editorial_frame(img, hex_rgb("#22D3EE"), rng)
    return img


# Map show IDs to bespoke scene functions
BESPOKE_SCENES = {
    "tr_001": scene_sahsiyet,
    "tr_002": scene_prens,
    "tr_003": scene_gibi,
    "tr_004": scene_bir_baskadir,
    "tr_005": scene_leyla_mecnun,
    "tr_006": scene_behzat_c,
    "trs_007": scene_ezel,
    "trs_008": scene_kurtlar_vadisi,
    "trs_010": scene_avrupa_yakasi,
    "trs_011": scene_muhtesem_yuzyil,
    "trm_001": scene_hababam,
    "trm_028": scene_hababam,
    "trm_002": scene_tosun_pasa,
    "trm_006": scene_selvi_boylum,
    "trm_030": scene_gora,
    "show_001": scene_breaking_bad,
    "show_002": scene_chernobyl,
    "show_003": scene_sopranos,
    "show_004": scene_planet_earth,
    "show_006": scene_planet_earth,
    "show_008": scene_blue_planet,
    "show_012": scene_got,
    "show_016": scene_rick_morty,
    "show_020": scene_sherlock,
    "show_024": scene_the_office,
    "show_075": scene_the_office,
    "show_032": scene_peaky_blinders,
    "show_034": scene_death_note,
    "show_053": scene_stranger_things,
    "show_073": scene_friends,
    "show_100": scene_simpsons,
    "movie_001": scene_shawshank,
    "movie_002": scene_godfather,
    "movie_006": scene_godfather,
    "movie_003": scene_dark_knight,
    "movie_066": scene_dark_knight,
    "movie_005": scene_pulp_fiction,
    "movie_007": scene_lotr,
    "movie_009": scene_lotr,
    "movie_010": scene_lotr,
    "movie_012": scene_forrest_gump,
    "movie_013": scene_inception,
    "movie_014": scene_fight_club,
    "movie_015": scene_star_wars,
    "movie_029": scene_star_wars,
    "movie_076": scene_star_wars,
    "movie_016": scene_matrix,
    "movie_017": scene_interstellar,
    "movie_030": scene_spirited_away,
    "kor_001": scene_squid_game,
    "kor_002": scene_parasite,
    "ani_001": scene_one_piece,
    "ani_002": scene_naruto,
    "ani_003": scene_dragon_ball,
    "ani_004": scene_demon_slayer,
    "ani_018": scene_totoro,
    "crt_001": scene_smurfs,
    "crt_004": scene_tom_jerry,
    "crt_007": scene_tsubasa,
    "crt_008": scene_pokemon,
    "crt_023": scene_spongebob,
    "art_005": scene_seventh_seal,
}


# ---------------------------------------------------------------------------
# MODULAR 2D EDITORIAL SCENE COMPOSER (for all remaining 411+ titles!)
# ---------------------------------------------------------------------------

PALETTES = {
    "crime_noir":    ("#0B0F1A", "#1E293B", "#0F172A", "#EF4444", "#F59E0B"),
    "crime_amber":   ("#18100C", "#451A03", "#1C1917", "#F59E0B", "#FEF08A"),
    "drama_dusk":    ("#1E1B4B", "#4C1D95", "#9D174D", "#FDBA74", "#FEF08A"),
    "drama_golden":  ("#451A03", "#B45309", "#F59E0B", "#FEF08A", "#FDE68A"),
    "drama_teal":    ("#042F2E", "#0F766E", "#134E4A", "#FBBF24", "#5EEAD4"),
    "comedy_pop":    ("#0284C7", "#38BDF8", "#FACC15", "#F43F5E", "#FEF08A"),
    "comedy_warm":   ("#9A3412", "#EA580C", "#FACC15", "#FEF08A", "#38BDF8"),
    "scifi_cyber":   ("#020617", "#1E1B4B", "#312E81", "#22D3EE", "#E879F9"),
    "scifi_cosmos":  ("#030712", "#0F172A", "#1E3A5F", "#38BDF8", "#FACC15"),
    "fantasy_royal": ("#1E1042", "#4C1D95", "#1E1B4B", "#FACC15", "#C084FC"),
    "fantasy_emerald":("#022C22", "#065F46", "#047857", "#FDE047", "#34D399"),
    "mystery_fog":   ("#0F172A", "#334155", "#1E293B", "#38BDF8", "#F59E0B"),
    "romance_rose":  ("#4C0519", "#9F1239", "#E11D48", "#FDE68A", "#FDA4AF"),
    "romance_peach": ("#7C2D12", "#EC4899", "#FDBA74", "#FEF08A", "#FFFFFF"),
    "yesilcam_warm": ("#451A03", "#92400E", "#D97706", "#FEF08A", "#EF4444"),
    "turkish_bosphorus": ("#082F49", "#0369A1", "#0C4A6E", "#F59E0B", "#7DD3FC"),
    "korean_neon":   ("#1E1B4B", "#831843", "#0F766E", "#F472B6", "#2DD4BF"),
    "bollywood_saffron": ("#7C2D12", "#EA580C", "#D97706", "#FACC15", "#EC4899"),
    "anime_sky":     ("#1D4ED8", "#38BDF8", "#BAE6FD", "#FACC15", "#F43F5E"),
    "cartoon_bright":("#0284C7", "#38BDF8", "#4ADE80", "#FACC15", "#EF4444"),
    "arthouse_mono": ("#18181B", "#3F3F46", "#27272A", "#F59E0B", "#E4E4E7"),
}


def pick_palette(show, rng):
    cols = set(show.get("collections", []))
    genres = set(show.get("genres", []))
    if "nostalgic_cartoons" in cols:
        key = rng.choice(["cartoon_bright", "comedy_pop", "anime_sky"])
    elif "japanese_anime" in cols:
        key = rng.choice(["anime_sky", "scifi_cyber", "fantasy_royal", "drama_dusk"])
    elif "bollywood_india" in cols:
        key = rng.choice(["bollywood_saffron", "romance_peach", "drama_golden"])
    elif "korean_wave" in cols:
        key = rng.choice(["korean_neon", "crime_noir", "romance_rose", "drama_teal"])
    elif "art_house_cinema" in cols:
        key = rng.choice(["arthouse_mono", "drama_teal", "mystery_fog", "drama_dusk"])
    elif "turkish_yesilcam_cinema" in cols:
        key = rng.choice(["yesilcam_warm", "drama_golden", "turkish_bosphorus", "comedy_warm"])
    elif "turkish_tv_series" in cols:
        key = rng.choice(["turkish_bosphorus", "crime_noir", "drama_dusk", "romance_rose"])
    elif "sci_fi" in genres:
        key = rng.choice(["scifi_cyber", "scifi_cosmos"])
    elif "fantasy" in genres:
        key = rng.choice(["fantasy_royal", "fantasy_emerald"])
    elif "crime_thriller" in genres:
        key = rng.choice(["crime_noir", "crime_amber", "mystery_fog"])
    elif "romance" in genres:
        key = rng.choice(["romance_rose", "romance_peach"])
    elif "comedy" in genres:
        key = rng.choice(["comedy_pop", "comedy_warm"])
    elif "mystery" in genres:
        key = rng.choice(["mystery_fog", "crime_noir"])
    else:
        key = rng.choice(["drama_dusk", "drama_golden", "drama_teal", "crime_amber"])

    p = [hex_rgb(c) for c in PALETTES[key]]
    # Subtle per-show color variation so every single cover has a unique hue signature
    dr, dg, db = rng.randint(-18, 18), rng.randint(-18, 18), rng.randint(-18, 18)
    return [shift_color(p[0], dr, dg, db), shift_color(p[1], dr, dg, db), shift_color(p[2], dr, dg, db), p[3], p[4]]


def draw_landscape(img, style, pal, rng):
    d = ImageDraw.Draw(img)
    c_mid, c_bot, acc, acc2 = pal[1], pal[2], pal[3], pal[4]
    dark1 = shade(c_bot, 0.55)
    dark2 = shade(c_bot, 0.35)

    if style == "istanbul_domes":
        draw_water_waves(d, 385, shade(c_mid, 0.6), (acc[0], acc[1], acc[2], 120), rng, lines=10)
        d.pieslice((310, 265, 570, 485), 180, 360, fill=dark2, outline=INK, width=5)
        d.pieslice((160, 315, 340, 485), 180, 360, fill=dark2, outline=INK, width=5)
        d.pieslice((540, 305, 760, 485), 180, 360, fill=dark2, outline=INK, width=5)
        for mx in (225, 650, 790):
            d.rectangle((mx - 8, 165, mx + 8, 395), fill=dark2, outline=INK, width=4)
            draw_poly_outline(d, [(mx - 12, 165), (mx, 118), (mx + 12, 165)], fill=dark2, outline=INK, width=4)

    elif style == "city_skyline":
        x = 0
        while x < W:
            bw = rng.randint(58, 118)
            bh = rng.randint(155, 340)
            by = 435 - bh
            d.rectangle((x, by, x + bw, H), fill=dark2, outline=INK, width=5)
            for wy in range(by + 24, 420, 30):
                for wx in range(x + 14, x + bw - 16, 22):
                    if rng.random() < 0.38:
                        d.rectangle((wx, wy, wx + 10, wy + 15), fill=acc)
            x += bw - 6
        d.rectangle((0, 430, W, H), fill=dark1, outline=INK, width=5)

    elif style == "alpine_mountains":
        draw_mountain_range(d, 405, [rng.randint(85, 215) for _ in range(8)], fill=dark1, snow_cap=hex_rgb("#F8FAFC"))
        draw_mountain_range(d, 465, [rng.randint(45, 115) for _ in range(8)], fill=dark2)

    elif style == "desert_mesas":
        draw_poly_outline(d, [(0, 385), (105, 265), (275, 265), (345, 365), (610, 365), (675, 250), (835, 250), (900, 365), (W, 365), (W, H), (0, H)],
                          fill=dark1, outline=INK, width=5)
        d.rectangle((0, 385, W, H), fill=dark2, outline=INK, width=5)

    elif style == "ocean_coast":
        draw_mountain_range(d, 345, [45, 85, 55, 25, 15, 65, 95], fill=dark1)
        draw_water_waves(d, 345, shade(c_mid, 0.58), (acc2[0], acc2[1], acc2[2], 145), rng, lines=14)

    elif style == "castle_hills":
        draw_mountain_range(d, 425, [65, 115, 78, 125, 88, 105, 62], fill=dark1)
        # Distant castle silhouette
        cx = rng.choice([210, 740])
        d.rectangle((cx - 75, 225, cx + 75, 390), fill=dark2, outline=INK, width=5)
        for tx in (cx - 75, cx - 15, cx + 45):
            draw_poly_outline(d, [(tx, 225), (tx + 18, 165), (tx + 36, 225)], fill=dark2, outline=INK, width=4)

    elif style == "forest_pines":
        draw_mountain_range(d, 420, [55, 95, 70, 88, 102, 65, 50], fill=dark1)
        for tx in range(30, W, 62):
            th = rng.randint(120, 225)
            draw_poly_outline(d, [(tx, 465 - th), (tx - 44, 470), (tx + 44, 470)], fill=dark2, outline=INK, width=4)
        d.rectangle((0, 455, W, H), fill=dark2)

    elif style == "cyber_grid":
        d.rectangle((0, 345, W, H), fill=dark2, outline=INK, width=5)
        # Perspective neon grid floor
        for i in range(7):
            yy = 345 + int((i / 6.0) ** 1.5 * 195)
            d.line([(0, yy), (W, yy)], fill=(acc[0], acc[1], acc[2], 165), width=3)
        for gx in range(-240, W + 280, 120):
            d.line([(480, 345), (gx, H)], fill=(acc[0], acc[1], acc[2], 140), width=3)

    elif style == "palace_arches":
        d.rectangle((0, 375, W, H), fill=dark2, outline=INK, width=5)
        for ax in range(60, W - 60, 180):
            d.pieslice((ax, 195, ax + 140, 385), 180, 360, fill=dark1, outline=INK, width=5)
            d.rectangle((ax, 290, ax + 140, 385), fill=dark1, outline=INK, width=5)

    else:  # rolling_hills
        draw_mountain_range(d, 405, [48, 88, 62, 74, 96, 58, 45], fill=dark1)
        d.rectangle((0, 405, W, H), fill=dark2, outline=INK, width=5)


def draw_emblem_prop(img, prop, pal, rng):
    cx, cy = 480, 268
    acc, acc2 = pal[3], pal[4]
    add_soft_layer(img, lambda ld: ld.ellipse((cx - 155, cy - 145, cx + 155, cy + 145),
                                              fill=(acc[0], acc[1], acc[2], 115)), blur=28)
    d = ImageDraw.Draw(img)

    if prop == "crown":
        pts = [(cx - 108, cy + 52), (cx - 128, cy - 54), (cx - 52, cy + 4), (cx, cy - 86),
               (cx + 52, cy + 4), (cx + 128, cy - 54), (cx + 108, cy + 52)]
        draw_poly_outline(d, pts, fill=acc, outline=INK, width=6)
        d.rectangle((cx - 108, cy + 48, cx + 108, cy + 82), fill=shade(acc, 0.8), outline=INK, width=5)
        for gx in (-56, 0, 56):
            d.ellipse((cx + gx - 12, cy + 53, cx + gx + 12, cy + 77), fill=acc2, outline=INK, width=3)

    elif prop == "sword_shield":
        shield = [(cx - 88, cy - 92), (cx + 88, cy - 92), (cx + 82, cy + 28), (cx, cy + 115), (cx - 82, cy + 28)]
        draw_poly_outline(d, shield, fill=acc, outline=INK, width=6)
        inner = [(cx - 64, cy - 68), (cx + 64, cy - 68), (cx + 60, cy + 18), (cx, cy + 84), (cx - 60, cy + 18)]
        draw_poly_outline(d, inner, fill=shade(pal[1], 0.85), outline=INK, width=4)
        # Sword through center
        draw_poly_outline(d, [(cx - 12, cy - 135), (cx + 12, cy - 135), (cx + 16, cy + 55), (cx, cy + 92), (cx - 16, cy + 55)],
                          fill=hex_rgb("#E2E8F0"), outline=INK, width=5)
        d.rounded_rectangle((cx - 56, cy - 108, cx + 56, cy - 88), radius=8, fill=acc2, outline=INK, width=4)

    elif prop == "magnifier":
        d.line([(cx + 62, cy + 62), (cx + 150, cy + 150)], fill=hex_rgb("#78350F"), width=26)
        d.line([(cx + 62, cy + 62), (cx + 150, cy + 150)], fill=INK, width=6)
        d.ellipse((cx - 104, cy - 104, cx + 104, cy + 104), fill=acc, outline=INK, width=6)
        d.ellipse((cx - 82, cy - 82, cx + 82, cy + 82), fill=(186, 230, 253, 195), outline=INK, width=5)
        d.arc((cx - 62, cy - 62, cx + 62, cy + 62), 200, 255, fill=(255, 255, 255, 225), width=9)

    elif prop == "rose":
        for side in (-1, 1):
            draw_poly_outline(d, [(cx, cy + 54), (cx + side * 88, cy + 28), (cx + side * 102, cy + 70), (cx + side * 38, cy + 82)],
                              fill=hex_rgb("#15803D"), outline=INK, width=5)
        for ang_deg in range(0, 360, 60):
            a = math.radians(ang_deg)
            d.ellipse((cx + math.cos(a) * 40 - 42, cy + math.sin(a) * 38 - 42,
                       cx + math.cos(a) * 40 + 42, cy + math.sin(a) * 38 + 42), fill=hex_rgb("#BE123C"), outline=INK, width=5)
        d.ellipse((cx - 34, cy - 34, cx + 34, cy + 34), fill=hex_rgb("#F43F5E"), outline=INK, width=5)

    elif prop == "rocket_planet":
        # Ringed planet behind
        d.ellipse((cx - 95, cy - 95, cx + 95, cy + 95), fill=acc2, outline=INK, width=6)
        d.arc((cx - 165, cy - 35, cx + 165, cy + 35), -18, 198, fill=acc, width=14)
        # Sleek retro rocket
        draw_poly_outline(d, [(cx, cy - 125), (cx + 42, cy - 45), (cx + 38, cy + 68), (cx - 38, cy + 68), (cx - 42, cy - 45)],
                          fill=hex_rgb("#F8FAFC"), outline=INK, width=6)
        draw_poly_outline(d, [(cx - 38, cy + 28), (cx - 72, cy + 82), (cx - 28, cy + 68)], fill=hex_rgb("#EF4444"), outline=INK, width=5)
        draw_poly_outline(d, [(cx + 38, cy + 28), (cx + 72, cy + 82), (cx + 28, cy + 68)], fill=hex_rgb("#EF4444"), outline=INK, width=5)
        d.ellipse((cx - 18, cy - 42, cx + 18, cy - 6), fill=hex_rgb("#38BDF8"), outline=INK, width=4)

    elif prop == "cinema_reel":
        d.ellipse((cx - 115, cy - 115, cx + 115, cy + 115), fill=hex_rgb("#334155"), outline=INK, width=6)
        d.ellipse((cx - 98, cy - 98, cx + 98, cy + 98), fill=acc, outline=INK, width=5)
        for ang_deg in range(0, 360, 72):
            a = math.radians(ang_deg)
            hx, hy = cx + math.cos(a) * 56, cy + math.sin(a) * 56
            d.ellipse((hx - 22, hy - 22, hx + 22, hy + 22), fill=hex_rgb("#1E293B"), outline=INK, width=4)
        d.ellipse((cx - 22, cy - 22, cx + 22, cy + 22), fill=hex_rgb("#F8FAFC"), outline=INK, width=4)

    elif prop == "clapperboard":
        d.rounded_rectangle((cx - 118, cy - 55, cx + 118, cy + 105), radius=12, fill=hex_rgb("#1E293B"), outline=INK, width=6)
        # Tilted top clapper bar
        draw_poly_outline(d, [(cx - 122, cy - 62), (cx + 112, cy - 112), (cx + 122, cy - 72), (cx - 112, cy - 22)],
                          fill=hex_rgb("#F8FAFC"), outline=INK, width=5)
        for sx in range(-90, 95, 48):
            d.line([(cx + sx, cy - 55), (cx + sx + 22, cy - 92)], fill=INK, width=14)
        d.line([(cx - 95, cy + 25), (cx + 95, cy + 25)], fill=acc, width=6)
        d.line([(cx - 95, cy + 62), (cx + 45, cy + 62)], fill=acc2, width=6)

    elif prop == "lantern":
        d.arc((cx - 32, cy - 155, cx + 32, cy - 95), 180, 360, fill=INK, width=7)
        d.rounded_rectangle((cx - 64, cy - 98, cx + 64, cy - 68), radius=10, fill=hex_rgb("#334155"), outline=INK, width=5)
        d.rounded_rectangle((cx - 72, cy - 68, cx + 72, cy + 78), radius=18, fill=hex_rgb("#FEF08A"), outline=INK, width=6)
        d.ellipse((cx - 34, cy - 32, cx + 34, cy + 44), fill=acc)
        d.rounded_rectangle((cx - 82, cy + 72, cx + 82, cy + 104), radius=10, fill=hex_rgb("#334155"), outline=INK, width=5)

    elif prop == "ship_compass":
        d.ellipse((cx - 115, cy - 115, cx + 115, cy + 115), fill=acc, outline=INK, width=6)
        d.ellipse((cx - 92, cy - 92, cx + 92, cy + 92), fill=hex_rgb("#FEF9C3"), outline=INK, width=5)
        draw_star(d, cx, cy, 82, 22, points=4, fill=hex_rgb("#DC2626"), outline=INK, width=4, rot=-math.pi / 2)
        draw_star(d, cx, cy, 56, 16, points=4, fill=hex_rgb("#1E293B"), outline=INK, width=3, rot=-math.pi / 4)

    elif prop == "drama_masks":
        for side, col, smile in [(-1, acc, True), (1, acc2, False)]:
            mx, my = cx + side * 56, cy + (12 if side == 1 else -12)
            d.ellipse((mx - 72, my - 88, mx + 72, my + 88), fill=col, outline=INK, width=6)
            d.ellipse((mx - 36, my - 26, mx - 12, my - 6), fill=INK)
            d.ellipse((mx + 12, my - 26, mx + 36, my - 6), fill=INK)
            if smile:
                d.arc((mx - 36, my + 4, mx + 36, my + 56), 15, 165, fill=INK, width=7)
            else:
                d.arc((mx - 36, my + 24, mx + 36, my + 74), 195, 345, fill=INK, width=7)

    elif prop == "heart_locket":
        # Classic editorial illustrated heart
        heart = smooth_closed([
            (cx, cy - 42), (cx + 62, cy - 108), (cx + 122, cy - 52), (cx + 102, cy + 28),
            (cx, cy + 118), (cx - 102, cy + 28), (cx - 122, cy - 52), (cx - 62, cy - 108)
        ], tension=0.22, steps=10)
        draw_poly_outline(d, heart, fill=hex_rgb("#E11D48"), outline=INK, width=6)
        d.ellipse((cx - 68, cy - 62, cx - 22, cy - 22), fill=(255, 255, 255, 145))

    elif prop == "retro_tv":
        d.line([(cx - 42, cy - 95), (cx - 88, cy - 155)], fill=INK, width=6)
        d.line([(cx + 42, cy - 95), (cx + 88, cy - 155)], fill=INK, width=6)
        d.rounded_rectangle((cx - 135, cy - 95, cx + 135, cy + 95), radius=24, fill=hex_rgb("#92400E"), outline=INK, width=6)
        d.rounded_rectangle((cx - 112, cy - 72, cx + 58, cy + 72), radius=18, fill=acc2, outline=INK, width=5)
        for ky in (cy - 36, cy + 18):
            d.ellipse((cx + 76, ky - 18, cx + 112, ky + 18), fill=acc, outline=INK, width=4)

    elif prop == "key_lock":
        d.ellipse((cx - 95, cy - 54, cx - 15, cy + 54), fill=acc, outline=INK, width=6)
        d.ellipse((cx - 72, cy - 28, cx - 38, cy + 28), fill=pal[1], outline=INK, width=5)
        d.rectangle((cx - 18, cy - 14, cx + 125, cy + 14), fill=acc, outline=INK, width=5)
        d.rectangle((cx + 68, cy + 14, cx + 90, cy + 52), fill=acc, outline=INK, width=5)
        d.rectangle((cx + 102, cy + 14, cx + 122, cy + 44), fill=acc, outline=INK, width=5)

    elif prop == "guitar_music":
        d.ellipse((cx - 72, cy - 10, cx + 72, cy + 120), fill=acc, outline=INK, width=6)
        d.ellipse((cx - 52, cy - 78, cx + 52, cy + 24), fill=acc, outline=INK, width=6)
        d.ellipse((cx - 26, cy + 18, cx + 26, cy + 70), fill=hex_rgb("#1E293B"), outline=INK, width=5)
        d.rectangle((cx - 14, cy - 185, cx + 14, cy - 45), fill=hex_rgb("#78350F"), outline=INK, width=5)

    elif prop == "car_silhouette":
        d.rounded_rectangle((cx - 155, cy - 8, cx + 155, cy + 68), radius=24, fill=acc, outline=INK, width=6)
        draw_poly_outline(d, [(cx - 95, cy - 8), (cx - 58, cy - 72), (cx + 68, cy - 72), (cx + 108, cy - 8)],
                          fill=shade(acc, 1.15), outline=INK, width=6)
        draw_poly_outline(d, [(cx - 78, cy - 12), (cx - 48, cy - 58), (cx + 56, cy - 58), (cx + 88, cy - 12)],
                          fill=hex_rgb("#38BDF8"), outline=INK, width=4)
        for wx in (cx - 92, cx + 92):
            d.ellipse((wx - 34, cy + 36, wx + 34, cy + 104), fill=hex_rgb("#18181B"), outline=INK, width=6)
            d.ellipse((wx - 14, cy + 56, wx + 14, cy + 84), fill=hex_rgb("#E2E8F0"), outline=INK, width=3)

    elif prop == "lightning_star":
        draw_star(d, cx, cy, 128, 56, points=5, fill=acc, outline=INK, width=6)
        bolt = [(cx + 22, cy - 78), (cx - 28, cy + 6), (cx + 10, cy + 6), (cx - 22, cy + 82), (cx + 38, cy - 12), (cx, cy - 12)]
        draw_poly_outline(d, bolt, fill=acc2, outline=INK, width=5)

    elif prop == "hourglass":
        d.rounded_rectangle((cx - 88, cy - 124, cx + 88, cy - 102), radius=8, fill=acc, outline=INK, width=5)
        d.rounded_rectangle((cx - 88, cy + 102, cx + 88, cy + 124), radius=8, fill=acc, outline=INK, width=5)
        draw_poly_outline(d, [(cx - 72, cy - 102), (cx + 72, cy - 102), (cx + 10, cy), (cx + 72, cy + 102), (cx - 72, cy + 102), (cx - 10, cy)],
                          fill=(224, 242, 254, 185), outline=INK, width=6)
        draw_poly_outline(d, [(cx - 46, cy + 100), (cx + 46, cy + 100), (cx, cy + 32)], fill=acc2, outline=INK, width=4)

    elif prop == "book_quill":
        # Open storybook
        draw_poly_outline(d, [(cx, cy - 55), (cx - 132, cy - 78), (cx - 142, cy + 72), (cx, cy + 95)],
                          fill=hex_rgb("#FEFCE8"), outline=INK, width=6)
        draw_poly_outline(d, [(cx, cy - 55), (cx + 132, cy - 78), (cx + 142, cy + 72), (cx, cy + 95)],
                          fill=hex_rgb("#FEF9C3"), outline=INK, width=6)
        # Golden feather quill
        draw_poly_outline(d, [(cx + 22, cy + 32), (cx + 68, cy - 105), (cx + 118, cy - 145), (cx + 95, cy - 55)],
                          fill=acc, outline=INK, width=5)

    else:  # tea_coffee
        d.ellipse((cx - 95, cy + 56, cx + 95, cy + 92), fill=hex_rgb("#E2E8F0"), outline=INK, width=5)
        d.arc((cx + 46, cy - 42, cx + 112, cy + 34), 270, 90, fill=acc, width=16)
        d.rounded_rectangle((cx - 68, cy - 68, cx + 68, cy + 68), radius=24, fill=acc, outline=INK, width=6)
        for sx in (cx - 24, cx, cx + 24):
            pts = cubic_bezier((sx, cy - 82), (sx - 16, cy - 116), (sx + 16, cy - 144), (sx - 4, cy - 172))
            d.line(pts, fill=(255, 255, 255, 195), width=5)


def infer_scene_elements(show, rng):
    title = (show["title"].get("en", "") + " " + show["title"].get("tr", "")).lower()
    cols = set(show.get("collections", []))
    genres = set(show.get("genres", []))

    # Keyword-driven prop selection
    prop = None
    if any(k in title for k in ("king", "queen", "crown", "prince", "sultan", "kral", "padişah", "empire", "throne")):
        prop = "crown"
    elif any(k in title for k in ("war", "knight", "gladiator", "warrior", "viking", "samurai", "sword", "battle", "soldier", "band of", "savaş", "titan", "blade")):
        prop = "sword_shield"
    elif any(k in title for k in ("detective", "sherlock", "inspect", "murder", "crime", "signal", "mystery", "secret", "polic", "yargı", "mezar", "witness", "zodiac", "se7en")):
        prop = "magnifier"
    elif any(k in title for k in ("love", "aşk", "romance", "rose", "gül", "heart", "kalp", "wedding", "bride", "sevg", "crush", "valentine", "eternal")):
        prop = rng.choice(["rose", "heart_locket"])
    elif any(k in title for k in ("space", "star", "cosmos", "alien", "galaxy", "solar", "mars", "moon", "planet", "2001", "dune", "blade runner", "wall-e", "jetsons", "uzay")):
        prop = "rocket_planet"
    elif any(k in title for k in ("sea", "ocean", "ship", "pirate", "island", "boat", "titanic", "jaws", "deniz", "gemi", "ada", "voyage")):
        prop = "ship_compass"
    elif any(k in title for k in ("music", "piano", "whiplash", "la la", "sing", "jazz", "amadeus", "rock", "band", "şarkı", "müzik", "guitar", "coco")):
        prop = "guitar_music"
    elif any(k in title for k in ("car", "drive", "taxi", "rush", "furious", "road", "highway", "truck", "driver", "mad max")):
        prop = "car_silhouette"
    elif any(k in title for k in ("time", "clock", "hour", "future", "past", "dark", "steins", "zaman", "saat", "tenet", "memento")):
        prop = "hourglass"
    elif any(k in title for k in ("ghost", "haunt", "night", "shadow", "lantern", "korku", "vampire", "demon", "spirit", "grave", "ring")):
        prop = "lantern"
    elif any(k in title for k in ("book", "story", "tale", "poet", "write", "letter", "diary", "masal", "roman", "kitap", "novel")):
        prop = "book_quill"
    elif any(k in title for k in ("tv", "show", "vizontele", "channel", "news", "broadcast", "retro", "1988")):
        prop = "retro_tv"
    elif any(k in title for k in ("power", "hero", "super", "thunder", "flash", "bolt", "dragon", "hunter", "academia", "bleach", "digimon")):
        prop = "lightning_star"
    elif any(k in title for k in ("key", "prison", "escape", "lock", "vault", "heist", "insider", "içerde", "kapı")):
        prop = "key_lock"
    elif any(k in title for k in ("comedy", "laugh", "smile", "gülen", "neşeli", "funny", "clown", "joker", "mask")):
        prop = "drama_masks"
    elif any(k in title for k in ("cinema", "paradiso", "film", "movie", "studio", "hollywood", "mulholland", "8½", "dolce")):
        prop = rng.choice(["cinema_reel", "clapperboard"])

    if prop is None:
        if "sci_fi" in genres:
            prop = rng.choice(["rocket_planet", "hourglass", "lightning_star"])
        elif "fantasy" in genres:
            prop = rng.choice(["crown", "sword_shield", "lantern", "book_quill"])
        elif "crime_thriller" in genres:
            prop = rng.choice(["magnifier", "key_lock", "car_silhouette", "hourglass"])
        elif "romance" in genres:
            prop = rng.choice(["rose", "heart_locket", "guitar_music", "lantern"])
        elif "comedy" in genres:
            prop = rng.choice(["drama_masks", "retro_tv", "tea_coffee", "clapperboard"])
        elif "mystery" in genres:
            prop = rng.choice(["magnifier", "key_lock", "lantern", "hourglass"])
        elif "nostalgic_cartoons" in cols or "japanese_anime" in cols:
            prop = rng.choice(["lightning_star", "rocket_planet", "sword_shield", "ship_compass"])
        else:
            prop = rng.choice(["cinema_reel", "clapperboard", "lantern", "book_quill", "tea_coffee", "drama_masks"])

    # Landscape selection
    if "turkish_tv_series" in cols or "turkish_yesilcam_cinema" in cols:
        landscape = rng.choice(["istanbul_domes", "ocean_coast", "rolling_hills", "city_skyline"])
    elif "bollywood_india" in cols:
        landscape = rng.choice(["palace_arches", "desert_mesas", "rolling_hills"])
    elif "sci_fi" in genres:
        landscape = rng.choice(["cyber_grid", "city_skyline", "desert_mesas"])
    elif "fantasy" in genres:
        landscape = rng.choice(["castle_hills", "alpine_mountains", "forest_pines"])
    elif "crime_thriller" in genres or "mystery" in genres:
        landscape = rng.choice(["city_skyline", "forest_pines", "ocean_coast"])
    else:
        landscape = rng.choice(["city_skyline", "alpine_mountains", "ocean_coast", "rolling_hills", "forest_pines"])

    return landscape, prop


def render_procedural_scene(show, rng):
    pal = pick_palette(show, rng)
    glow_pos = (rng.uniform(0.32, 0.68), rng.uniform(0.28, 0.52))
    img = make_gradient_bg(pal[0], pal[1], pal[2], glow_c=pal[3], glow_pos=glow_pos, glow_r=0.46)

    # Sky atmosphere
    sky_mode = rng.choice(["stars_moon", "sun_clouds", "bokeh_night", "clouds_dusk", "rain_night"])
    if sky_mode == "stars_moon":
        add_stars(img, rng, count=rng.randint(35, 65), y_max=290)
        draw_crescent_moon(img, rng.choice([155, 795]), rng.randint(95, 145), rng.randint(36, 48))
    elif sky_mode == "sun_clouds":
        draw_sun_disc(img, rng.choice([175, 480, 785]), rng.randint(105, 165), rng.randint(46, 66),
                      fill=pal[3], halo=(pal[4][0], pal[4][1], pal[4][2], 125))
        add_clouds(img, rng, count=rng.randint(3, 5), y_min=55, y_max=175)
    elif sky_mode == "bokeh_night":
        add_stars(img, rng, count=30, y_max=260)
        add_bokeh(img, rng, pal[3], count=12)
    elif sky_mode == "clouds_dusk":
        add_clouds(img, rng, count=4, y_min=65, y_max=185, fill=(255, 240, 230, 175))
    else:
        add_stars(img, rng, count=22, y_max=220)

    landscape, prop = infer_scene_elements(show, rng)
    draw_landscape(img, landscape, pal, rng)
    draw_emblem_prop(img, prop, pal, rng)

    if sky_mode == "rain_night":
        add_rain(img, rng, count=70, color=(200, 225, 255, 80))

    add_editorial_frame(img, pal[3], rng)
    return img


def render_show_cover(show):
    sid = show["id"]
    seed = int(hashlib.md5(sid.encode("utf-8")).hexdigest()[:8], 16)
    rng = random.Random(seed)
    if sid in BESPOKE_SCENES:
        img = BESPOKE_SCENES[sid](rng)
    else:
        img = render_procedural_scene(show, rng)

    final_img = img.convert("RGB").resize((FINAL_W, FINAL_H), Image.Resampling.LANCZOS)
    out_path = ROOT / show["coverAsset"]
    out_path.parent.mkdir(parents=True, exist_ok=True)
    final_img.save(out_path, "JPEG", quality=90, optimize=True)
    return out_path


# ---------------------------------------------------------------------------
# 16 CATEGORY 2x2 COLLAGES (640x360) & PANORAMIC HERO BANNER (1200x360)
# ---------------------------------------------------------------------------

CATEGORY_PRIORITY = {
    "turkish_tv_series": ["tr_002", "tr_001", "tr_005", "tr_003"],
    "turkish_yesilcam_cinema": ["trm_001", "trm_030", "trm_002", "trm_006"],
    "imdb_top_100_shows": ["show_001", "show_002", "show_012", "show_020"],
    "imdb_top_100_movies": ["movie_001", "movie_003", "movie_017", "movie_016"],
    "japanese_anime": ["ani_001", "ani_003", "ani_004", "ani_018"],
    "nostalgic_cartoons": ["crt_001", "crt_008", "crt_007", "crt_023"],
    "korean_wave": ["kor_001", "kor_002", "kor_004", "kor_005"],
    "bollywood_india": ["ind_001", "ind_006", "ind_007", "ind_003"],
    "art_house_cinema": ["art_005", "art_001", "art_009", "art_011"],
    "drama": ["tr_001", "show_001", "movie_001", "show_002"],
    "crime_thriller": ["movie_003", "movie_002", "tr_006", "show_003"],
    "comedy": ["tr_002", "tr_005", "tr_003", "show_073"],
    "sci_fi": ["movie_017", "movie_016", "movie_015", "trm_030"],
    "fantasy": ["movie_007", "show_012", "movie_030", "ani_001"],
    "mystery": ["show_020", "show_053", "movie_013", "show_034"],
    "romance": ["trm_006", "tr_005", "trs_009", "movie_012"],
}


def build_category_collages(data):
    show_map = {s["id"]: s for s in data["shows"]}
    built = 0
    for cat in data["categories"]:
        cid = cat["id"]
        out_path = ROOT / cat["coverAsset"]
        chosen_ids = []
        for pid in CATEGORY_PRIORITY.get(cid, []):
            if pid in show_map and pid not in chosen_ids:
                chosen_ids.append(pid)
        # Fill up to 4 from shows belonging to this category
        if len(chosen_ids) < 4:
            for s in data["shows"]:
                if cid in s.get("allCategoryKeys", []) and s["id"] not in chosen_ids:
                    chosen_ids.append(s["id"])
                    if len(chosen_ids) == 4:
                        break
        # Fallback if still < 4
        for s in data["shows"]:
            if len(chosen_ids) == 4:
                break
            if s["id"] not in chosen_ids:
                chosen_ids.append(s["id"])

        cw, ch = 640, 360
        tw, th = cw // 2, ch // 2
        canvas = Image.new("RGBA", (cw, ch), (20, 16, 24, 255))
        positions = [(0, 0), (tw, 0), (0, th), (tw, th)]
        for sid, (px, py) in zip(chosen_ids[:4], positions):
            p = ROOT / show_map[sid]["coverAsset"]
            tile = Image.open(p).convert("RGBA").resize((tw, th), Image.Resampling.LANCZOS)
            canvas.alpha_composite(tile, (px, py))

        # Crisp dark ink cross dividers & golden editorial outer frame
        d = ImageDraw.Draw(canvas)
        d.line([(tw, 0), (tw, ch)], fill=INK, width=6)
        d.line([(0, th), (cw, th)], fill=INK, width=6)
        d.rectangle((0, 0, cw - 1, ch - 1), outline=INK, width=8)
        d.rectangle((8, 8, cw - 9, ch - 9), outline=(250, 204, 21, 165), width=3)

        canvas.convert("RGB").save(out_path, "JPEG", quality=92, optimize=True)
        built += 1
    return built


def build_hero_banner(data):
    show_map = {s["id"]: s for s in data["shows"]}
    # Panoramic 1200x360 showcase of 5 signature illustrated worlds side-by-side in angled filmstrip panels!
    hero_ids = ["tr_002", "show_001", "movie_017", "tr_005", "ani_001"]
    hw, hh = 1200, 360
    canvas = Image.new("RGBA", (hw, hh), (14, 10, 20, 255))
    panel_w = hw // len(hero_ids)  # 240 each
    slant = 34

    for idx, sid in enumerate(hero_ids):
        p = ROOT / show_map[sid]["coverAsset"]
        src = Image.open(p).convert("RGBA")
        # Crop/resize to fill 320x360 so slant edges never show gaps
        tile = src.resize((640, 360), Image.Resampling.LANCZOS)
        # Center crop 320px wide
        tile = tile.crop((160, 0, 480, 360))
        x0 = idx * panel_w
        x1 = (idx + 1) * panel_w

        mask = Image.new("L", (hw, hh), 0)
        md = ImageDraw.Draw(mask)
        left_top = 0 if idx == 0 else x0 + slant // 2
        left_bot = 0 if idx == 0 else x0 - slant // 2
        right_top = hw if idx == len(hero_ids) - 1 else x1 + slant // 2
        right_bot = hw if idx == len(hero_ids) - 1 else x1 - slant // 2
        md.polygon([(left_top, 0), (right_top, 0), (right_bot, hh), (left_bot, hh)], fill=255)

        layer = Image.new("RGBA", (hw, hh), (0, 0, 0, 0))
        paste_x = max(0, min(hw - tile.width, x0 - 40))
        layer.paste(tile, (paste_x, 0))
        canvas = Image.composite(layer, canvas, mask)

    # Crisp diagonal ink dividers + golden highlight seams
    d = ImageDraw.Draw(canvas)
    for idx in range(1, len(hero_ids)):
        x = idx * panel_w
        d.line([(x + slant // 2, 0), (x - slant // 2, hh)], fill=INK, width=10)
        d.line([(x + slant // 2, 0), (x - slant // 2, hh)], fill=(250, 204, 21, 180), width=3)

    # Subtle bottom atmospheric gradient for UI readability + editorial border
    ov = Image.new("RGBA", (hw, hh), (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    for y in range(hh // 2, hh):
        a = int(((y - hh // 2) / (hh // 2)) ** 1.6 * 125)
        od.line([(0, y), (hw, y)], fill=(12, 8, 18, a))
    od.rectangle((0, 0, hw - 1, hh - 1), outline=INK, width=10)
    od.rectangle((10, 10, hw - 11, hh - 11), outline=(250, 204, 21, 175), width=3)
    canvas.alpha_composite(ov)

    out_path = OUT_DIR / "hero_banner.jpg"
    canvas.convert("RGB").save(out_path, "JPEG", quality=92, optimize=True)
    return out_path


def main():
    data = json.loads(PACK_PATH.read_text(encoding="utf-8"))
    shows = data["shows"]
    print(f"Rendering {len(shows)} 2D illustrated covers at {W}x{H} -> {FINAL_W}x{FINAL_H}...")
    for i, show in enumerate(shows, 1):
        render_show_cover(show)
        if i % 100 == 0 or i == len(shows):
            print(f"  Rendered {i}/{len(shows)} covers")

    n_cats = build_category_collages(data)
    print(f"Rebuilt {n_cats} category 2x2 illustrated collages (640x360)")

    hero = build_hero_banner(data)
    print(f"Rebuilt panoramic hero banner: {hero} (1200x360)")


if __name__ == "__main__":
    main()
