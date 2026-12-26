"""Shared audio helpers."""

from __future__ import annotations

import re
from pathlib import Path

import numpy as np
import soundfile as sf

SUPPORTED_EXTENSIONS = {".mp3", ".wav"}


def sanitize_song_name(name: str) -> str:
    cleaned = re.sub(r"[^\w\s.-]", "", name, flags=re.UNICODE).strip()
    cleaned = re.sub(r"\s+", "_", cleaned)
    cleaned = cleaned.strip("._")
    if not cleaned:
        raise ValueError("Song name is empty after sanitizing.")
    return cleaned


def require_audio_file(path: Path) -> Path:
    resolved = path.expanduser().resolve()
    if not resolved.is_file():
        raise FileNotFoundError(f"Audio file not found: {path}")
    if resolved.suffix.lower() not in SUPPORTED_EXTENSIONS:
        raise ValueError(
            f"Unsupported audio type '{resolved.suffix}'. Use MP3 or WAV."
        )
    return resolved


def wav_duration_seconds(path: Path) -> float:
    info = sf.info(str(path))
    if info.samplerate <= 0:
        raise ValueError(f"Invalid sample rate in {path}")
    return float(info.frames) / float(info.samplerate)


def read_audio(path: Path) -> tuple[np.ndarray, int]:
    data, sample_rate = sf.read(str(path), always_2d=True, dtype="float32")
    return data, int(sample_rate)


def write_wav(path: Path, data: np.ndarray, sample_rate: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    sf.write(str(path), data, sample_rate, subtype="PCM_16")


def mix_stems(paths: list[Path]) -> tuple[np.ndarray, int]:
    if not paths:
        raise ValueError("No stems to mix.")

    mixed: np.ndarray | None = None
    sample_rate: int | None = None
    for path in paths:
        data, this_rate = read_audio(path)
        if sample_rate is None:
            sample_rate = this_rate
            mixed = np.zeros_like(data)
        elif this_rate != sample_rate:
            raise ValueError(f"Sample rate mismatch while mixing {path}")
        assert mixed is not None
        frames = min(len(mixed), len(data))
        if data.shape[1] != mixed.shape[1]:
            raise ValueError(f"Channel mismatch while mixing {path}")
        mixed = mixed[:frames]
        mixed += data[:frames]

    assert mixed is not None and sample_rate is not None
    peak = float(np.max(np.abs(mixed))) if mixed.size else 0.0
    if peak > 1.0:
        mixed = mixed / peak * 0.99
    return mixed, sample_rate
