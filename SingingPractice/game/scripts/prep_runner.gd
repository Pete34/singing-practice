class_name PrepRunner
extends RefCounted

## Finds Python and runs `python -m prep` for a newly chosen audio file.


static func project_root() -> String:
	return ProjectSettings.globalize_path("res://").path_join("..").simplify_path()


static func find_python() -> String:
	var game_dir := ProjectSettings.globalize_path("res://")
	var candidates: PackedStringArray = [
		game_dir.path_join("../../.venv/bin/python").simplify_path(),
		game_dir.path_join("../.venv/bin/python").simplify_path(),
		"/usr/bin/python3",
		"/usr/local/bin/python3",
	]
	for path in candidates:
		if FileAccess.file_exists(path):
			return path
	return "python3"


static func run_prep(audio_path: String) -> Dictionary:
	var python := find_python()
	var root := project_root()
	var output: Array = []
	# Quote paths and avoid $vars: this Godot build expands OS.execute args through the shell.
	var command := "cd %s && %s -m prep %s --fast" % [
		_shell_quote(root),
		_shell_quote(python),
		_shell_quote(audio_path),
	]
	var exit_code := OS.execute("/bin/bash", PackedStringArray(["-lc", command]), output, true, false)
	var log_text := ""
	if output.size() > 0:
		log_text = str(output[0])
	return {
		"ok": exit_code == 0,
		"exit_code": exit_code,
		"output": log_text,
		"python": python,
	}


static func _shell_quote(value: String) -> String:
	return "'" + value.replace("'", "'\\''") + "'"
