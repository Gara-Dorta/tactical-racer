class_name BoardView
extends Node3D
## Builds the circuit as a diorama from a Track: a plateau with cliffs (an island in the sea, a
## desert mesa, ... as the map's theme says), asphalt, kerbs, the coloured squares and the props.
## Also shows which squares a player can move to.
## Everything is generated from the map data, so a map builder only has to write the JSON.

const TILE := 2.0
const TILE_TOP := 0.15
const CLIFF_HEIGHT := 3.0
## Height of the sea or ground around the plateau.
const BASE_LEVEL := -CLIFF_HEIGHT
const ISLAND_MARGIN := 3.5 * TILE
const SQUARE_PICK_LAYER := 2
const SQUARE_COLORS := {
	Track.SquareColor.YELLOW: Palette.SQUARE_YELLOW,
	Track.SquareColor.RED: Palette.SQUARE_RED,
	Track.SquareColor.BLUE: Palette.SQUARE_BLUE,
}

var track: Track
var theme: BoardTheme
## Built props grouped by their map type, e.g. props_by_type["lighthouse"] = [Node3D].
var props_by_type := {}

var _center := Vector2.ZERO
var _lo := Vector2.ZERO
var _hi := Vector2.ZERO
var _markers: Array[Dictionary] = []
var _marker_root: Node3D
var _mat_option: StandardMaterial3D
var _mat_path: StandardMaterial3D


func build(p_track: Track) -> void:
	track = p_track
	theme = BoardTheme.named(track.theme)
	_lo = Vector2(track.cells[0])
	_hi = _lo
	for cell in track.cells:
		_lo = _lo.min(Vector2(cell))
		_hi = _hi.max(Vector2(cell))
	_center = (_lo + _hi) * 0.5
	var half := (_hi - _lo) * 0.5 * TILE + Vector2.ONE * (TILE * 0.5 + ISLAND_MARGIN)
	_build_island(half)
	_build_track()
	_build_props()
	_marker_root = Node3D.new()
	_marker_root.name = "MoveMarkers"
	add_child(_marker_root)
	_mat_option = _overlay_material(Palette.MOVE_OPTION)
	_mat_path = _overlay_material(Palette.MOVE_PATH)


## World position of a grid point (cell coordinates, fractions allowed), on the ground.
func grid_to_world(grid: Vector2) -> Vector3:
	return Vector3((grid.x - _center.x) * TILE, 0.0, (grid.y - _center.y) * TILE)


## Top surface centre of the square reached after `progress` squares.
func square_position(progress: int) -> Vector3:
	return grid_to_world(Vector2(track.cell_at(progress))) + Vector3.UP * TILE_TOP


## Direction of travel when leaving the square reached after `progress` squares.
func travel_direction(progress: int) -> Vector3:
	var d := track.cell_at(progress + 1) - track.cell_at(progress)
	return Vector3(d.x, 0, d.y)


## Rough size of the island, for framing the camera.
func extent() -> float:
	return (_hi - _lo).length() * TILE + ISLAND_MARGIN * 2.0


## Which track square (index) a physics hit belongs to, or -1.
static func square_of(collider: Object) -> int:
	if collider and collider.has_meta("square"):
		return collider.get_meta("square")
	return -1


## options: Array of {"square": int (track index), "steps": int, "cost": int}.
func show_options(options: Array) -> void:
	clear_options()
	for option in options:
		var pos := square_position(int(option["square"])) + Vector3.UP * 0.04
		var plate := MeshKit.box(_marker_root, Vector3(1.75, 0.04, 1.75), pos, Color.WHITE)
		plate.material_override = _mat_option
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
		_markers.append({"steps": int(option["steps"]), "plate": plate, "label": label})


## Highlights the path up to `steps` (0 for none).
func set_preview(steps: int) -> void:
	for m in _markers:
		var on: bool = m["steps"] <= steps
		(m["plate"] as MeshInstance3D).material_override = _mat_path if on else _mat_option
		(m["label"] as Label3D).modulate = Palette.SUN if m["steps"] == steps else Palette.WHITE


func clear_options() -> void:
	for child in _marker_root.get_children():
		child.queue_free()
	_markers.clear()


func _overlay_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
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


func _build_track() -> void:
	var root := Node3D.new()
	root.name = "Track"
	add_child(root)
	var on_track := {}
	for cell in track.cells:
		on_track[cell] = true
	for i in track.size():
		var cell := track.cells[i]
		var ground := grid_to_world(Vector2(cell))
		MeshKit.box(root, Vector3(TILE, 0.1, TILE), ground, Palette.ASPHALT, 0.95)
		_build_kerbs(root, cell, ground, on_track, i)
		if i == 0:
			_build_start_square(root, ground)
		else:
			MeshKit.box(root, Vector3(1.7, 0.1, 1.7), ground + Vector3(0, 0.1, 0), SQUARE_COLORS[track.colors[i]], 0.55)
		_add_pick_body(root, i, ground)


## Red and white kerbs on every edge of a square that does not continue into another square.
func _build_kerbs(root: Node3D, cell: Vector2i, ground: Vector3, on_track: Dictionary, index: int) -> void:
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if on_track.has(cell + dir):
			continue
		var normal := Vector3(dir.x, 0, dir.y)
		var along := Vector3(absf(normal.z), 0, absf(normal.x))
		for half in 2:
			var color := Palette.KERB_RED if (index + half) % 2 == 0 else Palette.KERB_WHITE
			var pos := ground + normal * (TILE * 0.5 + 0.12) + along * (half - 0.5) * TILE * 0.5 + Vector3.UP * 0.04
			var size := along * (TILE * 0.5) + Vector3(absf(normal.x), 0, absf(normal.z)) * 0.24 + Vector3.UP * 0.08
			MeshKit.box(root, size, pos, color, 0.6)


func _build_start_square(root: Node3D, ground: Vector3) -> void:
	for i in 4:
		var col := i % 2
		var row := 0 if i < 2 else 1
		var color := Palette.CHARCOAL if col == row else Palette.WHITE
		var offset := Vector3(col - 0.5, 0, row - 0.5) * 0.85
		MeshKit.box(root, Vector3(0.85, 0.1, 0.85), ground + offset + Vector3(0, 0.1, 0), color, 0.5)


func _add_pick_body(root: Node3D, index: int, ground: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1 << (SQUARE_PICK_LAYER - 1)
	body.collision_mask = 0
	body.position = ground + Vector3(0, 0.1, 0)
	body.set_meta("square", index)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(TILE, 0.4, TILE)
	shape.shape = box
	body.add_child(shape)
	root.add_child(body)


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
