#!/usr/bin/env python3
"""
High-Craft 2D Editorial / Vector Character Avatar Illustrator
Renders all 100 avatars from scripts/illustrated_avatar_specs.json
at 2x supersampling (512x512 -> LANCZOS 256x256 JPEG, quality 92).
Zero real photos, zero photo filters — 100% genuine procedural 2D illustration.
"""

import json
import math
import os
import random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageChops

ROOT = Path(r"d:\dizi-film-quiz")
SPECS_PATH = ROOT / "scripts" / "illustrated_avatar_specs.json"
OUT_DIR = ROOT / "assets" / "images" / "avatars"

S = 512  # 2x supersampling canvas size
FINAL_S = 256
INK = (26, 20, 28, 255)
INK_SOFT = (42, 32, 44, 210)


# ---------------------------------------------------------------------------
# Color & Geometry Helpers
# ---------------------------------------------------------------------------

def hex_rgb(h: str, alpha: int = 255):
    h = (h or "#888888").strip().lstrip("#")
    if len(h) == 3:
        h = "".join(c * 2 for c in h)
    try:
        r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    except Exception:
        r, g, b = 140, 140, 150
    return (r, g, b, alpha)


def shade(rgba, factor: float, alpha=None):
    r, g, b = rgba[0], rgba[1], rgba[2]
    a = rgba[3] if alpha is None else alpha
    if factor < 1.0:
        # Cool/warm rich shadow shift
        r = max(0, int(r * factor))
        g = max(0, int(g * (factor * 0.96)))
        b = max(0, int(b * min(1.0, factor * 1.04)))
    else:
        r = min(255, int(r + (255 - r) * (factor - 1.0)))
        g = min(255, int(g + (255 - g) * (factor - 1.0)))
        b = min(255, int(b + (255 - b) * (factor - 1.0)))
    return (r, g, b, a)


