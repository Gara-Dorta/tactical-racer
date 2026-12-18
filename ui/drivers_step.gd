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
	_settle_liveries()
	_rebuild_rows()
	changed.emit()


## The liveries (indices into RaceConfig.LIVERIES) the racing drivers other than `except` wear.
func taken_liveries(except := -1) -> Array[int]:
	var taken: Array[int] = []
	for i in count:
		if i != except:
			taken.append(RaceConfig.livery_index(seats[i]["color"]))
	return taken


## The racing driver other than `except` who wears livery `livery`, or -1.
func _wearer(livery: int, except: int) -> int:
	for i in count:
		if i != except and RaceConfig.livery_index(seats[i]["color"]) == livery:
			return i
	return -1


## Paints driver `index`'s car in livery `livery`, unless another driver races in it. True if
## the car now wears it.
func pick_livery(index: int, livery: int) -> bool:
	if livery < 0 or livery >= RaceConfig.LIVERIES.size() or taken_liveries(index).has(livery):
		return false
	_wear(index, livery)
	_close_picker()
	_rebuild_rows()
	changed.emit()
	return true


func _wear(index: int, livery: int) -> void:
	seats[index]["color"] = RaceConfig.LIVERIES[livery]["color"]
	seats[index]["helmet"] = RaceConfig.LIVERIES[livery]["helmet"]


## Gives a free livery to every racing driver whose colour is not one of the liveries or is
## already worn by a driver above them (more drivers joined, or an old setup was loaded).
func _settle_liveries() -> void:
	var taken: Array[int] = []
	for i in count:
		var livery := RaceConfig.livery_index(seats[i]["color"])
		if livery < 0 or taken.has(livery):
			livery = range(RaceConfig.LIVERIES.size()).filter(func(l: int) -> bool: return not taken.has(l))[0]
			_wear(i, livery)
		taken.append(livery)


## Opens the colour picker under driver `index`'s swatch: the eight liveries, the ones other
## drivers wear crossed out and not clickable.
func _open_picker(index: int) -> void:
	_close_picker()
	_picker = PopupPanel.new()
	_picker.add_theme_stylebox_override("panel", get_theme_stylebox("panel", "PopupMenu"))
	var box := UiKit.vbox(8)
	box.add_child(UiKit.label("Pick a colour", &"Small"))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	var own := RaceConfig.livery_index(seats[index]["color"])
	for l in RaceConfig.LIVERIES.size():
		var b := _car_button(l, l == own, pick_livery.bind(index, l), Vector2(96, 64))
		var wearer := _wearer(l, index)
		if wearer >= 0:
			b.disabled = true
			b.get_child(0).modulate.a = 0.3
			var cross := UiKit.label("✕", &"Heading", true)
			cross.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			cross.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cross.add_theme_font_size_override("font_size", 40)
			b.add_child(cross)
			b.tooltip_text = tr("Taken by %s") % tr(RaceConfig.seat_name(seats[wearer], wearer))
		grid.add_child(b)
	box.add_child(grid)
	_picker.add_child(box)
	add_child(_picker)
	_picker.popup_hide.connect(_close_picker)
	var swatch: Control = _rows.get_child(index).get_node("Swatch")
	_picker.popup(Rect2i(Vector2i(swatch.get_screen_position() + Vector2(0, swatch.size.y + 4)), Vector2i.ZERO))


func _close_picker() -> void:
	if is_instance_valid(_picker):
		_picker.queue_free()
	_picker = null


func _rebuild_rows() -> void:
	for child in _rows.get_children():
		child.queue_free()
	for i in count:
		_rows.add_child(_seat_row(i))


func _seat_row(index: int) -> HBoxContainer:
	var seat := seats[index]
	var row := UiKit.hbox(10)
	var swatch := _car_button(RaceConfig.livery_index(seat["color"]), false, _open_picker.bind(index), Vector2(66, 44))
	swatch.name = "Swatch"
	swatch.tooltip_text = "Change colour"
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


## A button showing the car in livery `livery` (none if -1) on a cream card, ringed in ink
## (thicker when `chosen`), the ring turning the helmet colour on hover. Taken ones fade.
func _car_button(livery: int, chosen: bool, on_press: Callable, size: Vector2) -> Button:
	var b := UiKit.button("", on_press, int(size.x))
	b.custom_minimum_size = size
	var helmet: Color = RaceConfig.LIVERIES[livery]["helmet"] if livery >= 0 else Palette.INK
	for state in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, _swatch_style(helmet, state, chosen))
	var photo := TextureRect.new()
	if livery >= 0:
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
