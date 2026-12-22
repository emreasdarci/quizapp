from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path
from typing import Any

from scripts.gemini_factory.config import SLICE_SPECS, TOTAL_QUESTIONS_PER_SHOW, VISUAL_PROMPT_REQUIRED_PHRASE
from scripts.gemini_factory.qa_auditor import run_qa_and_repair_loop
from scripts.gemini_factory.storage import (
    load_quiz_pack,
    purge_show_data,
    save_and_verify_show_questions,
    scan_catalog,
)
from scripts.gemini_factory.validator import (
    enrich_media_fields,
    rebalance_correct_indices,
    validate_full_set,
)


def _build_sample_40(show: dict[str, Any]) -> list[dict[str, Any]]:
    topics_tr = [
        "açılış sahnesindeki duvar yazısı", "mahkeme kararındaki yıl", "kütüphane bağış mektubu",
        "çatıdaki soğuk içecek ikramı", "müdürün kasasındaki gizli defter", "duvar posterindeki oyuncu",
        "avludaki satranç taşları", "çamaşırhanedeki ilk karşılaşma", "revirdeki gizli not",
        "tünel kazarken kullanılan küçük çekiç", "radyo odasındaki opera plağı", "yemekhanedeki şaka",
        "duvardaki İncil sayfası", "pasaporttaki sahte isim", "banka şubesindeki hesap",
        "yağmur altındaki kaçış borusu", "sahildeki tekne onarımı", "şartlı tahliye kurulundaki cevap",
        "ağaç dibindeki kara kutu", "otobüsteki sınır yolculuğu", "gardiyanın vergi muafiyeti",
        "hücre arkadaşının armonikası", "genç mahkumun sınav belgesi", "hücre bloğundaki karga",
        "marangozhanedeki ahşap oyma", "müdürün ayakkabı parlatma takıntısı", "gece sayımındaki boş yatak",
        "mektuplardaki posta pulu", "kütüphane tabelasının adı", "eski bakkalın çalışma saati",
        "otel odasındaki tavan kirişi", "pasifik kıyısındaki kasaba", "cezaevi bahçesindeki taş duvar",
        "duruşma salonundaki silah kanıtı", "kar yağarken çalınan melodi", "hücre kapısındaki kilit sesi",
        "fırtınalı gecedeki gök gürültüsü", "savcının kapanış konuşması", "yeni gelenlerin ilk gecesi",
        "final sahnesindeki kumsal buluşması",
    ]
    questions: list[dict[str, Any]] = []
    counter = 0
    for spec in SLICE_SPECS:
        for qid, qtype in zip(spec.question_ids(show["id"]), spec.expected_types()):
            topic = topics_tr[counter]
            counter += 1
            base: dict[str, Any] = {
                "id": qid,
                "showId": show["id"],
                "scope": "single_show",
                "collections": list(show["collections"]),
                "genres": list(show["genres"]),
                "difficulty": spec.difficulty,
                "questionType": qtype,
                "question_tr": f"{topic.capitalize()} ile doğrudan bağlantılı detay hangisidir?",
                "question_en": f"Which verified detail directly matches clue #{counter} ({topic})?",
                "options_tr": [f"Seçenek A{counter}", f"Seçenek B{counter}", f"Seçenek C{counter}", f"Seçenek D{counter}"],
                "options_en": [f"Option A{counter}", f"Option B{counter}", f"Option C{counter}", f"Option D{counter}"],
                "correctIndex": 0,
                "explanation_tr": f"Doğrulama açıklaması #{counter}.",
                "explanation_en": f"Verified explanation #{counter}.",
                "imageAsset": None,
                "visualPrompt_en": (
                    f"Minimal prop for {topic}, {VISUAL_PROMPT_REQUIRED_PHRASE}"
                    if qtype == "image_clue"
                    else None
                ),
                "audioAsset": None,
                "audioType": "sfx_clue" if qtype == "audio_clue" else None,
                "maxDurationSec": 3 if qtype == "audio_clue" else None,
                "audioProductionNote": (
                    "Royalty-free 3s studio sound effect recreation."
                    if qtype == "audio_clue"
                    else None
                ),
            }
            questions.append(enrich_media_fields(base, use_wikimedia=False))
    return questions