def blend_rgba(c1, c2, t: float, alpha=None):
    a = int(c1[3] * (1 - t) + c2[3] * t) if alpha is None else alpha
    return (
        int(c1[0] * (1 - t) + c2[0] * t),
        int(c1[1] * (1 - t) + c2[1] * t),
        int(c1[2] * (1 - t) + c2[2] * t),
        a,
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


def quad_bezier(p0, p1, p2, steps=16):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        x = mt**2 * p0[0] + 2 * mt * t * p1[0] + t**2 * p2[0]
        y = mt**2 * p0[1] + 2 * mt * t * p1[1] + t**2 * p2[1]
        pts.append((x, y))
    return pts


def smooth_closed(points, tension=0.22, steps=12):
    """Catmull-Rom smooth closed polygon."""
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


def draw_thick_curve(draw, pts, fill, width=4):
    if len(pts) < 2:
        return
    draw.line(pts, fill=fill, width=width, joint="curve")
    r = width / 2.0
    for p in (pts[0], pts[-1]):
        draw.ellipse((p[0] - r, p[1] - r, p[0] + r, p[1] + r), fill=fill)


def add_soft_layer(base_img, draw_fn, blur=8):
    layer = Image.new("RGBA", base_img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    draw_fn(d)
    if blur > 0:
        layer = layer.filter(ImageFilter.GaussianBlur(blur))
    base_img.alpha_composite(layer)


def draw_poly_outline(draw, pts, fill, outline=INK, width=4):
    if fill is not None:
        draw.polygon(pts, fill=fill)
    if outline is not None and width > 0:
        closed = list(pts) + [pts[0]]
        draw.line(closed, fill=outline, width=width, joint="curve")


# ---------------------------------------------------------------------------
# Background Renderer
# ---------------------------------------------------------------------------

def make_background(spec):
    bg1 = hex_rgb(spec.get("bgStart", "#1E1B4B"))
    bg2 = hex_rgb(spec.get("bgEnd", "#0F172A"))
    acc = hex_rgb(spec.get("accentColor", "#F59E0B"))

    # Fast vertical + radial gradient via small image upscaled smoothly
    grad = Image.new("RGBA", (64, 64))
    px = grad.load()
    for y in range(64):
        ty = y / 63.0
        for x in range(64):
            tx = x / 63.0
            d = math.hypot(tx - 0.5, ty - 0.42)
            t = min(1.0, 0.55 * ty + 0.55 * d)
            px[x, y] = blend_rgba(bg1, bg2, t, 255)
    img = grad.resize((S, S), Image.Resampling.BICUBIC)

    # Soft accent halo behind head
    add_soft_layer(img, lambda d: d.ellipse((86, 62, 426, 402), fill=(acc[0], acc[1], acc[2], 95)), blur=46)
    # Subtle rim spotlight top-left
    add_soft_layer(img, lambda d: d.ellipse((-40, -40, 260, 260), fill=(255, 255, 255, 36)), blur=50)

    # Subtle editorial geometric ring & bokeh dots
    ov = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    od.ellipse((46, 46, 466, 466), outline=(acc[0], acc[1], acc[2], 38), width=3)
    rng = random.Random(spec["id"])
    for _ in range(7):
        bx = rng.randint(36, 476)
        by = rng.randint(36, 360)
        br = rng.randint(4, 15)
        od.ellipse((bx - br, by - br, bx + br, by + br), fill=(acc[0], acc[1], acc[2], rng.randint(18, 42)))
    ov = ov.filter(ImageFilter.GaussianBlur(2))
    img.alpha_composite(ov)

    # Prop-driven background auras
    prop = spec.get("iconicProp", "")
    if prop == "green_portal_swirl":
        add_soft_layer(img, lambda d: (
            d.ellipse((110, 80, 402, 372), fill=(52, 211, 153, 120)),
            d.ellipse((150, 120, 362, 332), fill=(167, 243, 208, 130)),
        ), blur=16)
    elif prop == "ki_aura_glow":
        add_soft_layer(img, lambda d: d.polygon([(256, 30), (390, 170), (440, 390), (72, 390), (122, 170)], fill=(250, 204, 21, 125)), blur=22)
    elif prop == "cyan_energy_aura":
        add_soft_layer(img, lambda d: d.ellipse((90, 70, 422, 402), fill=(56, 189, 248, 120)), blur=28)
    elif prop == "matrix_code_glow":
        ov2 = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        d2 = ImageDraw.Draw(ov2)
        for col in range(36, 490, 34):
            y0 = rng.randint(10, 140)
            for k in range(8):
                yy = y0 + k * 24
                d2.rectangle((col, yy, col + 6, yy + 14), fill=(34, 197, 94, rng.randint(35, 110)))
        img.alpha_composite(ov2)
    elif prop == "red_lightsaber_glow":
        add_soft_layer(img, lambda d: d.line([(430, 50), (390, 470)], fill=(239, 68, 68, 220), width=26), blur=14)
        d = ImageDraw.Draw(img)
        d.line([(430, 50), (390, 470)], fill=(255, 225, 225, 255), width=8)
    elif prop == "green_lightsaber_glow":
        add_soft_layer(img, lambda d: d.line([(425, 70), (385, 470)], fill=(34, 197, 94, 220), width=24), blur=14)
        d = ImageDraw.Draw(img)
        d.line([(425, 70), (385, 470)], fill=(230, 255, 235, 255), width=7)

    return img


# ---------------------------------------------------------------------------
# Humanoid Face Geometry
# ---------------------------------------------------------------------------

def get_face_metrics(spec):
    fs = spec.get("faceShape", "oval")
    gender = spec.get("gender", "male")
    age = spec.get("age", "adult")
    w = 96
    h_top = 122
    h_bot = 112
    jaw_w = 0.72
    chin_w = 0.34
    cheek_y = 250

    if fs in ("round", "round_oval", "chubby_cat"):
        w, h_bot, jaw_w, chin_w = 104, 108, 0.84, 0.44
    elif fs in ("square", "broad_square", "heroic_square", "round_square"):
        w, h_bot, jaw_w, chin_w = 102, 114, 0.88, 0.50
    elif fs in ("heavy_jaw", "jutting_chin"):
        w, h_bot, jaw_w, chin_w = 102, 122, 0.90, 0.52
    elif fs in ("angular", "chiseled", "stylized_angular", "anime_angular"):
        w, h_bot, jaw_w, chin_w = 92, 118, 0.72, 0.28
    elif fs in ("long_oval", "long_angular", "long_retro", "long_cartoon", "long_hook_nose"):
        w, h_top, h_bot, jaw_w, chin_w = 88, 126, 124, 0.70, 0.30
    elif fs in ("heart", "anime_oval", "anime_pale"):
        w, h_bot, jaw_w, chin_w = 92, 106, 0.66, 0.24
    elif fs == "broad_oval":
        w, h_bot, jaw_w, chin_w = 104, 114, 0.80, 0.40

    if gender == "female":
        w = int(w * 0.94)
        jaw_w *= 0.88
        chin_w *= 0.82
    if age == "child":
        w = int(w * 0.96)
        h_bot = int(h_bot * 0.90)
        jaw_w = 0.78

    cx, cy = 256, 232
    pts = [
        (cx, cy - h_top),
        (cx + w * 0.78, cy - h_top * 0.82),
        (cx + w, cy - 18),
        (cx + w * 0.96, cy + 32),
        (cx + w * jaw_w, cy + h_bot * 0.76),
        (cx + w * chin_w, cy + h_bot * 0.98),
        (cx, cy + h_bot),
        (cx - w * chin_w, cy + h_bot * 0.98),
        (cx - w * jaw_w, cy + h_bot * 0.76),
        (cx - w * 0.96, cy + 32),
        (cx - w, cy - 18),
        (cx - w * 0.78, cy - h_top * 0.82),
    ]
    return {
        "cx": cx, "cy": cy, "w": w, "h_top": h_top, "h_bot": h_bot,
        "jaw_w": jaw_w, "chin_w": chin_w, "eye_y": cy + 6,
        "nose_y": cy + 44, "mouth_y": cy + 76, "chin_y": cy + h_bot,
        "poly": smooth_closed(pts, tension=0.22, steps=10),
    }


# ---------------------------------------------------------------------------
# Back Hair & Headscarf Back Layer
# ---------------------------------------------------------------------------

def draw_back_hair(img, spec, m):
    d = ImageDraw.Draw(img)
    hs = spec.get("hairStyle", "")
    hw = spec.get("headwear", "none")
    hc = hex_rgb(spec.get("hairColor", "#2A1E17"))
    hc_dark = shade(hc, 0.70)
    cx, cy, w = m["cx"], m["cy"], m["w"]

    if hw == "patterned_headscarf":
        # Meryem's draped headscarf back silhouette
        sc1 = hex_rgb(spec.get("outfitSecondary", "#E879F9"))
        sc_dark = shade(sc1, 0.72)
        pts = smooth_closed([
            (cx, cy - 138),
            (cx + 122, cy - 105),
            (cx + 142, cy + 10),
            (cx + 150, cy + 155),
            (cx + 95, cy + 230),
            (cx, cy + 220),
            (cx - 95, cy + 230),
            (cx - 150, cy + 155),
            (cx - 142, cy + 10),
            (cx - 122, cy - 105),
        ], tension=0.22, steps=10)
        draw_poly_outline(d, pts, fill=sc_dark, outline=INK, width=4)
        return

    if hs in ("long_auburn_waves", "long_wavy_blonde", "long_glam_chestnut_waves",
              "long_braided_platinum", "long_grey_wizard_hair", "white_flowing_locks",
              "curly_shoulder_black", "shoulder_windswept_dark"):
        spread = 138 if "waves" in hs or "flowing" in hs else 124
        bot = 460 if "long" in hs or "flowing" in hs else 390
        pts = smooth_closed([
            (cx, cy - 138),
            (cx + spread * 0.85, cy - 102),
            (cx + spread, cy + 15),
            (cx + spread * 1.06, bot - 60),
            (cx + spread * 0.78, bot),
            (cx, bot - 16),
            (cx - spread * 0.78, bot),
            (cx - spread * 1.06, bot - 60),
            (cx - spread, cy + 15),
            (cx - spread * 0.85, cy - 102),
        ], tension=0.24, steps=10)
        draw_poly_outline(d, pts, fill=hc_dark, outline=INK, width=4)
        # Wavy side strand grooves
        for side in (-1, 1):
            curve = cubic_bezier(
                (cx + side * (w + 18), cy - 30),
                (cx + side * (w + 48), cy + 50),
                (cx + side * (w + 22), cy + 130),
                (cx + side * (w + 40), min(bot - 20, cy + 210)),
            )
            draw_thick_curve(d, curve, shade(hc, 1.18), width=9)
    elif hs in ("medieval_pageboy_bob", "golden_pageboy_bob", "sleek_dark_bob", "sixties_flipped_red_bob"):
        # Iconic Prens / He-Man / Beth / Eleven bob silhouette
        flare = 28 if "flipped" in hs else 16
        bot = cy + 104 if "medieval" in hs or "golden" in hs else cy + 92
        pts = smooth_closed([
            (cx, cy - 138),
            (cx + w + 28, cy - 95),
            (cx + w + 34, cy + 10),
            (cx + w + 36 + flare, bot - 10),
            (cx + w + 4, bot + 14),
            (cx, bot - 8),
            (cx - w - 4, bot + 14),
            (cx - w - 36 - flare, bot - 10),
            (cx - w - 34, cy + 10),
            (cx - w - 28, cy - 95),
        ], tension=0.2, steps=10)
        draw_poly_outline(d, pts, fill=hc_dark, outline=INK, width=4)
    elif hs in ("tall_frizzy_afro_curls",):
        # Gaffur's iconic tall frizzy curly afro halo!
        rng = random.Random(17)
        blobs = []
        # Solid inner afro core so no background gaps show through!
        d.ellipse((cx - w - 34, cy - 178, cx + w + 34, cy + 48), fill=hc_dark, outline=INK, width=4)
        for ang in range(-200, 25, 14):
            rad = math.radians(ang)
            rx = w + 34 + rng.randint(-5, 9)
            ry = 144 + rng.randint(-5, 10)
            bx = cx + math.cos(rad) * rx
            by = (cy - 34) + math.sin(rad) * ry
            r = rng.randint(28, 40)
            blobs.append((bx, by, r))
        for bx, by, r in blobs:
            d.ellipse((bx - r - 4, by - r - 4, bx + r + 4, by + r + 4), fill=INK)
        for bx, by, r in blobs:
            d.ellipse((bx - r, by - r, bx + r, by + r), fill=hc_dark)
    elif hs in ("wild_spiky_saiyan", "spiky_sky_blue", "spiky_blonde_anime", "spiky_black_anime", "spiky_snow_white"):
        # Large dramatic anime spikes behind head
        spikes = [
            (cx - 110, cy + 25), (cx - 170, cy - 10), (cx - 115, cy - 45),
            (cx - 165, cy - 100), (cx - 95, cy - 108), (cx - 125, cy - 175),
            (cx - 45, cy - 135), (cx, cy - 205), (cx + 45, cy - 135),
            (cx + 125, cy - 175), (cx + 95, cy - 108), (cx + 165, cy - 100),
            (cx + 115, cy - 45), (cx + 170, cy - 10), (cx + 110, cy + 25),
        ]
        if hs == "spiky_sky_blue":  # Rick Sanchez radial star spikes
            spikes = []
            for i in range(11):
                a = math.radians(-190 + i * 20)
                r_out = 175 if i % 2 == 0 else 155
                a_mid = a + math.radians(10)
                spikes.append((cx + math.cos(a) * r_out, cy - 15 + math.sin(a) * r_out))
                spikes.append((cx + math.cos(a_mid) * 112, cy - 15 + math.sin(a_mid) * 112))
        draw_poly_outline(d, spikes, fill=hc_dark, outline=INK, width=4)
    elif hs in ("messy_shaggy_brown", "shaggy_messy_black", "messy_neon_green",
                "wavy_tousled_dark", "messy_wavy_dark", "curly_hobbit_brown", "curly_dark_under_hat"):
        pts = smooth_closed([
            (cx, cy - 136),
            (cx + w + 24, cy - 92),
            (cx + w + 26, cy + 20),
            (cx + w + 14, cy + 78),
            (cx, cy + 60),
            (cx - w - 14, cy + 78),
            (cx - w - 26, cy + 20),
            (cx - w - 24, cy - 92),
        ], tension=0.25, steps=8)
        draw_poly_outline(d, pts, fill=hc_dark, outline=INK, width=4)


# ---------------------------------------------------------------------------
# Neck & Outfit / Costumes
# ---------------------------------------------------------------------------

def draw_neck_and_outfit(img, spec, m):
    d = ImageDraw.Draw(img)
    cx, cy = m["cx"], m["cy"]
    chin_y = m["chin_y"]
    skin = hex_rgb(spec.get("skinTone", "#EBC1A0"))
    skin_sh = shade(skin, 0.80)
    p1 = hex_rgb(spec.get("outfitPrimary", "#1E293B"))
    p2 = hex_rgb(spec.get("outfitSecondary", "#F59E0B"))
    acc = hex_rgb(spec.get("accentColor", "#F59E0B"))
    os_ = spec.get("outfitStyle", "tailored_suit_tie")
    gender = spec.get("gender", "male")

    # Neck
    nw = 30 if gender == "female" else 38
    neck_pts = [
        (cx - nw, chin_y - 24),
        (cx + nw, chin_y - 24),
        (cx + nw + 10, chin_y + 72),
        (cx - nw - 10, chin_y + 72),
    ]
    draw_poly_outline(d, neck_pts, fill=skin, outline=INK, width=4)
    # Soft chin cast shadow on neck
    d.polygon([
        (cx - nw + 2, chin_y - 20),
        (cx + nw - 2, chin_y - 20),
        (cx + nw - 2, chin_y + 20),
        (cx, chin_y + 34),
        (cx - nw + 2, chin_y + 20),
    ], fill=skin_sh)

    # Base torso/shoulders silhouette
    sh_y = chin_y + 44
    sh_w = 188 if gender == "male" else 164
    torso = smooth_closed([
        (cx - nw - 12, sh_y - 4),
        (cx + nw + 12, sh_y - 4),
        (cx + sh_w * 0.72, sh_y + 12),
        (cx + sh_w, sh_y + 66),
        (cx + sh_w + 18, S + 20),
        (cx - sh_w - 18, S + 20),
        (cx - sh_w, sh_y + 66),
        (cx - sh_w * 0.72, sh_y + 12),
    ], tension=0.18, steps=8)

    # Clip-like patterned fills via helper layer
    torso_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    td = ImageDraw.Draw(torso_layer)
    td.polygon(torso, fill=p1)

    # Right-side cel shadow on shoulders
    td.polygon([
        (cx + 32, sh_y),
        (cx + sh_w + 20, sh_y),
        (cx + sh_w + 20, S + 20),
        (cx + 12, S + 20),
    ], fill=shade(p1, 0.76))

    # --- SPECIFIC ICONIC COSTUME DETAILS ---
    if os_ == "blue_white_striped_pajamas":
        # Gaffur's iconic blue-and-white vertical striped pajamas!
        td.polygon(torso, fill=(244, 248, 255, 255))
        for x in range(40, 480, 26):
            td.rectangle((x, sh_y - 10, x + 12, S + 20), fill=p1)
        # Soft translucent shadow overlay via alpha_composite
        sh_ov = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        ImageDraw.Draw(sh_ov).rectangle((cx + 42, sh_y - 10, S, S + 20), fill=(15, 23, 42, 46))
        torso_layer.alpha_composite(sh_ov)

    elif os_ == "sequined_glitter_jacket":
        # İsmail Abi's glittering sequined jacket!
        td.polygon(torso, fill=p1)
        rng = random.Random(6)
        seq_cols = [p2, (56, 189, 248, 255), (250, 204, 21, 255), (244, 114, 182, 255), (255, 255, 255, 255)]
        for y in range(int(sh_y) + 8, S, 13):
            for x in range(72, 442, 13):
                if abs(x - cx) < 34 and y < sh_y + 110:
                    continue
                c = rng.choice(seq_cols)
                td.ellipse((x - 4, y - 4, x + 4, y + 4), fill=c)
        # Star glints
        for gx, gy in [(145, 425), (365, 435), (175, 472), (340, 478), (120, 465)]:
            td.line([(gx - 12, gy), (gx + 12, gy)], fill=(255, 255, 255, 245), width=3)
            td.line([(gx, gy - 12), (gx, gy + 12)], fill=(255, 255, 255, 245), width=3)

    elif os_ == "green_black_checkered_haori":
        # Tanjiro's green & black checkered haori!
        sq = 24
        for y in range(int(sh_y) - 10, S + 20, sq):
            for x in range(40, 480, sq):
                col = p1 if ((x // sq) + (y // sq)) % 2 == 0 else p2
                td.rectangle((x, y, x + sq, y + sq), fill=col)

    elif os_ == "grocer_apron":
        # Erdal Bakkal's blue grocer apron over checked/collared shirt
        td.polygon(torso, fill=(235, 228, 215, 255))
        for x in range(60, 460, 18):
            td.line([(x, sh_y - 10), (x, S)], fill=(200, 185, 165, 160), width=3)
        # Blue apron body & straps
        td.rectangle((cx - 88, sh_y + 38, cx + 88, S + 10), fill=p1, outline=INK, width=4)
        td.rectangle((cx - 88, sh_y - 4, cx - 58, sh_y + 52), fill=p1, outline=INK, width=4)
        td.rectangle((cx + 58, sh_y - 4, cx + 88, sh_y + 52), fill=p1, outline=INK, width=4)
        # Apron front pocket
        td.rounded_rectangle((cx - 52, sh_y + 72, cx + 52, sh_y + 126), radius=10, fill=shade(p1, 0.85), outline=INK, width=3)

    elif os_ == "medieval_royal_doublet":
        # Prens's purple & gold embroidered doublet
        td.polygon(torso, fill=p1)
        # Gold center trim & royal chevrons
        td.rectangle((cx - 18, sh_y + 18, cx + 18, S + 10), fill=p2, outline=INK, width=3)
        for yy in range(int(sh_y) + 46, S, 30):
            td.ellipse((cx - 6, yy - 6, cx + 6, yy + 6), fill=(255, 245, 200, 255), outline=INK, width=2)
        # Gold shoulder brocade bars
        for side in (-1, 1):
            td.polygon([
                (cx + side * 66, sh_y + 14),
                (cx + side * 145, sh_y + 36),
                (cx + side * 135, sh_y + 62),
                (cx + side * 62, sh_y + 42),
            ], fill=p2, outline=INK, width=3)

    elif os_ == "ottoman_pasha_uniform":
        # Tosun Paşa's ornate Ottoman Pasha uniform
        td.polygon(torso, fill=p1)
        # Gold frog-braid horizontal bands across chest
        for yy in range(int(sh_y) + 48, S, 26):
            td.line([(cx - 72, yy), (cx + 72, yy)], fill=p2, width=7)
            td.ellipse((cx - 8, yy - 7, cx + 8, yy + 7), fill=p2, outline=INK, width=2)

    elif os_ == "scifi_commander_armor":
        # Komutan Logar's silver-violet sci-fi armor
        td.polygon(torso, fill=p1)
        # Metallic chest plates & violet energy lines
        td.polygon([(cx - 120, sh_y + 24), (cx, sh_y + 76), (cx + 120, sh_y + 24), (cx + 95, S), (cx - 95, S)],
                   fill=shade(p1, 1.15), outline=INK, width=4)
        td.line([(cx - 108, sh_y + 34), (cx, sh_y + 84), (cx + 108, sh_y + 34)], fill=p2, width=6)
        td.polygon([(cx - 18, sh_y + 82), (cx + 18, sh_y + 82), (cx, sh_y + 114)], fill=p2, outline=INK, width=3)

    elif os_ == "flintstone_spotted_tunic":
        # Fred Flintstone's orange spotted caveman tunic
        td.polygon(torso, fill=p1)
        for sx, sy, sr in [(155, 435, 16), (220, 470, 14), (345, 440, 18), (295, 485, 15), (125, 485, 14)]:
            td.polygon([(sx - sr, sy), (sx, sy - sr), (sx + sr, sy + 4), (sx - 4, sy + sr)], fill=(20, 20, 24, 255))

    elif os_ in ("squid_game_tracksuit", "tracksuit_with_scarf", "retro_gym_tracksuit"):
        # Tracksuit with white shoulder stripes + zipper
        td.polygon(torso, fill=p1)
        for side in (-1, 1):
            td.line([(cx + side * 66, sh_y + 8), (cx + side * 168, sh_y + 78)], fill=(245, 248, 255, 240), width=10)
            td.line([(cx + side * 52, sh_y + 18), (cx + side * 154, sh_y + 88)], fill=(245, 248, 255, 240), width=6)
        td.line([(cx, sh_y + 16), (cx, S)], fill=(240, 244, 248, 255), width=5)

    elif os_ == "nankatsu_soccer_jersey":
        # Tsubasa's white & blue Nankatsu jersey
        td.polygon(torso, fill=(248, 250, 252, 255))
        td.polygon([(cx - 190, sh_y + 18), (cx - 86, sh_y + 10), (cx - 86, S), (cx - 190, S)], fill=p2)
        td.polygon([(cx + 190, sh_y + 18), (cx + 86, sh_y + 10), (cx + 86, S), (cx + 190, S)], fill=p2)
        td.polygon([(cx - 46, sh_y), (cx, sh_y + 46), (cx + 46, sh_y)], fill=p2, outline=INK, width=3)

    elif os_ == "anatolian_village_vest":
        # Kibar Feyzo's village vest over white shirt
        td.polygon(torso, fill=(244, 241, 232, 255))
        td.polygon([(cx - 122, sh_y + 8), (cx - 38, sh_y + 8), (cx - 12, S), (cx - 138, S)], fill=p1, outline=INK, width=4)
        td.polygon([(cx + 122, sh_y + 8), (cx + 38, sh_y + 8), (cx + 12, S), (cx + 138, S)], fill=p1, outline=INK, width=4)

    elif os_ == "modest_knit_cardigan":
        # Meryem's cozy modest knit cardigan
        td.polygon(torso, fill=p1)
        for x in range(96, 420, 24):
            td.line([(x, sh_y + 10), (x, S)], fill=shade(p1, 0.86), width=4)

    elif os_ == "ottoman_sultana_gown":
        # Hürrem's jewel-toned Ottoman sultana gown with gold embroidery
        td.polygon(torso, fill=p1)
        td.polygon([(cx - 54, sh_y - 2), (cx + 54, sh_y - 2), (cx, sh_y + 72)], fill=skin)
        td.line([(cx - 56, sh_y + 2), (cx, sh_y + 76), (cx + 56, sh_y + 2)], fill=p2, width=8)

    # Mask torso_layer to torso silhouette
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).polygon(torso, fill=255)
    img.paste(torso_layer, (0, 0), mask)
    # Crisp torso outline
    d.line(list(torso) + [torso[0]], fill=INK, width=4, joint="curve")

    # --- COLLARS, LAPELS, TIES, SCARVES, ARMOR OVERLAYS ---
    if os_ == "blue_white_striped_pajamas":
        # Pajama V-collar & white buttons
        d.polygon([(cx - 42, sh_y - 4), (cx, sh_y + 52), (cx - 72, sh_y + 42)], fill=(244, 248, 255, 255), outline=INK, width=3)
        d.polygon([(cx + 42, sh_y - 4), (cx, sh_y + 52), (cx + 72, sh_y + 42)], fill=(244, 248, 255, 255), outline=INK, width=3)
        d.line([(cx, sh_y + 52), (cx, S)], fill=INK, width=3)
        for by in (sh_y + 76, sh_y + 114):
            d.ellipse((cx - 7, by - 7, cx + 7, by + 7), fill=(255, 255, 255, 255), outline=INK, width=2)

    elif os_ == "medieval_royal_doublet":
        # White ruffled medieval royal collar!
        for i in range(-4, 5):
            rx = cx + i * 16
            ry = sh_y + 16 + abs(i) * 2
            d.ellipse((rx - 14, ry - 12, rx + 14, ry + 14), fill=(248, 250, 252, 255), outline=INK, width=3)

    elif os_ in ("hababam_school_blazer", "tailored_suit_tie", "office_suit_tie", "godfather_tuxedo",
                 "joker_purple_suit", "loud_lawyer_suit", "twenties_tweed_suit", "tweed_teacher_suit",
                 "forties_overcoat_tie", "velvet_blazer_bowtie", "pollos_shirt_tie", "mustard_shirt_tie",
                 "white_collar_red_tie", "matrix_leather_tie"):
        # Crisp white/light shirt triangle
        shirt_col = (248, 250, 252, 255) if os_ not in ("pollos_shirt_tie", "mustard_shirt_tie", "joker_purple_suit") else p1
        if os_ == "joker_purple_suit":
            shirt_col = p2
        d.polygon([(cx - 44, sh_y - 6), (cx + 44, sh_y - 6), (cx, sh_y + 92)], fill=shirt_col, outline=INK, width=3)
        # Tie or bowtie
        if "bowtie" in os_:
            d.polygon([(cx, sh_y + 22), (cx - 30, sh_y + 8), (cx - 30, sh_y + 38)], fill=p2, outline=INK, width=3)
            d.polygon([(cx, sh_y + 22), (cx + 30, sh_y + 8), (cx + 30, sh_y + 38)], fill=p2, outline=INK, width=3)
            d.ellipse((cx - 10, sh_y + 12, cx + 10, sh_y + 32), fill=p2, outline=INK, width=3)
        else:
            tie_col = p2 if os_ != "godfather_tuxedo" else (24, 24, 28, 255)
            d.polygon([(cx - 12, sh_y + 10), (cx + 12, sh_y + 10), (cx + 8, sh_y + 32), (cx - 8, sh_y + 32)], fill=tie_col, outline=INK, width=3)
            d.polygon([(cx - 9, sh_y + 30), (cx + 9, sh_y + 30), (cx + 18, sh_y + 110), (cx, sh_y + 135), (cx - 18, sh_y + 110)], fill=tie_col, outline=INK, width=3)
            if os_ == "hababam_school_blazer":
                # Diagonal school stripes on tie + crisp shield crest badge on chest!
                for ty in range(int(sh_y) + 42, int(sh_y) + 110, 18):
                    d.line([(cx - 12, ty), (cx + 12, ty - 8)], fill=(250, 204, 21, 255), width=4)
                shield = [(cx + 58, sh_y + 50), (cx + 96, sh_y + 50), (cx + 96, sh_y + 78), (cx + 77, sh_y + 96), (cx + 58, sh_y + 78)]
                draw_poly_outline(d, shield, fill=(250, 204, 21, 255), outline=INK, width=3)
                d.line([(cx + 62, sh_y + 76), (cx + 92, sh_y + 56)], fill=(185, 28, 28, 255), width=5)
        # Jacket lapels
        if os_ not in ("pollos_shirt_tie", "mustard_shirt_tie", "white_collar_red_tie"):
            lap_col = shade(p1, 0.84)
            d.polygon([(cx - 46, sh_y - 4), (cx - 88, sh_y + 42), (cx - 64, sh_y + 58), (cx - 78, sh_y + 78), (cx, sh_y + 100)], fill=lap_col, outline=INK, width=3)
            d.polygon([(cx + 46, sh_y - 4), (cx + 88, sh_y + 42), (cx + 64, sh_y + 58), (cx + 78, sh_y + 78), (cx, sh_y + 100)], fill=lap_col, outline=INK, width=3)

    elif os_ in ("noir_trench_coat", "upturned_coat_scarf", "overcoat_with_scarf", "detective_grey_trench"):
        # High upturned noir coat collar + burgundy/colored scarf
        d.polygon([(cx - 74, sh_y - 26), (cx - 44, sh_y - 12), (cx - 54, sh_y + 74), (cx - 102, sh_y + 46)], fill=shade(p1, 0.85), outline=INK, width=4)
        d.polygon([(cx + 74, sh_y - 26), (cx + 44, sh_y - 12), (cx + 54, sh_y + 74), (cx + 102, sh_y + 46)], fill=shade(p1, 0.85), outline=INK, width=4)
        # Scarf tucked inside collar
        d.rounded_rectangle((cx - 48, sh_y - 6, cx + 48, sh_y + 40), radius=16, fill=p2, outline=INK, width=4)
        d.polygon([(cx - 26, sh_y + 34), (cx + 26, sh_y + 34), (cx + 16, sh_y + 126), (cx - 22, sh_y + 118)], fill=shade(p2, 0.88), outline=INK, width=3)

    elif os_ == "tracksuit_with_scarf":
        # Mecnun's cozy knit scarf wrapped around neck!
        d.rounded_rectangle((cx - 68, sh_y - 12, cx + 68, sh_y + 38), radius=20, fill=p2, outline=INK, width=4)
        for sx in range(cx - 52, cx + 56, 20):
            d.line([(sx, sh_y - 10), (sx - 6, sh_y + 36)], fill=shade(p2, 0.72), width=5)
        # Hanging scarf tail
        d.rounded_rectangle((cx + 18, sh_y + 24, cx + 64, sh_y + 126), radius=12, fill=p2, outline=INK, width=4)
        for sy in range(int(sh_y) + 44, int(sh_y) + 120, 20):
            d.line([(cx + 20, sy), (cx + 62, sy)], fill=(248, 250, 252, 220), width=5)

    elif os_ in ("retro_70s_open_collar", "boss_open_polo_blazer", "open_collar_blazer"):
        # Erşan Kuneri's wide 70s disco open collar + chest V
        d.polygon([(cx - 40, sh_y - 4), (cx + 40, sh_y - 4), (cx, sh_y + 78)], fill=skin, outline=INK, width=3)
        d.polygon([(cx - 44, sh_y - 6), (cx - 106, sh_y + 38), (cx - 64, sh_y + 66), (cx - 14, sh_y + 42)], fill=p2, outline=INK, width=3)
        d.polygon([(cx + 44, sh_y - 6), (cx + 106, sh_y + 38), (cx + 64, sh_y + 66), (cx + 14, sh_y + 42)], fill=p2, outline=INK, width=3)

    elif os_ in ("nights_watch_fur_cloak", "viking_leather_fur"):
        # Thick shaggy fur shoulder mantle
        for side in (-1, 1):
            for k in range(5):
                fx = cx + side * (55 + k * 26)
                fy = sh_y + 14 + k * 8
                d.ellipse((fx - 26, fy - 22, fx + 26, fy + 24), fill=p2, outline=INK, width=3)

    elif os_ in ("white_sage_robe", "jedi_beige_robes", "grey_wizard_cloak", "white_samurai_kimono", "orange_martial_gi"):
        # Crossed robe lapels
        d.polygon([(cx - 62, sh_y - 6), (cx + 34, sh_y + 120), (cx - 16, sh_y + 128), (cx - 88, sh_y + 20)], fill=p2, outline=INK, width=4)
        d.polygon([(cx + 62, sh_y - 6), (cx - 24, sh_y + 124), (cx + 22, sh_y + 128), (cx + 88, sh_y + 20)], fill=shade(p2, 0.90), outline=INK, width=4)

    elif os_ in ("sequined_glitter_jacket", "worn_leather_jacket", "casual_leather_tee", "hoodie_under_leather", "casual_jacket_shirt", "collared_polo_jacket"):
        # Open jacket over inner tee/shirt
        d.polygon([(cx - 38, sh_y - 4), (cx + 38, sh_y - 4), (cx + 28, S), (cx - 28, S)], fill=shade(p2, 1.05), outline=INK, width=3)
        d.polygon([(cx - 42, sh_y - 6), (cx - 82, sh_y + 32), (cx - 36, sh_y + 72)], fill=shade(p1, 0.82), outline=INK, width=3)
        d.polygon([(cx + 42, sh_y - 6), (cx + 82, sh_y + 32), (cx + 36, sh_y + 72)], fill=shade(p1, 0.82), outline=INK, width=3)

    elif os_ in ("jujutsu_high_collar", "matrix_high_collar_coat", "naruto_orange_jacket"):
        # High standing anime/sci-fi collar
        d.rounded_rectangle((cx - 56, sh_y - 26, cx + 56, sh_y + 28), radius=12, fill=p1, outline=INK, width=4)
        d.line([(cx, sh_y - 24), (cx, S)], fill=p2, width=5)

    elif os_ == "scifi_commander_armor":
        # High flared sci-fi villain collar + glowing shoulder sigils
        d.polygon([(cx - 66, sh_y - 36), (cx - 42, sh_y - 10), (cx - 54, sh_y + 36), (cx - 96, sh_y + 10)], fill=shade(p1, 0.82), outline=INK, width=4)
        d.polygon([(cx + 66, sh_y - 36), (cx + 42, sh_y - 10), (cx + 54, sh_y + 36), (cx + 96, sh_y + 10)], fill=shade(p1, 0.82), outline=INK, width=4)

    elif os_ == "ottoman_pasha_uniform":
        # Gold fringed shoulder epaulets!
        for side in (-1, 1):
            ex = cx + side * 124
            ey = sh_y + 30
            d.rounded_rectangle((ex - 38, ey - 16, ex + 38, ey + 18), radius=12, fill=p2, outline=INK, width=3)
            for fx in range(-28, 30, 10):
                d.line([(ex + fx, ey + 16), (ex + fx, ey + 34)], fill=p2, width=4)

    elif os_ == "superhero_eagle_suit":
        # Homelander's golden eagle pauldrons + red cape
        for side in (-1, 1):
            ex = cx + side * 120
            ey = sh_y + 24
            d.polygon([(ex - 36, ey), (ex, ey - 22), (ex + 36, ey + 8), (ex + 22, ey + 28), (ex - 26, ey + 22)], fill=(250, 204, 21, 255), outline=INK, width=3)

    elif os_ == "navy_sailor_red_collar":
        # Popeye's red sailor collar
        d.polygon([(cx - 72, sh_y), (cx, sh_y + 66), (cx + 72, sh_y), (cx + 42, sh_y - 6), (cx, sh_y + 28), (cx - 42, sh_y - 6)], fill=p2, outline=INK, width=3)


# ---------------------------------------------------------------------------
# Head, Ears, Shading, Features
# ---------------------------------------------------------------------------

def draw_ears(img, spec, m):
    hw = spec.get("headwear", "none")
    if hw in ("patterned_headscarf", "batman_cowl", "darth_vader_helmet", "beskar_mando_helmet"):
        return
    d = ImageDraw.Draw(img)
    cx, cy, w = m["cx"], m["cy"], m["w"]
    skin = hex_rgb(spec.get("skinTone", "#EBC1A0"))
    skin_sh = shade(skin, 0.78)
    for side in (-1, 1):
        ex = cx + side * (w - 2)
        ey = cy + 16
        d.ellipse((ex - 18, ey - 26, ex + 18, ey + 28), fill=skin, outline=INK, width=4)
        d.arc((ex - 10, ey - 14, ex + 10, ey + 16), 280 if side == 1 else 100, 80 if side == 1 else 260, fill=skin_sh, width=4)


def draw_head_base(img, spec, m):
    d = ImageDraw.Draw(img)
    cx, cy, w = m["cx"], m["cy"], m["w"]
    skin = hex_rgb(spec.get("skinTone", "#EBC1A0"))
    skin_sh = shade(skin, 0.85)
    skin_hi = shade(skin, 1.15)
    acc = hex_rgb(spec.get("accentColor", "#F59E0B"))

    # Head layer for clean masked shading
    hl = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hl)
    hd.polygon(m["poly"], fill=skin)

    # Right-side soft cel-shadow along cheek & jaw (alpha-composited smoothly!)
    sh_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sh_layer)
    shadow_poly = [
        (cx + 34, cy - m["h_top"]),
        (cx + w + 30, cy - m["h_top"]),
        (cx + w + 30, cy + m["h_bot"] + 20),
        (cx - 8, cy + m["h_bot"] + 20),
        (cx + 54, cy + 44),
        (cx + 66, cy - 30),
    ]
    sd.polygon(shadow_poly, fill=(skin_sh[0], skin_sh[1], skin_sh[2], 145))
    sh_layer = sh_layer.filter(ImageFilter.GaussianBlur(7))
    hl.alpha_composite(sh_layer)

    # Warm left-top forehead/cheekbone highlight
    hl_soft = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    hsd = ImageDraw.Draw(hl_soft)
    hsd.ellipse((cx - w + 18, cy - 72, cx + 10, cy + 18), fill=(skin_hi[0], skin_hi[1], skin_hi[2], 90))
    # Subtle warm blush on cheeks
    blush_a = 95 if (spec.get("gender") == "female" or spec.get("age") == "child" or "rosy" in spec.get("facialHair", "")) else 42
    hsd.ellipse((cx - 76, cy + 20, cx - 26, cy + 56), fill=(244, 114, 114, blush_a))
    hsd.ellipse((cx + 26, cy + 20, cx + 76, cy + 56), fill=(244, 114, 114, blush_a))
    # Accent rim light on far right edge of face
    hsd.ellipse((cx + w - 22, cy - 50, cx + w + 20, cy + 68), fill=(acc[0], acc[1], acc[2], 85))
    hl_soft = hl_soft.filter(ImageFilter.GaussianBlur(12))
    hl.alpha_composite(hl_soft)

    # Joker dark eye makeup
    if spec["name"] == "Joker":
        jk = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        jd = ImageDraw.Draw(jk)
        jd.ellipse((cx - 64, m["eye_y"] - 22, cx - 16, m["eye_y"] + 22), fill=(24, 24, 30, 195))
        jd.ellipse((cx + 16, m["eye_y"] - 22, cx + 64, m["eye_y"] + 22), fill=(24, 24, 30, 195))
        hl.alpha_composite(jk.filter(ImageFilter.GaussianBlur(3)))

    # Mask to head poly
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).polygon(m["poly"], fill=255)
    img.paste(hl, (0, 0), mask)

    # Crisp head outline
    d.line(list(m["poly"]) + [m["poly"][0]], fill=INK, width=4, joint="curve")

    # Age / character creases (subtle, editorial)
    age = spec.get("age", "adult")
    if age == "elder":
        line_c = shade(skin, 0.72, 160)
        d.arc((cx - 38, cy - 68, cx + 38, cy - 48), 195, 345, fill=line_c, width=2)
        d.arc((cx - 30, cy - 56, cx + 30, cy - 38), 195, 345, fill=line_c, width=2)
        for side in (-1, 1):
            d.arc((cx + side * 44 - 16, cy + 16, cx + side * 44 + 16, cy + 58),
                  15 if side == 1 else 105, 75 if side == 1 else 165, fill=line_c, width=2)

    # Special facial marks (Naruto whiskers, Ash cheek Z, Tanjiro scar, Viking war paint, Harry/Luffy scar)
    fh = spec.get("facialHair", "none")
    if fh == "naruto_whisker_marks":
        for side in (-1, 1):
            for k in range(3):
                yy = cy + 32 + k * 11
                d.line([(cx + side * 36, yy), (cx + side * 72, yy + (k - 1) * 3)], fill=INK, width=3)
    elif fh == "cheek_z_marks":
        for side in (-1, 1):
            x0 = cx + side * 46
            y0 = cy + 34
            d.line([(x0 - 10, y0), (x0 + 10, y0 - 4), (x0 - 8, y0 + 6), (x0 + 10, y0 + 2)], fill=INK, width=3)
    elif fh == "forehead_flame_scar":
        d.polygon([(cx - 48, cy - 82), (cx - 26, cy - 92), (cx - 18, cy - 66), (cx - 34, cy - 54), (cx - 52, cy - 66)],
                  fill=(153, 27, 27, 220))
    elif fh == "left_eye_scar":
        d.line([(cx + 30, m["eye_y"] + 18), (cx + 56, m["eye_y"] + 26)], fill=(153, 27, 27, 220), width=3)
        for sx in (36, 44, 52):
            d.line([(cx + sx, m["eye_y"] + 16), (cx + sx - 2, m["eye_y"] + 28)], fill=(153, 27, 27, 220), width=2)
    elif spec.get("iconicProp") == "viking_war_paint":
        d.rectangle((cx - 72, m["eye_y"] - 14, cx + 72, m["eye_y"] + 14), fill=(24, 30, 42, 110))
    if fh == "rosy_freckle_cheeks":
        for side in (-1, 1):
            for dx, dy in [(-8, 0), (0, 5), (8, -2)]:
                d.ellipse((cx + side * 48 + dx - 2, cy + 36 + dy - 2, cx + side * 48 + dx + 2, cy + 36 + dy + 2),
                          fill=(146, 64, 14, 180))


