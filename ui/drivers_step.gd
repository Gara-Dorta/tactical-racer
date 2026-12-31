class_name DriversStep
extends VBoxContainer
## The drivers step of a local or online game: how many drivers, and for each a livery, a name
## and who drives the car. A default name shows in the current language until the player types
## one. Online, a car can also be driven by a player who joined the room (a remote seat); each
## player who joins gets a car straight away (see set_online_players). A joined player sees the
## host's drivers here too, but cannot change them (see show_to_guest).

signal changed
## A joined player picked livery `livery` for their car: the host decides (see show_to_guest).
signal livery_requested(livery: int)

const MIN_DRIVERS := 2
const CONTROLLERS := [
	{"id": RaceConfig.CONTROLLER_LOCAL_HUMAN, "label": "Human (this computer)"},
	{"id": RaceConfig.CONTROLLER_BOT, "label": "Bot"},
]

## Setting up an online game: the players in the room can drive.
var online := false
## The players who joined the room (not the host): [{"peer", "name"}].
var online_players: Array = []
## Set on a joined player's screen: their peer number. The step then only shows the host's setup.
var guest_peer := 0
## How many drivers race: the first `count` of `seats`.
var count := MIN_DRIVERS
## Always MAX_SEATS entries, so a driver keeps their setup when the count goes down and up.
var seats: Array[Dictionary] = []

var _count_buttons: Array[Button] = []
var _header: HBoxContainer
var _hint: Label
var _rows: VBoxContainer
## Button styles by helmet colour, state and whether chosen, so rebuilding rows does not make new ones.
var _swatch_styles: Dictionary = {}
## Photos of a car in each livery, for the buttons.
var _portraits: CarPortraits
## The open colour picker, if any.
var _picker: PopupPanel


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	_portraits = CarPortraits.new()
	add_child(_portraits)
	_header = UiKit.hbox(8)
	_header.add_child(UiKit.expand(UiKit.label("How many drivers?", &"Heading")))
	for n in range(MIN_DRIVERS, RaceConfig.MAX_SEATS + 1):
		var b := UiKit.toggle(str(n), set_count.bind(n), 44, false)
		_count_buttons.append(b)
		_header.add_child(b)
	add_child(_header)
	_hint = UiKit.paragraph("Click a colour to change it. Each car can be driven by a human on this computer or by a bot.")
	add_child(_hint)
	_rows = UiKit.vbox(8)
	add_child(_rows)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and not seats.is_empty():
		_rebuild_rows()  # Default names follow the language.


## Fills the step from `config`'s seats.
func load_seats(config: RaceConfig) -> void:
	seats.clear()
	for i in RaceConfig.MAX_SEATS:
		seats.append(config.seats[i].duplicate() if i < config.seats.size() else RaceConfig.default_seat(i))
	_drop_missing_players()
	set_count(clampi(config.seats.size(), MIN_DRIVERS, RaceConfig.MAX_SEATS))


## Online: the players in the room changed. A car whose player left goes to a bot; a player
## not driving yet takes the first car driven at this computer (other than the first), or a
## new car while there is room.
func set_online_players(players: Array) -> void:
	online = true
	online_players = players
	_drop_missing_players()
	for player: Dictionary in players:
		var peer := int(player["peer"])
		if range(count).any(func(i: int) -> bool: return _peer_of(seats[i]) == peer):
			continue
		var free := -1
		for i in range(1, count):
			if seats[i]["controller"] == RaceConfig.CONTROLLER_LOCAL_HUMAN:
				free = i
				break
		if free < 0 and count < RaceConfig.MAX_SEATS:
			free = count
			count += 1
		if free >= 0:
			seats[free]["controller"] = RaceConfig.CONTROLLER_REMOTE
			seats[free]["peer"] = peer
			seats[free]["name"] = str(player["name"])
	set_count(count)


## Turns the step into joined player `peer`'s view of the host's drivers; `players` is everyone
## in the room, the host included. Call load_seats() after it.
func show_to_guest(peer: int, players: Array) -> void:
	online = true
	guest_peer = peer
	online_players = players
	_hint.visible = false
	_header.visible = false  # The rows show how many.


## The racing car of the player at computer `peer`, or -1.
func seat_of(peer: int) -> int:
	return RaceConfig.seat_of_peer(seats.slice(0, count), peer)


## Online: player `peer` changed their name (unless "") or asked for a livery (unless -1).
func update_player(peer: int, player_name: String, livery: int) -> void:
	if RaceConfig.update_player_seat(seats.slice(0, count), peer, player_name, livery):
		_rebuild_rows()
		changed.emit()


