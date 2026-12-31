class_name BoardView
extends Node3D
## Builds the circuit as a diorama from a Track: a plateau with cliffs (an island in the sea, a
## desert mesa, ... as the map's theme says), the road of straights and curves with its kerbs,
## lines and painted spaces, and the props.
## Also shows which squares a player can move to, and holds the bonus card piles.
## Everything is generated from the map data, so a map builder only has to write the JSON.

const TILE := 2.0
## Height of the road surface, where cars stand.
const TILE_TOP := 0.1
const CLIFF_HEIGHT := 3.0
## Height of the sea or ground around the plateau.
const BASE_LEVEL := -CLIFF_HEIGHT
const ISLAND_MARGIN := 3.5 * TILE
const SQUARE_PICK_LAYER := 2
## Road, in world units: full width, the sand shoulder beyond each edge, the kerbs on the
## outside of curves, and how far lanes stay from the edges.
const ROAD_WIDTH := 2.6
const SHOULDER := 0.45
const KERB_WIDTH := 0.32
const LANE_MARGIN := 0.22
## Pit lane width (world units); its centre is Track.PIT_OFFSET map units from the road's.
const PIT_WIDTH := 1.3
## Straight bits in a slip road's curve between the road and the pit lane.
const SLIP_STEPS := 40
## Fraction of a slip road's length before the sand island between it and the road begins.
const SLIP_MOUTH := 0.7
## Painted lines: width, dash and gap of lane lines.
const LINE := 0.08
const DASH := 0.34
const GAP := 0.26
## Side of the start line's black and white squares: eight fit between the road's edge lines.
const START_CELL := (ROAD_WIDTH * 0.5 - 0.14 - LINE * 0.5) / 4.0
## Starting grid: how far through its space the car in each lane waits (the second a bit behind the
## first); how far ahead of the car's middle its mark is, its thickness, and its margin in its lane.
const GRID_CAR_T: Array[float] = [0.41, 0.27]
const GRID_MARK_AHEAD := 0.8
const GRID_MARK_LINE := 0.05
const GRID_MARK_MARGIN := 0.12
## Heights of the layers, so none of them flicker against another.
const Y_SHOULDER := 0.02
const Y_ROAD := 0.08
const Y_PAD := 0.086
const Y_PAINT := 0.092
const Y_KERB := 0.11
## Move markers: distance from the space's ends, width of the coloured line, width of the dark
## outline on each side of it, and length of each bracket arm.
const MARK_INSET := 0.1
const MARK_BAR := 0.1
const MARK_EDGE := 0.045
const MARK_CORNER := 0.5
## Asphalt between a space's painted pad and the lines across the road at its ends.
const PAD_INSET := 0.16
const SQUARE_COLORS := {
	Track.SquareColor.YELLOW: Palette.SQUARE_YELLOW,
	Track.SquareColor.RED: Palette.SQUARE_RED,
	Track.SquareColor.BLUE: Palette.SQUARE_BLUE,
}

var track: Track
var theme: BoardTheme
## Built props grouped by their map type, e.g. props_by_type["lighthouse"] = [Node3D].
var props_by_type := {}
## The bonus card deck and discard pile.
var card_piles: CardPilesView

## Middle of the circuit in map units; the board is centred on it.
var _center := Vector2.ZERO
var _bounds := Rect2()
var _markers: Array[Dictionary] = []
var _marker_root: Node3D
var _mat_option: StandardMaterial3D
var _mat_path: StandardMaterial3D
var _mat_outline: StandardMaterial3D
## Each pit box's garage (see PitCrew.build_garage), by the track index of its space.
var _pit_garages := {}
## The sides of the pit ends the map shapes as curves, by whether it is the entry.
var _curved_ends := {}


func build(p_track: Track) -> void:
	track = p_track
	theme = BoardTheme.named(track.theme)
	_bounds = track.bounds()
	_center = _bounds.get_center()
	var half := _bounds.size * 0.5 * TILE + Vector2.ONE * (ROAD_WIDTH * 0.5 + SHOULDER + ISLAND_MARGIN)
	_build_island(half)
	_build_track()
	_build_props()
	_build_card_piles()
	_marker_root = Node3D.new()
	_marker_root.name = "MoveMarkers"
	add_child(_marker_root)
	_mat_option = _overlay_material(Palette.MOVE_OPTION)
	_mat_path = _overlay_material(Palette.MOVE_PATH)
	_mat_outline = _overlay_material(Palette.INK)


## World position of a point in map units, on the ground.
func grid_to_world(grid: Vector2) -> Vector3:
	return Vector3((grid.x - _center.x) * TILE, 0.0, (grid.y - _center.y) * TILE)


## Road surface at the middle of the space reached after `progress` spaces.
func square_position(progress: int) -> Vector3:
	return grid_to_world(track.space_point(progress)) + Vector3.UP * TILE_TOP


## Where a car stands in lane `lane` (0 = leftmost) of `lanes` on that space, `t` of the way
## through it.
func lane_position(progress: int, lane: int, lanes: int, t := 0.5) -> Vector3:
	var offset := _lane_offset(lane + 0.5, lanes)
	return grid_to_world(track.space_point(progress, t, offset / TILE)) + Vector3.UP * TILE_TOP


## World units right of the road's centre that are `k` lane widths in from its left (lane
## centres at k + 0.5, the lines between lanes at whole k).
static func _lane_offset(k: float, lanes: int) -> float:
	var usable := ROAD_WIDTH - 2.0 * LANE_MARGIN
	return usable * (k / lanes - 0.5)


## World units right of the road's centre to the pit lane's centre (0 without a pit lane).
func pit_offset() -> float:
	return track.pit.get("side", 0) * Track.PIT_OFFSET * TILE


## The garage of the pit box beside the space reached after `progress` (null if none).
func pit_garage(progress: int) -> Node3D:
	return _pit_garages.get(posmod(progress, track.size()))


## Paints each pit box's garage in its teams' colours: colors_by_box[box] lists them (empty:
## nobody uses that box).
func paint_pit_garages(colors_by_box: Array) -> void:
	if not track.has_pit():
		return
	for box in Track.PIT_BOXES:
		var garage := pit_garage(track.pit["from"] + track.pit_box_space(box))
		if garage:
			var colors: Array[Color] = []
			if box < colors_by_box.size():
				colors.assign(colors_by_box[box])
			PitCrew.paint_garage(garage, colors)


