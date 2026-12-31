class_name MoveStrip
extends TextureRect
## A worked example of one move, for the tutorial: a picture of a stretch of road built from
## the game's own board, cars and move markers, so it looks as it does in a race. As there, the
## label over each square is what stopping on it costs. The costs come from FuelRules.
## The scene is built the first time the example is seen, and drawn once: a page of live ones is slow.
## A picture that can_play() has a Watch button that runs the race's own animation of it, and one
## with `pickable` set lets the player point at and click its squares.

## The mouse came onto square `steps` of the move (only if `pickable`).
signal square_hovered(steps: int)
## Square `steps` was clicked (only if `pickable`).
signal square_picked(steps: int)
## The Watch button's animation is over, and the still picture is back.
signal played

## Pixels per canvas unit, so the picture stays sharp in a large window.
const SHARPNESS := 2
## Spaces of road before the car's: the first has the start line, kept out of the picture.
const LEAD := 4
## Spaces of road after the move: the last four have the starting grid, out of the picture too.
const TAIL := 10
const PITCH := deg_to_rad(-52.0)
const FOV := 20.0
## A pit lane as in the circuits' maps, from the first square of the move: entry, boxes, exit.
const PIT_SPACES := "EPPPPX"
## Your pit box, counting from 0, and the square of the move it is beside.
const PIT_BOX := 1
const PIT_STEP := 3
## The bends that close the road into a lap when the finish line is in the picture: far out of it.
const BEND := {"curve": 180, "radius": 8, "spaces": "YYYYYYYY", "lanes": "22222222"}
const THEME := "volcanic"
## Liveries of the car that moves and of the car in its way (RaceConfig.LIVERIES).
const YOU := 2
const RIVAL := 4
## Height of the cost labels' letters, in world units.
const LABEL_SIZE := 0.8
## How far beyond the middle of the road they stand, clear of the squares and the cars.
const LABEL_BACK := 1.85
## What a picture shows from top to bottom, in world units as seen by the camera, and how far above
## the middle of the road its centre is: the road and the labels, or whatever is behind it.
const VIEWS := {
	Pose.WAITING: {"height": 3.05, "rise": 0.4},
	Pose.SPUN: {"height": 3.05, "rise": 0.4},
	Pose.OFF_TRACK: {"height": 3.9, "rise": -0.65},
	Pose.LEVEL: {"height": 3.05, "rise": 0.4},
	Pose.IN_PIT: {"height": 4.75, "rise": 1.27},
}
## Height of the bar under a picture that says where its squares come from (see parts).
const BAR_HEIGHT := 28.0
## Where an animated spin starts: this many squares ahead of where the car ends up.
const SPIN := 2
## How see-through the copy of your car at the end of the move is (see ghost).
const GHOST := 0.55
## Size of the words that pop up over the cars, next to a race's: there the picture is far larger.
const WORD_SIZE := 0.4
## Side of the chips that number the squares (see numbered).
const CHIP := 34.0
## How strongly the square under the mouse lights up, and the most all of them do while the player
## has yet to click one (see hinting).
const HOVER_GLOW := 0.45
const HINT_GLOW := 0.3
const COLOR_CODES := {"Y": Track.SquareColor.YELLOW, "R": Track.SquareColor.RED, "B": Track.SquareColor.BLUE}

## The squares entered, in order (Track.SquareColor).
var colors: Array[int] = []
## The square another car stands on, counting from 1; 0 for none.
var rival := 0
## How many of the squares are the die's; the rest are a bonus card's.
var dice := 0
## The colours of the road after the move, as letters (yellow when they run out).
var after := "":
	set(v):
		after = v
		_fit()
## The fewest spaces the picture shows, so short examples are at the same scale.
var min_spaces := 7:
	set(v):
		min_spaces = v
		_fit()
