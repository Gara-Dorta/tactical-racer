class_name TitleScreen
extends VBoxContainer
## The title screen's content: start a local game, the online and circuit editor placeholders,
## settings and quit. Placeholder buttons only show a "coming soon" note for now.

signal local_requested
signal settings_requested
signal quit_requested

var note: Label


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	custom_minimum_size = Vector2(460, 0)
	add_child(UiKit.label("Tactical Racer", &"Title", true))
	add_child(UiKit.label("Roll, pick a square, mind the petrol.", &"Small", true))
	add_child(UiKit.expand(UiKit.button("Create local game", local_requested.emit, 0, &"BigButton")))
	add_child(UiKit.expand(UiKit.button("Create online game", coming_soon.bind("Online games are coming soon."))))
	add_child(UiKit.expand(UiKit.button("Join online game", coming_soon.bind("Online games are coming soon."))))
	add_child(UiKit.expand(UiKit.button("Create new circuit", coming_soon.bind("The circuit editor is coming soon."))))
	add_child(UiKit.expand(UiKit.button("Settings", settings_requested.emit)))
	add_child(UiKit.expand(UiKit.button("Quit", quit_requested.emit)))
	note = UiKit.label("", &"Small", true)
	add_child(note)


## Placeholder for buttons whose screens do not exist yet.
func coming_soon(text: String) -> void:
	note.text = text
