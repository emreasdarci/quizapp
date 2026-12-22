from __future__ import annotations

import json
from typing import Any

from .config import MAX_REPAIR_ROUNDS, VISUAL_PROMPT_REQUIRED_PHRASE
from .gemini_client import GeminiClient
from .validator import (
    enrich_media_fields,
    is_near_duplicate,
    rebalance_correct_indices,
    validate_question_local,
)

BATCH_QA_SYSTEM_PROMPT = (
    "You are the strict QA & Fact-Checking Auditor for QuiZapp trivia. "
    "Evaluate EVERY question in the list individually against the verified Wikipedia context and schema rules. "
    "Reject any hallucinated cast, character, episode, location, or award, any TR/EN mismatch, "
    "any repetition of other prompts in the set, or any media/null rule violation. "
    'Return ONLY JSON: {"results": [{"id": "<question_id>", "passed": true|false, "issues": ["..."]}]}.'
)

REPAIR_SYSTEM_PROMPT = (
    "You are a senior bilingual (Turkish & English) TV/Film trivia author for QuiZapp. "
    "Rewrite ONLY the single failing question to fix every listed QA issue using ONLY verified facts. "
    "Never ask for the show/movie title inside a single_show question. "
    "Return ONLY a single valid JSON object matching the exact schema."
)


def _local_audit_map(show: dict[str, Any], questions: list[dict[str, Any]]) -> dict[str, list[str]]:
    issues_by_id: dict[str, list[str]] = {}
    for idx, q in enumerate(questions):
        qid = str(q["id"])
        errs = validate_question_local(
            q,
            expected_show_id=str(show["id"]),
            expected_id=qid,
            expected_difficulty=int(q["difficulty"]),
            expected_type=str(q["questionType"]),
        )
        q_tr = str(q.get("question_tr") or "")
        for j in range(len(questions)):
            if j != idx and is_near_duplicate(q_tr, str(questions[j].get("question_tr") or "")):
                errs.append("Question repeats or closely duplicates another question in the set.")
                break
        if errs:
            issues_by_id[qid] = errs
    return issues_by_id


def audit_set_with_gemini(
    client: GeminiClient,
    show: dict[str, Any],
    wiki_context: dict[str, Any],
    questions: list[dict[str, Any]],
) -> dict[str, list[str]]:
    """Audits every question q01..q40 individually in 1 compact Gemini API call (saves 39 RPM calls/show)."""
    issues_by_id = _local_audit_map(show, questions)

    # Only send locally-clean questions to Gemini for semantic/hallucination QA
    to_audit = [q for q in questions if str(q["id"]) not in issues_by_id]
    if not to_audit:
        return issues_by_id

    user_prompt = json.dumps(
        {
            "task": "Audit EVERY question individually on all 4 criteria and return a per-id verdict.",
            "criteria": [
                "1. Exact factual alignment with the show's real cast, characters, and plot (zero hallucination).",
                "2. Exactly 4 distinct options in TR & EN, valid correctIndex (0..3), and identical correct answer meaning in both languages.",
                "3. No repetition or template overlap across the 40 questions.",
                "4. Strict compliance with questionType media/null rules (maxDurationSec <= 4 for audio_clue, clean studio illustration prompt for image_clue, nulls for text).",
            ],
            "wiki_context": {
                "title_tr": wiki_context["title_tr"],
                "title_en": wiki_context["title_en"],
                "year": wiki_context["year"],
                "summary_tr": wiki_context["wikipedia_tr"]["summary"],
                "extract_tr": wiki_context["wikipedia_tr"]["extract"][:2400],
                "summary_en": wiki_context["wikipedia_en"]["summary"],
                "extract_en": wiki_context["wikipedia_en"]["extract"][:2400],
            },
            "questions": to_audit,
        },
        ensure_ascii=False,
    )

    verdict = client.generate_json(BATCH_QA_SYSTEM_PROMPT, user_prompt, temperature=0.1)
    results = verdict.get("results") if isinstance(verdict, dict) else None
    if isinstance(results, list):
        for entry in results:
            if not isinstance(entry, dict):
                continue
            qid = str(entry.get("id") or "")
            passed = bool(entry.get("passed"))
            entry_issues = [str(i) for i in (entry.get("issues") or []) if str(i).strip()]
            if qid and (not passed or entry_issues):
                issues_by_id[qid] = entry_issues or ["Failed Gemini QA check."]
    return issues_by_id


