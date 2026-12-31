class_name ConfirmPopup
extends CanvasLayer
## A pop-up asking the player to confirm something that cannot be undone (overwriting or
## deleting a save): the screen dims, a box says what will happen, with Cancel and a confirm
## button. Esc or Cancel closes it; the confirm button emits `confirmed`.

signal confirmed

var title: Label
var message: Label
var confirm_button: Button
var cancel_button: Button


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS  # Also over the pause menu.
	var root := UiKit.screen_root()
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(Palette.INK, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	var panel := UiKit.center_panel(root)
	var box := UiKit.vbox(14)
	box.custom_minimum_size = Vector2(400, 0)
	panel.add_child(box)
	title = UiKit.label("", &"Heading", true)
	box.add_child(title)
	message = UiKit.paragraph("", &"")
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(message)
	var actions := UiKit.hbox(10)
	cancel_button = UiKit.expand(UiKit.button("Cancel", close))
	actions.add_child(cancel_button)
	confirm_button = UiKit.expand(UiKit.button("", _confirm, 0, &"BigButton"))
	actions.add_child(confirm_button)
	box.add_child(actions)
	visible = false


## Shows the pop-up. The texts are shown as given: translate them first.
func ask(p_title: String, p_message: String, confirm_text: String) -> void:
	title.text = p_title
	message.text = p_message
	confirm_button.text = confirm_text
	visible = true


func close() -> void:
	visible = false


func _confirm() -> void:
	close()
	confirmed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
