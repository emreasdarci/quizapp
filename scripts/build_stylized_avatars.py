import json
import math
import os
import shutil
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter, ImageOps

ROOT = Path(r"d:\dizi-film-quiz")
SOURCES_PATH = ROOT / "scripts" / "swarm_avatar_sources.json"
AVATARS_META_PATH = ROOT / "assets" / "data" / "avatars.json"
OUT_DIR = ROOT / "assets" / "images" / "avatars"
TMP_DIR = ROOT / "scripts" / "_tmp_raw_avatars"

USER_AGENT = "DiziFilmQuizAvatarBuilder/1.0 (https://dizifilmquiz.local; avatars@dizifilmquiz.local) Python-urllib"


def hex_to_rgb(hex_str: str, default=(30, 41, 59)):
    try:
        s = hex_str.strip().lstrip("#")
        if len(s) == 6:
            return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16))
    except Exception:
        pass
    return default


def mix_rgb(c1, c2, t):
    return (
        int(max(0, min(255, c1[0] * (1 - t) + c2[0] * t))),
        int(max(0, min(255, c1[1] * (1 - t) + c2[1] * t))),
        int(max(0, min(255, c1[2] * (1 - t) + c2[2] * t))),
    )


def make_radial_backdrop(size: int, c1_hex: str, acc_hex: str) -> Image.Image:
    """Create a rich vibrant studio radial gradient backdrop for transparent cutouts."""
    c1 = hex_to_rgb(c1_hex, (24, 24, 48))
    acc = hex_to_rgb(acc_hex, (99, 102, 241))
    # Brighten slightly so dark cartoon outlines pop cleanly
    center_col = mix_rgb(acc, (255, 255, 255), 0.35)
    mid_col = mix_rgb(c1, acc, 0.45)
    edge_col = mix_rgb(c1, (10, 12, 24), 0.35)

    img = Image.new("RGB", (size, size), edge_col)
    px = img.load()
    cx = size * 0.5
    cy = size * 0.45
    max_r = size * 0.62
    for y in range(size):
        dy = y - cy
        for x in range(size):
            dx = x - cx
            d = math.sqrt(dx * dx + dy * dy) / max_r
            if d < 0.5:
                t = d / 0.5
                px[x, y] = mix_rgb(center_col, mid_col, t)
            else:
                t = min(1.0, (d - 0.5) / 0.5)
                px[x, y] = mix_rgb(mid_col, edge_col, t)
    return img


def download_image(url: str, dest: Path, is_wiki: bool) -> bool:
    if dest.exists() and dest.stat().st_size > 1000:
        try:
            with Image.open(dest) as im:
                im.verify()
            return True
        except Exception:
            dest.unlink(missing_ok=True)

    headers = {
        "User-Agent": USER_AGENT,
        "Accept": "image/avif,image/webp,image/apng,image/*,*/*;q=0.8",
    }
    max_attempts = 5 if is_wiki else 3
    for attempt in range(1, max_attempts + 1):
        try:
            req = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(req, timeout=25) as resp:
                data = resp.read()
            if len(data) < 500:
                raise ValueError(f"Response too small ({len(data)} bytes)")
            dest.write_bytes(data)
            with Image.open(dest) as im:
                im.verify()
            return True
        except urllib.error.HTTPError as e:
            if e.code == 429:
                retry_after = e.headers.get("Retry-After")
                wait_s = float(retry_after) if (retry_after and retry_after.isdigit()) else (2.5 * attempt)
                time.sleep(min(wait_s, 15.0))
            elif e.code >= 500:
                time.sleep(1.5 * attempt)
            else:
                print(f"  [HTTP {e.code}] {url}", file=sys.stderr)
                return False
        except Exception as e:
            if attempt == max_attempts:
                print(f"  [ERR] {url}: {e}", file=sys.stderr)
                return False
            time.sleep(1.2 * attempt)
    return False


