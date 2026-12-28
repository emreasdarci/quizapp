#!/usr/bin/env python3
"""
QuiZapp English Instagram Seamless 3x3 Infographic Grid Generator
-----------------------------------------------------------------
Generates:
  1. store/instagram-en/master-infographic-3240x4320.png  (Full 3x3 seamless poster)
  2. store/instagram-en/posts/01..09-*.png                (9 sliced 1080x1440 3:4 posts in upload order)
  3. store/instagram-en/profile-avatar-1080x1080.png      (Circular-safe IG profile picture)
  4. store/instagram-en/preview-profile-grid.png          (Simulated EN IG dark-mode profile preview)
  5. store/instagram-en/preview-instagram-profile.html    (Interactive local preview page)
"""

import base64
import mimetypes
import os
import subprocess
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "store" / "instagram-en"
POSTS_DIR = OUT_DIR / "posts"
OUT_DIR.mkdir(parents=True, exist_ok=True)
POSTS_DIR.mkdir(parents=True, exist_ok=True)

CHROME_CANDIDATES = [
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
    os.path.expandvars(r"%LOCALAPPDATA%\Google\Chrome\Application\chrome.exe"),
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
]


def find_browser() -> str:
    for p in CHROME_CANDIDATES:
        if os.path.exists(p):
            return p
    raise RuntimeError("Headless Chrome or Edge not found.")


def data_uri(rel_path: str) -> str:
    p = ROOT / rel_path
    mime, _ = mimetypes.guess_type(str(p))
    if not mime:
        if p.suffix.lower() == ".ttf":
            mime = "font/ttf"
        elif p.suffix.lower() == ".png":
            mime = "image/png"
        else:
            mime = "application/octet-stream"
    b64 = base64.b64encode(p.read_bytes()).decode("ascii")
    return f"data:{mime};base64,{b64}"


