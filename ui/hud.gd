class_name Hud
extends CanvasLayer
## In-race interface: turn banner, fuel and standings, dice, the current driver's bonus cards
## (the piles themselves are on the board, see CardPilesView), camera buttons and the finish screen. It only shows state and reports button presses; the race decides.
## Styling comes from ui/theme.tres through theme type variations. Fixed captions are English
## message ids the controls translate themselves; text built from values goes through tr().

signal roll_requested
## A card in the hand was clicked (its index).
signal card_clicked(index: int)
signal menu_requested
signal restart_requested
signal setup_requested
signal camera_requested(action: StringName)

var _root: Control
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
var _bonus_label: Label
var _sixes: CardFx.SixesMeter
var _hand: HBoxContainer
## Cards on top of everything while they fly between the piles and the hand.
var _fly_layer: Control
## What the hand shows: whose cards, their values, the marked one, and whether it takes clicks.
var _hand_player := -1
var _hand_values: Array[int] = []
var _hand_selected := -1
var _hand_clickable := false

const HAND_RAISE := 24.0
const HOVER_RAISE := 8.0


func _ready() -> void:
	_root = UiKit.screen_root()
	add_child(_root)
	_build_turn_panel()
	_build_fuel_panel()
	_build_dice_panel()
	_build_message()
	_build_camera_panel()
	_build_game_over()
	_fly_layer = Control.new()
	_fly_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fly_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_fly_layer)
	hide_game()


func hide_game() -> void:
	_over.visible = false
	for child in _fly_layer.get_children():
		child.queue_free()
	for w in _game_widgets:
		w.visible = false


func show_game() -> void:
	_over.visible = false
	for w in _game_widgets:
		w.visible = true


func show_game_over(text: String) -> void:
	_over_label.text = text
	_over.visible = true
	_roll_button.disabled = true


## can_act: the current player is a local human and nothing is animating.
func refresh(session: RaceSession, can_act: bool) -> void:
	var state := session.state
	var p := state.current_player()
	var human := session.is_local_human(state.current)
	var current_name := session.driver_name(state.current)
	_turn_dot.color = p.color
	_turn_label.text = tr("%s's turn · Lap %d/%d") % [current_name, state.lap_of(state.current), state.laps]
	_fuel_label.text = tr("Fuel · %d cl") % p.fuel
	_fuel_bar.value = p.fuel
	for child in _standings.get_children():
		child.queue_free()
	for i in state.players.size():
		var other := state.players[i]
		var status := tr("out of petrol") if other.stranded else tr("lap %d · %d cl") % [state.lap_of(i), other.fuel]
		if not other.cards.is_empty():
			status += " · " + tr("cards: %d") % other.cards.size()
		var driver := session.driver_name(i) + (" " + tr("(bot)") if session.is_bot(i) else "")
		_standings.add_child(_player_row(other.color, driver, status, i == state.current))
	_roll_button.disabled = not (can_act and state.phase == GameState.Phase.ROLL)
	_sixes.lit = p.sixes % GameState.SIXES_PER_CARD
	_show_hand(state.current, p.cards, state.selected_card if state.phase == GameState.Phase.ROLL else -1,
		can_act and state.phase == GameState.Phase.ROLL)
	_set_bonus(state.card_bonus)
	if state.phase == GameState.Phase.ROLL:
		_dice_label.text = "–"
		if not human:
			_message.text = tr("%s is thinking…") % current_name
		elif state.selected_card >= 0:
			_message.text = tr("Card +%d ready: roll the dice  (Space)") % p.cards[state.selected_card]
		elif not p.cards.is_empty():
			_message.text = tr("Roll the dice  (Space), or click a card to add it first")
		else:
			_message.text = tr("Roll the dice  (Space)")
	elif state.phase == GameState.Phase.MOVE and not human:
		_dice_label.text = str(state.dice)
		_message.text = tr("%s rolled %d and is picking a square…") % [current_name, state.roll]
	elif state.phase == GameState.Phase.MOVE:
		_dice_label.text = str(state.dice)
		var legal := state.legal_steps()
		var text := tr("Rolled %d: click a lit square, or press 1-%d") % [state.roll, mini(legal.max(), GameState.DICE_SIDES)]
		if state.card_bonus > 0:
			text = tr("%d + card %d = %d: click a lit square. Each square costs only its own colour") \
				% [state.dice, state.card_bonus, state.roll]
		if legal.size() < state.roll:
			text += "  " + tr("(petrol for %d at most)") % legal.max()
		_message.text = text


