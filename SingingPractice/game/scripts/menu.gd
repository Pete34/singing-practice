extends Control

## Main menu and song picker. Scans ../songs/ and can launch prep on a new file.

@onready var song_list: ItemList = $Layout/SongList
@onready var status_label: Label = $Layout/StatusLabel
@onready var sing_button: Button = $Layout/Buttons/SingButton
@onready var prepare_button: Button = $Layout/Buttons/PrepareButton
@onready var calibrate_button: Button = $Layout/Buttons/CalibrateButton
@onready var refresh_button: Button = $Layout/Buttons/RefreshButton
@onready var file_dialog: FileDialog = $FileDialog
@onready var loading: Control = $Loading
@onready var loading_label: Label = $Loading/Panel/LoadingLabel
@onready var mic_player: AudioStreamPlayer = $MicPlayer
@onready var calibration: CalibrationPopup = $CalibrationPopup

var _prep_thread: Thread
var _loading_time: float = 0.0
var _preparing: bool = false


func _ready() -> void:
	sing_button.pressed.connect(_on_sing_pressed)
	prepare_button.pressed.connect(_on_prepare_pressed)
	calibrate_button.pressed.connect(_on_calibrate_pressed)
	refresh_button.pressed.connect(_refresh_songs)
	song_list.item_activated.connect(_on_song_activated)
	song_list.item_selected.connect(_on_song_selected)
	file_dialog.file_selected.connect(_on_file_selected)
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.current_dir = PrepRunner.project_root()
	MicSetup.start(mic_player)
	_refresh_songs()


func _exit_tree() -> void:
	mic_player.stop()
	if _prep_thread and _prep_thread.is_started():
		_prep_thread.wait_to_finish()


func _process(delta: float) -> void:
	if not _preparing:
		return
	_loading_time += delta
	var dots := ".".repeat(1 + int(_loading_time * 2.0) % 3)
	loading_label.text = "Preparing song%s\nThis can take a few minutes on the first run." % dots


func _refresh_songs() -> void:
	song_list.clear()
	var songs := SongLoader.list_songs()
	if songs.is_empty():
		status_label.text = "No prepared songs in ../songs/. Choose an MP3 or WAV to prepare one."
		sing_button.disabled = true
		return

	for song_name in songs:
		song_list.add_item(song_name)
	var select_index := 0
	if GameState.selected_song != "":
		for i in range(songs.size()):
			if songs[i] == GameState.selected_song:
				select_index = i
				break
	song_list.select(select_index)
	GameState.selected_song = songs[select_index]
	sing_button.disabled = false
	status_label.text = "%d prepared song%s ready." % [songs.size(), "" if songs.size() == 1 else "s"]


func _on_song_selected(index: int) -> void:
	GameState.selected_song = song_list.get_item_text(index)
	sing_button.disabled = false


func _on_song_activated(_index: int) -> void:
	_on_sing_pressed()


func _on_sing_pressed() -> void:
	if GameState.selected_song == "":
		return
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_prepare_pressed() -> void:
	file_dialog.popup_centered_ratio(0.7)


func _on_calibrate_pressed() -> void:
	calibration.open_popup(mic_player)


func _on_file_selected(path: String) -> void:
	if _preparing:
		return
	_preparing = true
	_loading_time = 0.0
	loading.visible = true
	prepare_button.disabled = true
	sing_button.disabled = true
	status_label.text = "Preparing %s" % path.get_file()
	_prep_thread = Thread.new()
	_prep_thread.start(_prep_worker.bind(path))


func _prep_worker(path: String) -> void:
	var result := PrepRunner.run_prep(path)
	call_deferred("_on_prep_finished", result)


func _on_prep_finished(result: Dictionary) -> void:
	if _prep_thread:
		_prep_thread.wait_to_finish()
		_prep_thread = null
	_preparing = false
	loading.visible = false
	prepare_button.disabled = false
	if result.ok:
		status_label.text = "Song prepared. Pick it from the list and sing."
		_refresh_songs()
	else:
		sing_button.disabled = SongLoader.list_songs().is_empty()
		var detail := str(result.output).strip_edges()
		if detail.length() > 180:
			detail = detail.substr(detail.length() - 180, 180)
		status_label.text = "Prep failed (exit %s). %s" % [str(result.exit_code), detail]
