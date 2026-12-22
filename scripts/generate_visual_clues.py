"""
Generate 28 crisp, high-recognition, dark-cinema local JPEG visual clue images
(640x360, 16:9, zero text spoilers, zero external URLs) in assets/images/clues/
driven by scripts/swarm_critic_specs.json.

Rendered at 2x supersampling (1280x720) with volumetric glows, rim lighting,
vignette, and subtle film grain, then LANCZOS-downsampled to 640x360.
"""

import json
import math
import os
import random
from PIL import Image, ImageDraw, ImageFilter, ImageChops, ImageEnhance

W, H = 1280, 720  # 2x supersampled canvas -> downsampled to 640x360
OUT_W, OUT_H = 640, 360

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SPECS_PATH = os.path.join(BASE_DIR, "scripts", "swarm_critic_specs.json")
OUT_DIR = os.path.join(BASE_DIR, "assets", "images", "clues")


# =============================================================================
# SHARED CINEMATIC UTILITIES
# =============================================================================

def new_canvas(top_rgb, bot_rgb):
    """Vertical linear gradient RGB canvas."""
    img = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    draw = ImageDraw.Draw(img)
    for y in range(H):
        t = y / (H - 1)
        r = int(top_rgb[0] + (bot_rgb[0] - top_rgb[0]) * t)
        g = int(top_rgb[1] + (bot_rgb[1] - top_rgb[1]) * t)
        b = int(top_rgb[2] + (bot_rgb[2] - top_rgb[2]) * t)
        draw.line([(0, y), (W, y)], fill=(r, g, b, 255))
    return img


def add_glow(base, cx, cy, rx, ry, color_rgb, alpha=140, blur=80):
    """Additive/alpha soft elliptical volumetric glow."""
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(*color_rgb, alpha))
    layer = layer.filter(ImageFilter.GaussianBlur(blur))
    return Image.alpha_composite(base, layer)


def add_polygon_glow(base, pts, color_rgb, alpha=120, blur=45):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.polygon(pts, fill=(*color_rgb, alpha))
    layer = layer.filter(ImageFilter.GaussianBlur(blur))
    return Image.alpha_composite(base, layer)


def add_shadow_ellipse(base, cx, cy, rx, ry, alpha=170, blur=24):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(0, 0, 0, alpha))
    layer = layer.filter(ImageFilter.GaussianBlur(blur))
    return Image.alpha_composite(base, layer)


def draw_wood_surface(img, y_start, base_col=(48, 30, 20), dark_col=(24, 14, 10), seed=1):
    rng = random.Random(seed)
    d = ImageDraw.Draw(img)
    for y in range(y_start, H):
        t = (y - y_start) / max(1, (H - y_start))
        r = int(base_col[0] * (1 - t * 0.45) + dark_col[0] * t * 0.45)
        g = int(base_col[1] * (1 - t * 0.45) + dark_col[1] * t * 0.45)
        b = int(base_col[2] * (1 - t * 0.45) + dark_col[2] * t * 0.45)
        d.line([(0, y), (W, y)], fill=(r, g, b, 255))
    # Subtle wood grain streaks
    grain = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grain)
    for _ in range(90):
        gy = rng.randint(y_start, H - 1)
        x0 = rng.randint(-100, W - 200)
        x1 = x0 + rng.randint(250, 900)
        c = (15, 8, 4, rng.randint(25, 65)) if rng.random() > 0.35 else (110, 75, 48, rng.randint(15, 35))
        gd.line([(x0, gy), (x1, gy + rng.randint(-4, 4))], fill=c, width=rng.randint(1, 3))
    grain = grain.filter(ImageFilter.GaussianBlur(1.5))
    return Image.alpha_composite(img, grain)


def add_dust_motes(img, count=65, color=(255, 235, 195), seed=42, y_max=H):
    rng = random.Random(seed)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for _ in range(count):
        x = rng.randint(40, W - 40)
        y = rng.randint(30, y_max - 30)
        r = rng.randint(2, 6)
        a = rng.randint(40, 150)
        d.ellipse([x - r, y - r, x + r, y + r], fill=(*color, a))
    layer = layer.filter(ImageFilter.GaussianBlur(2))
    return Image.alpha_composite(img, layer)


def finalize_cinema(img, vignette_strength=165, grain_amount=7, seed=100):
    """Apply dark-cinema vignette, subtle film grain, and downsample to 640x360 RGB."""
    # Vignette
    vig = Image.new("RGBA", (W, H), (0, 0, 0, vignette_strength))
    vd = ImageDraw.Draw(vig)
    vd.ellipse([W * 0.06, H * 0.04, W * 0.94, H * 0.96], fill=(0, 0, 0, 0))
    vig = vig.filter(ImageFilter.GaussianBlur(110))
    img = Image.alpha_composite(img, vig)

    # Subtle cinematic letterbox edge sheen
    rgb = img.convert("RGB")
    rgb = rgb.resize((OUT_W, OUT_H), Image.Resampling.LANCZOS)

    # Very light film grain on final 640x360
    if grain_amount > 0:
        rng = random.Random(seed)
        px = rgb.load()
        for y in range(0, OUT_H, 2):
            for x in range(0, OUT_W, 2):
                n = rng.randint(-grain_amount, grain_amount)
                r, g, b = px[x, y]
                px[x, y] = (
                    max(0, min(255, r + n)),
                    max(0, min(255, g + n)),
                    max(0, min(255, b + n)),
                )
    return rgb


def rot_pt(x, y, cx, cy, angle_deg):
    rad = math.radians(angle_deg)
    ca, sa = math.cos(rad), math.sin(rad)
    dx, dy = x - cx, y - cy
    return (cx + dx * ca - dy * sa, cy + dx * sa + dy * ca)


# =============================================================================
# 28 ICONIC VISUAL CLUE RENDERERS
# =============================================================================

def render_behzat_tea():
    """01: Turkish tulip tea glass on Ankara homicide desk beside case folder."""
    img = new_canvas((10, 18, 26), (18, 28, 36))
    img = add_glow(img, 640, 120, 520, 260, (120, 190, 210), alpha=65, blur=95)
    img = draw_wood_surface(img, 455, base_col=(46, 39, 34), dark_col=(18, 16, 15), seed=11)

    # Worn manila case folder on left-back of desk
    d = ImageDraw.Draw(img)
    folder = [(120, 540), (490, 485), (555, 610), (165, 685)]
    d.polygon(folder, fill=(148, 126, 86, 255), outline=(90, 74, 48, 255))
    # Paper edges sticking out (no text!)
    d.polygon([(145, 550), (480, 498), (535, 600), (185, 665)], fill=(212, 206, 192, 255))
    d.polygon([(130, 555), (475, 504), (530, 610), (170, 675)], fill=(138, 114, 74, 255))

    # Cigarette ashtray silhouette on far right background
    d.ellipse([900, 495, 1080, 545], fill=(35, 42, 46, 255), outline=(75, 92, 100, 255), width=3)
    d.ellipse([922, 505, 1058, 535], fill=(18, 22, 25, 255))

    # Saucer under tea glass
    img = add_shadow_ellipse(img, 650, 595, 185, 46, alpha=190, blur=24)
    d = ImageDraw.Draw(img)
    d.ellipse([480, 542, 820, 618], fill=(180, 195, 205, 255), outline=(230, 240, 248, 255), width=3)
    d.ellipse([515, 554, 785, 606], fill=(125, 140, 152, 255))
    d.ellipse([560, 566, 740, 598], fill=(95, 108, 118, 255))

    # Warm crimson glow behind tea
    img = add_glow(img, 650, 430, 150, 160, (195, 42, 24), alpha=85, blur=55)

    # Turkish tulip glass (ince belli) polygon profile
    # Center x = 650, bottom y = 582, top y = 240
    left_curve = [
        (560, 245), (566, 290), (585, 345), (595, 395),
        (578, 455), (568, 515), (580, 562), (602, 582)
    ]
    right_curve = [(1300 - x, y) for (x, y) in reversed(left_curve)]
    glass_poly = left_curve + right_curve

    # Tea liquid inside (from y=315 down to 575)
    tea_left = [
        (574, 315), (585, 345), (595, 395), (578, 455),
        (568, 515), (580, 562), (602, 576)
    ]
    tea_right = [(1300 - x, y) for (x, y) in reversed(tea_left)]

    glass_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glass_layer)
    # Outer glass fill (translucent cool glass)
    gd.polygon(glass_poly, fill=(175, 210, 225, 55))
    # Deep crimson-amber tea body
    gd.polygon(tea_left + tea_right, fill=(138, 24, 14, 235))
    # Inner bright ruby core of tea
    inner_tea = [(x + 14 if x < 650 else x - 14, y) for (x, y) in (tea_left[1:-1] + tea_right[1:-1])]
    gd.polygon(inner_tea, fill=(185, 44, 18, 175))
    # Tea meniscus ellipse
    gd.ellipse([574, 303, 726, 327], fill=(175, 48, 22, 240), outline=(235, 110, 60, 200), width=2)

    # Small metal teaspoon resting inside the glass, angled up-right
    gd.line([(632, 560), (748, 182)], fill=(195, 208, 218, 235), width=10)
    gd.line([(634, 560), (750, 182)], fill=(245, 250, 255, 220), width=3)
    gd.ellipse([734, 162, 766, 198], fill=(215, 225, 235, 245))

    # Crisp glass rim & specular highlights
    gd.ellipse([560, 234, 740, 256], outline=(230, 245, 255, 220), width=4)
    gd.line(left_curve, fill=(215, 238, 250, 190), width=4)
    gd.line(right_curve, fill=(215, 238, 250, 160), width=4)
    # Specular vertical glass streak
    gd.line([(592, 268), (610, 392), (594, 535)], fill=(255, 255, 255, 145), width=7)
    gd.line([(708, 275), (694, 395), (706, 520)], fill=(220, 240, 255, 95), width=4)
    # Thick glass base
    gd.polygon([(588, 562), (712, 562), (698, 584), (602, 584)], fill=(200, 225, 238, 165))

    img = Image.alpha_composite(img, glass_layer)

    # Wispy rising steam
    steam = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(steam)
    for sx, off in [(625, 0), (655, -25), (680, 15)]:
        pts = [(sx + math.sin(i * 0.5 + off) * 18, 225 - i * 24) for i in range(8)]
        sd.line(pts, fill=(220, 235, 245, 95), width=12)
    steam = steam.filter(ImageFilter.GaussianBlur(14))
    img = Image.alpha_composite(img, steam)

    return finalize_cinema(img, vignette_strength=175, seed=1)


def render_sahsiyet_cat_mask():
    """02: Stylized minimalist black-and-white cat mask next to antique brass key on dark mahogany."""
    img = new_canvas((8, 8, 12), (18, 14, 16))
    img = add_glow(img, 580, 290, 460, 280, (215, 225, 245), alpha=55, blur=95)
    img = draw_wood_surface(img, 460, base_col=(52, 24, 18), dark_col=(18, 8, 6), seed=22)

    img = add_shadow_ellipse(img, 540, 565, 245, 65, alpha=210, blur=28)
    img = add_shadow_ellipse(img, 930, 585, 145, 32, alpha=185, blur=18)

    # Cat mask (Agâh Beyoğlu style: stark monochrome white mask with sharp pointed ears,
    # dark expressive almond eye cutouts, black nose & minimalist whiskers)
    cx, cy = 545, 365
    mask = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    md = ImageDraw.Draw(mask)

    # Subtle side rim glow
    # Ears + face contour
    face_poly = [
        (cx - 195, cy - 30),
        (cx - 185, cy - 205),  # left ear tip
        (cx - 75, cy - 118),
        (cx, cy - 128),
        (cx + 75, cy - 118),
        (cx + 185, cy - 205),  # right ear tip
        (cx + 195, cy - 30),
        (cx + 182, cy + 85),
        (cx + 120, cy + 165),
        (cx, cy + 198),
        (cx - 120, cy + 165),
        (cx - 182, cy + 85),
    ]
    # Matte ivory-white mask base
    md.polygon(face_poly, fill=(232, 230, 224, 255), outline=(45, 45, 50, 255))
    # Dark dramatic chiaroscuro shading on right half of mask
    right_shade = [
        (cx + 15, cy - 126), (cx + 75, cy - 118), (cx + 185, cy - 205),
        (cx + 195, cy - 30), (cx + 182, cy + 85), (cx + 120, cy + 165),
        (cx, cy + 198), (cx + 10, cy + 40)
    ]
    shade_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shade_layer).polygon(right_shade, fill=(28, 30, 38, 125))
    shade_layer = shade_layer.filter(ImageFilter.GaussianBlur(18))
    mask = Image.alpha_composite(mask, shade_layer)

    md = ImageDraw.Draw(mask)
    # Inner black ear triangles
    md.polygon([(cx - 160, cy - 60), (cx - 165, cy - 165), (cx - 95, cy - 102)], fill=(22, 22, 26, 255))
    md.polygon([(cx + 160, cy - 60), (cx + 165, cy - 165), (cx + 95, cy - 102)], fill=(18, 18, 22, 255))

    # Dramatic slanted almond eye cutouts (pitch black)
    left_eye = [(cx - 135, cy - 18), (cx - 82, cy - 42), (cx - 38, cy - 2), (cx - 92, cy + 18)]
    right_eye = [(cx + 135, cy - 18), (cx + 82, cy - 42), (cx + 38, cy - 2), (cx + 92, cy + 18)]
    md.polygon(left_eye, fill=(8, 8, 12, 255), outline=(0, 0, 0, 255))
    md.polygon(right_eye, fill=(8, 8, 12, 255), outline=(0, 0, 0, 255))

    # Black cat nose triangle & mouth curve
    md.polygon([(cx - 28, cy + 52), (cx + 28, cy + 52), (cx, cy + 84)], fill=(15, 15, 18, 255))
    md.line([(cx, cy + 84), (cx, cy + 114)], fill=(18, 18, 22, 255), width=6)
    md.arc([cx - 56, cy + 82, cx, cy + 132], 15, 165, fill=(18, 18, 22, 255), width=6)
    md.arc([cx, cy + 82, cx + 56, cy + 132], 15, 165, fill=(18, 18, 22, 255), width=6)

    # Crisp black whiskers
    for dy, tilt in [(-18, -14), (4, 0), (26, 14)]:
        md.line([(cx - 55, cy + 72 + dy), (cx - 175, cy + 62 + dy + tilt)], fill=(20, 20, 24, 235), width=5)
        md.line([(cx + 55, cy + 72 + dy), (cx + 175, cy + 62 + dy + tilt)], fill=(20, 20, 24, 235), width=5)

    # Rim highlight on left edge
    md.line([(cx - 193, cy - 30), (cx - 185, cy - 205)], fill=(255, 255, 255, 230), width=5)
    img = Image.alpha_composite(img, mask)

    # Antique brass key resting on mahogany table to the right
    kd = ImageDraw.Draw(img)
    # Key bow (ornate ring)
    kd.ellipse([805, 512, 895, 592], outline=(205, 162, 74, 255), width=14)
    kd.ellipse([824, 528, 876, 576], outline=(245, 212, 128, 255), width=4)
    # Key shaft
    kd.line([(892, 555), (1075, 572)], fill=(195, 152, 68, 255), width=14)
    kd.line([(892, 551), (1075, 568)], fill=(248, 220, 145, 255), width=4)
    # Key teeth
    kd.rectangle([1015, 572, 1032, 610], fill=(185, 142, 62, 255))
    kd.rectangle([1044, 574, 1064, 606], fill=(195, 152, 68, 255))

    return finalize_cinema(img, vignette_strength=185, seed=2)


