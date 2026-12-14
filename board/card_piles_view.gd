class_name CardPilesView
extends Node3D
## The bonus card deck and discard pile, as real stacks of cards on a felt mat on the board:
## one slab per card, so the piles grow and shrink. The deck lies face down and neat, the
## discard pile face up with each card a little askew. Cards travelling to or from the
## driver's hand fly in the HUD; here they lift off, drop on and hop between the piles.
## Beside them lie the smaller spin cards: the spin deck face down and its discard pile face up,
## a card hopping from one to the other on each spin.

const CARD := Vector2(1.2, 1.7)
const THICK := 0.04
const MAT := Vector3(5.7, 0.08, 2.6)
## Where each pile sits on the mat (local x).
const DECK_X := -1.85
const DISCARD_X := 0.05
## The spin cards: their size, and where their deck and discard pile sit (local x, z).
const SPIN_CARD := Vector2(0.75, 1.05)
const SPIN_X := 1.95
const SPIN_DECK_Z := -0.62
const SPIN_DISCARD_Z := 0.62
## The whole set is built a bit larger than life, so it reads from the overview camera.
const SCALE := 1.2

## The spin cards' slab mesh.
static var _spin_mesh := _make_spin_mesh()
## One mesh for every card's slab.
static var _slab_mesh := _make_slab_mesh()

var deck_count := GameState.deck_size()
## Values on the discard pile, bottom first.
var discard: Array[int] = []

var _deck_root: Node3D
var _discard_root: Node3D
## Spin cards in the spin deck, and the values on its discard pile (bottom first).
var spin_count := GameState.spin_deck_size()
var spin_discard: Array[int] = []
var _spin_root: Node3D
var _spin_discard_root: Node3D
## Cards in flight (lifted, dropping, hopping), freed by reset().
var _loose: Node3D
## The deck's top card back and the discard pile's top face, moved onto whichever card is on top.
var _back: Node3D
var _face: Node3D


func _ready() -> void:
	scale = Vector3.ONE * SCALE
	var mat := MeshKit.box(self, MAT, Vector3(0, MAT.y * 0.5, 0), Palette.CARD_MAT_EDGE, 0.9)
	mat.name = "Mat"
	MeshKit.box(self, Vector3(MAT.x - 0.18, 0.02, MAT.z - 0.18), Vector3(0, MAT.y + 0.01, 0), Palette.CARD_MAT, 0.95)
	_deck_root = _pile_root("Deck", DECK_X)
	_discard_root = _pile_root("Discard", DISCARD_X)
	_spin_root = _pile_root("SpinDeck", SPIN_X, SPIN_DECK_Z)
	_spin_discard_root = _pile_root("SpinDiscard", SPIN_X, SPIN_DISCARD_Z)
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


## Shows `count` spin cards face down and the `values` on the spin discard pile (bottom first).
func show_spin_piles(count: int, values: Array[int]) -> void:
	if count == spin_count and values == spin_discard:
		return
	spin_count = count
	spin_discard = values.duplicate()
	_rebuild_spin()


## A spin card hops from the spin deck onto its discard pile, turning face up to show `value`.
func draw_spin(value: int) -> void:
	var from := _spin_root.global_position + Vector3.UP * _pile_height(spin_count)
	spin_count = maxi(spin_count - 1, 0)
	_rebuild_spin()
	var card := _spin_card(value, true)
	_loose.add_child(card)
	card.global_position = from
	card.rotation.z = PI
	var to := _spin_discard_root.global_position + Vector3.UP * _pile_height(spin_discard.size())
	var tween := create_tween().set_parallel()
	tween.tween_method(func(t: float) -> void:
		card.global_position = from.lerp(to, t) + Vector3.UP * sin(t * PI) * 1.2, 0.0, 1.0, 0.45)
	tween.tween_property(card, "rotation:z", 0.0, 0.45).set_trans(Tween.TRANS_SINE)
	await tween.finished
	card.queue_free()
	spin_discard.append(value)
	_rebuild_spin()
	await CardFx.thump(_spin_discard_root, Vector3(1.1, 0.85, 1.1))