def draw_eyes(img, spec, m):
    d = ImageDraw.Draw(img)
    cx, eye_y = m["cx"], m["eye_y"]
    es = spec.get("eyesStyle", "confident_bright")
    eyew = spec.get("eyewear", "none")
    gender = spec.get("gender", "male")
    group = spec.get("group", "turkish")

    if es == "black_blindfold" or eyew == "black_cloth_blindfold":
        # Gojo Satoru's sleek black blindfold
        d.rounded_rectangle((cx - m["w"] - 4, eye_y - 26, cx + m["w"] + 4, eye_y + 24), radius=10, fill=(18, 20, 28, 255), outline=INK, width=4)
        d.line([(cx - m["w"] + 12, eye_y - 10), (cx + m["w"] - 12, eye_y - 10)], fill=(55, 65, 81, 150), width=3)
        return

    # Iris color choice
    iris = (58, 38, 26, 255)
    if "emerald" in es or "green" in es:
        iris = (16, 150, 98, 255)
    elif "blue" in es or "icy" in es:
        iris = (37, 130, 215, 255)
    elif "amber" in es or "gold" in es or "yellow" in es:
        iris = (217, 145, 26, 255)
    elif "red" in es or "crimson" in es:
        iris = (220, 38, 38, 255)
    elif "grey" in es or "piercing" in es:
        iris = (90, 112, 132, 255)

    # Eye sizing
    is_anime = "anime" in es or (group == "cartoon" and spec.get("species") == "human")
    rx = 22 if is_anime else 19
    ry = 20 if is_anime else 13
    if "narrow" in es or "smug" in es or "squint" in es or "calculating" in es:
        ry = 10
    elif "wide" in es or "big" in es or "huge" in es or "bright" in es:
        ry = max(ry, 16)
    if gender == "female" and ry < 15:
        ry = 15

    sep = 40
    for side in (-1, 1):
        ex = cx + side * sep
        if es == "glowing_red_laser":
            # Homelander glowing red laser eyes!
            add_soft_layer(img, lambda ld, ex=ex: ld.ellipse((ex - 28, eye_y - 22, ex + 28, eye_y + 22), fill=(239, 68, 68, 210)), blur=10)
            d.ellipse((ex - rx, eye_y - ry, ex + rx, eye_y + ry), fill=(254, 202, 202, 255), outline=(185, 28, 28, 255), width=3)
            d.ellipse((ex - 9, eye_y - 9, ex + 9, eye_y + 9), fill=(255, 255, 255, 255))
            continue

        # Sclera
        d.ellipse((ex - rx, eye_y - ry, ex + rx, eye_y + ry), fill=(252, 252, 254, 255), outline=INK, width=3)
        # Subtle top shadow on sclera
        d.pieslice((ex - rx, eye_y - ry, ex + rx, eye_y + ry), 195, 345, fill=(215, 222, 232, 160))

        # Iris & pupil
        ir = min(ry - 1, 12 if not is_anime else 14)
        if ir < 7:
            ir = 7
        d.ellipse((ex - ir, eye_y - ir + 1, ex + ir, eye_y + ir + 1), fill=iris, outline=INK, width=2)
        pr = max(4, int(ir * 0.52))
        d.ellipse((ex - pr, eye_y - pr + 1, ex + pr, eye_y + pr + 1), fill=(18, 16, 22, 255))

        # Dual crisp specular catchlights!
        d.ellipse((ex - ir * 0.55, eye_y - ir * 0.55, ex - ir * 0.55 + 6, eye_y - ir * 0.55 + 6), fill=(255, 255, 255, 255))
        d.ellipse((ex + ir * 0.25, eye_y + ir * 0.15, ex + ir * 0.25 + 3, eye_y + ir * 0.15 + 3), fill=(255, 255, 255, 220))

        # Half-lidded / heavy-lidded / deadpan upper eyelid
        if any(k in es for k in ("half_lidded", "heavy", "deadpan", "weary", "smug", "brooding", "sarcastic", "stoic", "bored")):
            skin = hex_rgb(spec.get("skinTone", "#EBC1A0"))
            d.pieslice((ex - rx - 1, eye_y - ry - 1, ex + rx + 1, eye_y + ry + 1), 185, 355, fill=shade(skin, 0.90), outline=INK, width=3)

        # Bold upper lash line + wing for female/glam/anime
        lash_w = 5 if (gender == "female" or is_anime) else 4
        d.arc((ex - rx - 1, eye_y - ry - 1, ex + rx + 1, eye_y + ry + 1), 195, 345, fill=INK, width=lash_w)
        if gender == "female":
            wx = ex + side * (rx + 1)
            d.line([(wx, eye_y - 3), (wx + side * 9, eye_y - 10)], fill=INK, width=4)
            d.line([(wx - side * 2, eye_y - 7), (wx + side * 7, eye_y - 14)], fill=INK, width=3)


def draw_eyebrows(img, spec, m):
    d = ImageDraw.Draw(img)
    cx, eye_y = m["cx"], m["eye_y"]
    eb = spec.get("eyebrows", "strong_straight")
    if eb in ("none", "hidden"):
        return

    hc = hex_rgb(spec.get("hairColor", "#2A1E17"))
    if "white" in eb:
        bc = (242, 246, 250, 255)
    elif "silver" in eb or "grey" in eb:
        bc = (198, 206, 218, 255)
    elif "blue" in eb:
        bc = hex_rgb(spec.get("hairColor", "#7DD3FC"))
    elif "red" in eb:
        bc = (180, 62, 34, 255)
    else:
        bc = shade(hc, 0.78) if hc[0] + hc[1] + hc[2] > 180 else hc

    by = eye_y - 26
    thick = 9 if any(k in eb for k in ("thick", "bushy", "heavy", "bold", "heroic", "fierce")) else (5 if spec.get("gender") == "female" else 7)

    if "unibrow" in eb:
        pts = quad_bezier((cx - 64, by + 2), (cx, by - 4), (cx + 64, by + 2))
        draw_thick_curve(d, pts, bc, width=thick + 2)
        return

    for side in (-1, 1):
        x_in = cx + side * 14
        x_out = cx + side * 62
        y_in = by
        y_mid = by - 8
        y_out = by + 2

        if "villain" in eb:
            y_in, y_mid, y_out = by + 10, by - 16, by - 12
        elif "angry" in eb or "fierce" in eb or "furrowed" in eb or "intense" in eb or "stern" in eb:
            y_in, y_mid, y_out = by + 9, by - 4, by - 8
        elif "worried" in eb or "soft" in eb:
            y_in, y_mid, y_out = by - 8, by - 6, by + 6
        elif "pompous" in eb or "raised" in eb or "cocky" in eb or "quirky" in eb or "suave" in eb:
            if side == 1:
                y_in, y_mid, y_out = by - 6, by - 20, by - 4
            else:
                y_in, y_mid, y_out = by + 4, by - 2, by + 2
        elif "arched" in eb or "regal" in eb or "glam" in eb:
            y_in, y_mid, y_out = by + 2, by - 14, by + 1

        pts = quad_bezier((x_in, y_in), ((x_in + x_out) / 2, y_mid), (x_out, y_out))
        draw_thick_curve(d, pts, INK, width=thick + 2)
        draw_thick_curve(d, pts, bc, width=max(3, thick - 1))


def draw_nose(img, spec, m):
    d = ImageDraw.Draw(img)
    cx, eye_y, nose_y = m["cx"], m["eye_y"], m["nose_y"]
    skin = hex_rgb(spec.get("skinTone", "#EBC1A0"))
    sh = shade(skin, 0.72)
    hi = shade(skin, 1.18)
    fs = spec.get("faceShape", "oval")
    gender = spec.get("gender", "male")

    nw = 11 if gender == "female" else 14
    if fs == "long_hook_nose":
        # Gargamel / dramatic hooked nose
        pts = cubic_bezier((cx - 4, eye_y + 4), (cx + 18, eye_y + 24), (cx + 22, nose_y + 16), (cx - 10, nose_y + 12))
        draw_thick_curve(d, pts, INK, width=4)
        return

    # Subtle editorial shadow wedge on right side of nose
    d.polygon([
        (cx + 2, eye_y + 4),
        (cx + nw, nose_y - 2),
        (cx + 2, nose_y + 6),
        (cx - 8, nose_y + 1),
    ], fill=(sh[0], sh[1], sh[2], 130))
    # Bridge highlight
    d.line([(cx - 3, eye_y + 10), (cx - 2, nose_y - 4)], fill=(hi[0], hi[1], hi[2], 180), width=4)
    # Crisp bottom nose contour
    pts = quad_bezier((cx - nw, nose_y + 1), (cx, nose_y + 9), (cx + nw, nose_y + 1))
    draw_thick_curve(d, pts, INK_SOFT, width=3)


def draw_mouth(img, spec, m):
    d = ImageDraw.Draw(img)
    cx, my = m["cx"], m["mouth_y"]
    expr = spec.get("expression", "confident_smirk")
    gender = spec.get("gender", "male")
    skin = hex_rgb(spec.get("skinTone", "#EBC1A0"))

    if spec["name"] == "Joker":  # Joker wide red scarred grin
        pts = quad_bezier((cx - 58, my - 10), (cx, my + 34), (cx + 58, my - 10))
        draw_thick_curve(d, pts, (185, 28, 28, 255), width=16)
        draw_thick_curve(d, pts, (250, 250, 250, 255), width=6)
        draw_thick_curve(d, pts, INK, width=3)
        return

    if any(k in expr for k in ("grin", "joyful", "happy", "jolly", "laugh", "cheerful", "enthusiastic")):
        # Warm toothy grin!
        mw = 34 if "wide" in expr else 28
        mh = 18 if "wide" in expr else 14
        top = quad_bezier((cx - mw, my - 2), (cx, my + 2), (cx + mw, my - 2))
        bot = quad_bezier((cx + mw, my - 2), (cx, my + mh * 2), (cx - mw, my - 2))
        poly = top + bot
        draw_poly_outline(d, poly, fill=(252, 252, 254, 255), outline=INK, width=4)
        # Subtle lower lip shadow
        d.arc((cx - 16, my + mh + 2, cx + 16, my + mh + 12), 15, 165, fill=shade(skin, 0.72, 160), width=3)
    elif any(k in expr for k in ("frown", "scowl", "angry", "annoyed", "grumpy", "stressed")):
        pts = quad_bezier((cx - 24, my + 7), (cx, my - 4), (cx + 24, my + 7))
        draw_thick_curve(d, pts, INK, width=4)
    elif any(k in expr for k in ("smirk", "cocky", "pompous", "sinister", "shrewd", "suave", "wry", "cheeky", "sly")):
        pts = quad_bezier((cx - 24, my + 4), (cx + 2, my + 8), (cx + 30, my - 7))
        draw_thick_curve(d, pts, INK, width=4)
        if gender == "female":
            lip = (190, 62, 82, 220)
            d.polygon([(cx - 20, my + 3), (cx, my - 2), (cx + 24, my - 5), (cx, my + 12)], fill=lip)
            draw_thick_curve(d, pts, INK, width=3)
    elif any(k in expr for k in ("deadpan", "stoic", "serious", "grave", "calm", "determined", "focused", "intense", "brooding", "solemn")):
        pts = quad_bezier((cx - 22, my + 2), (cx, my + 3), (cx + 22, my + 2))
        draw_thick_curve(d, pts, INK, width=4)
        d.line([(cx - 10, my + 11), (cx + 10, my + 11)], fill=shade(skin, 0.75, 150), width=3)
    else:
        # Warm pleasant smile
        pts = quad_bezier((cx - 24, my - 1), (cx, my + 14), (cx + 24, my - 1))
        if gender == "female":
            lip = (204, 72, 92, 230)
            d.polygon([(cx - 22, my), (cx - 6, my - 6), (cx, my - 3), (cx + 6, my - 6), (cx + 22, my), (cx, my + 14)], fill=lip)
        draw_thick_curve(d, pts, INK, width=4)


