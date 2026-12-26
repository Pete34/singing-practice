"""Extract, smooth, and segment a vocal pitch curve."""

from __future__ import annotations

from pathlib import Path

import numpy as np

HOP_SECONDS = 0.01
FMIN_HZ = 65.0
FMAX_HZ = 1000.0
CONFIDENCE_FLOOR = 0.21
MIN_NOTE_SECONDS = 0.08
MAX_GAP_SECONDS = 0.04
PITCH_TOLERANCE = 0.8


def hz_to_midi(hz: np.ndarray) -> np.ndarray:
    midi = np.full(hz.shape, np.nan, dtype=np.float64)
    valid = np.isfinite(hz) & (hz > 0)
    midi[valid] = 69.0 + 12.0 * np.log2(hz[valid] / 440.0)
    return midi


def _nan_median_filter(values: np.ndarray, window: int) -> np.ndarray:
    """Median-smooth voiced frames and leave unvoiced frames unvoiced."""
    if window < 3 or window % 2 == 0:
        window = 5
    radius = window // 2
    padded = np.pad(values, (radius, radius), constant_values=np.nan)
    out = np.array(values, dtype=np.float64, copy=True)
    for i in range(len(values)):
        if not np.isfinite(values[i]):
            continue
        chunk = padded[i : i + window]
        finite = chunk[np.isfinite(chunk)]
        out[i] = float(np.median(finite)) if finite.size else np.nan
    return out


def smooth_pitch(
    midi: np.ndarray,
    confidence: np.ndarray,
    hop_seconds: float = HOP_SECONDS,
) -> tuple[np.ndarray, np.ndarray]:
    """Remove brief glitches, octave jumps, and tiny voiced/unvoiced blips."""
    midi = np.asarray(midi, dtype=np.float64).copy()
    confidence = np.asarray(confidence, dtype=np.float64).copy()
    n = len(midi)
    if n == 0:
        return midi, confidence

    unvoiced = ~np.isfinite(midi) | (confidence < CONFIDENCE_FLOOR)
    midi[unvoiced] = np.nan
    confidence[unvoiced] = 0.0

    midi = _nan_median_filter(midi, 5)

    max_gap = max(1, int(round(MAX_GAP_SECONDS / hop_seconds)))
    min_island = max(1, int(round(0.03 / hop_seconds)))

    voiced = np.isfinite(midi)
    i = 0
    while i < n:
        if voiced[i]:
            i += 1
            continue
        j = i
        while j < n and not voiced[j]:
            j += 1
        gap = j - i
        left = midi[i - 1] if i > 0 else np.nan
        right = midi[j] if j < n else np.nan
        if (
            0 < gap <= max_gap
            and np.isfinite(left)
            and np.isfinite(right)
            and abs(left - right) <= 1.0
        ):
            fill = 0.5 * (left + right)
            midi[i:j] = fill
            confidence[i:j] = np.maximum(confidence[i:j], CONFIDENCE_FLOOR)
        i = j

    voiced = np.isfinite(midi)
    i = 0
    while i < n:
        if not voiced[i]:
            i += 1
            continue
        j = i
        while j < n and voiced[j]:
            j += 1
        if (j - i) < min_island:
            midi[i:j] = np.nan
            confidence[i:j] = 0.0
        i = j

    for i in range(1, n - 1):
        if not (np.isfinite(midi[i - 1]) and np.isfinite(midi[i]) and np.isfinite(midi[i + 1])):
            continue
        jump_prev = midi[i] - midi[i - 1]
        jump_next = midi[i + 1] - midi[i]
        if abs(jump_prev) >= 10 and abs(jump_next) >= 10 and abs(midi[i + 1] - midi[i - 1]) <= 1.5:
            midi[i] = 0.5 * (midi[i - 1] + midi[i + 1])

    return midi, confidence


