class_name LocalGameSetup
extends VBoxContainer
## Setting up a local game in three steps, in a side panel: the circuit (shown in full beside
## the panel: the scene loads it when `map_selected` fires), the drivers (DriversStep), then
## laps and petrol. Numbered tabs jump to any step; Back and Next walk through them. Emits a
## finished RaceConfig; it never starts races itself.
##
## The host of an online game sets it up here too (set_online): the room code to share and who
## is in the room show on top, and the players who joined can drive cars. They follow the
## setup on their own screens (OnlineWait), kept up to date through `setup_changed`.
##
## Text: fixed captions are English message ids that the controls translate themselves (see
## locale/); text built from values goes through tr() and is rebuilt on a language change.

signal start_requested(config: RaceConfig)
signal title_requested
## The circuit picked in the circuit step, for the scene to show.
signal map_selected(path: String)
signal step_changed
## Any choice or the step showing changed.
signal setup_changed

enum Step { CIRCUIT, DRIVERS, OPTIONS }
## The steps in order, with their tab names.
const STEP_NAMES := {Step.CIRCUIT: "Circuit", Step.DRIVERS: "Drivers", Step.OPTIONS: "Race"}
## The petrol choices' names, in Track.fuel_options() order (RaceConfig.fuel_level).
const FUEL_NAMES := ["Easy", "Default", "Hard"]

var step: Step = Step.CIRCUIT
var maps: Array[Track] = MapCatalog.listed()
var map_index := 0
var drivers: DriversStep
var laps: OptionButton
var fuel: OptionButton
var next_button: Button

var _tabs: Array[Button] = []
var _tab_bar: HBoxContainer
var _page_box: VBoxContainer
var _pages: Dictionary = {}
var _back_button: Button
var _map_buttons: Array[Button] = []
var _map_hint: Label
var _map_info: Label
var _map_strip: HBoxContainer
var _reset_button: Button
var _rules_hint: Label
var _summary: Label
var _title: Label
## Online only: the room code with a copy button, and who is in the room.
var _room_bar: HBoxContainer
var _room_code: Label
var _room_players: Label
## The room code being shown, "" for a local game.
var _code := ""


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	custom_minimum_size = Vector2(552, 0)
	_title = UiKit.label("Local game", &"Title")
	_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Set in _retranslate_buttons().
	add_child(_title)
	_room_bar = UiKit.hbox(10)
	_room_code = UiKit.label("", &"Heading")
	_room_code.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_room_bar.add_child(UiKit.expand(_room_code))
	_room_bar.add_child(UiKit.button("Copy code", func() -> void: DisplayServer.clipboard_set(_code), 150))
	add_child(_room_bar)
	_room_players = UiKit.paragraph("")
	add_child(_room_players)
	_room_bar.visible = false
	_room_players.visible = false
	_tab_bar = UiKit.hbox(8)
	for s: Step in STEP_NAMES:
		var tab := UiKit.toggle("", show_step.bind(s))
		tab.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Built in _retranslate().
		_tabs.append(tab)
		_tab_bar.add_child(tab)
	add_child(_tab_bar)

	_page_box = UiKit.vbox(0)
	_page_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_page_box)
	drivers = DriversStep.new()
	drivers.changed.connect(_refresh_summary)
	_pages = {Step.CIRCUIT: _build_circuit_page(), Step.DRIVERS: drivers, Step.OPTIONS: _build_options_page()}
	for s in _pages:
		_page_box.add_child(_pages[s])

	var actions := UiKit.hbox(12)
	_back_button = UiKit.button("", _back, 150)
	_back_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	actions.add_child(_back_button)
	actions.add_child(UiKit.spacer())
	next_button = UiKit.button("", _next, 220, &"BigButton")
	next_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	actions.add_child(next_button)
	add_child(actions)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_retranslate()


