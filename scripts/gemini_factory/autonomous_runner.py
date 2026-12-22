"""Autonomous, resumable batch-3 question generation & QA queue runner for QuiZapp."""
from __future__ import annotations

import argparse
import json
import sys
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable

import requests

from .config import DEFAULT_MODEL, DEEP_QUESTIONS_DIR, QUIZ_PACK_PATH, TOTAL_QUESTIONS_PER_SHOW
from .gemini_client import GeminiClient
from .pipeline import generate_show_questions
from .storage import load_quiz_pack, scan_catalog

DEFAULT_STATE_PATH = Path(__file__).resolve().parent / "pipeline_state.json"
DEFAULT_APP_URL = "http://127.0.0.1:8080"


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _atomic_write_state(state_path: Path, state: dict[str, Any]) -> None:
    state_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = state_path.with_suffix(state_path.suffix + ".tmp")
    with tmp_path.open("w", encoding="utf-8") as f:
        json.dump(state, f, ensure_ascii=False, indent=2)
    tmp_path.replace(state_path)


def _detect_completed_on_disk(
    pack_path: Path = QUIZ_PACK_PATH,
    deep_dir: Path = DEEP_QUESTIONS_DIR,
) -> dict[str, dict[str, Any]]:
    """Detects shows that already have a verified 40-question set on disk and in quiz_pack.json."""
    pack = load_quiz_pack(pack_path)
    pack_counts: dict[str, int] = {}
    for q in pack.get("questions") or []:
        sid = str(q.get("showId") or "")
        if sid:
            pack_counts[sid] = pack_counts.get(sid, 0) + 1

    completed: dict[str, dict[str, Any]] = {}
    if not deep_dir.exists():
        return completed

    for path in deep_dir.glob("*.json"):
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