def render_gibi_kuki_collar():
    """03: Small red leather pet dog collar with blank shiny round brass tag on woven rug beside mug."""
    img = new_canvas((14, 12, 18), (28, 22, 20))
    img = add_glow(img, 620, 310, 480, 280, (255, 185, 110), alpha=75, blur=95)

    # Woven living room rug floor
    d = ImageDraw.Draw(img)
    d.rectangle([0, 355, W, H], fill=(42, 34, 30, 255))
    # Subtle woven pattern bands
    for y in range(365, H, 22):
        col = (58, 42, 34, 255) if (y // 22) % 2 == 0 else (36, 28, 26, 255)
        d.line([(0, y), (W, y)], fill=col, width=8)
    for x in range(0, W, 64):
        d.polygon([(x, 420), (x + 32, 395), (x + 64, 420), (x + 32, 445)], outline=(82, 54, 42, 120), width=3)

    # Ceramic mug in soft background right
    img = add_shadow_ellipse(img, 960, 470, 95, 28, alpha=165, blur=18)
    d = ImageDraw.Draw(img)
    d.arc([995, 315, 1075, 415], -80, 95, fill=(175, 168, 155, 255), width=16)
    d.rounded_rectangle([885, 285, 1025, 465], radius=18, fill=(195, 188, 174, 255), outline=(120, 112, 102, 255), width=3)
    d.ellipse([885, 272, 1025, 306], fill=(55, 32, 20, 255), outline=(218, 212, 200, 255), width=4)

    # Small red leather pet dog collar (center-left hero prop)
    img = add_shadow_ellipse(img, 540, 520, 245, 78, alpha=210, blur=26)
    d = ImageDraw.Draw(img)
    # Back inner strap (darker crimson)
    d.arc([325, 350, 755, 530], 185, 355, fill=(115, 18, 22, 255), width=42)
    # Front leather strap (rich red)
    d.arc([325, 365, 755, 545], 0, 180, fill=(196, 32, 36, 255), width=46)
    d.arc([335, 375, 745, 535], 12, 168, fill=(232, 68, 62, 255), width=6)  # stitching/highlight

    # Metal buckle on left side
    d.rounded_rectangle([322, 430, 386, 494], radius=10, outline=(215, 198, 145, 255), width=10)
    d.line([(340, 462), (382, 462)], fill=(235, 218, 165, 255), width=7)
    # Belt holes on right
    for hx in [675, 705, 730]:
        d.ellipse([hx - 5, 462, hx + 5, 472], fill=(40, 8, 10, 255))

    # Shiny BLANK round brass pet tag hanging from front D-ring (zero text!)
    d.ellipse([524, 524, 558, 560], outline=(215, 182, 95, 255), width=6)
    img = add_glow(img, 541, 608, 68, 68, (255, 215, 110), alpha=70, blur=25)
    d = ImageDraw.Draw(img)
    d.ellipse([488, 552, 594, 658], fill=(218, 174, 68, 255), outline=(252, 232, 158, 255), width=5)
    d.ellipse([500, 564, 582, 646], outline=(168, 128, 42, 255), width=3)
    # Specular crescent on blank brass tag
    d.arc([506, 570, 574, 638], 200, 295, fill=(255, 248, 215, 230), width=7)

    return finalize_cinema(img, vignette_strength=175, seed=3)


def render_prens_crown():
    """04: Ornate slightly tilted golden royal crown with crimson velvet & gems on dark stone."""
    img = new_canvas((12, 8, 14), (26, 14, 16))
    img = add_glow(img, 640, 310, 440, 290, (255, 168, 55), alpha=95, blur=95)
    img = add_glow(img, 240, 250, 180, 180, (255, 130, 35), alpha=65, blur=70)

    # Dark carved stone throne armrest surface
    d = ImageDraw.Draw(img)
    d.polygon([(0, 485), (W, 475), (W, H), (0, H)], fill=(36, 34, 38, 255))
    d.line([(0, 485), (W, 475)], fill=(88, 76, 68, 255), width=5)
    d.line([(0, 525), (W, 515)], fill=(22, 20, 24, 255), width=4)

    img = add_shadow_ellipse(img, 640, 545, 290, 58, alpha=215, blur=28)

    # Build crown on separate layer and tilt slightly (-6 deg) for comedic royal character
    crown = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    cd = ImageDraw.Draw(crown)
    cx, cy = 640, 380

    # Crimson velvet inner dome
    cd.pieslice([cx - 210, cy - 175, cx + 210, cy + 165], 180, 360, fill=(138, 16, 28, 255))
    cd.pieslice([cx - 175, cy - 165, cx + 175, cy + 150], 185, 355, fill=(168, 24, 38, 255))

    # Golden crown body with 5 ornate points
    pts = [
        (cx - 220, cy + 115),
        (cx - 255, cy - 95),   # far left spire
        (cx - 165, cy + 5),
        (cx - 125, cy - 145),  # mid-left spire
        (cx - 52, cy - 12),
        (cx, cy - 190),        # center tallest spire
        (cx + 52, cy - 12),
        (cx + 125, cy - 145),  # mid-right spire
        (cx + 165, cy + 5),
        (cx + 255, cy - 95),   # far right spire
        (cx + 220, cy + 115),
    ]
    cd.polygon(pts, fill=(218, 168, 46, 255), outline=(255, 232, 138, 255))
    # Lower ornate band
    cd.rounded_rectangle([cx - 224, cy + 58, cx + 224, cy + 132], radius=22,
                         fill=(196, 144, 34, 255), outline=(255, 224, 120, 255), width=5)
    # Cross / finial orbs at spire tips
    for sx, sy, sr in [
        (cx - 255, cy - 102, 16), (cx - 125, cy - 154, 20),
        (cx, cy - 202, 24), (cx + 125, cy - 154, 20), (cx + 255, cy - 102, 16)
    ]:
        cd.ellipse([sx - sr, sy - sr, sx + sr, sy + sr], fill=(248, 208, 86, 255), outline=(255, 244, 185, 255), width=3)

    # Glowing gemstones along the band (rubies, sapphires, emeralds)
    gems = [
        (cx - 155, cy + 95, (30, 145, 95)),
        (cx - 80, cy + 95, (38, 95, 210)),
        (cx, cy + 95, (215, 26, 44)),
        (cx + 80, cy + 95, (38, 95, 210)),
        (cx + 155, cy + 95, (30, 145, 95)),
    ]
    for gx, gy, gcol in gems:
        cd.ellipse([gx - 22, gy - 22, gx + 22, gy + 22], fill=(120, 82, 18, 255))
        cd.ellipse([gx - 16, gy - 16, gx + 16, gy + 16], fill=(*gcol, 255), outline=(255, 245, 210, 230), width=2)
        cd.ellipse([gx - 8, gy - 10, gx - 2, gy - 4], fill=(255, 255, 255, 210))

    crown = crown.rotate(-5.5, resample=Image.Resampling.BICUBIC, center=(cx, cy + 40))
    img = Image.alpha_composite(img, crown)
    img = add_dust_motes(img, count=45, color=(255, 205, 115), seed=4)
    return finalize_cinema(img, vignette_strength=180, seed=4)


def render_leyla_ship():
    """05: Wooden Bosphorus pier with red-and-white life buoy looking toward glowing distant ship."""
    img = new_canvas((10, 16, 38), (28, 42, 76))
    # Warm horizon twilight glow
    img = add_glow(img, 760, 350, 560, 155, (235, 145, 85), alpha=85, blur=85)
    img = add_glow(img, 810, 330, 200, 95, (255, 210, 120), alpha=110, blur=55)

    d = ImageDraw.Draw(img)
    # Distant Anatolian shore silhouette
    d.polygon([(0, 360), (220, 335), (480, 348), (740, 342), (1050, 326), (W, 340), (W, 375), (0, 375)],
              fill=(16, 22, 42, 255))

    # Indigo misty Bosphorus water
    for y in range(370, H):
        t = (y - 370) / (H - 370)
        r = int(18 + 8 * (1 - t))
        g = int(30 + 18 * (1 - t))
        b = int(58 + 26 * (1 - t))
        d.line([(0, y), (W, y)], fill=(r, g, b, 255))

    # Distant glowing ship silhouette on the right-center horizon ("O gemi bir gün gelecek!")
    sx, sy = 800, 355
    # Hull
    d.polygon([(sx - 125, sy + 15), (sx + 135, sy + 15), (sx + 115, sy - 14), (sx - 110, sy - 14)],
              fill=(18, 22, 34, 255))
    # Superstructure & funnel
    d.rectangle([sx - 68, sy - 44, sx + 55, sy - 14], fill=(22, 26, 40, 255))
    d.rectangle([sx - 35, sy - 68, sx + 22, sy - 44], fill=(24, 28, 42, 255))
    d.polygon([(sx - 12, sy - 96), (sx + 14, sy - 96), (sx + 18, sy - 68), (sx - 16, sy - 68)], fill=(30, 26, 36, 255))
    # Warm glowing ship cabin lights
    for lx in range(sx - 56, sx + 48, 16):
        d.rectangle([lx, sy - 34, lx + 8, sy - 24], fill=(255, 220, 125, 255))
    for lx in range(sx - 24, sx + 18, 14):
        d.rectangle([lx, sy - 58, lx + 7, sy - 50], fill=(255, 232, 155, 255))

    # Shimmering warm reflection of the ship on water
    refl = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    rd = ImageDraw.Draw(refl)
    rng = random.Random(5)
    for i in range(28):
        ry = 382 + i * 9
        w = max(12, 115 - i * 3) + rng.randint(-15, 15)
        rd.line([(sx - w, ry), (sx + w, ry)], fill=(255, 198, 110, max(20, 130 - i * 4)), width=4)
    refl = refl.filter(ImageFilter.GaussianBlur(4))
    img = Image.alpha_composite(img, refl)

    # Foreground wooden Kireçburnu pier on bottom-left
    d = ImageDraw.Draw(img)
    pier = [(0, 485), (495, 520), (540, H), (0, H)]
    d.polygon(pier, fill=(44, 32, 26, 255))
    for py in range(510, H, 34):
        d.line([(0, py), (520, py + 24)], fill=(24, 16, 12, 255), width=4)

    # Weathered wooden mooring post on pier edge
    d.rectangle([330, 240, 396, 610], fill=(56, 38, 28, 255), outline=(28, 18, 14, 255), width=3)
    d.ellipse([330, 228, 396, 252], fill=(74, 52, 38, 255))

    # Iconic red-and-white life buoy hanging on the post
    bx, by, br = 364, 415, 92
    d.ellipse([bx - br, by - br, bx + br, by + br], outline=(232, 234, 238, 255), width=36)
    # 4 crimson red life buoy bands
    for ang in [0, 90, 180, 270]:
        d.arc([bx - br, by - br, bx + br, by + br], ang - 18, ang + 18, fill=(208, 36, 42, 255), width=36)
    # Rope around buoy
    d.ellipse([bx - br - 8, by - br - 8, bx + br + 8, by + br + 8], outline=(188, 162, 118, 220), width=4)

    return finalize_cinema(img, vignette_strength=165, seed=5)


def render_avrupa_pajamas():
    """06: Dark-navy-and-white vertical striped pajamas folded on wooden stool beside leather slippers."""
    img = new_canvas((20, 15, 14), (36, 24, 18))
    img = add_glow(img, 610, 280, 460, 280, (255, 198, 130), alpha=80, blur=95)
    img = draw_wood_surface(img, 515, base_col=(58, 38, 24), dark_col=(24, 14, 10), seed=6)

    # Vintage apartment wall wainscoting behind
    d = ImageDraw.Draw(img)
    d.line([(0, 390), (W, 390)], fill=(72, 52, 38, 255), width=8)

    # Vintage wooden hallway stool
    img = add_shadow_ellipse(img, 560, 620, 240, 48, alpha=200, blur=24)
    d = ImageDraw.Draw(img)
    # Stool legs
    d.polygon([(385, 455), (418, 455), (392, 625), (360, 625)], fill=(64, 38, 22, 255))
    d.polygon([(702, 455), (735, 455), (760, 625), (728, 625)], fill=(52, 30, 18, 255))
    d.rectangle([388, 540, 730, 558], fill=(48, 28, 16, 255))
    # Stool seat
    d.rounded_rectangle([342, 428, 778, 468], radius=12, fill=(92, 56, 32, 255), outline=(128, 82, 48, 255), width=3)

    # Folded Gaffur striped cotton pajamas (dark navy & crisp white vertical stripes)
    paj = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    pd = ImageDraw.Draw(paj)
    # Bottom folded trousers stack
    box1 = (385, 345, 735, 434)
    pd.rounded_rectangle(box1, radius=24, fill=(228, 232, 238, 255))
    # Top folded pajama shirt
    box2 = (402, 248, 718, 362)
    pd.rounded_rectangle(box2, radius=26, fill=(238, 242, 246, 255))

    # Draw crisp vertical navy stripes clipped to pajama silhouette
    mask = Image.new("L", (W, H), 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle(box1, radius=24, fill=255)
    md.rounded_rectangle(box2, radius=26, fill=255)

    stripes = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(stripes)
    for x in range(380, 745, 28):
        sd.rectangle([x, 240, x + 14, 440], fill=(20, 38, 78, 255))
    # Collar V-notch and buttons on top pajama shirt
    sd.polygon([(522, 248), (560, 298), (598, 248)], fill=(14, 26, 54, 255))
    for by in [308, 336]:
        sd.ellipse([554, by - 5, 566, by + 5], fill=(245, 242, 230, 255), outline=(140, 140, 150, 255), width=2)
    # Fold shadow between top and bottom
    sd.rectangle([380, 352, 740, 368], fill=(10, 14, 24, 110))

    paj.paste(stripes, (0, 0), mask)
    # Subtle side shading on pajamas
    img = Image.alpha_composite(img, paj)

    # Classic brown leather slippers on floor to the right
    img = add_shadow_ellipse(img, 935, 628, 130, 32, alpha=190, blur=18)
    d = ImageDraw.Draw(img)
    # Left slipper
    d.ellipse([825, 575, 955, 632], fill=(92, 48, 24, 255), outline=(42, 20, 10, 255), width=3)
    d.pieslice([825, 570, 920, 628], 130, 280, fill=(128, 68, 34, 255))
    # Right slipper
    d.ellipse([915, 595, 1048, 650], fill=(82, 42, 20, 255), outline=(38, 18, 8, 255), width=3)
    d.pieslice([915, 590, 1012, 646], 130, 280, fill=(116, 60, 30, 255))

    return finalize_cinema(img, vignette_strength=175, seed=6)


def render_ezel_ring():
    """07: Heavy vintage silver signet ring with black onyx on green casino poker felt beside chips & card."""
    img = new_canvas((8, 22, 16), (12, 46, 30))
    # Green casino poker felt table
    d = ImageDraw.Draw(img)
    d.rectangle([0, 220, W, H], fill=(16, 62, 40, 255))
    img = add_glow(img, 620, 410, 420, 240, (255, 210, 125), alpha=85, blur=90)

    # Poker chip stacks in background-left
    img = add_shadow_ellipse(img, 300, 470, 110, 42, alpha=170, blur=20)
    d = ImageDraw.Draw(img)
    for stack_x, stack_y, count, col in [
        (255, 445, 6, (175, 28, 34)),
        (365, 468, 4, (28, 42, 85)),
    ]:
        for i in range(count):
            cy = stack_y - i * 16
            d.ellipse([stack_x - 58, cy - 20, stack_x + 58, cy + 20], fill=(*col, 255), outline=(235, 232, 220, 255), width=3)
            d.ellipse([stack_x - 38, cy - 12, stack_x + 38, cy + 12], outline=(245, 220, 145, 180), width=2)

    # Face-down playing card angled on the right (classic red ornate back, zero text)
    card = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    cd = ImageDraw.Draw(card)
    cd.rounded_rectangle([830, 355, 1015, 605], radius=16, fill=(238, 234, 224, 255), outline=(40, 40, 40, 255), width=3)
    cd.rounded_rectangle([846, 371, 999, 589], radius=10, fill=(142, 22, 30, 255), outline=(218, 178, 92, 255), width=4)
    # Diamond lattice on card back
    for cx_d in range(868, 990, 24):
        for cy_d in range(394, 575, 28):
            cd.polygon([(cx_d, cy_d - 9), (cx_d + 8, cy_d), (cx_d, cy_d + 9), (cx_d - 8, cy_d)],
                       outline=(225, 188, 110, 170), width=2)
    card = card.rotate(-16, resample=Image.Resampling.BICUBIC, center=(920, 480))
    img = add_shadow_ellipse(img, 920, 520, 125, 70, alpha=170, blur=24)
    img = Image.alpha_composite(img, card)

    # Hero: Heavy vintage silver signet ring with polished black onyx stone
    img = add_shadow_ellipse(img, 605, 535, 160, 46, alpha=215, blur=24)
    d = ImageDraw.Draw(img)
    rx, ry = 605, 420
    # Thick metallic silver ring band
    d.ellipse([rx - 128, ry - 104, rx + 128, ry + 116], outline=(150, 158, 168, 255), width=36)
    d.ellipse([rx - 122, ry - 98, rx + 122, ry + 110], outline=(228, 234, 242, 255), width=10)
    # Engraved shoulder bezel
    d.rounded_rectangle([rx - 94, ry - 118, rx + 94, ry - 4], radius=32,
                        fill=(182, 190, 200, 255), outline=(245, 248, 252, 255), width=5)
    # Polished black onyx stone inset
    d.rounded_rectangle([rx - 74, ry - 102, rx + 74, ry - 20], radius=22,
                        fill=(10, 12, 16, 255), outline=(92, 98, 108, 255), width=4)
    # Crisp diagonal specular glint on black onyx
    d.polygon([(rx - 52, ry - 94), (rx - 12, ry - 94), (rx - 44, ry - 32), (rx - 62, ry - 32)],
              fill=(255, 255, 255, 110))
    d.line([(rx + 28, ry - 86), (rx + 56, ry - 86)], fill=(255, 245, 210, 200), width=4)

    return finalize_cinema(img, vignette_strength=175, seed=7)


def render_selvi_red_scarf():
    """08: Crimson red headscarf with white floral lace tied to chrome side mirror of red truck at dusk."""
    img = new_canvas((28, 22, 38), (95, 58, 48))
    img = add_glow(img, 360, 390, 520, 220, (245, 148, 72), alpha=95, blur=95)

    d = ImageDraw.Draw(img)
    # Distant misty Anatolian hills at dusk
    d.polygon([(0, 460), (260, 395), (560, 435), (840, 385), (W, 445), (W, H), (0, H)], fill=(28, 24, 34, 255))
    # Road disappearing into dusk on left
    d.polygon([(0, 620), (420, 495), (470, 495), (260, H), (0, H)], fill=(34, 34, 40, 255))

    # Vintage red cargo truck cab on right side of frame
    d.polygon([(835, 120), (W, 95), (W, H), (810, H), (825, 420)], fill=(156, 24, 24, 255))
    d.polygon([(835, 120), (885, 115), (868, H), (810, H)], fill=(122, 16, 18, 255))
    # Truck cab window
    d.polygon([(895, 165), (W, 148), (W, 395), (882, 402)], fill=(26, 32, 46, 255), outline=(185, 190, 198, 255), width=6)

    # Chrome side mirror arm & mirror housing extending left from truck cab
    d.line([(835, 220), (635, 220), (635, 445), (825, 455)], fill=(195, 202, 212, 255), width=14)
    d.line([(835, 216), (635, 216)], fill=(245, 248, 255, 255), width=4)
    # Rectangular vintage chrome side mirror
    d.rounded_rectangle([545, 222, 650, 425], radius=18, fill=(182, 190, 202, 255), outline=(245, 248, 255, 255), width=5)
    d.rounded_rectangle([558, 236, 636, 410], radius=10, fill=(68, 52, 56, 255))  # dusky reflection

    # Iconic flowing crimson red headscarf (Al Yazma) tied around mirror arm, billowing left in wind
    scarf = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(scarf)
    # Knot around mirror bracket
    sd.ellipse([614, 385, 672, 442], fill=(198, 20, 32, 255), outline=(132, 10, 18, 255), width=3)
    # Upper flowing tail
    tail1 = [
        (638, 402), (510, 388), (375, 428), (225, 402), (145, 448),
        (248, 495), (395, 478), (530, 452), (642, 434)
    ]
    sd.polygon(tail1, fill=(214, 24, 38, 255))
    # Lower flowing tail
    tail2 = [
        (638, 428), (535, 472), (425, 535), (305, 595), (378, 638),
        (495, 575), (585, 508), (656, 438)
    ]
    sd.polygon(tail2, fill=(182, 16, 28, 255))
    # Soft fabric fold highlights
    sd.line([(625, 412), (495, 416), (365, 452), (210, 442)], fill=(248, 92, 92, 180), width=6)

    # Delicate white floral lace trim (oya) along headscarf edges
    for (lx, ly) in [(500, 388), (445, 404), (385, 424), (320, 418), (255, 408), (195, 422),
                     (530, 452), (465, 466), (395, 478), (325, 486), (255, 492),
                     (525, 482), (468, 514), (412, 548), (355, 578)]:
        sd.ellipse([lx - 7, ly - 7, lx + 7, ly + 7], fill=(248, 246, 242, 240))
        sd.ellipse([lx - 3, ly - 3, lx + 3, ly + 3], fill=(214, 24, 38, 255))

    img = Image.alpha_composite(img, scarf)
    return finalize_cinema(img, vignette_strength=165, seed=8)


def render_hababam_bell():
    """09: Antique gleaming brass handheld school bell with dark wooden handle on school desk beside chalk."""
    img = new_canvas((18, 14, 12), (38, 26, 18))
    # Warm sunlit classroom beam from upper-left
    img = add_polygon_glow(img, [(80, 0), (540, 0), (960, H), (360, H)], (255, 212, 130), alpha=55, blur=70)
    img = draw_wood_surface(img, 455, base_col=(78, 52, 32), dark_col=(32, 20, 12), seed=9)

    # White chalk sticks resting on desk right
    img = add_shadow_ellipse(img, 935, 560, 120, 26, alpha=165, blur=16)
    d = ImageDraw.Draw(img)
    d.polygon([(835, 536), (985, 512), (992, 536), (842, 560)], fill=(238, 236, 230, 255), outline=(185, 182, 174, 255))
    d.polygon([(875, 566), (1025, 576), (1022, 600), (872, 590)], fill=(226, 224, 218, 255), outline=(175, 172, 165, 255))

    # Hero: Gleaming brass handheld school bell (standing upright / slightly angled)
    img = add_shadow_ellipse(img, 585, 585, 175, 44, alpha=210, blur=26)
    img = add_glow(img, 585, 420, 185, 185, (255, 202, 85), alpha=65, blur=65)

    cx = 585
    d = ImageDraw.Draw(img)
    # Turned dark wooden handle at top
    d.rounded_rectangle([cx - 24, 125, cx + 24, 295], radius=22, fill=(58, 30, 18, 255), outline=(28, 14, 8, 255), width=3)
    d.ellipse([cx - 34, 108, cx + 34, 168], fill=(74, 38, 22, 255))
    d.ellipse([cx - 28, 122, cx - 10, 152], fill=(125, 76, 48, 160))  # wood highlight
    # Brass collar connecting handle to bell
    d.rounded_rectangle([cx - 36, 275, cx + 36, 312], radius=10, fill=(215, 166, 52, 255), outline=(255, 232, 142, 255), width=3)

    # Flared antique brass bell dome
    bell_pts = [
        (cx - 32, 308), (cx + 32, 308),
        (cx + 95, 375), (cx + 125, 470), (cx + 162, 548),
        (cx - 162, 548), (cx - 125, 470), (cx - 95, 375)
    ]
    d.polygon(bell_pts, fill=(208, 158, 44, 255))
    # Warm shadow on right side of brass bell
    d.polygon([(cx + 10, 308), (cx + 32, 308), (cx + 95, 375), (cx + 125, 470), (cx + 162, 548), (cx + 35, 548)],
              fill=(142, 98, 22, 170))
    # Crisp bright golden highlight ribbon on left of bell
    d.polygon([(cx - 24, 315), (cx - 6, 315), (cx - 58, 465), (cx - 98, 540), (cx - 125, 540), (cx - 86, 462)],
              fill=(255, 238, 165, 210))
    # Bell bottom opening ellipse & clapper
    d.ellipse([cx - 164, 522, cx + 164, 582], fill=(82, 54, 14, 255), outline=(245, 206, 98, 255), width=6)
    d.ellipse([cx - 26, 535, cx + 26, 578], fill=(230, 185, 72, 255), outline=(255, 238, 160, 255), width=3)

    img = add_dust_motes(img, count=60, color=(255, 232, 168), seed=9)
    return finalize_cinema(img, vignette_strength=170, seed=9)


def render_gora_carpet():
    """10: Ornate Anatolian crimson-and-gold Turkish carpet unrolled down futuristic neon spaceship corridor."""
    img = new_canvas((6, 10, 20), (14, 22, 36))
    d = ImageDraw.Draw(img)

    # Sci-fi spaceship corridor perspective walls
    # Center vanishing point (640, 290)
    vp = (640, 290)
    # Floor
    d.polygon([(0, H), (440, 390), (840, 390), (W, H)], fill=(22, 28, 40, 255))
    # Ceiling
    d.polygon([(0, 0), (440, 195), (840, 195), (W, 0)], fill=(14, 20, 32, 255))
    # Left & Right metallic walls
    d.polygon([(0, 0), (440, 195), (440, 390), (0, H)], fill=(26, 34, 48, 255))
    d.polygon([(W, 0), (840, 195), (840, 390), (W, H)], fill=(24, 32, 46, 255))

    # Glowing cyan sci-fi ribs along corridor
    for t in [0.15, 0.35, 0.58, 0.82]:
        lx = int(440 * t)
        rx = int(W - 440 * t)
        ty = int(195 * t)
        by = int(H - (H - 390) * t)
        d.line([(lx, ty), (lx, by)], fill=(45, 215, 245, 190), width=5)
        d.line([(rx, ty), (rx, by)], fill=(45, 215, 245, 190), width=5)
        d.line([(lx, ty), (rx, ty)], fill=(45, 215, 245, 140), width=4)

    img = add_glow(img, 640, 290, 260, 160, (40, 210, 245), alpha=95, blur=65)

    # Space porthole at end of corridor showing stars & planet
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([475, 210, 805, 375], radius=24, fill=(6, 10, 22, 255), outline=(85, 228, 252, 255), width=6)
    rng = random.Random(10)
    for _ in range(45):
        sx, sy = rng.randint(488, 792), rng.randint(220, 365)
        d.ellipse([sx, sy, sx + 3, sy + 3], fill=(235, 248, 255, 220))
    # Glowing ringed alien planet
    d.ellipse([660, 245, 735, 320], fill=(165, 92, 215, 255), outline=(225, 175, 255, 220), width=3)
    d.arc([625, 268, 770, 305], -20, 200, fill=(115, 235, 255, 220), width=5)

    # HERO: Traditional Anatolian crimson-and-gold woven Turkish carpet unrolled down the corridor!
    carpet_outer = [(250, H), (520, 405), (760, 405), (1030, H)]
    d.polygon(carpet_outer, fill=(168, 24, 30, 255), outline=(235, 188, 76, 255))
    # Gold border frame in perspective
    carpet_inner = [(315, H - 18), (542, 422), (738, 422), (965, H - 18)]
    d.polygon(carpet_inner, fill=(138, 18, 24, 255), outline=(238, 192, 82, 255))
    # Iconic central Anatolian geometric medallions in perspective
    for cy, rx_m, ry_m in [(468, 52, 22), (545, 92, 34), (642, 138, 46)]:
        med = [(640, cy - ry_m), (640 + rx_m, cy), (640, cy + ry_m), (640 - rx_m, cy)]
        d.polygon(med, fill=(22, 44, 86, 255), outline=(242, 198, 92, 255))
        med_in = [(640, cy - ry_m * 0.55), (640 + rx_m * 0.55, cy), (640, cy + ry_m * 0.55), (640 - rx_m * 0.55, cy)]
        d.polygon(med_in, fill=(228, 178, 68, 255))
        med_core = [(640, cy - ry_m * 0.25), (640 + rx_m * 0.25, cy), (640, cy + ry_m * 0.25), (640 - rx_m * 0.25, cy)]
        d.polygon(med_core, fill=(175, 24, 32, 255))
    # White cotton fringes at front bottom edge of carpet
    for fx in range(262, 1020, 14):
        d.line([(fx, H - 16), (fx, H)], fill=(235, 228, 212, 235), width=4)

    return finalize_cinema(img, vignette_strength=165, seed=10)


def render_shawshank_hammer():
    """11: Thick open leather-bound book hollowed out in silhouette of small steel rock hammer beside it."""
    img = new_canvas((14, 16, 20), (26, 28, 34))
    # Cold gray stone prison cell ledge
    d = ImageDraw.Draw(img)
    d.rectangle([0, 380, W, H], fill=(48, 50, 56, 255))
    d.line([(0, 380), (W, 380)], fill=(84, 88, 96, 255), width=5)

    # Moody directional prison window beam
    img = add_polygon_glow(img, [(260, 0), (760, 0), (1040, H), (220, H)], (215, 228, 245), alpha=55, blur=75)
    img = add_shadow_ellipse(img, 640, 565, 390, 75, alpha=210, blur=28)

    d = ImageDraw.Draw(img)
    # Thick worn dark-brown leather book cover lying flat & open
    d.rounded_rectangle([240, 215, 1040, 595], radius=16, fill=(46, 28, 20, 255), outline=(85, 56, 40, 255), width=5)
    # Left & right thick page blocks (cream paper, zero text)
    d.rounded_rectangle([264, 232, 636, 576], radius=8, fill=(212, 202, 182, 255), outline=(145, 134, 114, 255), width=3)
    d.rounded_rectangle([644, 232, 1016, 576], radius=8, fill=(224, 214, 194, 255), outline=(145, 134, 114, 255), width=3)
    # Book spine crease
    d.line([(640, 224), (640, 586)], fill=(92, 78, 62, 255), width=8)
    # Subtle blank page edge lines
    for i in range(4):
        d.line([(268, 566 + i * 3), (634, 566 + i * 3)], fill=(155, 142, 120, 255), width=1)
        d.line([(646, 566 + i * 3), (1012, 566 + i * 3)], fill=(155, 142, 120, 255), width=1)

    # Hollowed-out dark recess carved into the RIGHT pages in exact rock-hammer silhouette!
    # Handle cavity
    d.rounded_rectangle([806, 338, 848, 535], radius=10, fill=(22, 18, 16, 255), outline=(112, 98, 78, 255), width=4)
    # Rock-hammer head cavity (flat hammer left + sharp geological pick right)
    head_cav = [(724, 302), (835, 300), (945, 332), (838, 352), (724, 348)]
    d.polygon(head_cav, fill=(22, 18, 16, 255), outline=(112, 98, 78, 255))

    # Actual steel rock hammer resting diagonally on the LEFT pages!
    hm = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hm)
    # Wooden/wrapped grip handle
    hd.rounded_rectangle([435, 335, 470, 535], radius=10, fill=(92, 62, 42, 255), outline=(45, 28, 18, 255), width=3)
    # Steel shaft
    hd.rectangle([442, 305, 463, 355], fill=(168, 176, 188, 255))
    # Forged steel rock hammer head (square poll left, pointed pick right)
    head_steel = [(356, 294), (464, 292), (576, 326), (464, 344), (356, 340)]
    hd.polygon(head_steel, fill=(176, 184, 196, 255), outline=(235, 242, 250, 255))
    hd.line([(360, 302), (560, 325)], fill=(248, 252, 255, 220), width=5)
    hm = hm.rotate(-12, resample=Image.Resampling.BICUBIC, center=(455, 415))
    img = Image.alpha_composite(img, hm)

    return finalize_cinema(img, vignette_strength=180, seed=11)


def render_pulp_briefcase():
    """12: Black leather briefcase cracked open on dark diner table radiating supernatural golden glow."""
    img = new_canvas((8, 6, 8), (18, 12, 10))
    img = draw_wood_surface(img, 480, base_col=(44, 24, 18), dark_col=(14, 8, 6), seed=12)

    # Massive supernatural golden-amber light beam radiating upward out of the cracked briefcase!
    img = add_polygon_glow(img, [(410, 408), (870, 408), (1180, 0), (100, 0)], (255, 192, 48), alpha=155, blur=65)
    img = add_glow(img, 640, 360, 380, 210, (255, 218, 95), alpha=150, blur=75)
    img = add_glow(img, 640, 405, 240, 75, (255, 248, 195), alpha=205, blur=28)

    img = add_shadow_ellipse(img, 640, 560, 330, 58, alpha=220, blur=24)

    d = ImageDraw.Draw(img)
    # Briefcase lower body (sleek black leather)
    d.rounded_rectangle([350, 415, 930, 555], radius=16, fill=(22, 20, 22, 255), outline=(72, 58, 40, 255), width=4)
    # Upper lid slightly propped open (~14 degrees)
    lid_pts = [(350, 408), (930, 408), (910, 275), (370, 275)]
    d.polygon(lid_pts, fill=(16, 15, 18, 255), outline=(88, 70, 46, 255))

    # Blinding golden opening slit between lid and base
    d.polygon([(366, 402), (914, 402), (924, 424), (356, 424)], fill=(255, 248, 205, 255))

    # Two brass combination clasps on front edge (unlatched, reflecting gold)
    for cx in [470, 810]:
        d.rounded_rectangle([cx - 26, 424, cx + 26, 468], radius=6, fill=(218, 174, 64, 255), outline=(255, 236, 155, 255), width=3)
        d.rectangle([cx - 12, 434, cx + 12, 456], fill=(120, 86, 24, 255))

    # Leather carry handle on front
    d.arc([560, 445, 720, 535], 0, 180, fill=(32, 28, 28, 255), width=18)
    d.arc([560, 445, 720, 535], 10, 170, fill=(145, 112, 58, 150), width=4)

    img = add_dust_motes(img, count=75, color=(255, 238, 150), seed=12, y_max=450)
    return finalize_cinema(img, vignette_strength=185, seed=12)


def render_matrix_pills():
    """13: Glossy crimson red & deep cobalt blue pills on dark obsidian glass with emerald vertical light."""
    img = new_canvas((4, 12, 8), (6, 22, 12))

    # Subtle abstract emerald-green vertical light streaks (no text/glyphs, pure cyber bokeh)
    streaks = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(streaks)
    rng = random.Random(13)
    for _ in range(42):
        x = rng.randint(40, W - 40)
        y0 = rng.randint(0, 260)
        y1 = y0 + rng.randint(120, 320)
        sd.line([(x, y0), (x, y1)], fill=(28, 225, 95, rng.randint(28, 85)), width=rng.randint(3, 8))
    streaks = streaks.filter(ImageFilter.GaussianBlur(7))
    img = Image.alpha_composite(img, streaks)

    # Dark reflective obsidian glass surface
    d = ImageDraw.Draw(img)
    d.rectangle([0, 420, W, H], fill=(6, 10, 10, 255))
    d.line([(0, 420), (W, 420)], fill=(42, 145, 78, 150), width=3)

    # Subtle red & blue glows on obsidian
    img = add_glow(img, 425, 455, 210, 110, (235, 32, 42), alpha=110, blur=65)
    img = add_glow(img, 855, 455, 210, 110, (28, 105, 245), alpha=110, blur=65)

    def draw_capsule(cx, cy, main_rgb, light_rgb, dark_rgb, angle_deg):
        cap = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        cd = ImageDraw.Draw(cap)
        # Pill silhouette
        cd.rounded_rectangle([cx - 145, cy - 58, cx + 145, cy + 58], radius=58, fill=(*main_rgb, 255))
        # Lower shadow band
        cd.rounded_rectangle([cx - 140, cy + 12, cx + 140, cy + 54], radius=34, fill=(*dark_rgb, 180))
        # Center capsule seam
        cd.line([(cx, cy - 56), (cx, cy + 56)], fill=(*dark_rgb, 210), width=4)
        # Glossy specular highlight strip
        cd.rounded_rectangle([cx - 115, cy - 42, cx + 115, cy - 18], radius=12, fill=(*light_rgb, 210))
        cd.rounded_rectangle([cx - 95, cy - 38, cx + 65, cy - 28], radius=6, fill=(255, 255, 255, 200))
        return cap.rotate(angle_deg, resample=Image.Resampling.BICUBIC, center=(cx, cy))

    # Reflections beneath obsidian glass
    red_pill = draw_capsule(425, 415, (218, 24, 34), (255, 128, 128), (115, 8, 16), -10)
    blue_pill = draw_capsule(855, 415, (24, 88, 225), (128, 185, 255), (10, 34, 115), 10)

    red_refl = red_pill.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    red_refl.putalpha(red_refl.split()[3].point(lambda p: int(p * 0.28)))
    blue_refl = blue_pill.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    blue_refl.putalpha(blue_refl.split()[3].point(lambda p: int(p * 0.28)))

    img = Image.alpha_composite(img, red_refl.transform(red_refl.size, Image.Transform.AFFINE, (1, 0, 0, 0, 1, -240)))
    img = Image.alpha_composite(img, blue_refl.transform(blue_refl.size, Image.Transform.AFFINE, (1, 0, 0, 0, 1, -240)))
    img = Image.alpha_composite(img, red_pill)
    img = Image.alpha_composite(img, blue_pill)

    return finalize_cinema(img, vignette_strength=175, seed=13)


def render_lotr_ring():
    """14: Single gleaming plain golden band floating above volcanic orange embers with fiery shimmer."""
    img = new_canvas((6, 4, 6), (22, 8, 4))
    # Volcanic ember bed glow at bottom
    img = add_glow(img, 640, 620, 560, 190, (245, 78, 14), alpha=150, blur=90)
    img = add_glow(img, 640, 360, 290, 240, (255, 165, 35), alpha=125, blur=75)

    # Floating volcanic embers/sparks
    rng = random.Random(14)
    sparks = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sparks)
    for _ in range(95):
        x = rng.randint(80, W - 80)
        y = rng.randint(120, H - 30)
        r = rng.randint(2, 6)
        col = (255, rng.randint(95, 215), 25, rng.randint(110, 245))
        sd.ellipse([x - r, y - r, x + r, y + r], fill=col)
    sparks = sparks.filter(ImageFilter.GaussianBlur(1.5))
    img = Image.alpha_composite(img, sparks)

    # The One Ring (3D tilted thick gleaming gold band)
    ring = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring)
    cx, cy = 640, 350

    # Back inner rim
    rd.ellipse([cx - 210, cy - 125, cx + 210, cy + 125], outline=(168, 112, 22, 255), width=46)
    # Thick outer gold band
    rd.ellipse([cx - 215, cy - 110, cx + 215, cy + 140], outline=(232, 178, 46, 255), width=48)
    # Bright golden metallic specular highlight arcs
    rd.arc([cx - 212, cy - 108, cx + 212, cy + 138], 15, 165, fill=(255, 236, 148, 245), width=12)
    rd.arc([cx - 212, cy - 108, cx + 212, cy + 138], 200, 340, fill=(255, 218, 108, 180), width=8)

    # Subtle abstract fiery hairline wave along outer rim (zero readable letters!)
    wave_pts = []
    for deg in range(25, 158, 4):
        rad = math.radians(deg)
        wx = cx + math.cos(rad) * 204
        wy = cy + 15 + math.sin(rad) * 114 + math.sin(deg * 0.45) * 6
        wave_pts.append((wx, wy))
    rd.line(wave_pts, fill=(255, 110, 20, 255), width=6)
    rd.line(wave_pts, fill=(255, 238, 165, 255), width=2)

    ring = ring.rotate(-14, resample=Image.Resampling.BICUBIC, center=(cx, cy))
    img = Image.alpha_composite(img, ring)
    return finalize_cinema(img, vignette_strength=185, seed=14)


