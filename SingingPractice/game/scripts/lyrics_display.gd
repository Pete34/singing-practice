class_name LyricsDisplay
extends Control

## Shows the current lyric line and the upcoming line, highlighting the active word.

var lyrics: Array = []
var song_time: float = 0.0
var _lines: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_lyrics(next_lyrics: Array) -> void:
	lyrics = next_lyrics
	_lines = _group_lines(lyrics)
	queue_redraw()


func update_time(time: float) -> void:
	song_time = time
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.12, 0.55), true)
	if _lines.is_empty():
		_draw_centered("No lyrics in this chart", Color(0.65, 0.7, 0.8), 20, size.y * 0.45)
		return

	var current_index := _current_line_index()
	var current: Array = _lines[current_index]
	_draw_line(current, 28.0, true)
	if current_index + 1 < _lines.size():
		_draw_line(_lines[current_index + 1], 62.0, false)


func _draw_line(words: Array, y: float, highlight: bool) -> void:
	var font := ThemeDB.fallback_font
	var font_size := 26 if highlight else 18
	var pieces: PackedStringArray = []
	for word in words:
		pieces.append(str(word.word))
	var full := " ".join(pieces)
	var total_width := font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var x := maxf(16.0, (size.x - total_width) * 0.5)

	for word in words:
		var text := str(word.word)
		var active := highlight and song_time >= float(word.start) and song_time <= float(word.end)
		var sung := highlight and song_time > float(word.end)
		var color := Color(0.62, 0.68, 0.78, 0.85)
		if highlight:
			color = Color(0.9, 0.93, 0.98)
		if sung:
			color = Color(0.98, 0.8, 0.32)
		if active:
			color = Color(1.0, 0.95, 0.55)
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_rect(Rect2(x - 4, y - 22, width + 8, 30), Color(1.0, 0.82, 0.28, 0.18), true)
		draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		x += font.get_string_size(text + " ", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func _draw_centered(text: String, color: Color, font_size: int, y: float) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2((size.x - width) * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _current_line_index() -> int:
	var index := 0
	for i in range(_lines.size()):
		var line: Array = _lines[i]
		if line.is_empty():
			continue
		if song_time + 0.05 >= float(line[0].start):
			index = i
		if song_time <= float(line[line.size() - 1].end) + 0.35:
			return i
	return index


func _group_lines(words: Array) -> Array:
	var lines: Array = []
	var current: Array = []
	for word in words:
		if current.size() > 0:
			var gap := float(word.start) - float(current[current.size() - 1].end)
			if gap > 0.55 or current.size() >= 9:
				lines.append(current)
				current = []
		current.append(word)
	if current.size() > 0:
		lines.append(current)
	return lines
