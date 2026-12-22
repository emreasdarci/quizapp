from __future__ import annotations

import re
from collections import Counter
from typing import Any

from .config import (
    ALLOWED_AUDIO_TYPES,
    ALLOWED_QUESTION_TYPES,
    SLICE_SPECS,
    TOTAL_QUESTIONS_PER_SHOW,
    VISUAL_PROMPT_REQUIRED_PHRASE,
)
from .wiki_and_media import search_wikimedia_audio, search_wikimedia_image

TITLE_ASKING_PATTERNS = (
    r"hangi\s+(dizi|film|yap[ıi]m|[çc]izgi\s*film)",
    r"bu\s+(sahne|replik|g[öo]rsel|ses|m[üu]zik)\s+hangi",
    r"which\s+(show|series|movie|film|cartoon|anime)",
    r"name\s+this\s+(show|series|movie|film|cartoon)",
)


def normalize_prompt(text: str) -> str:
    return re.sub(r"[^a-z0-9çğıöşü]+", " ", text.lower()).strip()


def is_near_duplicate(a: str, b: str) -> bool:
    na = normalize_prompt(a)
    nb = normalize_prompt(b)
    if not na or not nb:
        return False
    if na == nb:
        return True
    ta = set(na.split())
    tb = set(nb.split())
    if not ta or not tb:
        return False
    overlap = len(ta & tb) / max(len(ta), len(tb))
    return overlap >= 0.80


def enrich_media_fields(question: dict[str, Any], use_wikimedia: bool = True) -> dict[str, Any]:
    """Applies strict media & null rules for text, image_clue, and audio_clue."""
    q = dict(question)
    qid = str(q["id"])
    qtype = str(q.get("questionType") or "text")

    if qtype == "text":
        q["imageAsset"] = None
        q["visualPrompt_en"] = None
        q["audioAsset"] = None
        q["audioType"] = None
        q["maxDurationSec"] = None
        q["audioProductionNote"] = None
        return q

    if qtype == "image_clue":
        prompt_en = str(q.get("visualPrompt_en") or "").strip()
        if VISUAL_PROMPT_REQUIRED_PHRASE not in prompt_en.lower():
            prompt_en = (
                f"{prompt_en}, {VISUAL_PROMPT_REQUIRED_PHRASE}"
                if prompt_en
                else f"Iconic prop from the scene, {VISUAL_PROMPT_REQUIRED_PHRASE}"
            )
        q["visualPrompt_en"] = prompt_en

        existing_img = str(q.get("imageAsset") or "").strip()
        if existing_img.startswith("https://") or existing_img.startswith("assets/"):
            q["imageAsset"] = existing_img
        else:
            found_url = search_wikimedia_image(prompt_en[:90]) if use_wikimedia else None
            q["imageAsset"] = found_url or f"assets/images/questions/{qid}.png"

        q["audioAsset"] = None
        q["audioType"] = None
        q["maxDurationSec"] = None
        q["audioProductionNote"] = None
        return q

    if qtype == "audio_clue":
        audio_type = str(q.get("audioType") or "sfx_clue").strip()
        if audio_type not in ALLOWED_AUDIO_TYPES:
            audio_type = "sfx_clue"
        q["audioType"] = audio_type

        raw_dur = q.get("maxDurationSec")
        try:
            dur = int(raw_dur)
        except (TypeError, ValueError):
            dur = 4
        q["maxDurationSec"] = max(1, min(4, dur))

        note = str(q.get("audioProductionNote") or "").strip()
        if not note:
            note = "Royalty-free 3-4s studio-recreated sound cue with no copyrighted master recording."
        q["audioProductionNote"] = note

        existing_audio = str(q.get("audioAsset") or "").strip()
        if existing_audio.startswith("https://") or existing_audio.startswith("assets/"):
            q["audioAsset"] = existing_audio
        else:
            search_term = f"{audio_type.replace('_', ' ')} {note[:60]}"
            found_url = search_wikimedia_audio(search_term) if use_wikimedia else None
            q["audioAsset"] = found_url or f"assets/audio/questions/{qid}.mp3"

        q["imageAsset"] = None
        q["visualPrompt_en"] = None
        return q

    return q


