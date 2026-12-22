"""Unit tests for the continuous single-queue 5-agent Swarm orchestrator."""
from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path

from scripts.gemini_factory.config import SLICE_SPECS
from scripts.gemini_factory.storage import save_and_verify_show_questions
from scripts.gemini_factory.swarm_orchestrator import run_continuous_swarm
from scripts.gemini_factory.validator import enrich_media_fields


def _build_valid_40(show: dict) -> list[dict]:
    questions = []
    sid = show["id"]
    for spec in SLICE_SPECS:
        for idx, (qid, qtype) in enumerate(zip(spec.question_ids(sid), spec.expected_types())):
            q = {
                "id": qid,
                "showId": sid,
                "scope": "single_show",
                "collections": list(show["collections"]),
                "genres": list(show["genres"]),
                "difficulty": spec.difficulty,
                "questionType": qtype,
                "question_tr": f"{show['title']['tr']} içinde {qid} numaralı olayın detayı nedir?",
                "question_en": f"What is the detail of event {qid} in {show['title']['en']}?",
                "options_tr": [f"Seçenek A {qid}", f"Seçenek B {qid}", f"Seçenek C {qid}", f"Seçenek D {qid}"],
                "options_en": [f"Option A {qid}", f"Option B {qid}", f"Option C {qid}", f"Option D {qid}"],
                "correctIndex": idx % 4,
                "explanation_tr": f"{qid} açıklaması.",
                "explanation_en": f"Explanation for {qid}.",
                "imageAsset": None,
                "visualPrompt_en": "Iconic prop scene, clean studio illustration, no text" if qtype == "image_clue" else None,
                "audioAsset": None,
                "audioType": "sfx_clue" if qtype == "audio_clue" else None,
                "maxDurationSec": 3 if qtype == "audio_clue" else None,
                "audioProductionNote": "Royalty-free 3s studio sound effect." if qtype == "audio_clue" else None,
            }
            questions.append(enrich_media_fields(q, use_wikimedia=False))
    return questions


class SwarmOrchestratorTests(unittest.TestCase):
    def test_continuous_single_queue_fault_isolation_and_single_hot_restart(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            pack_path = root / "quiz_pack.json"
            deep_dir = root / "deep_questions"
            state_path = root / "pipeline_state.json"

            shows = [
                {
                    "id": f"s_{i:02d}",
                    "title": {"tr": f"Yapım {i}", "en": f"Show {i}"},
                    "year": "2000",
                    "type": "movie",
                    "collections": ["world_cinema"],
                    "genres": ["drama"],
                }
                for i in range(1, 6)
            ]
            pack_path.write_text(
                json.dumps({"shows": shows, "questions": [], "question_secrets": []}, ensure_ascii=False),
                encoding="utf-8",
            )

            # Pre-complete s_01 on disk so resume skips it
            save_and_verify_show_questions(shows[0], _build_valid_40(shows[0]), pack_path=pack_path, deep_dir=deep_dir)

            restart_calls: list[str] = []

            def fake_processor(show: dict) -> dict:
                if show["id"] == "s_03":
                    raise RuntimeError("Simulated single-show error")
                qs = _build_valid_40(show)
                saved = save_and_verify_show_questions(show, qs, pack_path=pack_path, deep_dir=deep_dir)
                return {
                    "showId": show["id"],
                    "qa": {"passedFirstTry": 40, "repairedCount": 0},
                    "saved": saved,
                }

            def fake_restart() -> str:
                restart_calls.append("restarted")
                return "http_200"

            summary = run_continuous_swarm(
                client=None,
                state_path=state_path,
                pack_path=pack_path,
                deep_dir=deep_dir,
                show_processor=fake_processor,
                hot_restart_hook=fake_restart,
            )

            self.assertEqual(summary["sessionCompleted"], ["s_02", "s_04", "s_05"])
            self.assertEqual(summary["sessionFailed"], ["s_03"])
            self.assertEqual(summary["totalCompleted"], 4)
            self.assertEqual(summary["totalFailed"], 1)
            self.assertEqual(summary["remainingPending"], 0)
            self.assertEqual(summary["totalPackQuestions"], 160)
            self.assertEqual(restart_calls, ["restarted"])


if __name__ == "__main__":
    unittest.main()