def render_inception_totem():
    """15: Brushed-pewter metallic spinning top frozen mid-spin with slight wobble on dark mahogany."""
    img = new_canvas((10, 10, 14), (24, 18, 16))
    img = add_glow(img, 640, 350, 420, 260, (255, 212, 145), alpha=85, blur=90)
    img = draw_wood_surface(img, 455, base_col=(58, 28, 20), dark_col=(18, 8, 6), seed=15)

    # Polished table specular reflection & motion spin rings
    img = add_shadow_ellipse(img, 640, 565, 165, 38, alpha=205, blur=20)
    rings = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rings)
    for rx, ry, a in [(190, 42, 75), (255, 56, 48), (320, 70, 25)]:
        rd.ellipse([640 - rx, 545 - ry, 640 + rx, 545 + ry], outline=(235, 228, 215, a), width=4)
    rings = rings.filter(ImageFilter.GaussianBlur(3))
    img = Image.alpha_composite(img, rings)

    # Brushed-pewter Inception spinning top (slight 7-degree wobble!)
    top = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    td = ImageDraw.Draw(top)
    cx, cy = 640, 445

    # Stem (thin metallic handle)
    td.rounded_rectangle([cx - 14, cy - 235, cx + 14, cy - 75], radius=8,
                         fill=(176, 182, 192, 255), outline=(235, 240, 248, 255), width=2)
    td.ellipse([cx - 18, cy - 242, cx + 18, cy - 216], fill=(210, 216, 225, 255))

    # Wide tapered pewter cone body
    body_pts = [
        (cx - 18, cy - 88), (cx + 18, cy - 88),
        (cx + 128, cy - 22), (cx + 124, cy + 4),
        (cx + 42, cy + 68), (cx, cy + 122),
        (cx - 42, cy + 68), (cx - 124, cy + 4), (cx - 128, cy - 22)
    ]
    td.polygon(body_pts, fill=(148, 154, 164, 255), outline=(228, 234, 242, 255))
    # Dark shadow half on right
    td.polygon([(cx + 6, cy - 88), (cx + 18, cy - 88), (cx + 128, cy - 22), (cx + 124, cy + 4),
                (cx + 42, cy + 68), (cx, cy + 122), (cx + 12, cy + 8)], fill=(64, 68, 76, 170))
    # Brushed metallic horizontal lathe rings
    td.ellipse([cx - 126, cy - 32, cx + 126, cy + 14], outline=(245, 248, 255, 210), width=5)
    td.polygon([(cx - 45, cy - 68), (cx - 22, cy - 68), (cx - 65, cy + 28), (cx - 95, cy + 8)],
               fill=(255, 255, 255, 145))

    top = top.rotate(7.5, resample=Image.Resampling.BICUBIC, center=(cx, cy + 115))
    img = Image.alpha_composite(img, top)
    return finalize_cinema(img, vignette_strength=185, seed=15)


