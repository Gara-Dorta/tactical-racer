class_name CardView
extends Control
## One bonus card, drawn in code: a cream face with its value, or a red back with a chequered
## flag. paint() is shared with PileView, which draws whole stacks of them.

const SIZE := Vector2(76, 108)
const FONT := preload("res://assets/fonts/LilitaOne-Regular.ttf")
## Accent colour per card value.
const VALUE_COLORS := {10: Color("e0a21a"), 9: Color("d9483b"), 8: Color("2f78d6"), 7: Color("3f9a4a")}

var value := 0:
	set(v):
		value = v
		queue_redraw()
var face_up := true:
	set(v):
		face_up = v
		queue_redraw()
## Draws a glowing outline (the card marked to play).
var glow := false:
	set(v):
		glow = v
		queue_redraw()


func _init(p_value := 0, p_face_up := true) -> void:
	value = p_value
	face_up = p_face_up
	custom_minimum_size = SIZE
	size = SIZE
	pivot_offset = SIZE * 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if glow:
		var halo := _box(Palette.SUN, 14)
		draw_style_box(halo, Rect2(Vector2(-6, -6), SIZE + Vector2(12, 12)))
	paint(self, Vector2.ZERO, value, face_up)


## Draws a card with its top-left corner at `origin`, in `canvas`'s current transform.
static func paint(canvas: CanvasItem, origin: Vector2, card_value: int, card_face_up: bool, shadow := true) -> void:
	var rect := Rect2(origin, SIZE)
	if shadow:
		canvas.draw_style_box(_box(Color(0, 0, 0, 0.28), 9), Rect2(origin + Vector2(2, 4), SIZE))
	canvas.draw_style_box(_box(Palette.INK, 9), rect)
	var inner := rect.grow(-3)
	if not card_face_up:
		canvas.draw_style_box(_box(Palette.KERB_RED, 7), inner)
		var frame := inner.grow(-5)
		canvas.draw_style_box(_box(Palette.WHITE, 5), frame)
		canvas.draw_style_box(_box(Palette.KERB_RED, 4), frame.grow(-3))
		# A chequered flag in the middle.
		var cell := 7.0
		var cols := 6
		var rows := 8
		var flag_origin := rect.get_center() - Vector2(cols, rows) * cell * 0.5
		canvas.draw_rect(Rect2(flag_origin - Vector2(2, 2), Vector2(cols, rows) * cell + Vector2(4, 4)), Palette.INK)
		for x in cols:
			for y in rows:
				canvas.draw_rect(Rect2(flag_origin + Vector2(x, y) * cell, Vector2(cell, cell)),
					Palette.WHITE if (x + y) % 2 == 0 else Palette.CHARCOAL)
		return
	var accent: Color = VALUE_COLORS.get(card_value, Palette.SUN)
	canvas.draw_style_box(_box(Palette.PAPER, 7), inner)
	var band := inner.grow(-5)
	canvas.draw_style_box(_box(accent, 6), band)
	canvas.draw_style_box(_box(Palette.PAPER.lerp(accent, 0.12), 5), band.grow(-4))
	if card_value <= 0:
		return  # a face-up card under the top of a pile: only its edge shows
	var text := "+%d" % card_value
	var big := 34
	var baseline := rect.get_center().y + (FONT.get_ascent(big) - FONT.get_descent(big)) * 0.5
	canvas.draw_string_outline(FONT, Vector2(rect.position.x, baseline), text, HORIZONTAL_ALIGNMENT_CENTER,
		SIZE.x, big, 8, Palette.INK)
	canvas.draw_string(FONT, Vector2(rect.position.x, baseline), text, HORIZONTAL_ALIGNMENT_CENTER,
		SIZE.x, big, accent.lightened(0.15))
	var small := 15
	canvas.draw_string(FONT, origin + Vector2(10, 24), str(card_value), HORIZONTAL_ALIGNMENT_LEFT, -1, small, Palette.INK)
	canvas.draw_string(FONT, origin + Vector2(0, SIZE.y - 12), str(card_value), HORIZONTAL_ALIGNMENT_RIGHT,
		SIZE.x - 10, small, Palette.INK)


static func _box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	return box
