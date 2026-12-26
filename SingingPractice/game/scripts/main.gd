extends Node2D

## Vocal game: load the chosen prepared song, score live singing, then show results.

@onready var instrumental_player: AudioStreamPlayer = $InstrumentalPlayer
@onready var vocals_player: AudioStreamPlayer = $VocalsPlayer
@onready var mic_player: AudioStreamPlayer = $MicPlayer
@onready var boom_particles: CPUParticles2D = $BoomParticles
@onready var visualizer: BackgroundVisualizer = $UI/Root/Visualizer
@onready var highway: VocalHighway = $UI/Root/Highway
@onready var lyrics_display: LyricsDisplay = $UI/Root/Lyrics
@onready var play_button: Button = $UI/Root/TopBar/PlayButton
@onready var menu_button: Button = $UI/Root/TopBar/MenuButton
@onready var calibrate_button: Button = $UI/Root/TopBar/CalibrateButton
@onready var guide_slider: HSlider = $UI/Root/Controls/GuideSlider
@onready var score_label: Label = $UI/Root/Hud/ScoreLabel
@onready var streak_label: Label = $UI/Root/Hud/StreakLabel
@onready var multiplier_label: Label = $UI/Root/Hud/MultiplierLabel
@onready var pitch_label: Label = $UI/Root/Hud/PitchLabel
@onready var status_label: Label = $UI/Root/StatusLabel
@onready var title_label: Label = $UI/Root/TopBar/TitleLabel
@onready var calibration: CalibrationPopup = $UI/Root/CalibrationPopup

var detector := PitchDetector.new()
var chart: Dictionary = {}
var playing: bool = false
var score: float = 0.0
var streak: int = 0
var longest_streak: int = 0
var notes_hit: int = 0
var multiplier: int = 1
var _note_hit_time: Dictionary = {}
var _note_resolved: Dictionary = {}
var _song_title: String = ""
var _fallback_time: float = 0.0
var _song_duration: float = 0.0


func _ready() -> void:
	_setup_mic()
	highway.boom_requested.connect(_on_boom)
	guide_slider.value = GameState.guide_volume
	guide_slider.value_changed.connect(_on_guide_changed)
	play_button.pressed.connect(_on_play_pressed)
	menu_button.pressed.connect(_on_menu_pressed)
	calibrate_button.pressed.connect(_on_calibrate_pressed)
	calibration.closed.connect(_on_calibration_closed)
	_on_guide_changed(guide_slider.value)
	detector.set_noise_gate(GameState.noise_gate)
	_load_selected_song()
	_update_hud()


func _exit_tree() -> void:
	mic_player.stop()
	instrumental_player.stop()
	vocals_player.stop()


func _process(delta: float) -> void:
	detector.poll()
	var time := _judged_time()
	highway.update_playback(time, detector.current_midi, detector.current_confidence)
	lyrics_display.update_time(time)
	if playing:
		_fallback_time += delta
		_update_score(delta, time)
		var finished := (not instrumental_player.playing and _song_time() > 0.05) or (
			_song_duration > 0.0 and _song_time() >= _song_duration + 0.15
		)
		if finished:
			_finish_song()
	_update_pitch_label()


func _setup_mic() -> void:
	var capture := MicSetup.start(mic_player)
	if capture == null:
		status_label.text = "MicInput bus missing. Check default_bus_layout.tres."
		return
	detector.setup(capture)
	detector.set_noise_gate(GameState.noise_gate)


func _load_selected_song() -> void:
	var song_name := GameState.selected_song
	if song_name == "":
		var songs := SongLoader.list_songs()
		if songs.is_empty():
			status_label.text = "No prepared songs found. Return to the song list."
			play_button.disabled = true
			return
		song_name = songs[0]
		GameState.selected_song = song_name

	var loaded := SongLoader.load_song(song_name)
	if not loaded.ok:
		status_label.text = str(loaded.error)
		play_button.disabled = true
		return

	chart = loaded.chart
	instrumental_player.stream = loaded.instrumental
	vocals_player.stream = loaded.vocals
	instrumental_player.bus = "Instrumental"
	highway.set_chart(chart)
	lyrics_display.set_lyrics(chart.get("lyrics", []))
	_song_title = str(chart.get("title", song_name))
	_song_duration = float(chart.get("duration", 0.0))
	title_label.text = _song_title
	status_label.text = "Press Play, then sing the glowing bars."
	play_button.disabled = false
	_reset_score()