## Number the squares 1, 2, 3..., on chips of their colours, instead of showing what they cost.
var numbered := false
## What the squares come from, in order: {"text": "Power +%d", "count": squares, "color"}.
var parts: Array[Dictionary] = []:
	set(v):
		parts = v
		_fit()

## Your car: on the square before the move, off the track beside the first square, on the first
## square after spinning back to it, in its pit box, or level with the other car on the first
## square. Only waiting and spun cars have a move to show.
enum Pose { WAITING, OFF_TRACK, SPUN, IN_PIT, LEVEL }
var pose := Pose.WAITING:
	set(v):
		pose = v
		_fit()
		if watch_button:
			_place_watch_button()
## Written over the squares, in order, instead of what they cost.
var labels: Array[String] = []
## How many squares of the move come before the finish line; -1 for no line in the picture.
var line_after := -1
## Show a faded copy of your car where the move ends.
var ghost := false
## The player can point at the squares and click them.
var pickable := false:
	set(v):
		pickable = v
		mouse_filter = Control.MOUSE_FILTER_STOP if v else Control.MOUSE_FILTER_IGNORE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if v else Control.CURSOR_ARROW
## The squares pulse under a note asking the player to click one, until they do (only if `pickable`).
var hinting := false:
	set(v):
		hinting = v
		set_process(v)
		queue_redraw()
## Offer to watch the move (see play).
var watchable := false:
	set(v):
		watchable = v
		watch_button.visible = v
var watch_button: Button
var playing := false

var _codes := ""
var _viewport: SubViewport
var _board: BoardView
var _you: CarView
var _rival: CarView
var _ghost: CarView
## The square the mouse is over; 0 for none yet.
var _hovered := 0
## How many squares of the way are marked (see show_way); -1 for all.
var _way := -1
## Where each square of the move begins and ends along the picture, in canvas units.
var _spans: Array[Vector2] = []
## Their corners in the picture, in canvas units.
var _quads: Array[PackedVector2Array] = []
var _pulse := 0.0


## `codes`: a letter per square, as in the maps (Y, R, B). `width`: the picture's, in canvas
## units; its height follows from it.
func _init(codes: String, width: float, p_rival := 0, p_dice := 0) -> void:
	_codes = codes
	for code in codes:
		colors.append(COLOR_CODES[code])
	rival = p_rival
	dice = p_dice if p_dice > 0 else colors.size()
	custom_minimum_size.x = width
	_fit()
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	mouse_exited.connect(func() -> void:
		_hovered = 0
		queue_redraw())
	watch_button = UiKit.button("▶ Watch", play)
	watch_button.visible = false
	watch_button.custom_minimum_size.y = 0
	watch_button.ready.connect(_slim_watch_button)
	watch_button.add_theme_font_size_override("font_size", 15)
	add_child(watch_button)
	_place_watch_button()


## Less room round its caption than other buttons have, to fit beside the road.
func _slim_watch_button() -> void:
	for state: StringName in [&"normal", &"hover", &"pressed"]:
		var box := watch_button.get_theme_stylebox(state).duplicate() as StyleBox
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		watch_button.add_theme_stylebox_override(state, box)
	_place_watch_button()


## Clear of the road: beyond it, where the labels leave the end free, or for a car off the track, before it.
func _place_watch_button() -> void:
	var below := pose == Pose.OFF_TRACK
	watch_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	watch_button.grow_vertical = Control.GROW_DIRECTION_BEGIN if below else Control.GROW_DIRECTION_END
	watch_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT if below else Control.PRESET_TOP_RIGHT,
		Control.PRESET_MODE_MINSIZE, 4)


## World units from one side of the picture to the other.
func _view_width() -> float:
	return (maxi(colors.size() + after.length() + 1, min_spaces) + 0.3) * BoardView.TILE


func _shows_move() -> bool:
	return pose == Pose.WAITING or pose == Pose.SPUN


func _bar_height() -> float:
	return 0.0 if parts.is_empty() else BAR_HEIGHT