## Where a car drives on a slip road (see _slip_road): the middle of the entry's (`into_pit`) or
## the exit's, `u` of the way from the road (0) to the pit lane (1).
func slip_position(into_pit: bool, u: float) -> Vector3:
	if _is_curved_end(into_pit):
		# Where its tip lies beyond the space beside it, cars cross its opening before the tip.
		var tip: float = track.pit["entry" if into_pit else "exit"]["tip"]
		var beside := track.slip_space(into_pit)
		var beyond := maxf(0.0, beside - tip if into_pit else tip - beside - 1.0)
		var span := track.space_span(beside)
		var near := _pit_end_edges(into_pit)[0]
		var length := near[0].distance_to(near[1]) * (near.size() - 1)
		var start: float = beyond * (span["to"] - span["from"]) * TILE / length
		return _along_curved_end(into_pit, lerpf(start, 0.5, u))
	var span := track.space_span(track.slip_space(into_pit))
	var side: float = track.pit["side"]
	var road_edge := side * ROAD_WIDTH * 0.5
	var half := PIT_WIDTH * 0.5
	var centre := pit_offset()
	var middle := (_slip_near(u, road_edge, centre - side * half) + _slip_far(u, road_edge, centre + side * half)) * 0.5
	var t: float = lerpf(span["from"], span["to"], u if into_pit else 1.0 - u)
	return grid_to_world(Track.point_on(span["piece"], t, middle / TILE)) + Vector3.UP * TILE_TOP


## Where a car stands in the pit lane beside the space reached after `progress`, `t` of the way
## through it.
func pit_position(progress: int, t := 0.5) -> Vector3:
	for into_pit: bool in [true, false]:
		if _is_curved_end(into_pit) and posmod(progress, track.size()) == _pit_end(into_pit):
			return _along_curved_end(into_pit, 0.5 + 0.5 * (t if into_pit else 1.0 - t))
	var place := track.pit_place(_pit_index(progress), t)
	return grid_to_world(track.space_point(floori(place), place - floorf(place), pit_offset() / TILE)) + Vector3.UP * TILE_TOP


## Which space of the pit lane, from 0, a car in it is on after `progress`.
func _pit_index(progress: int) -> int:
	return posmod(progress - int(track.pit["from"]), track.size())


## Direction of travel in the pit lane beside the space reached after `progress`.
func pit_direction(progress: int) -> Vector3:
	for into_pit: bool in [true, false]:
		if _is_curved_end(into_pit) and posmod(progress, track.size()) == _pit_end(into_pit):
			return pit_position(progress, 0.4).direction_to(pit_position(progress, 0.6))
	var place := track.pit_place(_pit_index(progress))
	return travel_direction(floori(place), place - floorf(place))


## Beside the road, off the asphalt, level with that space (where a car out of petrol is pushed).
func verge_position(progress: int, side := 1.0) -> Vector3:
	var offset := side * (ROAD_WIDTH * 0.5 + SHOULDER + 0.5)
	return grid_to_world(track.space_point(progress, 0.5, offset / TILE)) + Vector3.UP * 0.02


## Direction of travel through the middle of the space reached after `progress` spaces.
func travel_direction(progress: int, t := 0.5) -> Vector3:
	var h := track.space_heading(progress, t)
	return Vector3(cos(h), 0, sin(h))


## Rough size of the island, for framing the camera.
func extent() -> float:
	return _bounds.size.length() * TILE + ISLAND_MARGIN * 2.0


## Which track square (index) a physics hit belongs to, or -1.
static func square_of(collider: Object) -> int:
	if collider and collider.has_meta("square"):
		return collider.get_meta("square")
	return -1


## Whether a physics hit is on a pit lane square rather than on the road.
static func is_pit_square(collider: Object) -> bool:
	return collider != null and collider.has_meta("pit")


## options: Array of {"square": int (track index), "steps": int, "cost": int, "pit": bool (in the
## pit lane beside that square)}.
func show_options(options: Array, path_color := Palette.MOVE_PATH) -> void:
	clear_options()
	_mat_path.albedo_color = path_color
	for option in options:
		var square := int(option["square"])
		var pit := bool(option.get("pit", false))
		var pos := (pit_position(square) if pit else square_position(square)) + Vector3.UP * 0.04
		var brackets: Node3D
		var frame: Node3D
		if pit and square in [_pit_end(true), _pit_end(false)]:
			var edges := _pit_end_edges(square == _pit_end(true))
			var middle := (edges[0][SLIP_STEPS] + edges[1][SLIP_STEPS]) * 0.5
			pos = Vector3(middle.x, pos.y, middle.y)
			brackets = _marker_lines(_end_bracket_lines(edges), _mat_option, pos)
			frame = _marker_lines(_end_frame_lines(edges), _mat_path, pos)
		else:
			var span := track.pit_span(_pit_index(square)) if pit else track.space_span(square)
			var centre := pit_offset() if pit else 0.0
			var half := PIT_WIDTH * 0.5 - 0.08 if pit else ROAD_WIDTH * 0.5 - 0.12
			brackets = _marker_part(span, _bracket_bars(span, centre, half), _mat_option, pos)
			frame = _marker_part(span, _frame_bars(span, centre, half), _mat_path, pos)
		frame.visible = false
		_marker_root.add_child(brackets)
		_marker_root.add_child(frame)
		# The brackets breathe in and out together, like a cursor waiting for a choice.
		var pulse := brackets.create_tween().set_loops()
		pulse.tween_property(brackets, "scale", Vector3(0.93, 1, 0.93), 0.6).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(brackets, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_SINE)
		var label := MeshKit.billboard_label("%d cl" % int(option["cost"]), 34, Palette.WHITE)
		label.position = pos + Vector3.UP * 0.6
		_marker_root.add_child(label)
		_markers.append({"steps": int(option["steps"]), "brackets": brackets, "frame": frame, "label": label})


## Highlights the path up to `steps` (0 for none): those squares swap their brackets for a
## solid frame in the current driver's colour.
func set_preview(steps: int) -> void:
	for m in _markers:
		var on: bool = m["steps"] <= steps
		(m["brackets"] as Node3D).visible = not on
		(m["frame"] as Node3D).visible = on
		(m["label"] as Label3D).modulate = Palette.SUN if m["steps"] == steps else Palette.WHITE


## Bars of four corner brackets on a space, each [a, da, b, db, offset from, offset to]: from `da`
## world units past `a` (map units along) to `db` past `b` (see _even_strip), following the space's
## curve: a box `half` world units each side of `centre`, just inside the space so neighbours'
## markers do not touch.
func _bracket_bars(span: Dictionary, centre: float, half: float) -> Array:
	var piece: Dictionary = span["piece"]
	var from: float = span["from"]
	var to: float = span["to"]
	var l := centre - half
	var r := centre + half
	var corner := minf(MARK_CORNER, half)
	var bars := []
	for side in [[l, l + corner, l, l + MARK_BAR], [r - corner, r, r - MARK_BAR, r]]:
		# Across the road.
		bars.append([from, MARK_INSET, from, MARK_INSET + MARK_BAR, side[0], side[1]])
		bars.append([to, -MARK_INSET - MARK_BAR, to, -MARK_INSET, side[0], side[1]])
		# Along it, equally long on both sides of a curve unless its inside is too short for that.
		var middle: float = (side[2] + side[3]) * 0.5
		var a0 := _along_past(piece, from, MARK_INSET, middle)
		var a1 := _along_past(piece, to, -MARK_INSET, middle)
		var arm := minf(MARK_CORNER / (TILE * _stretch(piece, middle)), (a1 - a0) * 0.4)
		bars.append([from, MARK_INSET, a0 + arm, 0.0, side[2], side[3]])
		bars.append([a1 - arm, 0.0, to, -MARK_INSET, side[2], side[3]])
	return bars