def render_godfather_rose():
    """16: Single crimson red rosebud pinned onto black satin tuxedo lapel, golden chiaroscuro."""
    img = new_canvas((6, 5, 5), (14, 10, 8))
    img = add_glow(img, 610, 340, 420, 320, (215, 142, 55), alpha=65, blur=95)

    d = ImageDraw.Draw(img)
    # Crisp white dress shirt triangle peeking at upper right
    d.polygon([(760, 0), (1120, 0), (920, 420)], fill=(224, 218, 206, 255))
    # Black tuxedo jacket body
    d.polygon([(0, 0), (770, 0), (940, 420), (W, H), (0, H)], fill=(14, 14, 16, 255))
    # Sleek black satin tuxedo peak lapel sweeping diagonally across frame
    lapel = [(410, 0), (775, 0), (945, 425), (710, H), (445, H), (535, 360), (355, 215)]
    d.polygon(lapel, fill=(24, 24, 28, 255), outline=(62, 54, 44, 255))
    # Satin sheen edge along lapel
    d.line([(410, 0), (355, 215), (535, 360), (445, H)], fill=(92, 82, 68, 175), width=6)

    # Crimson rose glow
    img = add_glow(img, 605, 330, 170, 170, (205, 24, 34), alpha=90, blur=60)
    d = ImageDraw.Draw(img)

    # Dark emerald stem & two rose leaves tucked into lapel buttonhole
    d.line([(605, 365), (655, 520)], fill=(28, 78, 38, 255), width=11)
    d.polygon([(622, 418), (528, 438), (568, 478), (632, 445)], fill=(26, 86, 40, 255), outline=(48, 128, 62, 255))
    d.polygon([(635, 442), (728, 435), (705, 482), (642, 466)], fill=(22, 72, 34, 255), outline=(44, 114, 56, 255))

    # Rich crimson red rosebud (layered sculpted petals)
    rx, ry = 595, 315
    d.ellipse([rx - 108, ry - 92, rx + 108, ry + 96], fill=(128, 10, 22, 255))
    d.ellipse([rx - 96, ry - 86, rx + 82, ry + 78], fill=(168, 16, 30, 255))
    d.ellipse([rx - 74, ry - 72, rx + 76, ry + 64], fill=(198, 22, 38, 255))
    d.ellipse([rx - 52, ry - 54, rx + 50, ry + 42], fill=(142, 12, 24, 255))
    d.ellipse([rx - 34, ry - 38, rx + 36, ry + 26], fill=(224, 38, 52, 255))
    d.ellipse([rx - 16, ry - 20, rx + 16, ry + 10], fill=(112, 8, 18, 255))
    # Subtle warm rim highlight on upper rose petals
    d.arc([rx - 94, ry - 84, rx + 78, ry + 72], 195, 305, fill=(255, 138, 128, 210), width=5)
    d.arc([rx - 50, ry - 52, rx + 48, ry + 40], 210, 320, fill=(255, 165, 150, 200), width=4)

    return finalize_cinema(img, vignette_strength=195, seed=16)


