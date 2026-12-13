class_name SetupMenu
extends CanvasLayer
## The screens before a race. A title screen (local game, online games, circuit editor; the
## last three are placeholders for now), a settings screen (language), then setting up a local game in three steps:
## circuit, drivers, race options. While choosing, the chosen circuit is shown in full beside
## the panel (the scene loads it when `map_selected` fires). Emits a finished RaceConfig; it
## never starts races itself.
##
## Text: fixed captions are English message ids that the controls translate themselves (see
## locale/); text built from values goes through tr() in _retranslate(), which runs again when
## the language changes, so switching language on the title screen updates everything.

signal start_requested(config: RaceConfig)
signal quit_requested
## The circuit picked in the circuit step, for the scene to show.
signal map_selected(path: String)
## A different page is showing; the scene moves the camera clear of the side panel.
signal page_changed(page: Page)

enum Page { TITLE, SETTINGS, CIRCUIT, DRIVERS, OPTIONS }
const STEPS := [Page.CIRCUIT, Page.DRIVERS, Page.OPTIONS]
const STEP_NAMES := {Page.CIRCUIT: "Circuit", Page.DRIVERS: "Drivers", Page.OPTIONS: "Race"}
## Languages offered on the settings screen, each named in itself.
const LANGUAGES := [{"locale": "en", "name": "English"}, {"locale": "es", "name": "Español"}]
## Width of the side panel during the local game steps; the scene keeps the map clear of it.
const SIDE_PANEL_WIDTH := 600.0
const MIN_DRIVERS := 2
const CONTROLLERS := [
	{"id": RaceConfig.CONTROLLER_LOCAL_HUMAN, "label": "Human (this computer)"},
	{"id": RaceConfig.CONTROLLER_BOT, "label": "Bot"},
]
const SQUARE_COLORS := {
	Track.SquareColor.YELLOW: Palette.SQUARE_YELLOW,
	Track.SquareColor.RED: Palette.SQUARE_RED,
	Track.SquareColor.BLUE: Palette.SQUARE_BLUE,
}

var page: Page = Page.TITLE
## Valid circuits found in res://maps: {path, name, laps, track}.
var maps: Array[Dictionary] = []
var map_index := 0

var _root: Control
var _title_panel: PanelContainer
var _title_note: Label
var _settings_panel: PanelContainer
var _language_buttons: Array[Button] = []
var _side_panel: PanelContainer
var _step_tabs: Array[Button] = []
var _pages: Dictionary = {}
var _back_button: Button
var _next_button: Button
var _map_buttons: Array[Button] = []
var _map_info: VBoxContainer
var _laps: SpinBox
var _fuel: SpinBox
var _options_summary: Label
var _count_buttons: Array[Button] = []
var _rows: VBoxContainer
## Always MAX_SEATS entries; the first _count are in the race.
var _seats: Array[Dictionary] = []
var _count := MIN_DRIVERS


func _ready() -> void:
	_root = UiKit.screen_root()
	add_child(_root)
	_find_maps()
	_build_title()
	_build_settings()
	_build_side_panel()
	_show(Page.TITLE)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_retranslate()


## Rewrites the text that is built from values, in the current language.
func _retranslate() -> void:
	for i in _step_tabs.size():
		_step_tabs[i].text = "%d  %s" % [i + 1, tr(STEP_NAMES[STEPS[i]])]
	var step := STEPS.find(page)
	if step >= 0:
		_back_button.text = tr("Back") if step > 0 else tr("Title screen")
		_next_button.text = tr("Start race") if step == STEPS.size() - 1 \
			else tr("Next: %s") % tr(STEP_NAMES[STEPS[step + 1]])
	_laps.suffix = " " + tr("laps")
	var current := TranslationServer.get_locale().substr(0, 2)
	for i in _language_buttons.size():
		_language_buttons[i].button_pressed = LANGUAGES[i]["locale"] == current
	if not _seats.is_empty():
		_refresh_maps()
		_refresh_summary()
		_rebuild_rows()


## Shows the title screen, with the local game steps filled in from `config` (usually the
## last race's setup).
func open(config: RaceConfig) -> void:
	_seats.clear()
	for i in RaceConfig.MAX_SEATS:
		_seats.append(config.seats[i].duplicate() if i < config.seats.size() else RaceConfig.default_seat(i))
	map_index = maxi(0, maps.map(func(m: Dictionary) -> String: return m["path"]).find(config.map_path))
	_laps.value = config.laps if config.laps > 0 else maps[map_index]["laps"]
	_fuel.value = config.start_fuel
	_set_count(clampi(config.seats.size(), MIN_DRIVERS, RaceConfig.MAX_SEATS))
	_refresh_maps()
	_title_note.text = ""
	_show(Page.TITLE)
	visible = true


