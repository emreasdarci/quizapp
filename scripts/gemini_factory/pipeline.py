from __future__ import annotations

import argparse
import json
import sys
from typing import Any

from .config import DEFAULT_MODEL, SLICE_SPECS, SliceSpec, VISUAL_PROMPT_REQUIRED_PHRASE
from .gemini_client import GeminiClient
from .qa_auditor import run_qa_and_repair_loop
from .storage import purge_show_data, save_and_verify_show_questions, scan_catalog
from .validator import enrich_media_fields, rebalance_correct_indices, validate_full_set
from .wiki_and_media import fetch_bilingual_wikipedia_context

GENERATION_SYSTEM_PROMPT = (
    "You are an expert bilingual (Turkish & English) TV, Movie & Cartoon trivia writer for QuiZapp. "
    "Use ONLY verifiable facts from the provided Turkish and English Wikipedia context. "
    "NEVER invent characters, actors, episodes, locations, or awards. "
    "NEVER ask 'which show/movie/cartoon is this?' because scope is single_show. "
    "Return ONLY a JSON array matching the requested exact IDs, difficulties, and questionTypes."
)


def _generate_slice(
    client: GeminiClient,
    show: dict[str, Any],
    wiki_context: dict[str, Any],
    spec: SliceSpec,
    previous_prompts_tr: list[str],
    use_wikimedia: bool = True,
) -> list[dict[str, Any]]:
    plan = [
        {"id": qid, "difficulty": spec.difficulty, "questionType": qtype}
        for qid, qtype in zip(spec.question_ids(str(show["id"])), spec.expected_types())
    ]

    user_prompt = json.dumps(
        {
            "task": f"Generate exactly {spec.total} unique bilingual trivia questions for slice {spec.slice_index}/4.",
            "show": {
                "showId": show["id"],
                "title_tr": wiki_context["title_tr"],
                "title_en": wiki_context["title_en"],
                "year": wiki_context["year"],
                "type": show.get("type", "show"),
                "collections": show.get("collections") or [],
                "genres": show.get("genres") or [],
            },
            "required_slot_plan": plan,
            "schema_rules": {
                "required_keys": [
                    "id", "showId", "scope", "collections", "genres", "difficulty",
                    "questionType", "question_tr", "question_en", "options_tr",
                    "options_en", "correctIndex", "explanation_tr", "explanation_en",
                    "imageAsset", "visualPrompt_en", "audioAsset", "audioType",
                    "maxDurationSec", "audioProductionNote",
                ],
                "scope": "single_show",
                "options": "Exactly 4 plausible in-universe options in options_tr and options_en; correctIndex (0..3) points to the same answer in both languages.",
                "text_rule": "For text, all 6 media fields must be null.",
                "image_clue_rule": f"For image_clue, visualPrompt_en must be English, non-spoiler, and contain '{VISUAL_PROMPT_REQUIRED_PHRASE}'; set audio fields to null.",
                "audio_clue_rule": "For audio_clue, audioType in [character_voice, sfx_clue, episode_score], maxDurationSec integer 1..4, royalty-free studio audioProductionNote; set visual fields to null.",
            },
            "avoid_repeating_prompts_tr": previous_prompts_tr,
            "wikipedia_context": {
                "tr_summary": wiki_context["wikipedia_tr"]["summary"],
                "tr_extract": wiki_context["wikipedia_tr"]["extract"][:3200],
                "en_summary": wiki_context["wikipedia_en"]["summary"],
                "en_extract": wiki_context["wikipedia_en"]["extract"][:3200],
            },
        },
        ensure_ascii=False,
    )

    raw_list = client.generate_json(GENERATION_SYSTEM_PROMPT, user_prompt, temperature=0.35)
    if not isinstance(raw_list, list) or len(raw_list) != spec.total:
        raise ValueError(
            f"Slice {spec.slice_index} expected {spec.total} items, got {type(raw_list).__name__} "
            f"(len={len(raw_list) if isinstance(raw_list, list) else 'N/A'})"
        )

    normalized: list[dict[str, Any]] = []
    for item, slot in zip(raw_list, plan):
        q = dict(item)
        q["id"] = slot["id"]
        q["showId"] = str(show["id"])
        q["scope"] = "single_show"
        q["collections"] = list(show.get("collections") or [])
        q["genres"] = list(show.get("genres") or [])
        q["difficulty"] = slot["difficulty"]
        q["questionType"] = slot["questionType"]
        normalized.append(enrich_media_fields(q, use_wikimedia=use_wikimedia))

    return normalized


