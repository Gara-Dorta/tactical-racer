class_name DevConsole
extends CanvasLayer
## A drop-down terminal for cheats and fixes, opened and closed with Ctrl+Shift+T (the
## "console" input action). Esc also closes it; Up/Down go through earlier commands.
## The commands themselves are in ConsoleCommands.

const HEIGHT := 0.42

## Returns the running RaceSession, or null.
var get_session: Callable
var commands := ConsoleCommands.new()
var log_view: RichTextLabel
var input: LineEdit

var _panel: PanelContainer
var _history: PackedStringArray = []
var _history_at := 0


func _init(p_get_session: Callable) -> void:
	get_session = p_get_session


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := UiKit.screen_root()
	add_child(root)
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(Palette.CHARCOAL, 0.92)
	style.border_color = Palette.SUN
	style.border_width_bottom = 3
	style.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.anchor_right = 1.0
	_panel.anchor_bottom = HEIGHT
	root.add_child(_panel)
	var box := UiKit.vbox(8)
	_panel.add_child(box)
	log_view = RichTextLabel.new()
	log_view.bbcode_enabled = true
	log_view.scroll_following = true
	log_view.selection_enabled = true
	log_view.focus_mode = Control.FOCUS_NONE
	log_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_view.add_theme_color_override("default_color", Palette.PAPER)
	log_view.add_theme_font_size_override("normal_font_size", 15)
	box.add_child(log_view)
	input = LineEdit.new()
	input.placeholder_text = "type a command (help for the list), Enter to run, Esc to close"
	input.keep_editing_on_text_submit = true
	input.text_submitted.connect(_submit)
	box.add_child(input)
	_print("[color=#ffd23f]Console[/color]: cheats and fixes. Type [b]help[/b] for the commands.")
	visible = false


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	visible = true
	input.clear()
	input.grab_focus.call_deferred()


func close() -> void:
	visible = false
	input.release_focus()


## Runs a command as if typed, and prints it with its reply.
func execute(line: String) -> void:
	if line.strip_edges() != "":
		_history.append(line)
	_history_at = _history.size()
	_print("[color=#ffd23f]> %s[/color]" % _escape(line))
	var reply := commands.run(line, get_session.call() as RaceSession)
	if commands.wants_clear:
		log_view.clear()
	elif reply.begins_with("!"):
		_print("[color=#ff7a6b]%s[/color]" % _escape(reply.substr(1).strip_edges()))
	elif reply != "":
		_print(_escape(reply))


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"console"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not visible or not event is InputEventKey or not event.pressed:
		return
	match (event as InputEventKey).keycode:
		KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
		KEY_UP:
			_recall(-1)
			get_viewport().set_input_as_handled()
		KEY_DOWN:
			_recall(1)
			get_viewport().set_input_as_handled()


func _submit(line: String) -> void:
	input.clear()
	execute(line)


func _recall(step: int) -> void:
	if _history.is_empty():
		return
	_history_at = clampi(_history_at + step, 0, _history.size())
	input.text = _history[_history_at] if _history_at < _history.size() else ""
	input.caret_column = input.text.length()


func _print(bbcode: String) -> void:
	log_view.append_text(bbcode + "\n")


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
