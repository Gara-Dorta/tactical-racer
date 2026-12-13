class_name BoardView
extends Node3D
## Builds the circuit as an island diorama: sea, cliffs, grass, asphalt, kerbs, the coloured
## squares and the map's props. Also shows which squares the current player can move to.

const TILE := 2.0
const TILE_TOP := 0.15
const SQUARE_COLORS := {
	Track.SquareColor.YELLOW: Color("f2c230"),
	Track.SquareColor.RED: Color("d9483b"),
	Track.SquareColor.BLUE: Color("2f78d6"),
}
const ISLAND_MARGIN := 3.5 * TILE
const CLIFF_HEIGHT := 3.0
const SQUARE_PICK_LAYER := 2

var track: Track
var _center := Vector2.ZERO
var _markers: Array[Dictionary] = []
var _marker_root: Node3D
var _mat_option: StandardMaterial3D
var _mat_path: StandardMaterial3D
var _flag: Node3D
var _duck: Node3D
var _gull_pivot: Node3D
var _time := 0.0


func build(p_track: Track) -> void:
	track = p_track
	var lo := Vector2(track.cells[0])
	var hi := lo
	for cell in track.cells:
		lo = lo.min(Vector2(cell))
		hi = hi.max(Vector2(cell))
	_center = (lo + hi) * 0.5
	var half := (hi - lo) * 0.5 * TILE + Vector2(TILE, TILE) * 0.5 + Vector2(ISLAND_MARGIN, ISLAND_MARGIN)
	_build_island(half)
	_build_track()
	_build_props()
	_marker_root = Node3D.new()
	add_child(_marker_root)
	_mat_option = _overlay_material(Color(1, 1, 1, 0.7))
	_mat_path = _overlay_material(Color(1.0, 0.55, 0.1, 0.9))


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


## Approximate size of the island, for framing the camera.
func extent() -> float:
	var lo := Vector2(track.cells[0])
	var hi := lo
	for cell in track.cells:
		lo = lo.min(Vector2(cell))
		hi = hi.max(Vector2(cell))
	return (hi - lo).length() * TILE + ISLAND_MARGIN * 2.0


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
		label.font_size = 34
		label.outline_size = 14
		label.render_priority = 10
		label.outline_render_priority = 9
		label.modulate = Color.WHITE
		label.outline_modulate = Color("2b2118")
		label.position = pos + Vector3.UP * 0.6
		_marker_root.add_child(label)
		_markers.append({"steps": int(option["steps"]), "plate": plate, "label": label})


## Highlights the path up to `steps` (0 for none).
func set_preview(steps: int) -> void:
	for m in _markers:
		var on: bool = m["steps"] <= steps
		(m["plate"] as MeshInstance3D).material_override = _mat_path if on else _mat_option
		(m["label"] as Label3D).modulate = Color("ffd23f") if m["steps"] == steps else Color.WHITE


func clear_options() -> void:
	for child in _marker_root.get_children():
		child.queue_free()
	_markers.clear()


func _process(delta: float) -> void:
	_time += delta
	if _flag:
		_flag.rotation.z = sin(_time * 5.0) * 0.45
	if _duck:
		_duck.position.y = -CLIFF_HEIGHT + 0.05 + sin(_time * 1.6) * 0.06
		_duck.rotation.z = sin(_time * 1.1) * 0.08
	if _gull_pivot:
		_gull_pivot.rotation.y = _time * 0.25


