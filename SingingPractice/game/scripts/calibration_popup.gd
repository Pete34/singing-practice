class_name CalibrationPopup
extends Control

## Live mic meter plus noise-gate and latency controls.

signal closed

@onready var meter: ProgressBar = $Panel/Meter
@onready var level_label: Label = $Panel/LevelLabel
@onready var gate_slider: HSlider = $Panel/GateSlider
@onready var latency_slider: HSlider = $Panel/LatencySlider
@onready var gate_value: Label = $Panel/GateValue
@onready var latency_value: Label = $Panel/LatencyValue
@onready var close_button: Button = $Panel/CloseButton

var detector := PitchDetector.new()
var _mic_player: AudioStreamPlayer


func _ready() -> void:
	visible = false
	_style_meter()
	gate_slider.value = GameState.noise_gate
	latency_slider.value = GameState.latency_ms
	gate_slider.value_changed.connect(_on_gate_changed)
	latency_slider.value_changed.connect(_on_latency_changed)
	close_button.pressed.connect(close_popup)
	_refresh_labels()


func _style_meter() -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.12, 0.16, 0.24, 1.0)
	track.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.35, 0.86, 0.72, 1.0)
	fill.set_corner_radius_all(4)
	meter.add_theme_stylebox_override("background", track)
	meter.add_theme_stylebox_override("fill", fill)


func open_popup(mic_player: AudioStreamPlayer) -> void:
	_mic_player = mic_player
	var capture := MicSetup.start(mic_player)
	detector.setup(capture)
	detector.set_noise_gate(GameState.noise_gate)
	gate_slider.value = GameState.noise_gate
	latency_slider.value = GameState.latency_ms
	visible = true
	_refresh_labels()


func close_popup() -> void:
	visible = false
	GameState.save_settings()
	closed.emit()


func _process(_delta: float) -> void:
	if not visible:
		return
	detector.poll()
	var level := clampf(detector.last_rms / 0.12, 0.0, 1.0)
	meter.value = level * 100.0
	if detector.last_rms < GameState.noise_gate:
		level_label.text = "Below gate  ·  rms %.3f" % detector.last_rms
	elif is_finite(detector.current_midi):
		level_label.text = "Hearing you  ·  rms %.3f  ·  midi %.1f" % [detector.last_rms, detector.current_midi]
	else:
		level_label.text = "Voice detected  ·  rms %.3f" % detector.last_rms


func _on_gate_changed(value: float) -> void:
	GameState.noise_gate = value
	detector.set_noise_gate(value)
	_refresh_labels()


func _on_latency_changed(value: float) -> void:
	GameState.latency_ms = value
	_refresh_labels()


func _refresh_labels() -> void:
	gate_value.text = "%.3f" % GameState.noise_gate
	latency_value.text = "%d ms" % int(round(GameState.latency_ms))
