"""Write chart.json for a prepared song folder."""

from __future__ import annotations

import json
from pathlib import Path

from prep.audio_util import wav_duration_seconds


def build_chart(
    *,
    title: str,
    vocals_path: Path,
    notes: list[dict],
    pitch_curve: list[dict],
    lyrics: list[dict],
    min_midi: int | None,
    max_midi: int | None,
    pitch_method: str,
    separator_model: str,
) -> dict:
    return {
        "title": title,
        "duration": round(wav_duration_seconds(vocals_path), 3),
        "min_midi": min_midi,
        "max_midi": max_midi,
        "notes": notes,
        "pitch_curve": pitch_curve,
        "lyrics": lyrics,
        "pitch_method": pitch_method,
        "separator_model": separator_model,
    }


def write_chart(song_dir: Path, chart: dict) -> Path:
    path = song_dir / "chart.json"
    path.write_text(json.dumps(chart, indent=2) + "\n", encoding="utf-8")
    return path