func _overlay_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _build_island(half: Vector2) -> void:
	var sea_level := -CLIFF_HEIGHT
	var sea := MeshKit.box(self, Vector3(600, 0.1, 600), Vector3(0, sea_level - 0.05, 0), Color("2c86a8"), 0.15)
	sea.material_override = MeshKit.mat(Color("2c86a8"), 0.12, 0.05)
	MeshKit.box(self, Vector3(half.x * 2 + 14, 0.1, half.y * 2 + 14), Vector3(0, sea_level + 0.0, 0), Color("4fb3cc"), 0.15)
	MeshKit.box(self, Vector3(half.x * 2 + 2.4, 0.1, half.y * 2 + 2.4), Vector3(0, sea_level + 0.02, 0), Color("e6f4f7"), 0.5)
	# Cliff with a darker band of rock half way down, then sand and grass on top.
	MeshKit.box(self, Vector3(half.x * 2 + 0.8, CLIFF_HEIGHT, half.y * 2 + 0.8), Vector3(0, -CLIFF_HEIGHT * 0.5 - 0.1, 0), Color("9a7552"), 0.95)
	MeshKit.box(self, Vector3(half.x * 2 + 0.9, 0.35, half.y * 2 + 0.9), Vector3(0, -CLIFF_HEIGHT * 0.55, 0), Color("6e523a"), 0.95)
	MeshKit.box(self, Vector3(half.x * 2 + 0.8, 0.2, half.y * 2 + 0.8), Vector3(0, -0.12, 0), Color("e9d29a"), 0.9)
	MeshKit.box(self, Vector3(half.x * 2 - 0.6, 0.2, half.y * 2 - 0.6), Vector3(0, -0.1, 0), Color("76b453"), 0.95)


func _build_track() -> void:
	var on_track := {}
	for cell in track.cells:
		on_track[cell] = true
	var asphalt := Color("4a4d52")
	for i in track.size():
		var cell := track.cells[i]
		var ground := grid_to_world(Vector2(cell))
		MeshKit.box(self, Vector3(TILE, 0.1, TILE), ground + Vector3(0, 0.0, 0), asphalt, 0.95)
		_build_kerbs(cell, ground, on_track, i)
		if i == 0:
			_build_start_square(ground)
		else:
			var color: Color = SQUARE_COLORS[track.colors[i]]
			MeshKit.box(self, Vector3(1.7, 0.1, 1.7), ground + Vector3(0, 0.1, 0), color, 0.55)
		_add_pick_body(i, ground)


func _build_kerbs(cell: Vector2i, ground: Vector3, on_track: Dictionary, index: int) -> void:
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if on_track.has(cell + dir):
			continue
		var normal := Vector3(dir.x, 0, dir.y)
		var along := Vector3(absf(normal.z), 0, absf(normal.x))
		for half in 2:
			var color := Color("d63a2f") if (index + half) % 2 == 0 else Color.WHITE
			var pos := ground + normal * (TILE * 0.5 + 0.12) + along * (half - 0.5) * TILE * 0.5 + Vector3.UP * 0.04
			var size := along * (TILE * 0.5) + Vector3(absf(normal.x), 0, absf(normal.z)) * 0.24 + Vector3.UP * 0.08
			MeshKit.box(self, size, pos, color, 0.6)


func _build_start_square(ground: Vector3) -> void:
	for i in 4:
		var color := Color("1d1d1d") if i == 0 or i == 3 else Color.WHITE
		var offset := Vector3((i % 2) - 0.5, 0, (i / 2) - 0.5) * 0.85
		MeshKit.box(self, Vector3(0.85, 0.1, 0.85), ground + offset + Vector3(0, 0.1, 0), color, 0.5)


func _add_pick_body(index: int, ground: Vector3) -> void:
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
	add_child(body)


func _build_props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(track.name)
	for entry in track.props:
		var prop := Scenery.build(entry, rng)
		if prop == null:
			continue
		prop.position = grid_to_world(Vector2(float(entry.get("x", 0)), float(entry.get("z", 0))))
		prop.rotation.y = deg_to_rad(float(entry.get("rot", rng.randf_range(0, 360))))
		add_child(prop)
		if entry.get("type") == "crab_marshal":
			_flag = prop.get_node("Flag")
	var corner := grid_to_world(Vector2(track.cells[0])) + Vector3(-9, 0, 14)
	_duck = Scenery.rubber_duck()
	_duck.position = Vector3(corner.x - 6, -CLIFF_HEIGHT, corner.z + 4)
	_duck.rotation.y = 0.6
	add_child(_duck)
	_gull_pivot = Node3D.new()
	_gull_pivot.position = Vector3(0, 7, 0)
	add_child(_gull_pivot)
	var gull := Scenery.seagull()
	gull.position = Vector3(14, 0, 0)
	gull.rotation.y = PI
	_gull_pivot.add_child(gull)