# ---------------------------------------------------------------------------
# Facial Hair (Mustaches, Beards, Stubble, Goatees)
# ---------------------------------------------------------------------------

def draw_facial_hair(img, spec, m):
    fh = spec.get("facialHair", "none")
    if fh in ("none", "clean_shaven", "naruto_whisker_marks", "cheek_z_marks",
              "forehead_flame_scar", "left_eye_scar", "rosy_freckle_cheeks",
              "rosy_alpine_cheeks", "red_electric_cheeks", "cat_whiskers",
              "mouse_whiskers", "rabbit_whiskers", "dog_chin_whiskers", "panther_whiskers"):
        return

    d = ImageDraw.Draw(img)
    cx, my, cy = m["cx"], m["mouth_y"], m["cy"]
    chin_y, w = m["chin_y"], m["w"]
    hc = hex_rgb(spec.get("hairColor", "#2A1E17"))
    if "white" in fh:
        bc = (242, 246, 250, 255)
    elif "silver" in fh or "grey" in fh:
        bc = (200, 208, 220, 255)
    elif "blonde" in fh:
        bc = (212, 174, 108, 255)
    else:
        bc = shade(hc, 0.85)
    bc_hi = shade(bc, 1.25)

    # Stubble / 5 o'clock shadow
    if "stubble" in fh or "shadow" in fh:
        st_col = (56, 86, 132, 95) if "blue" in fh else (bc[0], bc[1], bc[2], 78)
        st_poly = smooth_closed([
            (cx - w * 0.78, cy + 44),
            (cx - 32, my - 10),
            (cx + 32, my - 10),
            (cx + w * 0.78, cy + 44),
            (cx + w * m["jaw_w"], cy + m["h_bot"] * 0.78),
            (cx, chin_y + 2),
            (cx - w * m["jaw_w"], cy + m["h_bot"] * 0.78),
        ], tension=0.2, steps=8)
        ov = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        ImageDraw.Draw(ov).polygon(st_poly, fill=st_col)
        img.alpha_composite(ov)

    # Long flowing wizard / Aksakallı Dede beard!
    if fh in ("long_flowing_white_beard", "long_flowing_grey_beard"):
        beard = smooth_closed([
            (cx - w * 0.88, cy + 28),
            (cx - 40, my - 12),
            (cx + 40, my - 12),
            (cx + w * 0.88, cy + 28),
            (cx + 96, chin_y + 45),
            (cx + 68, chin_y + 130),
            (cx, chin_y + 166),
            (cx - 68, chin_y + 130),
            (cx - 96, chin_y + 45),
        ], tension=0.24, steps=10)
        draw_poly_outline(d, beard, fill=bc, outline=INK, width=4)
        # Layered flowing hair strands
        for dx in (-44, -18, 18, 44):
            curve = cubic_bezier((cx + dx, my + 12), (cx + dx * 1.15, chin_y + 52), (cx + dx * 0.7, chin_y + 105), (cx + dx * 0.35, chin_y + 148))
            draw_thick_curve(d, curve, shade(bc, 0.82), width=5)
        # Full mustache over beard
        for side in (-1, 1):
            mp = smooth_closed([
                (cx, my - 16), (cx + side * 38, my - 14), (cx + side * 56, my + 8),
                (cx + side * 32, my + 14), (cx, my + 2),
            ], tension=0.22, steps=8)
            draw_poly_outline(d, mp, fill=bc_hi, outline=INK, width=3)
        return

    # Full / neat / rugged / viking beards
    if any(k in fh for k in ("full_", "neat_short_", "short_dark_beard", "rugged_ranger", "scruffy_beard", "trimmed_aristocrat", "trimmed_blonde_beard", "braided_viking_beard")):
        ext = 56 if "viking" in fh else (22 if "ranger" in fh or "full" in fh else 10)
        beard = smooth_closed([
            (cx - w * 0.88, cy + 24),
            (cx - 44, my + 2),
            (cx - 24, my - 12),
            (cx + 24, my - 12),
            (cx + 44, my + 2),
            (cx + w * 0.88, cy + 24),
            (cx + w * 0.82, chin_y - 8),
            (cx + 42, chin_y + ext),
            (cx, chin_y + ext + 12),
            (cx - 42, chin_y + ext),
            (cx - w * 0.82, chin_y - 8),
        ], tension=0.2, steps=8)
        draw_poly_outline(d, beard, fill=bc, outline=INK, width=4)
        # Mouth cutout / expression over beard
        d.arc((cx - 22, my - 4, cx + 22, my + 14), 10, 170, fill=(248, 240, 236, 220), width=4)
        # Subtle beard highlight
        d.arc((cx - 48, chin_y - 24, cx + 48, chin_y + ext), 25, 155, fill=bc_hi, width=4)
        return

    # Goatees (Heisenberg, Komutan Logar, trimmed)
    if "goatee" in fh:
        if fh == "sharp_villain_goatee":
            # Komutan Logar's sharp pointed villain goatee!
            g = [(cx - 26, my - 10), (cx + 26, my - 10), (cx + 18, chin_y + 4), (cx, chin_y + 34), (cx - 18, chin_y + 4)]
            draw_poly_outline(d, g, fill=bc, outline=INK, width=3)
            # Thin sharp mustache connecting to goatee
            d.line([(cx - 32, my - 6), (cx, my - 13), (cx + 32, my - 6)], fill=bc, width=6)
        else:
            # Heisenberg / classic ringed goatee
            g = smooth_closed([
                (cx - 34, my - 10), (cx + 34, my - 10),
                (cx + 36, chin_y - 2), (cx, chin_y + 10), (cx - 36, chin_y - 2),
            ], tension=0.22, steps=8)
            draw_poly_outline(d, g, fill=bc, outline=INK, width=3)
            # Small mouth opening
            d.line([(cx - 16, my + 2), (cx + 16, my + 2)], fill=shade(hex_rgb(spec.get("skinTone", "#EBC1A0")), 0.85), width=6)
            d.line([(cx - 16, my + 2), (cx + 16, my + 2)], fill=INK, width=3)
        return

    # Mustaches!
    if fh == "curled_handlebar_mustache":
        # Tosun Paşa's bold curled handlebar mustache!
        for side in (-1, 1):
            body = smooth_closed([
                (cx, my - 14),
                (cx + side * 26, my - 16),
                (cx + side * 52, my - 4),
                (cx + side * 36, my + 8),
                (cx, my - 1),
            ], tension=0.22, steps=8)
            draw_poly_outline(d, body, fill=bc, outline=INK, width=3)
            curl = cubic_bezier(
                (cx + side * 46, my - 2),
                (cx + side * 74, my - 4),
                (cx + side * 76, my - 28),
                (cx + side * 56, my - 26),
            )
            draw_thick_curve(d, curl, INK, width=9)
            draw_thick_curve(d, curl, bc, width=5)

    elif fh in ("thick_bakkal_mustache", "seventies_thick_mustache", "bushy_mustache_stubble",
                "thick_bushy_white_mustache", "thick_white_mustache", "neat_grey_mustache"):
        # Erdal Bakkal, Erşan Kuneri, Gaffur, Ramiz Dayı, Don Corleone
        mw = 52 if "bakkal" in fh or "seventies" in fh or "bushy" in fh else 42
        mh = 18 if "bakkal" in fh or "seventies" in fh or "bushy" in fh else 13
        mp = smooth_closed([
            (cx, my - 17),
            (cx + mw * 0.58, my - 16),
            (cx + mw, my + mh - 6),
            (cx + mw * 0.65, my + mh),
            (cx, my + 2),
            (cx - mw * 0.65, my + mh),
            (cx - mw, my + mh - 6),
            (cx - mw * 0.58, my - 16),
        ], tension=0.22, steps=8)
        draw_poly_outline(d, mp, fill=bc, outline=INK, width=3)
        # Hair strand strokes
        for sx in range(-mw + 14, mw - 10, 12):
            d.line([(cx + sx, my - 11), (cx + sx + (3 if sx > 0 else -3), my + mh - 6)], fill=bc_hi, width=2)

    elif fh in ("thin_pencil_mustache", "thin_athletic_mustache", "thin_dark_mustache"):
        for side in (-1, 1):
            pts = quad_bezier((cx + side * 3, my - 11), (cx + side * 20, my - 14), (cx + side * 38, my - 4))
            draw_thick_curve(d, pts, bc, width=6)

    elif fh == "corncob_pipe":
        # Popeye's iconic corncob pipe!
        d.line([(cx + 16, my + 4), (cx + 76, my + 16)], fill=(60, 42, 28, 255), width=7)
        d.rounded_rectangle((cx + 68, my - 8, cx + 96, my + 26), radius=6, fill=(217, 165, 62, 255), outline=INK, width=3)
        d.ellipse((cx + 70, my - 12, cx + 94, my - 4), fill=(90, 50, 20, 255), outline=INK, width=2)
    elif fh == "straw_in_mouth":
        d.line([(cx + 10, my + 2), (cx + 66, my + 24)], fill=(234, 179, 8, 255), width=4)


# ---------------------------------------------------------------------------
# Front Hair Layer
# ---------------------------------------------------------------------------

def draw_front_hair(img, spec, m):
    hs = spec.get("hairStyle", "short_neat_dark")
    hw = spec.get("headwear", "none")
    if hs in ("bald", "none", "hidden_under_turban", "covered_by_headscarf"):
        return

    d = ImageDraw.Draw(img)
    cx, cy, w, ht = m["cx"], m["cy"], m["w"], m["h_top"]
    hc = hex_rgb(spec.get("hairColor", "#2A1E17"))
    hc_hi = shade(hc, 1.32)
    hc_sh = shade(hc, 0.72)

    if hs == "balding_sides_grey":
        # Erdal Bakkal / George Costanza: smooth balding dome + grey-dark tufts on sides
        for side in (-1, 1):
            tuft = smooth_closed([
                (cx + side * (w - 8), cy - 42),
                (cx + side * (w + 18), cy - 30),
                (cx + side * (w + 14), cy + 12),
                (cx + side * (w - 6), cy + 10),
            ], tension=0.25, steps=8)
            draw_poly_outline(d, tuft, fill=hc, outline=INK, width=4)
        # Subtle shiny dome highlight
        d.arc((cx - 42, cy - ht + 16, cx + 10, cy - ht + 48), 200, 320, fill=(255, 255, 255, 110), width=6)
        return

    if hs == "bald_crown_black_tufts":
        # Gargamel: bald top + wild dark tufts at ears
        for side in (-1, 1):
            tuft = [(cx + side * (w - 4), cy - 34), (cx + side * (w + 32), cy - 42),
                    (cx + side * (w + 20), cy - 12), (cx + side * (w + 34), cy + 8),
                    (cx + side * (w - 4), cy + 14)]
            draw_poly_outline(d, tuft, fill=hc, outline=INK, width=4)
        return

    if hs == "tall_frizzy_afro_curls":
        # Gaffur's front curly afro hairline bangs
        rng = random.Random(170)
        for dx in range(-86, 92, 22):
            by = cy - ht + 28 + abs(dx) * 0.24 + rng.randint(-4, 4)
            r = rng.randint(18, 24)
            d.ellipse((cx + dx - r, by - r, cx + dx + r, by + r), fill=hc, outline=INK, width=3)
        # Specular curl highlights
        for dx in (-44, -8, 32):
            d.arc((cx + dx - 12, cy - ht - 36, cx + dx + 12, cy - ht - 12), 200, 330, fill=hc_hi, width=4)
        return

    if hs in ("medieval_pageboy_bob", "golden_pageboy_bob", "sleek_dark_bob", "sixties_flipped_red_bob"):
        # Prens's medieval pageboy bob with clean straight bangs across forehead!
        top_dome = smooth_closed([
            (cx - w - 18, cy - 20),
            (cx - w - 10, cy - ht + 6),
            (cx, cy - ht - 22),
            (cx + w + 10, cy - ht + 6),
            (cx + w + 18, cy - 20),
            (cx + w - 4, cy - 32),
            (cx + 42, cy - 42),
            (cx, cy - 38),
            (cx - 42, cy - 42),
            (cx - w + 4, cy - 32),
        ], tension=0.18, steps=8)
        draw_poly_outline(d, top_dome, fill=hc, outline=INK, width=4)
        # Highlight band across bob
        d.arc((cx - 72, cy - ht + 8, cx + 72, cy - ht + 62), 205, 335, fill=hc_hi, width=8)
        return

    if hs == "slicked_widows_peak":
        # Komutan Logar's sharp Dracula/villain widow's peak!
        pts = smooth_closed([
            (cx - w - 8, cy - 12),
            (cx - w - 4, cy - ht + 8),
            (cx, cy - ht - 24),
            (cx + w + 4, cy - ht + 8),
            (cx + w + 8, cy - 12),
            (cx + w - 12, cy - 52),
            (cx + 38, cy - 72),
            (cx, cy - 34),  # sharp widow's peak point!
            (cx - 38, cy - 72),
            (cx - w + 12, cy - 52),
        ], tension=0.14, steps=8)
        draw_poly_outline(d, pts, fill=hc, outline=INK, width=4)
        d.arc((cx - 60, cy - ht + 2, cx + 60, cy - ht + 44), 210, 330, fill=hc_hi, width=7)
        return

    if hs == "seventies_feathered_sideburns":
        # Erşan Kuneri's 70s feathered hair + iconic thick sideburns!
        pts = smooth_closed([
            (cx - w - 20, cy + 4),
            (cx - w - 14, cy - ht + 4),
            (cx, cy - ht - 28),
            (cx + w + 14, cy - ht + 4),
            (cx + w + 20, cy + 4),
            (cx + w - 8, cy - 46),
            (cx + 20, cy - 62),
            (cx - 28, cy - 54),
            (cx - w + 8, cy - 46),
        ], tension=0.22, steps=8)
        draw_poly_outline(d, pts, fill=hc, outline=INK, width=4)
        # Thick 70s sideburns extending down cheeks
        for side in (-1, 1):
            sb = [(cx + side * (w - 4), cy - 12), (cx + side * (w + 6), cy - 8),
                  (cx + side * (w + 2), cy + 46), (cx + side * (w - 18), cy + 40)]
            draw_poly_outline(d, sb, fill=hc, outline=INK, width=3)
        d.arc((cx - 64, cy - ht - 4, cx + 64, cy - ht + 46), 205, 335, fill=hc_hi, width=8)
        return

    if hs in ("long_auburn_waves", "long_wavy_blonde", "long_glam_chestnut_waves",
              "long_braided_platinum", "long_grey_wizard_hair", "white_flowing_locks"):
        # Flowing center/side-parted front waves framing the face
        for side in (-1, 1):
            wave = smooth_closed([
                (cx - side * 8, cy - ht - 18),
                (cx + side * (w + 18), cy - ht + 10),
                (cx + side * (w + 22), cy + 36),
                (cx + side * (w - 4), cy + 28),
                (cx + side * (w - 14), cy - 46),
                (cx + side * 12, cy - 72),
            ], tension=0.22, steps=8)
            draw_poly_outline(d, wave, fill=hc, outline=INK, width=4)
            # Specular wave ribbon
            c_hi = cubic_bezier(
                (cx + side * 24, cy - ht + 6),
                (cx + side * (w + 6), cy - 62),
                (cx + side * (w + 12), cy - 12),
                (cx + side * (w + 4), cy + 16),
            )
            draw_thick_curve(d, c_hi, hc_hi, width=6)
        return

    if hs in ("spiky_blonde_anime", "spiky_black_anime", "spiky_snow_white", "wild_spiky_saiyan", "spiky_sky_blue", "short_spiky_dark", "nineties_spiky_dark"):
        # Dynamic anime spiky front bangs
        sp = [
            (cx - w - 12, cy - 14),
            (cx - w - 8, cy - ht + 4),
            (cx - 42, cy - ht - 30),
            (cx, cy - ht - 22),
            (cx + 42, cy - ht - 30),
            (cx + w + 8, cy - ht + 4),
            (cx + w + 12, cy - 14),
            (cx + w - 16, cy - 46),
            (cx + 46, cy - 20),
            (cx + 26, cy - 58),
            (cx, cy - 16),
            (cx - 26, cy - 58),
            (cx - 46, cy - 20),
            (cx - w + 16, cy - 46),
        ]
        draw_poly_outline(d, sp, fill=hc, outline=INK, width=4)
        d.line([(cx - 52, cy - ht + 16), (cx, cy - ht + 4), (cx + 52, cy - ht + 16)], fill=hc_hi, width=7)
        return

    if hs in ("swept_back_volume", "swept_silver_white", "slicked_back_dark", "slicked_silver_grey",
              "slicked_short_dark", "slicked_short_black", "slicked_golden_blonde", "combed_silver_grey",
              "retro_swept_red", "wavy_tall_forehead"):
        # Distinguished swept-back volume (Agâh Beyoğlu, Homelander, Ramiz Dayı, etc.)
        vol = 30 if "volume" in hs or "tall" in hs or "swept" in hs else 18
        pts = smooth_closed([
            (cx - w - 8, cy - 8),
            (cx - w - 6, cy - ht + 10),
            (cx - 52, cy - ht - vol + 4),
            (cx + 10, cy - ht - vol - 4),
            (cx + w + 6, cy - ht + 10),
            (cx + w + 8, cy - 8),
            (cx + w - 8, cy - 40),
            (cx + 58, cy - 68),
            (cx + 16, cy - 58),
            (cx - 28, cy - 68),
            (cx - w + 8, cy - 40),
        ], tension=0.22, steps=8)
        draw_poly_outline(d, pts, fill=hc, outline=INK, width=4)
        # Swept strand lines (softer, clearly reads as layered hair!)
        for off in (-22, -6, 12):
            c = quad_bezier((cx - 64, cy - ht + 16 + off * 0.45), (cx + 4, cy - ht - vol + 22 + off * 0.5), (cx + 64, cy - ht + 18 + off * 0.45))
            draw_thick_curve(d, c, hc_hi if off == -6 else hc_sh, width=5 if off == -6 else 3)
        return

    if hs == "short_parted_tuft":
        # Güdük Necmi's cheeky parted schoolboy hair with front tuft!
        pts = smooth_closed([
            (cx - w - 6, cy - 18),
            (cx - w, cy - ht + 10),
            (cx - 24, cy - ht - 22),
            (cx + 38, cy - ht - 18),
            (cx + w, cy - ht + 10),
            (cx + w + 6, cy - 18),
            (cx + w - 10, cy - 52),
            (cx + 22, cy - 64),
            (cx - 12, cy - 44),
            (cx - 44, cy - 64),
            (cx - w + 10, cy - 52),
        ], tension=0.22, steps=8)
        draw_poly_outline(d, pts, fill=hc, outline=INK, width=4)
        # Cheeky curling front tuft
        tuft = cubic_bezier((cx - 20, cy - ht + 12), (cx + 12, cy - ht - 34), (cx + 42, cy - ht - 22), (cx + 26, cy - ht + 4))
        draw_thick_curve(d, tuft, hc_hi, width=7)
        return

    if hs == "samurai_topknot_bun":
        # Samurai Jack topknot bun
        d.ellipse((cx - 26, cy - ht - 54, cx + 26, cy - ht - 6), fill=hc, outline=INK, width=4)
        d.rectangle((cx - 14, cy - ht - 18, cx + 14, cy - ht - 6), fill=(248, 250, 252, 255), outline=INK, width=2)

    # Default / wavy / messy / tousled / parted / short / buzzed / under-hat front hair
    messy = any(k in hs for k in ("messy", "tousled", "wavy", "curly", "shaggy", "fluffy", "ruffled", "neon"))
    bulge = 24 if messy else (6 if "buzzed" in hs else 16)
    bang_y = cy - 44 if messy else (cy - 68 if "receding" in hs or "buzzed" in hs else cy - 56)

    pts = smooth_closed([
        (cx - w - (12 if messy else 6), cy - 12),
        (cx - w - (6 if messy else 2), cy - ht + 10),
        (cx - 44, cy - ht - bulge),
        (cx + 44, cy - ht - bulge),
        (cx + w + (6 if messy else 2), cy - ht + 10),
        (cx + w + (12 if messy else 6), cy - 12),
        (cx + w - 10, cy - 44),
        (cx + 38, bang_y - 6),
        (cx + 10, bang_y + (12 if messy else 2)),
        (cx - 22, bang_y - 8),
        (cx - 52, bang_y + (8 if messy else 0)),
        (cx - w + 10, cy - 44),
    ], tension=0.22, steps=8)
    draw_poly_outline(d, pts, fill=hc, outline=INK, width=4)
    # Specular highlight arc
    d.arc((cx - 58, cy - ht + 2, cx + 58, cy - ht + 48), 210, 330, fill=hc_hi, width=6)