func set_fuel_capacity(capacity: int) -> void:
	_fuel_bar.max_value = capacity


func set_message(text: String) -> void:
	_message.text = text


## Spins the dice face for a moment before landing on `value`.
func animate_roll(value: int) -> void:
	_roll_button.disabled = true
	_hand_clickable = false
	_set_bonus(0)
	for i in 9:
		_dice_label.text = str(randi_range(1, 6))
		await get_tree().create_timer(0.05 + i * 0.01, false).timeout
	_dice_label.text = str(value)


func _player_row(color: Color, driver: String, status: String, active: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var dot := ColorRect.new()
	dot.color = color
	dot.custom_minimum_size = Vector2(14, 14)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(dot)
	var label := UiKit.label(("▶ " if active else "") + driver, &"Small")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(UiKit.label(status, &"Small"))
	return row


func _build_turn_panel() -> void:
	var panel := UiKit.panel(_root, Control.PRESET_TOP_LEFT, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_END)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_turn_dot = ColorRect.new()
	_turn_dot.custom_minimum_size = Vector2(22, 22)
	_turn_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_turn_dot)
	_turn_label = UiKit.label("", &"Heading")
	row.add_child(_turn_label)
	row.add_child(UiKit.button("Menu (Esc)", func() -> void: menu_requested.emit(), 120))
	panel.add_child(row)
	_game_widgets.append(panel)


