class_name SetupMenu
extends CanvasLayer
## The screen before a race: circuit, laps, starting petrol, and for each driver a name,
## a livery and who controls the car. Emits a finished RaceConfig; it never starts races itself.

signal start_requested(config: RaceConfig)
signal quit_requested

## Until bots exist a race needs at least two people.
const MIN_DRIVERS := 2
const CONTROLLERS := [
	{"id": RaceConfig.CONTROLLER_LOCAL_HUMAN, "label": "Human (this computer)", "enabled": true},
	{"id": "bot", "label": "Bot (coming soon)", "enabled": false},
]

var _maps: Array[Dictionary] = []
var _map_option: OptionButton
var _laps: SpinBox
var _fuel: SpinBox
var _count_buttons: Array[Button] = []
var _rows: VBoxContainer
## Always MAX_SEATS entries; the first _count are in the race.
var _seats: Array[Dictionary] = []
var _count := MIN_DRIVERS


func _ready() -> void:
	var root := UiKit.screen_root()
	add_child(root)
	_find_maps()
	var panel := UiKit.center_panel(root)
	var box := UiKit.vbox(14)
	box.custom_minimum_size = Vector2(620, 0)
	panel.add_child(box)
	box.add_child(UiKit.label("Tactical Racer", &"Title"))
	var rules := UiKit.label("Roll 1d6 and move up to that many squares. Each square costs the priciest "
		+ "colour entered so far this move: yellow 0, red 1, blue 2 cl. Out of petrol, out of the race. "
		+ "First across the line after the last lap wins.", &"Small")
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(rules)

	box.add_child(UiKit.label("Race", &"Heading"))
	_map_option = OptionButton.new()
	_map_option.focus_mode = Control.FOCUS_NONE
	for m in _maps:
		_map_option.add_item(m["name"])
	_map_option.item_selected.connect(func(i: int) -> void: _laps.value = _maps[i]["laps"])
	box.add_child(UiKit.field("Circuit", _map_option))
	_laps = _spin(1, 9, 1, " laps")
	box.add_child(UiKit.field("Laps", _laps))
	_fuel = _spin(20, 400, 10, " cl")
	box.add_child(UiKit.field("Starting petrol", _fuel))

	var drivers_header := UiKit.hbox(8)
	var heading := UiKit.label("Drivers", &"Heading")
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drivers_header.add_child(heading)
	for n in range(MIN_DRIVERS, RaceConfig.MAX_SEATS + 1):
		var count: int = n
		var b := UiKit.button(str(n), func() -> void: _set_count(count), 44)
		b.toggle_mode = true
		_count_buttons.append(b)
		drivers_header.add_child(b)
	box.add_child(drivers_header)
	_rows = UiKit.vbox(8)
	box.add_child(_rows)

	var actions := UiKit.hbox(12)
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_child(UiKit.button("Quit", func() -> void: quit_requested.emit(), 110))
	actions.add_child(UiKit.button("Start race", func() -> void: start_requested.emit(build_config()), 200, &"BigButton"))
	box.add_child(actions)


## Shows the menu filled in from `config` (usually the last race's setup).
func open(config: RaceConfig) -> void:
	_seats.clear()
	for i in RaceConfig.MAX_SEATS:
		_seats.append(config.seats[i].duplicate() if i < config.seats.size() else RaceConfig.default_seat(i))
	var map_index := maxi(0, _maps.map(func(m: Dictionary) -> String: return m["path"]).find(config.map_path))
	_map_option.select(map_index)
	_laps.value = config.laps if config.laps > 0 else _maps[map_index]["laps"]
	_fuel.value = config.start_fuel
	_set_count(clampi(config.seats.size(), MIN_DRIVERS, RaceConfig.MAX_SEATS))
	visible = true


## The race described by the menu's current values.
func build_config() -> RaceConfig:
	var config := RaceConfig.new()
	config.map_path = _maps[_map_option.selected]["path"]
	config.laps = int(_laps.value)
	config.start_fuel = int(_fuel.value)
	for i in _count:
		var seat := _seats[i].duplicate()
		var name_text := str(seat["name"]).strip_edges()
		seat["name"] = name_text if not name_text.is_empty() else RaceConfig.DEFAULT_NAMES[i]
		config.seats.append(seat)
	return config


func _find_maps() -> void:
	for file in DirAccess.get_files_at("res://maps"):
		if not file.ends_with(".json"):
			continue
		var path := "res://maps/" + file
		var track := Track.load_json(path)
		if track and track.validate() == "":
			_maps.append({"path": path, "name": track.name, "laps": track.laps})


func _spin(lo: float, hi: float, step: float, suffix: String) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = lo
	spin.max_value = hi
	spin.step = step
	spin.suffix = suffix
	spin.custom_minimum_size = Vector2(160, 44)
	return spin


func _set_count(count: int) -> void:
	_count = count
	for i in _count_buttons.size():
		_count_buttons[i].button_pressed = (i + MIN_DRIVERS) == count
	_rebuild_rows()


func _rebuild_rows() -> void:
	for child in _rows.get_children():
		child.queue_free()
	for i in _count:
		_rows.add_child(_seat_row(i))


func _seat_row(index: int) -> HBoxContainer:
	var seat := _seats[index]
	var row := UiKit.hbox(10)
	var swatch := UiKit.button("", func() -> void: _next_livery(index), 44)
	swatch.tooltip_text = "Change colour"
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = seat["color"]
		style.border_color = seat["helmet"] if state == "hover" else Palette.INK
		style.set_border_width_all(3 if state == "normal" else 5)
		style.set_corner_radius_all(22)
		swatch.add_theme_stylebox_override(state, style)
	row.add_child(swatch)
	var name_edit := LineEdit.new()
	name_edit.text = seat["name"]
	name_edit.placeholder_text = RaceConfig.DEFAULT_NAMES[index]
	name_edit.max_length = 20
	name_edit.custom_minimum_size = Vector2(0, 44)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(text: String) -> void: seat["name"] = text)
	row.add_child(name_edit)
	var controller := OptionButton.new()
	controller.focus_mode = Control.FOCUS_NONE
	controller.custom_minimum_size = Vector2(230, 44)
	for c in CONTROLLERS:
		controller.add_item(c["label"])
		controller.set_item_disabled(controller.item_count - 1, not c["enabled"])
	controller.select(maxi(0, CONTROLLERS.map(func(c: Dictionary) -> String: return c["id"]).find(seat["controller"])))
	controller.item_selected.connect(func(i: int) -> void: seat["controller"] = CONTROLLERS[i]["id"])
	row.add_child(controller)
	return row


## Gives driver `index` the next livery no other driver in the race is using.
func _next_livery(index: int) -> void:
	var taken := []
	for i in _count:
		if i != index:
			taken.append(_seats[i]["color"])
	var current := RaceConfig.LIVERIES.map(func(l: Dictionary) -> Color: return l["color"]).find(_seats[index]["color"])
	for step in range(1, RaceConfig.LIVERIES.size() + 1):
		var livery: Dictionary = RaceConfig.LIVERIES[(current + step) % RaceConfig.LIVERIES.size()]
		if not taken.has(livery["color"]):
			_seats[index]["color"] = livery["color"]
			_seats[index]["helmet"] = livery["helmet"]
			break
	_rebuild_rows()
