"""Continuous, single-queue 5-agent Swarm Team for QuiZapp powered by gemini-4-neon.

Runs across the entire catalog with zero batch splitting, zero inter-show pauses,
crash-safe resume via pipeline_state.json, per-show fault isolation, and a single
hot-restart trigger to http://127.0.0.1:8080 once the full queue completes.
"""
from __future__ import annotations

import argparse
import json
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable

import requests

from .config import (
    DEFAULT_MODEL,
    DEEP_QUESTIONS_DIR,
    QUIZ_PACK_PATH,
    SLICE_SPECS,
    TOTAL_QUESTIONS_PER_SHOW,
)
from .gemini_client import GeminiClient
from .pipeline import _generate_slice
from .qa_auditor import run_qa_and_repair_loop
from .storage import (
    load_quiz_pack,
    purge_show_data,
    save_and_verify_show_questions,
    scan_catalog,
)
from .validator import rebalance_correct_indices, validate_full_set
from .wiki_and_media import fetch_bilingual_wikipedia_context

DEFAULT_STATE_PATH = Path(__file__).resolve().parent / "pipeline_state.json"
DEFAULT_APP_URL = "http://127.0.0.1:8080"


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _atomic_write_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.with_suffix(path.suffix + ".tmp")
    with tmp_path.open("w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
    tmp_path.replace(path)


@dataclass
class CatalogAndCleanupAgent:
    """Agent 1: Scans full catalog, syncs pipeline_state.json, builds single queue, purges old show data."""

    pack_path: Path = QUIZ_PACK_PATH
    deep_dir: Path = DEEP_QUESTIONS_DIR
    state_path: Path = DEFAULT_STATE_PATH

    def _detect_disk_completed(self) -> dict[str, dict[str, Any]]:
        pack = load_quiz_pack(self.pack_path)
        pack_counts: dict[str, int] = {}
        for q in pack.get("questions") or []:
            sid = str(q.get("showId") or "")
            if sid:
                pack_counts[sid] = pack_counts.get(sid, 0) + 1

        completed: dict[str, dict[str, Any]] = {}
        if not self.deep_dir.exists():
            return completed

        for path in self.deep_dir.glob("*.json"):
            show_id = path.stem
            try:
                data = json.loads(path.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError):
                continue
            if (
                isinstance(data, list)
                and len(data) == TOTAL_QUESTIONS_PER_SHOW
                and pack_counts.get(show_id, 0) >= TOTAL_QUESTIONS_PER_SHOW
            ):
                completed[show_id] = {
                    "completedAt": _utc_now_iso(),
                    "questionCount": len(data),
                    "source": "disk_verified",
                }
        return completed

    def load_state_and_queue(
        self,
        retry_failed: bool = False,
    ) -> tuple[dict[str, Any], list[dict[str, Any]], list[dict[str, Any]]]:
        catalog = scan_catalog(self.pack_path)
        catalog_ids = {str(s["id"]) for s in catalog}

        if self.state_path.exists():
            try:
                raw_state = json.loads(self.state_path.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError):
                raw_state = {}
        else:
            raw_state = {}

        completed: dict[str, Any] = dict(raw_state.get("completed") or {})
        failed: dict[str, Any] = dict(raw_state.get("failed") or {})

        for sid, meta in self._detect_disk_completed().items():
            if sid in catalog_ids and sid not in completed:
                completed[sid] = meta
                failed.pop(sid, None)

        queue = [
            show
            for show in catalog
            if str(show["id"]) not in completed
            and (retry_failed or str(show["id"]) not in failed)
        ]

        pack = load_quiz_pack(self.pack_path)
        state = {
            "updatedAt": _utc_now_iso(),
            "mode": "continuous_single_queue",
            "model": DEFAULT_MODEL,
            "totalShows": len(catalog),
            "completedCount": len(completed),
            "failedCount": len(failed),
            "pendingCount": len(queue),
            "totalPackQuestions": len(pack.get("questions") or []),
            "completed": completed,
            "failed": failed,
        }
        _atomic_write_json(self.state_path, state)
        return state, catalog, queue

    def purge_show(self, show_id: str) -> dict[str, int]:
        return purge_show_data(show_id, pack_path=self.pack_path, deep_dir=self.deep_dir)

    def persist_state(
        self,
        state: dict[str, Any],
        catalog: list[dict[str, Any]],
        retry_failed: bool = False,
    ) -> None:
        pack_now = load_quiz_pack(self.pack_path)
        completed = state["completed"]
        failed = state["failed"]
        remaining = sum(
            1
            for s in catalog
            if str(s["id"]) not in completed
            and (retry_failed or str(s["id"]) not in failed)
        )
        state.update(
            {
                "updatedAt": _utc_now_iso(),
                "completedCount": len(completed),
                "failedCount": len(failed),
                "pendingCount": remaining,
                "totalPackQuestions": len(pack_now.get("questions") or []),
            }
        )
        _atomic_write_json(self.state_path, state)


@dataclass
class ResearchAndContextAgent:
    """Agent 2: Fetches TR/EN Wikipedia cast, character & plot context."""

    def gather_context(self, show: dict[str, Any]) -> dict[str, Any]:
        return fetch_bilingual_wikipedia_context(show)


@dataclass
class QuestionProductionAgent:
    """Agent 3: Generates 40 bilingual questions across 4 strict difficulty/type slices."""

    client: GeminiClient
    use_wikimedia: bool = True

    def produce_40(
        self,
        show: dict[str, Any],
        wiki_context: dict[str, Any],
    ) -> list[dict[str, Any]]:
        all_questions: list[dict[str, Any]] = []
        for spec in SLICE_SPECS:
            prev_prompts = [str(q.get("question_tr") or "") for q in all_questions]
            slice_qs = _generate_slice(
                client=self.client,
                show=show,
                wiki_context=wiki_context,
                spec=spec,
                previous_prompts_tr=prev_prompts,
                use_wikimedia=self.use_wikimedia,
            )
            all_questions.extend(slice_qs)
        return all_questions


@dataclass
class QualityControlAndRepairAgent:
    """Agent 4: Audits q01..q40 individually and repairs failing questions up to 2 rounds."""

    client: GeminiClient
    use_wikimedia: bool = True

    def audit_and_repair(
        self,
        show: dict[str, Any],
        wiki_context: dict[str, Any],
        questions: list[dict[str, Any]],
    ) -> tuple[list[dict[str, Any]], dict[str, Any]]:
        approved, qa_summary = run_qa_and_repair_loop(
            client=self.client,
            show=show,
            wiki_context=wiki_context,
            questions=questions,
            use_wikimedia=self.use_wikimedia,
        )
        approved = rebalance_correct_indices(approved)
        errors = validate_full_set(approved, str(show["id"]))
        if errors:
            raise RuntimeError(
                f"Deterministic validation failed for {show['id']}: {errors[:5]}"
            )
        return approved, qa_summary


@dataclass
class IntegrationAndHotRestartAgent:
    """Agent 5: Writes verified 40-question set to app data layer and triggers hot-restart at end."""

    pack_path: Path = QUIZ_PACK_PATH
    deep_dir: Path = DEEP_QUESTIONS_DIR
    app_url: str = DEFAULT_APP_URL

    def integrate(
        self,
        show: dict[str, Any],
        approved_questions: list[dict[str, Any]],
    ) -> dict[str, Any]:
        return save_and_verify_show_questions(
            show=show,
            approved_questions=approved_questions,
            pack_path=self.pack_path,
            deep_dir=self.deep_dir,
        )

    def trigger_hot_restart(self, timeout_sec: float = 4.0) -> str:
        if not self.app_url:
            return "skipped"
        try:
            resp = requests.get(self.app_url, timeout=timeout_sec)
            return f"http_{resp.status_code}"
        except requests.RequestException as exc:
            return f"unreachable ({type(exc).__name__})"


def run_continuous_swarm(
    client: GeminiClient | None,
    state_path: Path = DEFAULT_STATE_PATH,
    pack_path: Path = QUIZ_PACK_PATH,
    deep_dir: Path = DEEP_QUESTIONS_DIR,
    retry_failed: bool = False,
    use_wikimedia: bool = True,
    app_url: str = DEFAULT_APP_URL,
    show_processor: Callable[[dict[str, Any]], dict[str, Any]] | None = None,
    hot_restart_hook: Callable[[], str] | None = None,
) -> dict[str, Any]:
    """Runs all 5 Swarm agents continuously across the entire pending catalog without pauses."""
    catalog_agent = CatalogAndCleanupAgent(
        pack_path=pack_path,
        deep_dir=deep_dir,
        state_path=state_path,
    )
    integration_agent = IntegrationAndHotRestartAgent(
        pack_path=pack_path,
        deep_dir=deep_dir,
        app_url=app_url,
    )

    state, catalog, queue = catalog_agent.load_state_and_queue(retry_failed=retry_failed)

    if show_processor is None:
        if client is None:
            raise ValueError("Either `client` or `show_processor` must be provided.")
        research_agent = ResearchAndContextAgent()
        production_agent = QuestionProductionAgent(client=client, use_wikimedia=use_wikimedia)
        qa_agent = QualityControlAndRepairAgent(client=client, use_wikimedia=use_wikimedia)

        def _swarm_process_show(show: dict[str, Any]) -> dict[str, Any]:
            sid = str(show["id"])
            purge_stats = catalog_agent.purge_show(sid)
            wiki_ctx = research_agent.gather_context(show)
            draft_40 = production_agent.produce_40(show, wiki_ctx)
            approved_40, qa_summary = qa_agent.audit_and_repair(show, wiki_ctx, draft_40)
            save_report = integration_agent.integrate(show, approved_40)
            return {
                "showId": sid,
                "title_tr": wiki_ctx["title_tr"],
                "purge": purge_stats,
                "qa": qa_summary,
                "saved": save_report,
            }

        show_processor = _swarm_process_show

    completed = state["completed"]
    failed = state["failed"]
    session_completed: list[str] = []
    session_failed: list[str] = []

    print(
        f"=== SWARM EKİBİ BAŞLADI (model={DEFAULT_MODEL}) | "
        f"Toplam: {len(catalog)} | Tamamlanan: {len(completed)} | Kuyruk: {len(queue)} ===",
        flush=True,
    )

    for idx, show in enumerate(queue, start=1):
        sid = str(show["id"])
        title_tr = str((show.get("title") or {}).get("tr") or sid)
        try:
            report = show_processor(show)
            qa = report.get("qa") or {}
            completed[sid] = {
                "completedAt": _utc_now_iso(),
                "title_tr": title_tr,
                "questionCount": TOTAL_QUESTIONS_PER_SHOW,
                "passedFirstTry": qa.get("passedFirstTry", TOTAL_QUESTIONS_PER_SHOW),
                "repairedCount": qa.get("repairedCount", 0),
            }
            failed.pop(sid, None)
            session_completed.append(sid)
            print(
                f"[{idx}/{len(queue)}] [OK] {sid} ({title_tr}): 40/40 entegre edildi.",
                flush=True,
            )
        except Exception as exc:  # noqa: BLE001 — isolate single-show failure and keep running
            err_msg = f"{type(exc).__name__}: {exc}"
            failed[sid] = {
                "failedAt": _utc_now_iso(),
                "title_tr": title_tr,
                "error": err_msg,
            }
            session_failed.append(sid)
            print(
                f"[{idx}/{len(queue)}] [HATA-ATLANDI] {sid} ({title_tr}): {err_msg}",
                flush=True,
            )

        catalog_agent.persist_state(state, catalog, retry_failed=retry_failed)

    restart_fn = hot_restart_hook or integration_agent.trigger_hot_restart
    hot_restart_status = restart_fn()

    summary = {
        "model": DEFAULT_MODEL,
        "mode": "continuous_single_queue",
        "sessionCompletedCount": len(session_completed),
        "sessionFailedCount": len(session_failed),
        "sessionCompleted": session_completed,
        "sessionFailed": session_failed,
        "totalCompleted": state["completedCount"],
        "totalFailed": state["failedCount"],
        "remainingPending": state["pendingCount"],
        "totalPackQuestions": state["totalPackQuestions"],
        "hotRestartStatus": hot_restart_status,
        "statePath": str(state_path),
    }
    print("\n=== SWARM EKİBİ GENEL ÖZETİ ===", flush=True)
    print(json.dumps(summary, ensure_ascii=False, indent=2), flush=True)
    return summary


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="QuiZapp Continuous Single-Queue 5-Agent Swarm Team (gemini-4-neon)."
    )
    parser.add_argument("--status", action="store_true", help="Sync and show pipeline_state.json.")
    parser.add_argument("--retry-failed", action="store_true", help="Include previously failed shows.")
    parser.add_argument("--model", default=DEFAULT_MODEL, help=f"Gemini model (default: {DEFAULT_MODEL}).")
    parser.add_argument("--api-key", default=None, help="Gemini API key (or set GEMINI_API_KEY).")
    parser.add_argument("--app-url", default=DEFAULT_APP_URL, help=f"Local app URL (default: {DEFAULT_APP_URL}).")
    parser.add_argument("--no-wikimedia", action="store_true", help="Skip live Wikimedia Commons lookups.")
    args = parser.parse_args(argv)

    if args.status:
        agent = CatalogAndCleanupAgent()
        state, _, _ = agent.load_state_and_queue(retry_failed=args.retry_failed)
        print(
            json.dumps(
                {
                    "totalShows": state["totalShows"],
                    "completedCount": state["completedCount"],
                    "failedCount": state["failedCount"],
                    "pendingCount": state["pendingCount"],
                    "totalPackQuestions": state["totalPackQuestions"],
                },
                ensure_ascii=False,
                indent=2,
            )
        )
        return 0

    client = GeminiClient(api_key=args.api_key, model=args.model)
    run_continuous_swarm(
        client=client,
        retry_failed=args.retry_failed,
        use_wikimedia=not args.no_wikimedia,
        app_url=args.app_url,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