def render_fightclub_soap():
    """17: Smooth blank pastel-pink rectangular handmade soap bar on wet cracked concrete under teal light."""
    img = new_canvas((8, 24, 26), (16, 44, 42))
    img = add_glow(img, 640, 240, 520, 240, (68, 215, 195), alpha=75, blur=95)

    # Wet cracked concrete sink edge
    d = ImageDraw.Draw(img)
    d.rectangle([0, 405, W, H], fill=(48, 56, 56, 255))
    d.line([(0, 405), (W, 405)], fill=(96, 128, 124, 255), width=6)
    # Concrete cracks
    d.line([(160, 405), (210, 475), (195, 560), (260, 640)], fill=(22, 28, 28, 255), width=4)
    d.line([(980, 405), (940, 495), (1010, 590)], fill=(22, 28, 28, 255), width=4)
    # Wet water droplets on concrete
    for wx, wy, wr in [(260, 555, 14), (315, 580, 8), (940, 560, 16), (995, 535, 9), (870, 595, 10)]:
        d.ellipse([wx - wr, wy - wr * 0.6, wx + wr, wy + wr * 0.6], fill=(95, 145, 140, 140), outline=(185, 240, 235, 190), width=2)

    # Pink glow beneath translucent soap bar
    img = add_shadow_ellipse(img, 640, 535, 290, 62, alpha=200, blur=24)
    img = add_glow(img, 640, 430, 260, 140, (255, 138, 178), alpha=85, blur=65)

    # Hero: Completely BLANK translucent pastel-pink rectangular bar of handmade soap (zero text!)
    soap = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(soap)
    # 3D bottom thickness of bar
    sd.rounded_rectangle([372, 342, 908, 535], radius=34, fill=(198, 102, 136, 255))
    # Top face of bar
    sd.rounded_rectangle([372, 292, 908, 488], radius=34, fill=(244, 152, 184, 255), outline=(255, 206, 224, 255), width=4)
    # Inner beveled soap rim (clean, completely blank center)
    sd.rounded_rectangle([404, 318, 876, 462], radius=22, fill=(236, 136, 172, 255), outline=(255, 188, 212, 220), width=4)
    # Glossy wet specular sheen
    sd.rounded_rectangle([418, 328, 725, 354], radius=12, fill=(255, 228, 238, 165))
    soap = soap.rotate(-4, resample=Image.Resampling.BICUBIC, center=(640, 415))
    img = Image.alpha_composite(img, soap)

    return finalize_cinema(img, vignette_strength=175, seed=17)


