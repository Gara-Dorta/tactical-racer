class_name CardPilesView
extends Node3D
## The bonus card deck and discard pile, as real stacks of cards on a felt mat on the board:
## one slab per card, so the piles grow and shrink. The deck lies face down and neat, the
## discard pile face up with each card a little askew. Cards travelling to or from the
## driver's hand fly in the HUD; here they lift off, drop on and hop between the piles.

const CARD := Vector2(1.2, 1.7)
const THICK := 0.04
const MAT := Vector3(3.9, 0.08, 2.6)
## Where each pile sits on the mat (local x).
const DECK_X := -0.95
const DISCARD_X := 0.95
## The whole set is built a bit larger than life, so it reads from the overview camera.
const SCALE := 1.2
const FULL_DECK := 29

var deck_count := FULL_DECK
## Values on the discard pile, bottom first.
var discard: Array[int] = []

var _deck_root: Node3D
var _discard_root: Node3D
## Cards in flight (lifted, dropping, hopping), freed by reset().
var _loose: Node3D


func _ready() -> void:
	scale = Vector3.ONE * SCALE
	var mat := MeshKit.box(self, MAT, Vector3(0, MAT.y * 0.5, 0), Palette.CARD_MAT_EDGE, 0.9)
	mat.name = "Mat"
	MeshKit.box(self, Vector3(MAT.x - 0.18, 0.02, MAT.z - 0.18), Vector3(0, MAT.y + 0.01, 0), Palette.CARD_MAT, 0.95)
	_deck_root = _pile_root("Deck", DECK_X)
	_discard_root = _pile_root("Discard", DISCARD_X)
	_loose = Node3D.new()
	_loose.name = "Loose"
	add_child(_loose)
	_rebuild()


## Shows `deck` cards face down and the `discard_values` face up (bottom first).
func show_piles(deck: int, discard_values: Array[int]) -> void:
	if deck == deck_count and discard_values == discard:
		return
	deck_count = deck
	discard = discard_values.duplicate()
	_rebuild()


## Back to a full deck, with nothing in flight.
func reset() -> void:
	for card in _loose.get_children():
		card.queue_free()
	show_piles(FULL_DECK, [] as Array[int])


## The top card of the deck lifts off and tilts up towards the camera. Returns the card (still
## face down); the caller hands it over to the HUD and frees it.
func take_from_deck() -> Node3D:
	var start := _deck_root.global_position + Vector3.UP * _pile_height(deck_count)
	deck_count = maxi(deck_count - 1, 0)
	_rebuild()
	var card := _card(0, false)
	_loose.add_child(card)
	card.global_position = start
	var tween := create_tween().set_parallel()
	tween.tween_property(card, "global_position", start + Vector3.UP * 1.6, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "rotation:x", 1.0, 0.3)
	tween.tween_property(card, "rotation:y", 0.4, 0.3)
	await tween.finished
	return card


## Where a card dropping on the discard pile starts, in the air above it.
func discard_drop_point() -> Vector3:
	return _discard_root.global_position + Vector3.UP * (_pile_height(discard.size() + 1) + 1.4)


## A card arriving from the hand falls onto the discard pile with a bounce.
func drop_on_discard(value: int) -> void:
	var card := _card(value, true)
	_loose.add_child(card)
	var land := _discard_root.global_position + Vector3.UP * _pile_height(discard.size())
	card.global_position = discard_drop_point()
	card.rotation.y = _tilt(discard.size()) + 1.2
	var tween := create_tween().set_parallel()
	tween.tween_property(card, "global_position", land, 0.32).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "rotation:y", _tilt(discard.size()), 0.25).set_trans(Tween.TRANS_SINE)
	await tween.finished
	card.queue_free()
	discard.append(value)
	_rebuild()
	await _thump(_discard_root)


## The discard pile is gathered up and shuffled into the empty deck: cards hop over one after
## another, flipping face down on the way, then the deck shakes.
func animate_reshuffle(count: int) -> void:
	var hops := mini(discard.size(), 10)
	var last: Tween
	for i in hops:
		var from := _discard_root.global_position + Vector3.UP * _pile_height(discard.size())
		var to := _deck_root.global_position + Vector3.UP * _pile_height(deck_count + 1)
		var card := _card(discard.back(), true)
		_loose.add_child(card)
		card.global_position = from
		# Takes the share of the pile this hop stands for, so the last hop empties it.
		var share := ceili(float(discard.size()) / (hops - i))
		discard.resize(discard.size() - share)
		_rebuild()
		last = create_tween().set_parallel()
		last.tween_method(func(t: float) -> void:
			card.global_position = from.lerp(to, t) + Vector3.UP * sin(t * PI) * 1.4, 0.0, 1.0, 0.35)
		last.tween_property(card, "rotation:z", PI, 0.35).set_trans(Tween.TRANS_SINE)
		last.chain().tween_callback(func() -> void:
			card.queue_free()
			deck_count += share
			_rebuild())
		await get_tree().create_timer(0.08, false).timeout
	if last and last.is_running():
		await last.finished
	deck_count = count
	discard.clear()
	_rebuild()
	var shake := create_tween()
	for k in 5:
		shake.tween_property(_deck_root, "rotation:y", 0.12 * (1 if k % 2 == 0 else -1), 0.06)
	shake.tween_property(_deck_root, "rotation:y", 0.0, 0.06)
	await shake.finished


