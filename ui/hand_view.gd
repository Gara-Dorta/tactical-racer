class_name HandView
extends HBoxContainer
## The current driver's sixes meter and bonus cards, and the cards' flights between the hand and
## the board's piles. Cards in flight are drawn on `fly_layer`, above the rest of the HUD.

## A card in the hand was clicked (its index).
signal card_clicked(index: int)

const HAND_RAISE := 24.0
const HOVER_RAISE := 8.0

## One slot per card in the hand; each slot's only child is its CardView.
var cards: HBoxContainer
var fly_layer: Control
## The sixes and ones the driver has rolled.
var meter_panel: PanelContainer
var _sixes: CardFx.DiceMeter
var _ones: CardFx.DiceMeter
## What the hand shows: whose cards, their values, the marked one, and whether it takes clicks.
var _player := -1
var _values: Array[int] = []
var _selected := -1
var _clickable := false


func _init(p_fly_layer: Control) -> void:
	fly_layer = p_fly_layer
	add_theme_constant_override("separation", 16)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	meter_panel = PanelContainer.new()
	meter_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	meter_panel.tooltip_text = "Every third six wins a card. Play it before rolling to add it to the dice. Every third 1 spins the car back."
	var meters := UiKit.hbox(14)
	_sixes = _meter(meters, "Sixes", GameState.DICE_SIDES, GameState.SIXES_PER_CARD)
	_ones = _meter(meters, "Ones", 1, GameState.ONES_PER_SPIN)
	meter_panel.add_child(meters)
	add_child(meter_panel)
	cards = UiKit.hbox(10)
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards.size_flags_vertical = Control.SIZE_SHRINK_END
	add_child(cards)


## Shows `values` as the hand of `player`, rebuilt only when the cards change, so a card being
## raised or lowered keeps animating. `sixes` and `ones` are how many the player has rolled.
func show_hand(player: int, values: Array[int], selected: int, clickable: bool, sixes: int, ones := 0) -> void:
	_sixes.lit = sixes % _sixes.period
	_ones.lit = ones % _ones.period
	_clickable = clickable
	if player != _player or values != _values or cards.get_child_count() != values.size():
		_player = player
		_values = values.duplicate()
		for child in cards.get_children():
			cards.remove_child(child)
			child.queue_free()
		_selected = selected
		for value in values:
			_add_card(value)
	elif selected != _selected:
		show_selected(selected)
	for child in cards.get_children():
		(child.get_child(0) as Control).mouse_default_cursor_shape = \
			Control.CURSOR_POINTING_HAND if clickable else Control.CURSOR_ARROW


## Stops the cards taking clicks until the next show_hand().
func lock() -> void:
	_clickable = false


## Raises the marked card (index in the hand, -1 for none) and lowers the others.
func show_selected(index: int) -> void:
	_selected = index
	for i in cards.get_child_count():
		_place_card(i, true)
	await get_tree().create_timer(0.18, false).timeout


## A six was rolled: lights the next die of the meter (all three on the card-winning six).
func animate_six(count: int) -> void:
	await _bump(_sixes, count)


func animate_one(count: int) -> void:
	await _bump(_ones, count)


## A labelled DiceMeter of `face` added to `parent`.
static func _meter(parent: Control, title: String, face: int, period: int) -> CardFx.DiceMeter:
	var box := UiKit.vbox(4)
	box.add_child(UiKit.label(title, &"Small", true))
	var meter := CardFx.DiceMeter.new(face, period)
	box.add_child(meter)
	parent.add_child(box)
	return meter


## Lights `count` (modulo the meter's period, all lit on the last one) on `meter` with a bounce.
func _bump(meter: CardFx.DiceMeter, count: int) -> void:
	var lit := count % meter.period
	meter.lit = meter.period if lit == 0 else lit
	meter.pivot_offset = meter.size * 0.5
	var tween := create_tween()
	tween.tween_property(meter, "scale", Vector2.ONE * 1.35, 0.12).set_trans(Tween.TRANS_BACK)
	tween.tween_property(meter, "scale", Vector2.ONE, 0.2)
	await tween.finished