func _build_fuel_panel() -> void:
	var panel := UiKit.panel(_root, Control.PRESET_TOP_RIGHT, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(300, 0)
	box.add_theme_constant_override("separation", 8)
	_fuel_label = UiKit.label("")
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
	var panel := UiKit.panel(_root, Control.PRESET_BOTTOM_LEFT, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_dice_label = UiKit.label("–", &"DiceFace")
	_dice_label.custom_minimum_size = Vector2(56, 56)
	_dice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_dice_label)
	_bonus_label = UiKit.label("", &"Heading")
	_bonus_label.add_theme_color_override("font_color", CardView.VALUE_COLORS[10].darkened(0.2))
	_bonus_label.visible = false
	row.add_child(_bonus_label)
	_roll_button = UiKit.button("Roll 1d6", func() -> void: roll_requested.emit(), 150, &"BigButton")
	row.add_child(_roll_button)
	panel.add_child(row)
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
	var hand_row := UiKit.hbox(16)
	hand_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var meter_panel := PanelContainer.new()
	meter_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	meter_panel.tooltip_text = "Every third six wins a card. Play it before rolling to add it to the dice."
	var meter_box := UiKit.vbox(4)
	meter_box.add_child(UiKit.label("Sixes", &"Small", true))
	_sixes = CardFx.SixesMeter.new()
	meter_box.add_child(_sixes)
	meter_panel.add_child(meter_box)
	hand_row.add_child(meter_panel)
	_hand = UiKit.hbox(10)
	_hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand.size_flags_vertical = Control.SIZE_SHRINK_END
	hand_row.add_child(_hand)
	column.add_child(hand_row)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"DarkPanel"
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_message = UiKit.label("", &"Message")
	panel.add_child(_message)
	column.add_child(panel)
	_game_widgets.append(column)


func _build_camera_panel() -> void:
	var panel := UiKit.panel(_root, Control.PRESET_BOTTOM_RIGHT, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for spec in [["◀ Q", &"camera_orbit_left"], ["E ▶", &"camera_orbit_right"], ["+", &"camera_zoom_in"],
			["−", &"camera_zoom_out"], ["ISO", &"camera_reset"]]:
		var action: StringName = spec[1]
		row.add_child(UiKit.button(spec[0], func() -> void: camera_requested.emit(action), 52))
	box.add_child(row)
	var hint := UiKit.label("Drag: orbit · Wheel: zoom · Right-drag / WASD: pan · R: reset", &"Small")
	hint.add_theme_font_size_override("font_size", 13)
	box.add_child(hint)
	panel.add_child(box)
	_game_widgets.append(panel)


func _build_game_over() -> void:
	_over = UiKit.panel(_root, Control.PRESET_CENTER, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	box.custom_minimum_size = Vector2(420, 0)
	_over_label = UiKit.label("", &"Title")
	_over_label.add_theme_font_size_override("font_size", 32)
	_over_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_over_label)
	var buttons := UiKit.hbox(12)
	buttons.add_child(UiKit.button("Race again", func() -> void: restart_requested.emit(), 180, &"BigButton"))
	buttons.add_child(UiKit.button("Back to setup", func() -> void: setup_requested.emit(), 180))
	box.add_child(buttons)
	_over.add_child(box)


# --- Bonus cards -------------------------------------------------------------------------

## Raises the marked card (index in the hand, -1 for none) and lowers the others.
func show_selected_card(index: int) -> void:
	_hand_selected = index
	for i in _hand.get_child_count():
		_place_card(i, true)
	await get_tree().create_timer(0.18, false).timeout


## A six was rolled: lights the next die of the meter (all three on the card-winning six).
func animate_six(count: int) -> void:
	var lit := count % GameState.SIXES_PER_CARD
	_sixes.lit = GameState.SIXES_PER_CARD if lit == 0 else lit
	_sixes.pivot_offset = _sixes.size * 0.5
	var tween := create_tween()
	tween.tween_property(_sixes, "scale", Vector2.ONE * 1.35, 0.12).set_trans(Tween.TRANS_BACK)
	tween.tween_property(_sixes, "scale", Vector2.ONE, 0.2)
	await tween.finished


## The marked card (hand index `index`) flies from the hand to `to` on screen, shrinking to
## `to_scale`, where the board's discard pile takes over.
func animate_play_card(index: int, value: int, to: Vector2, to_scale: float) -> void:
	var from := _hand.global_position
	if index < _hand.get_child_count():
		var slot := _hand.get_child(index) as Control
		from = (slot.get_child(0) as Control).global_position
		slot.modulate.a = 0.0
	var flying := _flying_card(value, true, from)
	flying.glow = true
	_set_bonus(value)
	var tween := create_tween().set_parallel()
	tween.tween_property(flying, "global_position", to - CardView.SIZE * 0.5, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(flying, "rotation", -TAU, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(flying, "scale", Vector2.ONE * 1.25, 0.18).set_trans(Tween.TRANS_SINE)
	tween.chain().tween_property(flying, "scale", Vector2.ONE * to_scale, 0.27).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tween.finished
	flying.queue_free()


## A card lifted off the board's deck at `from` on screen (at `from_scale`) flies to the middle
## of the screen, flips over in a burst of light, then settles into the end of the hand.
func animate_draw_card(value: int, from: Vector2, from_scale: float) -> void:
	var flying := _flying_card(value, false, from - CardView.SIZE * 0.5)
	flying.scale = Vector2.ONE * from_scale
	flying.rotation = 0.4
	var centre := _root.get_global_rect().get_center() - CardView.SIZE * 0.5 + Vector2(0, -40)
	var big := Vector2.ONE * 2.2
	var tween := create_tween().set_parallel()
	tween.tween_property(flying, "global_position", centre, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(flying, "scale", big, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(flying, "rotation", 0.0, 0.5)
	await tween.finished
	var burst := CardFx.Burst.new()
	_fly_layer.add_child(burst)
	_fly_layer.move_child(burst, flying.get_index())
	burst.global_position = centre + CardView.SIZE * 0.5
	var shine := create_tween()
	shine.tween_property(burst, "progress", 1.0, 1.3)
	shine.tween_callback(burst.queue_free)
	# The flip: squeeze to an edge, turn face up, open again.
	tween = create_tween()
	tween.tween_property(flying, "scale:x", 0.0, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		flying.face_up = true
		flying.glow = true)
	tween.tween_property(flying, "scale:x", big.x, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.75)
	await tween.finished
	var slot := _add_hand_card(value)
	slot.modulate.a = 0.0
	await get_tree().process_frame
	var target := (slot.get_child(0) as Control).global_position
	tween = create_tween().set_parallel()
	tween.tween_property(flying, "global_position", target, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(flying, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(flying, "rotation", TAU, 0.4).set_trans(Tween.TRANS_CUBIC)
	await tween.finished
	flying.queue_free()
	slot.modulate.a = 1.0
	_hand_values.append(value)
	await _thump(slot.get_child(0) as Control)


func _set_bonus(bonus: int) -> void:
	_bonus_label.text = "+%d" % bonus
	_bonus_label.visible = bonus > 0


## Shows `values` as the hand of `player`, rebuilt only when the cards change, so a card being
## raised or lowered keeps animating.
func _show_hand(player: int, values: Array[int], selected: int, clickable: bool) -> void:
	_hand_clickable = clickable
	if player != _hand_player or values != _hand_values or _hand.get_child_count() != values.size():
		_hand_player = player
		_hand_values = values.duplicate()
		for child in _hand.get_children():
			_hand.remove_child(child)
			child.queue_free()
		for value in values:
			_add_hand_card(value)
		_hand_selected = selected
		for i in _hand.get_child_count():
			_place_card(i, false)
	elif selected != _hand_selected:
		show_selected_card(selected)
	for child in _hand.get_children():
		(child.get_child(0) as Control).mouse_default_cursor_shape = \
			Control.CURSOR_POINTING_HAND if clickable else Control.CURSOR_ARROW


## Adds a card at the end of the hand; returns its slot (the card is the slot's only child).
func _add_hand_card(value: int) -> Control:
	var slot := Control.new()
	slot.custom_minimum_size = CardView.SIZE
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card := CardView.new(value, true)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.add_child(card)
	_hand.add_child(slot)
	var index := slot.get_index()
	card.gui_input.connect(func(event: InputEvent) -> void:
		if _hand_clickable and event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			card_clicked.emit(slot.get_index()))
	card.mouse_entered.connect(func() -> void: _hover(slot, true))
	card.mouse_exited.connect(func() -> void: _hover(slot, false))
	_hand.add_theme_constant_override("separation", 10 if _hand.get_child_count() <= 4 else -30)
	if index == _hand_selected:
		_place_card(index, false)
	return slot


## Moves card `index` up when it is marked, down otherwise.
func _place_card(index: int, animate: bool) -> void:
	var card := _hand.get_child(index).get_child(0) as CardView
	var on := index == _hand_selected
	card.glow = on
	var y := -HAND_RAISE if on else 0.0
	if animate:
		create_tween().tween_property(card, "position:y", y, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		card.position.y = y


func _hover(slot: Control, inside: bool) -> void:
	if not is_instance_valid(slot) or slot.get_index() == _hand_selected or not _hand_clickable:
		if not inside and is_instance_valid(slot) and slot.get_index() != _hand_selected:
			(slot.get_child(0) as Control).position.y = 0.0
		return
	var card := slot.get_child(0) as Control
	create_tween().tween_property(card, "position:y", -HOVER_RAISE if inside else 0.0, 0.1)


func _flying_card(value: int, face_up: bool, at: Vector2) -> CardView:
	var card := CardView.new(value, face_up)
	_fly_layer.add_child(card)
	card.global_position = at
	return card


## A little squash when something lands.
func _thump(control: Control) -> void:
	control.pivot_offset = control.size * 0.5
	var tween := create_tween()
	tween.tween_property(control, "scale", Vector2(1.12, 0.9), 0.07)
	tween.tween_property(control, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tween.finished
