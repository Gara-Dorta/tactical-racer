class_name DriversStep
extends VBoxContainer
## The drivers step of a local game: how many drivers, and for each a livery, a name and who
## drives the car. A default name shows in the current language until the player types one.

signal changed

const MIN_DRIVERS := 2
const CONTROLLERS := [
	{"id": RaceConfig.CONTROLLER_LOCAL_HUMAN, "label": "Human (this computer)"},
	{"id": RaceConfig.CONTROLLER_BOT, "label": "Bot"},
]

## How many drivers race: the first `count` of `seats`.
var count := MIN_DRIVERS
## Always MAX_SEATS entries, so a driver keeps their setup when the count goes down and up.
var seats: Array[Dictionary] = []

var _count_buttons: Array[Button] = []
var _rows: VBoxContainer
## Swatch styles by livery colour, so rebuilding rows does not make new ones.
var _swatch_styles: Dictionary = {}


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	var header := UiKit.hbox(8)
	header.add_child(UiKit.expand(UiKit.label("How many drivers?", &"Heading")))
	for n in range(MIN_DRIVERS, RaceConfig.MAX_SEATS + 1):
		var b := UiKit.toggle(str(n), set_count.bind(n), 44, false)
		_count_buttons.append(b)
		header.add_child(b)
	add_child(header)
	add_child(UiKit.paragraph("Click a colour to change it. Each car can be driven by a human on this computer or by a bot."))
	_rows = UiKit.vbox(8)
	add_child(_rows)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_rebuild_rows()  # Default names follow the language.


## Fills the step from `config`'s seats.
func load_seats(config: RaceConfig) -> void:
	seats.clear()
	for i in RaceConfig.MAX_SEATS:
		seats.append(config.seats[i].duplicate() if i < config.seats.size() else RaceConfig.default_seat(i))
	set_count(clampi(config.seats.size(), MIN_DRIVERS, RaceConfig.MAX_SEATS))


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
	_rebuild_rows()
	changed.emit()


## Gives driver `index` the next livery no other driver in the race is using.
func next_livery(index: int) -> void:
	var taken := []
	for i in count:
		if i != index:
			taken.append(seats[i]["color"])
	var current := RaceConfig.LIVERIES.map(func(l: Dictionary) -> Color: return l["color"]).find(seats[index]["color"])
	for step in range(1, RaceConfig.LIVERIES.size() + 1):
		var livery: Dictionary = RaceConfig.LIVERIES[(current + step) % RaceConfig.LIVERIES.size()]
		if not taken.has(livery["color"]):
			seats[index]["color"] = livery["color"]
			seats[index]["helmet"] = livery["helmet"]
			break
	_rebuild_rows()


func _rebuild_rows() -> void:
	for child in _rows.get_children():
		child.queue_free()
	for i in count:
		_rows.add_child(_seat_row(i))


func _seat_row(index: int) -> HBoxContainer:
	var seat := seats[index]
	var row := UiKit.hbox(10)
	var swatch := UiKit.button("", next_livery.bind(index), 44)
	swatch.tooltip_text = "Change colour"
	for state in ["normal", "hover", "pressed"]:
		swatch.add_theme_stylebox_override(state, _swatch_style(seat["color"], seat["helmet"], state))
	row.add_child(swatch)
	var name_edit := LineEdit.new()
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
	for c in CONTROLLERS:
		controller.add_item(c["label"])
	controller.select(maxi(0, CONTROLLERS.map(func(c: Dictionary) -> String: return c["id"]).find(seat["controller"])))
	controller.item_selected.connect(func(i: int) -> void:
		seat["controller"] = CONTROLLERS[i]["id"]
		changed.emit())
	row.add_child(controller)
	return row


func _swatch_style(color: Color, helmet: Color, state: String) -> StyleBoxFlat:
	var key := "%s/%s" % [color.to_html(), state]
	if not _swatch_styles.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = color
		style.border_color = helmet if state == "hover" else Palette.INK
		style.set_border_width_all(3 if state == "normal" else 5)
		style.set_corner_radius_all(22)
		_swatch_styles[key] = style
	return _swatch_styles[key]