def render_forrest_feather():
    """18: White bird feather floating down toward muddy vintage white-and-red running sneakers by park bench."""
    img = new_canvas((22, 28, 44), (62, 54, 48))
    img = add_glow(img, 640, 250, 480, 260, (255, 216, 156), alpha=90, blur=95)

    d = ImageDraw.Draw(img)
    # Weathered park bench slats in background
    for by in [195, 265, 335]:
        d.rectangle([120, by, 1160, by + 48], fill=(58, 42, 30, 255), outline=(34, 24, 18, 255), width=3)
    # Cobblestone ground
    d.rectangle([0, 465, W, H], fill=(44, 42, 46, 255))
    for cy in range(480, H, 38):
        off = 28 if (cy // 38) % 2 == 0 else 0
        for cx in range(-20 + off, W, 84):
            d.rounded_rectangle([cx, cy, cx + 76, cy + 32], radius=8, outline=(26, 24, 28, 190), width=3)

    # Pair of worn muddy white-and-red vintage running sneakers on bottom-right
    img = add_shadow_ellipse(img, 760, 615, 245, 48, alpha=205, blur=22)
    d = ImageDraw.Draw(img)
    for sx, sy in [(605, 535), (765, 558)]:
        # Shoe sole (muddy tan/cream)
        d.rounded_rectangle([sx, sy + 48, sx + 215, sy + 76], radius=12, fill=(138, 120, 96, 255))
        # White leather sneaker upper
        d.polygon([(sx + 10, sy + 52), (sx + 28, sy - 10), (sx + 92, sy - 6),
                   (sx + 150, sy + 22), (sx + 208, sy + 32), (sx + 210, sy + 54)],
                  fill=(218, 212, 198, 255), outline=(142, 134, 120, 255))
        # Iconic crimson red side stripe (Cortez style, no logo text)
        d.polygon([(sx + 56, sy + 28), (sx + 148, sy + 22), (sx + 135, sy + 44), (sx + 48, sy + 44)],
                  fill=(196, 36, 42, 255))
        # Mud splatters near sole
        d.ellipse([sx + 18, sy + 42, sx + 56, sy + 58], fill=(92, 68, 44, 190))
        d.ellipse([sx + 142, sy + 40, sx + 195, sy + 58], fill=(86, 62, 40, 195))

    # HERO: Delicate white bird feather floating softly downward in center-left air
    img = add_glow(img, 495, 310, 190, 160, (255, 248, 225), alpha=80, blur=55)
    fth = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    fd = ImageDraw.Draw(fth)
    fx, fy = 495, 305
    # Soft white feather vane
    vane = [
        (fx - 175, fy - 42), (fx - 95, fy - 86), (fx + 10, fy - 82), (fx + 115, fy - 44),
        (fx + 172, fy + 4), (fx + 95, fy + 48), (fx - 25, fy + 58), (fx - 135, fy + 24)
    ]
    fd.polygon(vane, fill=(246, 246, 244, 245))
    # Feather notches for organic realism
    fd.polygon([(fx - 35, fy - 84), (fx - 12, fy - 32), (fx - 4, fy - 82)], fill=(0, 0, 0, 0))
    fd.polygon([(fx + 62, fy + 52), (fx + 52, fy + 10), (fx + 78, fy + 48)], fill=(0, 0, 0, 0))
    # Central quill shaft
    fd.line([(fx - 215, fy + 16), (fx - 80, fy - 12), (fx + 60, fy - 16), (fx + 168, fy + 2)],
            fill=(220, 218, 210, 255), width=6)
    fd.line([(fx - 215, fy + 16), (fx + 160, fy + 0)], fill=(255, 255, 255, 230), width=2)
    fth = fth.rotate(-18, resample=Image.Resampling.BICUBIC, center=(fx, fy))
    img = Image.alpha_composite(img, fth)

    return finalize_cinema(img, vignette_strength=165, seed=18)


def render_breakingbad_bell():
    """19: Gleaming vintage brass hotel desk service bell mounted on black wheelchair armrest."""
    img = new_canvas((14, 16, 18), (28, 26, 22))
    # Dim hospital hallway background with warm side light
    img = add_glow(img, 420, 260, 440, 280, (255, 195, 95), alpha=85, blur=95)
    d = ImageDraw.Draw(img)
    # Distant hallway doorway silhouette
    d.rectangle([860, 70, 1080, 490], fill=(18, 22, 24, 255), outline=(48, 54, 52, 255), width=4)

    # Wheelchair tubular chrome frame & worn black padded armrest across lower half
    d.line([(160, 560), (240, H)], fill=(155, 162, 170, 255), width=22)
    d.line([(980, 560), (1050, H)], fill=(140, 148, 156, 255), width=22)
    # Worn black vinyl armrest
    d.rounded_rectangle([150, 465, 1060, 585], radius=46, fill=(24, 24, 26, 255), outline=(62, 62, 68, 255), width=4)
    d.line([(205, 488), (1005, 488)], fill=(58, 58, 64, 180), width=6)

    # HERO: Hector Salamanca's gleaming brass desk service bell mounted on armrest
    img = add_shadow_ellipse(img, 620, 492, 195, 42, alpha=215, blur=20)
    img = add_glow(img, 620, 355, 210, 170, (255, 198, 72), alpha=80, blur=65)
    d = ImageDraw.Draw(img)
    cx, cy = 620, 455

    # Black metal bell base rim
    d.ellipse([cx - 185, cy - 34, cx + 185, cy + 48], fill=(20, 20, 22, 255), outline=(88, 84, 72, 255), width=5)
    # Gleaming domed brass bell body
    d.pieslice([cx - 168, cy - 178, cx + 168, cy + 162], 180, 360, fill=(214, 164, 46, 255))
    # Darker bronze shading on right dome
    d.pieslice([cx - 168, cy - 178, cx + 168, cy + 162], 295, 360, fill=(145, 98, 22, 165))
    # Specular golden curve reflection on left dome
    d.arc([cx - 142, cy - 152, cx + 142, cy + 136], 195, 262, fill=(255, 242, 175, 230), width=18)
    # Bell rim seam
    d.ellipse([cx - 168, cy - 30, cx + 168, cy + 32], outline=(245, 205, 98, 240), width=5)

    # Top chrome/brass plunger button ("DING!")
    d.rectangle([cx - 14, cy - 222, cx + 14, cy - 172], fill=(185, 142, 42, 255))
    d.ellipse([cx - 38, cy - 238, cx + 38, cy - 208], fill=(242, 205, 98, 255), outline=(255, 246, 198, 255), width=4)

    # Subtle golden acoustic shockwave arcs hinting at the iconic ring
    ring_fx = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring_fx)
    for r_arc, a in [(215, 110), (265, 65)]:
        rd.arc([cx - r_arc, cy - 120 - r_arc * 0.65, cx + r_arc, cy - 120 + r_arc * 0.65],
               205, 335, fill=(255, 225, 128, a), width=5)
    ring_fx = ring_fx.filter(ImageFilter.GaussianBlur(2))
    img = Image.alpha_composite(img, ring_fx)

    return finalize_cinema(img, vignette_strength=185, seed=19)


def render_chernobyl_dosimeter():
    """20: Heavy vintage Soviet olive-green analog Geiger meter with needle jammed in red danger zone."""
    img = new_canvas((10, 18, 16), (18, 32, 28))
    img = add_glow(img, 640, 320, 480, 280, (105, 220, 155), alpha=75, blur=95)

    # Stark gray concrete control room desk
    d = ImageDraw.Draw(img)
    d.rectangle([0, 490, W, H], fill=(56, 62, 60, 255))
    d.line([(0, 490), (W, 490)], fill=(96, 108, 102, 255), width=5)

    img = add_shadow_ellipse(img, 640, 575, 360, 62, alpha=215, blur=26)

    # Heavy Soviet olive-green industrial metal meter chassis
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([295, 145, 985, 575], radius=24, fill=(64, 78, 58, 255), outline=(102, 118, 92, 255), width=6)
    # Corner screws
    for sx, sy in [(325, 175), (955, 175), (325, 545), (955, 545)]:
        d.ellipse([sx - 12, sy - 12, sx + 12, sy + 12], fill=(42, 50, 40, 255), outline=(115, 126, 108, 255), width=2)
        d.line([(sx - 8, sy - 6), (sx + 8, sy + 6)], fill=(25, 30, 24, 255), width=3)

    # Recessed analog gauge window (zero numbers/text — pure tick marks & red danger arc!)
    d.rounded_rectangle([355, 190, 925, 445], radius=16, fill=(22, 26, 24, 255), outline=(124, 136, 118, 255), width=6)
    d.rounded_rectangle([372, 206, 908, 430], radius=10, fill=(214, 224, 200, 255))

    # Scale arc & tick marks
    gx, gy = 640, 445
    r_arc = 195
    # Normal scale arc (dark)
    d.arc([gx - r_arc, gy - r_arc, gx + r_arc, gy + r_arc], 205, 305, fill=(32, 36, 32, 255), width=10)
    # Far-right RED DANGER ZONE arc
    d.arc([gx - r_arc, gy - r_arc, gx + r_arc, gy + r_arc], 305, 338, fill=(212, 28, 28, 255), width=20)
    # Scale ticks
    for deg in range(205, 340, 11):
        rad = math.radians(deg)
        r0 = r_arc - 24 if deg % 22 == 0 else r_arc - 14
        col = (205, 24, 24, 255) if deg >= 305 else (32, 36, 32, 255)
        d.line([(gx + math.cos(rad) * r0, gy + math.sin(rad) * r0),
                (gx + math.cos(rad) * (r_arc + 4), gy + math.sin(rad) * (r_arc + 4))],
               fill=col, width=4)

    # Analog needle JAMMED hard against the far-right red danger pin!
    rad_n = math.radians(335)
    d.line([(gx, gy - 12), (gx + math.cos(rad_n) * (r_arc + 14), gy + math.sin(rad_n) * (r_arc + 14))],
           fill=(212, 24, 24, 255), width=8)
    d.ellipse([gx - 22, gy - 34, gx + 22, gy + 10], fill=(32, 36, 34, 255), outline=(115, 120, 112, 255), width=3)

    # Bottom industrial rotary dial & glowing red warning lamp
    d.ellipse([405, 468, 495, 558], fill=(34, 38, 36, 255), outline=(120, 128, 118, 255), width=4)
    d.line([(450, 513), (482, 485)], fill=(215, 222, 210, 255), width=6)
    # Glowing red danger indicator light
    img = add_glow(img, 845, 512, 75, 75, (255, 35, 25), alpha=155, blur=28)
    d = ImageDraw.Draw(img)
    d.ellipse([820, 488, 870, 538], fill=(255, 52, 42, 255), outline=(120, 24, 20, 255), width=4)
    d.ellipse([832, 496, 846, 510], fill=(255, 215, 205, 230))

    return finalize_cinema(img, vignette_strength=175, seed=20)


def render_friends_peephole():
    """21: Ornate bright yellow-gold vintage picture frame centered around brass peephole on purple door."""
    img = new_canvas((82, 54, 112), (56, 34, 82))
    img = add_glow(img, 640, 355, 440, 300, (255, 215, 130), alpha=70, blur=95)

    d = ImageDraw.Draw(img)
    # Matte lavender-purple apartment door panels
    d.rectangle([120, 45, 1160, H - 45], outline=(46, 26, 68, 255), width=10)
    d.rectangle([155, 75, 1125, H - 75], outline=(104, 74, 138, 160), width=4)

    # Shadow behind ornate yellow frame
    img = add_shadow_ellipse(img, 648, 372, 215, 245, alpha=175, blur=26)
    d = ImageDraw.Draw(img)
    cx, cy = 640, 360

    # Ornate sculpted bright yellow-gold Friends picture frame
    # Outer scalloped ornate silhouette
    d.rounded_rectangle([cx - 178, cy - 222, cx + 178, cy + 222], radius=34,
                        fill=(242, 198, 42, 255), outline=(185, 138, 18, 255), width=6)
    # Sculpted baroque corner ornaments (top/bottom/left/right flourishes)
    for ox, oy, rx, ry in [
        (cx, cy - 224, 72, 34), (cx, cy + 224, 72, 34),
        (cx - 180, cy, 32, 68), (cx + 180, cy, 32, 68),
        (cx - 165, cy - 205, 40, 40), (cx + 165, cy - 205, 40, 40),
        (cx - 165, cy + 205, 40, 40), (cx + 165, cy + 205, 40, 40),
    ]:
        d.ellipse([ox - rx, oy - ry, ox + rx, oy + ry], fill=(248, 206, 52, 255), outline=(196, 148, 22, 255), width=4)

    # Inner stepped bevel of yellow frame
    d.rounded_rectangle([cx - 138, cy - 178, cx + 138, cy + 178], radius=16,
                        fill=(212, 165, 28, 255), outline=(255, 232, 115, 255), width=5)
    # Hollow center revealing the lavender-purple door behind
    d.rounded_rectangle([cx - 112, cy - 150, cx + 112, cy + 150], radius=10,
                        fill=(78, 50, 108, 255), outline=(156, 114, 16, 255), width=5)

    # Small round gleaming brass peephole centered inside the frame
    d.ellipse([cx - 32, cy - 32, cx + 32, cy + 32], fill=(214, 172, 58, 255), outline=(255, 235, 152, 255), width=4)
    d.ellipse([cx - 16, cy - 16, cx + 16, cy + 16], fill=(18, 16, 24, 255), outline=(130, 96, 24, 255), width=3)
    d.ellipse([cx - 9, cy - 10, cx - 2, cy - 3], fill=(220, 232, 255, 210))

    return finalize_cinema(img, vignette_strength=155, seed=21)


def render_got_throne_pin():
    """22: Antique bronze-and-gold Hand of the King brooch pin on dark wolf-fur cloak in firelight."""
    img = new_canvas((14, 10, 10), (26, 16, 12))
    img = add_glow(img, 420, 280, 440, 300, (255, 128, 36), alpha=95, blur=95)

    # Dark textured wolf-fur cloak fabric background
    d = ImageDraw.Draw(img)
    rng = random.Random(22)
    for _ in range(420):
        x = rng.randint(0, W)
        y = rng.randint(0, H)
        length = rng.randint(28, 68)
        col = rng.choice([(24, 22, 24, 210), (38, 34, 34, 190), (54, 46, 42, 150), (16, 14, 16, 220)])
        d.line([(x, y), (x + rng.randint(-12, 12), y + length)], fill=col, width=rng.randint(2, 5))

    img = add_shadow_ellipse(img, 640, 385, 215, 235, alpha=210, blur=30)
    img = add_glow(img, 640, 360, 220, 220, (245, 175, 58), alpha=75, blur=70)

    # Hero: Ornate bronze-and-gold Hand of the King brooch pin (ring + stylized hand gripping dagger)
    pin = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    pd = ImageDraw.Draw(pin)
    cx, cy = 640, 365

    # Ornate outer medieval circular brooch ring
    pd.ellipse([cx - 175, cy - 175, cx + 175, cy + 175], outline=(192, 142, 46, 255), width=26)
    pd.ellipse([cx - 168, cy - 168, cx + 168, cy + 168], outline=(248, 212, 108, 255), width=6)

    # Vertical miniature dagger/sword pin running down the center
    # Pommel & crossguard at top
    pd.ellipse([cx - 24, cy - 255, cx + 24, cy - 208], fill=(212, 162, 56, 255), outline=(255, 230, 142, 255), width=3)
    pd.rectangle([cx - 12, cy - 210, cx + 12, cy - 125], fill=(176, 128, 40, 255))
    pd.rounded_rectangle([cx - 72, cy - 135, cx + 72, cy - 110], radius=10, fill=(218, 168, 58, 255), outline=(255, 232, 142, 255), width=3)
    # Tapered dagger blade going down through the ring
    pd.polygon([(cx - 18, cy - 110), (cx + 18, cy - 110), (cx + 12, cy + 185), (cx, cy + 258), (cx - 12, cy + 185)],
               fill=(204, 156, 52, 255), outline=(255, 232, 148, 255))
    pd.line([(cx, cy - 108), (cx, cy + 245)], fill=(125, 86, 22, 255), width=4)

    # Stylized armored gauntlet hand gripping the blade in the center
    pd.rounded_rectangle([cx - 64, cy - 52, cx + 68, cy + 62], radius=24,
                         fill=(228, 178, 64, 255), outline=(255, 238, 162, 255), width=4)
    # 4 curled metallic fingers wrapping around the hilt/blade
    for fy in [cy - 36, cy - 10, cy + 16, cy + 42]:
        pd.rounded_rectangle([cx - 56, fy - 11, cx + 62, fy + 11], radius=9,
                             fill=(212, 160, 48, 255), outline=(120, 82, 20, 255), width=3)
        pd.line([(cx - 42, fy - 4), (cx + 42, fy - 4)], fill=(255, 238, 168, 200), width=3)
    # Thumb across top
    pd.rounded_rectangle([cx - 32, cy - 68, cx + 52, cy - 38], radius=12,
                         fill=(238, 192, 76, 255), outline=(120, 82, 20, 255), width=3)

    pin = pin.rotate(-14, resample=Image.Resampling.BICUBIC, center=(cx, cy))
    img = Image.alpha_composite(img, pin)
    return finalize_cinema(img, vignette_strength=185, seed=22)