## Makes the picture as high as what it shows.
func _fit() -> void:
	custom_minimum_size.y = roundf(VIEWS[pose]["height"] * custom_minimum_size.x / _view_width() + _bar_height())


## What each square of the first `steps` costs, before any doubling.
func costs(steps: int) -> Array[int]:
	return FuelRules.step_costs(colors.slice(0, steps), dice)


## A move of `steps` drives past the other car on a red or blue square, so it costs double.
func doubled(steps: int) -> bool:
	return rival > 0 and rival < steps and Track.cost_of(colors[rival - 1]) > 0


func total(steps: int) -> int:
	return FuelRules.total(costs(steps)) * (2 if doubled(steps) else 1)


## The whole move's sum: "0 + 1 + 1 = 2 cl", or "(0 + 1 + 1) × 2 = 4 cl".
func sum_text() -> String:
	var steps := colors.size()
	var parts := " + ".join(costs(steps).map(func(c: int) -> String: return str(c)))
	return ("(%s) × 2 = %d cl" if doubled(steps) else "%s = %d cl") % [parts, total(steps)]


func _notification(what: int) -> void:
	# Deferred: while a menu is being put together its pages are all visible for a moment.
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_READY:
		_build_if_seen.call_deferred()
		if what == NOTIFICATION_VISIBILITY_CHANGED and playing and not is_visible_in_tree():
			_stop()


func _build_if_seen() -> void:
	if _viewport or not is_visible_in_tree():
		return
	_build()
	var built := _viewport
	# The road's worn paint is made in the background: draw again once it is all there.
	var paints: Array[NoiseTexture2D] = []
	for mesh: MeshInstance3D in _viewport.find_children("*", "MeshInstance3D", true, false):
		var material := mesh.material_override as StandardMaterial3D
		if material and material.albedo_texture is NoiseTexture2D:
			paints.append(material.albedo_texture)
	while paints.any(func(t: NoiseTexture2D) -> bool: return t.get_image() == null):
		await get_tree().process_frame
		if not is_inside_tree() or not is_instance_valid(built) or built != _viewport:
			return
	_redraw()


## Draws the still picture again (a playing one is drawn all the time).
func _redraw() -> void:
	if _viewport and not playing:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Marks the way to square `steps`, as pointing at it does in a race.
func show_way(steps: int) -> void:
	_way = steps
	if _board == null:
		return
	_board.set_preview(steps)
	for label: Label3D in _labels():
		label.modulate = Palette.WHITE
	_redraw()


## The square of the move at `x` across the picture; 0 for none.
func square_at(x: float) -> int:
	for i in _spans.size():
		if x >= _spans[i].x and x < _spans[i].y:
			return i + 1
	return 0


func _gui_input(event: InputEvent) -> void:
	if not pickable or not event is InputEventMouse:
		return
	var square := square_at((event as InputEventMouse).position.x)
	if square != _hovered:
		_hovered = square
		queue_redraw()
		if square > 0:
			square_hovered.emit(square)
	if square == 0:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		square_picked.emit(square)


func _process(delta: float) -> void:
	_pulse += delta
	queue_redraw()


## Runs the animation of what the picture shows, with the race's own car, then puts the still
## picture back. Hiding the picture ends it at once.
func play() -> void:
	if playing or _viewport == null:
		return
	playing = true
	watch_button.visible = false
	queue_redraw()
	var viewport := _viewport
	viewport.process_mode = Node.PROCESS_MODE_INHERIT
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_board.get_node("MoveMarkers").visible = false
	if _ghost:
		_ghost.visible = false
	match pose:
		Pose.OFF_TRACK:
			await _play_off_track()
		Pose.SPUN:
			await _play_spin()
		_:
			await _play_move()
	# The words over the cars float off before the still picture comes back.
	await get_tree().create_timer(1.3).timeout
	if not is_instance_valid(viewport) or viewport != _viewport:
		return  # Hidden meanwhile.
	viewport.process_mode = Node.PROCESS_MODE_DISABLED
	playing = false
	_board.get_node("MoveMarkers").visible = true
	if _ghost:
		_ghost.visible = true
	_place_you()
	queue_redraw()
	_redraw()
	watch_button.visible = watchable
	played.emit()


