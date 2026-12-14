class_name CardFx
extends Control
## Small drawn effects for the bonus cards: SixesMeter (progress towards the next card) and
## Burst (sun rays and sparks behind a card being revealed).


## Three little dice showing six: one lights up for each six towards the next card.
class SixesMeter extends Control:
	const DIE := 26.0
	const GAP := 6.0

	## Sixes counted towards the next card, 0..3.
	var lit := 0:
		set(v):
			lit = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(DIE * 3 + GAP * 2, DIE)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in GameState.SIXES_PER_CARD:
			var on := i < lit
			var rect := Rect2(Vector2(i * (DIE + GAP), 0), Vector2(DIE, DIE))
			var box := StyleBoxFlat.new()
			box.bg_color = Palette.DICE_FACE if on else Color(Palette.INK, 0.18)
			box.border_color = Palette.INK if on else Color(Palette.INK, 0.35)
			box.set_border_width_all(2)
			box.set_corner_radius_all(6)
			draw_style_box(box, rect)
			var pip := Palette.DICE_PIP if on else Color(Palette.INK, 0.3)
			for col in 2:
				for row in 3:
					draw_circle(rect.position + Vector2(8 + col * 10, 6.5 + row * 6.5), 2.3, pip)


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
		draw_circle(Vector2.ZERO, r * 0.55, Color(Palette.SUN, 0.35 * fade))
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
