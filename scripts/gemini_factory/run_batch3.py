"""Validates, rebalances, purges old data, and merges Batch 3 (120 handcrafted TR/EN questions) into QuiZapp."""
from __future__ import annotations

import json

from .batch3_movie001 import QUESTIONS_MOVIE001
from .batch3_show024 import QUESTIONS_SHOW024
from .batch3_tr006 import QUESTIONS_TR006
from .run_batch1 import build_canonical_40
from .storage import purge_show_data, save_and_verify_show_questions, scan_catalog

BATCH3_DATA = {
    "show_024": QUESTIONS_SHOW024,
    "movie_001": QUESTIONS_MOVIE001,
    "tr_006": QUESTIONS_TR006,
}


def main() -> int:
    catalog = {str(s["id"]): s for s in scan_catalog()}
    reports = []
    for show_id, items in BATCH3_DATA.items():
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
    print(json.dumps({"batch3_total_added": len(reports) * 40, "reports": reports}, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