def segment_notes(
    midi: np.ndarray,
    confidence: np.ndarray,
    hop_seconds: float = HOP_SECONDS,
) -> list[dict]:
    notes: list[dict] = []
    n = len(midi)
    i = 0
    while i < n:
        if not np.isfinite(midi[i]):
            i += 1
            continue
        start = i
        values = [float(midi[i])]
        confs = [float(confidence[i])]
        i += 1
        while i < n and np.isfinite(midi[i]):
            median = float(np.median(values))
            if abs(float(midi[i]) - median) > PITCH_TOLERANCE:
                break
            values.append(float(midi[i]))
            confs.append(float(confidence[i]))
            i += 1
        duration = (i - start) * hop_seconds
        if duration + 1e-9 < MIN_NOTE_SECONDS:
            continue
        notes.append(
            {
                "start": round(start * hop_seconds, 3),
                "end": round(i * hop_seconds, 3),
                "midi": int(round(float(np.median(values)))),
                "confidence": round(float(np.mean(confs)), 3),
            }
        )

    merged: list[dict] = []
    for note in notes:
        if (
            merged
            and merged[-1]["midi"] == note["midi"]
            and note["start"] - merged[-1]["end"] <= MAX_GAP_SECONDS
        ):
            prev = merged[-1]
            prev_dur = prev["end"] - prev["start"]
            note_dur = note["end"] - note["start"]
            total = prev_dur + note_dur
            prev["end"] = note["end"]
            prev["confidence"] = round(
                (prev["confidence"] * prev_dur + note["confidence"] * note_dur) / total,
                3,
            )
        else:
            merged.append(note)
    return merged


def pitch_curve_points(
    midi: np.ndarray,
    confidence: np.ndarray,
    hop_seconds: float = HOP_SECONDS,
) -> list[dict]:
    points: list[dict] = []
    for index, (value, conf) in enumerate(zip(midi, confidence, strict=True)):
        if not np.isfinite(value):
            continue
        points.append(
            {
                "time": round(index * hop_seconds, 3),
                "midi": round(float(value), 3),
                "confidence": round(float(conf), 3),
            }
        )
    return points


def _extract_torchcrepe(vocals_path: Path, fast: bool) -> tuple[np.ndarray, np.ndarray, float]:
    import librosa
    import torch
    import torchcrepe

    sample_rate = 16000
    waveform, _ = librosa.load(str(vocals_path), sr=sample_rate, mono=True)
    audio = torch.from_numpy(np.asarray(waveform, dtype=np.float32)).unsqueeze(0)
    hop_length = max(1, int(round(sample_rate * HOP_SECONDS)))
    device = "cuda:0" if torch.cuda.is_available() else "cpu"
    model = "tiny" if fast else "full"
    pitch, periodicity = torchcrepe.predict(
        audio,
        sample_rate,
        hop_length,
        FMIN_HZ,
        FMAX_HZ,
        model=model,
        batch_size=512 if device == "cpu" else 2048,
        device=device,
        return_periodicity=True,
    )
    pitch_np = pitch.squeeze(0).detach().cpu().numpy()
    conf_np = periodicity.squeeze(0).detach().cpu().numpy()
    hop_seconds = hop_length / float(sample_rate)
    return hz_to_midi(pitch_np), conf_np.astype(np.float64), hop_seconds


def _extract_pyin(vocals_path: Path) -> tuple[np.ndarray, np.ndarray, float]:
    import librosa

    sample_rate = 16000
    audio, _ = librosa.load(str(vocals_path), sr=sample_rate, mono=True)
    hop_length = max(1, int(round(sample_rate * HOP_SECONDS)))
    f0, voiced_flag, voiced_prob = librosa.pyin(
        audio,
        fmin=FMIN_HZ,
        fmax=FMAX_HZ,
        sr=sample_rate,
        hop_length=hop_length,
    )
    midi = hz_to_midi(np.asarray(f0, dtype=np.float64))
    confidence = np.asarray(voiced_prob, dtype=np.float64)
    unvoiced = ~np.asarray(voiced_flag, dtype=bool)
    midi[unvoiced] = np.nan
    confidence[unvoiced] = 0.0
    hop_seconds = hop_length / float(sample_rate)
    return midi, confidence, hop_seconds


def extract_pitch(vocals_path: Path, *, fast: bool = False) -> dict:
    try:
        midi, confidence, hop_seconds = _extract_torchcrepe(vocals_path, fast=fast)
        method = "torchcrepe"
    except Exception as exc:
        print(f"torchcrepe unavailable ({exc}); falling back to librosa.pyin", flush=True)
        midi, confidence, hop_seconds = _extract_pyin(vocals_path)
        method = "librosa.pyin"

    midi, confidence = smooth_pitch(midi, confidence, hop_seconds=hop_seconds)
    notes = segment_notes(midi, confidence, hop_seconds=hop_seconds)
    curve = pitch_curve_points(midi, confidence, hop_seconds=hop_seconds)
    voiced_midi = [note["midi"] for note in notes]
    return {
        "method": method,
        "hop_seconds": hop_seconds,
        "notes": notes,
        "pitch_curve": curve,
        "min_midi": min(voiced_midi) if voiced_midi else None,
        "max_midi": max(voiced_midi) if voiced_midi else None,
    }
