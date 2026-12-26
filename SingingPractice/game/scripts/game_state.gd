extends Node

## Shared song choice, mic calibration, and last-run results.

const SETTINGS_PATH := "user://vocal_highway.cfg"

var selected_song: String = ""
var noise_gate: float = 0.012
var latency_ms: float = 0.0
var guide_volume: float = 35.0

var last_score: int = 0
var last_accuracy: float = 0.0
var last_longest_streak: int = 0
var last_notes_hit: int = 0
var last_notes_total: int = 0
var last_song_title: String = ""


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	noise_gate = float(config.get_value("mic", "noise_gate", noise_gate))
	latency_ms = float(config.get_value("mic", "latency_ms", latency_ms))
	guide_volume = float(config.get_value("audio", "guide_volume", guide_volume))


func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("mic", "noise_gate", noise_gate)
	config.set_value("mic", "latency_ms", latency_ms)
	config.set_value("audio", "guide_volume", guide_volume)
	config.save(SETTINGS_PATH)


func latency_seconds() -> float:
	return latency_ms / 1000.0


func store_results(
	song_title: String,
	score: int,
	accuracy: float,
	longest_streak: int,
	notes_hit: int,
	notes_total: int,
) -> void:
	last_song_title = song_title
	last_score = score
	last_accuracy = accuracy
	last_longest_streak = longest_streak
	last_notes_hit = notes_hit
	last_notes_total = notes_total
