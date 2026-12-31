extends Node
## The game's entry point. Applies the player's saved settings (language, window), adds the
## Audio node and starts the Race scene on their last setup, which Race then remembers again.
## Tools and tests make a Race directly instead, so nothing the player saved changes their
## output, and they make no sound.

const RACE_SCENE := preload("res://race/race.tscn")


func _ready() -> void:
	UserSettings.apply()
	var audio := Audio.new()
	audio.name = "Audio"
	add_child(audio)
	# Closing the window asks Race first, so it can offer to save the race.
	get_tree().auto_accept_quit = false
	var race: Race = RACE_SCENE.instantiate()
	race.initial_config = RaceConfig.load_last()
	race.remembers_setups = true
	race.save_dir = SavedGame.DIR
	# The online servers' certificates, trusted on first connection (see ServerLink).
	ServerLink.known_servers_path = "user://known_servers.cfg"
	add_child(race)
	UserSettings.apply_help_buttons()
	# Once, to someone who has never started a race here.
	if not UserSettings.tutorial_offered() and not FileAccess.file_exists(RaceConfig.SAVE_PATH):
		UserSettings.set_tutorial_offered()
		race.setup_menu.offer_tutorial()