class _MockGeminiClient:
    """Simulates gemini-4-neon QA & single-question repair for offline verification."""

    def __init__(self) -> None:
        self.repaired_once = False

    def generate_json(self, system_instruction: str, user_prompt: str, temperature: float = 0.3) -> Any:
        payload = json.loads(user_prompt)
        if "questions" in payload:
            results = []
            for q in payload["questions"]:
                if q["id"].endswith("_q05") and not self.repaired_once:
                    results.append({"id": q["id"], "passed": False, "issues": ["Needs clearer character detail"]})
                else:
                    results.append({"id": q["id"], "passed": True, "issues": []})
            return {"results": results}

        # Repair request
        self.repaired_once = True
        fixed = dict(payload["original_question"])
        fixed["question_tr"] = "Onarılmış doğrulanmış karakter detayı hangi bölümde geçer?"
        fixed["question_en"] = "In which episode does the verified character detail occur?"
        return fixed


class GeminiFactoryTests(unittest.TestCase):
    def test_catalog_scan_covers_all_shows(self) -> None:
        shows = scan_catalog()
        self.assertGreaterEqual(len(shows), 473)
        collections = {c for s in shows for c in s.get("collections", [])}
        self.assertIn("imdb_top_100_shows", collections)
        self.assertIn("turkish_yesilcam_cinema", collections)
        self.assertIn("nostalgic_cartoons", collections)

    def test_slice_quotas_rebalance_and_validation(self) -> None:
        show = scan_catalog()[0]
        qs = rebalance_correct_indices(_build_sample_40(show))
        self.assertEqual(len(qs), TOTAL_QUESTIONS_PER_SHOW)
        self.assertEqual(validate_full_set(qs, show["id"]), [])
        counts = [sum(1 for q in qs if q["correctIndex"] == i) for i in range(4)]
        self.assertEqual(counts, [10, 10, 10, 10])

    def test_qa_and_repair_loop_repairs_failing_question(self) -> None:
        show = scan_catalog()[0]
        qs = _build_sample_40(show)
        wiki_ctx = {
            "title_tr": show["title"]["tr"],
            "title_en": show["title"]["en"],
            "year": show["year"],
            "wikipedia_tr": {"summary": "TR summary", "extract": "TR extract"},
            "wikipedia_en": {"summary": "EN summary", "extract": "EN extract"},
        }
        approved, summary = run_qa_and_repair_loop(
            client=_MockGeminiClient(),  # type: ignore[arg-type]
            show=show,
            wiki_context=wiki_ctx,
            questions=qs,
            use_wikimedia=False,
        )
        self.assertEqual(summary["totalAudited"], 40)
        self.assertEqual(summary["repairedCount"], 1)
        self.assertEqual(summary["unresolvedCount"], 0)
        self.assertEqual(validate_full_set(approved, show["id"]), [])

    def test_purge_and_atomic_save_without_correct_index_leak(self) -> None:
        show = scan_catalog()[0]
        qs = rebalance_correct_indices(_build_sample_40(show))
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            pack_path = tmp_dir / "quiz_pack.json"
            deep_dir = tmp_dir / "deep_questions"
            seed_pack = {
                "categories": [],
                "shows": [show],
                "questions": [
                    {"id": "old_q1", "showId": show["id"], "text": {"tr": "Eski", "en": "Old"}},
                    {"id": "other_q1", "showId": "other_show", "text": {"tr": "Diğer", "en": "Other"}},
                ],
                "question_secrets": [
                    {"questionId": "old_q1", "correctIndex": 1},
                    {"questionId": "other_q1", "correctIndex": 2},
                ],
            }
            pack_path.write_text(json.dumps(seed_pack), encoding="utf-8")

            purged = purge_show_data(show["id"], pack_path=pack_path, deep_dir=deep_dir)
            self.assertEqual(purged["removed_pack_questions"], 1)

            saved = save_and_verify_show_questions(show, qs, pack_path=pack_path, deep_dir=deep_dir)
            self.assertEqual(saved["packQuestionsForShow"], 40)
            self.assertEqual(saved["correctIndexLeaks"], 0)

            reloaded = load_quiz_pack(pack_path)
            self.assertEqual(len(reloaded["questions"]), 41)  # 1 other_show + 40 new
            self.assertTrue(all("correctIndex" not in q for q in reloaded["questions"]))
            self.assertEqual(len(reloaded["question_secrets"]), 41)


if __name__ == "__main__":
    unittest.main()