## Fills the steps from `config` (usually the last race's setup). A circuit that is not listed,
## e.g. from a race saved on one since hidden, gives way to the default one and its laps.
func load_config(config: RaceConfig) -> void:
	map_index = MapCatalog.index_of(config.map_path)
	var listed := map_index >= 0
	if not listed:
		map_index = maxi(0, MapCatalog.index_of(RaceConfig.DEFAULT_MAP))
	_set_laps(config.laps if listed and config.laps > 0 else maps[map_index].laps)
	fuel.select(clampi(config.fuel_level, 0, FUEL_NAMES.size() - 1))
	drivers.load_seats(config)
	_refresh_map()
	_retranslate()


## Sets up the online game in room `code` (this computer hosts it).
func set_online(code: String) -> void:
	_code = code
	_room_bar.visible = true
	_room_players.visible = true
	drivers.online = true  # The players come with set_players().
	_retranslate_buttons()


## Back to setting up a local game.
func set_offline() -> void:
	_code = ""
	_room_bar.visible = false
	_room_players.visible = false
	drivers.set_offline()
	_retranslate_buttons()


func is_online() -> bool:
	return not _code.is_empty()


## Online: everyone in the room, the host (this computer) first: [{"peer", "name"}].
func set_players(players: Array) -> void:
	_room_code.text = tr("Room code: %s") % _code
	var names := players.map(func(p: Dictionary) -> String: return str(p["name"]))
	if players.size() <= 1:
		_room_players.text = tr("Share the code with your friends: they choose Online game, then Join room, and type it in.")
	else:
		_room_players.text = tr("In the room: %s.") % ", ".join(names.slice(0, 1).map(func(n: String) -> String: return tr("%s (host)") % n) + names.slice(1))
	drivers.set_online_players(players.slice(1))
	_refresh_summary()


## Online: player `peer` changed their name (unless "") or asked for a livery (unless -1);
## `players` is everyone in the room, as in set_players().
func update_player(peer: int, player_name: String, livery: int, players: Array) -> void:
	drivers.update_player(peer, player_name, livery)
	if not player_name.is_empty():
		set_players(players)


## The race described by the current values.
func build_config() -> RaceConfig:
	var config := RaceConfig.new()
	config.map_path = maps[map_index].path
	config.laps = laps.get_selected_id()
	config.fuel_level = fuel.selected
	config.seats = drivers.racing_seats()
	return config


## Picks circuit `index`: the laps reset to its default, the petrol to the same choice (easy,
## default or hard) on it, and the scene shows it.
func select_map(index: int) -> void:
	map_index = index
	_set_laps(maps[index].laps)
	_retranslate_fuel()
	_refresh_map()
	_refresh_summary()
	map_selected.emit(maps[index].path)


func show_step(to: Step) -> void:
	step = to
	for s in _pages:
		_pages[s].visible = s == to
	UiKit.select_only(_tabs, to)
	_retranslate_buttons()
	if to == Step.CIRCUIT:
		map_selected.emit(maps[map_index].path)
	step_changed.emit()
	setup_changed.emit()


func _back() -> void:
	if step == Step.CIRCUIT:
		title_requested.emit()
	else:
		show_step(step - 1 as Step)


func _next() -> void:
	if step == Step.OPTIONS:
		start_requested.emit(build_config())
	else:
		show_step(step + 1 as Step)


func _reset_options() -> void:
	_set_laps(maps[map_index].laps)
	fuel.select(RaceConfig.DEFAULT_FUEL_LEVEL)
	_refresh_summary()


func _set_laps(value: int) -> void:
	laps.select(clampi(value, 1, RaceConfig.MAX_LAPS) - 1)


func _retranslate() -> void:
	_retranslate_buttons()
	_retranslate_fuel()
	_refresh_map()
	_refresh_summary()


## The tab, Back and Next captions, which depend on the step.
func _retranslate_buttons() -> void:
	_title.text = tr("Online game") if is_online() else tr("Local game")
	if is_online():
		_room_code.text = tr("Room code: %s") % _code
	for s: Step in STEP_NAMES:
		_tabs[s].text = "%d  %s" % [s + 1, tr(STEP_NAMES[s])]
	_back_button.text = (tr("Close room") if is_online() else tr("Title screen")) if step == Step.CIRCUIT else tr("Back")
	next_button.text = tr("Start race") if step == Step.OPTIONS \
		else tr("Next: %s") % tr(STEP_NAMES[step + 1 as Step])