## Back to a local game: cars driven online are driven at this computer again.
func set_offline() -> void:
	online = false
	online_players = []
	_drop_missing_players()
	if is_node_ready() and not seats.is_empty():
		set_count(count)


## Remote seats whose player is not in the room any more: a bot online, a human here offline.
func _drop_missing_players() -> void:
	var present := online_players.map(func(p: Dictionary) -> int: return int(p["peer"]))
	for seat in seats:
		if seat["controller"] == RaceConfig.CONTROLLER_REMOTE and not present.has(_peer_of(seat)):
			seat["controller"] = RaceConfig.CONTROLLER_BOT if online else RaceConfig.CONTROLLER_LOCAL_HUMAN
			seat.erase("peer")


static func _peer_of(seat: Dictionary) -> int:
	return int(seat.get("peer", 0)) if seat["controller"] == RaceConfig.CONTROLLER_REMOTE else 0


## Who can drive a car: [{"id", "label", "peer"}], a human here, a bot, then online players.
func _controllers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in CONTROLLERS:
		out.append({"id": c["id"], "label": tr(c["label"]), "peer": 0})
	for player: Dictionary in online_players:
		out.append({"id": RaceConfig.CONTROLLER_REMOTE, "label": tr("Online: %s") % player["name"], "peer": int(player["peer"])})
	return out


## The racing seats, with blank names replaced by the defaults.
func racing_seats() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in count:
		var seat := seats[i].duplicate()
		seat["name"] = RaceConfig.seat_name(seat, i)
		result.append(seat)
	return result


func set_count(n: int) -> void:
	count = n
	UiKit.select_only(_count_buttons, n - MIN_DRIVERS)
	_settle_liveries()
	_rebuild_rows()
	changed.emit()


## The racing driver other than `except` who wears livery `livery` (an index into
## RaceConfig.LIVERIES), or -1.
func wearer(livery: int, except := -1) -> int:
	for i in count:
		if i != except and seats[i]["livery"] == livery:
			return i
	return -1


## Paints driver `index`'s car in livery `livery`, unless another driver races in it. True if
## the car now wears it.
func pick_livery(index: int, livery: int) -> bool:
	if livery < 0 or livery >= RaceConfig.LIVERIES.size() or wearer(livery, index) >= 0:
		return false
	seats[index]["livery"] = livery
	_close_picker()
	_rebuild_rows()
	changed.emit()
	return true


## Gives a free livery to every racing driver whose livery a driver above them already wears
## (more drivers joined, or an old setup was loaded).
func _settle_liveries() -> void:
	var taken: Array[int] = []
	for i in count:
		if taken.has(seats[i]["livery"]):
			seats[i]["livery"] = RaceConfig.free_livery(taken)
		taken.append(seats[i]["livery"])


## Opens the colour picker for driver `index` under `swatch` (by default the one in their row):
## the eight liveries, the ones other drivers wear crossed out and not clickable.
func _open_picker(index: int, swatch: Control = null) -> void:
	if swatch == null:
		swatch = _rows.get_child(index).get_node("Swatch")
	_close_picker()
	_picker = PopupPanel.new()
	_picker.add_theme_stylebox_override("panel", get_theme_stylebox("panel", "PopupMenu"))
	var box := UiKit.vbox(8)
	box.add_child(UiKit.label("Pick a colour", &"Small"))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for l in RaceConfig.LIVERIES.size():
		var b := _car_button(l, l == seats[index]["livery"], _on_livery_picked.bind(index, l), Vector2(96, 64))
		var other := wearer(l, index)
		if other >= 0:
			b.disabled = true
			b.get_child(0).modulate.a = 0.3
			var cross := UiKit.label("✕", &"Heading", true)
			cross.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			cross.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cross.add_theme_font_size_override("font_size", 40)
			b.add_child(cross)
			b.tooltip_text = tr("Taken by %s") % tr(RaceConfig.seat_name(seats[other], other))
		grid.add_child(b)
	box.add_child(grid)
	_picker.add_child(box)
	add_child(_picker)
	_picker.popup_hide.connect(_close_picker)
	_picker.popup(Rect2i(Vector2i(swatch.get_screen_position() + Vector2(0, swatch.size.y + 4)), Vector2i.ZERO))


func _on_livery_picked(index: int, livery: int) -> void:
	if guest_peer == 0:
		pick_livery(index, livery)
	else:
		_close_picker()
		livery_requested.emit(livery)