def has_meaningful_alpha(img: Image.Image) -> bool:
    if img.mode in ("RGBA", "LA") or (img.mode == "P" and "transparency" in img.info):
        rgba = img.convert("RGBA")
        alpha = rgba.getchannel("A")
        lo, hi = alpha.getextrema()
        if lo < 220:
            # Check if at least 5% of pixels are transparent
            hist = alpha.histogram()
            transparent_px = sum(hist[:128])
            total_px = rgba.width * rgba.height
            return (transparent_px / max(1, total_px)) > 0.04
    return False


def is_grayscale_image(rgb: Image.Image) -> bool:
    small = rgb.resize((32, 32), Image.Resampling.BILINEAR)
    px = list(small.getdata())
    diffs = [max(abs(r - g), abs(g - b), abs(r - b)) for (r, g, b) in px]
    return (sum(diffs) / len(diffs)) < 10.0


def smart_square_crop_transparent(img: Image.Image, size: int, c1_hex: str, acc_hex: str) -> Image.Image:
    rgba = img.convert("RGBA")
    alpha = rgba.getchannel("A")
    # Threshold alpha to find tight bounding box
    mask = alpha.point(lambda a: 255 if a > 20 else 0)
    bbox = mask.getbbox()
    if bbox:
        rgba = rgba.crop(bbox)

    w, h = rgba.size
    # If tall full-body character sprite, focus on head + upper torso for circular avatar legibility
    if h > w * 1.45:
        crop_h = int(min(h, w * 1.25))
        rgba = rgba.crop((0, 0, w, crop_h))
        w, h = rgba.size

    # Fit inside target size with pleasant margin (80% of canvas) so circular crop never clips ears/hats
    canvas = make_radial_backdrop(size, c1_hex, acc_hex).convert("RGBA")
    pad = int(size * 0.10)
    avail = size - 2 * pad
    scale = min(avail / max(1, w), avail / max(1, h))
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    resized = rgba.resize((nw, nh), Image.Resampling.LANCZOS)

    # Subtle drop shadow behind cutout for depth
    shadow = Image.new("RGBA", (nw, nh), (10, 10, 20, 0))
    shadow.putalpha(resized.getchannel("A").point(lambda a: int(a * 0.35)))
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=4))

    ox = (size - nw) // 2
    oy = (size - nh) // 2 + int(size * 0.01)
    canvas.alpha_composite(shadow, (ox, min(size - nh, oy + 4)))
    canvas.alpha_composite(resized, (ox, oy))
    return canvas.convert("RGB")


def find_solid_bg_bbox(rgb: Image.Image):
    """Detect if image has a uniform bright/white or solid color backdrop and return subject bbox."""
    w, h = rgb.size
    corners = [
        rgb.getpixel((2, 2)),
        rgb.getpixel((w - 3, 2)),
        rgb.getpixel((2, h - 3)),
        rgb.getpixel((w - 3, h - 3)),
    ]
    # Check if at least 3 corners are very similar
    ref = corners[0]
    similar = sum(
        1 for c in corners if abs(c[0] - ref[0]) + abs(c[1] - ref[1]) + abs(c[2] - ref[2]) < 36
    )
    if similar < 3:
        return None

    # Compute diff image from background color
    bg = Image.new("RGB", (w, h), ref)
    diff = ImageChops.difference(rgb, bg).convert("L")
    mask = diff.point(lambda v: 255 if v > 22 else 0)
    bbox = mask.getbbox()
    if not bbox:
        return None
    bw = bbox[2] - bbox[0]
    bh = bbox[3] - bbox[1]
    # Only treat as isolated cutout on solid bg if it doesn't already touch all 4 edges
    if bw < w * 0.92 or bh < h * 0.92:
        return bbox, ref
    return None


