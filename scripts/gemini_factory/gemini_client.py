from __future__ import annotations

import json
import os
import re
import time
from typing import Any

import requests

from .config import DEFAULT_MODEL, GEMINI_API_BASE


def extract_json_payload(raw_text: str) -> Any:
    """Extracts a JSON object or array from Gemini text output."""
    cleaned = raw_text.strip()
    fence_match = re.search(r"```(?:json)?\s*([\s\S]*?)```", cleaned, re.IGNORECASE)
    if fence_match:
        cleaned = fence_match.group(1).strip()

    try:
        return json.loads(cleaned)
    except json.JSONDecodeError:
        pass

    for open_ch, close_ch in (("[", "]"), ("{", "}")):
        start = cleaned.find(open_ch)
        end = cleaned.rfind(close_ch)
        if start != -1 and end > start:
            candidate = cleaned[start : end + 1]
            try:
                return json.loads(candidate)
            except json.JSONDecodeError:
                continue

    raise ValueError(f"Could not extract valid JSON from Gemini output: {raw_text[:280]}")


def _extract_retry_delay_sec(response_text: str, default_sec: float) -> float:
    """Reads server-suggested retryDelay (e.g., '38s' or 'retry in 38.2s') from 429 responses."""
    m = re.search(r'"retryDelay"\s*:\s*"(\d+(?:\.\d+)?)s"', response_text)
    if m:
        return min(90.0, float(m.group(1)) + 1.5)
    m2 = re.search(r"retry in (\d+(?:\.\d+)?)s", response_text, re.IGNORECASE)
    if m2:
        return min(90.0, float(m2.group(1)) + 1.5)
    return default_sec


class GeminiClient:
    """Rate-limit-aware Google Gemini API client with automatic retryDelay backoff."""

    def __init__(
        self,
        api_key: str | None = None,
        model: str | None = None,
        timeout_sec: int = 120,
        max_retries: int = 5,
        min_request_interval_sec: float = 4.5,
    ) -> None:
        self.api_key = (api_key or os.environ.get("GEMINI_API_KEY") or "").strip()
        if not self.api_key or "..." in self.api_key or self.api_key.startswith("GERCEK"):
            raise EnvironmentError(
                "GEMINI_API_KEY geçerli değil (örnek 'AIza...' yerine gerçek Google AI Studio anahtarını yaz)."
            )
        self.model = (model or os.environ.get("GEMINI_MODEL") or DEFAULT_MODEL).strip()
        self.timeout_sec = timeout_sec
        self.max_retries = max_retries
        self.min_request_interval_sec = max(0.0, min_request_interval_sec)
        self._last_request_ts = 0.0
        self.session = requests.Session()

    def _pace(self) -> None:
        if self.min_request_interval_sec <= 0:
            return
        elapsed = time.monotonic() - self._last_request_ts
        if elapsed < self.min_request_interval_sec:
            time.sleep(self.min_request_interval_sec - elapsed)

    def generate_json(
        self,
        system_instruction: str,
        user_prompt: str,
        temperature: float = 0.35,
    ) -> Any:
        url = f"{GEMINI_API_BASE}/{self.model}:generateContent"
        payload = {
            "systemInstruction": {"parts": [{"text": system_instruction}]},
            "contents": [{"role": "user", "parts": [{"text": user_prompt}]}],
            "generationConfig": {
                "temperature": temperature,
                "responseMimeType": "application/json",
            },
        }

        last_error: Exception | None = None
        for attempt in range(1, self.max_retries + 1):
            try:
                self._pace()
                self._last_request_ts = time.monotonic()
                resp = self.session.post(
                    url,
                    params={"key": self.api_key},
                    json=payload,
                    timeout=self.timeout_sec,
                )
                if resp.status_code in (429, 500, 502, 503, 504):
                    wait_sec = _extract_retry_delay_sec(
                        resp.text,
                        default_sec=min(60.0, float(4 * (2 ** attempt))),
                    )
                    last_error = RuntimeError(
                        f"Gemini HTTP {resp.status_code}: {resp.text[:320]}"
                    )
                    if attempt < self.max_retries:
                        print(
                            f"    [RATE-LIMIT] HTTP {resp.status_code}, {wait_sec:.1f}s bekleniyor (deneme {attempt}/{self.max_retries})...",
                            flush=True,
                        )
                        time.sleep(wait_sec)
                    continue

                if 400 <= resp.status_code < 500 and resp.status_code != 429:
                    raise RuntimeError(
                        f"Gemini HTTP {resp.status_code} (tekrar denenmiyor): {resp.text[:360]}"
                    )

                resp.raise_for_status()
                body = resp.json()
                candidates = body.get("candidates") or []
                if not candidates:
                    raise RuntimeError(f"Empty Gemini candidates: {body}")

                parts = candidates[0].get("content", {}).get("parts") or []
                text = "".join(p.get("text", "") for p in parts if isinstance(p, dict))
                if not text.strip():
                    raise RuntimeError("Gemini returned empty text part.")

                return extract_json_payload(text)
            except (requests.RequestException, ValueError, RuntimeError) as exc:
                last_error = exc
                if attempt < self.max_retries:
                    time.sleep(min(30.0, float(2 ** attempt)))

        raise RuntimeError(f"Gemini request failed after {self.max_retries} attempts: {last_error}")