func _build_circuit_page() -> VBoxContainer:
	var box := UiKit.vbox(12)
	_map_hint = UiKit.paragraph("Pick a circuit. It is shown in full on the right: drag to look around.")
	box.add_child(_map_hint)
	for i in maps.size():
		var b := UiKit.toggle("", select_map.bind(i))
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Built in _refresh_map().
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_map_buttons.append(b)
		box.add_child(b)
	_map_info = UiKit.paragraph("")
	box.add_child(_map_info)
	# One lap at a glance: the colours in order from the start line.
	_map_strip = HBoxContainer.new()
	_map_strip.add_theme_constant_override("separation", 2)
	box.add_child(_map_strip)
	return box


func _build_options_page() -> VBoxContainer:
	var box := UiKit.vbox(12)
	laps = UiKit.option(160)
	for value in range(1, RaceConfig.MAX_LAPS + 1):
		laps.add_item(str(value), value)
	laps.item_selected.connect(func(_index: int) -> void: _refresh_summary())
	box.add_child(UiKit.field("Laps", laps))
	fuel = UiKit.option(160)  # Named for the chosen circuit in _retranslate_fuel().
	for i in FUEL_NAMES.size():
		fuel.add_item("", i)
	fuel.select(RaceConfig.DEFAULT_FUEL_LEVEL)
	fuel.item_selected.connect(func(_index: int) -> void: _refresh_summary())
	box.add_child(UiKit.field("Starting petrol", fuel))
	_reset_button = UiKit.button("Reset to defaults", _reset_options, 220)
	box.add_child(_reset_button)
	_rules_hint = UiKit.paragraph("Roll 1d6 and move up to that many squares. Each square costs the priciest "
		+ "colour entered so far this move: yellow 0, red 1, blue 2 cl. Out of petrol, out of the race. "
		+ "First across the line after the last lap wins.")
	box.add_child(_rules_hint)
	box.add_child(UiKit.label("Ready to race", &"Heading"))
	_summary = UiKit.paragraph("", &"")
	box.add_child(_summary)
	return box


func _refresh_map() -> void:
	for i in maps.size():
		_map_buttons[i].text = tr(maps[i].name) + (" " + tr("(short)") if maps[i].short else "")
	UiKit.select_only(_map_buttons, map_index)
	var track := maps[map_index]
	var counts := {Track.SquareColor.YELLOW: 0, Track.SquareColor.RED: 0, Track.SquareColor.BLUE: 0}
	for i in track.size():
		counts[track.color_at(i)] += 1
	_map_info.text = tr("%d squares a lap: %d yellow, %d red, %d blue. %d laps by default.") % [
		track.size(), counts[Track.SquareColor.YELLOW], counts[Track.SquareColor.RED],
		counts[Track.SquareColor.BLUE], track.laps]
	if track.short:
		_map_info.text += " " + tr("A short circuit: less petrol and power, and the tyres wear out sooner.")
	for child in _map_strip.get_children():
		child.queue_free()
	for i in track.size():
		var cell := ColorRect.new()
		cell.color = BoardView.SQUARE_COLORS[track.color_at(i)]
		cell.custom_minimum_size = Vector2(0, 18)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_map_strip.add_child(cell)


func _refresh_summary() -> void:
	if drivers.seats.is_empty():
		return  # Not loaded yet.
	var names := []
	for seat in drivers.racing_seats():
		var suffix := ""
		if seat["controller"] == RaceConfig.CONTROLLER_BOT:
			suffix = " " + tr("(bot)")
		elif seat["controller"] == RaceConfig.CONTROLLER_REMOTE:
			suffix = " " + tr("(online)")
		names.append(tr(seat["name"]) + suffix)
	_summary.text = tr("%s, %d laps.") % [tr(maps[map_index].name), laps.get_selected_id()] + "\n" + ", ".join(names) + "."
	setup_changed.emit()


## Names the petrol choices with their amounts on the chosen circuit.
func _retranslate_fuel() -> void:
	var options := maps[map_index].fuel_options()
	for i in options.size():
		fuel.set_item_text(i, tr(FUEL_NAMES[i]) + " (%d cl)" % options[i])