## Bars of a closed frame around a space (see _bracket_bars).
func _frame_bars(span: Dictionary, centre: float, half: float) -> Array:
	var from: float = span["from"]
	var to: float = span["to"]
	var l := centre - half
	var r := centre + half
	return [[from, MARK_INSET, from, MARK_INSET + MARK_BAR, l, r], [to, -MARK_INSET - MARK_BAR, to, -MARK_INSET, l, r],
		[from, MARK_INSET, to, -MARK_INSET, l, l + MARK_BAR], [from, MARK_INSET, to, -MARK_INSET, r - MARK_BAR, r]]


## Builds `bars` in `material` over slightly wider dark bars, so the line reads on any colour.
## The node sits at `centre`, so scaling it shrinks the marker towards the middle of the space.
func _marker_part(span: Dictionary, bars: Array, material: StandardMaterial3D, centre: Vector3) -> Node3D:
	var holder := Node3D.new()
	holder.position = centre
	var surfaces := {}
	var e := MARK_EDGE
	for b in bars:
		_even_strip(surfaces, _mat_outline, span["piece"], b[0], b[2], b[1] - e, b[3] + e, b[4] - e, b[5] + e, Y_PAINT + 0.03)
		_even_strip(surfaces, material, span["piece"], b[0], b[2], b[1], b[3], b[4], b[5], Y_PAINT + 0.045)
	_commit(surfaces, holder, -centre)
	return holder


## Like _marker_part, for lines through points on the ground (world x, z).
func _marker_lines(lines: Array[PackedVector2Array], material: StandardMaterial3D, centre: Vector3) -> Node3D:
	var holder := Node3D.new()
	holder.position = centre
	var surfaces := {}
	for line in lines:
		for shape in Geometry2D.offset_polyline(line, MARK_BAR * 0.5 + MARK_EDGE, Geometry2D.JOIN_MITER, Geometry2D.END_SQUARE):
			_flat_polygon(surfaces, _mat_outline, shape, Y_PAINT + 0.03)
		for shape in Geometry2D.offset_polyline(line, MARK_BAR * 0.5, Geometry2D.JOIN_MITER, Geometry2D.END_SQUARE):
			_flat_polygon(surfaces, material, shape, Y_PAINT + 0.045)
	_commit(surfaces, holder, -centre)
	return holder


## The pit lane's first (`into_pit`) or last space (track index), which its slip roads are part of.
func _pit_end(into_pit: bool) -> int:
	return posmod(int(track.pit["from"]) + (0 if into_pit else track.pit_length() - 1), track.size())


## True if the map shapes that end of the pit lane as a smooth curve (see Track).
func _is_curved_end(into_pit: bool) -> bool:
	return track.has_pit() and not track.pit["entry" if into_pit else "exit"].is_empty()


## The middle of a curved pit end, `v` of the way from its tip on the road (0) to the lane (1).
func _along_curved_end(into_pit: bool, v: float) -> Vector3:
	var edges := _pit_end_edges(into_pit)
	var at := clampf(v, 0.0, 1.0) * (edges[0].size() - 1)
	var k := mini(floori(at), edges[0].size() - 2)
	var middle := (edges[0][k] + edges[1][k]).lerp(edges[0][k + 1] + edges[1][k + 1], at - k) * 0.5
	return Vector3(middle.x, TILE_TOP, middle.y)


## _pit_end_edges for a pit end the map shapes as a curve: each side sweeps from the road's edge
## into the lane's side, in evenly spaced points.
func _curved_end_edges(into_pit: bool) -> Array[PackedVector2Array]:
	var shape: Dictionary = track.pit["entry" if into_pit else "exit"]
	var side: float = track.pit["side"]
	var road_edge := side * ROAD_WIDTH * 0.5
	var forward := 1.0 if into_pit else -1.0  # from the tip to the lane, against travel at the exit
	var lane_end := track.pit_place(0, 1.0) if into_pit else track.pit_place(track.pit_length() - 1, 0.0)
	var at := func(place: float, offset: float) -> Vector2:
		var p := grid_to_world(track.space_point(floori(place), place - floorf(place), offset / TILE))
		return Vector2(p.x, p.z)
	var heading := func(place: float) -> Vector2:
		return Vector2.from_angle(track.space_heading(floori(place), place - floorf(place))) * forward
	# Points along the road or lane at `offset`, from `a` to `b`.
	var follow := func(line: PackedVector2Array, a: float, b: float, offset: float) -> void:
		for k in SLIP_STEPS + 1:
			line.append(at.call(lerpf(a, b, float(k) / SLIP_STEPS), offset))
	var tip: float = shape["tip"]
	var nose: float = shape["nose"]
	var lane_near := pit_offset() - side * PIT_WIDTH * 0.5
	var lane_far := pit_offset() + side * PIT_WIDTH * 0.5
	var near := PackedVector2Array()
	follow.call(near, tip, nose, road_edge)
	var outwards: Vector2 = at.call(nose, road_edge).direction_to(at.call(nose, lane_near))
	near.append_array(_sweep(at.call(nose, road_edge), outwards, at.call(shape["near"], lane_near), heading.call(shape["near"])))
	follow.call(near, shape["near"], lane_end, lane_near)
	var far := _sweep(at.call(tip, road_edge), heading.call(tip), at.call(shape["far"], lane_far), heading.call(shape["far"]),
		shape.get("fullness", 0.6))
	follow.call(far, shape["far"], lane_end, lane_far)
	return [_evenly(near, SLIP_STEPS * 2), _evenly(far, SLIP_STEPS * 2)]


## A smooth curve from `a`, leaving along `a_way`, to `b`, arriving along `b_way`. `fullness`: how
## far it reaches into the corner where the two ways cross (0 to 1).
static func _sweep(a: Vector2, a_way: Vector2, b: Vector2, b_way: Vector2, fullness := 0.6) -> PackedVector2Array:
	var reach := Vector2.ONE * a.distance_to(b) * 0.3
	# Round the corner where the two ways cross, if they do.
	var turn := a_way.cross(b_way)
	if absf(turn) > 0.05:
		var ahead := Vector2((b - a).cross(b_way), a_way.cross(b - a)) / turn
		if ahead.x > 0.0 and ahead.y > 0.0:
			reach = ahead * fullness
	var line := PackedVector2Array()
	for k in SLIP_STEPS + 1:
		line.append(a.bezier_interpolate(a + a_way * reach.x, b - b_way * reach.y, b, float(k) / SLIP_STEPS))
	return line


