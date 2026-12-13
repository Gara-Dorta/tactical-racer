class_name ExitMenu
extends CanvasLayer
## The in-race menu, opened with Esc (or the HUD's Menu button). It pauses the game while open.
## Emits what the player chose; the race decides what that means.

signal restart_requested
signal setup_requested
signal quit_requested

## Only during a race; the setup screen has its own Quit button.
var enabled := false


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := UiKit.screen_root()
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(Palette.INK, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	var panel := UiKit.center_panel(root)
	var box := UiKit.vbox(12)
	box.custom_minimum_size = Vector2(320, 0)
	panel.add_child(box)
	box.add_child(UiKit.label("Paused", &"Title"))
	box.add_child(UiKit.button("Resume", close, 0, &"BigButton"))
	box.add_child(UiKit.button("Restart race", func() -> void: _choose(restart_requested)))
	box.add_child(UiKit.button("Back to setup", func() -> void: _choose(setup_requested)))
	box.add_child(UiKit.button("Quit game", func() -> void: _choose(quit_requested)))
	var hint := UiKit.label("Esc to resume", &"Small")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	visible = false


func open() -> void:
	if not enabled:
		return
	visible = true
	get_tree().paused = true


func close() -> void:
	visible = false
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		if visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


func _choose(choice: Signal) -> void:
	close()
	choice.emit()
