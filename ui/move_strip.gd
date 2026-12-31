class_name MoveStrip
extends TextureRect
## A worked example of one move, for the tutorial: a picture of a stretch of road built from
## the game's own board, cars and move markers, so it looks as it does in a race. As there, the
## label over each square is what stopping on it costs. The costs come from FuelRules.
## The scene is built the first time the example is seen, and drawn once: a page of live ones is slow.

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
	Pose.OFF_TRACK: {"height": 3.55, "rise": 0.62},
	Pose.IN_PIT: {"height": 4.75, "rise": 1.27},
}
## Height of the bar under a picture that says where its squares come from (see parts).
const BAR_HEIGHT := 28.0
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
## Number the squares 1, 2, 3... instead of showing what they cost.
var numbered := false
## What the squares come from, in order: {"text": "Power +%d", "count": squares, "color"}.
var parts: Array[Dictionary] = []:
	set(v):
		parts = v
		_fit()

## Your car: on the square before the move, off the track beside the first square, on the first
## square after spinning back to it, or in its pit box. Off the track and in the pits there is no
## move to show.
enum Pose { WAITING, OFF_TRACK, SPUN, IN_PIT }
var pose := Pose.WAITING:
	set(v):
		pose = v
		_fit()
## Written over the squares, in order, instead of what they cost.
var labels: Array[String] = []
## How many squares of the move come before the finish line; -1 for no line in the picture.
var line_after := -1

var _codes := ""
var _viewport: SubViewport
## Where each square of the move begins and ends along the picture, in canvas units.
var _spans: Array[Vector2] = []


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


func _build_if_seen() -> void:
	if _viewport or not is_visible_in_tree():
		return
	_build()
	# The road's worn paint is made in the background: draw again once it is all there.
	var paints: Array[NoiseTexture2D] = []
	for mesh: MeshInstance3D in _viewport.find_children("*", "MeshInstance3D", true, false):
		var material := mesh.material_override as StandardMaterial3D
		if material and material.albedo_texture is NoiseTexture2D:
			paints.append(material.albedo_texture)
	while paints.any(func(t: NoiseTexture2D) -> bool: return t.get_image() == null):
		await get_tree().process_frame
		if not is_inside_tree():
			return
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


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
	_viewport.add_child(board)
	board.build(track)
	_park_you(board)
	if rival > 0:
		_park(board, RIVAL, _space(rival), 1 if _shows_move() else 0)
	if _shows_move():
		var options := []
		for steps in range(1, colors.size() + 1):
			options.append({"square": posmod(_space(steps), track.size()), "steps": steps, "cost": total(steps)})
		board.show_options(options, RaceConfig.LIVERIES[YOU]["color"])
		board.set_preview(colors.size())
	# In a race the labels float over the squares, the same size on screen however far the camera
	# is; here they stand in a row behind the road, one to a square.
	var count := 0
	for label: Label3D in board.get_node("MoveMarkers").find_children("*", "Label3D", true, false):
		count += 1
		if numbered:
			label.text = str(count)
		elif not labels.is_empty():
			label.text = labels[count - 1]
		label.modulate = Palette.WHITE
		label.fixed_size = false
		label.pixel_size = LABEL_SIZE / label.font_size
		label.position.y = BoardView.TILE_TOP
		label.position.z = board.square_position(_space(0)).z - LABEL_BACK
	_aim(board)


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


func _park_you(board: BoardView) -> void:
	var car := _park(board, YOU, _space(0 if pose == Pose.WAITING else 1), 0)
	if pose == Pose.OFF_TRACK:
		car.position = board.verge_position(_space(1), -1.0)
		car.rotation.y += 0.35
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
	queue_redraw()


## The bar along the bottom: which squares come from the die, the power or a card.
func _draw() -> void:
	if _spans.is_empty():
		return
	var font := get_theme_font(&"font", &"Label")
	var from := 0
	for part in parts:
		var left := _spans[from].x + 2.0
		from += part["count"]
		var box := StyleBoxFlat.new()
		box.bg_color = part["color"]
		box.border_color = Palette.INK
		box.set_border_width_all(2)
		box.set_corner_radius_all(6)
		var rect := Rect2(left, size.y - BAR_HEIGHT, _spans[from - 1].y - 2.0 - left, BAR_HEIGHT)
		draw_style_box(box, rect)
		var baseline := rect.get_center().y + (font.get_ascent(16) - font.get_descent(16)) * 0.5
		draw_string(font, Vector2(left, baseline), tr(part["text"]) % part["count"], HORIZONTAL_ALIGNMENT_CENTER,
			rect.size.x, 16, Palette.INK)
