from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path
from typing import Any

from scripts.gemini_factory.autonomous_runner import load_or_init_state, run_autonomous_queue
from scripts.gemini_factory.storage import save_and_verify_show_questions
from scripts.gemini_factory.test_factory import _build_sample_40
from scripts.gemini_factory.validator import rebalance_correct_indices


def _make_fake_show(sid: str, title: str) -> dict[str, Any]:
    return {
        "id": sid,
        "type": "movie",
        "categoryId": "imdb_top_100_movies",
        "collections": ["imdb_top_100_movies"],
        "genres": ["drama"],
        "allCategoryKeys": ["imdb_top_100_movies", "drama"],
        "year": "2000",
        "coverAsset": f"assets/images/covers/{sid}.jpg",
        "title": {"tr": title, "en": title},
    }


class AutonomousRunnerTests(unittest.TestCase):
    def test_batch3_resume_and_fault_isolation(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            pack_path = tmp_dir / "quiz_pack.json"
            deep_dir = tmp_dir / "deep_questions"
            state_path = tmp_dir / "pipeline_state.json"

            shows = [_make_fake_show(f"s_{i:02d}", f"Film {i}") for i in range(1, 8)]
            pack_path.write_text(
                json.dumps({"categories": [], "shows": shows, "questions": [], "question_secrets": []}),
                encoding="utf-8",
            )

            # Pre-seed s_01 as already completed on disk so resume skips it automatically
            pre_qs = rebalance_correct_indices(_build_sample_40(shows[0]))
            save_and_verify_show_questions(shows[0], pre_qs, pack_path=pack_path, deep_dir=deep_dir)

            processed_order: list[str] = []
            refresh_calls: list[str] = []

            def fake_processor(show: dict[str, Any]) -> dict[str, Any]:
                sid = show["id"]
                processed_order.append(sid)
                if sid == "s_04":
                    raise RuntimeError("Simulated API failure for s_04")
                qs = rebalance_correct_indices(_build_sample_40(show))
                saved = save_and_verify_show_questions(show, qs, pack_path=pack_path, deep_dir=deep_dir)
                return {"showId": sid, "qa": {"passedFirstTry": 40, "repairedCount": 0}, "saved": saved}

            summary = run_autonomous_queue(
                client=None,
                state_path=state_path,
                pack_path=pack_path,
                deep_dir=deep_dir,
                batch_size=3,
                pause_sec=0.0,
                max_show_retries=2,
                show_processor=fake_processor,
                refresh_hook=lambda url: (refresh_calls.append(url) or "ok"),
                sleep_fn=lambda _: None,
            )

            # s_01 skipped (already done), s_04 retried twice & isolated, remaining 5 completed across 2 batches of 3
            self.assertEqual(summary["batchesRun"], 2)
            self.assertEqual(summary["totalCompleted"], 6)
            self.assertEqual(summary["totalFailed"], 1)
            self.assertEqual(summary["skippedShowIds"], ["s_04"])
            self.assertEqual(summary["remainingPending"], 0)
            self.assertEqual(len(refresh_calls), 2)
            self.assertNotIn("s_01", processed_order)
            self.assertEqual(processed_order.count("s_04"), 2)

            # Second run should resume cleanly with 0 pending work
            state_after, _ = load_or_init_state(
                state_path=state_path, pack_path=pack_path, deep_dir=deep_dir
            )
            self.assertEqual(state_after["completedCount"], 6)
            self.assertEqual(state_after["pendingCount"], 1)  # s_04 still uncompleted


if __name__ == "__main__":
    unittest.main()