def generate_show_questions(
    show: dict[str, Any],
    client: GeminiClient,
    use_wikimedia: bool = True,
) -> dict[str, Any]:
    """End-to-end pipeline for a single showId: purge -> wiki -> 4 slices -> QA/repair -> save & verify."""
    show_id = str(show["id"])
    purge_stats = purge_show_data(show_id)
    wiki_ctx = fetch_bilingual_wikipedia_context(show)

    all_questions: list[dict[str, Any]] = []
    for spec in SLICE_SPECS:
        prev_prompts = [str(q.get("question_tr") or "") for q in all_questions]
        slice_qs = _generate_slice(
            client=client,
            show=show,
            wiki_context=wiki_ctx,
            spec=spec,
            previous_prompts_tr=prev_prompts,
            use_wikimedia=use_wikimedia,
        )
        all_questions.extend(slice_qs)

    approved_questions, qa_summary = run_qa_and_repair_loop(
        client=client,
        show=show,
        wiki_context=wiki_ctx,
        questions=all_questions,
        use_wikimedia=use_wikimedia,
    )

    approved_questions = rebalance_correct_indices(approved_questions)
    final_errors = validate_full_set(approved_questions, show_id)
    if final_errors:
        raise RuntimeError(
            f"Final deterministic validation failed for {show_id}: {final_errors[:5]}"
        )

    save_report = save_and_verify_show_questions(show, approved_questions)
    return {
        "showId": show_id,
        "title_tr": wiki_ctx["title_tr"],
        "purge": purge_stats,
        "qa": qa_summary,
        "saved": save_report,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="QuiZapp End-to-End Bilingual Trivia Factory powered by gemini-4-neon."
    )
    parser.add_argument("--list-catalog", action="store_true", help="List catalog counts and sample showIds.")
    parser.add_argument("--show-id", help="Generate 40 verified questions for a single showId.")
    parser.add_argument("--show-ids", help="Comma-separated list of showIds.")
    parser.add_argument("--collection", help="Process all shows in a specific collection key.")
    parser.add_argument("--all", action="store_true", help="Process all shows in the catalog.")
    parser.add_argument("--limit", type=int, default=0, help="Optional max number of shows to process.")
    parser.add_argument("--model", default=DEFAULT_MODEL, help=f"Gemini model name (default: {DEFAULT_MODEL}).")
    parser.add_argument("--api-key", default=None, help="Gemini API key (or set GEMINI_API_KEY).")
    parser.add_argument("--no-wikimedia", action="store_true", help="Skip live Wikimedia Commons lookups.")
    args = parser.parse_args(argv)

    catalog = scan_catalog()
    by_id = {str(s["id"]): s for s in catalog}

    if args.list_catalog:
        collections: dict[str, int] = {}
        for s in catalog:
            for col in s.get("collections") or []:
                collections[col] = collections.get(col, 0) + 1
        print(json.dumps({"totalShows": len(catalog), "collections": collections}, ensure_ascii=False, indent=2))
        return 0

    targets: list[dict[str, Any]] = []
    if args.show_id:
        if args.show_id not in by_id:
            print(f"Error: showId '{args.show_id}' not found in catalog.", file=sys.stderr)
            return 2
        targets = [by_id[args.show_id]]
    elif args.show_ids:
        for sid in [x.strip() for x in args.show_ids.split(",") if x.strip()]:
            if sid not in by_id:
                print(f"Error: showId '{sid}' not found in catalog.", file=sys.stderr)
                return 2
            targets.append(by_id[sid])
    elif args.collection:
        targets = [s for s in catalog if args.collection in (s.get("collections") or [])]
    elif args.all:
        targets = list(catalog)
    else:
        parser.print_help()
        return 1

    if args.limit > 0:
        targets = targets[: args.limit]

    client = GeminiClient(api_key=args.api_key, model=args.model)
    reports: list[dict[str, Any]] = []
    for show in targets:
        report = generate_show_questions(
            show=show,
            client=client,
            use_wikimedia=not args.no_wikimedia,
        )
        reports.append(report)
        qa = report["qa"]
        print(
            f"[OK] {report['showId']} ({report['title_tr']}): "
            f"40/40 saved | first_try={qa['passedFirstTry']} "
            f"repaired={qa['repairedCount']} unresolved={qa['unresolvedCount']}"
        )

    print(json.dumps({"processed": len(reports), "reports": reports}, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
