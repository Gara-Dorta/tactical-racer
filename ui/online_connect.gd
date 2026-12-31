class_name OnlineConnect
extends VBoxContainer
## Connecting to an online game, to create one or join one (the toggles on top): the server's address (asked the first time, then remembered in
## UserSettings), the player's name and, to join, the room code the host shared. Emits what
## was typed; the race scene connects and reports back with show_status() or show_error().

## Open a room (`code` empty) or join room `code`.
signal connect_requested(address: String, code: String, player_name: String)
signal back_requested

## Creating a game (true) or joining one.
var hosting := false
## Create room and Join room, in that order.
var mode_buttons: Array[Button] = []
var address: LineEdit
var player_name: LineEdit
var code: LineEdit
var status: Label
var connect_button: Button
## Shown only when the server at the address is not the one known there (see ServerLink).
var forget_button: Button

var _code_field: Control


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	custom_minimum_size = Vector2(520, 0)
	add_child(UiKit.label("Online game", &"Title"))
	mode_buttons = [UiKit.toggle("Create room", set_hosting.bind(true)), UiKit.toggle("Join room", set_hosting.bind(false))]
	var modes := UiKit.hbox(8)
	for b in mode_buttons:
		modes.add_child(b)
	add_child(modes)
	add_child(UiKit.paragraph("The server passes the game between the players. Ask whoever runs it for its address."))
	address = _edit("203.0.113.7:8765", 40)
	add_child(UiKit.field("Server address", address))
	player_name = _edit("Your name", OnlineHost.MAX_NAME)
	add_child(UiKit.field("Your name", player_name))
	code = _edit("K7QM", 8)
	code.text_changed.connect(func(text: String) -> void:
		var caret := code.caret_column
		code.text = text.to_upper()
		code.caret_column = caret)
	_code_field = UiKit.field("Room code", code)
	add_child(_code_field)
	status = UiKit.paragraph("", &"Small")
	add_child(status)
	forget_button = UiKit.button("Forget server", _forget, 200)
	forget_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	forget_button.visible = false
	add_child(forget_button)
	var actions := UiKit.hbox(12)
	actions.add_child(UiKit.button("Back", func() -> void: back_requested.emit(), 150))
	actions.add_child(UiKit.spacer())
	connect_button = UiKit.button("", _connect, 220, &"BigButton")
	connect_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Set in set_hosting().
	actions.add_child(connect_button)
	add_child(actions)


## Shows the page for creating (`p_hosting`) or joining a game, filled in with what was used last.
func open(p_hosting: bool) -> void:
	address.text = UserSettings.server_address()
	player_name.text = UserSettings.online_name()
	code.text = ""
	set_busy(false)
	set_hosting(p_hosting)


## Switches between creating and joining a game, keeping what was typed.
func set_hosting(p_hosting: bool) -> void:
	hosting = p_hosting
	UiKit.select_only(mode_buttons, 0 if hosting else 1)
	connect_button.text = tr("Open room") if hosting else tr("Join")
	_code_field.visible = not hosting
	status.text = ""
	forget_button.visible = false


## True when everything needed to connect is filled in (a valid address, and a code to join).
func ready_to_connect() -> bool:
	return not ServerLink.url_of(address.text).is_empty() and (hosting or code.text.strip_edges().length() > 0)


func show_status(text: String) -> void:
	status.text = text
	forget_button.visible = false
	set_busy(true)


## Shows why connecting failed; `can_forget` offers to forget the server (it changed).
func show_error(text: String, can_forget := false) -> void:
	status.text = text
	forget_button.visible = can_forget
	set_busy(false)


func _forget() -> void:
	ServerLink.forget_server(address.text)
	forget_button.visible = false
	status.text = tr("Forgotten. Connect again to trust the server as it is now.")


func set_busy(busy: bool) -> void:
	connect_button.disabled = busy
	for b in mode_buttons:
		b.disabled = busy
	address.editable = not busy
	player_name.editable = not busy
	code.editable = not busy


func _connect() -> void:
	if ServerLink.url_of(address.text).is_empty():
		show_error(tr("Type the server's address as IP:port, for example 203.0.113.7:8765."))
		return
	if not hosting and code.text.strip_edges().is_empty():
		show_error(tr("Type the room code the host gave you."))
		return
	UserSettings.set_server_address(address.text)
	UserSettings.set_online_name(player_name.text)
	UserSettings.set_online_hosting(hosting)
	connect_requested.emit(address.text.strip_edges(), "" if hosting else code.text.strip_edges(), player_name.text.strip_edges())


func _edit(placeholder: String, max_length: int) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.max_length = max_length
	edit.custom_minimum_size = Vector2(260, 44)
	edit.text_submitted.connect(func(_text: String) -> void:
		if not connect_button.disabled:
			_connect())
	return edit
