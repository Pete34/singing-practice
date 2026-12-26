"""CLI: turn a local MP3/WAV into songs/<song_name>/."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

from prep.audio_util import require_audio_file, sanitize_song_name
from prep.chart import build_chart, write_chart
from prep.lyrics import transcribe_lyrics
from prep.pitch import extract_pitch
from prep.separate import DEFAULT_MODEL, FAST_MODEL, separate_song


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="prep",
        description=(
            "Separate a local song, extract vocal notes and lyrics, "
            "and write a playable folder under songs/<song_name>/."
        ),
    )
    parser.add_argument("audio", type=Path, help="Local MP3 or WAV file")
    parser.add_argument(
        "--fast",
        action="store_true",
        help="Use Demucs (htdemucs) instead of the default BS-RoFormer vocal model",
    )
    parser.add_argument(
        "--name",
        help="Song folder name. Defaults to the input filename stem.",
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=Path("songs"),
        help="Parent directory for song folders (default: songs)",
    )
    parser.add_argument(
        "--whisper-model",
        default="small",
        help="faster-whisper model size (default: small)",
    )
    parser.add_argument(
        "--language",
        default=None,
        help="Optional language code for transcription, e.g. en",
    )
    return parser


def prepare_song(
    audio: Path,
    *,
    fast: bool = False,
    name: str | None = None,
    output_dir: Path = Path("songs"),
    whisper_model: str = "small",
    language: str | None = None,
) -> Path:
    audio_path = require_audio_file(audio)
    song_name = sanitize_song_name(name or audio_path.stem)
    song_dir = output_dir.expanduser().resolve() / song_name
    song_dir.mkdir(parents=True, exist_ok=True)

    print(f"Separating {audio_path.name} -> {song_dir}", flush=True)
    _instrumental, vocals = separate_song(audio_path, song_dir, fast=fast)

    print("Extracting vocal pitch...", flush=True)
    pitch = extract_pitch(vocals, fast=fast)

    print("Transcribing lyrics...", flush=True)
    lyrics = transcribe_lyrics(
        vocals, model_size=whisper_model, language=language
    )

    chart = build_chart(
        title=name or audio_path.stem,
        vocals_path=vocals,
        notes=pitch["notes"],
        pitch_curve=pitch["pitch_curve"],
        lyrics=lyrics,
        min_midi=pitch["min_midi"],
        max_midi=pitch["max_midi"],
        pitch_method=pitch["method"],
        separator_model=FAST_MODEL if fast else DEFAULT_MODEL,
    )
    chart_path = write_chart(song_dir, chart)
    print(f"Wrote {chart_path}", flush=True)
    print(
        f"Notes: {len(chart['notes'])}  "
        f"Lyrics: {len(chart['lyrics'])}  "
        f"Duration: {chart['duration']}s",
        flush=True,
    )
    return song_dir


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        prepare_song(
            args.audio,
            fast=args.fast,
            name=args.name,
            output_dir=args.output_dir,
            whisper_model=args.whisper_model,
            language=args.language,
        )
    except Exception as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    return 0
