# Vocal Highway

Godot 4 (GDScript, 2D, 1280x720) karaoke game. It loads a prepared song from `../songs/<song_name>/` and plays `instrumental.wav` and `vocals.wav` against `chart.json`.

## Open and run

1. Prepare at least one song from the `SingingPractice` folder:

```bash
python -m prep path/to/song.mp3 --fast
```

2. Install [Godot 4.4+](https://godotengine.org/download) (4.8 works).
3. Open Godot, choose **Import**, and select `SingingPractice/game/project.godot`.
4. Press **F5** or the Play button.

From a terminal:

```bash
godot --path SingingPractice/game
```

The game scans `../songs/` for folders that contain `instrumental.wav`, `vocals.wav`, and `chart.json`.

Headless load check:

```bash
godot --headless --path SingingPractice/game -s res://scripts/check_load.gd
```

## Play

- Pick a song, then press **Play**.
- **Guide vocal** blends `vocals.wav` from 0% to 100%.
- **Noise gate** ignores quiet mic input.
- Sing the scrolling bars. Matching is octave-agnostic, within 0.6 semitone.
- Locking onto a note brightens the bar, fires a boom burst, and raises score and streak.

Microphone input must be allowed by the OS. The `MicInput` bus is muted so you do not hear yourself.

## Project layout

- `project.godot` — 1280x720, mic input enabled
- `default_bus_layout.tres` — muted `MicInput` bus with `AudioEffectCapture`
- `scenes/main.tscn` — players, highway, lyrics, HUD
- `scripts/song_loader.gd` — loads `../songs/<song_name>/`
- `scripts/pitch_detector.gd` — YIN detector
- `scripts/vocal_highway.gd` — scrolling notes and pitch cursor
- `scripts/lyrics_display.gd` — current and upcoming lyric lines
- `scripts/main.gd` — playback, scoring, boom feedback