def smart_square_crop_opaque(rgb: Image.Image, size: int, is_cartoon: bool, av_id: str = "") -> Image.Image:
    w, h = rgb.size

    # Targeted framing overrides for specific portraits whose raw face sits lower/closer
    if av_id == "av_001" and h > w:
        # Haluk Bilginer (Agah Beyoglu): face sits slightly lower in vertical portrait
        side = w
        y0 = int((h - side) * 0.48)
        return rgb.crop((0, y0, side, y0 + side)).resize((size, size), Image.Resampling.LANCZOS)
    if av_id == "av_007" and h > w:
        # Ali Atay (Mecnun Cinar): center face vertically
        side = w
        y0 = int((h - side) * 0.48)
        return rgb.crop((0, y0, side, y0 + side)).resize((size, size), Image.Resampling.LANCZOS)
    if av_id == "av_002" and w == h:
        # Giray Altinok (Prens): slight face-centered zoom (1.22x) for stronger circular avatar presence
        side = int(w * 0.80)
        x0 = (w - side) // 2
        y0 = int((h - side) * 0.12)
        return rgb.crop((x0, y0, x0 + side, y0 + side)).resize((size, size), Image.Resampling.LANCZOS)

    # Handle cartoons/illustrations on solid white/flat background
    if is_cartoon:
        res = find_solid_bg_bbox(rgb)
        if res is not None:
            bbox, bg_col = res
            x0, y0, x1, y1 = bbox
            bw, bh = x1 - x0, y1 - y0
            # If tall full-body cartoon on white, focus on upper ~1.25*width (head + shoulders)
            if bh > bw * 1.45:
                y1 = min(y1, y0 + int(bw * 1.25))
                bh = y1 - y0
            # Make a square around the subject with 10% breathing room
            side = int(max(bw, bh) * 1.14)
            cx = (x0 + x1) // 2
            cy = (y0 + y1) // 2
            sx0 = cx - side // 2
            sy0 = cy - side // 2
            # Create padded square with bg_col so nothing gets awkwardly clipped
            sq = Image.new("RGB", (side, side), bg_col)
            # Intersection with source image
            ix0 = max(0, sx0)
            iy0 = max(0, sy0)
            ix1 = min(w, sx0 + side)
            iy1 = min(h, sy0 + side)
            if ix1 > ix0 and iy1 > iy0:
                crop = rgb.crop((ix0, iy0, ix1, iy1))
                sq.paste(crop, (ix0 - sx0, iy0 - sy0))
            return sq.resize((size, size), Image.Resampling.LANCZOS)

    # Standard photo / scene framing: square cover-crop biased toward face/head
    if h >= w:
        side = w
        aspect = h / max(1, w)
        # Tall full-body photo -> bias strongly toward top (head/shoulders)
        if aspect > 1.75:
            top_ratio = 0.06
        elif aspect > 1.35:
            top_ratio = 0.14
        else:
            top_ratio = 0.22
        y0 = int((h - side) * top_ratio)
        crop = rgb.crop((0, y0, side, y0 + side))
    else:
        side = h
        # For wide landscape photos, pick horizontal window with highest edge+skin activity
        # but biased gently toward center so we don't jump to noisy backgrounds
        if w > h * 1.3:
            small_h = 64
            small_w = max(small_h, int(w * (small_h / h)))
            sm = rgb.resize((small_w, small_h), Image.Resampling.BILINEAR)
            edges = sm.convert("L").filter(ImageFilter.FIND_EDGES)
            epx = edges.load()
            best_x = (small_w - small_h) // 2
            best_score = -1.0
            center_x = (small_w - small_h) / 2.0
            for cand_x in range(0, small_w - small_h + 1, 2):
                score = 0.0
                # Focus on upper-middle portrait zone (y: 12%..65%)
                for y in range(int(small_h * 0.12), int(small_h * 0.68)):
                    for x in range(cand_x + int(small_h * 0.15), cand_x + int(small_h * 0.85)):
                        score += epx[x, y]
                # Mild center prior (up to +20%)
                dist = abs(cand_x - center_x) / max(1.0, center_x)
                score *= (1.0 - 0.18 * dist)
                if score > best_score:
                    best_score = score
                    best_x = cand_x
            x0 = int(best_x * (w / small_w))
            x0 = max(0, min(w - side, x0))
        else:
            x0 = (w - side) // 2
        crop = rgb.crop((x0, 0, x0 + side, side))

    return crop.resize((size, size), Image.Resampling.LANCZOS)