def render_html_to_png(browser: str, html_path: Path, png_path: Path, width: int, height: int) -> None:
    cmd = [
        browser,
        "--headless=new",
        "--no-sandbox",
        "--disable-gpu",
        "--hide-scrollbars",
        "--force-device-scale-factor=1",
        "--virtual-time-budget=4000",
        f"--window-size={width},{height}",
        f"--screenshot={png_path}",
        html_path.resolve().as_uri(),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0 or not png_path.exists():
        raise RuntimeError(f"Chrome screenshot failed ({res.returncode}): {res.stderr}")
    im = Image.open(png_path)
    if im.size != (width, height):
        raise RuntimeError(f"Expected {width}x{height}, got {im.size}")


def build_master_html() -> str:
    font_barlow = data_uri("assets/fonts/barlowcondensed-BarlowCondensed-Bold.ttf")
    font_dm = data_uri("assets/fonts/dmsans-DMSans.ttf")

    logo = data_uri("assets/images/logo/quizapp_logo.png")
    cinema = data_uri("assets/images/logo/cinema.png")

    av_alex = data_uri("assets/images/avatars/av_001.jpg")
    av_bot = data_uri("assets/images/avatars/av_004.jpg")

    cov_bb = data_uri("assets/images/covers/show_001.jpg")      # Breaking Bad
    cov_int = data_uri("assets/images/covers/movie_017.jpg")    # Interstellar
    cov_dk = data_uri("assets/images/covers/movie_003.jpg")     # The Dark Knight
    cov_aot = data_uri("assets/images/covers/show_065.jpg")     # Attack on Titan
    cov_inc = data_uri("assets/images/covers/movie_013.jpg")    # Inception
    cov_mat = data_uri("assets/images/covers/movie_016.jpg")    # The Matrix
    cov_sha = data_uri("assets/images/covers/movie_001.jpg")    # Shawshank Redemption
    cov_dark = data_uri("assets/images/covers/show_101.jpg")    # Dark
    cov_pr = data_uri("assets/images/covers/tr_002.jpg")        # Prens

    sprockets_left = "".join(
        f'<rect x="16" y="{y}" width="18" height="28" rx="5" fill="rgba(255,255,255,0.065)" />'
        for y in range(28, 4300, 72)
    )
    sprockets_right = "".join(
        f'<rect x="3206" y="{y}" width="18" height="28" rx="5" fill="rgba(255,255,255,0.065)" />'
        for y in range(28, 4300, 72)
    )

    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<style>
  @font-face {{
    font-family: 'Barlow Condensed';
    src: url('{font_barlow}') format('truetype');
    font-weight: 700;
    font-style: normal;
  }}
  @font-face {{
    font-family: 'DM Sans';
    src: url('{font_dm}') format('truetype');
    font-weight: 100 900;
    font-style: normal;
  }}

  * {{ box-sizing: border-box; margin: 0; padding: 0; }}

  html, body {{
    width: 3240px;
    height: 4320px;
    overflow: hidden;
    background: #0b0a17;
    color: #f6f5fb;
    font-family: 'DM Sans', 'Segoe UI', sans-serif;
    -webkit-font-smoothing: antialiased;
  }}

  .canvas {{
    position: relative;
    width: 3240px;
    height: 4320px;
    background:
      conic-gradient(from 160deg at 1620px -80px, rgba(255,202,98,0.0) 0deg, rgba(255,202,98,0.16) 14deg, rgba(140,105,255,0.22) 20deg, rgba(255,202,98,0.16) 26deg, rgba(255,202,98,0.0) 40deg),
      radial-gradient(960px 840px at 1620px 560px, rgba(103,67,223,0.40), transparent 72%),
      radial-gradient(820px 760px at 1080px 1440px, rgba(255,202,98,0.15), transparent 68%),
      radial-gradient(880px 820px at 2160px 1440px, rgba(124,90,255,0.24), transparent 70%),
      radial-gradient(1000px 900px at 1620px 2180px, rgba(103,67,223,0.34), transparent 70%),
      radial-gradient(820px 760px at 1080px 2880px, rgba(124,90,255,0.22), transparent 68%),
      radial-gradient(880px 820px at 2160px 2880px, rgba(255,202,98,0.16), transparent 68%),
      radial-gradient(920px 780px at 2700px 3820px, rgba(103,67,223,0.38), transparent 72%),
      radial-gradient(760px 680px at 420px 3620px, rgba(31,157,126,0.16), transparent 70%),
      linear-gradient(180deg, #0b0a18 0%, #13102b 32%, #110e24 66%, #0b0a17 100%);
  }}

  .dot-grid {{
    position: absolute;
    inset: 0;
    background-image: radial-gradient(rgba(255,255,255,0.065) 1.5px, transparent 1.5px);
    background-size: 40px 40px;
    pointer-events: none;
    z-index: 1;
  }}

  .svg-master {{
    position: absolute;
    inset: 0;
    width: 3240px;
    height: 4320px;
    pointer-events: none;
    z-index: 3;
  }}

  .seam-bridge {{
    position: absolute;
    z-index: 4;
    border-radius: 22px;
    overflow: hidden;
    border: 2.5px solid rgba(255,202,98,0.42);
    box-shadow: 0 28px 60px rgba(0,0,0,0.65), 0 0 36px rgba(103,67,223,0.35);
    background: #17152a;
  }}
  .seam-bridge img {{
    width: 100%;
    height: 100%;
    object-fit: cover;
    display: block;
    filter: brightness(0.92) contrast(1.04);
  }}
  .seam-bridge::after {{
    content: "";
    position: absolute;
    inset: 0;
    background: linear-gradient(180deg, rgba(11,10,23,0.05) 35%, rgba(11,10,23,0.55) 100%);
  }}

  .tile {{
    position: absolute;
    width: 1080px;
    height: 1440px;
    z-index: 5;
    padding: 76px 78px;
    display: flex;
    flex-direction: column;
  }}
  .r1c1 {{ left: 0px;    top: 0px; }}
  .r1c2 {{ left: 1080px; top: 0px; }}
  .r1c3 {{ left: 2160px; top: 0px; }}
  .r2c1 {{ left: 0px;    top: 1440px; }}
  .r2c2 {{ left: 1080px; top: 1440px; }}
  .r2c3 {{ left: 2160px; top: 1440px; }}
  .r3c1 {{ left: 0px;    top: 2880px; }}
  .r3c2 {{ left: 1080px; top: 2880px; }}
  .r3c3 {{ left: 2160px; top: 2880px; }}

  .eyebrow {{
    display: inline-flex;
    align-items: center;
    gap: 12px;
    font-size: 24px;
    font-weight: 800;
    letter-spacing: 0.14em;
    text-transform: uppercase;
    color: #ffca62;
    background: rgba(255,202,98,0.11);
    border: 1.5px solid rgba(255,202,98,0.34);
    padding: 12px 26px;
    border-radius: 999px;
    align-self: flex-start;
  }}
  .eyebrow.center {{ align-self: center; }}

  .display-condensed {{
    font-family: 'Barlow Condensed', 'DM Sans', sans-serif;
    font-weight: 700;
    text-transform: uppercase;
    letter-spacing: 0.015em;
  }}

  .gold-grad {{
    background: linear-gradient(135deg, #fff5d6 0%, #ffca62 52%, #f59b23 100%);
    -webkit-background-clip: text;
    -webkit-text-fill-color: transparent;
  }}
  .violet-grad {{
    background: linear-gradient(135deg, #ffffff 0%, #d9ceff 50%, #9b7dff 100%);
    -webkit-background-clip: text;
    -webkit-text-fill-color: transparent;
  }}

  .glass {{
    background: linear-gradient(155deg, rgba(34,31,64,0.82) 0%, rgba(20,18,38,0.88) 100%);
    border: 1.5px solid rgba(183,167,255,0.20);
    box-shadow: 0 22px 50px rgba(0,0,0,0.45), inset 0 1px 0 rgba(255,255,255,0.08);
    border-radius: 28px;
  }}

  .step-header {{
    position: relative;
    display: flex;
    align-items: center;
    gap: 20px;
    margin-top: 10px;
    margin-bottom: 22px;
    z-index: 6;
  }}
  .step-num {{
    width: 82px;
    height: 82px;
    border-radius: 50%;
    background: linear-gradient(135deg, #ffca62 0%, #e8951e 100%);
    color: #120f24;
    font-family: 'Barlow Condensed', sans-serif;
    font-size: 46px;
    font-weight: 700;
    display: flex;
    align-items: center;
    justify-content: center;
    box-shadow: 0 0 0 10px rgba(255,202,98,0.16), 0 12px 30px rgba(255,202,98,0.34);
    flex-shrink: 0;
  }}
  .step-num.violet {{
    background: linear-gradient(135deg, #a78bfa 0%, #6743df 100%);
    color: #ffffff;
    box-shadow: 0 0 0 10px rgba(103,67,223,0.22), 0 12px 30px rgba(103,67,223,0.45);
  }}
  .step-meta {{
    display: flex;
    flex-direction: column;
    gap: 2px;
    background: rgba(13, 11, 28, 0.94);
    border: 1.5px solid rgba(167,139,250,0.26);
    border-radius: 22px;
    padding: 12px 24px 14px;
    box-shadow: 0 10px 26px rgba(0,0,0,0.42);
  }}
  .step-tag {{
    font-size: 23px;
    font-weight: 800;
    letter-spacing: 0.14em;
    text-transform: uppercase;
    color: #ffca62;
  }}
  .step-title {{
    font-size: 46px;
    font-weight: 800;
    line-height: 1.08;
    letter-spacing: -0.025em;
    color: #ffffff;
  }}

  /* Authentic QuiZapp In-Phone English UI Frame */
  .phone-frame {{
    position: relative;
    border-radius: 56px;
    padding: 15px;
    background: linear-gradient(145deg, #3c3863 0%, #1d1b33 45%, #2b2749 100%);
    box-shadow:
      0 36px 80px rgba(0,0,0,0.68),
      0 0 0 2px rgba(190,175,255,0.28),
      0 0 65px rgba(103,67,223,0.34);
    width: 452px;
  }}
  .app-screen {{
    width: 100%;
    height: 912px;
    border-radius: 42px;
    background: #10101b;
    overflow: hidden;
    display: flex;
    flex-direction: column;
    position: relative;
    color: #f6f5fb;
    border: 1px solid rgba(255,255,255,0.06);
  }}

  /* Shared mini app dock */
  .app-dock {{
    margin-top: auto;
    height: 76px;
    background: #121220;
    border-top: 1px solid rgba(255,255,255,0.08);
    display: grid;
    grid-template-columns: repeat(4, 1fr);
    align-items: center;
    padding: 0 10px;
  }}
  .dock-item {{
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 5px;
    font-size: 13px;
    font-weight: 700;
    color: #8b88a8;
  }}
  .dock-item.active {{ color: #ffca62; }}
  .dock-dot {{
    width: 6px; height: 6px; border-radius: 50%; background: #ffca62; margin-bottom: -2px;
  }}

  /* Screen 1: Discover */
  .app-pad {{ padding: 22px 20px 14px; display: flex; flex-direction: column; gap: 16px; flex: 1; }}
  .disc-top {{ display: flex; align-items: center; justify-content: space-between; }}
  .disc-user {{ display: flex; align-items: center; gap: 11px; }}
  .disc-user img {{ width: 46px; height: 46px; border-radius: 50%; object-fit: cover; border: 2px solid #6743df; }}
  .disc-user small {{ display: block; font-size: 13px; color: #9c9ab8; }}
  .disc-user strong {{ font-size: 19px; font-weight: 800; }}
  .disc-coin {{
    background: rgba(255,202,98,0.14); border: 1px solid rgba(255,202,98,0.35);
    color: #ffca62; font-size: 16px; font-weight: 800; padding: 7px 14px; border-radius: 999px;
  }}
  .feat-card {{
    position: relative;
    height: 316px;
    border-radius: 26px;
    overflow: hidden;
    border: 1.5px solid rgba(255,255,255,0.12);
  }}
  .feat-card img {{ width: 100%; height: 100%; object-fit: cover; }}
  .feat-ov {{
    position: absolute; inset: 0;
    background: linear-gradient(180deg, rgba(16,16,28,0.10) 15%, rgba(16,16,28,0.92) 86%);
    padding: 20px;
    display: flex; flex-direction: column; justify-content: flex-end; gap: 6px;
  }}
  .feat-tag {{ font-size: 13px; font-weight: 800; letter-spacing: 0.12em; color: #ffca62; }}
  .feat-title {{ font-size: 42px; font-weight: 900; line-height: 1; }}
  .feat-sub {{ font-size: 14px; color: #c8c6df; margin-bottom: 10px; }}
  .feat-cta {{
    display: flex; gap: 10px;
  }}
  .feat-play {{
    flex: 1; background: #ffca62; color: #120f24; font-size: 16px; font-weight: 900;
    padding: 14px 16px; border-radius: 16px; text-align: center;
  }}
  .feat-shuf {{
    width: 50px; background: rgba(255,255,255,0.14); border-radius: 16px;
    display: flex; align-items: center; justify-content: center; font-size: 18px;
  }}
  .quick-row {{ display: grid; grid-template-columns: repeat(3, 1fr); gap: 10px; }}
  .q-tile {{
    background: #1b1b2e; border: 1px solid rgba(255,255,255,0.08);
    border-radius: 18px; padding: 14px 8px; text-align: center;
    display: flex; flex-direction: column; align-items: center; gap: 6px;
    font-size: 13.5px; font-weight: 700; color: #e5e3f7;
  }}
  .search-bar {{
    background: #19192b; border: 1px solid rgba(255,255,255,0.09);
    border-radius: 16px; padding: 13px 16px; font-size: 15px; color: #8c89a8;
  }}
  .fav-hdr {{ display: flex; align-items: center; gap: 8px; font-size: 19px; font-weight: 800; }}
  .fav-hdr span {{ font-size: 14px; color: #9c9ab8; font-weight: 700; }}
  .fav-row {{ display: grid; grid-template-columns: 1fr 1fr 0.45fr; gap: 12px; }}
  .fav-item img {{ width: 100%; height: 112px; object-fit: cover; border-radius: 16px; display: block; }}
  .fav-item div {{ font-size: 13.5px; font-weight: 700; margin-top: 6px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }}

  /* Screen 2: Quiz Arena */
  .qz-top {{ display: flex; align-items: center; justify-content: space-between; }}
  .qz-left {{ display: flex; align-items: center; gap: 10px; font-size: 23px; font-weight: 900; }}
  .qz-left img {{ width: 34px; height: 34px; border-radius: 9px; }}
  .qz-pill {{ background: #23233a; padding: 6px 14px; border-radius: 999px; font-size: 15px; font-weight: 800; }}
  .qz-segs {{ display: grid; grid-template-columns: repeat(10, 1fr); gap: 4px; }}
  .qz-segs span {{ height: 4px; border-radius: 4px; background: #2a2a42; }}
  .qz-segs span.done {{ background: #a78bfa; }}
  .qz-vs {{ display: flex; align-items: center; justify-content: space-between; }}
  .qz-p {{ display: flex; align-items: center; gap: 9px; }}
  .qz-p img {{ width: 42px; height: 42px; border-radius: 50%; object-fit: cover; }}
  .qz-p strong {{ display: block; font-size: 15px; }}
  .qz-p span {{ font-size: 14px; color: #a78bfa; font-weight: 800; }}
  .vs-chip {{ background: #262540; padding: 6px 12px; border-radius: 999px; font-size: 13px; font-weight: 800; color: #bbb8d6; }}
  .timer-row {{ display: flex; align-items: center; gap: 10px; }}
  .timer-track {{ flex: 1; height: 7px; border-radius: 999px; background: #272740; overflow: hidden; }}
  .timer-fill {{ width: 84%; height: 100%; border-radius: 999px; background: linear-gradient(90deg, #9b7dff, #d8b4fe); }}
  .timer-row span {{ font-size: 15px; font-weight: 800; color: #d6d4ec; }}
  .q-card {{
    background: #1a192e; border: 1.5px solid rgba(167,139,250,0.22);
    border-radius: 24px; padding: 22px 20px;
  }}
  .q-cat {{ font-size: 13px; font-weight: 800; letter-spacing: 0.14em; color: #ffca62; margin-bottom: 10px; }}
  .q-txt {{ font-size: 22px; font-weight: 800; line-height: 1.32; color: #ffffff; }}
  .opts {{ display: flex; flex-direction: column; gap: 11px; }}
  .opt {{
    background: #18182a; border: 1.5px solid rgba(255,255,255,0.09);
    border-radius: 18px; padding: 13px 16px;
    display: flex; align-items: center; gap: 14px;
    font-size: 17px; font-weight: 700;
  }}
  .opt.hi {{ border-color: rgba(255,202,98,0.55); background: rgba(103,67,223,0.18); }}
  .opt b {{
    width: 34px; height: 34px; border-radius: 50%; background: rgba(103,67,223,0.28);
    color: #c4b5fd; display: flex; align-items: center; justify-content: center; font-size: 15px;
  }}
  .qz-jokers {{ display: grid; grid-template-columns: repeat(4, 1fr); gap: 8px; margin-top: auto; }}
  .qz-j {{
    background: #18182a; border: 1px solid rgba(255,255,255,0.10);
    border-radius: 16px; padding: 11px 4px; text-align: center;
    display: flex; flex-direction: column; align-items: center; gap: 4px;
  }}
  .qz-j strong {{ font-size: 13px; color: #ffffff; }}
  .qz-j small {{ font-size: 12px; font-weight: 800; color: #ffca62; }}
  .qz-bonus {{ text-align: center; font-size: 13px; color: #a7a4c2; padding-bottom: 4px; }}
  .qz-bonus b {{ color: #e2dff8; }}

  /* Screen 3: Duel & Live Rooms */
  .room-cards {{ display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }}
  .rcard {{
    position: relative; height: 148px; border-radius: 20px; overflow: hidden;
    border: 2px solid rgba(255,255,255,0.14);
  }}
  .rcard.sel {{ border-color: #ffca62; box-shadow: 0 0 22px rgba(255,202,98,0.22); }}
  .rcard img {{ width: 100%; height: 100%; object-fit: cover; }}
  .rcard-ov {{
    position: absolute; inset: 0; padding: 14px;
    background: linear-gradient(180deg, rgba(16,16,28,0.18), rgba(16,16,28,0.92));
    display: flex; flex-direction: column; justify-content: flex-end;
  }}
  .rcard-ov strong {{ font-size: 20px; font-weight: 900; }}
  .rcard-ov span {{ font-size: 13px; color: #cbc8e2; }}
  .chk {{
    position: absolute; top: 10px; right: 10px; width: 24px; height: 24px; border-radius: 50%;
    background: #ffca62; color: #120f24; font-size: 14px; font-weight: 900;
    display: flex; align-items: center; justify-content: center;
  }}
  .seg-ctrl {{
    display: grid; grid-template-columns: 1fr 1fr; border-radius: 999px;
    border: 1.5px solid rgba(255,255,255,0.16); overflow: hidden;
  }}
  .seg-ctrl div {{ padding: 11px; text-align: center; font-size: 15px; font-weight: 800; }}
  .seg-ctrl .on {{ background: #3e3e58; color: #fff; }}
  .drop-box {{
    background: #1a1a2e; border: 1px solid rgba(255,255,255,0.12);
    border-radius: 16px; padding: 15px 16px; display: flex; justify-content: space-between;
    font-size: 16px; font-weight: 700;
  }}
  .cnt-row {{ display: flex; gap: 10px; }}
  .cnt-pill {{
    width: 54px; height: 44px; border-radius: 13px; background: #1c1c30;
    border: 1px solid rgba(255,255,255,0.12); display: flex; align-items: center;
    justify-content: center; font-size: 16px; font-weight: 800;
  }}
  .cnt-pill.on {{ background: #6743df; border-color: #9b7dff; }}
  .create-btn {{
    background: linear-gradient(135deg, #7c56f5, #5b38d6);
    padding: 16px; border-radius: 999px; text-align: center;
    font-size: 17px; font-weight: 800; box-shadow: 0 10px 26px rgba(103,67,223,0.45);
  }}
  .join-link {{ text-align: center; font-size: 15px; font-weight: 700; color: #a78bfa; }}
  .bot-row {{
    margin-top: 8px; padding-top: 14px; border-top: 1px solid rgba(255,255,255,0.10);
    display: flex; justify-content: space-between; align-items: center;
    font-size: 16px; font-weight: 700; color: #d5d2eb;
  }}

  /* Callouts */
  .callout {{
    position: absolute;
    background: rgba(18,16,36,0.92);
    border: 1.5px solid rgba(255,202,98,0.48);
    border-radius: 20px;
    padding: 15px 22px;
    box-shadow: 0 16px 36px rgba(0,0,0,0.55);
    display: flex;
    align-items: center;
    gap: 12px;
    font-size: 24px;
    font-weight: 700;
    color: #ffffff;
    white-space: nowrap;
  }}
  .callout .dot {{
    width: 14px; height: 14px; border-radius: 50%;
    background: #ffca62; box-shadow: 0 0 14px #ffca62; flex-shrink: 0;
  }}
  .callout.violet {{ border-color: rgba(167,139,250,0.55); }}
  .callout.violet .dot {{ background: #a78bfa; box-shadow: 0 0 14px #a78bfa; }}

  /* ==================== ROW 1 ==================== */
  .mega-stat {{
    font-size: 215px; line-height: 0.86; margin-top: 22px;
    filter: drop-shadow(0 16px 34px rgba(255,202,98,0.22));
  }}
  .stat-sub {{
    font-size: 40px; font-weight: 800; letter-spacing: -0.02em; margin-top: 8px; color: #ffffff;
  }}
  .stat-desc {{
    font-size: 26px; color: #c2c0da; line-height: 1.4; margin-top: 10px; max-width: 840px;
  }}
  .cover-grid {{
    display: grid; grid-template-columns: 1fr 1fr; gap: 22px; margin-top: 34px;
  }}
  .cover-card {{
    position: relative; height: 274px; border-radius: 26px; overflow: hidden;
    border: 2px solid rgba(255,255,255,0.14); box-shadow: 0 20px 44px rgba(0,0,0,0.52);
  }}
  .cover-card img {{ width: 100%; height: 100%; object-fit: cover; }}
  .cover-card .cap {{
    position: absolute; left: 0; right: 0; bottom: 0;
    padding: 36px 20px 16px;
    background: linear-gradient(180deg, transparent 0%, rgba(10,9,22,0.92) 85%);
    display: flex; justify-content: space-between; align-items: flex-end;
  }}
  .cover-card .cap strong {{ font-size: 25px; font-weight: 800; color: #ffffff; }}
  .cover-card .cap span {{
    font-size: 18px; font-weight: 700; color: #ffca62;
    background: rgba(255,202,98,0.16); padding: 5px 12px; border-radius: 999px;
  }}
  .pill-cloud {{
    display: flex; flex-wrap: wrap; gap: 12px; margin-top: auto; padding-top: 24px;
  }}
  .cat-pill {{
    font-size: 22px; font-weight: 700; color: #e4e1f8;
    background: rgba(103,67,223,0.18); border: 1.5px solid rgba(167,139,250,0.34);
    padding: 11px 22px; border-radius: 999px;
  }}

  /* R1C2: Crown Jewel */
  .r1c2 {{
    align-items: center; text-align: center; padding-top: 86px; padding-bottom: 64px;
  }}
  .hero-logo-wrap {{ display: flex; flex-direction: column; align-items: center; }}
  .hero-logo {{
    width: 182px; height: 182px; border-radius: 46px;
    box-shadow: 0 0 0 12px rgba(103,67,223,0.22), 0 0 70px rgba(103,67,223,0.65), 0 24px 52px rgba(0,0,0,0.65);
  }}
  .hero-brand {{ font-size: 62px; font-weight: 900; letter-spacing: -0.035em; margin-top: 24px; }}
  .hero-headline {{
    font-size: 146px; line-height: 0.96; margin-top: 32px; letter-spacing: 0.01em;
    filter: drop-shadow(0 18px 36px rgba(0,0,0,0.55));
  }}
  .hero-sub {{
    font-size: 31px; line-height: 1.45; color: #cfcde6; max-width: 820px; margin-top: 30px;
  }}
  .hero-badges {{
    display: flex; gap: 16px; justify-content: center; flex-wrap: wrap; margin-top: 40px;
  }}
  .hero-badge {{
    font-size: 24px; font-weight: 700; color: #ffffff;
    background: rgba(29,27,54,0.86); border: 1.5px solid rgba(255,255,255,0.16);
    padding: 14px 26px; border-radius: 18px;
  }}
  .hero-badge em {{ font-style: normal; color: #ffca62; }}
  .scroll-cue {{
    margin-top: auto; display: inline-flex; align-items: center; gap: 14px;
    background: linear-gradient(135deg, #ffca62 0%, #f09c20 100%);
    color: #130f26; font-size: 26px; font-weight: 900; letter-spacing: 0.08em;
    text-transform: uppercase; padding: 18px 38px; border-radius: 999px;
    box-shadow: 0 0 0 10px rgba(255,202,98,0.16), 0 16px 36px rgba(255,202,98,0.34);
  }}

  /* R1C3 */
  .mega-stat-q {{
    font-size: 174px; line-height: 0.88; margin-top: 22px;
    filter: drop-shadow(0 16px 34px rgba(124,90,255,0.35));
  }}
  .cinema-stage {{
    position: relative; flex: 1; display: flex; align-items: center; justify-content: center; margin: 18px 0;
  }}
  .cinema-halo {{
    position: absolute; width: 560px; height: 560px; border-radius: 50%;
    background: radial-gradient(circle, rgba(124,90,255,0.44) 0%, rgba(255,202,98,0.14) 48%, transparent 72%);
  }}
  .cinema-hero {{
    position: relative; width: 590px; height: auto;
    filter: drop-shadow(0 30px 55px rgba(0,0,0,0.62)); z-index: 2;
  }}
  .mini-metrics {{ display: grid; grid-template-columns: 1fr 1fr; gap: 20px; margin-top: auto; }}
  .metric-box {{ padding: 24px 28px; display: flex; flex-direction: column; gap: 4px; }}
  .metric-box .val {{ font-size: 64px; line-height: 0.95; }}
  .metric-box .lbl {{ font-size: 24px; font-weight: 600; color: #c5c2de; }}

  /* ==================== ROW 2 ==================== */
  .phone-stage {{
    position: relative; flex: 1; display: flex; align-items: center; justify-content: center; margin-top: 8px;
  }}

  .joker-grid {{
    display: grid; grid-template-columns: 1fr 1fr; gap: 24px; margin-top: 28px; flex: 1;
  }}
  .joker-card {{
    padding: 34px 28px; display: flex; flex-direction: column; justify-content: space-between;
    position: relative; overflow: hidden;
  }}
  .joker-card::before {{
    content: ""; position: absolute; top: -40px; right: -40px; width: 150px; height: 150px;
    border-radius: 50%; background: radial-gradient(circle, rgba(124,90,255,0.28), transparent 70%);
  }}
  .joker-top {{ display: flex; align-items: center; justify-content: space-between; }}
  .joker-icon {{
    width: 82px; height: 82px; border-radius: 24px;
    background: rgba(103,67,223,0.25); border: 1.5px solid rgba(167,139,250,0.42);
    display: flex; align-items: center; justify-content: center;
  }}
  .coin-pill {{
    font-size: 22px; font-weight: 800; color: #ffca62;
    background: rgba(255,202,98,0.14); border: 1.5px solid rgba(255,202,98,0.36);
    padding: 8px 16px; border-radius: 999px;
  }}
  .joker-name {{ font-size: 38px; font-weight: 800; color: #ffffff; margin-top: 24px; letter-spacing: -0.02em; }}
  .joker-desc {{ font-size: 23px; line-height: 1.38; color: #c2bfdc; margin-top: 10px; }}
  .joker-viz {{
    margin-top: 24px; padding-top: 20px; border-top: 1px solid rgba(255,255,255,0.09);
    display: flex; align-items: center; gap: 10px;
  }}
  .jv-opt {{
    flex: 1; height: 44px; border-radius: 12px; display: flex; align-items: center;
    justify-content: center; font-size: 19px; font-weight: 800;
  }}
  .jv-opt.on {{ background: rgba(103,67,223,0.34); border: 1.5px solid rgba(167,139,250,0.62); color: #fff; }}
  .jv-opt.off {{
    background: rgba(255,255,255,0.04); border: 1.5px dashed rgba(255,255,255,0.16);
    color: rgba(255,255,255,0.28); text-decoration: line-through;
  }}
  .jv-bars {{ display: flex; align-items: flex-end; gap: 10px; width: 100%; height: 52px; }}
  .jv-bars span {{
    flex: 1; border-radius: 8px 8px 4px 4px; background: rgba(167,139,250,0.38);
    display: flex; align-items: flex-start; justify-content: center; padding-top: 4px;
    font-size: 15px; font-weight: 800; color: #fff;
  }}
  .jv-bars span.top {{ background: linear-gradient(180deg, #ffca62, #e5961c); color: #130f26; }}
  .bonus-bar {{
    margin-top: 28px; padding: 24px 28px; border-radius: 24px;
    background: linear-gradient(135deg, rgba(255,202,98,0.16), rgba(103,67,223,0.22));
    border: 1.5px solid rgba(255,202,98,0.42);
    display: flex; align-items: center; gap: 18px;
    font-size: 24px; font-weight: 700; color: #fff6dc;
  }}

  /* ==================== ROW 3 ==================== */
  .room-code-widget {{
    position: absolute; bottom: 20px; left: 50%; transform: translateX(-50%);
    width: 90%; padding: 22px 26px; border-radius: 26px;
    background: rgba(16,14,32,0.96); border: 2px solid rgba(255,202,98,0.55);
    box-shadow: 0 24px 54px rgba(0,0,0,0.72), 0 0 38px rgba(255,202,98,0.18);
    display: flex; align-items: center; justify-content: space-between;
  }}
  .room-code-widget .rc-left {{ display: flex; flex-direction: column; gap: 2px; }}
  .room-code-widget .rc-lbl {{ font-size: 19px; font-weight: 800; letter-spacing: 0.14em; color: #ffca62; }}
  .room-code-widget .rc-sub {{ font-size: 21px; color: #c7c4e0; }}
  .code-chars {{ display: flex; gap: 8px; }}
  .code-chars span {{
    width: 52px; height: 62px; border-radius: 14px;
    background: rgba(103,67,223,0.30); border: 1.5px solid rgba(167,139,250,0.55);
    display: flex; align-items: center; justify-content: center;
    font-family: 'Barlow Condensed', sans-serif; font-size: 40px; font-weight: 700; color: #ffca62;
  }}

  /* R3C2: Leagues + Native EN Leaderboard */
  .league-chart {{
    display: grid; grid-template-columns: repeat(4, 1fr); align-items: end;
    gap: 18px; height: 410px; padding: 26px 22px 22px; margin-top: 18px;
  }}
  .l-col {{
    display: flex; flex-direction: column; align-items: center; justify-content: flex-end; height: 100%; gap: 12px;
  }}
  .l-rp {{ font-size: 21px; font-weight: 800; color: #c9c6e2; }}
  .l-bar {{
    width: 100%; border-radius: 20px 20px 10px 10px;
    display: flex; flex-direction: column; align-items: center; justify-content: flex-start; padding-top: 18px;
  }}
  .l-bar.b1 {{ height: 120px; background: linear-gradient(180deg, rgba(130,126,170,0.55), rgba(50,48,80,0.65)); border: 1.5px solid rgba(190,185,220,0.28); }}
  .l-bar.b2 {{ height: 180px; background: linear-gradient(180deg, rgba(84,160,255,0.58), rgba(42,68,132,0.68)); border: 1.5px solid rgba(130,190,255,0.38); }}
  .l-bar.b3 {{ height: 245px; background: linear-gradient(180deg, rgba(139,92,246,0.78), rgba(76,43,168,0.82)); border: 1.5px solid rgba(192,165,255,0.5); }}
  .l-bar.b4 {{ height: 315px; background: linear-gradient(180deg, #ffd479 0%, #e5961c 100%); border: 2px solid #fff0c2; box-shadow: 0 0 42px rgba(255,202,98,0.42); }}
  .l-name {{ font-size: 21px; font-weight: 800; text-align: center; color: #ffffff; line-height: 1.15; }}
  .l-name.gold {{ color: #ffca62; }}

  .lb-card {{
    margin-top: 26px; flex: 1; border-radius: 34px; overflow: hidden;
    border: 2px solid rgba(180,165,255,0.28); box-shadow: 0 26px 60px rgba(0,0,0,0.62);
    background: #10101c; display: flex; flex-direction: column; position: relative;
  }}
  .lb-tabs {{
    display: grid; grid-template-columns: 1fr 1fr; border-bottom: 1.5px solid rgba(255,255,255,0.10);
  }}
  .lb-tab {{
    text-align: center; padding: 22px 0 18px; font-size: 27px; font-weight: 800; color: #8c89a8;
  }}
  .lb-tab.active {{ color: #a78bfa; border-bottom: 4px solid #6743df; }}
  .lb-rows {{ padding: 8px 34px 0; display: flex; flex-direction: column; }}
  .lb-row {{
    display: flex; align-items: center; justify-content: space-between;
    padding: 25px 0; border-bottom: 1px solid rgba(255,255,255,0.08);
  }}
  .lb-left {{ display: flex; align-items: center; gap: 24px; }}
  .lb-rank {{
    font-family: 'Barlow Condensed', sans-serif; font-size: 46px; font-weight: 700;
    width: 48px; color: #ffca62;
  }}
  .lb-rank.dim {{ color: #8f8ca8; }}
  .lb-name strong {{ display: block; font-size: 29px; font-weight: 800; color: #ffffff; }}
  .lb-name span {{ font-size: 22px; color: #9f9cbe; }}
  .lb-pts {{ font-size: 28px; font-weight: 800; color: #ffca62; }}
  .rank-fade {{
    position: absolute; left: 0; right: 0; bottom: 0; height: 112px;
    background: linear-gradient(180deg, transparent 0%, rgba(11,10,23,0.97) 72%);
    display: flex; align-items: flex-end; justify-content: center; padding-bottom: 22px;
    font-size: 24px; font-weight: 800; color: #ffca62; letter-spacing: 0.06em;
  }}

  /* R3C3: Dual-Platform Coming Soon CTA */
  .cta-hero {{ margin-top: 12px; display: flex; align-items: center; gap: 24px; }}
  .cta-logo {{
    width: 120px; height: 120px; border-radius: 32px;
    box-shadow: 0 0 0 8px rgba(103,67,223,0.22), 0 18px 40px rgba(0,0,0,0.55);
  }}
  .cta-big {{ font-size: 100px; line-height: 1.06; }}
  .trust-list {{ display: flex; flex-direction: column; gap: 20px; margin-top: 34px; }}
  .trust-item {{ padding: 26px 28px; display: flex; align-items: center; gap: 22px; }}
  .trust-ico {{
    width: 72px; height: 72px; border-radius: 22px;
    background: rgba(31,157,126,0.20); border: 1.5px solid rgba(52,211,153,0.44);
    display: flex; align-items: center; justify-content: center; flex-shrink: 0;
  }}
  .trust-ico.v {{ background: rgba(103,67,223,0.24); border-color: rgba(167,139,250,0.48); }}
  .trust-ico.g {{ background: rgba(255,202,98,0.18); border-color: rgba(255,202,98,0.46); }}
  .trust-txt strong {{ display: block; font-size: 31px; font-weight: 800; color: #ffffff; line-height: 1.15; }}
  .trust-txt span {{ display: block; font-size: 22px; color: #c2bfdc; margin-top: 4px; }}

  .store-cta-wrap {{ margin-top: auto; display: flex; flex-direction: column; gap: 16px; }}
  .coming-banner {{
    padding: 16px 28px; border-radius: 999px;
    background: linear-gradient(135deg, #ffca62 0%, #f09c20 100%);
    color: #130f26; display: flex; align-items: center; justify-content: center; gap: 14px;
    font-size: 27px; font-weight: 900; letter-spacing: 0.08em; text-transform: uppercase;
    box-shadow: 0 0 0 8px rgba(255,202,98,0.14), 0 18px 40px rgba(255,202,98,0.32);
  }}
  .store-badges {{ display: grid; grid-template-columns: 1fr 1fr; gap: 18px; }}
  .store-badge {{
    padding: 22px 24px; border-radius: 24px;
    background: linear-gradient(155deg, rgba(38,34,74,0.92) 0%, rgba(19,17,38,0.96) 100%);
    border: 1.8px solid rgba(255,202,98,0.44);
    box-shadow: 0 18px 38px rgba(0,0,0,0.48), inset 0 1px 0 rgba(255,255,255,0.10);
    display: flex; align-items: center; gap: 18px;
  }}
  .store-badge .sb-txt {{ display: flex; flex-direction: column; gap: 2px; }}
  .store-badge .sb-sub {{ font-size: 18px; font-weight: 800; letter-spacing: 0.10em; text-transform: uppercase; color: #ffca62; }}
  .store-badge .sb-name {{ font-size: 33px; font-weight: 900; color: #ffffff; letter-spacing: -0.02em; line-height: 1.05; }}
  .cta-foot {{
    margin-top: 20px; display: flex; align-items: center; justify-content: space-between;
    font-size: 25px; font-weight: 700; color: #b7b3d6; padding: 0 8px;
  }}
  .cta-foot b {{ color: #ffffff; }}

  .bottom-pills {{ display: flex; gap: 14px; justify-content: center; margin-top: 18px; flex-wrap: wrap; }}
  .mini-chip {{
    font-size: 22px; font-weight: 700; color: #e6e3fb;
    background: rgba(28,25,52,0.88); border: 1.5px solid rgba(167,139,250,0.35);
    padding: 11px 22px; border-radius: 999px;
  }}
</style>
</head>
<body>
<div class="canvas">
  <div class="dot-grid"></div>

  <!-- CONTINUOUS SEAMLESS SVG INFOGRAPHIC BACKBONE (3240 x 4320) -->
  <svg class="svg-master" viewBox="0 0 3240 4320" xmlns="http://www.w3.org/2000/svg">
    <defs>
      <linearGradient id="goldViolet" x1="0%" y1="0%" x2="100%" y2="0%">
        <stop offset="0%" stop-color="#ffca62"/>
        <stop offset="50%" stop-color="#9b7dff"/>
        <stop offset="100%" stop-color="#ffca62"/>
      </linearGradient>
      <linearGradient id="goldFade" x1="0%" y1="0%" x2="100%" y2="0%">
        <stop offset="0%" stop-color="#ffca62" stop-opacity="0.12"/>
        <stop offset="50%" stop-color="#ffca62" stop-opacity="0.95"/>
        <stop offset="100%" stop-color="#ffca62" stop-opacity="0.12"/>
      </linearGradient>
      <linearGradient id="railRow2" x1="0%" y1="0%" x2="100%" y2="0%">
        <stop offset="0%" stop-color="#ffca62"/>
        <stop offset="50%" stop-color="#a78bfa"/>
        <stop offset="100%" stop-color="#ffca62"/>
      </linearGradient>
      <linearGradient id="railRow3" x1="0%" y1="0%" x2="100%" y2="0%">
        <stop offset="0%" stop-color="#22c59b"/>
        <stop offset="50%" stop-color="#a78bfa"/>
        <stop offset="100%" stop-color="#ffca62"/>
      </linearGradient>
      <filter id="glow" x="-20%" y="-20%" width="140%" height="140%">
        <feGaussianBlur stdDeviation="10" result="blur"/>
        <feMerge>
          <feMergeNode in="blur"/>
          <feMergeNode in="SourceGraphic"/>
        </feMerge>
      </filter>
    </defs>

    <line x1="52" y1="0" x2="52" y2="4320" stroke="rgba(255,255,255,0.06)" stroke-width="2"/>
    <line x1="3188" y1="0" x2="3188" y2="4320" stroke="rgba(255,255,255,0.06)" stroke-width="2"/>
    {sprockets_left}
    {sprockets_right}

    <ellipse cx="1620" cy="680" rx="1340" ry="440" fill="none" stroke="rgba(167,139,250,0.14)" stroke-width="2.5" stroke-dasharray="14 14"/>
    <ellipse cx="1620" cy="680" rx="1080" ry="340" fill="none" stroke="rgba(255,202,98,0.12)" stroke-width="2"/>

    <path d="M 90 1230 C 660 1340, 1080 1070, 1620 1070 C 2160 1070, 2580 1340, 3150 1230"
          fill="none" stroke="url(#goldFade)" stroke-width="5" filter="url(#glow)" opacity="0.65"/>

    <path d="M 1620 1378 L 1620 1442 C 1620 1482, 1595 1488, 1540 1488 L 190 1488 C 140 1488, 119 1502, 119 1540"
          fill="none" stroke="#ffca62" stroke-width="6" filter="url(#glow)" opacity="0.82"/>
    <path d="M 1620 1378 L 1620 1442 C 1620 1482, 1595 1488, 1540 1488 L 190 1488 C 140 1488, 119 1502, 119 1540"
          fill="none" stroke="#fff6d6" stroke-width="2.2" stroke-dasharray="12 10"/>

    <line x1="119" y1="1578" x2="3130" y2="1578" stroke="url(#railRow2)" stroke-width="6" filter="url(#glow)" opacity="0.72"/>
    <line x1="119" y1="1578" x2="3130" y2="1578" stroke="rgba(255,255,255,0.55)" stroke-width="2" stroke-dasharray="10 12"/>
    <g fill="#ffca62" filter="url(#glow)">
      <polygon points="1062,1564 1086,1578 1062,1592"/>
      <polygon points="1090,1564 1114,1578 1090,1592" opacity="0.65"/>
      <polygon points="2142,1564 2166,1578 2142,1592"/>
      <polygon points="2170,1564 2194,1578 2170,1592" opacity="0.65"/>
    </g>

    <path d="M 3130 1578 C 3168 1578, 3172 1600, 3172 1650 L 3172 2815 C 3172 2862, 3148 2880, 3090 2880 L 180 2880 C 134 2880, 119 2902, 119 2948 L 119 3000"
          fill="none" stroke="url(#goldViolet)" stroke-width="6" filter="url(#glow)" opacity="0.78"/>
    <path d="M 3130 1578 C 3168 1578, 3172 1600, 3172 1650 L 3172 2815 C 3172 2862, 3148 2880, 3090 2880 L 180 2880 C 134 2880, 119 2902, 119 2948 L 119 3000"
          fill="none" stroke="#fff6d6" stroke-width="2" stroke-dasharray="12 12"/>
    <circle cx="2700" cy="2880" r="10" fill="#ffca62" filter="url(#glow)"/>
    <circle cx="2160" cy="2880" r="12" fill="#a78bfa" filter="url(#glow)"/>
    <circle cx="1620" cy="2880" r="10" fill="#ffca62" filter="url(#glow)"/>
    <circle cx="1080" cy="2880" r="12" fill="#a78bfa" filter="url(#glow)"/>
    <circle cx="540"  cy="2880" r="10" fill="#22c59b" filter="url(#glow)"/>

    <line x1="119" y1="3018" x2="2280" y2="3018" stroke="url(#railRow3)" stroke-width="6" filter="url(#glow)" opacity="0.76"/>
    <line x1="119" y1="3018" x2="2280" y2="3018" stroke="rgba(255,255,255,0.55)" stroke-width="2" stroke-dasharray="10 12"/>
    <g fill="#ffca62" filter="url(#glow)">
      <polygon points="1062,3004 1086,3018 1062,3032"/>
      <polygon points="1090,3004 1114,3018 1090,3032" opacity="0.65"/>
      <polygon points="2142,3004 2166,3018 2142,3032"/>
      <polygon points="2170,3004 2194,3018 2170,3032" opacity="0.65"/>
    </g>

    <path d="M 880 2260 Q 1080 2180 1260 2260" fill="none" stroke="rgba(255,202,98,0.25)" stroke-width="3" stroke-dasharray="8 8"/>
    <path d="M 1960 2260 Q 2160 2340 2340 2260" fill="none" stroke="rgba(167,139,250,0.30)" stroke-width="3" stroke-dasharray="8 8"/>
    <path d="M 880 3700 Q 1080 3610 1260 3700" fill="none" stroke="rgba(34,197,155,0.28)" stroke-width="3" stroke-dasharray="8 8"/>
    <path d="M 1960 3700 Q 2160 3790 2340 3700" fill="none" stroke="rgba(255,202,98,0.32)" stroke-width="3" stroke-dasharray="8 8"/>

    <g fill="#ffca62" opacity="0.72">
      <path d="M 1080 230 l 6 18 18 6 -18 6 -6 18 -6 -18 -18 -6 18 -6 z"/>
      <path d="M 2160 230 l 6 18 18 6 -18 6 -6 18 -6 -18 -18 -6 18 -6 z"/>
      <path d="M 1080 2560 l 5 14 14 5 -14 5 -5 14 -5 -14 -14 -5 14 -5 z"/>
      <path d="M 2160 2560 l 5 14 14 5 -14 5 -5 14 -5 -14 -14 -5 14 -5 z"/>
      <path d="M 1080 4120 l 5 14 14 5 -14 5 -5 14 -5 -14 -14 -5 14 -5 z"/>
      <path d="M 2160 4120 l 5 14 14 5 -14 5 -5 14 -5 -14 -14 -5 14 -5 z"/>
    </g>
  </svg>

  <!-- SEAM-BRIDGING VISUAL COVER CARDS -->
  <div class="seam-bridge" style="left: 1002px; top: 96px; width: 156px; height: 100px; transform: rotate(-7deg);">
    <img src="{cov_inc}" alt="Inception">
  </div>
  <div class="seam-bridge" style="left: 2082px; top: 96px; width: 156px; height: 100px; transform: rotate(7deg);">
    <img src="{cov_mat}" alt="The Matrix">
  </div>
  <div class="seam-bridge" style="left: 1002px; top: 1122px; width: 156px; height: 100px; transform: rotate(6deg);">
    <img src="{cov_dark}" alt="Dark">
  </div>
  <div class="seam-bridge" style="left: 2082px; top: 1122px; width: 156px; height: 100px; transform: rotate(-6deg);">
    <img src="{cov_sha}" alt="Shawshank Redemption">
  </div>

  <!-- ================= ROW 1, COL 1 (Upload #9 - Top Left) ================= -->
  <section class="tile r1c1">
    <div class="eyebrow">HUGE ARCHIVE · 16 CATEGORIES</div>
    <div class="display-condensed gold-grad mega-stat">476+</div>
    <div class="stat-sub">MOVIES, SERIES &amp; CARTOONS</div>
    <div class="stat-desc">From IMDb Top 100 classics to cult TV, world cinema, anime and nostalgic cartoons.</div>

    <div class="cover-grid">
      <div class="cover-card">
        <img src="{cov_bb}" alt="Breaking Bad">
        <div class="cap"><strong>Breaking Bad</strong><span>Cult Series</span></div>
      </div>
      <div class="cover-card">
        <img src="{cov_int}" alt="Interstellar">
        <div class="cap"><strong>Interstellar</strong><span>Sci-Fi</span></div>
      </div>
      <div class="cover-card">
        <img src="{cov_dk}" alt="The Dark Knight">
        <div class="cap"><strong>The Dark Knight</strong><span>IMDb Top 100</span></div>
      </div>
      <div class="cover-card">
        <img src="{cov_aot}" alt="Attack on Titan">
        <div class="cap"><strong>Attack on Titan</strong><span>Anime</span></div>
      </div>
    </div>

    <div class="pill-cloud">
      <span class="cat-pill">IMDb Top 100</span>
      <span class="cat-pill">World Cinema</span>
      <span class="cat-pill">K-Dramas</span>
      <span class="cat-pill">Sci-Fi &amp; Mystery</span>
      <span class="cat-pill">Retro Cartoons</span>
    </div>
  </section>

  <!-- ================= ROW 1, COL 2 (Upload #8 - Top Center Crown Jewel) ================= -->
  <section class="tile r1c2">
    <div class="hero-logo-wrap">
      <img class="hero-logo" src="{logo}" alt="QuiZapp Logo">
      <div class="hero-brand">QuiZapp</div>
    </div>

    <div class="eyebrow center" style="margin-top: 26px;">✦ MOVIE · TV · CARTOON TRIVIA ✦</div>

    <h1 class="display-condensed hero-headline">
      <span style="color:#ffffff;">REMEMBER</span><br>
      <span class="gold-grad">THE SCENE?</span>
    </h1>

    <p class="hero-sub">
      Play solo offline without signing up, or challenge friends in real-time multiplayer rooms!
    </p>

    <div class="hero-badges">
      <div class="hero-badge"><em>⚡</em> 15s Fast Rounds</div>
      <div class="hero-badge"><em>🛡️</em> No Forced Ads</div>
      <div class="hero-badge"><em>🌐</em> EN / TR</div>
    </div>

    <div class="scroll-cue">
      <span>▼</span> HOW IT WORKS <span>▼</span>
    </div>
  </section>

  <!-- ================= ROW 1, COL 3 (Upload #7 - Top Right) ================= -->
  <section class="tile r1c3" style="padding-left: 106px;">
    <div class="eyebrow">SCENES · QUOTES · LORE</div>
    <div class="display-condensed violet-grad mega-stat-q">28,500+</div>
    <div class="stat-sub">CURATED TRIVIA QUESTIONS</div>
    <div class="stat-desc">Up to 60 handcrafted scene clues, plot twists and iconic quotes per title.</div>

    <div class="cinema-stage">
      <div class="cinema-halo"></div>
      <img class="cinema-hero" src="{cinema}" alt="QuiZapp Cinema 3D">
    </div>

    <div class="mini-metrics">
      <div class="glass metric-box">
        <div class="display-condensed gold-grad val">15 SEC</div>
        <div class="lbl">Rapid-Fire Timer</div>
      </div>
      <div class="glass metric-box">
        <div class="display-condensed violet-grad val">2–12</div>
        <div class="lbl">Live Room Players</div>
      </div>
    </div>
  </section>

  <!-- ================= ROW 2, COL 1 (Upload #6 - Middle Left: Step 01) ================= -->
  <section class="tile r2c1">
    <div class="step-header">
      <div class="step-num">01</div>
      <div class="step-meta">
        <span class="step-tag">DISCOVER &amp; PIN</span>
        <h2 class="step-title">Pin Your Top 4 Favorites</h2>
      </div>
    </div>

    <div class="phone-stage">
      <div class="phone-frame" style="width: 446px; transform: rotate(-2.5deg);">
        <div class="app-screen">
          <div class="app-pad">
            <div class="disc-top">
              <div class="disc-user">
                <img src="{av_alex}" alt="Alex">
                <div><small>Welcome back</small><strong>Alex</strong></div>
              </div>
              <div class="disc-coin">🪙 50</div>
            </div>

            <div class="feat-card">
              <img src="{cov_dark}" alt="Dark">
              <div class="feat-ov">
                <div class="feat-tag">✦ FEATURED</div>
                <div class="feat-title">Dark</div>
                <div class="feat-sub">Series · 2017–2020 · 60 questions</div>
                <div class="feat-cta">
                  <div class="feat-play">▶ Start round · 10 Qs</div>
                  <div class="feat-shuf">🔀</div>
                </div>
              </div>
            </div>

            <div class="quick-row">
              <div class="q-tile"><span style="font-size:20px;color:#a78bfa;">🎮</span>Duel</div>
              <div class="q-tile"><span style="font-size:20px;color:#34d399;">⊞</span>Join code</div>
              <div class="q-tile"><span style="font-size:20px;color:#ffca62;">📅</span>Events</div>
            </div>

            <div class="search-bar">🔍 &nbsp;Search 476 titles</div>

            <div class="fav-hdr">Your Favorites <span>4</span></div>
            <div class="fav-row">
              <div class="fav-item"><img src="{cov_bb}" alt="Breaking Bad"><div>Breaking Bad</div></div>
              <div class="fav-item"><img src="{cov_dk}" alt="The Dark Knight"><div>The Dark Knight</div></div>
              <div class="fav-item"><img src="{cov_int}" alt="Interstellar"><div>Interstellar</div></div>
            </div>
          </div>
          <div class="app-dock">
            <div class="dock-item active"><span class="dock-dot"></span><span>🧭</span>Discover</div>
            <div class="dock-item"><span>🎮</span>Duel</div>
            <div class="dock-item"><span>🏆</span>Ranks</div>
            <div class="dock-item"><span>👤</span>Profile</div>
          </div>
        </div>
      </div>

      <div class="callout" style="top: 44px; right: 2px;">
        <span class="dot"></span> Instant Search · 476 Titles
      </div>
      <div class="callout violet" style="bottom: 84px; right: 2px;">
        <span class="dot"></span> 4-Title Home Showcase
      </div>
    </div>

    <div class="bottom-pills">
      <span class="mini-chip">🎬 16 Curated Collections</span>
      <span class="mini-chip">✨ 1-Tap 10-Question Rounds</span>
    </div>
  </section>

  <!-- ================= ROW 2, COL 2 (Upload #5 - Dead Center: Step 02) ================= -->
  <section class="tile r2c2">
    <div class="step-header">
      <div class="step-num violet">02</div>
      <div class="step-meta">
        <span class="step-tag">QUIZ ARENA</span>
        <h2 class="step-title">Beat the 15-Second Clock</h2>
      </div>
    </div>

    <div class="phone-stage">
      <div class="phone-frame" style="width: 452px; box-shadow: 0 36px 90px rgba(0,0,0,0.72), 0 0 0 2.5px rgba(255,202,98,0.45), 0 0 85px rgba(103,67,223,0.48);">
        <div class="app-screen">
          <div class="app-pad" style="gap:15px;">
            <div class="qz-top">
              <div class="qz-left"><img src="{logo}" alt="Q">Dark</div>
              <div class="qz-pill">1 / 10</div>
            </div>

            <div class="qz-segs">
              <span class="done"></span><span></span><span></span><span></span><span></span>
              <span></span><span></span><span></span><span></span><span></span>
            </div>

            <div class="qz-vs">
              <div class="qz-p">
                <img src="{av_alex}" alt="Alex">
                <div><strong>Alex</strong><span>0 Pts</span></div>
              </div>
              <div class="vs-chip">VS</div>
              <div class="qz-p" style="flex-direction:row-reverse;text-align:right;">
                <img src="{av_bot}" alt="Bot">
                <div><strong>Cinephile Bot</strong><span>0 Pts</span></div>
              </div>
            </div>

            <div class="timer-row">
              <div class="timer-track"><div class="timer-fill"></div></div>
              <span>15s</span>
            </div>

            <div class="q-card">
              <div class="q-cat">SCENE</div>
              <div class="q-txt">What does Jonas show Michael when he returns to the day before his father's death in Dark?</div>
            </div>

            <div class="opts">
              <div class="opt hi"><b>A</b> Farewell letter</div>
              <div class="opt"><b>B</b> Missing poster</div>
              <div class="opt"><b>C</b> Birth certificate</div>
              <div class="opt"><b>D</b> Cave map</div>
            </div>

            <div class="qz-jokers">
              <div class="qz-j"><strong>50/50</strong><small>🪙 20</small></div>
              <div class="qz-j"><strong>Double</strong><small>🪙 25</small></div>
              <div class="qz-j"><strong>Skip</strong><small>🪙 30</small></div>
              <div class="qz-j"><strong>Stats</strong><small>🪙 15</small></div>
            </div>
            <div class="qz-bonus">Low on coins? <b>🎁 Get +25 bonus coins</b></div>
          </div>
        </div>
      </div>

      <div class="callout" style="top: 102px; left: -24px;">
        <span class="dot"></span> 15s Countdown Bar
      </div>
      <div class="callout violet" style="top: 390px; right: -22px;">
        <span class="dot"></span> Scenes &amp; Quotes
      </div>
      <div class="callout" style="bottom: 72px; left: -16px;">
        <span class="dot"></span> 4 Instant Jokers
      </div>
    </div>

    <div class="bottom-pills">
      <span class="mini-chip">🔥 Streak Multipliers</span>
      <span class="mini-chip">🎯 Fast 10-Question Rounds</span>
    </div>
  </section>

  <!-- ================= ROW 2, COL 3 (Upload #4 - Middle Right: Step 03) ================= -->
  <section class="tile r2c3">
    <div class="step-header">
      <div class="step-num">03</div>
      <div class="step-meta">
        <span class="step-tag">TACTICAL JOKERS</span>
        <h2 class="step-title">4 Power-Ups to Win</h2>
      </div>
    </div>

    <div class="joker-grid">
      <div class="glass joker-card">
        <div>
          <div class="joker-top">
            <div class="joker-icon">
              <svg width="44" height="44" viewBox="0 0 24 24" fill="none" stroke="#ffca62" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">
                <rect x="3" y="3" width="18" height="18" rx="4"/>
                <line x1="8" y1="16" x2="16" y2="8"/>
                <circle cx="9" cy="9" r="1.2" fill="#ffca62"/>
                <circle cx="15" cy="15" r="1.2" fill="#ffca62"/>
              </svg>
            </div>
            <span class="coin-pill">20 Coins</span>
          </div>
          <div class="joker-name">50 / 50</div>
          <div class="joker-desc">Eliminates two wrong choices instantly to narrow your odds.</div>
        </div>
        <div class="joker-viz">
          <div class="jv-opt on">A</div>
          <div class="jv-opt off">B</div>
          <div class="jv-opt off">C</div>
          <div class="jv-opt on">D</div>
        </div>
      </div>

      <div class="glass joker-card">
        <div>
          <div class="joker-top">
            <div class="joker-icon">
              <svg width="44" height="44" viewBox="0 0 24 24" fill="none" stroke="#a78bfa" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">
                <path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/>
                <path d="M9.5 11.5a2.5 2.5 0 0 1 5 0c0 1.8-2.5 2.5-2.5 4h2.8"/>
              </svg>
            </div>
            <span class="coin-pill">25 Coins</span>
          </div>
          <div class="joker-name">Double Chance</div>
          <div class="joker-desc">Missed your first guess? Get a second shot on the same question.</div>
        </div>
        <div class="joker-viz">
          <div class="jv-opt off" style="border-color:rgba(217,72,84,0.45);color:#f87171;">Try 1 ✕</div>
          <div class="jv-opt on" style="background:rgba(31,157,126,0.28);border-color:#34d399;color:#6ee7b7;">Try 2 ✓</div>
        </div>
      </div>

      <div class="glass joker-card">
        <div>
          <div class="joker-top">
            <div class="joker-icon">
              <svg width="44" height="44" viewBox="0 0 24 24" fill="none" stroke="#22c59b" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">
                <polygon points="5 4 13 12 5 20 5 4"/>
                <polygon points="13 4 21 12 13 20 13 4"/>
              </svg>
            </div>
            <span class="coin-pill">30 Coins</span>
          </div>
          <div class="joker-name">Skip</div>
          <div class="joker-desc">Jump past a tough question without breaking your answer streak.</div>
        </div>
        <div class="joker-viz">
          <div class="jv-opt on" style="background:rgba(31,157,126,0.22);border-color:rgba(52,211,153,0.5);color:#6ee7b7;">🔥 Streak Protected ➔</div>
        </div>
      </div>

      <div class="glass joker-card">
        <div>
          <div class="joker-top">
            <div class="joker-icon">
              <svg width="44" height="44" viewBox="0 0 24 24" fill="none" stroke="#ffca62" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">
                <line x1="6" y1="20" x2="6" y2="12"/>
                <line x1="12" y1="20" x2="12" y2="5"/>
                <line x1="18" y1="20" x2="18" y2="9"/>
              </svg>
            </div>
            <span class="coin-pill">15 Coins</span>
          </div>
          <div class="joker-name">Audience Stats</div>
          <div class="joker-desc">See live player pick percentages across all four answer options.</div>
        </div>
        <div class="joker-viz">
          <div class="jv-bars">
            <span class="top" style="height:100%;">68%</span>
            <span style="height:44%;">14%</span>
            <span style="height:34%;">11%</span>
            <span style="height:26%;">7%</span>
          </div>
        </div>
      </div>
    </div>

    <div class="bonus-bar">
      <svg width="38" height="38" viewBox="0 0 24 24" fill="none" stroke="#ffca62" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" style="flex-shrink:0;">
        <polyline points="20 12 20 22 4 22 4 12"/>
        <rect x="2" y="7" width="20" height="5"/>
        <line x1="12" y1="22" x2="12" y2="7"/>
        <path d="M12 7H7.5a2.5 2.5 0 0 1 0-5C11 2 12 7 12 7z"/>
        <path d="M12 7h4.5a2.5 2.5 0 0 0 0-5C13 2 12 7 12 7z"/>
      </svg>
      <span>Optional rewarded videos for <b>+25 Bonus Coins</b> or <b>2x Round Rewards</b></span>
    </div>
  </section>

  <!-- ================= ROW 3, COL 1 (Upload #3 - Bottom Left: Step 04) ================= -->
  <section class="tile r3c1">
    <div class="step-header">
      <div class="step-num violet">04</div>
      <div class="step-meta">
        <span class="step-tag">LIVE MULTIPLAYER</span>
        <h2 class="step-title">1v1 Duels &amp; 12-Player Rooms</h2>
      </div>
    </div>

    <div class="phone-stage" style="align-items: flex-start; padding-top: 10px;">
      <div class="phone-frame" style="width: 450px; transform: rotate(2deg);">
        <div class="app-screen">
          <div class="app-pad" style="gap:18px;">
            <div class="qz-left" style="font-size:22px;"><img src="{logo}" alt="Q">Create Custom Room</div>

            <div class="room-cards">
              <div class="rcard sel">
                <img src="{cov_mat}" alt="1v1 Duel">
                <span class="chk">✓</span>
                <div class="rcard-ov"><strong>1v1 Duel</strong><span>2 players</span></div>
              </div>
              <div class="rcard">
                <img src="{cov_pr}" alt="Group Room">
                <div class="rcard-ov"><strong>Group Room</strong><span>Up to 12 players</span></div>
              </div>
            </div>

            <div style="font-size:15px;font-weight:800;color:#d6d3ec;">Content</div>
            <div class="seg-ctrl">
              <div class="on">✓ Category</div>
              <div>Movie / Show</div>
            </div>

            <div class="drop-box"><span>IMDb Top 100 Movies</span><span>▾</span></div>

            <div style="font-size:15px;font-weight:800;color:#d6d3ec;">Questions</div>
            <div class="cnt-row">
              <div class="cnt-pill">5</div>
              <div class="cnt-pill on">10</div>
              <div class="cnt-pill">15</div>
            </div>

            <div class="create-btn">📡 &nbsp;Create live room</div>
            <div class="join-link">Join with room code</div>

            <div class="bot-row"><span>🤖 &nbsp;Practice with bot</span><span>⌄</span></div>
          </div>
          <div class="app-dock">
            <div class="dock-item"><span>🧭</span>Discover</div>
            <div class="dock-item active"><span class="dock-dot"></span><span>🎮</span>Duel</div>
            <div class="dock-item"><span>🏆</span>Ranks</div>
            <div class="dock-item"><span>👤</span>Profile</div>
          </div>
        </div>
      </div>

      <div class="room-code-widget">
        <div class="rc-left">
          <span class="rc-lbl">6-CHARACTER ROOM CODE</span>
          <span class="rc-sub">Invite friends in seconds</span>
        </div>
        <div class="code-chars">
          <span>Q</span><span>Z</span><span>4</span><span>8</span><span>K</span><span>9</span>
        </div>
      </div>
    </div>

    <div class="bottom-pills">
      <span class="mini-chip">🔒 Encrypted Live Chat</span>
      <span class="mini-chip">⚡ Identical Live Questions</span>
    </div>
  </section>

  <!-- ================= ROW 3, COL 2 (Upload #2 - Bottom Center: Step 05) ================= -->
  <section class="tile r3c2">
    <div class="step-header">
      <div class="step-num">05</div>
      <div class="step-meta">
        <span class="step-tag">CINEMA LEAGUES</span>
        <h2 class="step-title">Climb From Extra to Director</h2>
      </div>
    </div>

    <div class="glass league-chart">
      <div class="l-col">
        <span class="l-rp">0 RP</span>
        <div class="l-bar b1"><span style="font-size:32px;">🎬</span></div>
        <span class="l-name">Extra</span>
      </div>
      <div class="l-col">
        <span class="l-rp">200 RP</span>
        <div class="l-bar b2"><span style="font-size:34px;">🎭</span></div>
        <span class="l-name">Supporting<br>Cast</span>
      </div>
      <div class="l-col">
        <span class="l-rp">600 RP</span>
        <div class="l-bar b3"><span style="font-size:38px;">⭐</span></div>
        <span class="l-name">Lead<br>Actor</span>
      </div>
      <div class="l-col">
        <span class="l-rp" style="color:#ffca62;">TOP</span>
        <div class="l-bar b4"><span style="font-size:46px;">🏆</span></div>
        <span class="l-name gold">Director</span>
      </div>
    </div>

    <div class="lb-card">
      <div class="lb-tabs">
        <div class="lb-tab active">Weekly</div>
        <div class="lb-tab">All-Time</div>
      </div>
      <div class="lb-rows">
        <div class="lb-row">
          <div class="lb-left">
            <span class="lb-rank">01</span>
            <div class="lb-name"><strong>CinemaLover</strong><span>Director</span></div>
          </div>
          <span class="lb-pts">526 RP</span>
        </div>
        <div class="lb-row">
          <div class="lb-left">
            <span class="lb-rank">02</span>
            <div class="lb-name"><strong>Heisenberg_99</strong><span>Director</span></div>
          </div>
          <span class="lb-pts">520 RP</span>
        </div>
        <div class="lb-row">
          <div class="lb-left">
            <span class="lb-rank">03</span>
            <div class="lb-name"><strong>BingeMaster</strong><span>Director</span></div>
          </div>
          <span class="lb-pts">492 RP</span>
        </div>
        <div class="lb-row">
          <div class="lb-left">
            <span class="lb-rank dim">04</span>
            <div class="lb-name"><strong>FilmBuff</strong><span>Director</span></div>
          </div>
          <span class="lb-pts">458 RP</span>
        </div>
      </div>
      <div class="rank-fade">WEEKLY &amp; ALL-TIME LEADERBOARDS</div>
    </div>
  </section>

  <!-- ================= ROW 3, COL 3 (Upload #1 - Bottom Right: FIRST POST / CTA) ================= -->
  <section class="tile r3c3">
    <div class="step-header">
      <div class="step-num">06</div>
      <div class="step-meta">
        <span class="step-tag" style="text-transform:none;">ANDROID &amp; iOS</span>
        <h2 class="step-title">Launching Soon</h2>
      </div>
    </div>

    <div class="cta-hero">
      <img class="cta-logo" src="{logo}" alt="QuiZapp">
      <div class="display-condensed cta-big">
        <span style="color:#ffffff;">COMING</span> <span class="gold-grad">SOON</span><br>
        <span class="violet-grad">ON BOTH STORES!</span>
      </div>
    </div>

    <div class="trust-list">
      <div class="glass trust-item">
        <div class="trust-ico v">
          <svg width="36" height="36" viewBox="0 0 24 24" fill="none" stroke="#a78bfa" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">
            <path d="M2 20h.01"/><path d="M7 20v-4"/><path d="M12 20v-8"/><path d="M17 20V8"/><path d="M22 4v16"/>
          </svg>
        </div>
        <div class="trust-txt">
          <strong>Instant Offline Solo Play</strong>
          <span>Jump straight in with zero sign-up required anywhere.</span>
        </div>
      </div>

      <div class="glass trust-item">
        <div class="trust-ico">
          <svg width="36" height="36" viewBox="0 0 24 24" fill="none" stroke="#34d399" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">
            <path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/>
            <polyline points="9 12 11 14 15 10"/>
          </svg>
        </div>
        <div class="trust-txt">
          <strong>No Forced Pop-Up Ads</strong>
          <span>Zero interruptions — only optional rewarded bonus videos.</span>
        </div>
      </div>

      <div class="glass trust-item">
        <div class="trust-ico g">
          <svg width="36" height="36" viewBox="0 0 24 24" fill="none" stroke="#ffca62" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">
            <circle cx="12" cy="12" r="10"/>
            <line x1="2" y1="12" x2="22" y2="12"/>
            <path d="M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10 15.3 15.3 0 0 1 4-10z"/>
          </svg>
        </div>
        <div class="trust-txt">
          <strong>English &amp; Turkish Support</strong>
          <span>Full bilingual question bank &amp; privacy-first encrypted chat.</span>
        </div>
      </div>
    </div>

    <div class="store-cta-wrap">
      <div class="coming-banner">
        <span>✦</span> COMING SOON · FREE TO PLAY <span>✦</span>
      </div>
      <div class="store-badges">
        <div class="store-badge">
          <svg width="44" height="44" viewBox="0 0 24 24" fill="none" style="flex-shrink:0;">
            <path d="M4.2 2.6c-.4.4-.7 1-.7 1.8v15.2c0 .8.3 1.4.7 1.8l.1.1 8.5-8.5v-.2L4.3 2.5l-.1.1z" fill="#38bdf8"/>
            <path d="M15.6 15.8l-2.8-2.8v-.2l2.8-2.8.1.1 3.4 1.9c1 .6 1 1.5 0 2l-3.4 1.9-.1-.1z" fill="#ffca62"/>
            <path d="M15.7 15.7L12.8 12.8 4.2 21.4c.3.3.9.4 1.5 0l10-5.7z" fill="#f43f5e"/>
            <path d="M15.7 10.1l-10-5.7c-.6-.4-1.2-.3-1.5 0l8.6 8.6 2.9-2.9z" fill="#34d399"/>
          </svg>
          <div class="sb-txt">
            <span class="sb-sub">SOON ON</span>
            <span class="sb-name">Google Play</span>
          </div>
        </div>
        <div class="store-badge">
          <svg width="44" height="44" viewBox="0 0 24 24" fill="#ffffff" style="flex-shrink:0;">
            <path d="M18.71 19.5c-.83 1.24-1.71 2.45-3.05 2.47-1.34.03-1.77-.79-3.29-.79-1.53 0-2 .77-3.27.82-1.31.05-2.3-1.32-3.14-2.53C4.25 17 2.94 12.45 4.7 9.39c.87-1.52 2.43-2.48 4.12-2.51 1.28-.02 2.5.87 3.29.87.78 0 2.26-1.07 3.81-.91.65.03 2.47.26 3.64 1.98-.09.06-2.17 1.28-2.15 3.81.03 3.02 2.65 4.03 2.68 4.04-.03.07-.42 1.44-1.38 2.83M15.97 6.33c.64-.78 1.08-1.86.96-2.94-.93.04-2.06.62-2.72 1.4-.58.68-1.1 1.78-.96 2.84 1.04.08 2.08-.52 2.72-1.3z"/>
          </svg>
          <div class="sb-txt">
            <span class="sb-sub">SOON ON</span>
            <span class="sb-name">App Store</span>
          </div>
        </div>
      </div>
    </div>

    <div class="cta-foot">
      <span>Web: <b>quizapp.blog</b></span>
      <span>Contact: <b>info@quizapp.blog</b></span>
    </div>
  </section>
</div>
</body>
</html>
"""


def build_avatar_html() -> str:
    logo = data_uri("assets/images/logo/quizapp_logo.png")
    return f"""<!doctype html>
<html><head><meta charset="utf-8"><style>
  * {{ margin:0; padding:0; box-sizing:border-box; }}
  html, body {{
    width: 1080px; height: 1080px; overflow: hidden;
    display: flex; align-items: center; justify-content: center;
    background:
      radial-gradient(620px 620px at 50% 44%, rgba(103,67,223,0.52), transparent 68%),
      radial-gradient(500px 500px at 78% 82%, rgba(255,202,98,0.22), transparent 65%),
      linear-gradient(145deg, #161133 0%, #0b0a17 100%);
  }}
  .ring {{
    width: 820px; height: 820px; border-radius: 50%;
    border: 6px solid rgba(255,202,98,0.45);
    display: flex; align-items: center; justify-content: center;
    box-shadow: 0 0 90px rgba(103,67,223,0.55), inset 0 0 60px rgba(103,67,223,0.25);
  }}
  img {{
    width: 580px; height: 580px; border-radius: 136px;
    box-shadow: 0 28px 70px rgba(0,0,0,0.68);
  }}
</style></head>
<body><div class="ring"><img src="{logo}" alt="QuiZapp"></div></body></html>"""


SLICE_SPECS = [
    (1, 2, 2, "01-first-post-bottom-right-coming-soon.png", "06 · Coming Soon on Google Play & App Store"),
    (2, 2, 1, "02-bottom-center-leagues.png",               "05 · Cinema Leagues"),
    (3, 2, 0, "03-bottom-left-live-rooms.png",              "04 · 1v1 Duels & 12-Player Rooms"),
    (4, 1, 2, "04-middle-right-jokers.png",                 "03 · 4 Tactical Jokers"),
    (5, 1, 1, "05-middle-center-arena.png",                 "02 · 15-Second Quiz Arena"),
    (6, 1, 0, "06-middle-left-discover.png",                "01 · Discover & Pin Favorites"),
    (7, 0, 2, "07-top-right-question-bank.png",             "28,500+ Curated Questions"),
    (8, 0, 1, "08-top-center-hero-logo.png",                "QuiZapp · Remember the Scene?"),
    (9, 0, 0, "09-last-post-top-left-476-titles.png",       "476+ Movies, Series & Cartoons"),
]


def slice_master(master_png: Path) -> None:
    im = Image.open(master_png)
    assert im.size == (3240, 4320), f"Unexpected master size {im.size}"
    for _, row, col, filename, _ in SLICE_SPECS:
        x0 = col * 1080
        y0 = row * 1440
        tile = im.crop((x0, y0, x0 + 1080, y0 + 1440))
        tile.save(POSTS_DIR / filename, format="PNG", optimize=True)


def build_profile_preview_html(for_standalone: bool = False) -> str:
    grid_order = sorted(SLICE_SPECS, key=lambda s: (s[1], s[2]))
    if for_standalone:
        avatar_src = "profile-avatar-1080x1080.png"
        tiles_html = "\n".join(
            f'<a class="tile-link" href="posts/{fn}" target="_blank" title="Upload order: #{num} — {title}">'
            f'<img src="posts/{fn}" alt="{title}">'
            f'<span class="order-badge">#{num}</span>'
            f'</a>'
            for num, _, _, fn, title in grid_order
        )
    else:
        avatar_src = (OUT_DIR / "profile-avatar-1080x1080.png").resolve().as_uri()
        tiles_html = "\n".join(
            f'<div class="tile-link"><img src="{(POSTS_DIR / fn).resolve().as_uri()}" alt="{title}"></div>'
            for _, _, _, fn, title in grid_order
        )

    toggle_js = """
    <div class="toolbar">
      <button onclick="document.body.classList.toggle('show-order')">Toggle Upload Order (#1 → #9)</button>
      <a class="dl" href="master-infographic-3240x4320.png" target="_blank">Full Infographic (3240×4320)</a>
    </div>
    """ if for_standalone else ""

    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>QuiZapp · Instagram Profile Grid Preview (EN)</title>
<style>
  * {{ box-sizing: border-box; margin: 0; padding: 0; }}
  body {{
    background: #06060b;
    color: #f5f5f7;
    font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
    display: flex;
    flex-direction: column;
    align-items: center;
    padding: { '28px 16px 48px' if for_standalone else '32px' };
  }}
  .toolbar {{
    display: flex; gap: 12px; margin-bottom: 20px; flex-wrap: wrap; justify-content: center;
  }}
  .toolbar button, .toolbar a.dl {{
    background: #6743df; color: #fff; border: 0; border-radius: 12px;
    padding: 10px 18px; font: 600 14px/1 system-ui; cursor: pointer; text-decoration: none;
  }}
  .toolbar a.dl {{ background: #26263d; border: 1px solid #3c3c5c; }}
  .phone {{
    width: { '430px' if for_standalone else '960px' };
    background: #000000;
    border-radius: { '42px' if for_standalone else '64px' };
    border: { '6px solid #222230' if for_standalone else '12px solid #242436' };
    overflow: hidden;
    box-shadow: 0 32px 90px rgba(0,0,0,0.75);
  }}
  .topbar {{
    display: flex; align-items: center; justify-content: space-between;
    padding: { '18px 20px 12px' if for_standalone else '38px 44px 24px' };
    font-weight: 800; font-size: { '19px' if for_standalone else '40px' };
  }}
  .profile-head {{
    display: flex; align-items: center;
    gap: { '22px' if for_standalone else '48px' };
    padding: { '6px 20px 14px' if for_standalone else '14px 44px 30px' };
  }}
  .avatar {{
    width: { '84px' if for_standalone else '184px' };
    height: { '84px' if for_standalone else '184px' };
    border-radius: 50%;
    padding: { '3px' if for_standalone else '6px' };
    background: linear-gradient(135deg, #ffca62, #d946ef, #6743df);
    flex-shrink: 0;
  }}
  .avatar img {{
    width: 100%; height: 100%; border-radius: 50%; display: block;
    border: { '3px solid #000' if for_standalone else '6px solid #000' };
  }}
  .stats {{ flex: 1; display: flex; justify-content: space-around; text-align: center; }}
  .stats strong {{ display: block; font-size: { '17px' if for_standalone else '38px' }; }}
  .stats span {{ font-size: { '12px' if for_standalone else '26px' }; color: #a8a8b3; }}
  .bio {{
    padding: { '0 20px 14px' if for_standalone else '0 44px 30px' };
    font-size: { '13.5px' if for_standalone else '29px' };
    line-height: 1.42;
  }}
  .bio .name {{ font-weight: 700; margin-bottom: 3px; }}
  .bio .cat {{ color: #8e8e9c; margin-bottom: 4px; }}
  .bio .link {{ color: #a78bfa; font-weight: 600; margin-top: 4px; }}
  .actions {{
    display: grid; grid-template-columns: 1fr 1fr; gap: { '8px' if for_standalone else '18px' };
    padding: { '0 20px 16px' if for_standalone else '0 44px 34px' };
  }}
  .btn {{
    text-align: center; border-radius: { '9px' if for_standalone else '18px' };
    padding: { '8px' if for_standalone else '18px' };
    font-weight: 700; font-size: { '13.5px' if for_standalone else '29px' };
  }}
  .btn.primary {{ background: #6743df; color: #fff; }}
  .btn.secondary {{ background: #262626; color: #fff; }}
  .tabs {{
    display: grid; grid-template-columns: repeat(3, 1fr);
    border-top: 1px solid #222; border-bottom: 1px solid #222; text-align: center;
  }}
  .tab {{
    padding: { '10px 0' if for_standalone else '22px 0' };
    font-size: { '13px' if for_standalone else '28px' };
    color: #888; font-weight: 600;
  }}
  .tab.active {{ color: #fff; border-bottom: { '2px solid #fff' if for_standalone else '4px solid #fff' }; }}
  .grid {{
    display: grid; grid-template-columns: repeat(3, 1fr);
    gap: { '2px' if for_standalone else '4px' }; background: #000;
  }}
  .tile-link {{ position: relative; display: block; aspect-ratio: 3 / 4; overflow: hidden; }}
  .tile-link img {{ width: 100%; height: 100%; object-fit: cover; display: block; }}
  .order-badge {{
    display: none; position: absolute; top: 8px; left: 8px;
    background: rgba(255,202,98,0.95); color: #111;
    font-weight: 900; font-size: 13px; padding: 4px 8px; border-radius: 8px;
    box-shadow: 0 4px 12px rgba(0,0,0,0.5);
  }}
  body.show-order .order-badge {{ display: inline-block; }}
</style>
</head>
<body>
  {toggle_js}
  <div class="phone">
    <div class="topbar">
      <span>quizapp.game</span>
      <span style="opacity:0.7;">•••</span>
    </div>
    <div class="profile-head">
      <div class="avatar"><img src="{avatar_src}" alt="QuiZapp"></div>
      <div class="stats">
        <div><strong>9</strong><span>posts</span></div>
        <div><strong>1.4K</strong><span>followers</span></div>
        <div><strong>12</strong><span>following</span></div>
      </div>
    </div>
    <div class="bio">
      <div class="name">QuiZapp · Movie &amp; TV Trivia</div>
      <div class="cat">Gaming · Trivia</div>
      <div>🎬 Remember the scene? 476+ titles · 28,500+ questions</div>
      <div>⚡ Play offline or in 12-player live rooms</div>
      <div>🛡️ No forced ads · Soon on Google Play &amp; App Store</div>
      <div class="link">🔗 quizapp.blog</div>
    </div>
    <div class="actions">
      <div class="btn primary">Follow</div>
      <div class="btn secondary">Message</div>
    </div>
    <div class="tabs">
      <div class="tab active">▦ Posts</div>
      <div class="tab">▶ Reels</div>
      <div class="tab">👤 Tagged</div>
    </div>
    <div class="grid">
      {tiles_html}
    </div>
  </div>
</body>
</html>"""


def main() -> None:
    browser = find_browser()
    print(f"Using browser: {browser}")

    master_html = OUT_DIR / "_master_canvas_en.html"
    master_png = OUT_DIR / "master-infographic-3240x4320.png"
    master_html.write_text(build_master_html(), encoding="utf-8")
    print("Rendering 3240x4320 English master infographic...")
    render_html_to_png(browser, master_html, master_png, 3240, 4320)

    print("Slicing 9 English Instagram posts (1080x1440)...")
    slice_master(master_png)

    avatar_html = OUT_DIR / "_avatar_canvas_en.html"
    avatar_png = OUT_DIR / "profile-avatar-1080x1080.png"
    avatar_html.write_text(build_avatar_html(), encoding="utf-8")
    print("Rendering 1080x1080 profile avatar...")
    render_html_to_png(browser, avatar_html, avatar_png, 1080, 1080)

    preview_render_html = OUT_DIR / "_preview_render_en.html"
    preview_png = OUT_DIR / "preview-profile-grid.png"
    preview_render_html.write_text(build_profile_preview_html(for_standalone=False), encoding="utf-8")
    print("Rendering English Instagram profile preview mockup...")
    render_html_to_png(browser, preview_render_html, preview_png, 1024, 2320)

    interactive_html = OUT_DIR / "preview-instagram-profile.html"
    interactive_html.write_text(build_profile_preview_html(for_standalone=True), encoding="utf-8")

    for tmp in (master_html, avatar_html, preview_render_html):
        if tmp.exists():
            tmp.unlink()

    print("\nGenerated EN files:")
    for p in sorted(OUT_DIR.rglob("*")):
        if p.is_file():
            sz = p.stat().st_size / 1024
            dim = ""
            if p.suffix.lower() == ".png":
                with Image.open(p) as im:
                    dim = f" ({im.size[0]}x{im.size[1]})"
            print(f"  {p.relative_to(ROOT)}{dim} — {sz:.1f} KB")


if __name__ == "__main__":
    main()