## Drops the scene in mid-animation, and with it whatever is waiting for it. It is built again when
## the picture is next seen.
func _stop() -> void:
	playing = false
	watch_button.visible = watchable
	texture = null
	_viewport.queue_free()
	_viewport = null
	_board = null
	_you = null
	_rival = null
	_ghost = null
	_spans.clear()
	_quads.clear()


## Drives the move, passing the other car if it is on the way.
func _play_move() -> void:
	var points: Array[Vector3] = []
	var smoke := costs(colors.size())
	var passed := []
	for step in range(1, colors.size() + 1):
		points.append(_board.lane_position(_space(step), 0, 2))
		passed.append([_rival] if step == rival and step < colors.size() else [])
	_you.next_trick = CarView.Trick.BARREL_ROLL
	await _you.drive_along(points, _board.travel_direction(_space(colors.size())), smoke, passed)
	if _you.is_tricking():
		await _you.trick_finished


func _play_spin() -> void:
	var road: Array[Vector3] = []
	for step in SPIN + 3:
		road.append(_board.lane_position(_space(1 + step), 0, 2))
	_you.place(road[SPIN], _board.travel_direction(_space(1 + SPIN)))
	await _you.spin_back(road, SPIN, _board.travel_direction(_space(1)), _board.travel_direction(_space(SPIN + 3)))


func _play_off_track() -> void:
	var facing := _board.travel_direction(_space(1))
	_you.place(_board.lane_position(_space(1), 0, 2), facing)
	Audio.play(&"off_track")
	await _you.skid_off(_board.verge_position(_space(2), 1.35), facing)
	_you.say(tr("Crash!"), Palette.SQUARE_RED)
	Audio.play(&"car_crash")


func _build() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(custom_minimum_size * SHARPNESS)
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_viewport.process_mode = Node.PROCESS_MODE_DISABLED  # A still picture: no wobbling helmets.
	add_child(_viewport)
	texture = _viewport.get_texture()
	var map := {"theme": THEME, "card_piles": {"x": 0, "z": 60}, "pieces": _pieces()}  # The piles out of sight.
	if pose == Pose.IN_PIT:
		map["pit"] = {"from": _space(1), "spaces": PIT_SPACES, "side": "left"}
	var track := Track.from_dict(map)
	var world: Node3D = preload("res://world/world.tscn").instantiate()
	# Its own copy: instances share theirs, and the race's must keep its colours.
	var sky: WorldEnvironment = world.get_node("WorldEnvironment")
	sky.environment = sky.environment.duplicate(true)
	_viewport.add_child(world)
	world.apply_theme(BoardTheme.named(THEME))
	var board := BoardView.new()
	_board = board
	_viewport.add_child(board)
	board.build(track)
	board.child_entered_tree.connect(func(child: Node) -> void:
		if child is Label3D:
			child.pixel_size *= WORD_SIZE)
	_you = _park(board, YOU, _space(0), 0)
	_place_you()
	if ghost:
		_ghost = _park(board, YOU, _space(colors.size()), 0)
		for mesh: GeometryInstance3D in _ghost.find_children("*", "GeometryInstance3D", true, false):
			mesh.transparency = GHOST
	if rival > 0:
		_rival = _park(board, RIVAL, _space(rival), 1 if _shows_move() or pose == Pose.LEVEL else 0)
	if _shows_move():
		var options := []
		for steps in range(1, colors.size() + 1):
			options.append({"square": posmod(_space(steps), track.size()), "steps": steps, "cost": total(steps)})
		board.show_options(options, RaceConfig.LIVERIES[YOU]["color"])
		board.set_preview(_way if _way >= 0 else colors.size())
	# In a race the labels float over the squares, the same size on screen however far the camera
	# is; here they stand in a row behind the road, one to a square.
	var count := 0
	for label: Label3D in _labels():
		count += 1
		if numbered:
			label.text = ""  # On chips instead: see _draw_chips.
		elif not labels.is_empty():
			label.text = labels[count - 1]
		label.modulate = Palette.WHITE
		label.fixed_size = false
		label.pixel_size = LABEL_SIZE / label.font_size
		label.position.y = BoardView.TILE_TOP
		label.position.z = board.square_position(_space(0)).z - LABEL_BACK
	_aim(board)


