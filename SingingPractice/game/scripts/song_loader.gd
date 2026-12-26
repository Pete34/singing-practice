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
	# Parse WAV bytes directly. AudioStreamWAV.load_from_file() is missing on older Godot 4 builds.
	var instrumental := _load_wav(instrumental_path)
	var vocals := _load_wav(vocals_path)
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


static func _load_wav(path: String) -> AudioStreamWAV:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null

	var bytes := file.get_buffer(file.get_length())
	if bytes.size() < 44:
		return null
	if bytes.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	if bytes.slice(8, 12).get_string_from_ascii() != "WAVE":
		return null

	var audio_format := 0
	var channels := 0
	var sample_rate := 0
	var bits_per_sample := 0
	var pcm := PackedByteArray()
	var offset := 12

	while offset + 8 <= bytes.size():
		var chunk_id := bytes.slice(offset, offset + 4).get_string_from_ascii()
		var chunk_size := int(bytes.decode_u32(offset + 4))
		var chunk_start := offset + 8
		var chunk_end := chunk_start + chunk_size
		if chunk_end > bytes.size():
			return null

		if chunk_id == "fmt ":
			if chunk_size < 16:
				return null
			audio_format = int(bytes.decode_u16(chunk_start))
			channels = int(bytes.decode_u16(chunk_start + 2))
			sample_rate = int(bytes.decode_u32(chunk_start + 4))
			bits_per_sample = int(bytes.decode_u16(chunk_start + 14))
			if audio_format == 65534 and chunk_size >= 40:
				audio_format = int(bytes.decode_u16(chunk_start + 24))
		elif chunk_id == "data":
			pcm = bytes.slice(chunk_start, chunk_end)

		offset = chunk_end + (chunk_size & 1)

	if audio_format != 1 or pcm.is_empty():
		return null
	if channels != 1 and channels != 2:
		return null
	if sample_rate <= 0:
		return null

	var stream := AudioStreamWAV.new()
	stream.mix_rate = sample_rate
	stream.stereo = channels == 2

	if bits_per_sample == 16:
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.data = pcm
	elif bits_per_sample == 8:
		stream.format = AudioStreamWAV.FORMAT_8_BITS
		var signed := PackedByteArray()
		signed.resize(pcm.size())
		for i in range(pcm.size()):
			signed[i] = (int(pcm[i]) - 128) & 0xFF
		stream.data = signed
	else:
		return null

	return stream


static func _is_prepared_song(folder: String) -> bool:
	return (
		FileAccess.file_exists(folder.path_join("chart.json"))
		and FileAccess.file_exists(folder.path_join("instrumental.wav"))
		and FileAccess.file_exists(folder.path_join("vocals.wav"))
	)
