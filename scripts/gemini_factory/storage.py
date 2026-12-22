from __future__ import annotations

import json
import shutil
from pathlib import Path
from typing import Any

from .config import DEEP_QUESTIONS_DIR, QUIZ_PACK_PATH


def load_quiz_pack(pack_path: Path = QUIZ_PACK_PATH) -> dict[str, Any]:
    with pack_path.open("r", encoding="utf-8") as f:
        return json.load(f)


def scan_catalog(pack_path: Path = QUIZ_PACK_PATH) -> list[dict[str, Any]]:
    """Automatically scans all shows, movies, and cartoons in the app catalog."""
    pack = load_quiz_pack(pack_path)
    return list(pack.get("shows") or [])


def purge_show_data(
    show_id: str,
    pack_path: Path = QUIZ_PACK_PATH,
    deep_dir: Path = DEEP_QUESTIONS_DIR,
) -> dict[str, int]:
    """Deletes all old/existing questions, secrets, and media refs for `show_id`."""
    removed_deep_files = 0
    deep_json = deep_dir / f"{show_id}.json"
    deep_folder = deep_dir / show_id
    if deep_json.exists():
        deep_json.unlink()
        removed_deep_files += 1
    if deep_folder.exists() and deep_folder.is_dir():
        shutil.rmtree(deep_folder)
        removed_deep_files += 1

    pack = load_quiz_pack(pack_path)
    old_questions = pack.get("questions") or []
    old_secrets = pack.get("question_secrets") or []

    removed_q_ids = {
        str(q.get("id"))
        for q in old_questions
        if q.get("showId") == show_id
    }

    pack["questions"] = [q for q in old_questions if q.get("showId") != show_id]
    pack["question_secrets"] = [
        s for s in old_secrets if str(s.get("questionId")) not in removed_q_ids
    ]

    _atomic_write_json(pack_path, pack, minify=True)

    return {
        "removed_pack_questions": len(removed_q_ids),
        "removed_deep_artifacts": removed_deep_files,
    }


def _to_client_question(show: dict[str, Any], q: dict[str, Any]) -> dict[str, Any]:
    """Converts canonical deep question into client-safe `quiz_pack.json` format (NO correctIndex)."""
    qtype = str(q["questionType"])
    client_qtype = "visual_clue" if qtype == "image_clue" else qtype
    return {
        "id": q["id"],
        "categoryId": show.get("categoryId") or (show.get("collections") or ["general"])[0],
        "showId": show["id"],
        "allCategoryKeys": show.get("allCategoryKeys") or list(
            dict.fromkeys((show.get("collections") or []) + (show.get("genres") or []))
        ),
        "difficulty": q["difficulty"],
        "questionType": client_qtype,
        "text": {
            "tr": q["question_tr"],
            "en": q["question_en"],
        },
        "options": [
            {"tr": tr_opt, "en": en_opt}
            for tr_opt, en_opt in zip(q["options_tr"], q["options_en"])
        ],
        "explanation": {
            "tr": q["explanation_tr"],
            "en": q["explanation_en"],
        },
        "imageAsset": q["imageAsset"],
        "visualPrompt_en": q["visualPrompt_en"],
        "audioAsset": q["audioAsset"],
        "audioType": q["audioType"],
        "maxDurationSec": q["maxDurationSec"],
        "audioProductionNote": q["audioProductionNote"],
    }


def save_and_verify_show_questions(
    show: dict[str, Any],
    approved_questions: list[dict[str, Any]],
    pack_path: Path = QUIZ_PACK_PATH,
    deep_dir: Path = DEEP_QUESTIONS_DIR,
) -> dict[str, Any]:
    """Writes canonical deep JSON + merges client-safe questions & secrets into quiz_pack.json, then verifies."""
    show_id = str(show["id"])
    deep_dir.mkdir(parents=True, exist_ok=True)
    deep_json = deep_dir / f"{show_id}.json"
    _atomic_write_json(deep_json, approved_questions, minify=False)

    pack = load_quiz_pack(pack_path)
    existing_questions = [q for q in (pack.get("questions") or []) if q.get("showId") != show_id]
    new_ids = {str(q["id"]) for q in approved_questions}
    existing_secrets = [
        s for s in (pack.get("question_secrets") or []) if str(s.get("questionId")) not in new_ids
    ]

    client_questions = [_to_client_question(show, q) for q in approved_questions]
    new_secrets = [
        {"questionId": q["id"], "correctIndex": int(q["correctIndex"])}
        for q in approved_questions
    ]

    pack["questions"] = existing_questions + client_questions
    pack["question_secrets"] = existing_secrets + new_secrets
    _atomic_write_json(pack_path, pack, minify=True)

    # Verification read-back
    reloaded = load_quiz_pack(pack_path)
    loaded_for_show = [q for q in reloaded["questions"] if q.get("showId") == show_id]
    leaked = [q["id"] for q in loaded_for_show if "correctIndex" in q]
    secret_map = {s["questionId"]: s["correctIndex"] for s in reloaded["question_secrets"]}
    missing_secrets = [q["id"] for q in loaded_for_show if q["id"] not in secret_map]

    if len(loaded_for_show) != len(approved_questions) or leaked or missing_secrets:
        raise RuntimeError(
            f"Verification failed for {show_id}: loaded={len(loaded_for_show)}, "
            f"leaked={len(leaked)}, missing_secrets={len(missing_secrets)}"
        )

    return {
        "showId": show_id,
        "deepJsonPath": str(deep_json),
        "packQuestionsForShow": len(loaded_for_show),
        "totalPackQuestions": len(reloaded["questions"]),
        "correctIndexLeaks": 0,
    }


def _atomic_write_json(path: Path, data: Any, minify: bool) -> None:
    tmp_path = path.with_suffix(path.suffix + ".tmp")
    with tmp_path.open("w", encoding="utf-8") as f:
        if minify:
            json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
        else:
            json.dump(data, f, ensure_ascii=False, indent=2)
    tmp_path.replace(path)
