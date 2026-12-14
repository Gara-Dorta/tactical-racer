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
## Painted lines: width, dash and gap of lane lines.
const LINE := 0.08
const DASH := 0.34
const GAP := 0.26
## Heights of the layers, so none of them flicker against another.
const Y_SHOULDER := 0.02
const Y_ROAD := 0.08
const Y_PAD := 0.086
const Y_PAINT := 0.092
const Y_KERB := 0.11
## Move markers: width of the coloured line, width of the dark outline on each side of it, and
## length of each bracket arm.
const MARK_BAR := 0.1
const MARK_EDGE := 0.045
const MARK_CORNER := 0.5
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
## While building the road: one SurfaceTool per material.
var _surfaces := {}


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
	var usable := ROAD_WIDTH - 2.0 * LANE_MARGIN
	var offset := -usable * 0.5 + usable * (lane + 0.5) / lanes
	return grid_to_world(track.space_point(progress, t, offset / TILE)) + Vector3.UP * TILE_TOP


## Beside the road, off the asphalt, level with that space (where a car out of petrol is pushed).
func verge_position(progress: int, side := 1.0) -> Vector3:
	var offset := side * (ROAD_WIDTH * 0.5 + SHOULDER + 0.5)
	return grid_to_world(track.space_point(progress, 0.5, offset / TILE)) + Vector3.UP * 0.02


## Direction of travel through the middle of the space reached after `progress` spaces.
func travel_direction(progress: int, t := 0.5) -> Vector3:
	var h := track.space_heading(progress, t)
	return Vector3(cos(h), 0, sin(h))


## Length of that space along the road's centre, in world units.
func space_length(progress: int) -> float:
	var span := track.space_span(progress)
	return (span["to"] - span["from"]) * TILE


## Rough size of the island, for framing the camera.
func extent() -> float:
	return _bounds.size.length() * TILE + ISLAND_MARGIN * 2.0


## Which track square (index) a physics hit belongs to, or -1.
static func square_of(collider: Object) -> int:
	if collider and collider.has_meta("square"):
		return collider.get_meta("square")
	return -1


## options: Array of {"square": int (track index), "steps": int, "cost": int}.
func show_options(options: Array, path_color := Palette.MOVE_PATH) -> void:
	clear_options()
	_mat_path.albedo_color = path_color
	for option in options:
		var square := int(option["square"])
		var pos := square_position(square) + Vector3.UP * 0.04
		var span := track.space_span(square)
		var brackets := _marker_part(span, _bracket_bars(span), _mat_option, pos)
		var frame := _marker_part(span, _frame_bars(span), _mat_path, pos)
		frame.visible = false
		_marker_root.add_child(brackets)
		_marker_root.add_child(frame)
		# The brackets breathe in and out together, like a cursor waiting for a choice.
		var pulse := brackets.create_tween().set_loops()
		pulse.tween_property(brackets, "scale", Vector3(0.93, 1, 0.93), 0.6).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(brackets, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_SINE)
		var label := Label3D.new()
		label.text = "%d cl" % int(option["cost"])
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.fixed_size = true
		label.pixel_size = 0.0015
		label.font = UiTheme.TITLE_FONT
		label.font_size = 34
		label.outline_size = 14
		label.render_priority = 10
		label.outline_render_priority = 9
		label.modulate = Palette.WHITE
		label.outline_modulate = Palette.INK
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


## The outline a marker follows on a space, as [along from, along to, its piece] in map units and
## the half width in world units: just inside the space, so neighbours' markers do not touch.
func _marker_box(span: Dictionary) -> Array:
	return [span["from"] + 0.1 / TILE, span["to"] - 0.1 / TILE, ROAD_WIDTH * 0.5 - 0.12]


