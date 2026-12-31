class_name Hud
extends CanvasLayer
## In-race interface: turn banner, fuel and standings, dice, the current driver's bonus cards
## (HandView; the piles themselves are on the board, see CardPilesView), camera buttons and the
## finish screen. It only shows state and reports button presses; the race decides.
## Styling comes from ui/theme.tres through theme type variations. Fixed captions are English
## message ids the controls translate themselves; text built from values goes through tr().

signal roll_requested
## The pit button was clicked: stop (or not) at the next pit entry.
signal pit_requested
## A card in the hand was clicked (its index).
signal card_clicked(index: int)
signal menu_requested
signal restart_requested
signal setup_requested
signal camera_requested(action: StringName)
## A gauge was clicked: show the tutorial's page on it (one of TutorialScreen.PAGE_NAMES).
signal help_requested(topic: String)
## The starting grid card was closed (Start button or its time ran out).
signal grid_closed

## Space between the message and the panels on either side.
const MESSAGE_MARGIN := 14.0
## The group of the "?" buttons beside the gauges, which the settings can hide.
const HELP_MARKS := &"help_marks"

## How long the starting grid card stays up unless Start is pressed first.
## Whether the finish screen offers Race again (not to a joined online player).
var can_restart := true
var _race_again: Button
var grid_card_seconds := 6.0

var _root: Control
var _game_widgets: Array[Control] = []
var _turn_dot: Panel
var _turn_label: Label
var _fuel_label: Label
var _fuel_bar: ProgressBar
## The current driver's skids (of the five that owe a pit stop, on a circuit with a pit lane).
var _skids_label: Label
var _standings: VBoxContainer
var _roll_button: Button
var _pit_button: Button
var _die: DieView
var _message: Label
## The message's dark bar, and the empty space kept for it under the hand.
var _message_bar: PanelContainer
var _message_slot: Control
var _dice_panel: PanelContainer
var _camera_panel: PanelContainer
var _over: PanelContainer
var _over_label: Label
var _results: GridContainer
var _grid_card: PanelContainer
var _grid_rows: GridContainer
## Counts grid cards shown, so an old card's timer cannot close a new one.
var _grids_shown := 0
var _bonus_label: Label
## The off-track check die, shown beside the dice face after a six.
var _check_box: VBoxContainer
var _check_die: DieView
var _check_caption: Label
## The squares the bonus label shows.
var _bonus := 0
var hand: HandView
## The circuit from above with every car on it (under the standings).
var minimap: MinimapView
## The message refresh() last showed, put back when a move preview ends.
var _turn_message := ""


func _ready() -> void:
	_root = UiKit.screen_root()
	add_child(_root)
	# Cards fly on a layer above everything, added last.
	var fly_layer := Control.new()
	fly_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	fly_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand = HandView.new(fly_layer)
	hand.card_clicked.connect(func(index: int) -> void: card_clicked.emit(index))
	_opens_tutorial(hand.meter_panel, "Sixes and ones")
	hand.meter_panel.get_child(0).add_child(_help_mark("Sixes and ones", hand.meter_panel.tooltip_text))
	_build_turn_panel()
	_build_fuel_panel()
	_build_dice_panel()
	_build_message()
	_build_camera_panel()
	_build_game_over()
	_build_grid_card()
	_root.add_child(fly_layer)
	hide_game()


func hide_game() -> void:
	_over.visible = false
	_grid_card.visible = false
	for child in hand.fly_layer.get_children():
		child.queue_free()
	for w in _game_widgets:
		w.visible = false


func show_game() -> void:
	_over.visible = false
	for w in _game_widgets:
		w.visible = true


## The finish screen: `text` as the headline over the results, one row each:
## {"color", "name", "status"}, first place first.
func show_game_over(text: String, rows: Array[Dictionary] = []) -> void:
	_over_label.text = text
	_race_again.visible = can_restart
	_clear(_results)
	for i in rows.size():
		var row := rows[i]
		_results.add_child(UiKit.label("%d." % (i + 1), &"Heading"))
		_results.add_child(_dot(row["color"]))
		_results.add_child(UiKit.label(row["name"]))
		_results.add_child(UiKit.label(row["status"], &"Small"))
	_results.visible = not rows.is_empty()
	_over.visible = true
	_set_can_roll(false)