func _labels() -> Array[Node]:
	return _board.get_node("MoveMarkers").find_children("*", "Label3D", true, false)


## The road: straight, with the finish line at the start of its first space, so out of the
## picture; or, to show the line, a lap whose last straight leads up to it.
func _pieces() -> Array:
	var lead := "Y".repeat(LEAD + 1)
	var tail := after + "Y".repeat(TAIL)
	if line_after < 0:
		return [_straight(lead + _codes + tail)]
	var home := lead + _codes.left(line_after)
	var away := _codes.substr(line_after) + tail
	return [_straight(away), BEND, _straight("Y".repeat(home.length() + away.length())), BEND, _straight(home)]


static func _straight(codes: String) -> Dictionary:
	return {"straight": codes.length(), "spaces": codes, "lanes": "2".repeat(codes.length())}


## The track space of square `step` of the move (0: where the car waits).
func _space(step: int) -> int:
	return step + (LEAD if line_after < 0 else -line_after - 1)


## Puts your car where the still picture has it.
func _place_you() -> void:
	var car := _you
	var board := _board
	var space := _space(0 if pose == Pose.WAITING else 1)
	car.place(board.lane_position(space, 0, 2), board.travel_direction(space))
	if pose == Pose.OFF_TRACK:
		car.position = board.verge_position(_space(1), 1.0)
		car.rotation.y -= 0.35
	elif pose == Pose.SPUN:
		car.rotation.y += 2.3
	elif pose == Pose.IN_PIT:
		car.position = board.pit_position(_space(PIT_STEP))
		var teams := [[], [], [], []]
		teams[PIT_BOX] = [car.team_color]
		board.paint_pit_garages(teams)


func _park(board: BoardView, livery: int, space: int, lane: int) -> CarView:
	var car := CarView.new()
	board.add_child(car)
	car.build(RaceConfig.LIVERIES[livery]["color"], RaceConfig.LIVERIES[livery]["helmet"])
	car.place(board.lane_position(space, lane, 2), board.travel_direction(space))
	return car


## Points a camera across the road, with the car's space at the left end of the picture.
func _aim(board: BoardView) -> void:
	var shown := maxi(colors.size() + after.length() + 1, min_spaces)
	var width := _view_width()
	# Towards the labels, but back by half the bar, which covers the bottom.
	var rise := float(VIEWS[pose]["rise"]) - _bar_height() * 0.5 * width / custom_minimum_size.x
	var middle := board.square_position(_space(0)) + Vector3.RIGHT * (shown - 1) * 0.5 * BoardView.TILE
	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.fov = FOV
	camera.rotation.x = PITCH
	_viewport.add_child(camera)
	camera.position = middle + camera.basis.y * rise + camera.basis.z * (width * 0.5 / tan(deg_to_rad(FOV * 0.5)))
	for steps in range(1, colors.size() + 1):
		var near := board.square_position(_space(steps)) + Vector3.BACK * BoardView.ROAD_WIDTH * 0.5
		var half := Vector3.RIGHT * BoardView.TILE * 0.5
		_spans.append(Vector2(camera.unproject_position(near - half).x, camera.unproject_position(near + half).x) / SHARPNESS)
		var quad := PackedVector2Array()
		var middle_of := board.square_position(_space(steps))
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			quad.append(camera.unproject_position(middle_of
				+ Vector3(corner.x * BoardView.TILE, 0.0, corner.y * BoardView.ROAD_WIDTH) * 0.5) / SHARPNESS)
		_quads.append(quad)
	queue_redraw()


