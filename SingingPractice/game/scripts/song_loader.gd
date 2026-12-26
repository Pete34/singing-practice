class_name SongLoader
extends RefCounted

## Loads prepared song folders from ../songs/<song_name>/.


static func songs_root() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../songs").simplify_path()


static func list_songs() -> PackedStringArray:
	var names: PackedStringArray = []
	var root := songs_root()
	var dir := DirAccess.open(root)
	if dir == null:
		return names
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if dir.current_is_dir() and not entry.begins_with("."):
			if _is_prepared_song(root.path_join(entry)):
				names.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	names.sort()
	return names


static func load_song(song_name: String) -> Dictionary:
	var folder := songs_root().path_join(song_name)
	var chart_path := folder.path_join("chart.json")
	var instrumental_path := folder.path_join("instrumental.wav")
	var vocals_path := folder.path_join("vocals.wav")

	if not FileAccess.file_exists(chart_path):
		return {"ok": false, "error": "Missing chart.json in %s" % folder}
	if not FileAccess.file_exists(instrumental_path):
		return {"ok": false, "error": "Missing instrumental.wav in %s" % folder}
	if not FileAccess.file_exists(vocals_path):
		return {"ok": false, "error": "Missing vocals.wav in %s" % folder}

	var chart_file := FileAccess.open(chart_path, FileAccess.READ)
	if chart_file == null:
		return {"ok": false, "error": "Could not read %s" % chart_path}

	var parsed: Variant = JSON.parse_string(chart_file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "error": "chart.json is not a JSON object"}

	var chart: Dictionary = parsed
	var instrumental := AudioStreamWAV.load_from_file(instrumental_path)
	var vocals := AudioStreamWAV.load_from_file(vocals_path)
	if instrumental == null or vocals == null:
		return {"ok": false, "error": "Could not decode WAV stems for %s" % song_name}

	return {
		"ok": true,
		"name": song_name,
		"folder": folder,
		"chart": chart,
		"instrumental": instrumental,
		"vocals": vocals,
	}


static func _is_prepared_song(folder: String) -> bool:
	return (
		FileAccess.file_exists(folder.path_join("chart.json"))
		and FileAccess.file_exists(folder.path_join("instrumental.wav"))
		and FileAccess.file_exists(folder.path_join("vocals.wav"))
	)
