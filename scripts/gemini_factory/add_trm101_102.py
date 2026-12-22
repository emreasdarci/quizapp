"""Creates 2D illustrated covers and registers trm_101 (Yedi Bela Hüsnü) & trm_102 (Garip)."""
from __future__ import annotations

import json
from pathlib import Path
from PIL import Image, ImageDraw


def save_cover(out_path: str, draw_fn) -> None:
    im = Image.new("RGB", (960, 540), (18, 20, 30))
    d = ImageDraw.Draw(im)
    draw_fn(d)
    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    im.resize((480, 270), Image.Resampling.LANCZOS).save(out_path, "JPEG", quality=90)


def draw_yedi_bela(d: ImageDraw.ImageDraw) -> None:
    for y in range(540):
        t = y / 540
        r = int(42 + 170 * (t ** 1.1))
        g = int(28 + 90 * (t ** 1.3))
        b = int(68 + 20 * (1 - t))
        d.line([(0, y), (960, y)], fill=(r, g, b))
    d.ellipse([360, 90, 600, 330], fill=(245, 185, 76))
    houses = [
        (0, 350, 170, 540),
        (150, 320, 320, 540),
        (310, 360, 480, 540),
        (470, 330, 650, 540),
        (630, 300, 810, 540),
        (790, 345, 960, 540),
    ]
    for x1, y1, x2, y2 in houses:
        d.polygon([(x1 - 10, y1), ((x1 + x2) // 2, y1 - 45), (x2 + 10, y1)], fill=(38, 26, 48))
        d.rectangle([x1, y1, x2, y2], fill=(26, 18, 36))
    d.ellipse([340, 255, 620, 305], fill=(15, 14, 24))
    d.rounded_rectangle([395, 175, 565, 275], radius=22, fill=(15, 14, 24))
    d.rectangle([395, 242, 565, 262], fill=(224, 92, 62))
    for i in range(9):
        cx = 405 + i * 20
        cy = 345 + int(((i - 4) ** 2) * 3.2)
        d.ellipse([cx - 9, cy - 9, cx + 9, cy + 9], fill=(245, 165, 36), outline=(120, 60, 10), width=2)


def draw_garip(d: ImageDraw.ImageDraw) -> None:
    for y in range(540):
        t = y / 540
        r = int(20 + 62 * t)
        g = int(42 + 88 * t)
        b = int(84 + 100 * t)
        d.line([(0, y), (960, y)], fill=(r, g, b))
    d.rectangle([0, 365, 960, 540], fill=(18, 38, 72))
    for i in range(6):
        y = 390 + i * 24
        d.line([(120 + i * 20, y), (840 - i * 20, y)], fill=(110, 165, 220), width=3)
    d.ellipse([365, 120, 595, 350], fill=(252, 211, 105))
    d.rounded_rectangle([290, 290, 670, 415], radius=10, fill=(110, 72, 42), outline=(60, 36, 18), width=4)
    d.ellipse([330, 260, 630, 340], fill=(248, 240, 225))
    for k in range(8):
        x0 = 260 + k * 54
        col = (20, 22, 30) if k % 2 == 0 else (245, 245, 248)
        d.polygon([(x0, 415), (x0 + 54, 415), (x0 + 74, 468), (x0 + 20, 468)], fill=col)


def main() -> int:
    save_cover("assets/images/covers/trm_101.jpg", draw_yedi_bela)
    save_cover("assets/images/covers/trm_102.jpg", draw_garip)

    pack_path = Path("assets/data/quiz_pack.json")
    pack = json.loads(pack_path.read_text(encoding="utf-8"))
    existing = {s["id"] for s in pack["shows"]}
    additions = [
        {
            "id": "trm_101",
            "type": "movie",
            "categoryId": "turkish_yesilcam_cinema",
            "collections": ["turkish_yesilcam_cinema"],
            "genres": ["comedy", "action"],
            "allCategoryKeys": ["turkish_yesilcam_cinema", "comedy", "action"],
            "year": "1982",
            "coverAsset": "assets/images/covers/trm_101.jpg",
            "title": {"tr": "Yedi Bela Hüsnü", "en": "Seven-Trouble Hüsnü (Yedi Bela Hüsnü)"},
        },
        {
            "id": "trm_102",
            "type": "movie",
            "categoryId": "turkish_yesilcam_cinema",
            "collections": ["turkish_yesilcam_cinema"],
            "genres": ["comedy", "drama"],
            "allCategoryKeys": ["turkish_yesilcam_cinema", "comedy", "drama"],
            "year": "1986",
            "coverAsset": "assets/images/covers/trm_102.jpg",
            "title": {"tr": "Garip", "en": "Garip (The Odd One)"},
        },
    ]
    added = 0
    for s in additions:
        if s["id"] not in existing:
            pack["shows"].append(s)
            added += 1
    pack_path.write_text(json.dumps(pack, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    total_shows = len(pack["shows"])
    print(f"Covers created & {added} shows added! Total shows: {total_shows}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