func _close_picker() -> void:
	if is_instance_valid(_picker):
		_picker.queue_free()
	_picker = null


## Builds the rows again. A name being typed stays in edit: online, other players' changes
## arrive at any time.
func _rebuild_rows() -> void:
	var editing := -1
	var caret := 0
	for i in _rows.get_child_count():
		var edit := _rows.get_child(i).get_node_or_null("Name") as LineEdit
		if edit and edit.is_editing():
			editing = i
			caret = edit.caret_column
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for i in count:
		_rows.add_child(_seat_row(i) if guest_peer == 0 else _guest_row(i))
	if editing >= 0 and editing < count:
		var edit := _rows.get_child(editing).get_node("Name") as LineEdit
		edit.edit()
		edit.caret_column = caret


## A driver as a joined player sees them: the car, the name and who drives it.
func _guest_row(index: int) -> HBoxContainer:
	var seat := seats[index]
	var row := UiKit.hbox(10)
	var car := _car_button(seat["livery"], false, func() -> void: pass, Vector2(48, 32))
	UiKit.view_only(car)
	row.add_child(car)
	var driver := UiKit.label(tr(RaceConfig.seat_name(seat, index)))
	driver.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	driver.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(UiKit.expand(driver))
	var who := UiKit.label(_driven_by(seat), &"Small")
	who.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.add_child(who)
	return row


## Who drives `seat`, on a joined player's screen.
func _driven_by(seat: Dictionary) -> String:
	if seat["controller"] == RaceConfig.CONTROLLER_BOT:
		return tr("Bot")
	var peer := maxi(1, _peer_of(seat))  # Cars driven at the host's computer have no peer.
	var found := online_players.find_custom(func(p: Dictionary) -> bool: return int(p["peer"]) == peer)
	var player_name := str(online_players[found]["name"]) if found >= 0 else ""
	if peer == 1:
		return tr("%s (host)") % player_name
	return tr("%s (you)") % player_name if peer == guest_peer else player_name


func _seat_row(index: int) -> HBoxContainer:
	var seat := seats[index]
	var row := UiKit.hbox(10)
	var swatch := _car_button(seat["livery"], false, _open_picker.bind(index), Vector2(66, 44))
	swatch.name = "Swatch"
	swatch.tooltip_text = "Change colour"
	row.add_child(swatch)
	var name_edit := LineEdit.new()
	name_edit.name = "Name"
	name_edit.text = tr(seat["name"])
	name_edit.placeholder_text = tr(RaceConfig.DEFAULT_NAMES[index])
	name_edit.max_length = 20
	name_edit.custom_minimum_size = Vector2(0, 44)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(text: String) -> void:
		seat["name"] = text
		changed.emit())
	row.add_child(name_edit)
	var controller := UiKit.option(210)
	controller.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Translated in _controllers().
	var choices := _controllers()
	for c in choices:
		controller.add_item(c["label"])
	controller.select(maxi(0, choices.find_custom(func(c: Dictionary) -> bool:
		return c["id"] == seat["controller"] and c["peer"] == _peer_of(seat))))
	controller.item_selected.connect(func(i: int) -> void:
		seat["controller"] = choices[i]["id"]
		seat.erase("peer")
		if choices[i]["peer"] != 0:
			seat["peer"] = choices[i]["peer"]
		changed.emit())
	row.add_child(controller)
	return row


## A button showing the car in livery `livery` on a cream card, ringed in ink
## (thicker when `chosen`), the ring turning the helmet colour on hover. Taken ones fade.
func _car_button(livery: int, chosen: bool, on_press: Callable, size: Vector2) -> Button:
	var b := UiKit.button("", on_press, int(size.x))
	b.custom_minimum_size = size
	for state in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, _swatch_style(RaceConfig.LIVERIES[livery]["helmet"], state, chosen))
	var photo := TextureRect.new()
	photo.texture = _portraits.texture_of(livery)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(photo)
	return b


func _swatch_style(helmet: Color, state: String, chosen: bool) -> StyleBoxFlat:
	var key := "%s/%s/%s" % [helmet.to_html(), state, chosen]
	if not _swatch_styles.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = Palette.PAPER if state != "pressed" else Palette.PAPER.darkened(0.08)
		style.border_color = helmet if state == "hover" else Palette.INK
		if state == "disabled":
			style.border_color.a = 0.3
		style.set_border_width_all(5 if chosen else (2 if state in ["normal", "disabled"] else 4))
		style.set_corner_radius_all(12)
		_swatch_styles[key] = style
	return _swatch_styles[key]