## Bars of four corner brackets on a space, each [along from, along to, offset from, offset to]
## (along in map units, offsets in world units), following the space's curve.
func _bracket_bars(span: Dictionary) -> Array:
	var box := _marker_box(span)
	var a0: float = box[0]
	var a1: float = box[1]
	var hw: float = box[2]
	var bar := MARK_BAR / TILE
	var arm := minf(MARK_CORNER, (a1 - a0) * TILE * 0.4) / TILE
	var bars := []
	for ends in [[a0, a0 + bar, a0, a0 + arm], [a1 - bar, a1, a1 - arm, a1]]:
		for side in [[-hw, -hw + MARK_CORNER, -hw, -hw + MARK_BAR], [hw - MARK_CORNER, hw, hw - MARK_BAR, hw]]:
			bars.append([ends[0], ends[1], side[0], side[1]])  # across the road
			bars.append([ends[2], ends[3], side[2], side[3]])  # along it
	return bars


## Bars of a closed frame around a space.
func _frame_bars(span: Dictionary) -> Array:
	var box := _marker_box(span)
	var a0: float = box[0]
	var a1: float = box[1]
	var hw: float = box[2]
	var bar := MARK_BAR / TILE
	return [[a0, a0 + bar, -hw, hw], [a1 - bar, a1, -hw, hw], [a0, a1, -hw, -hw + MARK_BAR], [a0, a1, hw - MARK_BAR, hw]]


## Builds `bars` in `material` over slightly wider dark bars, so the line reads on any colour.
## The node sits at `centre`, so scaling it shrinks the marker towards the middle of the space.
func _marker_part(span: Dictionary, bars: Array, material: StandardMaterial3D, centre: Vector3) -> Node3D:
	var holder := Node3D.new()
	holder.position = centre
	var saved := _surfaces
	_surfaces = {}
	var e := MARK_EDGE
	for b in bars:
		_strip(_mat_outline, span["piece"], b[0] - e / TILE, b[1] + e / TILE, b[2] - e, b[3] + e, Y_PAINT + 0.03)
		_strip(material, span["piece"], b[0], b[1], b[2], b[3], Y_PAINT + 0.045)
	for m in _surfaces:
		var mesh := MeshInstance3D.new()
		mesh.mesh = (_surfaces[m] as SurfaceTool).commit()
		mesh.material_override = m
		mesh.position = -centre
		holder.add_child(mesh)
	_surfaces = saved
	return holder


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
	_surfaces.clear()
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
		_strip(shoulder, piece, 0.0, length, -half - SHOULDER, half + SHOULDER, Y_SHOULDER)
		_strip(asphalt, piece, 0.0, length, -half, half, Y_ROAD)
		for edge in [-half, half]:
			_wall(side, piece, 0.0, length, edge, Y_SHOULDER, Y_ROAD)
			var inner: float = edge - signf(edge) * 0.14
			_strip(paint, piece, 0.0, length, inner - LINE * 0.5, inner + LINE * 0.5, Y_PAINT)
		if piece["kind"] == "curve":
			# Kerbs on the outside of the bend: left of a right turn, right of a left one.
			var out := -signf(piece["angle"])
			var count := maxi(2, roundi(length * TILE / 0.5))
			for k in count:
				var a := length * k / count
				var b := length * (k + 1) / count
				var o := [out * half, out * (half + KERB_WIDTH)]
				_strip(kerb_red if k % 2 == 0 else kerb_white, piece, a, b, minf(o[0], o[1]), maxf(o[0], o[1]), Y_KERB)
				_wall(kerb_red if k % 2 == 0 else kerb_white, piece, a, b, out * (half + KERB_WIDTH), Y_SHOULDER, Y_KERB)
	for i in track.size():
		var span := track.space_span(i)
		var piece: Dictionary = span["piece"]
		var from: float = span["from"]
		var to: float = span["to"]
		var inset := 0.16 / TILE
		_strip(pads[track.colors[i]], piece, from + inset, to - inset, -half + 0.3, half - 0.3, Y_PAD)
		_strip(paint, piece, from, from + LINE / TILE, -half + 0.1, half - 0.1, Y_PAINT)
		var lanes := track.lanes[i]
		var usable := ROAD_WIDTH - 2.0 * LANE_MARGIN
		for k in range(1, lanes):
			var offset := -usable * 0.5 + usable * k / lanes
			var at := from + 0.2 / TILE
			while at < to - 0.2 / TILE:
				var dash_end := minf(at + DASH / TILE, to - 0.2 / TILE)
				_strip(paint, piece, at, dash_end, offset - LINE * 0.5, offset + LINE * 0.5, Y_PAINT)
				at += (DASH + GAP) / TILE
		_add_pick_body(root, i)
	# The start line: two rows of black and white squares across the road.
	var start := track.space_span(0)
	var cell := ROAD_WIDTH / 8.0
	for row in 2:
		for col in 8:
			var a: float = start["from"] + row * cell / TILE
			_strip(dark if (row + col) % 2 == 0 else paint, start["piece"], a, a + cell / TILE,
				-half + col * cell, -half + (col + 1) * cell, Y_PAINT + 0.002)
	for material in _surfaces:
		var mesh := MeshInstance3D.new()
		mesh.mesh = (_surfaces[material] as SurfaceTool).commit()
		mesh.material_override = material
		root.add_child(mesh)
	_surfaces.clear()