def render_sherlock_violin():
    """23: Polished mahogany violin & bow on worn dark leather armchair beside brass magnifying glass."""
    img = new_canvas((10, 18, 30), (18, 24, 34))
    # Foggy London blue streetlamp glow from window upper-left
    img = add_glow(img, 240, 140, 420, 280, (95, 165, 235), alpha=85, blur=95)
    img = add_glow(img, 760, 440, 380, 260, (235, 155, 78), alpha=70, blur=90)

    d = ImageDraw.Draw(img)
    # Worn dark Chesterfield leather armchair back & seat
    d.rounded_rectangle([140, 140, 1140, H + 60], radius=95, fill=(38, 24, 20, 255), outline=(68, 44, 34, 255), width=6)
    # Subtle leather button tufts
    for tx in [320, 560, 800, 1000]:
        for ty in [260, 410]:
            d.ellipse([tx - 10, ty - 10, tx + 10, ty + 10], fill=(20, 12, 10, 255))

    # Brass magnifying glass resting on lower right cushion
    img = add_shadow_ellipse(img, 940, 560, 115, 55, alpha=185, blur=20)
    d = ImageDraw.Draw(img)
    d.line([(975, 565), (1085, 655)], fill=(72, 42, 22, 255), width=20)
    d.ellipse([835, 455, 985, 605], fill=(135, 175, 205, 85), outline=(218, 174, 68, 255), width=14)
    d.arc([855, 475, 965, 585], 200, 285, fill=(255, 255, 255, 195), width=6)

    # HERO: Polished mahogany violin & bow resting diagonally across armchair
    viol = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    vd = ImageDraw.Draw(viol)
    cx, cy = 580, 390

    # Violin neck & scroll
    vd.rectangle([cx - 16, cy - 310, cx + 16, cy - 110], fill=(32, 20, 14, 255))
    vd.ellipse([cx - 24, cy - 332, cx + 24, cy - 284], fill=(125, 52, 24, 255), outline=(65, 26, 12, 255), width=3)
    # Tuning pegs
    for py in [cy - 280, cy - 255]:
        vd.line([(cx - 42, py), (cx + 42, py)], fill=(24, 18, 16, 255), width=7)

    # Violin figure-8 mahogany body (upper bout + lower bout)
    vd.ellipse([cx - 108, cy - 140, cx + 108, cy + 16], fill=(148, 54, 22, 255), outline=(72, 24, 10, 255), width=5)
    vd.ellipse([cx - 134, cy - 12, cx + 134, cy + 195], fill=(136, 46, 18, 255), outline=(72, 24, 10, 255), width=5)
    # Waist indentation cutouts
    vd.ellipse([cx - 148, cy - 42, cx - 78, cy + 32], fill=(0, 0, 0, 0))
    vd.ellipse([cx + 78, cy - 42, cx + 148, cy + 32], fill=(0, 0, 0, 0))
    # Glossy warm mahogany highlights
    vd.arc([cx - 95, cy - 124, cx + 95, cy + 4], 190, 265, fill=(235, 148, 86, 175), width=10)
    vd.arc([cx - 118, cy + 4, cx + 118, cy + 180], 175, 240, fill=(235, 148, 86, 165), width=12)

    # Black fingerboard, bridge, f-holes, tailpiece, chinrest
    vd.polygon([(cx - 14, cy - 245), (cx + 14, cy - 245), (cx + 22, cy - 18), (cx - 22, cy - 18)], fill=(18, 16, 18, 255))
    # F-holes
    vd.line([(cx - 58, cy - 18), (cx - 48, cy + 58)], fill=(24, 10, 6, 255), width=7)
    vd.line([(cx + 58, cy - 18), (cx + 48, cy + 58)], fill=(24, 10, 6, 255), width=7)
    # Maple bridge
    vd.rectangle([cx - 34, cy + 18, cx + 34, cy + 28], fill=(225, 186, 126, 255))
    # Tailpiece & chinrest
    vd.polygon([(cx - 18, cy + 72), (cx + 18, cy + 72), (cx + 10, cy + 168), (cx - 10, cy + 168)], fill=(20, 18, 20, 255))
    vd.ellipse([cx - 108, cy + 102, cx - 22, cy + 178], fill=(22, 18, 18, 255))
    # 4 fine metallic strings
    for sx in [-9, -3, 3, 9]:
        vd.line([(cx + sx, cy - 245), (cx + sx, cy + 155)], fill=(225, 228, 235, 205), width=2)

    # Violin bow crossing diagonally
    vd.line([(cx - 235, cy + 165), (cx + 255, cy - 225)], fill=(116, 54, 24, 255), width=9)
    vd.line([(cx - 225, cy + 176), (cx + 252, cy - 212)], fill=(238, 232, 215, 215), width=4)

    viol = viol.rotate(-34, resample=Image.Resampling.BICUBIC, center=(cx, cy))
    img = Image.alpha_composite(img, viol)

    return finalize_cinema(img, vignette_strength=185, seed=23)


def render_squidgame_dalgona():
    """24: Golden-caramel Korean honeycomb cookie inside round silver tin stamped with umbrella + needle."""
    img = new_canvas((10, 10, 14), (22, 18, 20))
    img = add_glow(img, 620, 360, 420, 290, (255, 195, 105), alpha=85, blur=95)
    img = draw_wood_surface(img, 0, base_col=(36, 28, 26), dark_col=(14, 10, 12), seed=24)

    img = add_shadow_ellipse(img, 600, 378, 252, 242, alpha=215, blur=28)

    d = ImageDraw.Draw(img)
    cx, cy = 595, 365
    # Round silver metal tin container
    d.ellipse([cx - 242, cy - 242, cx + 242, cy + 242], fill=(168, 174, 184, 255), outline=(235, 240, 248, 255), width=6)
    d.ellipse([cx - 218, cy - 218, cx + 218, cy + 218], fill=(112, 118, 126, 255), outline=(72, 76, 84, 255), width=4)

    # Round golden-caramel dalgona honeycomb sugar cookie
    d.ellipse([cx - 196, cy - 196, cx + 196, cy + 196], fill=(214, 148, 54, 255), outline=(168, 104, 28, 255), width=5)
    # Subtle porous honeycomb sugar texture bubbles
    rng = random.Random(24)
    for _ in range(140):
        ang = rng.uniform(0, math.tau)
        rad = math.sqrt(rng.random()) * 182
        bx = cx + math.cos(ang) * rad
        by = cy + math.sin(ang) * rad
        br = rng.randint(2, 6)
        c = (182, 116, 36, 140) if rng.random() > 0.4 else (238, 178, 86, 130)
        d.ellipse([bx - br, by - br, bx + br, by + br], fill=c)

    # Stamped UMBRELLA silhouette outline in the center (deep crisp indented groove!)
    # Umbrella canopy (top arch + 3 scalloped bottom arches)
    d.arc([cx - 112, cy - 118, cx + 112, cy + 92], 180, 360, fill=(118, 62, 14, 255), width=11)
    d.arc([cx - 112, cy - 118, cx + 112, cy + 92], 180, 360, fill=(248, 202, 112, 180), width=3)
    # 3 bottom scallops of umbrella canopy
    for sx in [cx - 74, cx, cx + 74]:
        d.arc([sx - 38, cy - 30, sx + 38, cy + 24], 180, 360, fill=(118, 62, 14, 255), width=9)
    # Top tip of umbrella
    d.line([(cx, cy - 134), (cx, cy - 116)], fill=(118, 62, 14, 255), width=9)
    # Umbrella shaft & curved J-handle
    d.line([(cx, cy - 18), (cx, cy + 96)], fill=(118, 62, 14, 255), width=10)
    d.arc([cx - 48, cy + 68, cx, cy + 122], 0, 180, fill=(118, 62, 14, 255), width=10)

    # Thin steel sewing needle resting diagonally on the dark table to the right
    img = add_shadow_ellipse(img, 965, 455, 85, 22, alpha=180, blur=14)
    d = ImageDraw.Draw(img)
    d.line([(915, 240), (1025, 585)], fill=(195, 205, 218, 255), width=8)
    d.line([(915, 240), (1025, 585)], fill=(250, 252, 255, 240), width=3)
    # Needle eye at top
    d.ellipse([911, 244, 924, 266], fill=(24, 20, 22, 255), outline=(235, 240, 248, 255), width=2)

    return finalize_cinema(img, vignette_strength=175, seed=24)


def render_pokemon_pokeball():
    """25: Glossy red-and-white split spherical capsule on dark dewy grass with crackling golden sparks."""
    img = new_canvas((8, 12, 26), (12, 28, 22))
    img = add_glow(img, 640, 370, 380, 280, (255, 215, 45), alpha=105, blur=85)

    # Dark dewy grass meadow at bottom
    d = ImageDraw.Draw(img)
    d.rectangle([0, 470, W, H], fill=(12, 32, 20, 255))
    rng = random.Random(25)
    for _ in range(180):
        gx = rng.randint(0, W)
        gy = rng.randint(465, H)
        d.line([(gx, gy), (gx + rng.randint(-18, 18), gy - rng.randint(35, 85))],
               fill=(22, rng.randint(52, 92), 34, 255), width=4)

    img = add_shadow_ellipse(img, 640, 560, 210, 48, alpha=215, blur=26)

    # Hero: Glossy red-and-white Pokéball sphere
    cx, cy, r = 640, 390, 178
    # White bottom hemisphere
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(232, 236, 242, 255), outline=(28, 32, 40, 255), width=6)
    # Crimson red top hemisphere
    d.pieslice([cx - r, cy - r, cx + r, cy + r], 180, 360, fill=(218, 28, 36, 255))
    # Subtle spherical shading on bottom & right
    shade = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shade).arc([cx - r + 14, cy - r + 14, cx + r - 14, cy + r - 14], 0, 130, fill=(10, 18, 34, 95), width=42)
    shade = shade.filter(ImageFilter.GaussianBlur(18))
    img = Image.alpha_composite(img, shade)

    d = ImageDraw.Draw(img)
    # Thick black central seam band
    d.rectangle([cx - r - 2, cy - 18, cx + r + 2, cy + 18], fill=(20, 22, 28, 255))
    # Center glowing white button
    d.ellipse([cx - 52, cy - 52, cx + 52, cy + 52], fill=(22, 24, 30, 255))
    d.ellipse([cx - 34, cy - 34, cx + 34, cy + 34], fill=(246, 250, 255, 255), outline=(185, 200, 218, 255), width=4)
    # Glossy top-left highlight
    d.ellipse([cx - 118, cy - 134, cx - 32, cy - 68], fill=(255, 165, 165, 135))
    d.ellipse([cx - 102, cy - 122, cx - 54, cy - 86], fill=(255, 235, 235, 195))

    # Crackling golden-yellow electric lightning sparks around the sphere!
    sparks = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sparks)
    bolts = [
        [(360, 265), (425, 295), (402, 335), (468, 355)],
        [(845, 235), (795, 285), (825, 315), (785, 365)],
        [(430, 510), (475, 470), (462, 438), (508, 412)],
        [(890, 445), (835, 425), (855, 392), (805, 378)],
        [(565, 145), (595, 195), (578, 218), (618, 242)],
    ]
    for b in bolts:
        sd.line(b, fill=(255, 205, 25, 220), width=12)
        sd.line(b, fill=(255, 252, 205, 255), width=4)
    sparks_glow = sparks.filter(ImageFilter.GaussianBlur(10))
    img = Image.alpha_composite(img, sparks_glow)
    img = Image.alpha_composite(img, sparks)

    return finalize_cinema(img, vignette_strength=165, seed=25)


