class_name OnlineWait
extends LocalGameSetup
## A joined player's screen between races: the host's setup as the host sees it, following them
## from step to step (show_lobby), but plain and not clickable. The player can change only their own
## name and colour, in the yellow box on top, by asking the host (`name_requested`, `livery_requested`).

signal leave_requested
signal name_requested(player_name: String)
signal livery_requested(livery: int)

## How long after the last letter a new name is sent.
const NAME_DELAY_S := 0.5

## Something to tell the player, e.g. that the host stopped the race.
var note: Label
var name_edit: LineEdit

## The yellow box with what the player can change.
var _own_box: PanelContainer
var _own_row: HBoxContainer
## The heading over what they cannot.
var _view_only: VBoxContainer
var _view_only_hint: Label
## Shown instead of the colour when the host has given this player no car.
var _no_car: Label
## This computer's number in the room.
var _me := 0
## The player's name as the host has it.
var _known_name := ""
var _name_timer: Timer


func _ready() -> void:
	super()
	var top := UiKit.vbox(10)
	add_child(top)
	move_child(top, _room_players.get_index() + 1)
	note = UiKit.paragraph("", &"")
	note.visible = false
	top.add_child(note)
	_own_box = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Palette.SUN
	style.border_color = Palette.INK
	style.set_border_width_all(3)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(12)
	_own_box.add_theme_stylebox_override("panel", style)
	top.add_child(_own_box)
	var own := UiKit.vbox(8)
	_own_box.add_child(own)
	own.add_child(UiKit.label("Your name and colour", &"Heading"))
	_own_row = UiKit.hbox(10)
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Your name"
	name_edit.max_length = OnlineHost.MAX_NAME
	name_edit.custom_minimum_size = Vector2(0, 44)
	name_edit.text_changed.connect(func(_text: String) -> void: _name_timer.start())
	name_edit.text_submitted.connect(func(_text: String) -> void: name_edit.release_focus())
	name_edit.focus_exited.connect(_send_name)
	_own_row.add_child(UiKit.expand(name_edit))
	own.add_child(_own_row)
	_no_car = UiKit.paragraph("The host has not given you a car yet.")
	_no_car.visible = false
	own.add_child(_no_car)
	_view_only = UiKit.vbox(2)
	_view_only.add_child(UiKit.label("The host's setup (view only)", &"Heading"))
	_view_only_hint = UiKit.paragraph("The host chooses all this and starts the race.")
	_view_only.add_child(_view_only_hint)
	top.add_child(_view_only)
	_name_timer = Timer.new()
	_name_timer.one_shot = true
	_name_timer.wait_time = NAME_DELAY_S
	_name_timer.timeout.connect(_send_name)
	add_child(_name_timer)
	drivers.livery_requested.connect(livery_requested.emit)
	# Everything else only shows. Disabled buttons would not show which one is chosen.
	for button: Button in _tabs + _map_buttons + [laps, fuel]:
		UiKit.view_only(button)
	_map_hint.visible = false
	_reset_button.visible = false
	_rules_hint.visible = false
	next_button.visible = false


## Shows room `code`, its `players` ([{"peer", "name"}], the host first; `me` is this
## computer's peer) and the host's `setup` (OnlineHost.setup; empty when not known yet).
func show_lobby(code: String, players: Array, setup: Dictionary, me: int) -> void:
	_me = me
	set_online(code)
	var names := []
	for i in players.size():
		var player: Dictionary = players[i]
		var text := str(player.get("name", ""))
		if i == 0:
			text = tr("%s (host)") % text
		elif int(player.get("peer", 0)) == me:
			_known_name = text
			text = tr("%s (you)") % text
		names.append(text)
	_room_players.text = tr("In the room: %s.") % ", ".join(names)
	for part: Control in [_own_box, _view_only, _tab_bar, _page_box]:
		part.visible = not setup.is_empty()
	if setup.is_empty():
		return
	drivers.show_to_guest(me, players)
	load_config(RaceConfig.from_dict(setup["config"]))
	show_step(clampi(int(setup.get("step", 0)), 0, STEP_NAMES.size() - 1) as Step)
	_refresh_own_row()


## Shows `text` above the setup, or nothing when empty. It takes the hint's place, so that a
## full setup still fits the screen.
func set_note(text: String) -> void:
	note.text = text
	note.visible = not text.is_empty()
	_view_only_hint.visible = text.is_empty()


## The player's colour and name as the host has them; a name being typed is left alone.
func _refresh_own_row() -> void:
	var seat := drivers.seat_of(_me)
	if seat >= 0:
		_known_name = drivers.seats[seat]["name"]
	if not name_edit.has_focus() and _name_timer.is_stopped():
		name_edit.text = _known_name
	var old := _own_row.get_node_or_null("Swatch")
	if old:
		_own_row.remove_child(old)
		old.queue_free()
	_no_car.visible = seat < 0
	if seat >= 0:
		var swatch := drivers._car_button(drivers.seats[seat]["livery"], false, _open_own_picker, Vector2(66, 44))
		swatch.name = "Swatch"
		swatch.tooltip_text = "Change colour"
		_own_row.add_child(swatch)
		_own_row.move_child(swatch, 0)


func _open_own_picker() -> void:
	drivers._open_picker(drivers.seat_of(_me), _own_row.get_node("Swatch"))


func _send_name() -> void:
	_name_timer.stop()
	var typed := name_edit.text.strip_edges()
	if typed == _known_name:
		return
	name_requested.emit(typed)


func _back() -> void:
	leave_requested.emit()


func _retranslate_buttons() -> void:
	super()
	_back_button.text = tr("Leave game")
