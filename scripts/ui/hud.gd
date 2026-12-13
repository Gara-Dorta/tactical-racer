class_name Hud
extends CanvasLayer
## On-screen interface: race setup, turn banner, fuel and standings, dice, camera buttons and
## the finish screen. It only shows state and reports button presses; main.gd decides.

signal start_requested(player_count: int)
signal roll_requested
signal restart_requested
signal camera_requested(action: String)

const INK := Color("2b2118")
const PAPER := Color("fdf3e1")
const SUN := Color("ffd23f")

var _root: Control
var _setup: PanelContainer
var _game_widgets: Array[Control] = []
var _turn_dot: ColorRect
var _turn_label: Label
var _fuel_label: Label
var _fuel_bar: ProgressBar
var _standings: VBoxContainer
var _roll_button: Button
var _dice_label: Label
var _message: Label
var _over: PanelContainer
var _over_label: Label


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = _make_theme()
	add_child(_root)
	_build_turn_panel()
	_build_fuel_panel()
	_build_dice_panel()
	_build_message()
	_build_camera_panel()
	_build_setup()
	_build_game_over()
	show_setup()


func show_setup() -> void:
	_setup.visible = true
	_over.visible = false
	for w in _game_widgets:
		w.visible = false


func show_game() -> void:
	_setup.visible = false
	_over.visible = false
	for w in _game_widgets:
		w.visible = true


func show_game_over(text: String) -> void:
	_over_label.text = text
	_over.visible = true
	_roll_button.disabled = true


## can_act: the current player is a local human and nothing is animating.
func refresh(state: GameState, can_act: bool) -> void:
	var p := state.current_player()
	_turn_dot.color = p.color
	_turn_label.text = "%s's turn · Lap %d/%d" % [p.name, state.lap_of(state.current), state.track.laps]
	_fuel_label.text = "Fuel · %d cl" % p.fuel
	_fuel_bar.value = p.fuel
	for child in _standings.get_children():
		child.queue_free()
	for i in state.players.size():
		var other := state.players[i]
		var status := "out of petrol" if other.stranded else "lap %d · %d cl" % [state.lap_of(i), other.fuel]
		_standings.add_child(_player_row(other.color, other.name, status, i == state.current))
	_roll_button.disabled = not (can_act and state.phase == GameState.Phase.ROLL)
	if state.phase == GameState.Phase.ROLL:
		_dice_label.text = "–"
		_message.text = "Roll the dice  (Space)"
	elif state.phase == GameState.Phase.MOVE:
		_dice_label.text = str(state.roll)
		var legal := state.legal_steps()
		var text := "Rolled %d: click a lit square, or press 1-%d" % [state.roll, legal.max()]
		if legal.size() < state.roll:
			text += "  (petrol for %d at most)" % legal.max()
		_message.text = text


func set_fuel_capacity(capacity: int) -> void:
	_fuel_bar.max_value = capacity


func set_message(text: String) -> void:
	_message.text = text


## Spins the dice face for a moment before landing on `value`.
func animate_roll(value: int) -> void:
	_roll_button.disabled = true
	for i in 9:
		_dice_label.text = str(randi_range(1, 6))
		await get_tree().create_timer(0.05 + i * 0.01).timeout
	_dice_label.text = str(value)


func _make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 18
	theme.set_stylebox("panel", "PanelContainer", _style(Color(PAPER, 0.95), 16))
	theme.set_stylebox("normal", "Button", _style(Color.WHITE, 10))
	theme.set_stylebox("hover", "Button", _style(Color("fff4c2"), 10))
	theme.set_stylebox("pressed", "Button", _style(SUN, 10))
	theme.set_stylebox("disabled", "Button", _style(Color("e7dccb"), 10))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for item in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		theme.set_color(item, "Button", INK)
	theme.set_color("font_disabled_color", "Button", Color(INK, 0.45))
	theme.set_color("font_color", "Label", INK)
	var bar_bg := _style(Color("e7dccb"), 7)
	bar_bg.set_border_width_all(2)
	theme.set_stylebox("background", "ProgressBar", bar_bg)
	var bar_fill := _style(Color("4d9a3f"), 7)
	bar_fill.set_border_width_all(0)
	theme.set_stylebox("fill", "ProgressBar", bar_fill)
	return theme


func _style(color: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = INK
	s.set_border_width_all(3)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(12)
	return s


func _panel(preset: Control.LayoutPreset, grow_h: Control.GrowDirection, grow_v: Control.GrowDirection) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.grow_horizontal = grow_h
	panel.grow_vertical = grow_v
	_root.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 24)
	return panel