## Where `node` is on screen (canvas units) and how big a CardView must be scaled to match a
## card there, as {"center": Vector2, "scale": float}.
func screen_spot(at: Vector3) -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return {"center": Vector2.ZERO, "scale": 0.3}
	var center := camera.unproject_position(at)
	var up := camera.unproject_position(at + camera.global_basis.y * CARD.y)
	return {"center": center, "scale": clampf(center.distance_to(up) / CardView.SIZE.y, 0.12, 2.0)}


func _pile_root(node_name: String, x: float) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	root.position = Vector3(x, MAT.y + 0.02, 0)
	add_child(root)
	return root


func _pile_height(cards: int) -> float:
	return cards * THICK


## The twist of the discard card at `index`, the same every time.
func _tilt(index: int) -> float:
	return sin(index * 12.9898) * 0.22


func _rebuild() -> void:
	if _deck_root == null:
		return
	for root in [_deck_root, _discard_root]:
		for child in root.get_children():
			root.remove_child(child)
			child.queue_free()
	for i in deck_count:
		var card := _card(0, false, i == deck_count - 1, i)
		card.position.y = i * THICK
		_deck_root.add_child(card)
	for i in discard.size():
		var card := _card(discard[i], true, i == discard.size() - 1, i)
		card.position.y = i * THICK
		card.rotation.y = _tilt(i)
		_discard_root.add_child(card)


## One card, its bottom at the node's origin. Only a card on top (`dressed`) gets its face or
## back drawn; the ones under it are plain slabs, a shade apart so the layers show.
func _card(value: int, face_up: bool, dressed := true, layer := 0) -> Node3D:
	var card := Node3D.new()
	var edge := Palette.PAPER if layer % 2 == 0 else Palette.PAPER.darkened(0.12)
	MeshKit.box(card, Vector3(CARD.x, THICK * 0.9, CARD.y), Vector3(0, THICK * 0.45, 0), edge, 0.7)
	if not dressed:
		return card
	var top := THICK * 0.9
	if face_up:
		var accent: Color = CardView.VALUE_COLORS.get(value, Palette.SUN)
		MeshKit.box(card, Vector3(CARD.x - 0.12, 0.006, CARD.y - 0.12), Vector3(0, top + 0.003, 0), accent, 0.6)
		MeshKit.box(card, Vector3(CARD.x - 0.28, 0.008, CARD.y - 0.28), Vector3(0, top + 0.005, 0),
			Palette.PAPER.lerp(accent, 0.12), 0.6)
		var label := Label3D.new()
		label.text = "+%d" % value
		label.font = UiTheme.TITLE_FONT
		label.font_size = 96
		label.pixel_size = 0.006
		label.outline_size = 22
		label.modulate = accent.lightened(0.15)
		label.outline_modulate = Palette.INK
		# Lying flat, turned so it reads upright from the isometric camera whatever the mat's turn.
		label.rotation = Vector3(-PI * 0.5, CameraRig.ISO_YAW - rotation.y, 0)
		label.position = Vector3(0, top + 0.012, 0)
		card.add_child(label)
	else:
		# Red back, white frame, a chequered flag in the middle.
		var under := Node3D.new()
		under.position.y = top
		card.add_child(under)
		MeshKit.box(under, Vector3(CARD.x - 0.06, 0.006, CARD.y - 0.06), Vector3(0, 0.003, 0), Palette.KERB_RED, 0.6)
		MeshKit.box(under, Vector3(CARD.x - 0.22, 0.008, CARD.y - 0.22), Vector3(0, 0.004, 0), Palette.WHITE, 0.6)
		MeshKit.box(under, Vector3(CARD.x - 0.32, 0.01, CARD.y - 0.32), Vector3(0, 0.005, 0), Palette.KERB_RED, 0.6)
		var cell := 0.13
		for x in 4:
			for z in 6:
				MeshKit.box(under, Vector3(cell, 0.012, cell), Vector3((x - 1.5) * cell, 0.006, (z - 2.5) * cell),
					Palette.WHITE if (x + z) % 2 == 0 else Palette.CHARCOAL, 0.6)
	return card


func _thump(node: Node3D) -> void:
	var tween := create_tween()
	tween.tween_property(node, "scale", Vector3(1.08, 0.85, 1.08), 0.07)
	tween.tween_property(node, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tween.finished