def apply_cel_shaded_portrait(img: Image.Image, is_cartoon: bool, acc_hex: str) -> Image.Image:
    """
    Apply a crisp 256x256 cel-shaded animation/illustration portrait filter.
    - For photos: painterly smoothing + vibrance + gentle cel quantization + clean ink outlines.
    - For cartoons/anime: preserve original crisp artwork, boost vibrance/sharpness cleanly.
    """
    w, h = img.size
    gray_mode = is_grayscale_image(img)

    if is_cartoon:
        # Cartoons/anime are already cel-shaded; keep crisp & vibrant without muddying line art
        out = ImageEnhance.Color(img).enhance(1.18 if not gray_mode else 1.0)
        out = ImageEnhance.Contrast(out).enhance(1.08)
        out = ImageEnhance.Sharpness(out).enhance(1.22)
        return add_subtle_avatar_finish(out, acc_hex)

    # 1) Edge-preserving painterly smooth (blend MedianFilter + original so eyes stay sharp)
    med = img.filter(ImageFilter.MedianFilter(size=3))
    smooth = Image.blend(img, med, 0.62)
    smooth = smooth.filter(ImageFilter.SMOOTH_MORE)
    base = Image.blend(img, smooth, 0.58)

    # 2) Vibrant color & contrast boost (preserve clean monochrome for B&W classics)
    if not gray_mode:
        base = ImageEnhance.Color(base).enhance(1.30)
    else:
        # Subtle warm cinematic tint for classic B&W portraits (Mahmut Hoca, İnek Şaban, etc.)
        base = ImageEnhance.Contrast(base).enhance(1.12)
    base = ImageEnhance.Contrast(base).enhance(1.10)
    base = ImageEnhance.Brightness(base).enhance(1.03)

    # 3) Soft cel-shading quantization (blended so skin tones look illustrated, not blotchy)
    step = 26
    quant = base.point(lambda v: min(255, int(round(v / step) * step)))
    cel = Image.blend(base, quant, 0.42)

    # 4) Clean animated ink outlines via Sobel-like edge magnitude on smoothed luminance
    lum = smooth.convert("L")
    # Horizontal and vertical Sobel kernels
    gx = lum.filter(ImageFilter.Kernel((3, 3), [-1, 0, 1, -2, 0, 2, -1, 0, 1], scale=1, offset=128))
    gy = lum.filter(ImageFilter.Kernel((3, 3), [-1, -2, -1, 0, 0, 0, 1, 2, 1], scale=1, offset=128))

    gx_px = gx.load()
    gy_px = gy.load()
    cel_px = cel.load()
    out = cel.copy()
    out_px = out.load()

    ink_r, ink_g, ink_b = (24, 20, 38)
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            mag = abs(gx_px[x, y] - 128) + abs(gy_px[x, y] - 128)
            if mag > 76:
                # Smoothly ramp crisp graphic-novel ink lines without over-darkening faces
                strength = min(0.48, (mag - 76) / 135.0)
                r, g, b = cel_px[x, y]
                out_px[x, y] = (
                    int(r * (1 - strength) + ink_r * strength),
                    int(g * (1 - strength) + ink_g * strength),
                    int(b * (1 - strength) + ink_b * strength),
                )

    out = ImageEnhance.Sharpness(out).enhance(1.12)
    return add_subtle_avatar_finish(out, acc_hex)


