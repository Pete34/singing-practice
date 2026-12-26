"""Vocal / instrumental separation with audio-separator."""

from __future__ import annotations

import logging
import shutil
from pathlib import Path

from prep.audio_util import mix_stems, write_wav

DEFAULT_MODEL = "model_bs_roformer_ep_317_sdr_12.9755.ckpt"
FAST_MODEL = "htdemucs.yaml"
MODEL_DIR = Path("/tmp/audio-separator-models")

STEM_ALIASES = {
    "vocals": "vocals",
    "vocal": "vocals",
    "instrumental": "instrumental",
    "instrumentals": "instrumental",
    "no vocals": "instrumental",
    "drums": "drums",
    "bass": "bass",
    "other": "other",
    "guitar": "guitar",
    "piano": "piano",
}


def _stem_key(path: Path) -> str | None:
    name = path.stem.lower()
    for alias, key in STEM_ALIASES.items():
        token = f"({alias})"
        if token in name or name == alias or name.endswith(f"_{alias}"):
            return key
        if name.startswith(f"{alias}_") or f"_{alias}_" in name:
            return key
    return None


def _collect_stems(paths: list[Path]) -> dict[str, Path]:
    stems: dict[str, Path] = {}
    for path in paths:
        key = _stem_key(path)
        if key:
            stems[key] = path
    return stems


def separate_song(
    audio_path: Path,
    output_dir: Path,
    *,
    fast: bool = False,
) -> tuple[Path, Path]:
    """Write instrumental.wav and vocals.wav into output_dir."""
    from audio_separator.separator import Separator

    output_dir.mkdir(parents=True, exist_ok=True)
    work_dir = output_dir / ".stems"
    if work_dir.exists():
        shutil.rmtree(work_dir)
    work_dir.mkdir(parents=True, exist_ok=True)

    model_filename = FAST_MODEL if fast else DEFAULT_MODEL
    separator = Separator(
        log_level=logging.WARNING,
        model_file_dir=str(MODEL_DIR),
        output_dir=str(work_dir),
        output_format="WAV",
    )
    separator.load_model(model_filename=model_filename)

    output_names = {
        "Vocals": "vocals",
        "Instrumental": "instrumental",
        "Drums": "drums",
        "Bass": "bass",
        "Other": "other",
        "Guitar": "guitar",
        "Piano": "piano",
    }
    written = [Path(p) for p in separator.separate(str(audio_path), output_names)]
    written = [p if p.is_absolute() else work_dir / p for p in written]
    stems = _collect_stems(written)
    if not stems:
        stems = _collect_stems(sorted(work_dir.glob("*.wav")))

    vocals_src = stems.get("vocals")
    if vocals_src is None:
        raise RuntimeError(
            f"Separation did not produce a vocals stem. Files: {[p.name for p in written]}"
        )

    vocals_path = output_dir / "vocals.wav"
    instrumental_path = output_dir / "instrumental.wav"
    shutil.copy2(vocals_src, vocals_path)

    if "instrumental" in stems:
        shutil.copy2(stems["instrumental"], instrumental_path)
    else:
        mix_paths = [
            stems[name]
            for name in ("drums", "bass", "other", "guitar", "piano")
            if name in stems
        ]
        if not mix_paths:
            raise RuntimeError(
                "Separation produced vocals but no instrumental or backing stems."
            )
        mixed, sample_rate = mix_stems(mix_paths)
        write_wav(instrumental_path, mixed, sample_rate)

    shutil.rmtree(work_dir, ignore_errors=True)
    return instrumental_path, vocals_path
