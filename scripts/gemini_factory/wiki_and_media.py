from __future__ import annotations

from typing import Any
from urllib.parse import quote

import requests

USER_AGENT = "QuiZappQuestionFactory/2.0 (https://quizapp.local; contact@quizapp.local)"
COMMONS_API = "https://commons.wikimedia.org/w/api.php"
IMAGE_EXTENSIONS = (".jpg", ".jpeg", ".png", ".webp")
AUDIO_EXTENSIONS = (".ogg", ".oga", ".mp3", ".wav", ".flac")


def _get_json(url: str, params: dict[str, Any] | None = None, timeout: int = 12) -> dict[str, Any]:
    try:
        resp = requests.get(
            url,
            params=params,
            headers={"User-Agent": USER_AGENT},
            timeout=timeout,
        )
        if resp.status_code != 200:
            return {}
        return resp.json()
    except requests.RequestException:
        return {}


def _fetch_wiki_lang(lang: str, title_query: str, year: str) -> dict[str, str]:
    api = f"https://{lang}.wikipedia.org/w/api.php"
    search_query = f"{title_query} {year}".strip()
    search_data = _get_json(
        api,
        {
            "action": "query",
            "list": "search",
            "srsearch": search_query,
            "srlimit": 3,
            "format": "json",
        },
    )
    hits = search_data.get("query", {}).get("search") or []
    if not hits and year:
        search_data = _get_json(
            api,
            {
                "action": "query",
                "list": "search",
                "srsearch": title_query,
                "srlimit": 3,
                "format": "json",
            },
        )
        hits = search_data.get("query", {}).get("search") or []

    if not hits:
        return {"title": "", "summary": "", "extract": ""}

    page_title = hits[0]["title"]
    summary_data = _get_json(
        f"https://{lang}.wikipedia.org/api/rest_v1/page/summary/{quote(page_title.replace(' ', '_'))}"
    )
    extract_data = _get_json(
        api,
        {
            "action": "query",
            "prop": "extracts",
            "explaintext": 1,
            "exchars": 4500,
            "titles": page_title,
            "format": "json",
        },
    )
    pages = extract_data.get("query", {}).get("pages") or {}
    extract_text = ""
    for page in pages.values():
        if isinstance(page, dict) and page.get("extract"):
            extract_text = str(page["extract"])[:4500]
            break

    return {
        "title": page_title,
        "summary": str(summary_data.get("extract") or "")[:1200],
        "extract": extract_text,
    }


def fetch_bilingual_wikipedia_context(show: dict[str, Any]) -> dict[str, Any]:
    """Fetches verified Turkish and English Wikipedia context for any show/movie/cartoon."""
    title_obj = show.get("title") or {}
    title_tr = str(title_obj.get("tr") or show.get("titleTr") or "").strip()
    title_en = str(title_obj.get("en") or show.get("titleEn") or title_tr).strip()
    year = str(show.get("year") or "").strip()

    tr_ctx = _fetch_wiki_lang("tr", title_tr, year) if title_tr else {"title": "", "summary": "", "extract": ""}
    en_ctx = _fetch_wiki_lang("en", title_en, year) if title_en else {"title": "", "summary": "", "extract": ""}

    return {
        "showId": show["id"],
        "title_tr": title_tr,
        "title_en": title_en,
        "year": year,
        "type": show.get("type", "show"),
        "collections": show.get("collections") or [],
        "genres": show.get("genres") or [],
        "wikipedia_tr": tr_ctx,
        "wikipedia_en": en_ctx,
    }


def search_wikimedia_image(query: str) -> str | None:
    """Searches Wikimedia Commons for a usable image URL matching the visual clue."""
    clean_q = query.strip()
    if not clean_q:
        return None
    data = _get_json(
        COMMONS_API,
        {
            "action": "query",
            "generator": "search",
            "gsrnamespace": 6,
            "gsrsearch": f"{clean_q} filetype:bitmap",
            "gsrlimit": 5,
            "prop": "imageinfo",
            "iiprop": "url|mime",
            "format": "json",
        },
    )
    pages = data.get("query", {}).get("pages") or {}
    for page in pages.values():
        infos = page.get("imageinfo") or []
        for info in infos:
            url = str(info.get("url") or "")
            lower = url.lower()
            if lower.startswith("https://") and lower.endswith(IMAGE_EXTENSIONS):
                return url
    return None


def search_wikimedia_audio(query: str) -> str | None:
    """Searches Wikimedia Commons for a usable audio clue URL."""
    clean_q = query.strip()
    if not clean_q:
        return None
    data = _get_json(
        COMMONS_API,
        {
            "action": "query",
            "generator": "search",
            "gsrnamespace": 6,
            "gsrsearch": f"{clean_q} filetype:audio",
            "gsrlimit": 5,
            "prop": "imageinfo",
            "iiprop": "url|mime",
            "format": "json",
        },
    )
    pages = data.get("query", {}).get("pages") or {}
    for page in pages.values():
        infos = page.get("imageinfo") or []
        for info in infos:
            url = str(info.get("url") or "")
            lower = url.lower()
            if lower.startswith("https://") and lower.endswith(AUDIO_EXTENSIONS):
                return url
    return None