# ---------------------------------------------------------------------------
# Eyewear
# ---------------------------------------------------------------------------

def draw_eyewear(img, spec, m):
    ew = spec.get("eyewear", "none")
    if ew in ("none", "black_cloth_blindfold"):
        return

    d = ImageDraw.Draw(img)
    cx, ey = m["cx"], m["eye_y"]
    sep = 40

    if ew in ("amber_70s_aviators", "dark_aviators", "gold_aviator_glasses"):
        # Erşan Kuneri's iconic 70s amber aviators!
        frame = (217, 160, 42, 255) if "amber" in ew or "gold" in ew else (40, 44, 52, 255)
        lens = (196, 102, 20, 195) if "amber" in ew else ((18, 22, 30, 228) if "dark" in ew else (225, 240, 255, 70))
        ov = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        od = ImageDraw.Draw(ov)
        for side in (-1, 1):
            ex = cx + side * (sep + 4)
            poly = smooth_closed([
                (ex - 32, ey - 17), (ex + 32, ey - 17),
                (ex + 36, ey + 6), (ex + side * 12, ey + 28),
                (ex - side * 20, ey + 24), (ex - 34, ey + 2),
            ], tension=0.22, steps=8)
            od.polygon(poly, fill=lens)
            # Glossy diagonal sheen
            od.line([(ex - 16, ey - 12), (ex + 6, ey + 18)], fill=(255, 245, 210, 115), width=7)
            od.line(list(poly) + [poly[0]], fill=frame, width=5, joint="curve")
        # Double aviator bridge
        od.line([(cx - 12, ey - 15), (cx + 12, ey - 15)], fill=frame, width=4)
        od.line([(cx - 10, ey - 7), (cx + 10, ey - 7)], fill=frame, width=3)
        img.alpha_composite(ov)

    elif ew in ("thick_black_rect_glasses", "horn_rimmed_glasses", "dark_rect_sunglasses", "matrix_rimless_shades"):
        ov = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        od = ImageDraw.Draw(ov)
        dark = "sunglasses" in ew or "shades" in ew
        lens = (16, 20, 26, 232) if dark else (225, 242, 255, 65)
        frame = (22, 22, 26, 255)
        fw = 6 if "thick" in ew or "horn" in ew else 4
        h_r = 16 if "matrix" in ew else 21
        for side in (-1, 1):
            ex = cx + side * sep
            od.rounded_rectangle((ex - 31, ey - h_r, ex + 31, ey + h_r), radius=8, fill=lens, outline=frame, width=fw)
            od.line([(ex - 16, ey - h_r + 4), (ex - 4, ey + h_r - 6)], fill=(255, 255, 255, 95), width=5)
        od.line([(cx - 9, ey - 4), (cx + 9, ey - 4)], fill=frame, width=fw)
        img.alpha_composite(ov)

    elif ew in ("gold_wire_glasses", "wire_frame_glasses", "morpheus_round_shades"):
        ov = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        od = ImageDraw.Draw(ov)
        dark = "shades" in ew
        lens = (18, 22, 28, 235) if dark else (230, 244, 255, 55)
        frame = (212, 168, 62, 255) if "gold" in ew else (160, 174, 192, 255)
        r = 25 if dark else 26
        for side in (-1, 1):
            ex = cx + side * sep
            od.ellipse((ex - r, ey - r + 2, ex + r, ey + r + 2), fill=lens, outline=frame, width=4)
            od.arc((ex - r + 6, ey - r + 8, ex + r - 6, ey + r - 6), 205, 265, fill=(255, 255, 255, 130), width=4)
        od.arc((cx - 14, ey - 10, cx + 14, ey + 6), 190, 350, fill=frame, width=4)
        img.alpha_composite(ov)

    elif ew == "cyan_scifi_visor":
        ov = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        od = ImageDraw.Draw(ov)
        od.rounded_rectangle((cx - 78, ey - 18, cx + 78, ey + 18), radius=12, fill=(56, 189, 248, 195), outline=INK, width=4)
        od.line([(cx - 56, ey - 8), (cx + 30, ey - 8)], fill=(255, 255, 255, 190), width=5)
        img.alpha_composite(ov)


# ---------------------------------------------------------------------------
# Headwear (Crowns, Turbans, Headscarf, Hats, Caps, Headbands)
# ---------------------------------------------------------------------------

def draw_headwear(img, spec, m):
    hw = spec.get("headwear", "none")
    if hw == "none":
        return

    d = ImageDraw.Draw(img)
    cx, cy, w, ht = m["cx"], m["cy"], m["w"], m["h_top"]
    p1 = hex_rgb(spec.get("outfitPrimary", "#334155"))
    p2 = hex_rgb(spec.get("outfitSecondary", "#F59E0B"))

    if hw == "tilted_gold_crown":
        # Prens's iconic slightly tilted ornate gold crown!
        crown_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        cd = ImageDraw.Draw(crown_layer)
        by = cy - ht + 8
        pts = [
            (cx - 72, by + 22),
            (cx - 82, by - 46),
            (cx - 38, by - 14),
            (cx, by - 64),
            (cx + 38, by - 14),
            (cx + 82, by - 46),
            (cx + 72, by + 22),
        ]
        draw_poly_outline(cd, pts, fill=(245, 188, 28, 255), outline=INK, width=4)
        cd.rectangle((cx - 70, by + 4, cx + 70, by + 22), fill=(217, 138, 14, 255), outline=INK, width=3)
        # Crown jewels (ruby & sapphire)
        for jx, col in [(cx - 42, (220, 38, 38, 255)), (cx, (56, 189, 248, 255)), (cx + 42, (220, 38, 38, 255))]:
            cd.ellipse((jx - 8, by + 5, jx + 8, by + 21), fill=col, outline=INK, width=2)
        for jx, jy in [(cx - 82, by - 48), (cx, by - 66), (cx + 82, by - 48)]:
            cd.ellipse((jx - 8, jy - 8, jx + 8, jy + 8), fill=(254, 240, 138, 255), outline=INK, width=2)
        # Tilt crown playfully!
        crown_layer = crown_layer.rotate(-9, resample=Image.Resampling.BICUBIC, center=(cx, by))
        img.alpha_composite(crown_layer)

    elif hw == "ottoman_emerald_crown":
        # Hürrem Sultan's ornate Ottoman gold & emerald diadem!
        by = cy - ht + 16
        pts = [
            (cx - 78, by + 16),
            (cx - 64, by - 22),
            (cx - 34, by - 6),
            (cx, by - 58),
            (cx + 34, by - 6),
            (cx + 64, by - 22),
            (cx + 78, by + 16),
        ]
        draw_poly_outline(d, pts, fill=(245, 192, 46, 255), outline=INK, width=4)
        # Center large emerald teardrop + side emeralds
        d.polygon([(cx, by - 42), (cx + 14, by - 14), (cx, by + 8), (cx - 14, by - 14)], fill=(16, 185, 129, 255), outline=INK, width=3)
        for side in (-1, 1):
            d.ellipse((cx + side * 44 - 9, by - 10, cx + side * 44 + 9, by + 8), fill=(16, 185, 129, 255), outline=INK, width=2)
            d.ellipse((cx + side * 22 - 5, by - 2, cx + side * 22 + 5, by + 8), fill=(255, 255, 255, 255))

    elif hw == "pasha_feathered_turban":
        # Tosun Paşa's grand red & gold feathered Ottoman Pasha turban!
        ty = cy - ht + 48
        # Tall red/gold wrapped turban dome sitting snugly on brow
        dome = smooth_closed([
            (cx - 118, ty + 24), (cx - 126, ty - 42), (cx - 72, ty - 96),
            (cx, ty - 108), (cx + 72, ty - 96), (cx + 126, ty - 42),
            (cx + 118, ty + 24), (cx, ty + 8),
        ], tension=0.22, steps=8)
        draw_poly_outline(d, dome, fill=(185, 28, 28, 255), outline=INK, width=4)
        # Gold & cream diagonal turban wrap folds
        for off in (-32, 0, 32):
            c1 = quad_bezier((cx - 110, ty + 6 + off * 0.4), (cx, ty - 60 + off * 0.6), (cx + 110, ty + 14 + off * 0.4))
            draw_thick_curve(d, c1, (245, 192, 46, 255) if off == 0 else (248, 240, 220, 255), width=14)
            draw_thick_curve(d, c1, INK, width=3)
        # White feather plume (sorguç) + emerald brooch
        plume = smooth_closed([
            (cx, ty - 58), (cx - 24, ty - 122), (cx + 6, ty - 138), (cx + 30, ty - 104), (cx + 12, ty - 58)
        ], tension=0.25, steps=8)
        draw_poly_outline(d, plume, fill=(250, 250, 254, 255), outline=INK, width=3)
        d.ellipse((cx - 16, ty - 64, cx + 16, ty - 30), fill=(16, 185, 129, 255), outline=(245, 192, 46, 255), width=5)

    elif hw == "white_turban":
        # Aksakallı Dede's crisp wrapped white turban (sarık)!
        ty = cy - ht + 18
        dome = smooth_closed([
            (cx - 110, ty + 22), (cx - 116, ty - 34), (cx - 64, ty - 84),
            (cx, ty - 94), (cx + 64, ty - 84), (cx + 116, ty - 34),
            (cx + 110, ty + 22), (cx, ty + 10),
        ], tension=0.22, steps=8)
        draw_poly_outline(d, dome, fill=(246, 248, 252, 255), outline=INK, width=4)
        # Soft grey wrap folds
        for dy in (-44, -18, 6):
            c = quad_bezier((cx - 104, ty + dy + 16), (cx, ty + dy - 26), (cx + 104, ty + dy + 16))
            draw_thick_curve(d, c, (203, 213, 225, 255), width=5)

    elif hw == "patterned_headscarf":
        # Meryem's neatly draped patterned headscarf framing her face!
        sc1 = hex_rgb(spec.get("outfitSecondary", "#E879F9"))
        sc_hi = shade(sc1, 1.25)
        sc_sh = shade(sc1, 0.78)
        # Left & right face-framing drapes meeting neatly under chin
        for side in (-1, 1):
            drape = smooth_closed([
                (cx, cy - ht - 22),
                (cx + side * (w + 34), cy - ht + 12),
                (cx + side * (w + 42), cy + 48),
                (cx + side * 66, m["chin_y"] + 46),
                (cx, m["chin_y"] + 34),
                (cx + side * 36, m["chin_y"] + 4),
                (cx + side * (w - 4), cy + 16),
                (cx + side * (w - 8), cy - 64),
                (cx, cy - 82),
            ], tension=0.2, steps=8)
            draw_poly_outline(d, drape, fill=sc1 if side == -1 else sc_sh, outline=INK, width=4)
        # Delicate floral motif dots on scarf
        for fx, fy in [(cx - 98, cy - 42), (cx - 108, cy + 16), (cx + 98, cy - 36), (cx + 106, cy + 24), (cx - 46, cy - 106), (cx + 46, cy - 104)]:
            d.ellipse((fx - 7, fy - 7, fx + 7, fy + 7), fill=(254, 240, 138, 220))
            d.ellipse((fx - 3, fy - 3, fx + 3, fy + 3), fill=(244, 63, 94, 220))
        # Subtle highlight fold along top
        d.arc((cx - 88, cy - ht - 8, cx + 88, cy - ht + 48), 200, 340, fill=sc_hi, width=6)

    elif hw in ("tweed_flat_cap", "peaky_flat_cap"):
        # Kibar Feyzo & Thomas Shelby's classic flat cap (kasket)!
        cap_col = (138, 114, 86, 255) if hw == "tweed_flat_cap" else (48, 52, 62, 255)
        cap_sh = shade(cap_col, 0.75)
        ty = cy - ht + 22
        crown = smooth_closed([
            (cx - 116, ty + 14), (cx - 102, ty - 42), (cx, ty - 62),
            (cx + 108, ty - 38), (cx + 114, ty + 16), (cx, ty + 24),
        ], tension=0.22, steps=8)
        draw_poly_outline(d, crown, fill=cap_col, outline=INK, width=4)
        # Tweed texture lines for Kibar Feyzo
        if hw == "tweed_flat_cap":
            for tx in range(cx - 88, cx + 92, 16):
                d.line([(tx, ty - 44), (tx - 10, ty + 16)], fill=cap_sh, width=3)
        # Curved cap visor/brim
        brim = smooth_closed([
            (cx - 106, ty + 10), (cx, ty - 2), (cx + 118, ty + 16),
            (cx + 96, ty + 34), (cx - 86, ty + 28),
        ], tension=0.22, steps=8)
        draw_poly_outline(d, brim, fill=cap_sh, outline=INK, width=4)

    elif hw in ("black_porkpie_hat", "classic_dark_fedora", "gadget_grey_fedora", "white_cowboy_hat"):
        # Heisenberg porkpie, Indiana Jones / Gadget fedora, Red Kit cowboy hat
        col = (248, 246, 240, 255) if "white" in hw else ((110, 118, 130, 255) if "grey" in hw else ((74, 48, 32, 255) if "classic" in hw else (24, 26, 32, 255)))
        band = (180, 38, 38, 255) if "white" in hw else ((245, 192, 46, 255) if "grey" in hw else (50, 32, 22, 255))
        ty = cy - ht + 22
        brim_w = 156 if "cowboy" in hw or "classic" in hw else 138
        # Brim
        d.ellipse((cx - brim_w, ty - 8, cx + brim_w, ty + 36), fill=shade(col, 0.85), outline=INK, width=4)
        # Crown
        ch = 62 if "porkpie" in hw else 82
        crown = smooth_closed([
            (cx - 88, ty + 10), (cx - 76, ty - ch), (cx - 26, ty - ch - 8),
            (cx, ty - ch + (12 if "cowboy" in hw or "fedora" in hw else 2)),
            (cx + 26, ty - ch - 8), (cx + 76, ty - ch), (cx + 88, ty + 10),
        ], tension=0.18, steps=8)
        draw_poly_outline(d, crown, fill=col, outline=INK, width=4)
        d.rectangle((cx - 84, ty - 14, cx + 84, ty + 6), fill=band, outline=INK, width=3)

    elif hw == "luffy_straw_hat":
        # Monkey D. Luffy's iconic yellow straw hat with red ribbon!
        ty = cy - ht + 20
        d.ellipse((cx - 166, ty - 14, cx + 166, ty + 42), fill=(245, 196, 48, 255), outline=INK, width=4)
        d.pieslice((cx - 98, ty - 76, cx + 98, ty + 42), 180, 360, fill=(250, 208, 66, 255), outline=INK, width=4)
        d.rectangle((cx - 96, ty - 16, cx + 96, ty + 8), fill=(220, 38, 38, 255), outline=INK, width=3)

    elif hw == "pokemon_red_white_cap":
        # Ash Ketchum's iconic red & white Pokémon cap!
        ty = cy - ht + 24
        d.pieslice((cx - 102, ty - 74, cx + 102, ty + 44), 180, 360, fill=(220, 38, 38, 255), outline=INK, width=4)
        d.pieslice((cx - 64, ty - 68, cx + 64, ty + 28), 210, 330, fill=(252, 252, 254, 255), outline=INK, width=3)
        # Green iconic C/L emblem on white front panel
        d.arc((cx - 22, ty - 48, cx + 22, ty - 14), 160, 380, fill=(16, 185, 129, 255), width=7)
        # Cap visor
        d.ellipse((cx - 104, ty - 4, cx + 104, ty + 32), fill=(185, 28, 28, 255), outline=INK, width=4)

    elif hw == "leaf_ninja_headband":
        # Naruto's metal leaf ninja headband!
        ty = cy - ht + 44
        d.rounded_rectangle((cx - w - 2, ty - 18, cx + w + 2, ty + 18), radius=8, fill=(30, 58, 138, 255), outline=INK, width=4)
        d.rounded_rectangle((cx - 56, ty - 15, cx + 56, ty + 15), radius=6, fill=(203, 213, 225, 255), outline=INK, width=3)
        # Leaf swirl symbol
        d.arc((cx - 14, ty - 10, cx + 14, ty + 10), 0, 300, fill=INK, width=3)

    elif hw == "knit_beanie":
        # Jesse Pinkman's cozy knit beanie
        ty = cy - ht + 28
        d.pieslice((cx - 104, ty - 84, cx + 104, ty + 42), 180, 360, fill=p2, outline=INK, width=4)
        d.rounded_rectangle((cx - 106, ty - 12, cx + 106, ty + 20), radius=12, fill=shade(p2, 0.85), outline=INK, width=4)
        for rx in range(cx - 86, cx + 90, 18):
            d.line([(rx, ty - 10), (rx, ty + 18)], fill=shade(p2, 0.65), width=3)

    elif hw == "pointed_wizard_hat":
        # Gandalf's grey pointed wizard hat!
        ty = cy - ht + 20
        d.ellipse((cx - 168, ty - 12, cx + 168, ty + 38), fill=(100, 112, 128, 255), outline=INK, width=4)
        cone = [(cx - 90, ty + 10), (cx - 18, ty - 120), (cx + 56, ty - 100), (cx + 12, ty - 72), (cx + 90, ty + 10)]
        draw_poly_outline(d, cone, fill=(120, 132, 148, 255), outline=INK, width=4)

    elif hw == "deerstalker_hat":
        # Sherlock Holmes's plaid deerstalker hat
        ty = cy - ht + 22
        d.pieslice((cx - 102, ty - 76, cx + 102, ty + 42), 180, 360, fill=(132, 108, 82, 255), outline=INK, width=4)
        d.ellipse((cx - 116, ty - 2, cx + 116, ty + 28), fill=(104, 84, 62, 255), outline=INK, width=4)

    elif hw == "white_sailor_cap":
        # Popeye's crisp white sailor cap
        ty = cy - ht + 24
        d.ellipse((cx - 98, ty - 56, cx + 98, ty + 16), fill=(250, 252, 255, 255), outline=INK, width=4)
        d.rectangle((cx - 82, ty - 8, cx + 82, ty + 18), fill=(24, 34, 58, 255), outline=INK, width=4)

    elif hw in ("silver_gondor_circlet", "dragon_silver_circlet"):
        ty = cy - ht + 44
        d.rounded_rectangle((cx - w + 4, ty - 8, cx + w - 4, ty + 10), radius=6, fill=(226, 232, 240, 255), outline=INK, width=3)
        d.polygon([(cx, ty - 24), (cx + 12, ty + 2), (cx, ty + 16), (cx - 12, ty + 2)], fill=(56, 189, 248, 255), outline=INK, width=2)


