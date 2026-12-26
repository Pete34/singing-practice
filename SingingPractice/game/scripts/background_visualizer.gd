class_name BackgroundVisualizer
extends Control

## Pulses with the instrumental spectrum and flashes on vocal streaks.

const BAR_COUNT := 28

var streak_flash: float = 0.0
var _spectrum: AudioEffectSpectrumAnalyzerInstance
var _levels: PackedFloat32Array = PackedFloat32Array()
var _pulse: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_levels.resize(BAR_COUNT)
	_levels.fill(0.0)
	var bus_index := AudioServer.get_bus_index("Instrumental")
	if bus_index >= 0:
		_spectrum = AudioServer.get_bus_effect_instance(bus_index, 0) as AudioEffectSpectrumAnalyzerInstance


func flash_streak() -> void:
	streak_flash = 1.0


func _process(delta: float) -> void:
	_pulse = 0.0
	if _spectrum:
		var min_hz := 30.0
		var max_hz := 12000.0
		for i in range(BAR_COUNT):
			var hz0 := min_hz * pow(max_hz / min_hz, float(i) / float(BAR_COUNT))
			var hz1 := min_hz * pow(max_hz / min_hz, float(i + 1) / float(BAR_COUNT))
			var magnitude := _spectrum.get_magnitude_for_frequency_range(hz0, hz1).length()
			var energy := clampf((60.0 + linear_to_db(magnitude + 0.0000001)) / 60.0, 0.0, 1.0)
			_levels[i] = lerpf(_levels[i], energy, 0.28)
			_pulse = maxf(_pulse, _levels[i])
	streak_flash = maxf(0.0, streak_flash - delta * 2.4)
	queue_redraw()


func _draw() -> void:
	var base := Color(0.045, 0.06, 0.11, 1.0)
	var pulse_color := Color(0.12, 0.22, 0.38, 1.0).lerp(Color(0.28, 0.16, 0.32, 1.0), _pulse)
	draw_rect(Rect2(Vector2.ZERO, size), base.lerp(pulse_color, 0.35 + 0.45 * _pulse), true)

	if streak_flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.82, 0.35, 0.08 + 0.16 * streak_flash), true)

	var bar_width := size.x / float(BAR_COUNT)
	for i in range(BAR_COUNT):
		var height := 40.0 + _levels[i] * (size.y * 0.42)
		var x := float(i) * bar_width
		var color := Color(0.35, 0.75, 0.95, 0.10 + 0.22 * _levels[i])
		if streak_flash > 0.0:
			color = color.lerp(Color(1.0, 0.78, 0.32, 0.28), streak_flash)
		draw_rect(Rect2(x + 3.0, size.y - height, bar_width - 6.0, height), color, true)