## `line` as `steps` equally long bits.
static func _evenly(line: PackedVector2Array, steps: int) -> PackedVector2Array:
	var length := 0.0
	for k in range(1, line.size()):
		length += line[k - 1].distance_to(line[k])
	var out := PackedVector2Array([line[0]])
	var walked := 0.0
	for k in range(1, line.size()):
		var bit := line[k - 1].distance_to(line[k])
		while out.size() < steps and walked + bit >= length * out.size() / steps:
			out.append(line[k - 1].lerp(line[k], (length * out.size() / steps - walked) / bit))
		walked += bit
	out.append(line[-1])
	return out


## The two sides of the pit lane's first space (`into_pit`) or last one, together with its slip
## road: [near the road, far from it], points on the ground (world x, z) from the slip road's tip
## (index 0) past where it meets the lane (SLIP_STEPS) to the space's other end.
func _pit_end_edges(into_pit: bool) -> Array[PackedVector2Array]:
	if _is_curved_end(into_pit):
		if not _curved_ends.has(into_pit):
			_curved_ends[into_pit] = _curved_end_edges(into_pit)
		return _curved_ends[into_pit]
	var side: float = track.pit["side"]
	var road_edge := side * ROAD_WIDTH * 0.5
	var lane_near := pit_offset() - side * PIT_WIDTH * 0.5
	var lane_far := pit_offset() + side * PIT_WIDTH * 0.5
	var slip := track.space_span(track.slip_space(into_pit))
	var space := track.pit_span(0 if into_pit else track.pit_length() - 1)
	var near := PackedVector2Array()
	var far := PackedVector2Array()
	var add := func(span: Dictionary, u: float, o_near: float, o_far: float) -> void:
		var t: float = lerpf(span["from"], span["to"], u if into_pit else 1.0 - u)
		for edge in [[near, o_near], [far, o_far]]:
			var p := _road_point(span["piece"], t, edge[1], 0.0)
			edge[0].append(Vector2(p.x, p.z))
	for k in SLIP_STEPS + 1:
		var u := float(k) / SLIP_STEPS
		add.call(slip, u, _slip_near(u, road_edge, lane_near), _slip_far(u, road_edge, lane_far))
	var steps := maxi(4, _steps(space["piece"], space["from"], space["to"]))
	for k in range(1, steps + 1):
		add.call(space, float(k) / steps, lane_near, lane_far)
	return [near, far]


## The outline of a pit end space (see _pit_end_edges), `inset` world units inside its edges.
func _pit_end_outline(edges: Array[PackedVector2Array], inset: float) -> PackedVector2Array:
	var outline := edges[0].duplicate()
	var back := edges[1].slice(1)  # both sides start at the tip
	back.reverse()
	outline.append_array(back)
	var best := PackedVector2Array()
	for shape in Geometry2D.offset_polygon(outline, -inset, Geometry2D.JOIN_MITER):
		if shape.size() > best.size():
			best = shape
	return best