## The race described by the menu's current values.
func build_config() -> RaceConfig:
	var config := RaceConfig.new()
	config.map_path = maps[map_index]["path"]
	config.laps = int(_laps.value)
	config.start_fuel = int(_fuel.value)
	for i in _count:
		var seat := _seats[i].duplicate()
		var name_text := str(seat["name"]).strip_edges()
		seat["name"] = name_text if not name_text.is_empty() else RaceConfig.DEFAULT_NAMES[i]
		config.seats.append(seat)
	return config


## Picks circuit `index`: the laps reset to its default and the scene shows it.
func select_map(index: int) -> void:
	map_index = index
	_laps.value = maps[index]["laps"]
	_refresh_maps()
	map_selected.emit(maps[index]["path"])


## Moves to the page `to`. The local game steps can be visited in any order.
func go_to(to: Page) -> void:
	if to == Page.OPTIONS:
		_refresh_summary()
	_show(to)
	if to == Page.CIRCUIT:
		map_selected.emit(maps[map_index]["path"])


func _show(to: Page) -> void:
	var changed := to != page
	page = to
	_title_panel.visible = to == Page.TITLE
	_settings_panel.visible = to == Page.SETTINGS
	_side_panel.visible = STEPS.has(to)
	for p in _pages:
		_pages[p].visible = p == to
	var step := STEPS.find(to)
	for i in _step_tabs.size():
		_step_tabs[i].button_pressed = i == step
	_retranslate()
	if changed:
		page_changed.emit(to)


func _back() -> void:
	var step := STEPS.find(page)
	go_to(STEPS[step - 1] if step > 0 else Page.TITLE)


func _next() -> void:
	var step := STEPS.find(page)
	if step == STEPS.size() - 1:
		start_requested.emit(build_config())
	else:
		go_to(STEPS[step + 1])


# --- Title screen ---------------------------------------------------------------------------

func _build_title() -> void:
	_title_panel = UiKit.center_panel(_root)
	var box := UiKit.vbox(14)
	box.custom_minimum_size = Vector2(460, 0)
	_title_panel.add_child(box)
	var title := UiKit.label("Tactical Racer", &"Title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var tagline := UiKit.label("Roll, pick a square, mind the petrol.", &"Small")
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(tagline)
	box.add_child(_wide(UiKit.button("Create local game", func() -> void: go_to(Page.CIRCUIT), 0, &"BigButton")))
	box.add_child(_wide(UiKit.button("Create online game", _coming_soon.bind("Online games are coming soon."))))
	box.add_child(_wide(UiKit.button("Join online game", _coming_soon.bind("Online games are coming soon."))))
	box.add_child(_wide(UiKit.button("Create new circuit", _coming_soon.bind("The circuit editor is coming soon."))))
	box.add_child(_wide(UiKit.button("Settings", go_to.bind(Page.SETTINGS))))
	box.add_child(_wide(UiKit.button("Quit", func() -> void: quit_requested.emit())))
	_title_note = UiKit.label("", &"Small")
	_title_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title_note)


# --- Settings -------------------------------------------------------------------------------

func _build_settings() -> void:
	_settings_panel = UiKit.center_panel(_root)
	var box := UiKit.vbox(14)
	box.custom_minimum_size = Vector2(460, 0)
	_settings_panel.add_child(box)
	box.add_child(UiKit.label("Settings", &"Title"))
	var languages := UiKit.hbox(8)
	for language in LANGUAGES:
		var b := UiKit.button(language["name"], _set_language.bind(language["locale"]), 0)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Always in its own language.
		_language_buttons.append(b)
		languages.add_child(b)
	box.add_child(UiKit.field("Language", languages))
	var actions := UiKit.hbox(12)
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_child(UiKit.button("Back", go_to.bind(Page.TITLE), 150))
	box.add_child(actions)


func _set_language(locale: String) -> void:
	UserSettings.set_locale(locale)
	_retranslate()  # Also re-presses the right language button if this one was already on.


## Placeholder for buttons whose screens do not exist yet.
func _coming_soon(note: String) -> void:
	_title_note.text = note


func _wide(control: Control) -> Control:
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return control


# --- Local game steps -----------------------------------------------------------------------

func _build_side_panel() -> void:
	_side_panel = UiKit.panel(_root, Control.PRESET_LEFT_WIDE, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH)
	var box := UiKit.vbox(14)
	box.custom_minimum_size = Vector2(SIDE_PANEL_WIDTH - 48, 0)
	_side_panel.add_child(box)
	box.add_child(UiKit.label("Local game", &"Title"))
	var tabs := UiKit.hbox(8)
	for i in STEPS.size():
		var to: Page = STEPS[i]
		var tab := UiKit.button("", go_to.bind(to), 0)
		tab.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Built by _retranslate().
		tab.toggle_mode = true
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_step_tabs.append(tab)
		tabs.add_child(tab)
	box.add_child(tabs)

	var pages := UiKit.vbox(0)
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(pages)
	_pages[Page.CIRCUIT] = _build_circuit_page()
	_pages[Page.DRIVERS] = _build_drivers_page()
	_pages[Page.OPTIONS] = _build_options_page()
	for p in _pages:
		pages.add_child(_pages[p])

	var actions := UiKit.hbox(12)
	_back_button = UiKit.button("", _back, 150)
	_back_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	actions.add_child(_back_button)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(gap)
	_next_button = UiKit.button("", _next, 220, &"BigButton")
	_next_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	actions.add_child(_next_button)
	box.add_child(actions)