## Back to full decks, with nothing in flight.
func reset() -> void:
	for card in _loose.get_children():
		card.queue_free()
	show_piles(GameState.deck_size(), [] as Array[int])
	show_spin_piles(GameState.spin_deck_size(), [] as Array[int])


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
	await CardFx.thump(_discard_root, Vector3(1.08, 0.85, 1.08))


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


func _pile_root(node_name: String, x: float, z := 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	root.position = Vector3(x, MAT.y + 0.02, z)
	add_child(root)
	return root


func _pile_height(cards: int) -> float:
	return cards * THICK


## The twist of the discard card at `index`, the same every time.
func _tilt(index: int) -> float:
	return sin(index * 12.9898) * 0.22


## Brings both piles to `deck_count` and `discard`: adds or removes only the cards that changed,
## then moves each pile's face or back onto its top card.
func _rebuild() -> void:
	if _deck_root == null:
		return
	for dressing in [_back, _face]:
		if dressing and dressing.get_parent():
			dressing.get_parent().remove_child(dressing)
	_sync_pile(_deck_root, deck_count, false)
	_sync_pile(_discard_root, discard.size(), true)
	if _back == null:
		_back = _dressing(0, false)
	if not discard.is_empty() and (_face == null or _face.get_meta("value") != discard.back()):
		if _face:
			_face.free()
		_face = _dressing(discard.back(), true)
		_face.set_meta("value", discard.back())
	if deck_count > 0:
		_deck_root.get_child(-1).add_child(_back)
	if not discard.is_empty():
		_discard_root.get_child(-1).add_child(_face)
	_rebuild_spin()


## Rebuilds the spin piles: plain small cards, the top of each dressed (back or face).
func _rebuild_spin() -> void:
	if _spin_root == null:
		return
	for root: Node3D in [_spin_root, _spin_discard_root]:
		for child in root.get_children():
			root.remove_child(child)
			child.queue_free()
	for i in spin_count:
		var card := _spin_card(0, false) if i == spin_count - 1 else _spin_slab(i)
		card.position.y = i * THICK
		_spin_root.add_child(card)
	for i in spin_discard.size():
		var top := i == spin_discard.size() - 1
		var card := _spin_card(spin_discard[i], true) if top else _spin_slab(i)
		card.position.y = i * THICK
		card.rotation.y = _tilt(i) * 0.6
		_spin_discard_root.add_child(card)


## The face or back not on a pile right now is not in the tree, so is freed by hand.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for dressing in [_back, _face]:
			if is_instance_valid(dressing) and dressing.get_parent() == null:
				dressing.free()


## Adds or removes plain cards at the top of `root` until it holds `count`.
func _sync_pile(root: Node3D, count: int, askew: bool) -> void:
	while root.get_child_count() > count:
		var card := root.get_child(-1)
		root.remove_child(card)
		card.queue_free()
	while root.get_child_count() < count:
		var i := root.get_child_count()
		var card := _slab(i)
		card.position.y = i * THICK
		if askew:
			card.rotation.y = _tilt(i)
		root.add_child(card)


## A loose card with its face or back, its bottom at the node's origin.
func _card(value: int, face_up: bool) -> Node3D:
	var card := _slab(0)
	card.add_child(_dressing(value, face_up))
	return card


## A plain card, its bottom at the node's origin; cards in a pile are a shade apart (`layer`)
## so the layers show.
func _slab(layer: int) -> Node3D:
	var card := Node3D.new()
	var slab := MeshInstance3D.new()
	slab.mesh = _slab_mesh
	slab.position.y = THICK * 0.45
	slab.material_override = MeshKit.mat(Palette.PAPER if layer % 2 == 0 else Palette.PAPER.darkened(0.12), 0.7)
	card.add_child(slab)
	return card


## A plain spin card (smaller than a bonus card).
func _spin_slab(layer: int) -> Node3D:
	var card := Node3D.new()
	var slab := MeshInstance3D.new()
	slab.mesh = _spin_mesh
	slab.position.y = THICK * 0.45
	slab.material_override = MeshKit.mat(Palette.PAPER if layer % 2 == 0 else Palette.PAPER.darkened(0.12), 0.7)
	card.add_child(slab)
	return card


## A spin card with its back (blue, a white swirl) or its face (how many squares back).
func _spin_card(value: int, face_up: bool) -> Node3D:
	var card := _spin_slab(0)
	var under := Node3D.new()
	under.position.y = THICK * 0.9
	card.add_child(under)
	var size := Vector3(SPIN_CARD.x, 0.006, SPIN_CARD.y)
	if face_up:
		MeshKit.box(under, size - Vector3(0.08, 0, 0.08), Vector3(0, 0.003, 0), Palette.SQUARE_BLUE, 0.6)
		MeshKit.box(under, size - Vector3(0.2, -0.002, 0.2), Vector3(0, 0.005, 0), Palette.PAPER, 0.6)
		var label := Label3D.new()
		label.text = "-%d" % value if value > 0 else "0"
		label.font = UiTheme.TITLE_FONT
		label.font_size = 96
		label.pixel_size = 0.004
		label.outline_size = 18
		label.modulate = Palette.SQUARE_BLUE.lightened(0.2)
		label.outline_modulate = Palette.INK
		label.rotation = Vector3(-PI * 0.5, CameraRig.ISO_YAW - rotation.y, 0)
		label.position = Vector3(0, 0.012, 0)
		under.add_child(label)
	else:
		MeshKit.box(under, size - Vector3(0.04, 0, 0.04), Vector3(0, 0.003, 0), Palette.SQUARE_BLUE, 0.6)
		MeshKit.torus(under, 0.14, 0.22, Vector3(0, 0.008, 0), Palette.WHITE)
		MeshKit.sphere(under, 0.05, Vector3(0, 0.01, 0), Palette.WHITE)
	return card


static func _make_slab_mesh() -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(CARD.x, THICK * 0.9, CARD.y)
	return mesh


static func _make_spin_mesh() -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(SPIN_CARD.x, THICK * 0.9, SPIN_CARD.y)
	return mesh


## What is drawn on top of a card: its face (value and accent) or its back, lying on the slab.
func _dressing(value: int, face_up: bool) -> Node3D:
	var under := Node3D.new()
	under.position.y = THICK * 0.9
	if face_up:
		var accent := CardView.accent_of(value)
		MeshKit.box(under, Vector3(CARD.x - 0.12, 0.006, CARD.y - 0.12), Vector3(0, 0.003, 0), accent, 0.6)
		MeshKit.box(under, Vector3(CARD.x - 0.28, 0.008, CARD.y - 0.28), Vector3(0, 0.005, 0),
			Palette.PAPER.lerp(accent, CardView.FACE_TINT), 0.6)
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
		label.position = Vector3(0, 0.012, 0)
		under.add_child(label)
	else:
		# Red back, white frame, a chequered flag in the middle.
		MeshKit.box(under, Vector3(CARD.x - 0.06, 0.006, CARD.y - 0.06), Vector3(0, 0.003, 0), Palette.KERB_RED, 0.6)
		MeshKit.box(under, Vector3(CARD.x - 0.22, 0.008, CARD.y - 0.22), Vector3(0, 0.004, 0), Palette.WHITE, 0.6)
		MeshKit.box(under, Vector3(CARD.x - 0.32, 0.01, CARD.y - 0.32), Vector3(0, 0.005, 0), Palette.KERB_RED, 0.6)
		var cell := 0.13
		for x in 4:
			for z in 6:
				MeshKit.box(under, Vector3(cell, 0.012, cell), Vector3((x - 1.5) * cell, 0.006, (z - 2.5) * cell),
					Palette.WHITE if (x + z) % 2 == 0 else Palette.CHARCOAL, 0.6)
	return under
