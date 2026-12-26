extends Node2D

## Vocal game: load a prepared song, play synced stems, score live singing.

@onready var instrumental_player: AudioStreamPlayer = $InstrumentalPlayer
@onready var vocals_player: AudioStreamPlayer = $VocalsPlayer
@onready var mic_player: AudioStreamPlayer = $MicPlayer
@onready var boom_particles: CPUParticles2D = $BoomParticles
@onready var highway: VocalHighway = $UI/Root/Highway
@onready var lyrics_display: LyricsDisplay = $UI/Root/Lyrics
@onready var song_select: OptionButton = $UI/Root/TopBar/SongSelect
@onready var play_button: Button = $UI/Root/TopBar/PlayButton
@onready var guide_slider: HSlider = $UI/Root/Controls/GuideSlider
@onready var gate_slider: HSlider = $UI/Root/Controls/GateSlider
@onready var score_label: Label = $UI/Root/Hud/ScoreLabel
@onready var streak_label: Label = $UI/Root/Hud/StreakLabel
@onready var multiplier_label: Label = $UI/Root/Hud/MultiplierLabel
@onready var pitch_label: Label = $UI/Root/Hud/PitchLabel
@onready var status_label: Label = $UI/Root/StatusLabel
@onready var title_label: Label = $UI/Root/TopBar/TitleLabel

var detector := PitchDetector.new()
var chart: Dictionary = {}
var playing: bool = false
var score: float = 0.0
var streak: int = 0
var multiplier: int = 1
var _note_hit_time: Dictionary = {}
var _note_resolved: Dictionary = {}
var _loaded_name: String = ""


func _ready() -> void:
	_setup_mic()
	highway.boom_requested.connect(_on_boom)
	guide_slider.value_changed.connect(_on_guide_changed)
	gate_slider.value_changed.connect(_on_gate_changed)
	play_button.pressed.connect(_on_play_pressed)
	song_select.item_selected.connect(_on_song_selected)
	_on_guide_changed(guide_slider.value)
	_on_gate_changed(gate_slider.value)
	_refresh_song_list()
	_update_hud()


func _exit_tree() -> void:
	mic_player.stop()
	instrumental_player.stop()
	vocals_player.stop()


func _process(delta: float) -> void:
	detector.poll()
	var time := _song_time()
	highway.update_playback(time, detector.current_midi, detector.current_confidence)
	lyrics_display.update_time(time)
	if playing:
		_update_score(delta, time)
		if not instrumental_player.playing and time > 0.05:
			_finish_song()
	_update_pitch_label()


func _setup_mic() -> void:
	var bus_index := AudioServer.get_bus_index("MicInput")
	if bus_index < 0:
		status_label.text = "MicInput bus missing. Check default_bus_layout.tres."
		return
	AudioServer.set_bus_mute(bus_index, true)
	var capture := AudioServer.get_bus_effect(bus_index, 0) as AudioEffectCapture
	detector.setup(capture)
	if mic_player.stream == null:
		mic_player.stream = AudioStreamMicrophone.new()
	mic_player.bus = "MicInput"
	mic_player.play()


func _refresh_song_list() -> void:
	song_select.clear()
	var songs := SongLoader.list_songs()
	if songs.is_empty():
		song_select.add_item("No prepared songs found")
		song_select.disabled = true
		play_button.disabled = true
		status_label.text = "Prepare a song first: python -m prep path/to/song.mp3"
		return

	song_select.disabled = false
	play_button.disabled = false
	for song_name in songs:
		song_select.add_item(song_name)
	_load_selected_song()


func _load_selected_song() -> void:
	if song_select.disabled or song_select.item_count == 0:
		return
	var song_name := song_select.get_item_text(song_select.selected)
	var loaded := SongLoader.load_song(song_name)
	if not loaded.ok:
		status_label.text = str(loaded.error)
		play_button.disabled = true
		return

	_stop_playback()
	_loaded_name = song_name
	chart = loaded.chart
	instrumental_player.stream = loaded.instrumental
	vocals_player.stream = loaded.vocals
	highway.set_chart(chart)
	lyrics_display.set_lyrics(chart.get("lyrics", []))
	title_label.text = str(chart.get("title", song_name))
	status_label.text = "Loaded %s  ·  sing into your mic and press Play" % song_name
	play_button.disabled = false
	_reset_score()


func _on_song_selected(_index: int) -> void:
	_load_selected_song()


func _on_play_pressed() -> void:
	if instrumental_player.stream == null:
		return
	if playing:
		_stop_playback()
		play_button.text = "Play"
		status_label.text = "Paused"
		return
	_reset_score()
	instrumental_player.play()
	vocals_player.play()
	playing = true
	play_button.text = "Stop"
	status_label.text = "Sing the glowing bars. Octave does not matter."


func _stop_playback() -> void:
	playing = false
	instrumental_player.stop()
	vocals_player.stop()
	play_button.text = "Play"


func _finish_song() -> void:
	playing = false
	play_button.text = "Play"
	status_label.text = "Song finished  ·  score %d" % int(score)


func _song_time() -> float:
	if not instrumental_player.playing:
		return 0.0
	return instrumental_player.get_playback_position() + AudioServer.get_time_since_last_mix()


func _on_guide_changed(value: float) -> void:
	var linear := clampf(value / 100.0, 0.0, 1.0)
	vocals_player.volume_db = -80.0 if linear <= 0.001 else linear_to_db(linear)


func _on_gate_changed(value: float) -> void:
	detector.set_noise_gate(value)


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
			_note_resolved[key] = true
			var duration := maxf(0.05, end - start)
			var hit_ratio := float(_note_hit_time.get(key, 0.0)) / duration
			if hit_ratio >= 0.35:
				streak += 1
				score += 250.0 * float(multiplier)
			else:
				streak = 0
			multiplier = _multiplier_for_streak(streak)
	_update_hud()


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
		pitch_label.text = "YOU  --   gate %.3f" % detector.noise_gate


func _midi_name(midi: float) -> String:
	var names := ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
	var rounded := int(round(midi))
	var pc := posmod(rounded, 12)
	var octave := int(rounded / 12) - 1
	return "%s%d" % [names[pc], octave]