def add_subtle_avatar_finish(img: Image.Image, acc_hex: str) -> Image.Image:
    """Add a very subtle circular-avatar friendly vignette so subjects pop in round frames."""
    w, h = img.size
    acc = hex_to_rgb(acc_hex, (99, 102, 241))
    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = overlay.load()
    cx, cy = w * 0.5, h * 0.5
    max_r = w * 0.5
    for y in range(h):
        dy = y - cy
        for x in range(w):
            dx = x - cx
            r = math.sqrt(dx * dx + dy * dy) / max_r
            if r > 0.84:
                # Gentle dark+accent rim outside the main circular face zone
                t = min(1.0, (r - 0.84) / 0.35)
                a = int(t * 70)
                px[x, y] = (acc[0] // 4, acc[1] // 4, acc[2] // 4, a)
    combined = Image.alpha_composite(img.convert("RGBA"), overlay)
    return combined.convert("RGB")


def craft_fallback_avatar(entry: dict, meta: dict, size: int = 256) -> Image.Image:
    """High-recognition stylized fallback portrait if any URL ever fails."""
    c1 = meta.get("c1", "#1E1B4B")
    acc = meta.get("acc", "#F59E0B")
    img = make_radial_backdrop(size, c1, acc)
    draw = ImageDraw.Draw(img)
    acc_rgb = hex_to_rgb(acc, (245, 158, 11))
    # Stylized silhouette bust + glowing ring
    draw.ellipse([20, 20, size - 20, size - 20], outline=acc_rgb, width=6)
    draw.ellipse([86, 56, 170, 140], fill=(245, 240, 235), outline=(22, 18, 36), width=5)
    draw.pieslice([44, 148, 212, 290], start=180, end=360, fill=acc_rgb, outline=(22, 18, 36), width=5)
    return img


def main():
    sources = json.loads(SOURCES_PATH.read_text(encoding="utf-8"))
    meta_list = json.loads(AVATARS_META_PATH.read_text(encoding="utf-8"))
    meta_by_id = {m["id"]: m for m in meta_list}

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    TMP_DIR.mkdir(parents=True, exist_ok=True)

    downloaded = 0
    stylized = 0
    fallbacks = []
    failed_urls = []

    total = len(sources)
    print(f"Processing {total} character avatars...")

    for idx, entry in enumerate(sources, 1):
        av_id = entry["id"]
        name = entry["name"]
        group = entry.get("group", "foreign")
        url = entry.get("imageUrl", "")
        meta = meta_by_id.get(av_id, {})
        c1_hex = meta.get("c1", "#1E1B4B")
        acc_hex = meta.get("acc", "#F59E0B")
        is_cartoon = (group == "cartoon") or ("anilist" in entry.get("source", ""))

        is_wiki = ("wikimedia.org" in url) or ("wikipedia.org" in url)
        raw_path = TMP_DIR / f"{av_id}.img"
        out_path = OUT_DIR / f"{av_id}.jpg"

        ok = False
        was_cached = raw_path.exists() and raw_path.stat().st_size > 1000
        if url:
            ok = download_image(url, raw_path, is_wiki=is_wiki)
            # Polite pacing for Wikimedia to avoid 429 rate-limits (only when fetched from network)
            if not was_cached:
                if is_wiki:
                    time.sleep(0.45)
                else:
                    time.sleep(0.08)

        if ok:
            downloaded += 1
            try:
                with Image.open(raw_path) as raw_im:
                    # Handle animated GIFs by taking first frame
                    if getattr(raw_im, "is_animated", False):
                        raw_im.seek(0)
                    raw_im = ImageOps.exif_transpose(raw_im)
                    if has_meaningful_alpha(raw_im):
                        sq = smart_square_crop_transparent(raw_im, 256, c1_hex, acc_hex)
                    else:
                        sq = smart_square_crop_opaque(raw_im.convert("RGB"), 256, is_cartoon=is_cartoon, av_id=av_id)
                    final_im = apply_cel_shaded_portrait(sq, is_cartoon=is_cartoon, acc_hex=acc_hex)
                    final_im.save(out_path, format="JPEG", quality=92, optimize=True)
                    stylized += 1
            except Exception as e:
                print(f"  [STYLIZE ERR] {av_id} ({name}): {e}", file=sys.stderr)
                fb = craft_fallback_avatar(entry, meta, 256)
                fb.save(out_path, format="JPEG", quality=92, optimize=True)
                fallbacks.append(av_id)
                failed_urls.append((av_id, name, url, str(e)))
        else:
            fb = craft_fallback_avatar(entry, meta, 256)
            fb.save(out_path, format="JPEG", quality=92, optimize=True)
            fallbacks.append(av_id)
            failed_urls.append((av_id, name, url, "download_failed"))

        if idx % 20 == 0 or idx == total:
            print(f"  Progress: {idx}/{total} (downloaded={downloaded}, stylized={stylized}, fallbacks={len(fallbacks)})")

    print(f"\nDONE: total={total}, downloaded={downloaded}, stylized={stylized}, fallbacks={len(fallbacks)}")
    if failed_urls:
        print("Failed/Fallback items:")
        for item in failed_urls:
            print(" ", item)


if __name__ == "__main__":
    main()