def render_smurfs_cap():
    """26: Bright crimson-red soft pointed Phrygian cloth cap on mossy stump beside spotted mushroom house."""
    img = new_canvas((10, 16, 36), (18, 34, 42))
    img = add_glow(img, 880, 410, 320, 240, (255, 195, 88), alpha=95, blur=85)
    img = add_glow(img, 420, 380, 280, 220, (235, 48, 56), alpha=65, blur=75)

    d = ImageDraw.Draw(img)
    # Enchanted twilight forest floor
    d.ellipse([-120, 480, W + 120, H + 180], fill=(22, 44, 28, 255))

    # Tiny white-and-red spotted mushroom house in right-background
    mx, my = 895, 420
    # Cream mushroom stem house body
    d.polygon([(mx - 108, my + 120), (mx + 108, my + 120), (mx + 88, my - 45), (mx - 88, my - 45)],
              fill=(224, 216, 198, 255), outline=(142, 132, 114, 255))
    # Glowing warm arched wooden doorway & round window
    d.pieslice([mx - 38, my + 16, mx + 38, my + 120], 180, 360, fill=(255, 205, 92, 255))
    d.rectangle([mx - 38, my + 68, mx + 38, my + 120], fill=(255, 196, 82, 255), outline=(112, 66, 30, 255), width=5)
    d.ellipse([mx + 34, my - 10, mx + 74, my + 30], fill=(255, 224, 118, 255), outline=(112, 66, 30, 255), width=4)
    # Red spotted mushroom cap roof
    d.pieslice([mx - 178, my - 215, mx + 178, my + 65], 180, 360, fill=(204, 34, 38, 255))
    for sx, sy, sr in [(mx - 95, my - 115, 24), (mx - 10, my - 155, 28), (mx + 82, my - 118, 22), (mx + 25, my - 72, 18), (mx - 48, my - 68, 16)]:
        d.ellipse([sx - sr, sy - sr, sx + sr, sy + sr], fill=(242, 238, 228, 255))

    # Mossy wooden forest stump on left-foreground
    img = add_shadow_ellipse(img, 435, 625, 210, 48, alpha=205, blur=24)
    d = ImageDraw.Draw(img)
    d.polygon([(280, 625), (312, 465), (562, 465), (595, 625)], fill=(68, 44, 28, 255), outline=(38, 24, 14, 255))
    d.ellipse([306, 442, 568, 495], fill=(96, 68, 44, 255), outline=(44, 86, 42, 255), width=6)

    # HERO: Papa Smurf's iconic bright crimson-red soft pointed Phrygian cloth cap!
    cap = [
        (316, 462), (328, 355), (368, 252), (438, 188),
        (535, 195), (598, 265), (558, 322), (492, 290),
        (528, 365), (554, 462), (435, 482)
    ]
    d.polygon(cap, fill=(216, 26, 36, 255), outline=(142, 12, 20, 255))
    # Soft folded cloth crease & highlight
    d.line([(368, 252), (438, 188), (535, 195), (592, 262)], fill=(252, 92, 92, 210), width=8)
    d.arc([322, 438, 548, 484], 0, 180, fill=(168, 18, 26, 255), width=14)

    # Magical golden fireflies floating in twilight forest
    img = add_dust_motes(img, count=55, color=(255, 242, 130), seed=26)
    return finalize_cinema(img, vignette_strength=165, seed=26)


def render_tsubasa_ball():
    """27: Classic black-and-white paneled soccer ball blazing with fiery golden-orange motion trails."""
    img = new_canvas((6, 12, 26), (14, 24, 46))

    # Floodlit night stadium beams in background
    img = add_polygon_glow(img, [(120, 0), (260, 0), (540, 520), (140, 520)], (185, 220, 255), alpha=55, blur=55)
    img = add_polygon_glow(img, [(1020, 0), (1160, 0), (1140, 520), (740, 520)], (185, 220, 255), alpha=55, blur=55)

    d = ImageDraw.Draw(img)
    # Dramatic curved stadium pitch horizon below
    d.ellipse([-200, 495, W + 200, H + 320], fill=(16, 78, 38, 255), outline=(195, 225, 205, 180), width=5)

    # Blazing fiery golden-orange motion trail sweeping from lower-left to upper-right!
    trail = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    td = ImageDraw.Draw(trail)
    td.polygon([(40, 560), (660, 175), (790, 455), (140, 680)], fill=(235, 72, 18, 185))
    td.polygon([(120, 530), (685, 215), (765, 425), (220, 625)], fill=(255, 165, 32, 210))
    td.polygon([(240, 490), (705, 255), (745, 390), (320, 560)], fill=(255, 242, 165, 215))
    trail = trail.filter(ImageFilter.GaussianBlur(24))
    img = Image.alpha_composite(img, trail)

    # Speed lines
    d = ImageDraw.Draw(img)
    for y_off in [-95, -45, 15, 75, 125]:
        d.line([(80, 520 + y_off), (610, 320 + y_off)], fill=(255, 225, 125, 145), width=4)

    # HERO: Classic black-and-white paneled leather soccer ball
    cx, cy, r = 745, 330, 152
    img = add_glow(img, cx, cy, 220, 220, (255, 155, 35), alpha=125, blur=55)
    d = ImageDraw.Draw(img)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(242, 244, 248, 255), outline=(28, 32, 40, 255), width=6)

    # Center black pentagon + surrounding 5 outer pentagons
    def pentagon(px, py, rad, rot=-90):
        return [(px + math.cos(math.radians(rot + i * 72)) * rad,
                 py + math.sin(math.radians(rot + i * 72)) * rad) for i in range(5)]

    center_p = pentagon(cx, cy, 52)
    d.polygon(center_p, fill=(22, 24, 30, 255))
    for i in range(5):
        ang = math.radians(-90 + i * 72)
        px = cx + math.cos(ang) * 136
        py = cy + math.sin(ang) * 136
        d.line([center_p[i], (px, py)], fill=(45, 48, 56, 255), width=4)
        # Clipped outer pentagon feel
        op = pentagon(px, py, 44, rot=-90 + i * 72 + 36)
        # Keep points inside ball radius
        clamped = []
        for x, y in op:
            dist = math.hypot(x - cx, y - cy)
            if dist > r - 4:
                x = cx + (x - cx) * (r - 4) / dist
                y = cy + (y - cy) * (r - 4) / dist
            clamped.append((x, y))
        d.polygon(clamped, fill=(24, 26, 32, 255))

    # Fiery rim highlight on ball
    d.arc([cx - r + 4, cy - r + 4, cx + r - 4, cy + r - 4], 125, 295, fill=(255, 215, 115, 220), width=8)

    # Frozen rain droplets
    rng = random.Random(27)
    for _ in range(55):
        rx, ry = rng.randint(40, W - 40), rng.randint(40, H - 40)
        d.line([(rx, ry), (rx - 10, ry + 18)], fill=(210, 232, 255, 130), width=2)

    return finalize_cinema(img, vignette_strength=165, seed=27)


def render_onepiece_hat():
    """28: Woven golden-yellow straw hat with bold crimson ribbon on wooden ship railing over starry ocean."""
    img = new_canvas((6, 12, 34), (16, 28, 62))
    # Starry night sky
    d = ImageDraw.Draw(img)
    rng = random.Random(28)
    for _ in range(110):
        sx, sy = rng.randint(20, W - 20), rng.randint(15, 360)
        sr = rng.randint(1, 3)
        d.ellipse([sx, sy, sx + sr, sy + sr], fill=(235, 244, 255, rng.randint(120, 240)))

    # Deep indigo night ocean below horizon
    d.rectangle([0, 375, W, H], fill=(10, 22, 48, 255))
    # Warm ship lantern glow from left
    img = add_glow(img, 540, 390, 440, 260, (255, 178, 72), alpha=95, blur=95)

    # Weathered wooden sailing ship railing across foreground
    d = ImageDraw.Draw(img)
    d.rectangle([0, 505, W, 565], fill=(64, 40, 24, 255), outline=(34, 20, 12, 255), width=4)
    for px in [160, 440, 840, 1120]:
        d.rectangle([px - 22, 565, px + 22, H], fill=(52, 32, 18, 255))
    d.line([(0, 514), (W, 514)], fill=(122, 82, 48, 175), width=5)

    # HERO: Monkey D. Luffy's iconic golden-yellow straw hat with bold crimson ribbon!
    img = add_shadow_ellipse(img, 640, 520, 290, 46, alpha=215, blur=24)
    hat = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hat)
    cx, cy = 640, 435

    # Wide woven straw brim
    hd.ellipse([cx - 295, cy - 18, cx + 295, cy + 106], fill=(218, 176, 62, 255), outline=(145, 106, 26, 255), width=5)
    # Concentric woven straw texture rings on brim
    for r_scale in [0.92, 0.82, 0.72]:
        hd.ellipse([cx - 295 * r_scale, cy - 18 + 62 * (1 - r_scale),
                    cx + 295 * r_scale, cy + 106 - 62 * (1 - r_scale)],
                   outline=(176, 134, 38, 145), width=3)

    # Rounded straw dome
    hd.pieslice([cx - 178, cy - 178, cx + 178, cy + 148], 180, 360, fill=(236, 194, 76, 255), outline=(156, 114, 30, 255), width=5)
    # Subtle woven straw crosshatch lines on dome
    for dy in [-125, -90, -55]:
        w_line = int(math.sqrt(max(0, 174 * 174 - dy * dy)))
        hd.line([(cx - w_line, cy + dy), (cx + w_line, cy + dy)], fill=(184, 140, 42, 115), width=3)

    # Bold crimson-red fabric ribbon band wrapping base of dome!
    hd.rectangle([cx - 178, cy - 52, cx + 178, cy + 14], fill=(198, 22, 32, 255))
    hd.ellipse([cx - 178, cy - 18, cx + 178, cy + 38], fill=(198, 22, 32, 255))
    hd.arc([cx - 176, cy - 22, cx + 176, cy + 34], 15, 165, fill=(242, 72, 74, 210), width=6)

    # Warm lantern rim highlight on left dome
    hd.arc([cx - 166, cy - 168, cx + 166, cy + 136], 195, 265, fill=(255, 240, 165, 200), width=10)

    hat = hat.rotate(-4, resample=Image.Resampling.BICUBIC, center=(cx, cy + 25))
    img = Image.alpha_composite(img, hat)

    return finalize_cinema(img, vignette_strength=165, seed=28)


# =============================================================================
# DISPATCH & MAIN
# =============================================================================

RENDERERS = {
    "clue_behzat_tea.jpg": render_behzat_tea,
    "clue_sahsiyet_cat_mask.jpg": render_sahsiyet_cat_mask,
    "clue_gibi_kuki_collar.jpg": render_gibi_kuki_collar,
    "clue_prens_crown.jpg": render_prens_crown,
    "clue_leyla_ship.jpg": render_leyla_ship,
    "clue_avrupa_pajamas.jpg": render_avrupa_pajamas,
    "clue_ezel_ring.jpg": render_ezel_ring,
    "clue_selvi_red_scarf.jpg": render_selvi_red_scarf,
    "clue_hababam_bell.jpg": render_hababam_bell,
    "clue_gora_carpet.jpg": render_gora_carpet,
    "clue_shawshank_hammer.jpg": render_shawshank_hammer,
    "clue_pulp_briefcase.jpg": render_pulp_briefcase,
    "clue_matrix_pills.jpg": render_matrix_pills,
    "clue_lotr_ring.jpg": render_lotr_ring,
    "clue_inception_totem.jpg": render_inception_totem,
    "clue_godfather_rose.jpg": render_godfather_rose,
    "clue_fightclub_soap.jpg": render_fightclub_soap,
    "clue_forrest_feather.jpg": render_forrest_feather,
    "clue_breakingbad_bell.jpg": render_breakingbad_bell,
    "clue_chernobyl_dosimeter.jpg": render_chernobyl_dosimeter,
    "clue_friends_peephole.jpg": render_friends_peephole,
    "clue_got_throne_pin.jpg": render_got_throne_pin,
    "clue_sherlock_violin.jpg": render_sherlock_violin,
    "clue_squidgame_dalgona.jpg": render_squidgame_dalgona,
    "clue_pokemon_pokeball.jpg": render_pokemon_pokeball,
    "clue_smurfs_cap.jpg": render_smurfs_cap,
    "clue_tsubasa_ball.jpg": render_tsubasa_ball,
    "clue_onepiece_hat.jpg": render_onepiece_hat,
}


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    with open(SPECS_PATH, "r", encoding="utf-8") as f:
        specs = json.load(f)

    visual_clues = specs.get("visualClues", [])
    missing = [vc["clueFileName"] for vc in visual_clues if vc["clueFileName"] not in RENDERERS]
    if missing:
        raise RuntimeError(f"Missing renderers for: {missing}")

    generated = []
    for vc in visual_clues:
        fname = vc["clueFileName"]
        out_path = os.path.join(OUT_DIR, fname)
        img = RENDERERS[fname]()
        assert img.size == (OUT_W, OUT_H), f"{fname} wrong size {img.size}"
        img.save(out_path, format="JPEG", quality=92, optimize=True, subsampling=0)
        size_kb = os.path.getsize(out_path) / 1024.0
        generated.append((fname, size_kb))
        print(f"OK {fname:30s} {OUT_W}x{OUT_H} ({size_kb:5.1f} KB)")

    print(f"\nGenerated {len(generated)}/{len(visual_clues)} visual clue JPEGs in {OUT_DIR}")


if __name__ == "__main__":
    main()