# ---------------------------------------------------------------------------
# Iconic Props (Cat Mask, Turkish Tea Glass, Paper Ship, Goblet, etc.)
# ---------------------------------------------------------------------------

def draw_iconic_prop(img, spec, m):
    prop = spec.get("iconicProp", "none")
    if prop in ("none", "green_portal_swirl", "ki_aura_glow", "cyan_energy_aura",
                "matrix_code_glow", "red_lightsaber_glow", "green_lightsaber_glow",
                "viking_war_paint", "pajama_buttons", "school_cap_badge", "gold_epaulets",
                "knit_scarf"):
        return

    d = ImageDraw.Draw(img)
    cx, cy = m["cx"], m["cy"]
    sh_y = m["chin_y"] + 44

    if prop == "cat_mask_held":
        # Agâh Beyoğlu's iconic white cat mask held beside shoulder!
        mx, my = 398, 396
        # Mask ears & oval face
        ears_face = smooth_closed([
            (mx - 42, my - 10), (mx - 44, my - 66), (mx - 12, my - 38),
            (mx + 12, my - 38), (mx + 44, my - 66), (mx + 42, my - 10),
            (mx + 34, my + 38), (mx, my + 52), (mx - 34, my + 38),
        ], tension=0.16, steps=8)
        draw_poly_outline(d, ears_face, fill=(248, 250, 252, 255), outline=INK, width=4)
        # Inner pink/dark ear accents + dramatic cat eyes & whiskers
        d.polygon([(mx - 36, my - 22), (mx - 36, my - 50), (mx - 18, my - 32)], fill=(226, 232, 240, 255))
        d.polygon([(mx + 36, my - 22), (mx + 36, my - 50), (mx + 18, my - 32)], fill=(226, 232, 240, 255))
        d.polygon([(mx - 28, my - 6), (mx - 8, my - 2), (mx - 20, my + 6)], fill=INK)
        d.polygon([(mx + 28, my - 6), (mx + 8, my - 2), (mx + 20, my + 6)], fill=INK)
        d.polygon([(mx - 6, my + 12), (mx + 6, my + 12), (mx, my + 20)], fill=(244, 63, 94, 255))
        for side in (-1, 1):
            d.line([(mx + side * 14, my + 18), (mx + side * 46, my + 14)], fill=INK, width=3)
            d.line([(mx + side * 14, my + 24), (mx + side * 44, my + 28)], fill=INK, width=3)

    elif prop == "turkish_tea_glass":
        # Erdal Bakkal's iconic tulip-shaped Turkish tea glass (ince belli çay bardağı) + saucer!
        gx, gy = 398, 412
        # Saucer
        d.ellipse((gx - 48, gy + 36, gx + 48, gy + 58), fill=(248, 250, 252, 255), outline=INK, width=4)
        d.ellipse((gx - 28, gy + 41, gx + 28, gy + 53), fill=(220, 38, 38, 180))
        # Tulip glass silhouette
        glass = smooth_closed([
            (gx - 28, gy - 44), (gx + 28, gy - 44),
            (gx + 18, gy - 4), (gx + 30, gy + 34),
            (gx + 18, gy + 46), (gx - 18, gy + 46),
            (gx - 30, gy + 34), (gx - 18, gy - 4),
        ], tension=0.22, steps=8)
        draw_poly_outline(d, glass, fill=(224, 242, 254, 210), outline=INK, width=4)
        # Rich crimson-amber Turkish tea inside!
        tea = smooth_closed([
            (gx - 20, gy - 22), (gx + 20, gy - 22),
            (gx + 15, gy - 2), (gx + 25, gy + 32),
            (gx + 14, gy + 42), (gx - 14, gy + 42),
            (gx - 25, gy + 32), (gx - 15, gy - 2),
        ], tension=0.2, steps=8)
        d.polygon(tea, fill=(180, 42, 18, 235))
        # Glass highlight + gentle steam curls
        d.line([(gx - 14, gy - 32), (gx - 12, gy + 26)], fill=(255, 255, 255, 190), width=5)
        for sx in (gx - 10, gx + 8):
            st = cubic_bezier((sx, gy - 54), (sx - 10, gy - 72), (sx + 10, gy - 88), (sx, gy - 104))
            draw_thick_curve(d, st, (255, 255, 255, 175), width=4)

    elif prop == "paper_ship_wave":
        # İsmail Abi's white folded paper ship ("O gemi bir gün gelecek!") + wave!
        sx, sy = 406, 408
        d.polygon([(sx - 56, sy + 16), (sx + 56, sy + 16), (sx + 36, sy + 42), (sx - 36, sy + 42)], fill=(248, 250, 252, 255), outline=INK, width=4)
        d.polygon([(sx - 28, sy + 16), (sx, sy - 38), (sx + 28, sy + 16)], fill=(226, 232, 240, 255), outline=INK, width=4)
        # Sea wave curl under ship
        wv = cubic_bezier((sx - 68, sy + 48), (sx - 24, sy + 32), (sx + 24, sy + 64), (sx + 68, sy + 44))
        draw_thick_curve(d, wv, (56, 189, 248, 255), width=8)

    elif prop in ("royal_goblet", "gold_wine_goblet"):
        gx, gy = 404, 418
        d.polygon([(gx - 28, gy - 36), (gx + 28, gy - 36), (gx + 18, gy + 10), (gx - 18, gy + 10)], fill=(245, 192, 46, 255), outline=INK, width=4)
        d.rectangle((gx - 7, gy + 10, gx + 7, gy + 44), fill=(217, 138, 14, 255), outline=INK, width=3)
        d.ellipse((gx - 26, gy + 38, gx + 26, gy + 54), fill=(245, 192, 46, 255), outline=INK, width=3)
        d.ellipse((gx - 10, gy - 22, gx + 10, gy - 4), fill=(220, 38, 38, 255), outline=INK, width=2)

    elif prop in ("glowing_wooden_staff", "wizard_staff"):
        # Aksakallı Dede / Gandalf glowing wooden staff!
        d.line([(416, 140), (392, 505)], fill=(120, 74, 38, 255), width=16)
        d.line([(416, 140), (392, 505)], fill=INK, width=4)
        add_soft_layer(img, lambda ld: ld.ellipse((376, 98, 456, 178), fill=(254, 240, 138, 200)), blur=14)
        d.ellipse((396, 118, 436, 158), fill=(255, 255, 230, 255), outline=(245, 192, 46, 255), width=4)

    elif prop == "emerald_necklace":
        # Hürrem Sultan's ornate emerald teardrop necklace!
        d.arc((cx - 48, sh_y - 16, cx + 48, sh_y + 38), 10, 170, fill=(245, 192, 46, 255), width=6)
        d.polygon([(cx, sh_y + 24), (cx + 14, sh_y + 46), (cx, sh_y + 68), (cx - 14, sh_y + 46)], fill=(16, 185, 129, 255), outline=(245, 192, 46, 255), width=4)

    elif prop == "red_neck_kerchief":
        # Kibar Feyzo's bright red Anatolian kerchief tied around neck!
        d.polygon([(cx - 46, sh_y - 2), (cx + 46, sh_y - 2), (cx, sh_y + 52)], fill=(220, 38, 38, 255), outline=INK, width=4)
        d.ellipse((cx - 12, sh_y + 10, cx + 12, sh_y + 32), fill=(185, 28, 28, 255), outline=INK, width=3)

    elif prop == "gold_medallion_chain":
        # Erşan Kuneri's 70s gold chain + chunky medallion!
        d.arc((cx - 38, sh_y - 10, cx + 38, sh_y + 52), 15, 165, fill=(245, 192, 46, 255), width=6)
        d.ellipse((cx - 16, sh_y + 38, cx + 16, sh_y + 70), fill=(250, 204, 21, 255), outline=INK, width=3)
        d.ellipse((cx - 8, sh_y + 46, cx + 8, sh_y + 62), fill=(217, 138, 14, 255))

    elif prop == "floral_scarf_pin":
        # Meryem's delicate floral pin under chin!
        px, py = cx, m["chin_y"] + 26
        for ang in range(0, 360, 60):
            rad = math.radians(ang)
            d.ellipse((px + math.cos(rad) * 10 - 6, py + math.sin(rad) * 10 - 6,
                       px + math.cos(rad) * 10 + 6, py + math.sin(rad) * 10 + 6), fill=(244, 114, 182, 255), outline=INK, width=2)
        d.ellipse((px - 6, py - 6, px + 6, py + 6), fill=(250, 204, 21, 255), outline=INK, width=2)

    elif prop == "glowing_shoulder_sigil":
        # Komutan Logar's glowing sci-fi shoulder insignia!
        add_soft_layer(img, lambda ld: ld.ellipse((344, 388, 412, 456), fill=(217, 70, 239, 190)), blur=10)
        d.polygon([(378, 398), (402, 422), (378, 446), (354, 422)], fill=(240, 171, 252, 255), outline=INK, width=3)

    elif prop == "blue_crystal":
        # Heisenberg's glowing blue crystal!
        add_soft_layer(img, lambda ld: ld.ellipse((362, 366, 452, 456), fill=(56, 189, 248, 160)), blur=14)
        d.polygon([(406, 372), (438, 404), (424, 450), (386, 442), (378, 398)], fill=(56, 189, 248, 255), outline=INK, width=4)
        d.polygon([(406, 372), (438, 404), (406, 416)], fill=(186, 230, 253, 255))

    elif prop == "badge_456":
        d.rounded_rectangle((cx + 52, sh_y + 44, cx + 114, sh_y + 82), radius=6, fill=(248, 250, 252, 255), outline=INK, width=3)
        d.rectangle((cx + 62, sh_y + 54, cx + 104, sh_y + 72), fill=(15, 118, 110, 255))

    elif prop == "red_lapel_rose":
        rx, ry = cx + 66, sh_y + 48
        d.ellipse((rx - 14, ry - 14, rx + 14, ry + 14), fill=(220, 38, 38, 255), outline=INK, width=3)
        d.arc((rx - 8, ry - 8, rx + 8, ry + 8), 0, 260, fill=(254, 202, 202, 220), width=3)

    elif prop == "tesbih_beads":
        for k in range(7):
            bx = 382 + int(math.cos(k * 0.7) * 24)
            by = 410 + k * 14
            d.ellipse((bx - 8, by - 8, bx + 8, by + 8), fill=(180, 83, 9, 255), outline=INK, width=2)

    elif prop == "hanafuda_earrings":
        for side in (-1, 1):
            ex = cx + side * (m["w"] + 4)
            ey = m["cy"] + 44
            d.rectangle((ex - 10, ey, ex + 10, ey + 34), fill=(248, 250, 252, 255), outline=INK, width=3)
            d.ellipse((ex - 6, ey + 5, ex + 6, ey + 17), fill=(220, 38, 38, 255))

    elif prop == "joker_card":
        d.rounded_rectangle((366, 368, 434, 456), radius=8, fill=(248, 250, 252, 255), outline=INK, width=4)
        d.polygon([(400, 392), (416, 412), (400, 432), (384, 412)], fill=(124, 58, 237, 255))

    elif prop == "eggo_waffle":
        d.ellipse((362, 376, 444, 458), fill=(234, 179, 8, 255), outline=INK, width=4)
        for gx in range(378, 434, 16):
            d.line([(gx, 386), (gx, 448)], fill=(161, 98, 7, 255), width=3)
            d.line([(372, gx + 14), (434, gx + 14)], fill=(161, 98, 7, 255), width=3)

    elif prop == "chess_queen_piece":
        d.polygon([(384, 452), (424, 452), (414, 396), (422, 376), (404, 386), (386, 376), (394, 396)], fill=(248, 250, 252, 255), outline=INK, width=4)

    elif prop == "worlds_best_boss_mug":
        d.rounded_rectangle((368, 386, 432, 452), radius=8, fill=(248, 250, 252, 255), outline=INK, width=4)
        d.arc((424, 398, 450, 438), 270, 90, fill=INK, width=5)
        d.rectangle((380, 408, 420, 426), fill=(37, 99, 235, 255))

    elif prop == "cyan_caveman_tie":
        d.polygon([(cx - 32, sh_y + 10), (cx + 32, sh_y + 10), (cx + 22, sh_y + 68), (cx, sh_y + 92), (cx - 22, sh_y + 68)], fill=(56, 189, 248, 255), outline=INK, width=4)

    elif prop in ("sword_hilt", "katana_hilt", "power_sword_hilt", "wolf_pommel"):
        d.line([(388, 326), (444, 240)], fill=(148, 163, 184, 255), width=16)
        d.line([(388, 326), (444, 240)], fill=INK, width=4)
        d.line([(374, 294), (426, 328)], fill=(245, 192, 46, 255), width=12)

    elif prop == "soccer_ball_peek":
        d.ellipse((356, 380, 452, 476), fill=(250, 252, 255, 255), outline=INK, width=4)
        d.polygon([(404, 404), (422, 418), (416, 438), (392, 438), (386, 418)], fill=INK)

    elif prop == "pokeball_pin":
        d.pieslice((378, 388, 434, 444), 180, 360, fill=(220, 38, 38, 255), outline=INK, width=4)
        d.pieslice((378, 388, 434, 444), 0, 180, fill=(252, 252, 254, 255), outline=INK, width=4)
        d.ellipse((396, 406, 416, 426), fill=(252, 252, 254, 255), outline=INK, width=4)

    elif prop == "hat_propeller_gadget":
        d.line([(cx, 54), (cx, 88)], fill=(148, 163, 184, 255), width=8)
        d.ellipse((cx - 56, 46, cx + 56, 62), fill=(245, 192, 46, 255), outline=INK, width=3)

    elif prop == "lightning_bolt_chest":
        d.polygon([(cx + 12, sh_y + 24), (cx - 16, sh_y + 62), (cx + 2, sh_y + 62), (cx - 12, sh_y + 104), (cx + 24, sh_y + 52), (cx + 6, sh_y + 52)],
                  fill=(250, 204, 21, 255), outline=INK, width=3)

    elif prop == "red_bandana_scarf":
        d.polygon([(cx - 56, sh_y - 4), (cx + 56, sh_y - 4), (cx, sh_y + 56)], fill=(220, 38, 38, 255), outline=INK, width=4)

    elif prop == "one_ring_chain":
        d.arc((cx - 34, sh_y - 6, cx + 34, sh_y + 54), 15, 165, fill=(203, 213, 225, 255), width=4)
        d.ellipse((cx - 14, sh_y + 40, cx + 14, sh_y + 68), outline=(245, 192, 46, 255), width=7)

    elif prop == "magnifying_glass":
        d.line([(394, 430), (434, 474)], fill=(120, 74, 38, 255), width=12)
        d.ellipse((356, 366, 416, 426), fill=(186, 230, 253, 160), outline=(217, 165, 62, 255), width=6)

    elif prop == "red_blue_pills":
        d.rounded_rectangle((366, 404, 402, 424), radius=10, fill=(220, 38, 38, 255), outline=INK, width=3)
        d.rounded_rectangle((408, 418, 444, 438), radius=10, fill=(37, 99, 235, 255), outline=INK, width=3)

    elif prop in ("gold_earrings", "pearl_earrings"):
        col = (245, 192, 46, 255) if "gold" in prop else (248, 250, 252, 255)
        for side in (-1, 1):
            ex = cx + side * (m["w"] + 2)
            d.ellipse((ex - 9, m["cy"] + 36, ex + 9, m["cy"] + 54), fill=col, outline=INK, width=3)

    elif prop == "cigar":
        d.line([(cx + 18, m["mouth_y"] + 4), (cx + 78, m["mouth_y"] + 20)], fill=(120, 62, 28, 255), width=10)
        d.ellipse((cx + 72, m["mouth_y"] + 14, cx + 84, m["mouth_y"] + 26), fill=(249, 115, 22, 255))


