class_name TitleScreen
extends VBoxContainer
## The title screen's content: start a local game, load a saved one (SaveSlots), settings, credits and quit. The
## online and circuit editor buttons are greyed out until those screens exist.

signal local_requested
signal load_requested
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
	add_child(UiKit.expand(UiKit.button("Create local game", local_requested.emit, 0, &"BigButton")))
	load_button = UiKit.expand(UiKit.button("Load game", load_requested.emit))
	add_child(load_button)
	add_child(_placeholder("Create online game", "Online games are coming soon."))
	add_child(_placeholder("Join online game", "Online games are coming soon."))
	add_child(UiKit.expand(UiKit.button("Settings", settings_requested.emit)))
	add_child(UiKit.expand(UiKit.button("Credits", credits_requested.emit)))
	add_child(UiKit.expand(UiKit.button("Quit", quit_requested.emit)))
	note = UiKit.label("", &"Small", true)
	add_child(note)
	var version := UiKit.label("v" + SavedGame.game_version(), &"Small", true)
	version.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	version.modulate.a = 0.6
	add_child(version)


func set_can_load(can_load: bool) -> void:
	load_button.disabled = not can_load
	load_button.tooltip_text = "" if can_load else tr("No saved game yet: save one from the race menu (Esc).")


## A greyed-out button for a screen that does not exist yet; hovering it says so.
func _placeholder(text: String, why: String) -> Button:
	var b: Button = UiKit.expand(UiKit.button(text, func() -> void: pass))
	b.disabled = true
	b.tooltip_text = why
	return b