def validate_question_local(
    q: dict[str, Any],
    expected_show_id: str,
    expected_id: str | None = None,
    expected_difficulty: int | None = None,
    expected_type: str | None = None,
) -> list[str]:
    """Returns a list of deterministic validation errors for a single question."""
    errors: list[str] = []

    if expected_id and q.get("id") != expected_id:
        errors.append(f"id mismatch: expected {expected_id}, got {q.get('id')}")
    if q.get("showId") != expected_show_id:
        errors.append(f"showId mismatch: expected {expected_show_id}, got {q.get('showId')}")
    if q.get("scope") != "single_show":
        errors.append("scope must be 'single_show'")

    qtype = q.get("questionType")
    if qtype not in ALLOWED_QUESTION_TYPES:
        errors.append(f"invalid questionType: {qtype}")
    if expected_type and qtype != expected_type:
        errors.append(f"questionType mismatch: expected {expected_type}, got {qtype}")

    diff = q.get("difficulty")
    if diff not in (1, 2, 3, 4):
        errors.append(f"invalid difficulty: {diff}")
    if expected_difficulty and diff != expected_difficulty:
        errors.append(f"difficulty mismatch: expected {expected_difficulty}, got {diff}")

    q_tr = str(q.get("question_tr") or "").strip()
    q_en = str(q.get("question_en") or "").strip()
    if len(q_tr) < 12:
        errors.append("question_tr too short or empty")
    if len(q_en) < 12:
        errors.append("question_en too short or empty")

    for pat in TITLE_ASKING_PATTERNS:
        if re.search(pat, q_tr, re.IGNORECASE) or re.search(pat, q_en, re.IGNORECASE):
            errors.append("single_show question must not ask for the show/movie title")
            break

    opts_tr = q.get("options_tr")
    opts_en = q.get("options_en")
    if not isinstance(opts_tr, list) or len(opts_tr) != 4 or any(not str(x).strip() for x in opts_tr):
        errors.append("options_tr must have exactly 4 non-empty strings")
    elif len({str(x).strip().lower() for x in opts_tr}) != 4:
        errors.append("options_tr contains duplicate options")

    if not isinstance(opts_en, list) or len(opts_en) != 4 or any(not str(x).strip() for x in opts_en):
        errors.append("options_en must have exactly 4 non-empty strings")
    elif len({str(x).strip().lower() for x in opts_en}) != 4:
        errors.append("options_en contains duplicate options")

    cidx = q.get("correctIndex")
    if not isinstance(cidx, int) or isinstance(cidx, bool) or cidx not in (0, 1, 2, 3):
        errors.append("correctIndex must be an integer in 0..3")

    if not str(q.get("explanation_tr") or "").strip():
        errors.append("explanation_tr is required")
    if not str(q.get("explanation_en") or "").strip():
        errors.append("explanation_en is required")

    # Media & null rules
    if qtype == "text":
        for field in ("imageAsset", "visualPrompt_en", "audioAsset", "audioType", "maxDurationSec", "audioProductionNote"):
            if q.get(field) is not None:
                errors.append(f"text question must have {field}=null")
    elif qtype == "image_clue":
        if not str(q.get("imageAsset") or "").strip():
            errors.append("image_clue requires imageAsset")
        vprompt = str(q.get("visualPrompt_en") or "").strip()
        if VISUAL_PROMPT_REQUIRED_PHRASE not in vprompt.lower():
            errors.append(f"visualPrompt_en must include '{VISUAL_PROMPT_REQUIRED_PHRASE}'")
        for field in ("audioAsset", "audioType", "maxDurationSec", "audioProductionNote"):
            if q.get(field) is not None:
                errors.append(f"image_clue must have {field}=null")
    elif qtype == "audio_clue":
        if not str(q.get("audioAsset") or "").strip():
            errors.append("audio_clue requires audioAsset")
        if q.get("audioType") not in ALLOWED_AUDIO_TYPES:
            errors.append(f"audio_clue audioType must be in {ALLOWED_AUDIO_TYPES}")
        dur = q.get("maxDurationSec")
        if not isinstance(dur, int) or isinstance(dur, bool) or not (1 <= dur <= 4):
            errors.append("audio_clue maxDurationSec must be int in 1..4")
        if not str(q.get("audioProductionNote") or "").strip():
            errors.append("audio_clue requires audioProductionNote")
        for field in ("imageAsset", "visualPrompt_en"):
            if q.get(field) is not None:
                errors.append(f"audio_clue must have {field}=null")

    return errors


def rebalance_correct_indices(questions: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Balances correctIndex across 0,1,2,3 (10 each for 40 questions) in TR/EN lockstep."""
    rebalanced: list[dict[str, Any]] = []
    for i, raw in enumerate(questions):
        q = dict(raw)
        target_idx = i % 4
        cur_idx = int(q["correctIndex"])
        opts_tr = list(q["options_tr"])
        opts_en = list(q["options_en"])
        if cur_idx != target_idx:
            opts_tr[cur_idx], opts_tr[target_idx] = opts_tr[target_idx], opts_tr[cur_idx]
            opts_en[cur_idx], opts_en[target_idx] = opts_en[target_idx], opts_en[cur_idx]
            q["options_tr"] = opts_tr
            q["options_en"] = opts_en
            q["correctIndex"] = target_idx
        rebalanced.append(q)
    return rebalanced


def validate_full_set(questions: list[dict[str, Any]], show_id: str) -> list[str]:
    """Validates all 40 questions, quotas, uniqueness, and correctIndex balance."""
    errors: list[str] = []
    if len(questions) != TOTAL_QUESTIONS_PER_SHOW:
        errors.append(f"Expected {TOTAL_QUESTIONS_PER_SHOW} questions, got {len(questions)}")
        return errors

    expected_plan: list[tuple[str, int, str]] = []
    for s in SLICE_SPECS:
        for qid, qtype in zip(s.question_ids(show_id), s.expected_types()):
            expected_plan.append((qid, s.difficulty, qtype))

    seen_ids: set[str] = set()
    seen_tr: list[str] = []
    for q, (exp_id, exp_diff, exp_type) in zip(questions, expected_plan):
        q_errs = validate_question_local(
            q,
            expected_show_id=show_id,
            expected_id=exp_id,
            expected_difficulty=exp_diff,
            expected_type=exp_type,
        )
        for e in q_errs:
            errors.append(f"[{q.get('id')}] {e}")

        qid = str(q.get("id"))
        if qid in seen_ids:
            errors.append(f"Duplicate id: {qid}")
        seen_ids.add(qid)

        q_tr = str(q.get("question_tr") or "")
        for prev in seen_tr:
            if is_near_duplicate(q_tr, prev):
                errors.append(f"[{qid}] near-duplicate question_tr detected")
                break
        seen_tr.append(q_tr)

    counts = Counter(q.get("correctIndex") for q in questions)
    for idx in range(4):
        if counts[idx] < 8 or counts[idx] > 12:
            errors.append(f"Unbalanced correctIndex distribution: {dict(counts)}")
            break

    return errors