def repair_question_with_gemini(
    client: GeminiClient,
    show: dict[str, Any],
    wiki_context: dict[str, Any],
    bad_question: dict[str, Any],
    issues: list[str],
    other_prompts_tr: list[str],
    use_wikimedia: bool = True,
) -> dict[str, Any]:
    """Regenerates a single failing question using Gemini."""
    user_prompt = json.dumps(
        {
            "instruction": "Fix all QA issues and return a single verified JSON question object.",
            "fixed_fields": {
                "id": bad_question["id"],
                "showId": show["id"],
                "scope": "single_show",
                "collections": show.get("collections") or [],
                "genres": show.get("genres") or [],
                "difficulty": bad_question["difficulty"],
                "questionType": bad_question["questionType"],
            },
            "visual_rule": f"If questionType=='image_clue', visualPrompt_en must be English, non-spoiler, and contain '{VISUAL_PROMPT_REQUIRED_PHRASE}'.",
            "audio_rule": "If questionType=='audio_clue', audioType in [character_voice, sfx_clue, episode_score], maxDurationSec integer 1..4, royalty-free studio audioProductionNote.",
            "issues_to_fix": issues,
            "avoid_repeating_prompts_tr": other_prompts_tr,
            "wiki_context": {
                "title_tr": wiki_context["title_tr"],
                "title_en": wiki_context["title_en"],
                "year": wiki_context["year"],
                "extract_tr": wiki_context["wikipedia_tr"]["extract"][:2800],
                "extract_en": wiki_context["wikipedia_en"]["extract"][:2800],
            },
            "original_question": bad_question,
        },
        ensure_ascii=False,
    )

    repaired = client.generate_json(REPAIR_SYSTEM_PROMPT, user_prompt, temperature=0.3)
    if not isinstance(repaired, dict):
        raise ValueError("Repair response was not a JSON object.")

    repaired["id"] = bad_question["id"]
    repaired["showId"] = show["id"]
    repaired["scope"] = "single_show"
    repaired["collections"] = list(show.get("collections") or [])
    repaired["genres"] = list(show.get("genres") or [])
    repaired["difficulty"] = int(bad_question["difficulty"])
    repaired["questionType"] = str(bad_question["questionType"])

    return enrich_media_fields(repaired, use_wikimedia=use_wikimedia)


def run_qa_and_repair_loop(
    client: GeminiClient,
    show: dict[str, Any],
    wiki_context: dict[str, Any],
    questions: list[dict[str, Any]],
    use_wikimedia: bool = True,
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Audits all 40 questions individually (in 1 batched Gemini call per round) and repairs failures up to 2 rounds."""
    working = [dict(q) for q in questions]
    by_id_idx = {str(q["id"]): i for i, q in enumerate(working)}

    failing_map = audit_set_with_gemini(client, show, wiki_context, working)
    passed_first_try = len(working) - len(failing_map)
    repaired_ids: set[str] = set()

    for _round in range(1, MAX_REPAIR_ROUNDS + 1):
        if not failing_map:
            break
        repaired_subset: list[dict[str, Any]] = []
        for qid, issues in list(failing_map.items()):
            idx = by_id_idx[qid]
            other_prompts = [
                str(working[j].get("question_tr") or "")
                for j in range(len(working))
                if j != idx
            ]
            fixed = repair_question_with_gemini(
                client=client,
                show=show,
                wiki_context=wiki_context,
                bad_question=working[idx],
                issues=issues,
                other_prompts_tr=other_prompts,
                use_wikimedia=use_wikimedia,
            )
            working[idx] = fixed
            repaired_subset.append(fixed)
            repaired_ids.add(qid)

        # Re-audit only the repaired questions
        recheck = audit_set_with_gemini(client, show, wiki_context, repaired_subset)
        failing_map = {qid: errs for qid, errs in recheck.items() if errs}

    balanced = rebalance_correct_indices(working)
    summary = {
        "showId": show["id"],
        "totalAudited": len(balanced),
        "passedFirstTry": passed_first_try,
        "repairedCount": len(repaired_ids - set(failing_map.keys())),
        "repairedIds": sorted(repaired_ids - set(failing_map.keys())),
        "unresolvedCount": len(failing_map),
        "unresolvedDetails": failing_map,
    }
    return balanced, summary