def load_or_init_state(
    state_path: Path = DEFAULT_STATE_PATH,
    pack_path: Path = QUIZ_PACK_PATH,
    deep_dir: Path = DEEP_QUESTIONS_DIR,
    batch_size: int = 3,
) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    """Loads persistent pipeline_state.json, syncing with catalog and disk-verified 40-question sets."""
    catalog = scan_catalog(pack_path)
    catalog_ids = {str(s["id"]) for s in catalog}

    if state_path.exists():
        try:
            state = json.loads(state_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            state = {}
    else:
        state = {}

    completed: dict[str, Any] = dict(state.get("completed") or {})
    failed: dict[str, Any] = dict(state.get("failed") or {})

    disk_completed = _detect_completed_on_disk(pack_path=pack_path, deep_dir=deep_dir)
    for sid, meta in disk_completed.items():
        if sid in catalog_ids and sid not in completed:
            completed[sid] = meta
            failed.pop(sid, None)

    pack = load_quiz_pack(pack_path)
    pending_ids = [
        str(s["id"])
        for s in catalog
        if str(s["id"]) not in completed
    ]

    normalized_state = {
        "updatedAt": _utc_now_iso(),
        "batchSize": batch_size,
        "totalShows": len(catalog),
        "completedCount": len(completed),
        "failedCount": len(failed),
        "pendingCount": len(pending_ids),
        "totalPackQuestions": len(pack.get("questions") or []),
        "completed": completed,
        "failed": failed,
    }
    _atomic_write_state(state_path, normalized_state)
    return normalized_state, catalog


def trigger_app_refresh(app_url: str = DEFAULT_APP_URL, timeout_sec: float = 4.0) -> str:
    """Triggers a lightweight refresh/health-check ping against the running local app server."""
    if not app_url:
        return "skipped"
    try:
        resp = requests.get(app_url, timeout=timeout_sec)
        return f"http_{resp.status_code}"
    except requests.RequestException as exc:
        return f"unreachable ({type(exc).__name__})"


def run_autonomous_queue(
    client: GeminiClient | None,
    state_path: Path = DEFAULT_STATE_PATH,
    pack_path: Path = QUIZ_PACK_PATH,
    deep_dir: Path = DEEP_QUESTIONS_DIR,
    batch_size: int = 3,
    pause_sec: float = 2.0,
    max_show_retries: int = 2,
    retry_failed: bool = False,
    max_batches: int = 0,
    use_wikimedia: bool = True,
    app_url: str = DEFAULT_APP_URL,
    show_processor: Callable[[dict[str, Any]], dict[str, Any]] | None = None,
    refresh_hook: Callable[[str], str] | None = None,
    sleep_fn: Callable[[float], None] = time.sleep,
) -> dict[str, Any]:
    """Runs the unattended batch-3 queue until all pending shows finish (or max_batches reached)."""
    state, catalog = load_or_init_state(
        state_path=state_path,
        pack_path=pack_path,
        deep_dir=deep_dir,
        batch_size=batch_size,
    )

    if show_processor is None:
        if client is None:
            raise ValueError("Either `client` or `show_processor` must be provided.")

        def _default_processor(show: dict[str, Any]) -> dict[str, Any]:
            return generate_show_questions(
                show=show,
                client=client,
                use_wikimedia=use_wikimedia,
            )

        show_processor = _default_processor

    refresh_fn = refresh_hook or trigger_app_refresh

    completed: dict[str, Any] = state["completed"]
    failed: dict[str, Any] = state["failed"]

    queue = [
        show
        for show in catalog
        if str(show["id"]) not in completed
        and (retry_failed or str(show["id"]) not in failed)
    ]

    batches_run = 0
    session_completed: list[str] = []
    session_failed: list[str] = []

    for start in range(0, len(queue), batch_size):
        if max_batches > 0 and batches_run >= max_batches:
            break

        batch = queue[start : start + batch_size]
        batches_run += 1
        batch_done: list[str] = []
        batch_errors: list[str] = []

        print(
            f"\n=== BATCH {batches_run} ({len(batch)} yapım): "
            f"{', '.join(str(s['id']) for s in batch)} ===",
            flush=True,
        )

        for show in batch:
            sid = str(show["id"])
            title_tr = str((show.get("title") or {}).get("tr") or sid)
            last_err: str | None = None

            for attempt in range(1, max_show_retries + 1):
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
                    batch_done.append(sid)
                    session_completed.append(sid)
                    last_err = None
                    break
                except Exception as exc:  # noqa: BLE001 — isolate single-show failure
                    last_err = f"{type(exc).__name__}: {exc}"
                    print(
                        f"  [WARN] {sid} ({title_tr}) deneme {attempt}/{max_show_retries} başarısız: {last_err}",
                        flush=True,
                    )
                    if attempt < max_show_retries and pause_sec > 0:
                        sleep_fn(min(pause_sec, 2.0))

            if last_err is not None:
                failed[sid] = {
                    "failedAt": _utc_now_iso(),
                    "title_tr": title_tr,
                    "attempts": max_show_retries,
                    "error": last_err,
                }
                batch_errors.append(sid)
                session_failed.append(sid)
                print(
                    f"  [SKIP] {sid} ({title_tr}) atlandı, kuyruk devam ediyor.",
                    flush=True,
                )

            # Persist state after EVERY show for crash-safe resume
            pack_now = load_quiz_pack(pack_path)
            remaining_now = sum(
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
                    "pendingCount": remaining_now,
                    "totalPackQuestions": len(pack_now.get("questions") or []),
                    "completed": completed,
                    "failed": failed,
                }
            )
            _atomic_write_state(state_path, state)

        refresh_status = refresh_fn(app_url)
        print(
            f"[BATCH {batches_run} ÖZET] Tamamlanan: {batch_done} | Atlanan: {batch_errors} | "
            f"Toplam aktif soru: {state['totalPackQuestions']} | "
            f"Kalan yapım: {state['pendingCount']} | App yenileme: {refresh_status}",
            flush=True,
        )

        has_more = (start + batch_size) < len(queue) and (
            max_batches == 0 or batches_run < max_batches
        )
        if has_more and pause_sec > 0:
            sleep_fn(pause_sec)

    final_summary = {
        "batchesRun": batches_run,
        "sessionCompleted": session_completed,
        "sessionFailed": session_failed,
        "totalCompleted": state["completedCount"],
        "totalFailed": state["failedCount"],
        "skippedShowIds": sorted(failed.keys()),
        "remainingPending": state["pendingCount"],
        "totalPackQuestions": state["totalPackQuestions"],
        "statePath": str(state_path),
    }
    print("\n=== OTONOM KUYRUK GENEL ÖZETİ ===", flush=True)
    print(json.dumps(final_summary, ensure_ascii=False, indent=2), flush=True)
    return final_summary


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="QuiZapp Autonomous Batch-3 Question Factory Queue Runner."
    )
    parser.add_argument("--status", action="store_true", help="Sync and display pipeline_state.json status.")
    parser.add_argument("--batch-size", type=int, default=3, help="Shows per batch (default: 3).")
    parser.add_argument("--pause-sec", type=float, default=2.0, help="Seconds to pause between batches (default: 2).")
    parser.add_argument("--max-retries", type=int, default=2, help="Max retries per show before skipping (default: 2).")
    parser.add_argument("--max-batches", type=int, default=0, help="Stop after N batches (0 = run until queue ends).")
    parser.add_argument("--retry-failed", action="store_true", help="Re-include previously failed showIds.")
    parser.add_argument("--model", default=DEFAULT_MODEL, help=f"Gemini model (default: {DEFAULT_MODEL}).")
    parser.add_argument("--api-key", default=None, help="Gemini API key (or set GEMINI_API_KEY).")
    parser.add_argument("--app-url", default=DEFAULT_APP_URL, help=f"Local app URL for batch refresh (default: {DEFAULT_APP_URL}).")
    parser.add_argument("--no-wikimedia", action="store_true", help="Disable live Wikimedia Commons lookups.")
    args = parser.parse_args(argv)

    if args.status:
        state, _ = load_or_init_state(batch_size=args.batch_size)
        summary = {
            "totalShows": state["totalShows"],
            "completedCount": state["completedCount"],
            "failedCount": state["failedCount"],
            "pendingCount": state["pendingCount"],
            "totalPackQuestions": state["totalPackQuestions"],
            "completedIds": sorted(state["completed"].keys()),
            "failedIds": sorted(state["failed"].keys()),
            "statePath": str(DEFAULT_STATE_PATH),
        }
        print(json.dumps(summary, ensure_ascii=False, indent=2))
        return 0

    client = GeminiClient(api_key=args.api_key, model=args.model)
    run_autonomous_queue(
        client=client,
        batch_size=args.batch_size,
        pause_sec=args.pause_sec,
        max_show_retries=args.max_retries,
        retry_failed=args.retry_failed,
        max_batches=args.max_batches,
        use_wikimedia=not args.no_wikimedia,
        app_url=args.app_url,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
