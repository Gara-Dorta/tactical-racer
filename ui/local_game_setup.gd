class_name LocalGameSetup
extends VBoxContainer
## Setting up a local game in three steps, in a side panel: the circuit (shown in full beside
## the panel: the scene loads it when `map_selected` fires), the drivers (DriversStep), then
## laps and petrol. Numbered tabs jump to any step; Back and Next walk through them. Emits a
## finished RaceConfig; it never starts races itself.
##
## Text: fixed captions are English message ids that the controls translate themselves (see
## locale/); text built from values goes through tr() and is rebuilt on a language change.

signal start_requested(config: RaceConfig)
signal title_requested
## The circuit picked in the circuit step, for the scene to show.
signal map_selected(path: String)
signal step_changed

enum Step { CIRCUIT, DRIVERS, OPTIONS }
## The steps in order, with their tab names.
const STEP_NAMES := {Step.CIRCUIT: "Circuit", Step.DRIVERS: "Drivers", Step.OPTIONS: "Race"}
## The petrol choices' names, in RaceConfig.fuel_options() order.
const FUEL_NAMES := ["Easy", "Default", "Hard"]

var step: Step = Step.CIRCUIT
var maps: Array[Track] = MapCatalog.all()
var map_index := 0
var drivers: DriversStep
var laps: OptionButton
var fuel: OptionButton
var next_button: Button

var _tabs: Array[Button] = []
var _pages: Dictionary = {}
var _back_button: Button
var _map_buttons: Array[Button] = []
var _map_info: Label
var _map_strip: HBoxContainer
var _summary: Label


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	custom_minimum_size = Vector2(552, 0)
	add_child(UiKit.label("Local game", &"Title"))
	var tabs := UiKit.hbox(8)
	for s: Step in STEP_NAMES:
		var tab := UiKit.toggle("", show_step.bind(s))
		tab.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Built in _retranslate().
		_tabs.append(tab)
		tabs.add_child(tab)
	add_child(tabs)

	var pages := UiKit.vbox(0)
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(pages)
	drivers = DriversStep.new()
	drivers.changed.connect(_refresh_summary)
	_pages = {Step.CIRCUIT: _build_circuit_page(), Step.DRIVERS: drivers, Step.OPTIONS: _build_options_page()}
	for s in _pages:
		pages.add_child(_pages[s])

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


## Fills the steps from `config` (usually the last race's setup).
func load_config(config: RaceConfig) -> void:
	map_index = maxi(0, MapCatalog.index_of(config.map_path))
	_set_laps(config.laps if config.laps > 0 else maps[map_index].laps)
	_retranslate_fuel()
	_set_fuel(config.start_fuel)
	drivers.load_seats(config)
	_refresh_map()
	_retranslate()


## The race described by the current values.
func build_config() -> RaceConfig:
	var config := RaceConfig.new()
	config.map_path = maps[map_index].path
	config.laps = laps.get_selected_id()
	config.start_fuel = fuel.get_selected_id()
	config.seats = drivers.racing_seats()
	return config


## Picks circuit `index`: the laps reset to its default, the petrol to the same choice (easy,
## default or hard) on it, and the scene shows it.
func select_map(index: int) -> void:
	var fuel_choice := fuel.selected if fuel.selected >= 0 else 1
	map_index = index
	_set_laps(maps[index].laps)
	_retranslate_fuel()
	fuel.select(fuel_choice)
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
	_set_fuel(RaceConfig.default_fuel(maps[map_index]))
	_refresh_summary()


func _set_laps(value: int) -> void:
	laps.select(clampi(value, 1, RaceConfig.MAX_LAPS) - 1)


## Selects the petrol choice worth `value` cl on the chosen circuit, or its default.
func _set_fuel(value: int) -> void:
	var options := RaceConfig.fuel_options(maps[map_index])
	fuel.select(options.find(value) if options.has(value) else 1)


func _retranslate() -> void:
	_retranslate_buttons()
	_retranslate_fuel()
	_refresh_map()
	_refresh_summary()


## The tab, Back and Next captions, which depend on the step.
func _retranslate_buttons() -> void:
	for s: Step in STEP_NAMES:
		_tabs[s].text = "%d  %s" % [s + 1, tr(STEP_NAMES[s])]
	_back_button.text = tr("Title screen") if step == Step.CIRCUIT else tr("Back")
	next_button.text = tr("Start race") if step == Step.OPTIONS \
		else tr("Next: %s") % tr(STEP_NAMES[step + 1 as Step])


func _build_circuit_page() -> VBoxContainer:
	var box := UiKit.vbox(12)
	box.add_child(UiKit.paragraph("Pick a circuit. It is shown in full on the right: drag to look around."))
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
	fuel = UiKit.option(160)  # Filled for the chosen circuit in _retranslate_fuel().
	fuel.item_selected.connect(func(_index: int) -> void: _refresh_summary())
	box.add_child(UiKit.field("Starting petrol", fuel))
	box.add_child(UiKit.button("Reset to defaults", _reset_options, 220))
	box.add_child(UiKit.paragraph("Roll 1d6 and move up to that many squares. Each square costs the priciest "
		+ "colour entered so far this move: yellow 0, red 1, blue 2 cl. Out of petrol, out of the race. "
		+ "First across the line after the last lap wins."))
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
		names.append(tr(seat["name"]) + (" " + tr("(bot)") if seat["controller"] == RaceConfig.CONTROLLER_BOT else ""))
	_summary.text = tr("%s, %d laps.") % [tr(maps[map_index].name), laps.get_selected_id()] + "\n" + ", ".join(names) + "."


## Lists the petrol choices for the chosen circuit (their ids are the cl), keeping the selection.
func _retranslate_fuel() -> void:
	var options := RaceConfig.fuel_options(maps[map_index])
	var selected := fuel.selected
	fuel.clear()
	for i in options.size():
		fuel.add_item(tr(FUEL_NAMES[i]) + " (%d cl)" % options[i], options[i])
	fuel.select(selected if selected >= 0 else 1)
