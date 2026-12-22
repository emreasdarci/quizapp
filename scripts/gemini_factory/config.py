from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
from typing import Tuple

REPO_ROOT = Path(__file__).resolve().parents[2]
QUIZ_PACK_PATH = REPO_ROOT / "assets" / "data" / "quiz_pack.json"
DEEP_QUESTIONS_DIR = REPO_ROOT / "assets" / "data" / "deep_questions"

DEFAULT_MODEL = "gemini-4-neon"
GEMINI_API_BASE = "https://generativelanguage.googleapis.com/v1beta/models"

ALLOWED_AUDIO_TYPES: Tuple[str, ...] = (
    "character_voice",
    "sfx_clue",
    "episode_score",
)
ALLOWED_QUESTION_TYPES: Tuple[str, ...] = ("text", "image_clue", "audio_clue")
VISUAL_PROMPT_REQUIRED_PHRASE = "clean studio illustration, no text"
MAX_REPAIR_ROUNDS = 2


@dataclass(frozen=True)
class SliceSpec:
    slice_index: int
    start_num: int
    end_num: int
    difficulty: int
    text_count: int
    image_count: int
    audio_count: int

    @property
    def total(self) -> int:
        return self.text_count + self.image_count + self.audio_count

    def question_ids(self, show_id: str) -> list[str]:
        return [f"{show_id}_q{n:02d}" for n in range(self.start_num, self.end_num + 1)]

    def expected_types(self) -> list[str]:
        return (
            ["text"] * self.text_count
            + ["image_clue"] * self.image_count
            + ["audio_clue"] * self.audio_count
        )


SLICE_SPECS: Tuple[SliceSpec, ...] = (
    SliceSpec(slice_index=1, start_num=1, end_num=10, difficulty=1, text_count=6, image_count=2, audio_count=2),
    SliceSpec(slice_index=2, start_num=11, end_num=22, difficulty=2, text_count=7, image_count=3, audio_count=2),
    SliceSpec(slice_index=3, start_num=23, end_num=32, difficulty=3, text_count=6, image_count=2, audio_count=2),
    SliceSpec(slice_index=4, start_num=33, end_num=40, difficulty=4, text_count=5, image_count=1, audio_count=2),
)

TOTAL_QUESTIONS_PER_SHOW = sum(s.total for s in SLICE_SPECS)  # 40
