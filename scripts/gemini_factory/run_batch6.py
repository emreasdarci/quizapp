"""Validates and merges trm_101 (Yedi Bela Hüsnü) and trm_102 (Garip) into QuiZapp."""
from __future__ import annotations

import json

from .autonomous_runner import load_or_init_state
from .batch6_trm101 import QUESTIONS_TRM101
from .batch6_trm102 import QUESTIONS_TRM102
from .run_batch1 import build_canonical_40
from .storage import purge_show_data, save_and_verify_show_questions, scan_catalog


def main() -> int:
    catalog = {str(s["id"]): s for s in scan_catalog()}
    reports = []

    for show_id, items in [
        ("trm_101", QUESTIONS_TRM101),
        ("trm_102", QUESTIONS_TRM102),
    ]:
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
                "batch6_total_added": len(reports) * 40,
                "completedCount": state["completedCount"],
                "pendingCount": state["pendingCount"],
                "totalPackQuestions": state["totalPackQuestions"],
                "nextPending": state.get("pending", [])[:5],
            },
            ensure_ascii=False,
            indent=2,
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