## Over the picture: the chips, the squares lit up, the note to click one and the bar.
func _draw() -> void:
	if _spans.is_empty():
		return
	if numbered and not playing:
		_draw_chips()
	if pickable:
		_draw_glow()
	if hinting:
		_draw_hint()
	_draw_parts()


## The squares' numbers, in a row over the road.
func _draw_chips() -> void:
	var font := get_theme_font(&"font", &"Heading")
	for i in _spans.size():
		var top := _quads[i][0].lerp(_quads[i][1], 0.5)
		var rect := Rect2(top.x - CHIP * 0.5, maxf(top.y - CHIP - 8.0, 2.0), CHIP, CHIP)
		draw_style_box(_box(BoardView.SQUARE_COLORS[colors[i]], 8), rect)
		var at := Vector2(rect.position.x, rect.get_center().y + (font.get_ascent(20) - font.get_descent(20)) * 0.5)
		draw_string_outline(font, at, str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, CHIP, 20, 6, Palette.INK)
		draw_string(font, at, str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, CHIP, 20, Palette.WHITE)


## Lights up the square under the mouse, or all of them in turn while the player has yet to click.
func _draw_glow() -> void:
	for i in _quads.size():
		var glow := 0.0
		if _hovered > 0:
			glow = HOVER_GLOW if i == _hovered - 1 else 0.0
		elif hinting:
			glow = HINT_GLOW * maxf(0.0, sin(_pulse * 3.5 - i * 0.6))
		if glow > 0.01:
			draw_colored_polygon(_quads[i], Color(Palette.WHITE, glow))


## A note at the foot of the picture, pointing up at the squares.
func _draw_hint() -> void:
	var font := get_theme_font(&"font", &"Label")
	var text := tr("Click a square")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 28.0
	var middle := (_spans[0].x + _spans[-1].y) * 0.5
	var bob := sin(_pulse * 3.5) * 2.0
	var rect := Rect2(middle - width * 0.5, size.y - 38.0 + bob, width, 32.0)
	var tip := Vector2(middle, rect.position.y - 10.0)
	draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -3), tip + Vector2(13, 12), tip + Vector2(-13, 12)]), Palette.INK)
	draw_style_box(_box(Palette.SUN, 10), rect)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(10, 13), tip + Vector2(-10, 13)]), Palette.SUN)
	draw_string(font, Vector2(rect.position.x, rect.get_center().y + (font.get_ascent(17) - font.get_descent(17)) * 0.5),
		text, HORIZONTAL_ALIGNMENT_CENTER, width, 17, Palette.INK)


static func _box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = Palette.INK
	box.set_border_width_all(2)
	box.set_corner_radius_all(radius)
	return box


## The bar along the bottom: which squares come from the die, the power or a card.
func _draw_parts() -> void:
	var font := get_theme_font(&"font", &"Label")
	var from := 0
	for part in parts:
		var left := _spans[from].x + 2.0
		from += part["count"]
		var rect := Rect2(left, size.y - BAR_HEIGHT, _spans[from - 1].y - 2.0 - left, BAR_HEIGHT)
		draw_style_box(_box(part["color"], 6), rect)
		var baseline := rect.get_center().y + (font.get_ascent(16) - font.get_descent(16)) * 0.5
		draw_string(font, Vector2(left, baseline), tr(part["text"]) % part["count"], HORIZONTAL_ALIGNMENT_CENTER,
			rect.size.x, 16, Palette.INK)