## Adds a flat band to `material`'s mesh: from `a` to `b` along `piece` (map units), between
## `o0` and `o1` world units right of the centre, at height `y`.
func _strip(material: Material, piece: Dictionary, a: float, b: float, o0: float, o1: float, y: float) -> void:
	var st := _surface(material)
	var steps := _steps(piece, a, b)
	for k in steps:
		var t0 := lerpf(a, b, float(k) / steps)
		var t1 := lerpf(a, b, float(k + 1) / steps)
		var p00 := _road_point(piece, t0, o0, y)
		var p01 := _road_point(piece, t0, o1, y)
		var p10 := _road_point(piece, t1, o0, y)
		var p11 := _road_point(piece, t1, o1, y)
		for v in [p00, p10, p11, p00, p11, p01]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v.x, v.z))
			st.add_vertex(v)


## A vertical band along `piece` at `offset`, from height `y0` up to `y1` (a road or kerb side).
func _wall(material: Material, piece: Dictionary, a: float, b: float, offset: float, y0: float, y1: float) -> void:
	var st := _surface(material)
	var steps := _steps(piece, a, b)
	for k in steps:
		var t0 := lerpf(a, b, float(k) / steps)
		var t1 := lerpf(a, b, float(k + 1) / steps)
		var lo0 := _road_point(piece, t0, offset, y0)
		var lo1 := _road_point(piece, t1, offset, y0)
		var hi0 := _road_point(piece, t0, offset, y1)
		var hi1 := _road_point(piece, t1, offset, y1)
		var normal := (lo1 - lo0).cross(Vector3.UP).normalized() * -signf(offset)
		for v in [lo0, lo1, hi1, lo0, hi1, hi0]:
			st.set_normal(normal)
			st.set_uv(Vector2(v.x + v.z, v.y))
			st.add_vertex(v)


func _road_point(piece: Dictionary, along: float, offset: float, y: float) -> Vector3:
	return grid_to_world(Track.point_on(piece, along, offset / TILE)) + Vector3.UP * y


## How many straight bits a band along a piece needs to follow its curve smoothly.
func _steps(piece: Dictionary, a: float, b: float) -> int:
	if piece["kind"] == "straight":
		return 1
	return maxi(1, ceili(absf(b - a) / piece["radius"] / deg_to_rad(5.0)))


func _surface(material: Material) -> SurfaceTool:
	if not _surfaces.has(material):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces[material] = st
	return _surfaces[material]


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


## An invisible body over space `index`, so the mouse can pick it.
func _add_pick_body(root: Node3D, index: int) -> void:
	var span := track.space_span(index)
	var points := PackedVector3Array()
	var steps := 4
	for k in steps + 1:
		var along := lerpf(span["from"], span["to"], float(k) / steps)
		for offset in [-ROAD_WIDTH * 0.5, ROAD_WIDTH * 0.5]:
			for y in [0.0, 0.4]:
				points.append(_road_point(span["piece"], along, offset, y))
	var body := StaticBody3D.new()
	body.collision_layer = 1 << (SQUARE_PICK_LAYER - 1)
	body.collision_mask = 0
	body.set_meta("square", index)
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
	var clearance := (ROAD_WIDTH * 0.5 + SHOULDER) / TILE + 1.6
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