func _on_play_pressed() -> void:
	if instrumental_player.stream == null:
		return
	if playing:
		_stop_playback()
		play_button.text = "Play"
		status_label.text = "Paused"
		return
	_reset_score()
	_fallback_time = 0.0
	instrumental_player.play()
	vocals_player.play()
	playing = true
	play_button.text = "Stop"
	status_label.text = "Sing the glowing bars. Octave does not matter."


func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _on_calibrate_pressed() -> void:
	calibration.open_popup(mic_player)


func _on_calibration_closed() -> void:
	detector.set_noise_gate(GameState.noise_gate)
	detector.setup(MicSetup.start(mic_player))


func _stop_playback() -> void:
	playing = false
	instrumental_player.stop()
	vocals_player.stop()
	play_button.text = "Play"


func _finish_song() -> void:
	playing = false
	_resolve_remaining_notes()
	var total := int(chart.get("notes", []).size())
	var accuracy := 0.0 if total == 0 else 100.0 * float(notes_hit) / float(total)
	GameState.store_results(_song_title, int(score), accuracy, longest_streak, notes_hit, total)
	get_tree().change_scene_to_file("res://scenes/results.tscn")


func _song_time() -> float:
	if not playing and not instrumental_player.playing:
		return 0.0
	var playback := 0.0
	if instrumental_player.playing:
		playback = instrumental_player.get_playback_position() + AudioServer.get_time_since_last_mix()
	# Dummy or stalled audio drivers never advance playback; keep the highway moving.
	if playback <= 0.01 and playing:
		return _fallback_time
	return playback


func _judged_time() -> float:
	return maxf(0.0, _song_time() - GameState.latency_seconds())


func _on_guide_changed(value: float) -> void:
	GameState.guide_volume = value
	var linear := clampf(value / 100.0, 0.0, 1.0)
	vocals_player.volume_db = -80.0 if linear <= 0.001 else linear_to_db(linear)


func _on_boom(at_position: Vector2) -> void:
	boom_particles.global_position = highway.global_position + at_position
	boom_particles.restart()
	boom_particles.emitting = true


func _update_score(delta: float, time: float) -> void:
	var notes: Array = chart.get("notes", [])
	for i in range(notes.size()):
		var note: Dictionary = notes[i]
		var start := float(note.start)
		var end := float(note.end)
		if time < start:
			continue
		var key := str(i)
		var active := highway.active_note()
		var same_note := (
			not active.is_empty()
			and is_equal_approx(float(active.start), start)
			and is_equal_approx(float(active.end), end)
		)
		if time <= end and highway.locked and same_note:
			_note_hit_time[key] = float(_note_hit_time.get(key, 0.0)) + delta
			score += 120.0 * float(multiplier) * delta
		if time > end and not _note_resolved.has(key):
			_resolve_note(key, start, end)
	_update_hud()


func _resolve_remaining_notes() -> void:
	var notes: Array = chart.get("notes", [])
	for i in range(notes.size()):
		var key := str(i)
		if _note_resolved.has(key):
			continue
		var note: Dictionary = notes[i]
		_resolve_note(key, float(note.start), float(note.end))


func _resolve_note(key: String, start: float, end: float) -> void:
	_note_resolved[key] = true
	var duration := maxf(0.05, end - start)
	var hit_ratio := float(_note_hit_time.get(key, 0.0)) / duration
	if hit_ratio >= 0.35:
		notes_hit += 1
		streak += 1
		longest_streak = maxi(longest_streak, streak)
		score += 250.0 * float(multiplier)
		visualizer.flash_streak()
	else:
		streak = 0
	multiplier = _multiplier_for_streak(streak)


func _multiplier_for_streak(value: int) -> int:
	if value >= 30:
		return 4
	if value >= 20:
		return 3
	if value >= 10:
		return 2
	return 1


func _reset_score() -> void:
	score = 0.0
	streak = 0
	longest_streak = 0
	notes_hit = 0
	multiplier = 1
	_note_hit_time.clear()
	_note_resolved.clear()
	_update_hud()


func _update_hud() -> void:
	score_label.text = "SCORE  %d" % int(score)
	streak_label.text = "STREAK  %d" % streak
	multiplier_label.text = "x%d" % multiplier


func _update_pitch_label() -> void:
	if is_finite(detector.current_midi):
		pitch_label.text = "YOU  %s   conf %.2f" % [_midi_name(detector.current_midi), detector.current_confidence]
	else:
		pitch_label.text = "YOU  --   gate %.3f   latency %d ms" % [detector.noise_gate, int(round(GameState.latency_ms))]


func _midi_name(midi: float) -> String:
	var names := ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
	var rounded := int(round(midi))
	var pc := posmod(rounded, 12)
	var octave := int(rounded / 12) - 1
	return "%s%d" % [names[pc], octave]
