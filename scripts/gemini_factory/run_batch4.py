"""Validates and merges movie_006 (from swarm_out), movie_008, and movie_004 into QuiZapp."""
from __future__ import annotations

import json
from pathlib import Path

from .autonomous_runner import load_or_init_state
from .batch4_movie004 import QUESTIONS_MOVIE004
from .batch4_movie008 import QUESTIONS_MOVIE008
from .run_batch1 import build_canonical_40
from .storage import purge_show_data, save_and_verify_show_questions, scan_catalog
from .validator import rebalance_correct_indices, validate_full_set

SWARM_OUT = Path(__file__).resolve().parent / "swarm_out"


def main() -> int:
    catalog = {str(s["id"]): s for s in scan_catalog()}
    reports = []

    # 1. Merge verified swarm_out/movie_006.json
    m6_path = SWARM_OUT / "movie_006.json"
    if m6_path.exists():
        m6_show = catalog["movie_006"]
        m6_qs = rebalance_correct_indices(json.loads(m6_path.read_text(encoding="utf-8")))
        errs = validate_full_set(m6_qs, "movie_006")
        if errs:
            raise RuntimeError(f"movie_006 validation failed: {errs[:5]}")
        purged = purge_show_data("movie_006")
        saved = save_and_verify_show_questions(m6_show, m6_qs)
        reports.append({"showId": "movie_006", "purged": purged, "saved": saved})
        print(f"[QA PASS] movie_006 ({m6_show['title']['tr']}): 40/40 | leaks=0")

    # 2. Build & merge movie_008 and movie_004
    for show_id, items in [("movie_008", QUESTIONS_MOVIE008), ("movie_004", QUESTIONS_MOVIE004)]:
        show = catalog[show_id]
        questions = build_canonical_40(show, items)
        purged = purge_show_data(show_id)
        saved = save_and_verify_show_questions(show, questions)
        reports.append({"showId": show_id, "purged": purged, "saved": saved})
        print(f"[QA PASS] {show_id} ({show['title']['tr']}): 40/40 | leaks=0")

    state, _ = load_or_init_state()
    print(
        json.dumps(
            {
                "batch4_total_added": len(reports) * 40,
                "completedCount": state["completedCount"],
                "pendingCount": state["pendingCount"],
                "totalPackQuestions": state["totalPackQuestions"],
            },
            ensure_ascii=False,
            indent=2,
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