# ---------------------------------------------------------------------------
# Bespoke Non-Human & Masked/Helmeted Species Renderers (15 Iconic Characters!)
# ---------------------------------------------------------------------------

def draw_masked_helmet(img, spec):
    d = ImageDraw.Draw(img)
    cid = spec["id"]
    cx, cy = 256, 238

    if cid == "av_043":  # Batman
        # Dark armored cape & chest
        d.polygon([(56, 512), (96, 372), (256, 344), (416, 372), (456, 512)], fill=(18, 22, 32, 255), outline=INK, width=4)
        # Yellow oval & bat chest emblem
        d.ellipse((202, 420, 310, 474), fill=(250, 204, 21, 255), outline=INK, width=4)
        d.polygon([(256, 432), (266, 440), (294, 434), (278, 456), (256, 464), (234, 456), (218, 434), (246, 440)], fill=(18, 22, 32, 255))
        # Pointed bat cowl
        cowl = [
            (cx - 94, cy + 44), (cx - 102, cy - 42), (cx - 92, cy - 178), (cx - 52, cy - 110),
            (cx, cy - 122), (cx + 52, cy - 110), (cx + 92, cy - 178), (cx + 102, cy - 42),
            (cx + 94, cy + 44), (cx + 58, cy + 114), (cx, cy + 126), (cx - 58, cy + 114),
        ]
        draw_poly_outline(d, cowl, fill=(24, 28, 40, 255), outline=INK, width=4)
        # Subtle blue-grey highlight on cowl left
        d.polygon([(cx - 88, cy - 156), (cx - 60, cy - 102), (cx - 86, cy + 10)], fill=(51, 65, 85, 130))
        # Exposed chiseled lower jaw
        jaw = [(cx - 64, cy + 46), (cx + 64, cy + 46), (cx + 48, cy + 108), (cx, cy + 122), (cx - 48, cy + 108)]
        draw_poly_outline(d, jaw, fill=(232, 190, 160, 255), outline=INK, width=4)
        d.line([(cx - 26, cy + 84), (cx + 26, cy + 84)], fill=INK, width=4)
        # Glowing white narrow Batman eyes!
        d.polygon([(cx - 64, cy - 4), (cx - 18, cy + 6), (cx - 54, cy + 18)], fill=(248, 250, 252, 255), outline=INK, width=2)
        d.polygon([(cx + 64, cy - 4), (cx + 18, cy + 6), (cx + 54, cy + 18)], fill=(248, 250, 252, 255), outline=INK, width=2)

    elif cid == "av_067":  # Darth Vader
        # Black cape & chest control box
        d.polygon([(52, 512), (92, 368), (256, 344), (420, 368), (460, 512)], fill=(18, 20, 26, 255), outline=INK, width=4)
        d.rounded_rectangle((208, 424, 304, 492), radius=8, fill=(38, 42, 52, 255), outline=INK, width=3)
        for bx, col in [(224, (239, 68, 68, 255)), (250, (56, 189, 248, 255)), (276, (34, 197, 94, 255))]:
            d.rectangle((bx, 440, bx + 14, 456), fill=col)
        # Samurai flared Vader helmet dome
        helm = smooth_closed([
            (cx, cy - 146), (cx + 98, cy - 110), (cx + 112, cy - 2),
            (cx + 142, cy + 104), (cx + 76, cy + 122), (cx, cy + 114),
            (cx - 76, cy + 122), (cx - 142, cy + 104), (cx - 112, cy - 2),
            (cx - 98, cy - 110),
        ], tension=0.18, steps=8)
        draw_poly_outline(d, helm, fill=(22, 24, 32, 255), outline=INK, width=4)
        # Glossy metallic specular highlight on dome
        d.arc((cx - 82, cy - 130, cx + 22, cy - 24), 195, 295, fill=(148, 163, 184, 175), width=12)
        # Dark almond eye lenses
        d.polygon([(cx - 72, cy - 8), (cx - 14, cy - 18), (cx - 16, cy + 20), (cx - 64, cy + 22)], fill=(10, 10, 14, 255), outline=(71, 85, 105, 255), width=3)
        d.polygon([(cx + 72, cy - 8), (cx + 14, cy - 18), (cx + 16, cy + 20), (cx + 64, cy + 22)], fill=(10, 10, 14, 255), outline=(71, 85, 105, 255), width=3)
        # Triangular metallic breathing grille!
        grille = [(cx, cy + 26), (cx + 56, cy + 104), (cx - 56, cy + 104)]
        draw_poly_outline(d, grille, fill=(52, 58, 70, 255), outline=(148, 163, 184, 255), width=3)
        for gx in range(cx - 34, cx + 38, 14):
            d.line([(gx, cy + 58), (gx, cy + 100)], fill=(18, 20, 26, 255), width=5)

    elif cid == "av_069":  # The Mandalorian
        # Beskar armored pauldrons & cape
        d.polygon([(62, 512), (96, 368), (256, 344), (416, 368), (450, 512)], fill=(68, 52, 42, 255), outline=INK, width=4)
        d.ellipse((68, 366, 176, 444), fill=(180, 190, 202, 255), outline=INK, width=4)
        d.ellipse((336, 366, 444, 444), fill=(180, 190, 202, 255), outline=INK, width=4)
        # Gleaming silver Beskar helmet
        helm = smooth_closed([
            (cx, cy - 144), (cx + 96, cy - 108), (cx + 104, cy - 6),
            (cx + 88, cy + 106), (cx + 36, cy + 124), (cx, cy + 124),
            (cx - 36, cy + 124), (cx - 88, cy + 106), (cx - 104, cy - 6),
            (cx - 96, cy - 108),
        ], tension=0.18, steps=8)
        draw_poly_outline(d, helm, fill=(192, 202, 214, 255), outline=INK, width=4)
        # Metallic shading & sheen
        d.polygon([(cx + 18, cy - 140), (cx + 100, cy - 80), (cx + 88, cy + 110), (cx + 18, cy + 120)], fill=(134, 146, 162, 145))
        d.arc((cx - 80, cy - 126, cx + 30, cy - 22), 195, 295, fill=(255, 255, 255, 210), width=14)
        # Iconic black T-shaped visor!
        visor = [
            (cx - 84, cy - 14), (cx + 84, cy - 14), (cx + 76, cy + 14),
            (cx + 16, cy + 14), (cx + 14, cy + 120), (cx - 14, cy + 120),
            (cx - 16, cy + 14), (cx - 76, cy + 14),
        ]
        draw_poly_outline(d, visor, fill=(14, 16, 22, 255), outline=INK, width=3)


def draw_yoda(img, spec):
    d = ImageDraw.Draw(img)
    cx, cy = 256, 252
    g = (132, 184, 88, 255)
    g_sh = shade(g, 0.78)
    # Beige Jedi robes
    d.polygon([(74, 512), (108, 376), (256, 352), (404, 376), (438, 512)], fill=(214, 192, 152, 255), outline=INK, width=4)
    d.polygon([(170, 366), (256, 464), (342, 366)], fill=(120, 86, 54, 255), outline=INK, width=4)
    # Long pointed horizontal green Yoda ears!
    for side in (-1, 1):
        ear = smooth_closed([
            (cx + side * 78, cy - 26), (cx + side * 226, cy - 42),
            (cx + side * 204, cy + 14), (cx + side * 82, cy + 22),
        ], tension=0.2, steps=8)
        draw_poly_outline(d, ear, fill=g, outline=INK, width=4)
        d.line([(cx + side * 96, cy - 8), (cx + side * 194, cy - 22)], fill=(196, 134, 134, 160), width=10)
    # Wrinkly green head
    head = smooth_closed([
        (cx, cy - 94), (cx + 92, cy - 64), (cx + 96, cy + 18),
        (cx + 68, cy + 84), (cx, cy + 96), (cx - 68, cy + 84),
        (cx - 96, cy + 18), (cx - 92, cy - 64),
    ], tension=0.22, steps=8)
    draw_poly_outline(d, head, fill=g, outline=INK, width=4)
    # White wisps on sides + forehead wrinkles
    for side in (-1, 1):
        d.arc((cx + side * 66 - 24, cy - 72, cx + side * 66 + 24, cy - 18), 200, 340, fill=(242, 246, 250, 230), width=7)
    d.arc((cx - 42, cy - 66, cx + 42, cy - 42), 195, 345, fill=g_sh, width=4)
    d.arc((cx - 32, cy - 52, cx + 32, cy - 30), 195, 345, fill=g_sh, width=4)
    # Wise amber eyes
    for side in (-1, 1):
        ex = cx + side * 38
        d.ellipse((ex - 22, cy - 14, ex + 22, cy + 18), fill=(252, 250, 240, 255), outline=INK, width=3)
        d.ellipse((ex - 12, cy - 10, ex + 12, cy + 14), fill=(180, 124, 34, 255), outline=INK, width=2)
        d.ellipse((ex - 6, cy - 4, ex + 6, cy + 8), fill=INK)
        d.ellipse((ex - 8, cy - 6, ex - 2, cy), fill=(255, 255, 255, 255))
    # Serene wise smile
    draw_thick_curve(d, quad_bezier((cx - 28, cy + 52), (cx, cy + 66), (cx + 28, cy + 52)), INK, width=4)


def draw_smurf(img, spec):
    d = ImageDraw.Draw(img)
    cx, cy = 256, 258
    blue = (56, 168, 242, 255)
    is_papa = spec["id"] == "av_071"
    # Back blonde hair for Şirine
    if not is_papa:
        hair = smooth_closed([
            (cx - 118, cy - 40), (cx - 146, cy + 80), (cx - 120, cy + 210),
            (cx + 120, cy + 210), (cx + 146, cy + 80), (cx + 118, cy - 40),
        ], tension=0.22, steps=8)
        draw_poly_outline(d, hair, fill=(245, 200, 48, 255), outline=INK, width=4)
    # Outfit
    col = (220, 38, 38, 255) if is_papa else (248, 250, 252, 255)
    d.polygon([(92, 512), (124, 382), (256, 362), (388, 382), (420, 512)], fill=col, outline=INK, width=4)
    # Smurf ears & round blue head
    for side in (-1, 1):
        d.ellipse((cx + side * 88 - 18, cy - 14, cx + side * 88 + 18, cy + 28), fill=blue, outline=INK, width=4)
    d.ellipse((cx - 94, cy - 92, cx + 94, cy + 92), fill=blue, outline=INK, width=4)
    # Big cartoon eyes
    for side in (-1, 1):
        ex = cx + side * 26
        d.ellipse((ex - 20, cy - 32, ex + 20, cy + 16), fill=(255, 255, 255, 255), outline=INK, width=4)
        d.ellipse((ex - 9, cy - 16, ex + 9, cy + 6), fill=INK)
        d.ellipse((ex - 5, cy - 12, ex + 1, cy - 6), fill=(255, 255, 255, 255))
        if not is_papa:
            d.line([(ex + side * 18, cy - 16), (ex + side * 28, cy - 26)], fill=INK, width=4)
    # Round Smurf nose
    d.ellipse((cx - 22, cy - 2, cx + 22, cy + 32), fill=shade(blue, 1.15), outline=INK, width=4)
    # Papa Smurf's fluffy white beard!
    if is_papa:
        beard = smooth_closed([
            (cx - 86, cy + 26), (cx - 34, cy + 20), (cx + 34, cy + 20), (cx + 86, cy + 26),
            (cx + 84, cy + 104), (cx + 42, cy + 142), (cx, cy + 150), (cx - 42, cy + 142), (cx - 84, cy + 104),
        ], tension=0.25, steps=8)
        draw_poly_outline(d, beard, fill=(248, 250, 252, 255), outline=INK, width=4)
        draw_thick_curve(d, quad_bezier((cx - 24, cy + 48), (cx, cy + 64), (cx + 24, cy + 48)), INK, width=4)
    else:
        draw_thick_curve(d, quad_bezier((cx - 24, cy + 48), (cx, cy + 64), (cx + 24, cy + 48)), (220, 38, 78, 255), width=6)
    # Floppy Phrygian Smurf cap!
    cap_c = (220, 38, 38, 255) if is_papa else (250, 252, 255, 255)
    cap = smooth_closed([
        (cx - 102, cy - 42), (cx - 118, cy - 128), (cx - 34, cy - 194),
        (cx + 76, cy - 166), (cx + 128, cy - 102), (cx + 68, cy - 92),
        (cx + 98, cy - 42), (cx, cy - 62),
    ], tension=0.24, steps=8)
    draw_poly_outline(d, cap, fill=cap_c, outline=INK, width=4)


def draw_pikachu(img, spec):
    d = ImageDraw.Draw(img)
    cx, cy = 256, 268
    yel = (252, 212, 34, 255)
    # Electric lightning tail spark behind shoulder
    add_soft_layer(img, lambda ld: ld.ellipse((340, 280, 466, 406), fill=(254, 240, 138, 175)), blur=18)
    tail = [(360, 420), (392, 360), (370, 356), (424, 278), (446, 294), (406, 352), (430, 356), (382, 434)]
    draw_poly_outline(d, tail, fill=(250, 204, 21, 255), outline=INK, width=4)
    # Tall black-tipped pointed ears!
    for side in (-1, 1):
        ear = smooth_closed([
            (cx + side * 52, cy - 78), (cx + side * 126, cy - 208),
            (cx + side * 144, cy - 178), (cx + side * 92, cy - 52),
        ], tension=0.18, steps=8)
        draw_poly_outline(d, ear, fill=yel, outline=INK, width=4)
        # Black ear tip
        tip = [(cx + side * 100, cy - 166), (cx + side * 126, cy - 208), (cx + side * 144, cy - 178), (cx + side * 116, cy - 134)]
        draw_poly_outline(d, tip, fill=(24, 24, 30, 255), outline=INK, width=3)
    # Chubby yellow body + round head
    d.ellipse((cx - 102, cy + 56, cx + 102, cy + 236), fill=yel, outline=INK, width=4)
    head = smooth_closed([
        (cx, cy - 108), (cx + 96, cy - 78), (cx + 114, cy + 16),
        (cx + 88, cy + 92), (cx, cy + 106), (cx - 88, cy + 92),
        (cx - 114, cy + 16), (cx - 96, cy - 78),
    ], tension=0.22, steps=8)
    draw_poly_outline(d, head, fill=yel, outline=INK, width=4)
    # Rosy red electric cheeks!
    for side in (-1, 1):
        d.ellipse((cx + side * 72 - 26, cy + 18, cx + side * 72 + 26, cy + 70), fill=(239, 68, 68, 255), outline=INK, width=3)
    # Shiny dark eyes with bright catchlights!
    for side in (-1, 1):
        ex = cx + side * 46
        d.ellipse((ex - 20, cy - 28, ex + 20, cy + 12), fill=(22, 20, 26, 255))
        d.ellipse((ex - 10, cy - 20, ex + 2, cy - 8), fill=(255, 255, 255, 255))
    # Tiny triangle nose + cute 'w' smile!
    d.polygon([(cx - 7, cy + 8), (cx + 7, cy + 8), (cx, cy + 16)], fill=INK)
    d.arc((cx - 24, cy + 16, cx, cy + 38), 10, 175, fill=INK, width=4)
    d.arc((cx, cy + 16, cx + 24, cy + 38), 5, 170, fill=INK, width=4)


def draw_turtle(img, spec):
    # Leonardo (Ninja Turtles)
    d = ImageDraw.Draw(img)
    cx, cy = 256, 252
    grn = (74, 168, 68, 255)
    # Katana hilts behind shoulders
    for side in (-1, 1):
        d.line([(cx + side * 72, 340), (cx + side * 158, 178)], fill=(30, 58, 138, 255), width=18)
        d.line([(cx + side * 72, 340), (cx + side * 158, 178)], fill=INK, width=4)
    # Shell + brown leather chest straps
    d.ellipse((86, 356, 426, 540), fill=(202, 168, 92, 255), outline=INK, width=4)
    d.line([(134, 376), (366, 506)], fill=(120, 66, 30, 255), width=24)
    d.line([(378, 376), (146, 506)], fill=(120, 66, 30, 255), width=24)
    # Green turtle head
    head = smooth_closed([
        (cx, cy - 112), (cx + 96, cy - 76), (cx + 110, cy + 18),
        (cx + 88, cy + 94), (cx, cy + 106), (cx - 88, cy + 94),
        (cx - 110, cy + 18), (cx - 96, cy - 76),
    ], tension=0.22, steps=8)
    draw_poly_outline(d, head, fill=grn, outline=INK, width=4)
    # Fluttering blue bandana tails + royal-blue eye mask!
    d.polygon([(cx + 94, cy - 22), (cx + 196, cy - 52), (cx + 184, cy - 10), (cx + 98, cy + 8)], fill=(37, 99, 235, 255), outline=INK, width=4)
    d.polygon([(cx + 96, cy - 8), (cx + 186, cy + 12), (cx + 168, cy + 44), (cx + 92, cy + 12)], fill=(29, 78, 216, 255), outline=INK, width=4)
    d.rounded_rectangle((cx - 110, cy - 34, cx + 110, cy + 18), radius=14, fill=(37, 99, 235, 255), outline=INK, width=4)
    # Determined white ninja eyes!
    d.polygon([(cx - 68, cy - 18), (cx - 16, cy - 6), (cx - 22, cy + 10), (cx - 66, cy + 6)], fill=(252, 252, 254, 255), outline=INK, width=3)
    d.polygon([(cx + 68, cy - 18), (cx + 16, cy - 6), (cx + 22, cy + 10), (cx + 66, cy + 6)], fill=(252, 252, 254, 255), outline=INK, width=3)
    # Determined toothy grin
    d.polygon([(cx - 46, cy + 44), (cx + 46, cy + 44), (cx + 34, cy + 72), (cx - 34, cy + 72)], fill=(252, 252, 254, 255), outline=INK, width=4)


