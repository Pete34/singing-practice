# Song prep CLI

Turn a local MP3 or WAV into a playable song folder:

```text
songs/<song_name>/
  instrumental.wav
  vocals.wav
  chart.json
```

`chart.json` stores song metadata, vocal note bars, the pitch curve, and word-level lyrics.

## Setup

FFmpeg must be on your `PATH`. Then install the Python dependencies from `SingingPractice`:

```bash
cd SingingPractice
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

The first run downloads the separation, pitch, and Whisper models. `av` is pinned below 19 because faster-whisper 1.2.1 still calls a PyAV argument that newer releases reject.

## Prepare a song

From the `SingingPractice` folder:

```bash
python -m prep path/to/song.mp3
python -m prep path/to/song.wav --fast
python -m prep path/to/song.mp3 --name "Night Drive" --whisper-model tiny --language en
```

- Default separation uses the BS-RoFormer vocal model `model_bs_roformer_ep_317_sdr_12.9755.ckpt`.
- `--fast` uses Demucs `htdemucs.yaml` and mixes the non-vocal stems into `instrumental.wav`.
- Pitch uses `torchcrepe`, with `librosa.pyin` as a fallback.
- Lyrics use `faster-whisper` with word timestamps.

## Verify the output JSON

```bash
python -m prep.verify_chart songs/<song_name>
python -m prep.test_pitch
```

The verifier checks that both WAV stems exist and that `chart.json` has `title`, `duration`, `min_midi`, `max_midi`, `notes`, `pitch_curve`, and `lyrics` in the expected shape.

## Play a prepared song

Open `SingingPractice/game/project.godot` in Godot 4 and run the main scene. The game loads `songs/<song_name>/` and plays a vocal highway against the chart. See `game/README.md` for controls.