## The marked card (hand index `index`) flies from the hand to `to` on screen, shrinking to
## `to_scale`, where the board's discard pile takes over.
func animate_play(index: int, value: int, to: Vector2, to_scale: float) -> void:
	var from := cards.global_position
	if index < cards.get_child_count():
		var slot := cards.get_child(index) as Control
		from = (slot.get_child(0) as Control).global_position
		slot.modulate.a = 0.0
	var flying := _flying_card(value, true, from)
	flying.glow = true
	var tween := create_tween().set_parallel()
	tween.tween_property(flying, "global_position", to - CardView.SIZE * 0.5, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(flying, "rotation", -TAU, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(flying, "scale", Vector2.ONE * 1.25, 0.18).set_trans(Tween.TRANS_SINE)
	tween.chain().tween_property(flying, "scale", Vector2.ONE * to_scale, 0.27).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tween.finished
	flying.queue_free()


## A card lifted off the board's deck at `from` on screen (at `from_scale`) flies to the middle
## of the screen, flips over in a burst of light, then settles into the end of the hand.
func animate_draw(value: int, from: Vector2, from_scale: float) -> void:
	var flying := _flying_card(value, false, from - CardView.SIZE * 0.5)
	flying.scale = Vector2.ONE * from_scale
	flying.rotation = 0.4
	var centre := fly_layer.get_global_rect().get_center() - CardView.SIZE * 0.5 + Vector2(0, -40)
	var big := Vector2.ONE * 2.2
	var tween := create_tween().set_parallel()
	tween.tween_property(flying, "global_position", centre, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(flying, "scale", big, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(flying, "rotation", 0.0, 0.5)
	await tween.finished
	var burst := CardFx.Burst.new()
	fly_layer.add_child(burst)
	fly_layer.move_child(burst, flying.get_index())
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
	var slot := _add_card(value)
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
	_values.append(value)
	var card := slot.get_child(0) as Control
	card.pivot_offset = card.size * 0.5
	await CardFx.thump(card, Vector2(1.12, 0.9))


## Adds a card at the end of the hand; returns its slot.
func _add_card(value: int) -> Control:
	var slot := Control.new()
	slot.custom_minimum_size = CardView.SIZE
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card := CardView.new(value, true)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.add_child(card)
	cards.add_child(slot)
	card.gui_input.connect(func(event: InputEvent) -> void:
		if _clickable and event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			card_clicked.emit(slot.get_index()))
	card.mouse_entered.connect(_hover.bind(slot, true))
	card.mouse_exited.connect(_hover.bind(slot, false))
	cards.add_theme_constant_override("separation", 10 if cards.get_child_count() <= 4 else -30)
	_place_card(slot.get_index(), false)
	return slot


## Moves card `index` up when it is marked, down otherwise.
func _place_card(index: int, animate: bool) -> void:
	var card := cards.get_child(index).get_child(0) as CardView
	var on := index == _selected
	card.glow = on
	var y := -HAND_RAISE if on else 0.0
	if animate:
		create_tween().tween_property(card, "position:y", y, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		card.position.y = y


## Lifts an unmarked card a little while the mouse is over it (only when cards take clicks).
func _hover(slot: Control, inside: bool) -> void:
	if not is_instance_valid(slot) or slot.get_index() == _selected:
		return
	var card := slot.get_child(0) as Control
	if inside and not _clickable:
		return
	create_tween().tween_property(card, "position:y", -HOVER_RAISE if inside else 0.0, 0.1)


func _flying_card(value: int, face_up: bool, at: Vector2) -> CardView:
	var card := CardView.new(value, face_up)
	fly_layer.add_child(card)
	card.global_position = at
	return card