func _build_circuit_page() -> VBoxContainer:
	var box := UiKit.vbox(12)
	var hint := UiKit.label("Pick a circuit. It is shown in full on the right: drag to look around.", &"Small")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	for i in maps.size():
		var b := UiKit.button(maps[i]["name"], select_map.bind(i), 0)
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_map_buttons.append(b)
		box.add_child(b)
	_map_info = UiKit.vbox(8)
	box.add_child(_map_info)
	return box


func _build_drivers_page() -> VBoxContainer:
	var box := UiKit.vbox(12)
	var header := UiKit.hbox(8)
	var heading := UiKit.label("How many drivers?", &"Heading")
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	for n in range(MIN_DRIVERS, RaceConfig.MAX_SEATS + 1):
		var b := UiKit.button(str(n), _set_count.bind(n), 44)
		b.toggle_mode = true
		_count_buttons.append(b)
		header.add_child(b)
	box.add_child(header)
	var hint := UiKit.label("Click a colour to change it. Each car can be driven by a human on this computer or by a bot.", &"Small")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	_rows = UiKit.vbox(8)
	box.add_child(_rows)
	return box


func _build_options_page() -> VBoxContainer:
	var box := UiKit.vbox(12)
	_laps = _spin(1, 9, 1, "")
	box.add_child(UiKit.field("Laps", _laps))
	_fuel = _spin(20, 400, 10, " cl")
	box.add_child(UiKit.field("Starting petrol", _fuel))
	var rules := UiKit.label("Roll 1d6 and move up to that many squares. Each square costs the priciest "
		+ "colour entered so far this move: yellow 0, red 1, blue 2 cl. Out of petrol, out of the race. "
		+ "First across the line after the last lap wins.", &"Small")
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(rules)
	box.add_child(UiKit.label("Ready to race", &"Heading"))
	_options_summary = UiKit.label("")
	_options_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_options_summary)
	_laps.value_changed.connect(func(_v: float) -> void: _refresh_summary())
	return box


func _refresh_maps() -> void:
	for i in _map_buttons.size():
		_map_buttons[i].button_pressed = i == map_index
	for child in _map_info.get_children():
		child.queue_free()
	var track: Track = maps[map_index]["track"]
	var counts := {}
	for c in SQUARE_COLORS:
		counts[c] = 0
	for i in track.size():
		counts[track.color_at(i)] += 1
	var info := UiKit.label(tr("%d squares a lap: %d yellow, %d red, %d blue. %d laps by default.") % [
		track.size(), counts[Track.SquareColor.YELLOW], counts[Track.SquareColor.RED],
		counts[Track.SquareColor.BLUE], track.laps], &"Small")
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_map_info.add_child(info)
	# One lap at a glance: the colours in order from the start line.
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 2)
	for i in track.size():
		var cell := ColorRect.new()
		cell.color = SQUARE_COLORS[track.color_at(i)]
		cell.custom_minimum_size = Vector2(0, 18)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		strip.add_child(cell)
	_map_info.add_child(strip)


func _refresh_summary() -> void:
	if _options_summary == null or _seats.is_empty():
		return
	var names := []
	for i in _count:
		var seat := _seats[i]
		var n := str(seat["name"]).strip_edges()
		names.append(tr(n if not n.is_empty() else RaceConfig.DEFAULT_NAMES[i])
			+ (" " + tr("(bot)") if seat["controller"] == RaceConfig.CONTROLLER_BOT else ""))
	_options_summary.text = tr("%s, %d laps.") % [tr(maps[map_index]["name"]), int(_laps.value)] + "\n" + ", ".join(names) + "."


func _find_maps() -> void:
	for file in DirAccess.get_files_at("res://maps"):
		if not file.ends_with(".json"):
			continue
		var path := "res://maps/" + file
		var track := Track.load_json(path)
		if track and track.validate() == "":
			maps.append({"path": path, "name": track.name, "laps": track.laps, "track": track})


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
	var swatch := UiKit.button("", _next_livery.bind(index), 44)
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
	# A default name shows in the current language; it is only replaced once the player types.
	name_edit.text = tr(seat["name"])
	name_edit.placeholder_text = tr(RaceConfig.DEFAULT_NAMES[index])
	name_edit.max_length = 20
	name_edit.custom_minimum_size = Vector2(0, 44)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(text: String) -> void: seat["name"] = text)
	row.add_child(name_edit)
	var controller := OptionButton.new()
	controller.focus_mode = Control.FOCUS_NONE
	controller.custom_minimum_size = Vector2(210, 44)
	for c in CONTROLLERS:
		controller.add_item(c["label"])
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
