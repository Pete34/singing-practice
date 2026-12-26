extends SceneTree

## Headless check: list prepared songs and load the first chart.


func _init() -> void:
	var songs := SongLoader.list_songs()
	if songs.is_empty():
		push_error("No prepared songs found in %s" % SongLoader.songs_root())
		quit(1)
		return

	var loaded := SongLoader.load_song(songs[0])
	if not loaded.ok:
		push_error(str(loaded.error))
		quit(1)
		return

	var chart: Dictionary = loaded.chart
	for key in ["title", "duration", "min_midi", "max_midi", "notes", "pitch_curve", "lyrics"]:
		if not chart.has(key):
			push_error("chart.json missing %s" % key)
			quit(1)
			return

	print(
		"ok: %s  notes=%d  lyrics=%d  duration=%s"
		% [chart.title, chart.notes.size(), chart.lyrics.size(), str(chart.duration)]
	)
	quit(0)