func _button(text: String, on_press: Callable, min_width := 44) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_width, 44)
	b.pressed.connect(on_press)
	return b


func _label(text: String, size := 18) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	return l


func _player_row(color: Color, driver: String, status: String, active: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var dot := ColorRect.new()
	dot.color = color
	dot.custom_minimum_size = Vector2(14, 14)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(dot)
	var label := _label(("▶ " if active else "") + driver, 15)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(_label(status, 15))
	return row


func _build_turn_panel() -> void:
	var panel := _panel(Control.PRESET_TOP_LEFT, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_END)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_turn_dot = ColorRect.new()
	_turn_dot.custom_minimum_size = Vector2(22, 22)
	_turn_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_turn_dot)
	_turn_label = _label("", 24)
	row.add_child(_turn_label)
	panel.add_child(row)
	_game_widgets.append(panel)


func _build_fuel_panel() -> void:
	var panel := _panel(Control.PRESET_TOP_RIGHT, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(300, 0)
	box.add_theme_constant_override("separation", 8)
	_fuel_label = _label("", 16)
	box.add_child(_fuel_label)
	_fuel_bar = ProgressBar.new()
	_fuel_bar.show_percentage = false
	_fuel_bar.custom_minimum_size = Vector2(0, 16)
	box.add_child(_fuel_bar)
	box.add_child(HSeparator.new())
	_standings = VBoxContainer.new()
	box.add_child(_standings)
	panel.add_child(box)
	_game_widgets.append(panel)


func _build_dice_panel() -> void:
	var panel := _panel(Control.PRESET_BOTTOM_LEFT, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_dice_label = _label("–", 40)
	_dice_label.custom_minimum_size = Vector2(56, 56)
	_dice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var face := StyleBoxFlat.new()
	face.bg_color = Color.WHITE
	face.border_color = INK
	face.set_border_width_all(3)
	face.set_corner_radius_all(10)
	_dice_label.add_theme_stylebox_override("normal", face)
	row.add_child(_dice_label)
	_roll_button = _button("Roll 1d6", func() -> void: roll_requested.emit(), 150)
	_roll_button.add_theme_font_size_override("font_size", 22)
	_roll_button.add_theme_stylebox_override("normal", _style(SUN, 12))
	row.add_child(_roll_button)
	panel.add_child(row)
	_game_widgets.append(panel)


func _build_message() -> void:
	var panel := _panel(Control.PRESET_CENTER_BOTTOM, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	panel.add_theme_stylebox_override("panel", _style(Color(INK, 0.85), 12))
	_message = _label("", 17)
	_message.add_theme_color_override("font_color", PAPER)
	panel.add_child(_message)
	_game_widgets.append(panel)


func _build_camera_panel() -> void:
	var panel := _panel(Control.PRESET_BOTTOM_RIGHT, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for spec in [["◀ Q", "orbit_left"], ["E ▶", "orbit_right"], ["+", "zoom_in"], ["−", "zoom_out"], ["ISO", "reset"]]:
		var action: String = spec[1]
		row.add_child(_button(spec[0], func() -> void: camera_requested.emit(action), 52))
	box.add_child(row)
	box.add_child(_label("Drag: orbit · Wheel: zoom · Right-drag / WASD: pan · R: reset", 13))
	panel.add_child(box)
	_game_widgets.append(panel)


func _build_setup() -> void:
	_setup = _panel(Control.PRESET_CENTER, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(520, 0)
	box.add_child(_label("Tactical Racer", 44))
	box.add_child(_label("Cliffside Circuit · 3 laps · hot seat", 18))
	var rules := _label("Roll 1d6 and move up to that many squares. Each square costs the priciest colour "
		+ "entered so far this move: yellow 0, red 1, blue 2 cl. Out of petrol, out of the race. "
		+ "First across the line after the last lap wins.", 15)
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(rules)
	box.add_child(_label("How many drivers?", 20))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for n in [2, 3, 4]:
		var count: int = n
		row.add_child(_button("%d players" % n, func() -> void: start_requested.emit(count), 150))
	box.add_child(row)
	_setup.add_child(box)


func _build_game_over() -> void:
	_over = _panel(Control.PRESET_CENTER, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	box.custom_minimum_size = Vector2(420, 0)
	_over_label = _label("", 32)
	_over_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_over_label)
	box.add_child(_button("Race again", func() -> void: restart_requested.emit(), 200))
	_over.add_child(box)
