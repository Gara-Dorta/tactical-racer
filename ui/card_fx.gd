class_name CardFx
extends RefCounted
## Small effects for the bonus cards: DiceMeter (progress towards the next card or spin), Burst (sun
## rays and sparks behind a card being revealed), thump() and shake().


## A little squash when a card lands: `node` (a Control or a Node3D) is scaled to `squash` and
## springs back.
static func thump(node: Node, squash: Variant) -> void:
	var tween := node.create_tween()
	tween.tween_property(node, "scale", squash, 0.07)
	tween.tween_property(node, "scale", Vector2.ONE if squash is Vector2 else Vector3.ONE, 0.16) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tween.finished


## A shake: `node`'s `property` swings `amount` either side of `rest`, `swings` times, `step`
## seconds a swing, and settles back on `rest`.
static func shake(node: Node, property: NodePath, rest: float, amount: float, swings: int, step: float) -> Tween:
	var tween := node.create_tween()
	for k in swings:
		tween.tween_property(node, property, rest + (amount if k % 2 == 0 else -amount), step)
	tween.tween_property(node, property, rest, step)
	return tween


## A row of `period` little dice showing `face`: one lights up for each six towards the next
## card, or each 1 towards the next spin.
class DiceMeter extends Control:
	const DIE := 26.0
	const GAP := 6.0

	## Dice counted towards the next card (or spin), 0..period.
	var lit := 0:
		set(v):
			if v != lit:
				lit = v
				queue_redraw()
	## The face the dice show: 6 (sixes towards a card) or 1 (ones towards a spin).
	var face: int
	## How many rolls of `face` it takes.
	var period: int

	## The pips, drawn on a child with _PIP_SHADER so their edges are smooth but stay sharp.
	var _pips := Control.new()

	func _init(p_face: int, p_period: int) -> void:
		face = p_face
		period = p_period
		custom_minimum_size = Vector2(DIE * period + GAP * (period - 1), DIE)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pips.set_anchors_preset(Control.PRESET_FULL_RECT)
		_pips.material = _pip_material
		_pips.draw.connect(_draw_pips)
		add_child(_pips)

	## The die's box when lit and when not.
	static var _on := _die_box(Palette.DICE_FACE, Palette.INK)
	static var _off := _die_box(Color(Palette.INK, 0.18), Color(Palette.INK, 0.35))

	static func _die_box(fill: Color, border: Color) -> StyleBoxFlat:
		var box := StyleBoxFlat.new()
		box.bg_color = fill
		box.border_color = border
		box.set_border_width_all(2)
		box.set_corner_radius_all(6)
		return box

	## A disc shader: UV runs from -k to k across the quad and the disc's edge is at 1. The edge
	## fades across exactly one screen pixel (fwidth), at any scale, so it is smooth but not soft.
	const _PIP_SHADER := "shader_type canvas_item;
void fragment() {
	float d = length(UV);
	COLOR.a *= clamp((1.0 - d) / fwidth(d) + 0.5, 0.0, 1.0);
}"
	static var _pip_material := _make_pip_material()

	static func _make_pip_material() -> ShaderMaterial:
		var shader := Shader.new()
		shader.code = _PIP_SHADER
		var mat := ShaderMaterial.new()
		mat.shader = shader
		return mat

	func _draw() -> void:
		for i in period:
			var rect := Rect2(Vector2(i * (DIE + GAP), 0), Vector2(DIE, DIE))
			draw_style_box(_on if i < lit else _off, rect)
		_pips.queue_redraw()

	func _draw_pips() -> void:
		for i in period:
			var origin := Vector2(i * (DIE + GAP), 0)
			var pip := Palette.DICE_PIP if i < lit else Color(Palette.INK, 0.3)
			if face == 1:
				_pip(origin + Vector2(DIE, DIE) * 0.5, 3.6, pip)
				continue
			for col in 2:
				for row in 3:
					_pip(origin + Vector2(8 + col * 10, 6.5 + row * 6.5), 2.3, pip)

	## A disc of `radius` at `center`, on a quad with room for the faded edge.
	func _pip(center: Vector2, radius: float, color: Color) -> void:
		var h := radius + 1.5
		var k := h / radius
		_pips.draw_colored_polygon(
			PackedVector2Array([center + Vector2(-h, -h), center + Vector2(h, -h),
				center + Vector2(h, h), center + Vector2(-h, h)]),
			color,
			PackedVector2Array([Vector2(-k, -k), Vector2(k, -k), Vector2(k, k), Vector2(-k, k)]))


## Rays turning behind a card, with sparks flying out; animate `progress` from 0 to 1.
class Burst extends Control:
	const RAYS := 14
	const SPARKS := 12

	var progress := 0.0:
		set(v):
			progress = v
			queue_redraw()
	var radius := 190.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var fade := sin(progress * PI)
		var grow := ease(minf(progress * 2.0, 1.0), 0.4)
		var r := radius * grow
		draw_circle(Vector2.ZERO, r * 0.55, Color(Palette.SUN, 0.35 * fade), true, -1.0, true)
		var turn := progress * 1.2
		for i in RAYS:
			var a := turn + TAU * i / RAYS
			var w := 0.09
			draw_colored_polygon(PackedVector2Array([Vector2.ZERO,
				Vector2.from_angle(a - w) * r, Vector2.from_angle(a + w) * r]), Color(Palette.SUN, 0.45 * fade))
		for i in SPARKS:
			var a := TAU * (i + 0.5) / SPARKS - turn * 0.5
			var d := radius * (0.3 + progress * 0.9)
			var size := 7.0 * (1.0 - progress) + 1.0
			_star(Vector2.from_angle(a) * d, size, Color(Palette.WHITE if i % 2 == 0 else Palette.SUN, fade))

	func _star(at: Vector2, s: float, color: Color) -> void:
		var points := PackedVector2Array()
		for k in 8:
			points.append(at + Vector2.from_angle(TAU * k / 8.0) * (s if k % 2 == 0 else s * 0.4))
		draw_colored_polygon(points, color)
