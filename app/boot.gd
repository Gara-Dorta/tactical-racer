extends Node
## The game's entry point. Applies the player's saved settings (language, window) and starts
## the Race scene on their last setup, which Race then remembers again. Tools and tests make a
## Race directly instead, so nothing the player saved changes their output.

const RACE_SCENE := preload("res://race/race.tscn")


func _ready() -> void:
	UserSettings.apply()
	# Closing the window asks Race first, so it can offer to save the race.
	get_tree().auto_accept_quit = false
	var race: Race = RACE_SCENE.instantiate()
	race.initial_config = RaceConfig.load_last()
	race.remembers_setups = true
	race.save_dir = SavedGame.DIR
	add_child(race)