## A closed line round a pit end space, in two halves.
func _end_frame_lines(edges: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var loop := _pit_end_outline(edges, 0.08 + MARK_BAR * 0.5)
	@warning_ignore("integer_division")
	var half := loop.size() / 2
	var rest := loop.slice(half)
	rest.append(loop[0])
	return [loop.slice(0, half + 1), rest]


## Brackets in the corners of a pit end space: the slip road's tip and the two at the other end.
func _end_bracket_lines(edges: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var loop := _pit_end_outline(edges, 0.08 + MARK_BAR * 0.5)
	var lines: Array[PackedVector2Array] = []
	for corner: Vector2 in [edges[0][0], edges[0][-1], edges[1][-1]]:
		var at := 0
		for i in loop.size():
			if loop[i].distance_squared_to(corner) < loop[at].distance_squared_to(corner):
				at = i
		var arm := _along_loop(loop, at, -1, MARK_CORNER)
		arm.reverse()
		arm.append_array(_along_loop(loop, at, 1, MARK_CORNER).slice(1))
		lines.append(arm)
	return lines


## The stretch of `loop` from point `at`, `length` long, forwards or backwards (`step` 1 or -1).
static func _along_loop(loop: PackedVector2Array, at: int, step: int, length: float) -> PackedVector2Array:
	var line := PackedVector2Array([loop[at]])
	for n in range(1, loop.size()):
		var next := loop[posmod(at + n * step, loop.size())]
		var gap := line[-1].distance_to(next)
		if gap >= length:
			line.append(line[-1].move_toward(next, length))
			break
		length -= gap
		line.append(next)
	return line


func clear_options() -> void:
	for child in _marker_root.get_children():
		child.queue_free()
	_markers.clear()


func _overlay_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _build_island(half: Vector2) -> void:
	var root := Node3D.new()
	root.name = "Plateau"
	add_child(root)
	var w := half.x * 2
	var d := half.y * 2
	var base := MeshKit.box(root, Vector3(600, 0.1, 600), Vector3(0, BASE_LEVEL - 0.05, 0), theme.base)
	base.material_override = MeshKit.mat(theme.base, theme.base_roughness, theme.base_metallic)
	MeshKit.box(root, Vector3(w + 14, 0.1, d + 14), Vector3(0, BASE_LEVEL, 0), theme.near_base, maxf(theme.base_roughness, 0.15))
	MeshKit.box(root, Vector3(w + 2.4, 0.1, d + 2.4), Vector3(0, BASE_LEVEL + 0.02, 0), theme.edge, maxf(theme.base_roughness, 0.5))
	# Cliff with bands of darker rock, then the rim and the top surface.
	MeshKit.box(root, Vector3(w + 0.8, CLIFF_HEIGHT, d + 0.8), Vector3(0, -CLIFF_HEIGHT * 0.5 - 0.1, 0), theme.cliff, 0.95)
	MeshKit.box(root, Vector3(w + 0.9, 0.35, d + 0.9), Vector3(0, -CLIFF_HEIGHT * 0.55, 0), theme.cliff_band, 0.95)
	if theme.cliff_band_low.a > 0.0:
		MeshKit.box(root, Vector3(w + 0.9, 0.25, d + 0.9), Vector3(0, -CLIFF_HEIGHT * 0.82, 0), theme.cliff_band_low, 0.95)
	MeshKit.box(root, Vector3(w + 0.8, 0.2, d + 0.8), Vector3(0, -0.12, 0), theme.rim, 0.9)
	MeshKit.box(root, Vector3(w - 0.6, 0.2, d - 0.6), Vector3(0, -0.1, 0), theme.top, 0.95)


## The road: a sand shoulder, then asphalt with a low side, white edge lines and kerbs on the
## outside of curves; on each space a worn painted pad in its cost colour, a solid line where it
## begins and dashed lines splitting it into its lanes; the chequered line at the start.
func _build_track() -> void:
	var root := Node3D.new()
	root.name = "Track"
	add_child(root)
	var surfaces := {}  # one SurfaceTool per material
	var half := ROAD_WIDTH * 0.5
	var shoulder := _flat_material(theme.rim, 0.95)
	var asphalt := _textured_material(Palette.ASPHALT, 0.55, 1.0, 0.95)
	var side := _flat_material(Palette.ASPHALT.darkened(0.35), 0.95)
	var paint := _textured_material(Palette.OFF_WHITE, 0.85, 1.0, 0.6)
	var kerb_red := _flat_material(Palette.KERB_RED, 0.6)
	var kerb_white := _flat_material(Palette.KERB_WHITE, 0.6)
	var dark := _flat_material(Palette.CHARCOAL, 0.5)
	var pads := {}
	for color in SQUARE_COLORS:
		pads[color] = _textured_material(SQUARE_COLORS[color], 0.72, 0.94, 0.7)
	for piece in track.pieces:
		var length: float = piece["length"]
		_strip(surfaces, shoulder, piece, 0.0, length, -half - SHOULDER, half + SHOULDER, Y_SHOULDER)
		_strip(surfaces, asphalt, piece, 0.0, length, -half, half, Y_ROAD)
		for edge in [-half, half]:
			_wall(surfaces, side, piece, 0.0, length, edge, Y_SHOULDER, Y_ROAD)
			var inner: float = edge - signf(edge) * 0.14
			# The edge line, dashed across each slip road's mouth where it joins the road.
			var at := 0.0
			for gap: Vector2 in _slip_mouths(piece, signf(edge)):
				if gap.x > at:
					_strip(surfaces, paint, piece, at, gap.x, inner - LINE * 0.5, inner + LINE * 0.5, Y_PAINT)
				_dashed_strip(surfaces, paint, piece, gap.x, gap.y, inner)
				at = maxf(at, gap.y)
			if at < length:
				_strip(surfaces, paint, piece, at, length, inner - LINE * 0.5, inner + LINE * 0.5, Y_PAINT)
		if piece["kind"] == "curve":
			# Kerbs on the outside of the bend: left of a right turn, right of a left one.
			var out := -signf(piece["angle"])
			var count := maxi(2, roundi(length * TILE / 0.5))
			for k in count:
				var a := length * k / count
				var b := length * (k + 1) / count
				# Open where a slip road joins, without leaving a single block alone beside the gap.
				var block := length / count
				if _slip_mouths(piece, out).any(func(gap: Vector2) -> bool:
						return b > (gap.x if gap.x >= block * 2.0 else 0.0) \
							and a < (gap.y if length - gap.y >= block * 2.0 else length)):
					continue
				var o := [out * half, out * (half + KERB_WIDTH)]
				_strip(surfaces, kerb_red if k % 2 == 0 else kerb_white, piece, a, b, minf(o[0], o[1]), maxf(o[0], o[1]), Y_KERB)
				_wall(surfaces, kerb_red if k % 2 == 0 else kerb_white, piece, a, b, out * (half + KERB_WIDTH), Y_SHOULDER, Y_KERB)
	for i in track.size():
		var span := track.space_span(i)
		var piece: Dictionary = span["piece"]
		var from: float = span["from"]
		var to: float = span["to"]
		var lanes := track.lanes[i]
		if i == 0 or i == track.size() - 1:
			# Beside the start line: cut off parallel to it, the lane lines too.
			_pad_beside_start(surfaces, pads[track.colors[i]], piece, from, to, half - 0.3)
			if i == 0:
				from += START_CELL / TILE
			else:
				to -= START_CELL / TILE
		else:
			_even_strip(surfaces, pads[track.colors[i]], piece, from, to, PAD_INSET, -PAD_INSET, -half + 0.3, half - 0.3, Y_PAD)
		if i > 0:
			_even_strip(surfaces, paint, piece, from, from, 0.0, LINE, -half + 0.1, half - 0.1, Y_PAINT)
		for k in range(1, lanes):
			_dashed_strip(surfaces, paint, piece, from + 0.2 / TILE, to - 0.2 / TILE, _lane_offset(k, lanes))
		_add_pick_body(root, i, span)
	# The start line: two rows of black and white squares between the road's edge lines, one on
	# each side of the line; straight even where the first space is on a curve.
	var line := {"kind": "straight", "origin": track.pieces[0]["origin"], "heading": track.pieces[0]["heading"]}
	for row in 2:
		for col in 8:
			var a := (row - 1) * START_CELL / TILE
			_strip(surfaces, dark if (row + col) % 2 == 0 else paint, line, a, a + START_CELL / TILE,
				(col - 4) * START_CELL, (col - 3) * START_CELL, Y_PAINT + 0.002)
	_paint_grid(surfaces, paint)
	if track.has_pit():
		_build_pit(root, surfaces, {"shoulder": shoulder, "asphalt": asphalt, "side": side, "paint": paint,
			"free": pads[Track.SquareColor.YELLOW]})
	_commit(surfaces, root)


## The painted pad of a space next to the start line, the space from `a` to `b` along `piece`, `half`
## world units each side of the centre, less a straight gap around the line.
func _pad_beside_start(surfaces: Dictionary, material: Material, piece: Dictionary, a: float, b: float,
		half: float) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var steps := maxi(1, _steps(piece, a, b))
	for k in steps + 1:
		for side in [[left, -half], [right, half]]:
			var from := _along_past(piece, a, PAD_INSET, side[1])
			var to := _along_past(piece, b, -PAD_INSET, side[1])
			var p := _road_point(piece, lerpf(from, to, float(k) / steps), side[1], 0.0)
			side[0].append(Vector2(p.x, p.z))
	right.reverse()
	left.append_array(right)
	var first: Dictionary = track.pieces[0]
	var at := grid_to_world(first["origin"])
	var x := START_CELL + 0.12
	var y := ROAD_WIDTH * 0.5
	var gap: PackedVector2Array = Transform2D(first["heading"], Vector2(at.x, at.z)) \
		* PackedVector2Array([Vector2(-x, -y), Vector2(x, -y), Vector2(x, y), Vector2(-x, y)])
	for shape in Geometry2D.clip_polygons(left, gap):
		_flat_polygon(surfaces, material, shape, Y_PAD)


## Where a car in lane `lane` waits on the starting grid space `progress` (behind the line).
func grid_position(progress: int, lane: int) -> Vector3:
	return lane_position(progress, lane, track.lanes_at(progress), GRID_CAR_T[mini(lane, GRID_CAR_T.size() - 1)])


## The starting grid, part of every circuit: a line across the lane in front of each starting position (for a full field),
## on the last spaces before the start line.
func _paint_grid(surfaces: Dictionary, paint: Material) -> void:
	for place in RaceConfig.MAX_SEATS:
		@warning_ignore("integer_division")
		var index := posmod(-1 - place / GameState.GRID_ROW, track.size())
		var lane := place % GameState.GRID_ROW  # cars on a space fill its lanes from the left
		var lanes := track.lanes[index]
		if lane >= lanes:
			continue
		var span := track.space_span(index)
		var at: float = lerpf(span["from"], span["to"], GRID_CAR_T[lane]) + GRID_MARK_AHEAD / TILE
		if index == track.size() - 1:  # clear of the start line's squares
			at = minf(at, span["to"] - (START_CELL + 0.2 + GRID_MARK_LINE) / TILE)
		_strip(surfaces, paint, span["piece"], at, at + GRID_MARK_LINE / TILE, _lane_offset(lane, lanes) + GRID_MARK_MARGIN,
			_lane_offset(lane + 1, lanes) - GRID_MARK_MARGIN, Y_PAINT)


## The pit lane beside the road: a strip of asphalt on a sand shoulder joined to the road's, every
## space painted the yellow of the road's free squares (it costs nothing either), its entry and
## exit spaces marked with arrows and the pit boxes numbered, each with its crew's garage on the
## far side of the shoulder, door to the lane.
func _build_pit(root: Node3D, surfaces: Dictionary, mats: Dictionary) -> void:
	var side: float = track.pit["side"]
	var centre := pit_offset()
	var half := PIT_WIDTH * 0.5
	var road_edge := side * ROAD_WIDTH * 0.5
	var outer := centre + side * (half + SHOULDER)
	var codes: String = track.pit["spaces"]
	var box := 0
	for k in codes.length():
		var index: int = track.pit["from"] + k
		var span := track.pit_span(k)
		var piece: Dictionary = span["piece"]
		var a: float = span["from"]
		var b: float = span["to"]
		var curved := k == 0 and _is_curved_end(true) or k == codes.length() - 1 and _is_curved_end(false)
		if not curved:
			_strip(surfaces, mats["shoulder"], piece, a, b, minf(road_edge, outer), maxf(road_edge, outer), Y_SHOULDER)
			_strip(surfaces, mats["asphalt"], piece, a, b, centre - half, centre + half, Y_ROAD)
			for edge in [centre - half, centre + half]:
				_wall(surfaces, mats["side"], piece, a, b, edge, Y_SHOULDER, Y_ROAD)
		if k > 0:
			_even_strip(surfaces, mats["paint"], piece, a, a, 0.0, LINE, centre - half + 0.08, centre + half - 0.08, Y_PAINT)
		if k > 0 and k < codes.length() - 1:  # the first and last are painted with their slip roads
			_even_strip(surfaces, mats["free"], piece, a, b, PAD_INSET, -PAD_INSET, centre - half + 0.14,
				centre + half - 0.14, Y_PAD)
			_add_pick_body(root, index, span, centre, PIT_WIDTH).set_meta("pit", true)
		var mid := (a + b) * 0.5
		if codes[k] == "P":
			box += 1
			var label := Label3D.new()
			label.text = str(box)
			label.font_size = 96
			label.pixel_size = 0.004
			label.modulate = Palette.OFF_WHITE
			label.outline_size = 24
			label.outline_modulate = Palette.CHARCOAL
			var h := Track.heading_on(piece, mid)
			label.position = _road_point(piece, mid, centre, Y_PAINT + 0.01)
			label.rotation = Vector3(-PI * 0.5, -h, 0)
			root.add_child(label)
			var lane := _road_point(piece, mid, centre, 0.0)
			var out := (_road_point(piece, mid, centre + side, 0.0) - lane).normalized()
			var garage := PitCrew.build_garage(root)
			garage.position = lane + out * PitCrew.GARAGE_OUT
			garage.rotation.y = atan2(out.x, out.z)
			_pit_garages[posmod(index, track.size())] = garage
		else:
			_paint_pit_arrow(surfaces, mats["paint"], index)
	# Slip roads joining it to the road, over the space before the entry and the one after the
	# exit. Each makes one space with the end of the lane it leads to.
	for into_pit in [true, false]:
		var edges := _pit_end_edges(into_pit)
		if _is_curved_end(into_pit):
			_curved_road(surfaces, mats, edges, side if into_pit else -side)
		else:
			_slip_road(surfaces, mats, track.slip_space(into_pit), road_edge, centre - side * half, centre + side * half,
				into_pit)
		_flat_polygon(surfaces, mats["free"], _pit_end_outline(edges, 0.15), Y_PAD)
		_add_end_pick_body(root, int(track.pit["from"]) + (0 if into_pit else codes.length() - 1), edges)


## The asphalt of a curved pit end between its two sides, on sand. `out`: which way its far side
## lies going along it (1 right, -1 left).
func _curved_road(surfaces: Dictionary, mats: Dictionary, edges: Array[PackedVector2Array], out: float) -> void:
	var outline := _pit_end_outline(edges, 0.0)
	_flat_polygon(surfaces, mats["asphalt"], outline, Y_ROAD)
	for shape in Geometry2D.offset_polygon(outline, SHOULDER, Geometry2D.JOIN_ROUND):
		_flat_polygon(surfaces, mats["shoulder"], shape, Y_SHOULDER)
	for edge in [[edges[0], -out], [edges[1], out]]:
		var line: PackedVector2Array = edge[0]
		_band(surfaces, mats["side"], {"kind": "straight"}, 0.0, line.size() - 1.0, func(t: float, top: int) -> Vector3:
			var p := line[roundi(t)]
			return Vector3(p.x, Y_ROAD if top else Y_SHOULDER, p.y), edge[1], line.size() - 1)


## An arrow pointing the way through the pit lane's space beside space `index`.
func _paint_pit_arrow(surfaces: Dictionary, paint: Material, index: int) -> void:
	var at := pit_position(index)
	var way := pit_direction(index)
	var ahead := Vector2(way.x, way.z)
	var tip := Vector2(at.x, at.z) + ahead * 0.18
	var arrow := PackedVector2Array([tip - ahead * 0.32 + ahead.orthogonal() * 0.3, tip, tip - ahead * 0.32 - ahead.orthogonal() * 0.3])
	for shape in Geometry2D.offset_polyline(arrow, LINE * 0.5, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT):
		_flat_polygon(surfaces, paint, shape, Y_PAINT)


## A dashed line painted along `piece` from `a` to `b` (map units), centred `offset` right of
## the road's centre.
func _dashed_strip(surfaces: Dictionary, material: Material, piece: Dictionary, a: float, b: float,
		offset: float) -> void:
	var at := a
	while at < b:
		_strip(surfaces, material, piece, at, minf(at + DASH / TILE, b), offset - LINE * 0.5, offset + LINE * 0.5, Y_PAINT)
		at += (DASH + GAP) / TILE


## Where along `piece` slip roads join the road on side `side` (1 right, -1 left): the stretches
## (from, to, in map units) before their sand islands, where the road runs straight on into them,
## in order.
func _slip_mouths(piece: Dictionary, side: float) -> Array[Vector2]:
	var mouths: Array[Vector2] = []
	if not track.has_pit() or signf(track.pit["side"]) != side:
		return mouths
	for into_pit: bool in [true, false]:
		if _is_curved_end(into_pit):
			var shape: Dictionary = track.pit["entry" if into_pit else "exit"]
			var ends := []
			for place: float in [shape["tip"], shape["nose"]]:
				var at := track.space_span(floori(place))
				if at["piece"]["first"] == piece["first"]:
					ends.append(lerpf(at["from"], at["to"], place - floorf(place)))
			if ends.size() == 2:
				mouths.append(Vector2(ends.min(), ends.max()))
			continue
		var span := track.space_span(track.slip_space(into_pit))
		if span["piece"]["first"] != piece["first"]:
			continue
		var a: float = span["from"]
		var b: float = span["to"]
		var mouth := (b - a) * SLIP_MOUTH
		mouths.append(Vector2(a, a + mouth) if into_pit else Vector2(b - mouth, b))
	mouths.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x < y.x)
	return mouths


## A slip road beside road space `index`, part of the pit lane space it leads to. Its far side
## sweeps out in one smooth arc from the road's edge `road_edge` to the pit lane's far edge
## `lane_far`; its near side follows the road until a sand island with a rounded nose splits it
## off, out to the pit lane's near edge `lane_near` (offsets right of the road's centre). Sand
## runs beside it out to the pit lane's shoulder. `into_pit`: it leaves the road along the way
## (the entry); else it rejoins it (the exit).
func _slip_road(surfaces: Dictionary, mats: Dictionary, index: int, road_edge: float, lane_near: float,
		lane_far: float, into_pit: bool) -> void:
	var span := track.space_span(index)
	var piece: Dictionary = span["piece"]
	var a: float = span["from"]
	var b: float = span["to"]
	var out := signf(lane_far)
	# How far along it is from the road end (0) to the pit lane end (1).
	var along := func(t: float) -> float:
		var u := inverse_lerp(a, b, t)
		return u if into_pit else 1.0 - u
	var far := func(t: float) -> float: return _slip_far(along.call(t), road_edge, lane_far)
	var near := func(t: float) -> float: return _slip_near(along.call(t), road_edge, lane_near)
	var shoulder_edge := road_edge + out * SHOULDER
	_band(surfaces, mats["shoulder"], piece, a, b, func(t: float, edge: int) -> Vector3:
		var o: float = far.call(t) + out * SHOULDER
		return _road_point(piece, t, maxf(shoulder_edge, o) if edge else minf(shoulder_edge, o), Y_SHOULDER),
		0.0, SLIP_STEPS)
	_band(surfaces, mats["asphalt"], piece, a, b, func(t: float, edge: int) -> Vector3:
		var o0: float = near.call(t)
		var o1: float = far.call(t)
		return _road_point(piece, t, maxf(o0, o1) if edge else minf(o0, o1), Y_ROAD), 0.0, SLIP_STEPS)
	for side_of: Callable in [near, far]:
		_band(surfaces, mats["side"], piece, a, b, func(t: float, edge: int) -> Vector3:
			return _road_point(piece, t, side_of.call(t), Y_ROAD if edge else Y_SHOULDER), -out, SLIP_STEPS)


## A slip road's far side, `u` of the way from the road (0) to the pit lane (1): one smooth arc
## from the road's edge out to the pit lane's far edge.
static func _slip_far(u: float, road_edge: float, lane_far: float) -> float:
	return lerpf(road_edge, lane_far, smoothstep(0.0, 0.65, u))


## A slip road's near side: on the road's edge until the sand island's nose (a quarter ellipse
## from SLIP_MOUTH on), then out to the pit lane's near edge.
static func _slip_near(u: float, road_edge: float, lane_near: float) -> float:
	var v := clampf(inverse_lerp(SLIP_MOUTH, 1.0, u), 0.0, 1.0)
	return lerpf(road_edge, lane_near, sqrt(1.0 - (1.0 - v) * (1.0 - v)))


## Adds a flat band to `material`'s mesh in `surfaces`: from `a` to `b` along `piece` (map
## units), between `o0` and `o1` world units right of the centre, at height `y`.
func _strip(surfaces: Dictionary, material: Material, piece: Dictionary, a: float, b: float, o0: float,
		o1: float, y: float) -> void:
	_band(surfaces, material, piece, a, b, func(t: float, side: int) -> Vector3:
		return _road_point(piece, t, o1 if side else o0, y))


## Like _strip, with its ends moved `da` and `db` world units along the road from `a` and `b`, by
## as much on the inside of a curve as on the outside: each end stays parallel to the line across
## the road there, where _strip's would fan out from it.
func _even_strip(surfaces: Dictionary, material: Material, piece: Dictionary, a: float, b: float, da: float,
		db: float, o0: float, o1: float, y: float) -> void:
	var from := [_along_past(piece, a, da, o0), _along_past(piece, a, da, o1)]
	var to := [_along_past(piece, b, db, o0), _along_past(piece, b, db, o1)]
	_band(surfaces, material, piece, 0.0, 1.0, func(u: float, side: int) -> Vector3:
		return _road_point(piece, lerpf(from[side], to[side], u), o1 if side else o0, y),
		0.0, _steps(piece, a, b))


## How far along `piece` (map units) the point `offset` world units right of its centre is that lies
## `distance` world units past the line across the road at `along`.
func _along_past(piece: Dictionary, along: float, distance: float, offset: float) -> float:
	if piece["kind"] == "straight":
		return along + distance / TILE
	var radius: float = piece["radius"]
	return along + radius * asin(distance / (radius * TILE * _stretch(piece, offset)))


## How long the road is `offset` world units right of its centre, as a fraction of its length along
## the centre: under 1 on the inside of a curve, over 1 on the outside.
func _stretch(piece: Dictionary, offset: float) -> float:
	if piece["kind"] == "straight":
		return 1.0
	return 1.0 - signf(piece["angle"]) * offset / (piece["radius"] * TILE)


## A vertical band along `piece` at `offset`, from height `y0` up to `y1` (a road or kerb side).
func _wall(surfaces: Dictionary, material: Material, piece: Dictionary, a: float, b: float, offset: float,
		y0: float, y1: float) -> void:
	_band(surfaces, material, piece, a, b, func(t: float, side: int) -> Vector3:
		return _road_point(piece, t, offset, y1 if side else y0), -signf(offset))


## Quads from `a` to `b` along `piece`, split to follow its curve: `corner(t, side)` gives the
## edge point at `t` on side 0 or 1. A flat band (`wall` 0) faces up with uv from x, z; a wall
## faces right of travel times `wall` (side 0 at the bottom), with uv along and up.
func _band(surfaces: Dictionary, material: Material, piece: Dictionary, a: float, b: float,
		corner: Callable, wall := 0.0, min_steps := 1) -> void:
	if not surfaces.has(material):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		surfaces[material] = tool
	var st: SurfaceTool = surfaces[material]
	var steps := maxi(_steps(piece, a, b), min_steps)
	for k in steps:
		var t0 := lerpf(a, b, float(k) / steps)
		var t1 := lerpf(a, b, float(k + 1) / steps)
		var p00: Vector3 = corner.call(t0, 0)
		var p01: Vector3 = corner.call(t0, 1)
		var p10: Vector3 = corner.call(t1, 0)
		var p11: Vector3 = corner.call(t1, 1)
		var normal := Vector3.UP if wall == 0.0 else (p10 - p00).cross(Vector3.UP).normalized() * wall
		for v in [p00, p10, p11, p00, p11, p01]:
			st.set_normal(normal)
			st.set_uv(Vector2(v.x, v.z) if wall == 0.0 else Vector2(v.x + v.z, v.y))
			st.add_vertex(v)


## Adds a flat shape (points in world x, z) to `material`'s mesh in `surfaces`, at height `y`.
func _flat_polygon(surfaces: Dictionary, material: Material, shape: PackedVector2Array, y: float) -> void:
	if not surfaces.has(material):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		surfaces[material] = tool
	var st: SurfaceTool = surfaces[material]
	var corners := Geometry2D.triangulate_polygon(shape)
	for k in range(0, corners.size(), 3):
		var a := shape[corners[k]]
		var b := shape[corners[k + 1]]
		var c := shape[corners[k + 2]]
		for v: Vector2 in ([a, b, c] if (b - a).cross(c - a) > 0.0 else [a, c, b]):  # facing up
			st.set_normal(Vector3.UP)
			st.set_uv(v)
			st.add_vertex(Vector3(v.x, y, v.y))


## One MeshInstance3D per material in `surfaces`, under `parent` at `offset`.
func _commit(surfaces: Dictionary, parent: Node3D, offset := Vector3.ZERO) -> void:
	for material in surfaces:
		var mesh := MeshInstance3D.new()
		mesh.mesh = (surfaces[material] as SurfaceTool).commit()
		mesh.material_override = material
		mesh.position = offset
		parent.add_child(mesh)


func _road_point(piece: Dictionary, along: float, offset: float, y: float) -> Vector3:
	return grid_to_world(Track.point_on(piece, along, offset / TILE)) + Vector3.UP * y


## How many straight bits a band along a piece needs to follow its curve smoothly.
func _steps(piece: Dictionary, a: float, b: float) -> int:
	if piece["kind"] == "straight":
		return 1
	return maxi(1, ceili(absf(b - a) / piece["radius"] / deg_to_rad(5.0)))


func _flat_material(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## A colour broken up by fine noise between `dark` and `light` (as a fraction of the colour):
## asphalt grain, or paint worn by tyres.
func _textured_material(color: Color, dark: float, light: float, roughness: float) -> StandardMaterial3D:
	var m := _flat_material(color, roughness)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.08
	noise.fractal_octaves = 3
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	var ramp := Gradient.new()
	ramp.set_color(0, Color(dark, dark, dark))
	ramp.set_color(1, Color(light, light, light))
	texture.color_ramp = ramp
	m.albedo_texture = texture
	m.uv1_scale = Vector3.ONE * 0.35
	return m


## An invisible body for space `index` over `span` of the road (or beside it: `width` world units
## around `centre`), so the mouse can pick it.
func _add_pick_body(root: Node3D, index: int, span: Dictionary, centre := 0.0, width := ROAD_WIDTH) -> StaticBody3D:
	var points := PackedVector3Array()
	var steps := 4
	for k in steps + 1:
		var along := lerpf(span["from"], span["to"], float(k) / steps)
		for offset in [centre - width * 0.5, centre + width * 0.5]:
			for y in [0.0, 0.4]:
				points.append(_road_point(span["piece"], along, offset, y))
	var body := StaticBody3D.new()
	body.collision_layer = 1 << (SQUARE_PICK_LAYER - 1)
	body.collision_mask = 0
	body.set_meta("square", posmod(index, track.size()))
	var shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	shape.shape = hull
	body.add_child(shape)
	root.add_child(body)
	return body


## Like _add_pick_body, over a pit end space and its slip road (`edges`: see _pit_end_edges).
func _add_end_pick_body(root: Node3D, index: int, edges: Array[PackedVector2Array]) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1 << (SQUARE_PICK_LAYER - 1)
	body.collision_mask = 0
	body.set_meta("square", posmod(index, track.size()))
	body.set_meta("pit", true)
	# Short pieces, overlapping a little so no click falls between two: one hull over the whole
	# bend would cover the road beside it.
	var step := 4
	for k in range(0, edges[0].size() - 1, step):
		var points := PackedVector3Array()
		for edge in edges:
			for p in edge.slice(k, k + step + 2):
				for y in [0.0, 0.4]:
					points.append(Vector3(p.x, y, p.y))
		var shape := CollisionShape3D.new()
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		shape.shape = hull
		body.add_child(shape)
	root.add_child(body)


func _build_card_piles() -> void:
	card_piles = CardPilesView.new()
	card_piles.name = "CardPiles"
	var spot := Vector2(float(track.card_piles.get("x", NAN)), float(track.card_piles.get("z", NAN)))
	if is_nan(spot.x) or is_nan(spot.y):
		spot = _free_spot()
	card_piles.position = grid_to_world(spot)
	card_piles.rotation.y = deg_to_rad(float(track.card_piles.get("rot", 0.0)))
	add_child(card_piles)


func _free_spot() -> Vector2:
	var best := _center
	var best_distance := INF
	var clearance := (ROAD_WIDTH * 0.5 + SHOULDER) / TILE + 1.9
	for x2 in range(floori(_bounds.position.x) * 2, ceili(_bounds.end.x) * 2 + 1):
		for z2 in range(floori(_bounds.position.y) * 2, ceili(_bounds.end.y) * 2 + 1):
			var p := Vector2(x2, z2) * 0.5
			if track.distance_to_road(p) < clearance:
				continue
			var clear := true
			for entry in track.props:
				if p.distance_to(Vector2(float(entry.get("x", 0)), float(entry.get("z", 0)))) < 2.0:
					clear = false
					break
			if clear and p.distance_to(_center) < best_distance:
				best = p
				best_distance = p.distance_to(_center)
	return best


func _build_props() -> void:
	var root := Node3D.new()
	root.name = "Props"
	add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(track.name)
	for entry in track.props:
		var prop := Props.build(entry, rng)
		if prop == null:
			continue
		prop.position = grid_to_world(Vector2(float(entry.get("x", 0)), float(entry.get("z", 0))))
		prop.rotation.y = deg_to_rad(float(entry.get("rot", rng.randf_range(0, 360))))
		root.add_child(prop)
		var type := str(entry["type"])
		if not props_by_type.has(type):
			props_by_type[type] = []
		props_by_type[type].append(prop)


## Gives every grandstand a noisy, temporary burst of cheering.
func audience_cheer(duration := 0.9, intensity := 1.0) -> void:
	if props_by_type.get("grandstand", []).is_empty():
		return
	# A finish (high intensity) gets the full roar.
	Audio.play(&"crowd_roar" if intensity > 1.5 else &"crowd_cheer")
	for grandstand: Node3D in props_by_type.get("grandstand", []):
		(grandstand.get_node("Crowd") as GrandstandProp.Crowd).excite(duration, intensity)
