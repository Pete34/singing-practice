extends Control

## Post-song summary with accuracy, streak, score, and navigation.

@onready var title_label: Label = $Panel/TitleLabel
@onready var score_label: Label = $Panel/ScoreLabel
@onready var accuracy_label: Label = $Panel/AccuracyLabel
@onready var streak_label: Label = $Panel/StreakLabel
@onready var detail_label: Label = $Panel/DetailLabel
@onready var again_button: Button = $Panel/Buttons/AgainButton
@onready var list_button: Button = $Panel/Buttons/ListButton


func _ready() -> void:
	title_label.text = GameState.last_song_title if GameState.last_song_title != "" else "Song complete"
	score_label.text = "Score  %d" % GameState.last_score
	accuracy_label.text = "Accuracy  %.1f%%" % GameState.last_accuracy
	streak_label.text = "Longest streak  %d" % GameState.last_longest_streak
	detail_label.text = "%d / %d notes locked in" % [GameState.last_notes_hit, GameState.last_notes_total]
	again_button.pressed.connect(_on_again_pressed)
	list_button.pressed.connect(_on_list_pressed)


func _on_again_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_list_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menu.tscn")
