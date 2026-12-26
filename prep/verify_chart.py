"""Validate a prepared song folder and its chart.json."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

REQUIRED_TOP = (
    "title",
    "duration",
    "min_midi",
    "max_midi",
    "notes",
    "pitch_curve",
    "lyrics",
)
NOTE_KEYS = ("start", "end", "midi", "confidence")
CURVE_KEYS = ("time", "midi", "confidence")
LYRIC_KEYS = ("start", "end", "word")


class ChartError(ValueError):
    pass


def _require_keys(item: dict, keys: tuple[str, ...], label: str) -> None:
    missing = [key for key in keys if key not in item]
    if missing:
        raise ChartError(f"{label} missing keys: {', '.join(missing)}")


def _check_times(start: float, end: float, label: str, duration: float) -> None:
    if start < -0.05:
        raise ChartError(f"{label} start is negative: {start}")
    if end < start:
        raise ChartError(f"{label} end {end} is before start {start}")
    if start > duration + 0.25:
        raise ChartError(f"{label} start {start} is past duration {duration}")


def verify_song_dir(song_dir: Path) -> dict:
    song_dir = song_dir.expanduser().resolve()
    if not song_dir.is_dir():
        raise ChartError(f"Song folder not found: {song_dir}")

    for name in ("instrumental.wav", "vocals.wav", "chart.json"):
        path = song_dir / name
        if not path.is_file():
            raise ChartError(f"Missing {name} in {song_dir}")
        if path.stat().st_size <= 0:
            raise ChartError(f"{name} is empty")

    chart_path = song_dir / "chart.json"
    try:
        chart = json.loads(chart_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        raise ChartError(f"chart.json is not valid JSON: {exc}") from exc

    if not isinstance(chart, dict):
        raise ChartError("chart.json must be an object")
    _require_keys(chart, REQUIRED_TOP, "chart")

    if not isinstance(chart["title"], str) or not chart["title"].strip():
        raise ChartError("title must be a non-empty string")
    duration = chart["duration"]
    if not isinstance(duration, (int, float)) or duration <= 0:
        raise ChartError("duration must be a positive number")
    duration = float(duration)

    notes = chart["notes"]
    curve = chart["pitch_curve"]
    lyrics = chart["lyrics"]
    if not isinstance(notes, list) or not isinstance(curve, list) or not isinstance(lyrics, list):
        raise ChartError("notes, pitch_curve, and lyrics must be lists")

    midi_values: list[int] = []
    last_start = -1.0
    for index, note in enumerate(notes):
        if not isinstance(note, dict):
            raise ChartError(f"notes[{index}] must be an object")
        _require_keys(note, NOTE_KEYS, f"notes[{index}]")
        start = float(note["start"])
        end = float(note["end"])
        midi = note["midi"]
        confidence = float(note["confidence"])
        _check_times(start, end, f"notes[{index}]", duration)
        if start < last_start:
            raise ChartError("notes are not sorted by start time")
        last_start = start
        if not isinstance(midi, int):
            raise ChartError(f"notes[{index}].midi must be an integer")
        if not 0 <= midi <= 127:
            raise ChartError(f"notes[{index}].midi {midi} is outside 0-127")
        if not 0.0 <= confidence <= 1.0:
            raise ChartError(f"notes[{index}].confidence must be between 0 and 1")
        midi_values.append(midi)

    last_time = -1.0
    for index, point in enumerate(curve):
        if not isinstance(point, dict):
            raise ChartError(f"pitch_curve[{index}] must be an object")
        _require_keys(point, CURVE_KEYS, f"pitch_curve[{index}]")
        time = float(point["time"])
        if time < last_time:
            raise ChartError("pitch_curve is not sorted by time")
        last_time = time
        if time > duration + 0.25:
            raise ChartError(f"pitch_curve[{index}] time is past duration")
        confidence = float(point["confidence"])
        if not 0.0 <= confidence <= 1.0:
            raise ChartError(f"pitch_curve[{index}].confidence must be between 0 and 1")

    last_start = -1.0
    for index, lyric in enumerate(lyrics):
        if not isinstance(lyric, dict):
            raise ChartError(f"lyrics[{index}] must be an object")
        _require_keys(lyric, LYRIC_KEYS, f"lyrics[{index}]")
        start = float(lyric["start"])
        end = float(lyric["end"])
        _check_times(start, end, f"lyrics[{index}]", duration)
        if start < last_start:
            raise ChartError("lyrics are not sorted by start time")
        last_start = start
        if not isinstance(lyric["word"], str) or not lyric["word"].strip():
            raise ChartError(f"lyrics[{index}].word must be a non-empty string")

    min_midi = chart["min_midi"]
    max_midi = chart["max_midi"]
    if midi_values:
        if min_midi != min(midi_values) or max_midi != max(midi_values):
            raise ChartError("min_midi/max_midi do not match the note list")
    elif min_midi is not None or max_midi is not None:
        raise ChartError("min_midi/max_midi must be null when there are no notes")

    return chart


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="prep.verify_chart",
        description="Verify songs/<song_name>/chart.json and the stem WAVs.",
    )
    parser.add_argument("song_dir", type=Path, help="Path to songs/<song_name>")
    args = parser.parse_args(argv)
    try:
        chart = verify_song_dir(args.song_dir)
    except ChartError as exc:
        print(f"invalid: {exc}", file=sys.stderr)
        return 1
    print(
        f"ok: {chart['title']}  "
        f"duration={chart['duration']}s  "
        f"notes={len(chart['notes'])}  "
        f"lyrics={len(chart['lyrics'])}  "
        f"pitch_points={len(chart['pitch_curve'])}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
