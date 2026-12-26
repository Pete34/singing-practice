class_name VocalHighway
extends Control

## Scrolling pitch highway. Notes move right-to-left past a left-side Now playhead.

signal boom_requested(at_position: Vector2)

const PLAYHEAD_X := 92.0
const LOOKAHEAD := 4.0
const HIT_TOLERANCE := 0.6

var chart: Dictionary = {}
var song_time: float = 0.0
var player_midi: float = NAN
var player_confidence: float = 0.0
var locked: bool = false

var min_midi: float = 48.0
var max_midi: float = 72.0

var _notes: Array = []
var _trail: Array[Vector2] = []
var _display_midi: float = NAN
var _pulse: float = 0.0
var _was_locked: bool = false
var _note_styles_ready: bool = false
var _bar_style: StyleBoxFlat
var _bar_hit_style: StyleBoxFlat
var _bar_lock_style: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_style = _make_bar_style(Color(0.35, 0.72, 0.95, 0.88), Color(0.55, 0.88, 1.0, 0.35))
	_bar_hit_style = _make_bar_style(Color(0.98, 0.78, 0.28, 0.95), Color(1.0, 0.9, 0.45, 0.45))
	_bar_lock_style = _make_bar_style(Color(1.0, 0.96, 0.82, 1.0), Color(1.0, 0.95, 0.7, 0.7))
	_note_styles_ready = true


func set_chart(next_chart: Dictionary) -> void:
	chart = next_chart
	_notes = chart.get("notes", [])
	var raw_min: Variant = chart.get("min_midi", 48)
	var raw_max: Variant = chart.get("max_midi", 72)
	min_midi = float(raw_min) - 2.0 if raw_min != null else 46.0
	max_midi = float(raw_max) + 2.0 if raw_max != null else 74.0
	if max_midi - min_midi < 8.0:
		var mid := 0.5 * (min_midi + max_midi)
		min_midi = mid - 4.0
		max_midi = mid + 4.0
	_trail.clear()
	_display_midi = NAN
	queue_redraw()


func update_playback(time: float, midi: float, confidence: float) -> void:
	song_time = time
	player_midi = midi
	player_confidence = confidence

	if is_finite(midi):
		if is_finite(_display_midi):
			_display_midi = lerpf(_display_midi, midi, 0.35)
		else:
			_display_midi = midi
	else:
		_display_midi = NAN

	locked = _is_locked()
	if locked and not _was_locked:
		_pulse = 1.0
		boom_requested.emit(Vector2(PLAYHEAD_X, _midi_to_y(_display_midi if is_finite(_display_midi) else min_midi)))
	_was_locked = locked
	_pulse = maxf(0.0, _pulse - get_process_delta_time() * 3.2)

	if is_finite(_display_midi):
		_trail.append(Vector2(PLAYHEAD_X, _midi_to_y(_display_midi)))
		if _trail.size() > 28:
			_trail.pop_front()
	elif _trail.size() > 0:
		_trail.pop_front()

	queue_redraw()


func active_note() -> Dictionary:
	for note in _notes:
		if song_time >= float(note.start) and song_time <= float(note.end):
			return note
	return {}


func _is_locked() -> bool:
	var note := active_note()
	if note.is_empty() or not is_finite(player_midi) or player_confidence < 0.45:
		return false
	return pitch_class_distance(player_midi, float(note.midi)) <= HIT_TOLERANCE


static func pitch_class_distance(a: float, b: float) -> float:
	var delta := fposmod(absf(a - b), 12.0)
	return minf(delta, 12.0 - delta)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.06, 0.09, 0.16, 0.62), true)
	draw_rect(rect, Color(0.28, 0.38, 0.58, 0.7), false, 2.0)

	_draw_lanes()
	_draw_notes()
	_draw_playhead()
	_draw_player_cursor()


func _draw_lanes() -> void:
	var start_midi := int(ceil(min_midi))
	var end_midi := int(floor(max_midi))
	for midi in range(start_midi, end_midi + 1):
		var y := _midi_to_y(float(midi))
		var is_c := midi % 12 == 0
		var color := Color(0.45, 0.55, 0.75, 0.28 if is_c else 0.12)
		draw_line(Vector2(0, y), Vector2(size.x, y), color, 1.0 if is_c else 1.0)
		if is_c:
			draw_string(
				ThemeDB.fallback_font,
				Vector2(8, y - 4),
				"C%d" % int(midi / 12 - 1),
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				12,
				Color(0.7, 0.78, 0.92, 0.7)
			)


func _draw_notes() -> void:
	if not _note_styles_ready:
		return
	var pps := _pixels_per_second()
	for note in _notes:
		var start := float(note.start)
		var end := float(note.end)
		if end < song_time - 0.4 or start > song_time + LOOKAHEAD + 0.2:
			continue
		var x := PLAYHEAD_X + (start - song_time) * pps
		var w := maxf(10.0, (end - start) * pps)
		var y := _midi_to_y(float(note.midi))
		var bar := Rect2(x, y - 11.0, w, 22.0)
		var active := song_time >= start and song_time <= end
		var style := _bar_style
		if active and locked:
			style = _bar_lock_style
		elif active:
			style = _bar_hit_style
		var glow := bar.grow(6.0 + (8.0 * _pulse if active and locked else 0.0))
		draw_rect(glow, Color(style.bg_color, 0.18 + 0.2 * _pulse), true)
		draw_style_box(style, bar)


func _draw_playhead() -> void:
	var glow := 10.0 + 8.0 * _pulse
	draw_rect(Rect2(PLAYHEAD_X - glow, 0, glow * 2.0, size.y), Color(1.0, 0.28, 0.52, 0.12 + 0.18 * _pulse), true)
	draw_line(Vector2(PLAYHEAD_X, 0), Vector2(PLAYHEAD_X, size.y), Color(1.0, 0.42, 0.62, 0.95), 3.0)
	draw_string(
		ThemeDB.fallback_font,
		Vector2(PLAYHEAD_X + 8, 18),
		"NOW",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		13,
		Color(1.0, 0.7, 0.8, 0.9)
	)


func _draw_player_cursor() -> void:
	if _trail.size() >= 2:
		for i in range(1, _trail.size()):
			var alpha := float(i) / float(_trail.size())
			draw_line(_trail[i - 1], _trail[i], Color(0.4, 0.95, 0.9, 0.15 + 0.7 * alpha), 3.0)

	if not is_finite(_display_midi):
		return
	var pos := Vector2(PLAYHEAD_X, _midi_to_y(_display_midi))
	var radius := 9.0 + 5.0 * _pulse
	var color := Color(0.45, 1.0, 0.82, 0.95) if locked else Color(0.55, 0.9, 1.0, 0.95)
	draw_circle(pos, radius + 6.0, Color(color, 0.22))
	draw_circle(pos, radius, color)


func _midi_to_y(midi: float) -> float:
	var t := inverse_lerp(min_midi, max_midi, midi)
	t = clampf(t, 0.0, 1.0)
	return lerpf(size.y - 16.0, 16.0, t)


func _pixels_per_second() -> float:
	return maxf(80.0, (size.x - PLAYHEAD_X - 24.0) / LOOKAHEAD)


func _make_bar_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.shadow_color = Color(fill, 0.35)
	style.shadow_size = 6
	return style
