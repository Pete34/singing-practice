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

The song picker scans `../songs/` for folders that contain `instrumental.wav`, `vocals.wav`, and `chart.json`.

Headless load check:

```bash
godot --headless --path SingingPractice/game -s res://scripts/check_load.gd
```

## Play

- **Song List** shows every prepared song. **Prepare Song** opens a file picker and runs `python -m prep <file> --fast` through `OS.execute`, with a loading overlay.
- **Calibrate Mic** shows a live level meter, noise-gate slider, and latency offset in milliseconds.
- **Guide vocal** blends `vocals.wav` from 0% to 100%.
- The background visualizer pulses with the instrumental spectrum and flashes on vocal streaks.
- After the song, the results screen shows accuracy, longest streak, and score, with **Sing Again** and **Song List**.

Microphone input must be allowed by the OS. The `MicInput` bus is muted so you do not hear yourself. Prep looks for a Python interpreter in the repo `.venv`, then `python3`.

## Project layout

- `project.godot` — 1280x720, mic input enabled, starts on the song picker
- `default_bus_layout.tres` — muted `MicInput` bus and instrumental spectrum analyzer
- `scenes/menu.tscn` — song picker, prep launcher, calibration
- `scenes/main.tscn` — players, highway, lyrics, HUD, visualizer
- `scenes/results.tscn` — post-song results
- `scenes/calibration_popup.tscn` — mic calibration popup
- `scripts/song_loader.gd` — loads `../songs/<song_name>/`
- `scripts/prep_runner.gd` — launches `prep/` with `OS.execute`
- `scripts/pitch_detector.gd` — YIN detector
- `scripts/vocal_highway.gd` — scrolling notes and pitch cursor
- `scripts/lyrics_display.gd` — current and upcoming lyric lines
- `scripts/background_visualizer.gd` — spectrum bars and streak flash
- `scripts/main.gd` — playback, scoring, boom feedback