def draw_sponge(img, spec):
    # SüngerBob KareŞort!
    d = ImageDraw.Draw(img)
    cx, cy = 256, 234
    yel = (250, 224, 42, 255)
    # White shirt collar & bright red tie + brown pants strip
    d.rectangle((116, 366, 396, 444), fill=(252, 252, 254, 255), outline=INK, width=4)
    d.rectangle((116, 442, 396, 512), fill=(138, 86, 42, 255), outline=INK, width=4)
    d.polygon([(cx - 42, 368), (cx - 14, 394), (cx, 368)], fill=(240, 244, 248, 255), outline=INK, width=3)
    d.polygon([(cx + 42, 368), (cx + 14, 394), (cx, 368)], fill=(240, 244, 248, 255), outline=INK, width=3)
    d.polygon([(cx - 14, 372), (cx + 14, 372), (cx + 22, 434), (cx, 458), (cx - 22, 434)], fill=(220, 38, 38, 255), outline=INK, width=4)
    # Wavy-edged square yellow sponge body!
    d.rounded_rectangle((112, 92, 400, 374), radius=24, fill=yel, outline=INK, width=5)
    # Sponge pores
    for px, py, pr in [(142, 124, 14), (368, 134, 16), (138, 332, 15), (364, 326, 13), (356, 258, 10), (146, 246, 9)]:
        d.ellipse((px - pr, py - pr, px + pr, py + pr), fill=(196, 174, 24, 200))
    # Huge cheerful blue eyes with 3 eyelashes each!
    for side in (-1, 1):
        ex = cx + side * 42
        ey = cy - 16
        for ang in (-30, 0, 30):
            rad = math.radians(-90 + ang)
            d.line([(ex + math.cos(rad) * 34, ey + math.sin(rad) * 34),
                    (ex + math.cos(rad) * 52, ey + math.sin(rad) * 52)], fill=INK, width=5)
        d.ellipse((ex - 36, ey - 36, ex + 36, ey + 36), fill=(255, 255, 255, 255), outline=INK, width=4)
        d.ellipse((ex - 18, ey - 18, ex + 18, ey + 18), fill=(56, 189, 248, 255), outline=INK, width=3)
        d.ellipse((ex - 10, ey - 10, ex + 10, ey + 10), fill=INK)
        d.ellipse((ex - 6, ey - 12, ex + 2, ey - 4), fill=(255, 255, 255, 255))
    # Long yellow nose + rosy cheeks + iconic buck-tooth grin!
    d.ellipse((cx - 14, cy + 4, cx + 14, cy + 42), fill=yel, outline=INK, width=4)
    for side in (-1, 1):
        d.ellipse((cx + side * 78 - 18, cy + 20, cx + side * 78 + 18, cy + 50), fill=(248, 113, 113, 190), outline=(220, 38, 38, 255), width=2)
    draw_thick_curve(d, quad_bezier((cx - 72, cy + 44), (cx, cy + 96), (cx + 72, cy + 44)), INK, width=5)
    # Two iconic white buck teeth!
    d.rectangle((cx - 24, cy + 64, cx - 4, cy + 92), fill=(255, 255, 255, 255), outline=INK, width=4)
    d.rectangle((cx + 4, cy + 64, cx + 24, cy + 92), fill=(255, 255, 255, 255), outline=INK, width=4)


def draw_cartoon_animal(img, spec):
    d = ImageDraw.Draw(img)
    sp = spec["species"]
    cid = spec["id"]
    cx, cy = 256, 254

    if sp == "cat":
        is_garfield = cid == "av_098"
        fur = (249, 134, 24, 255) if is_garfield else (106, 126, 152, 255)
        muzzle = (248, 224, 172, 255) if is_garfield else (246, 248, 252, 255)
        # Neck/body
        d.ellipse((114, 356, 398, 544), fill=fur, outline=INK, width=4)
        # Pointed cat ears
        for side in (-1, 1):
            ear = [(cx + side * 44, cy - 72), (cx + side * 102, cy - 156), (cx + side * 108, cy - 38)]
            draw_poly_outline(d, ear, fill=fur, outline=INK, width=4)
            inner = [(cx + side * 58, cy - 72), (cx + side * 94, cy - 130), (cx + side * 96, cy - 54)]
            d.polygon(inner, fill=(244, 160, 178, 255))
        # Round cat head
        d.ellipse((cx - 112, cy - 98, cx + 112, cy + 96), fill=fur, outline=INK, width=4)
        # Garfield black tiger stripes
        if is_garfield:
            for sx in (-26, 0, 26):
                d.polygon([(cx + sx - 8, cy - 96), (cx + sx + 8, cy - 96), (cx + sx, cy - 58)], fill=INK)
        # Fluffy cheeks & muzzle
        d.ellipse((cx - 72, cy + 8, cx + 10, cy + 78), fill=muzzle, outline=INK, width=3)
        d.ellipse((cx - 10, cy + 8, cx + 72, cy + 78), fill=muzzle, outline=INK, width=3)
        # Eyes
        for side in (-1, 1):
            ex = cx + side * 34
            ey = cy - 22
            eye_col = (254, 240, 138, 255) if not is_garfield else (255, 255, 255, 255)
            d.ellipse((ex - 26, ey - 30, ex + 26, ey + 24), fill=eye_col, outline=INK, width=4)
            d.ellipse((ex - 10, ey - 8, ex + 10, ey + 14), fill=(22, 163, 74, 255) if not is_garfield else INK)
            d.ellipse((ex - 5, ey - 4, ex + 5, ey + 8), fill=INK)
            if is_garfield:
                # Heavy sarcastic half-lids!
                d.pieslice((ex - 27, ey - 31, ex + 27, ey + 25), 185, 355, fill=fur, outline=INK, width=4)
        # Nose & smirk & whiskers
        d.ellipse((cx - 14, cy + 6, cx + 14, cy + 26), fill=(244, 114, 146, 255) if is_garfield else (32, 34, 42, 255), outline=INK, width=3)
        draw_thick_curve(d, quad_bezier((cx - 34, cy + 44), (cx + 4, cy + 62), (cx + 40, cy + 36)), INK, width=4)
        for side in (-1, 1):
            for dy in (-6, 8):
                d.line([(cx + side * 56, cy + 32 + dy), (cx + side * 124, cy + 26 + dy * 1.4)], fill=INK, width=3)

    elif sp == "mouse":  # Jerry
        fur = (186, 114, 56, 255)
        tan = (242, 206, 158, 255)
        # Huge round pink-lined mouse ears!
        for side in (-1, 1):
            ex = cx + side * 106
            ey = cy - 92
            d.ellipse((ex - 64, ey - 64, ex + 64, ey + 64), fill=fur, outline=INK, width=4)
            d.ellipse((ex - 44, ey - 44, ex + 44, ey + 44), fill=(244, 160, 178, 255))
        d.ellipse((134, 360, 378, 540), fill=fur, outline=INK, width=4)
        d.ellipse((174, 380, 338, 520), fill=tan)
        d.ellipse((cx - 92, cy - 84, cx + 92, cy + 88), fill=fur, outline=INK, width=4)
        d.ellipse((cx - 64, cy + 4, cx + 64, cy + 82), fill=tan)
        for side in (-1, 1):
            ex = cx + side * 30
            d.ellipse((ex - 22, cy - 34, ex + 22, cy + 16), fill=(255, 255, 255, 255), outline=INK, width=4)
            d.ellipse((ex - 10, cy - 16, ex + 10, cy + 8), fill=INK)
            d.ellipse((ex - 6, cy - 12, ex, cy - 6), fill=(255, 255, 255, 255))
        d.ellipse((cx - 12, cy + 4, cx + 12, cy + 22), fill=INK)
        draw_thick_curve(d, quad_bezier((cx - 34, cy + 38), (cx, cy + 64), (cx + 34, cy + 38)), INK, width=4)
        # Cheese wedge!
        d.polygon([(362, 412), (446, 386), (446, 456), (362, 456)], fill=(250, 204, 21, 255), outline=INK, width=4)
        d.ellipse((396, 420, 416, 440), fill=(217, 138, 14, 255))

    elif sp == "rabbit":  # Bugs Bunny
        grey = (148, 158, 172, 255)
        # Tall pink-lined upright bunny ears!
        for side in (-1, 1):
            ear = smooth_closed([
                (cx + side * 26, cy - 72), (cx + side * 52, cy - 224),
                (cx + side * 78, cy - 208), (cx + side * 66, cy - 64),
            ], tension=0.22, steps=8)
            draw_poly_outline(d, ear, fill=grey, outline=INK, width=4)
            inner = smooth_closed([
                (cx + side * 36, cy - 82), (cx + side * 52, cy - 196),
                (cx + side * 64, cy - 186), (cx + side * 56, cy - 78),
            ], tension=0.22, steps=8)
            d.polygon(inner, fill=(244, 160, 178, 255))
        d.ellipse((128, 362, 384, 540), fill=grey, outline=INK, width=4)
        d.ellipse((cx - 88, cy - 88, cx + 88, cy + 88), fill=grey, outline=INK, width=4)
        # Fluffy white bunny cheeks
        d.ellipse((cx - 98, cy + 4, cx + 12, cy + 82), fill=(250, 252, 255, 255), outline=INK, width=3)
        d.ellipse((cx - 12, cy + 4, cx + 98, cy + 82), fill=(250, 252, 255, 255), outline=INK, width=3)
        for side in (-1, 1):
            ex = cx + side * 24
            d.ellipse((ex - 18, cy - 42, ex + 18, cy + 12), fill=(255, 255, 255, 255), outline=INK, width=4)
            d.ellipse((ex - 8, cy - 22, ex + 8, cy + 2), fill=INK)
            d.ellipse((ex - 4, cy - 18, ex + 2, cy - 12), fill=(255, 255, 255, 255))
        d.ellipse((cx - 12, cy + 4, cx + 12, cy + 20), fill=(244, 114, 146, 255), outline=INK, width=3)
        # Buck-tooth cheeky grin!
        d.rectangle((cx - 18, cy + 38, cx - 1, cy + 66), fill=(255, 255, 255, 255), outline=INK, width=3)
        d.rectangle((cx + 1, cy + 38, cx + 18, cy + 66), fill=(255, 255, 255, 255), outline=INK, width=3)
        # Orange carrot!
        d.polygon([(364, 424), (446, 364), (456, 384), (376, 444)], fill=(249, 115, 22, 255), outline=INK, width=4)
        d.line([(446, 368), (470, 342)], fill=(34, 197, 94, 255), width=8)

    elif sp == "dog":  # Scooby-Doo
        brn = (176, 112, 46, 255)
        # Body + iconic turquoise collar with gold 'SD' diamond tag!
        d.ellipse((116, 364, 396, 540), fill=brn, outline=INK, width=4)
        d.rounded_rectangle((164, 356, 348, 396), radius=14, fill=(45, 212, 191, 255), outline=INK, width=4)
        d.polygon([(cx, 388), (cx + 24, 418), (cx, 448), (cx - 24, 418)], fill=(250, 204, 21, 255), outline=INK, width=4)
        # Floppy Great Dane ears
        for side in (-1, 1):
            ear = smooth_closed([
                (cx + side * 66, cy - 78), (cx + side * 124, cy - 92),
                (cx + side * 136, cy + 44), (cx + side * 86, cy + 28),
            ], tension=0.22, steps=8)
            draw_poly_outline(d, ear, fill=shade(brn, 0.85), outline=INK, width=4)
        # Head + snout + black spots
        d.ellipse((cx - 88, cy - 96, cx + 88, cy + 84), fill=brn, outline=INK, width=4)
        d.ellipse((cx - 64, cy + 2, cx + 64, cy + 92), fill=shade(brn, 1.12), outline=INK, width=4)
        d.ellipse((cx - 72, cy - 48, cx - 44, cy - 24), fill=INK)
        for side in (-1, 1):
            ex = cx + side * 30
            d.ellipse((ex - 20, cy - 42, ex + 20, cy + 4), fill=(255, 255, 255, 255), outline=INK, width=4)
            d.ellipse((ex - 9, cy - 24, ex + 9, cy - 4), fill=INK)
        # Big shiny black dog nose + joyful grin
        d.ellipse((cx - 28, cy + 2, cx + 28, cy + 40), fill=(22, 22, 26, 255), outline=INK, width=3)
        d.ellipse((cx - 12, cy + 8, cx + 4, cy + 20), fill=(255, 255, 255, 175))
        draw_thick_curve(d, quad_bezier((cx - 44, cy + 52), (cx, cy + 84), (cx + 44, cy + 52)), INK, width=5)

    elif sp == "panther":  # Pembe Panter
        pink = (244, 146, 186, 255)
        light_p = (252, 204, 224, 255)
        d.polygon([(144, 512), (178, 360), (334, 360), (368, 512)], fill=pink, outline=INK, width=4)
        # Tiny pink panther ears
        for side in (-1, 1):
            d.ellipse((cx + side * 66 - 24, cy - 118, cx + side * 66 + 24, cy - 68), fill=pink, outline=INK, width=4)
            d.ellipse((cx + side * 66 - 12, cy - 106, cx + side * 66 + 12, cy - 82), fill=(219, 86, 138, 255))
        # Sleek elongated panther head
        head = smooth_closed([
            (cx, cy - 116), (cx + 76, cy - 78), (cx + 84, cy + 12),
            (cx + 62, cy + 88), (cx, cy + 104), (cx - 62, cy + 88),
            (cx - 84, cy + 12), (cx - 76, cy - 78),
        ], tension=0.22, steps=8)
        draw_poly_outline(d, head, fill=pink, outline=INK, width=4)
        d.ellipse((cx - 56, cy + 12, cx + 56, cy + 88), fill=light_p)
        # Half-lidded suave yellow panther eyes!
        for side in (-1, 1):
            ex = cx + side * 30
            d.ellipse((ex - 20, cy - 30, ex + 20, cy + 14), fill=(250, 204, 21, 255), outline=INK, width=4)
            d.ellipse((ex - 7, cy - 12, ex + 7, cy + 4), fill=INK)
            d.pieslice((ex - 21, cy - 31, ex + 21, cy + 15), 185, 355, fill=(219, 86, 138, 255), outline=INK, width=4)
        # Triangle dark-pink nose + suave wry smirk + whiskers
        d.polygon([(cx - 16, cy + 12), (cx + 16, cy + 12), (cx, cy + 32)], fill=(190, 42, 98, 255), outline=INK, width=3)
        draw_thick_curve(d, quad_bezier((cx - 32, cy + 54), (cx + 8, cy + 64), (cx + 42, cy + 40)), INK, width=4)
        for side in (-1, 1):
            d.line([(cx + side * 46, cy + 36), (cx + side * 116, cy + 28)], fill=INK, width=3)
            d.line([(cx + side * 46, cy + 48), (cx + side * 112, cy + 54)], fill=INK, width=3)


# ---------------------------------------------------------------------------
# Master Character Renderer
# ---------------------------------------------------------------------------

def render_avatar(spec):
    img = make_background(spec)
    sp = spec.get("species", "human")

    if sp == "masked_helmet":
        draw_masked_helmet(img, spec)
    elif sp == "yoda":
        draw_yoda(img, spec)
    elif sp == "smurf":
        draw_smurf(img, spec)
    elif sp == "pikachu":
        draw_pikachu(img, spec)
    elif sp == "turtle":
        draw_turtle(img, spec)
    elif sp == "sponge":
        draw_sponge(img, spec)
    elif sp in ("cat", "mouse", "rabbit", "dog", "panther"):
        draw_cartoon_animal(img, spec)
    else:
        # High-craft 2D editorial human portrait
        m = get_face_metrics(spec)
        draw_back_hair(img, spec, m)
        draw_neck_and_outfit(img, spec, m)
        draw_ears(img, spec, m)
        draw_head_base(img, spec, m)
        draw_eyes(img, spec, m)
        draw_eyebrows(img, spec, m)
        draw_nose(img, spec, m)
        draw_mouth(img, spec, m)
        draw_facial_hair(img, spec, m)
        draw_front_hair(img, spec, m)
        draw_eyewear(img, spec, m)
        draw_headwear(img, spec, m)
        draw_iconic_prop(img, spec, m)

    # Subtle vignette & polished inner rim border
    acc = hex_rgb(spec.get("accentColor", "#F59E0B"))
    ov = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    od.rectangle((4, 4, S - 5, S - 5), outline=(acc[0], acc[1], acc[2], 70), width=6)
    img.alpha_composite(ov)

    # Downsample 512x512 -> 256x256 LANCZOS RGB
    final = img.convert("RGB").resize((FINAL_S, FINAL_S), Image.Resampling.LANCZOS)
    return final


def make_contact_sheet(images_with_labels, out_path, cols=5, tile=200):
    rows = math.ceil(len(images_with_labels) / cols)
    pad = 14
    label_h = 28
    cw = cols * (tile + pad) + pad
    ch = rows * (tile + label_h + pad) + pad
    sheet = Image.new("RGB", (cw, ch), (15, 18, 28))
    d = ImageDraw.Draw(sheet)
    for idx, (im, label) in enumerate(images_with_labels):
        r, c = divmod(idx, cols)
        x = pad + c * (tile + pad)
        y = pad + r * (tile + label_h + pad)
        sheet.paste(im.resize((tile, tile), Image.Resampling.LANCZOS), (x, y))
        d.text((x + 4, y + tile + 6), label[:26], fill=(240, 244, 250))
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    sheet.save(out_path, quality=92)


def main():
    with open(SPECS_PATH, encoding="utf-8") as f:
        data = json.load(f)
    chars = data["characters"]
    flagged_ids = set(data.get("flaggedTurkishIds", []))
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    flagged_tiles = []
    sample_tiles = []
    sample_ids = {
        "av_003", "av_010", "av_012", "av_036", "av_042", "av_043", "av_044",
        "av_052", "av_067", "av_068", "av_069", "av_071", "av_077",
        "av_079", "av_080", "av_082", "av_084", "av_088", "av_094",
        "av_096", "av_098", "av_099",
    }

    for spec in chars:
        cid = spec["id"]
        im = render_avatar(spec)
        out_file = OUT_DIR / f"{cid}.jpg"
        im.save(out_file, format="JPEG", quality=92, optimize=True)
        if cid in flagged_ids:
            flagged_tiles.append((im, f"{cid} {spec['name']}"))
        if cid in sample_ids:
            sample_tiles.append((im, f"{cid} {spec['name']}"))

    scratch_dir = Path(r"C:\Users\ZBOOK\.gemini\antigravity\brain\1a3fd02d-0b25-4edc-9cb0-653167300ff5\scratch")
    make_contact_sheet(flagged_tiles, scratch_dir / "contact_flagged_14.jpg", cols=5, tile=200)
    make_contact_sheet(sample_tiles, scratch_dir / "contact_samples.jpg", cols=5, tile=200)
    print(f"Rendered {len(chars)} avatars to {OUT_DIR}")
    print(f"Saved contact sheets to {scratch_dir}")


if __name__ == "__main__":
    main()
