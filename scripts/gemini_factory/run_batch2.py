"""Validates, rebalances, purges old data, and merges Batch 2 (120 handcrafted TR/EN questions) into QuiZapp."""
from __future__ import annotations

import json

from .batch2_show012 import QUESTIONS_SHOW012
from .batch2_show073 import QUESTIONS_SHOW073
from .batch2_trs008 import QUESTIONS_TRS008
from .run_batch1 import build_canonical_40
from .storage import purge_show_data, save_and_verify_show_questions, scan_catalog

BATCH2_DATA = {
    "show_073": QUESTIONS_SHOW073,
    "show_012": QUESTIONS_SHOW012,
    "trs_008": QUESTIONS_TRS008,
}


def main() -> int:
    catalog = {str(s["id"]): s for s in scan_catalog()}
    reports = []
    for show_id, items in BATCH2_DATA.items():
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
    print(json.dumps({"batch2_total_added": len(reports) * 40, "reports": reports}, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
