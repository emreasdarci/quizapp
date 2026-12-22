"""Validates, rebalances, purges old data, and merges Batch 1 (120 handcrafted TR/EN questions) into QuiZapp."""
from __future__ import annotations

import json
from typing import Any

from .batch1_crt023 import QUESTIONS_CRT023
from .batch1_show001 import QUESTIONS_SHOW001
from .batch1_tr005 import QUESTIONS_TR005
from .config import SLICE_SPECS
from .storage import purge_show_data, save_and_verify_show_questions, scan_catalog
from .validator import enrich_media_fields, rebalance_correct_indices, validate_full_set

BATCH1_DATA = {
    "tr_005": QUESTIONS_TR005,
    "show_001": QUESTIONS_SHOW001,
    "crt_023": QUESTIONS_CRT023,
}


def build_canonical_40(show: dict[str, Any], raw_items: list[tuple]) -> list[dict[str, Any]]:
    show_id = str(show["id"])
    expected_slots: list[tuple[str, int, str]] = []
    for spec in SLICE_SPECS:
        for qid, qtype in zip(spec.question_ids(show_id), spec.expected_types()):
            expected_slots.append((qid, spec.difficulty, qtype))

    if len(raw_items) != len(expected_slots):
        raise ValueError(f"{show_id}: expected {len(expected_slots)} items, got {len(raw_items)}")

    out: list[dict[str, Any]] = []
    for (q_tr, q_en, opts_tr, opts_en, exp_tr, exp_en, extra), (qid, diff, qtype) in zip(
        raw_items, expected_slots
    ):
        q: dict[str, Any] = {
            "id": qid,
            "showId": show_id,
            "scope": "single_show",
            "collections": list(show.get("collections") or []),
            "genres": list(show.get("genres") or []),
            "difficulty": diff,
            "questionType": qtype,
            "question_tr": q_tr,
            "question_en": q_en,
            "options_tr": list(opts_tr),
            "options_en": list(opts_en),
            "correctIndex": 0,
            "explanation_tr": exp_tr,
            "explanation_en": exp_en,
            "imageAsset": None,
            "visualPrompt_en": extra.get("visualPrompt_en"),
            "audioAsset": None,
            "audioType": extra.get("audioType"),
            "maxDurationSec": extra.get("maxDurationSec"),
            "audioProductionNote": extra.get("audioProductionNote"),
        }
        out.append(enrich_media_fields(q, use_wikimedia=False))

    balanced = rebalance_correct_indices(out)
    errors = validate_full_set(balanced, show_id)
    if errors:
        raise RuntimeError(f"QA validation failed for {show_id}: {errors[:5]}")
    return balanced


def main() -> int:
    catalog = {str(s["id"]): s for s in scan_catalog()}
    reports = []
    for show_id, items in BATCH1_DATA.items():
        show = catalog[show_id]
        questions = build_canonical_40(show, items)
        purged = purge_show_data(show_id)
        saved = save_and_verify_show_questions(show, questions)
        reports.append({"showId": show_id, "purged": purged, "saved": saved})
        print(
            f"[QA PASS] {show_id} ({show['title']['tr']}): "
            f"40/40 questions | leaks={saved['correctIndexLeaks']} | "
            f"deep={saved['deepJsonPath']}"
        )
    print(json.dumps({"batch1_total_added": len(reports) * 40, "reports": reports}, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
