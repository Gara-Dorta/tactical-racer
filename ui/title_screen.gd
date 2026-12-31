class_name TitleScreen
extends VBoxContainer
## The title screen's content: a local game, an online one (created or joined in
## OnlineConnect), loading a saved one (SaveSlots), the tutorial and settings, with credits and
## quit in a small row below.

signal local_requested
signal online_requested
signal load_requested
signal tutorial_requested
signal settings_requested
signal credits_requested
signal quit_requested

var note: Label
## Opens the save slots; greyed out when no slot holds a save (see set_can_load).
var load_button: Button


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	custom_minimum_size = Vector2(460, 0)
	add_child(UiKit.label("Tactical Racer", &"Title", true))
	add_child(UiKit.label("Roll, pick a square, mind the petrol.", &"Small", true))
	add_child(UiKit.expand(UiKit.button("Local game", local_requested.emit, 0, &"BigButton")))
	add_child(UiKit.expand(UiKit.button("Online game", online_requested.emit)))
	load_button = UiKit.expand(UiKit.button("Load game", load_requested.emit))
	add_child(load_button)
	add_child(UiKit.expand(UiKit.button("Tutorial", tutorial_requested.emit)))
	add_child(UiKit.expand(UiKit.button("Settings", settings_requested.emit)))
	var minor := UiKit.hbox(12)
	minor.alignment = BoxContainer.ALIGNMENT_CENTER
	minor.add_child(UiKit.button("Credits", credits_requested.emit, 150))
	minor.add_child(UiKit.button("Quit", quit_requested.emit, 150))
	add_child(minor)
	note = UiKit.label("", &"Small", true)
	add_child(note)
	var version := UiKit.label("v" + SavedGame.game_version(), &"Small", true)
	version.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	version.modulate.a = 0.6
	add_child(version)


func set_can_load(can_load: bool) -> void:
	load_button.disabled = not can_load
	load_button.tooltip_text = "" if can_load else tr("No saved game yet: save one from the race menu (Esc).")