## can_act: the current player is a local human and nothing is animating.
func refresh(session: RaceSession, can_act: bool) -> void:
	var state := session.state
	var p := state.current_player()
	var human := session.is_local_human(state.current)
	var current_name := session.driver_name(state.current)
	(_turn_dot.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = p.color
	minimap.current = state.current
	_turn_label.text = tr("%s's turn · Lap %d/%d") % [current_name, state.lap_of(state.current), state.laps]
	_fuel_label.text = tr("Fuel · %d cl") % p.fuel
	_fuel_bar.value = p.fuel
	_skids_label.text = tr("Skids · %d/%d") % [p.skids, state.track.skids_per_pit()] if state.track.has_pit() \
		else tr("Skids · %d") % p.skids
	for child in _standings.get_children():
		child.queue_free()
	for i in state.standings():
		var other := state.players[i]
		var status := tr("lap %d · %d cl") % [state.lap_of(i), other.fuel]
		if other.finished:
			status = tr("finished · place %d") % other.place
		elif other.stranded:
			status = tr("out of petrol")
		elif other.off_track:
			status = tr("off track") + " · " + status
		elif other.in_pit:
			status = tr("in the pits") + " · " + status
		elif state.pit_owed(i):
			status = tr("tyres worn") + " · " + status
		if state.is_lapped(i) and not other.stranded:
			status = tr("lapped") + " · " + status
		if not other.finished and not other.stranded and other.skids > 0:
			status += " · " + (tr("skids: %d/%d") % [other.skids, state.track.skids_per_pit()] if state.track.has_pit()
				else tr("skids: %d") % other.skids)
		if not other.cards.is_empty():
			status += " · " + tr("cards: %d") % other.cards.size()
		var driver := session.driver_name(i) + (" " + tr("(bot)") if session.is_bot(i) else "")
		_standings.add_child(_player_row(other.color, driver, status, i == state.current))
	_set_can_roll(can_act and state.can_choose())
	if state.phase == GameState.Phase.ROLL and p.next_roll > 0:
		_die.show_value(p.next_roll)
	_pit_button.visible = state.can_select_pit()
	_pit_button.disabled = not can_act
	_pit_button.button_pressed = p.pit_wanted
	hand.show_hand(state.current, p.cards, state.selected_card if state.is_rolling() else -1,
		can_act and state.can_play_card(), p.sixes, p.ones)
	show_bonus(state.power_bonus + state.card_bonus)
	if state.phase == GameState.Phase.MOVE:
		_die.show_value(state.dice)
	elif state.is_rolling():
		hide_check()
	_turn_message = _turn_text(state, human, current_name)
	_write_message(_turn_message)


## What the current player is to do now.
func _turn_text(state: GameState, human: bool, current_name: String) -> String:
	var p := state.current_player()
	if state.is_rolling():
		if not human:
			return tr("%s is thinking…") % current_name
		if p.next_roll > 0:
			return ""  # About to be moved by itself.
		if state.selected_card >= 0:
			return tr("Card +%d ready: roll the dice  (Space)") % p.cards[state.selected_card]
		if state.phase == GameState.Phase.ROLL_OFF:
			return tr("Roll-off: roll  (Space). The highest goes first, and you move this roll")
		if p.in_pit:
			return tr("In the pit lane: roll to drive on  (Space)")
		if state.pit_owed(state.current):
			return tr("Worn tyres: you will turn into the pits at the next entry. Roll  (Space)")
		if state.power_ready():
			return tr("First turn of the lap: your power (+%d) adds to the roll. Roll  (Space)") % p.power
		if not p.cards.is_empty() and not state.can_play_card():
			return tr("Roll the dice  (Space). A card cannot take you over the finish line")
		if not p.cards.is_empty():
			return tr("Roll the dice  (Space), or click a card to add it first")
		return tr("Roll the dice  (Space)")
	if state.phase != GameState.Phase.MOVE:
		return ""
	if not human:
		return tr("%s rolled %d and is picking a square…") % [current_name, state.roll]
	var legal := state.legal_steps()
	var text := tr("Rolled %d: click a lit square, or press 1-%d") % [state.roll, mini(legal.max(), GameState.DICE_SIDES)]
	if state.power_bonus > 0 and state.card_bonus > 0:
		text = tr("%d + power %d + card %d = %d: click a lit square. The card's squares cost only their own colour") \
			% [state.dice, state.power_bonus, state.card_bonus, state.roll]
	elif state.power_bonus > 0:
		text = tr("%d + power %d = %d: click a lit square") % [state.dice, state.power_bonus, state.roll]
	elif state.card_bonus > 0:
		text = tr("%d + card %d = %d: click a lit square. The card's squares cost only their own colour") \
			% [state.dice, state.card_bonus, state.roll]
	if state.card_stops_at_line():
		text += "  " + tr("(a card cannot take you over the finish line)")
	var affordable := state.affordable_steps()
	if affordable < state.roll:
		text += "  " + tr("(petrol for %d at most)") % affordable
	return text


func set_fuel_capacity(capacity: int) -> void:
	_fuel_bar.max_value = capacity


func set_message(text: String) -> void:
	_write_message(text)


## Puts back the message of the last refresh() (after a move preview).
func restore_message() -> void:
	_write_message(_turn_message)


func show_selected_card(index: int) -> void:
	await hand.show_selected(index)


func animate_six(count: int) -> void:
	await hand.animate_six(count)


func animate_one(count: int) -> void:
	await hand.animate_one(count)


## The marked card flies from the hand to the discard pile (`to` on screen, at `to_scale`); its
## value shows by the dice.
func animate_play_card(index: int, value: int, to: Vector2, to_scale: float) -> void:
	show_bonus(_bonus + value)
	await hand.animate_play(index, value, to, to_scale)


func animate_draw_card(value: int, from: Vector2, from_scale: float) -> void:
	await hand.animate_draw(value, from, from_scale)


## Tosses the die: it tumbles in and settles on `value`.
func animate_roll(value: int) -> void:
	_set_can_roll(false)
	hand.lock()
	show_bonus(0)
	hide_check()
	await _die.roll(value)


## Takes the roll the car made in a roll-off: the die, already showing it, hops.
func use_roll(value: int) -> void:
	_set_can_roll(false)
	hand.lock()
	await show_held_roll(value, 0)


## The off-track check after a six: a second die is tossed beside the first and lands on
## `value`, turning red with "Off track!" on a crash (`off_track`), green with "Safe" otherwise.
func animate_check(value: int, off_track: bool) -> void:
	_check_die.tint(Palette.DICE_FACE)
	_check_caption.text = tr("Check")
	_check_box.visible = true
	_check_box.pivot_offset = _check_box.size / 2
	await _check_die.roll(value)
	if off_track:
		Audio.play(&"off_track_alert", 0.0, 0.0)
	_check_die.tint(Palette.SQUARE_RED if off_track else Palette.GRASS)
	_check_caption.text = tr("Off track!") if off_track else tr("Safe")
	var tween := _check_box.create_tween()
	tween.tween_property(_check_box, "scale", Vector2.ONE * 1.35, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_check_box, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	if off_track:
		CardFx.shake(_check_box, "position:x", _check_box.position.x, 6.0, 6, 0.04)
	await tween.finished


## Whether the roll button and the die can be clicked.
func _set_can_roll(on: bool) -> void:
	_roll_button.disabled = not on
	_die.clickable = on


func hide_check() -> void:
	_check_box.visible = false


## Shows a roll held from an earlier turn: the die alone on the dice face, the rest as a bonus.
func show_held_roll(dice: int, bonus: int) -> void:
	hide_check()
	_die.show_value(dice)
	show_bonus(bonus)
	await _die.hop()


func _player_row(color: Color, driver: String, status: String, active: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_dot(color, 14))
	var label := UiKit.label(("▶ " if active else "") + driver, &"Small")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(UiKit.label(status, &"Small"))
	return row


func _build_turn_panel() -> void:
	var panel := UiKit.panel(_root, Control.PRESET_TOP_LEFT, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_END)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_turn_dot = _dot(Palette.WHITE, 22)
	row.add_child(_turn_dot)
	_turn_label = UiKit.label("", &"Heading")
	row.add_child(_turn_label)
	row.add_child(UiKit.button("Menu (Esc)", func() -> void: menu_requested.emit(), 120))
	panel.add_child(row)
	_game_widgets.append(panel)


## Makes clicking `control` ask for the tutorial's page on `topic`.
func _opens_tutorial(control: Control, topic: String) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_STOP
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	control.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			control.accept_event()
			Audio.play(&"ui_click")
			help_requested.emit(topic))


## `control` with a "?" at the end of its row, to show that clicking it explains it.
func _with_help(control: Control, topic: String) -> HBoxContainer:
	var row := UiKit.hbox(8)
	row.add_child(UiKit.expand(control))
	row.add_child(_help_mark(topic, control.tooltip_text))
	return row


func _help_mark(topic: String, tooltip: String) -> PanelContainer:
	var box := StyleBoxFlat.new()
	box.bg_color = Palette.SUN
	box.border_color = Palette.INK
	box.set_border_width_all(2)
	box.set_corner_radius_all(12)
	var mark := PanelContainer.new()
	mark.add_to_group(HELP_MARKS)
	mark.add_theme_stylebox_override("panel", box)
	mark.custom_minimum_size = Vector2(24, 24)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.tooltip_text = tooltip
	var sign := UiKit.label("?", &"Small", true)
	sign.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	mark.add_child(sign)
	_opens_tutorial(mark, topic)
	return mark


func _build_fuel_panel() -> void:
	var panel := UiKit.panel(_root, Control.PRESET_TOP_RIGHT, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(300, 0)
	box.add_theme_constant_override("separation", 8)
	_fuel_label = UiKit.label("")
	_opens_tutorial(_fuel_label, "Petrol")
	_fuel_label.tooltip_text = "Click to see how petrol works"
	box.add_child(_with_help(_fuel_label, "Petrol"))
	_fuel_bar = ProgressBar.new()
	_fuel_bar.show_percentage = false
	_fuel_bar.custom_minimum_size = Vector2(0, 16)
	_opens_tutorial(_fuel_bar, "Petrol")
	_fuel_bar.tooltip_text = _fuel_label.tooltip_text
	box.add_child(_fuel_bar)
	_skids_label = UiKit.label("")
	_skids_label.tooltip_text = "A move costing 6 cl or more is a skid; five skids owe a pit stop for new tyres"
	_opens_tutorial(_skids_label, "Tyres and pits")
	box.add_child(_with_help(_skids_label, "Tyres and pits"))
	box.add_child(HSeparator.new())
	_standings = VBoxContainer.new()
	box.add_child(_standings)
	minimap = MinimapView.new()
	box.add_child(minimap)
	panel.add_child(box)
	_game_widgets.append(panel)


func _build_dice_panel() -> void:
	var panel := UiKit.panel(_root, Control.PRESET_BOTTOM_LEFT, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_die = DieView.new()
	_die.tooltip_text = "Click the die (or press Space) to roll"
	_die.pressed.connect(func() -> void: roll_requested.emit())
	row.add_child(_die)
	_check_box = VBoxContainer.new()
	_check_box.add_theme_constant_override("separation", 0)
	_check_die = DieView.new(66)
	_check_die.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_check_box.add_child(_check_die)
	_check_caption = UiKit.label("", &"Small", true)
	_check_box.add_child(_check_caption)
	_check_box.tooltip_text = "After every six a check die is rolled: on a 1 the car goes off track"
	_check_box.visible = false
	row.add_child(_check_box)
	_bonus_label = UiKit.label("", &"Heading")
	_bonus_label.add_theme_color_override("font_color", CardView.accent_of(10).darkened(0.2))
	_bonus_label.visible = false
	row.add_child(_bonus_label)
	_pit_button = UiKit.toggle("Pit stop", func() -> void: pit_requested.emit(), 130, false)
	_pit_button.tooltip_text = "Turn into the pits at the next pit entry for new tyres (no skids)"
	_pit_button.visible = false
	row.add_child(_pit_button)
	_roll_button = UiKit.button("Roll 1d6", func() -> void: roll_requested.emit(), 150, &"BigButton")
	row.add_child(_roll_button)
	panel.add_child(row)
	_dice_panel = panel
	panel.resized.connect(_fit_message)
	_game_widgets.append(panel)


## The bottom middle: the current driver's sixes and cards, over the message line.
func _build_message() -> void:
	var column := UiKit.vbox(14)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_END
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 24)
	column.add_child(hand)
	_message_slot = Control.new()
	_message_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_message_slot)
	_message_bar = PanelContainer.new()
	_message_bar.theme_type_variation = &"DarkPanel"
	_message = UiKit.label("", &"Message", true)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_bar.add_child(_message)
	_message_slot.add_child(_message_bar)
	_message_slot.item_rect_changed.connect(_place_message)
	_game_widgets.append(column)


func _write_message(text: String) -> void:
	_message.text = text
	_fit_message()


## Keeps the message between the dice and camera panels: as wide as its text, or wrapped onto
## more lines when there is no room for it on one.
func _fit_message() -> void:
	if not _camera_panel:
		return  # still being built
	var font := _message.get_theme_font("font")
	var font_size := _message.get_theme_font_size("font_size")
	var padding := _message_bar.get_theme_stylebox("panel").get_minimum_size()
	var gap := _message_gap()
	var room := gap.y - gap.x - padding.x
	var width := minf(ceilf(font.get_string_size(_message.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) + 2.0, room)
	_message.custom_minimum_size.x = width
	_message.size.x = width  # so that the label knows how many lines it takes
	var lines := _message.get_line_count()
	var height := lines * _message.get_line_height() + (lines - 1) * _message.get_theme_constant("line_spacing")
	_message_bar.size = Vector2(width, height) + padding
	_message_slot.custom_minimum_size.y = _message_bar.size.y
	_place_message()


## In the middle of the screen, or as near it as the panels leave room.
func _place_message() -> void:
	if not _camera_panel:
		return
	var gap := _message_gap()
	var x := clampf((_root.size.x - _message_bar.size.x) * 0.5, gap.x, maxf(gap.x, gap.y - _message_bar.size.x))
	_message_bar.global_position = Vector2(x, _message_slot.global_position.y)


## Where the free space between the bottom panels begins and ends (x, y), across the screen.
func _message_gap() -> Vector2:
	return Vector2(_dice_panel.get_rect().end.x + MESSAGE_MARGIN, _camera_panel.position.x - MESSAGE_MARGIN)


func _build_camera_panel() -> void:
	var panel := UiKit.panel(_root, Control.PRESET_BOTTOM_RIGHT, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for spec in [["◀ Q", &"camera_orbit_left"], ["E ▶", &"camera_orbit_right"], ["+", &"camera_zoom_in"],
			["−", &"camera_zoom_out"], ["", &"camera_reset"]]:
		var action: StringName = spec[1]
		row.add_child(UiKit.button(spec[0], func() -> void: camera_requested.emit(action), 52))
	var reset: Button = row.get_child(-1)
	reset.tooltip_text = "Reset the view (R)"
	reset.draw.connect(_draw_reset_icon.bind(reset))
	box.add_child(row)
	var hint := UiKit.label("Drag: orbit · Wheel: zoom · Right-drag / WASD: pan · R: follow / whole circuit", &"Small")
	hint.add_theme_font_size_override("font_size", 13)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # Under the buttons, no wider: the message needs the room.
	hint.custom_minimum_size.x = row.get_combined_minimum_size().x
	box.add_child(hint)
	panel.add_child(box)
	_camera_panel = panel
	panel.item_rect_changed.connect(_fit_message)
	_root.resized.connect(_fit_message)
	_game_widgets.append(panel)


## Draws a circular arrow, the "reset view" icon, in the button's current text colour.
func _draw_reset_icon(b: Button) -> void:
	var color_name := &"font_color"
	match b.get_draw_mode():
		BaseButton.DRAW_HOVER, BaseButton.DRAW_HOVER_PRESSED:
			color_name = &"font_hover_color"
		BaseButton.DRAW_PRESSED:
			color_name = &"font_pressed_color"
	var color := b.get_theme_color(color_name)
	var center := b.size * 0.5
	var radius := 9.0
	var start := deg_to_rad(-30.0)
	var end := deg_to_rad(245.0)
	b.draw_arc(center, radius, start, end, 32, color, 3.0, true)
	# Arrowhead: its base centred on the arc's end, pointing along the direction of travel.
	var base := center + Vector2.from_angle(end) * radius
	var along := Vector2.from_angle(end + PI * 0.5)
	var side := Vector2.from_angle(end)
	var head := PackedVector2Array([base + along * 6.0, base + side * 5.0, base - side * 5.0])
	b.draw_colored_polygon(head, color)
	# Polygons are not antialiased: trace the edge with a smooth line to hide the jaggies.
	head.append(head[0])
	b.draw_polyline(head, color, 1.0, true)


func _build_game_over() -> void:
	_over = UiKit.panel(_root, Control.PRESET_CENTER, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	box.custom_minimum_size = Vector2(420, 0)
	_over_label = UiKit.label("", &"Title")
	_over_label.add_theme_font_size_override("font_size", 32)
	_over_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_over_label)
	_results = GridContainer.new()
	_results.columns = 4
	_results.add_theme_constant_override("h_separation", 14)
	_results.add_theme_constant_override("v_separation", 6)
	box.add_child(_results)
	var buttons := UiKit.hbox(12)
	_race_again = UiKit.button("Race again", func() -> void: restart_requested.emit(), 180, &"BigButton")
	buttons.add_child(_race_again)
	buttons.add_child(UiKit.button("Back to setup", func() -> void: setup_requested.emit(), 180))
	box.add_child(buttons)
	_over.add_child(box)


## Shows the starting grid until Start is pressed or grid_card_seconds pass. Each row:
## {"color", "name", "time" (ms), "power"}, first on the grid first.
func show_grid(rows: Array[Dictionary]) -> void:
	_clear(_grid_rows)
	for i in rows.size():
		var row := rows[i]
		_grid_rows.add_child(_dot(row["color"]))
		_grid_rows.add_child(UiKit.label("%d. %s" % [i + 1, row["name"]]))
		_grid_rows.add_child(UiKit.label(format_time(row["time"])))
		_grid_rows.add_child(UiKit.label(tr("power %d") % row["power"]))
	_grid_card.visible = true
	_grids_shown += 1
	var shown := _grids_shown
	get_tree().create_timer(grid_card_seconds, false).timeout.connect(func() -> void:
		if shown == _grids_shown:  # not a timer left from an earlier race
			close_grid())
	await grid_closed


func close_grid() -> void:
	if _grid_card.visible:
		_grid_card.visible = false
		grid_closed.emit()


## Empties a grid of rows straight away (queue_free alone would leave them for this frame).
static func _clear(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


## A driver's colour as a small square ringed in ink, so pale paints show on the cream panels.
static func _dot(color: Color, side := 16) -> Panel:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Palette.INK
	style.set_border_width_all(2)
	var dot := Panel.new()
	dot.add_theme_stylebox_override("panel", style)
	dot.custom_minimum_size = Vector2(side, side)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return dot


## A lap time as minutes:seconds.thousandths, e.g. 1:04.250.
static func format_time(ms: int) -> String:
	@warning_ignore("integer_division")
	return "%d:%02d.%03d" % [ms / 60000, (ms / 1000) % 60, ms % 1000]


func _build_grid_card() -> void:
	_grid_card = UiKit.panel(_root, Control.PRESET_CENTER, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	var box := UiKit.vbox(14)
	box.custom_minimum_size = Vector2(460, 0)
	box.add_child(UiKit.label("Starting grid", &"Title"))
	box.add_child(UiKit.paragraph("The fastest in qualifying starts at the front and gets the most power. Power adds to the first roll of each lap, from lap 2."))
	_grid_rows = GridContainer.new()
	_grid_rows.columns = 4
	_grid_rows.add_theme_constant_override("h_separation", 18)
	_grid_rows.add_theme_constant_override("v_separation", 6)
	box.add_child(_grid_rows)
	box.add_child(UiKit.button("Start!", close_grid, 180, &"BigButton"))
	_grid_card.add_child(box)
	_grid_card.visible = false


## Shows the squares added to the dice (power and card), hidden when none.
func show_bonus(bonus: int) -> void:
	_bonus = bonus
	_bonus_label.text = "+%d" % bonus
	_bonus_label.visible = bonus > 0
