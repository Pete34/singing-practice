"""Word-level lyric transcription with faster-whisper."""

from __future__ import annotations

from pathlib import Path


def transcribe_lyrics(
    vocals_path: Path,
    *,
    model_size: str = "small",
    language: str | None = None,
) -> list[dict]:
    from faster_whisper import WhisperModel

    model = WhisperModel(model_size, device="cpu", compute_type="int8")
    segments, _info = model.transcribe(
        str(vocals_path),
        language=language,
        word_timestamps=True,
        vad_filter=True,
        vad_parameters={"min_silence_duration_ms": 400},
        condition_on_previous_text=False,
    )

    lyrics: list[dict] = []
    for segment in segments:
        words = segment.words or []
        for word in words:
            text = (word.word or "").strip()
            if not text:
                continue
            lyrics.append(
                {
                    "start": round(float(word.start), 3),
                    "end": round(float(word.end), 3),
                    "word": text,
                }
            )
    return lyrics
