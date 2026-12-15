class_name DieView
extends SubViewportContainer
## A physical die for the HUD: a small 3D die on its own little table, seen from above at an
## angle. roll() tosses it in, tumbling and bouncing, until it settles with the value on top.
## While `clickable` it hovers gently, the cursor turns to a hand, and a click emits `pressed`.

signal pressed

## Edge length of the die, and the radius of its rounded edges.
const SIZE := 1.0
const ROUND := 0.14
## How long a roll tumbles, in seconds.
const ROLL_TIME := 0.85

## The outward face normal of each value, in the die's own space. Opposite faces add up to 7.
const NORMALS := {1: Vector3.UP, 6: Vector3.DOWN, 2: Vector3.BACK, 5: Vector3.FORWARD,
	3: Vector3.RIGHT, 4: Vector3.LEFT}
## Pip spots per value on a face, in face coordinates (-1..1).
const PIPS := {
	1: [Vector2(0, 0)],
	2: [Vector2(-1, -1), Vector2(1, 1)],
	3: [Vector2(-1, -1), Vector2(0, 0), Vector2(1, 1)],
	4: [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)],
	5: [Vector2(-1, -1), Vector2(1, -1), Vector2(0, 0), Vector2(-1, 1), Vector2(1, 1)],
	6: [Vector2(-1, -1), Vector2(-1, 0), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1)],
}

## The value on top (0: none yet).
var value := 0
var clickable := false:
	set(v):
		clickable = v
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if v else Control.CURSOR_ARROW
var rolling := false

var _viewport: SubViewport
var _die: Node3D
var _body_material: StandardMaterial3D
var _pip_material: StandardMaterial3D
var _rest := Basis.IDENTITY
var _time := 0.0
var _hover := false


func _init(pixels := 84.0) -> void:
	custom_minimum_size = Vector2(pixels, pixels)
	stretch = true
	var viewport := SubViewport.new()
	_viewport = viewport
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	add_child(viewport)
	var camera := Camera3D.new()
	camera.fov = 27.0
	var eye := Vector3(0, 4.2, 1.4)
	camera.transform = Transform3D(Basis.looking_at(Vector3(0, 0.45, 0) - eye), eye)
	camera.environment = _environment()
	viewport.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 35, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.1
	viewport.add_child(sun)
	# The table: invisible, it only catches the die's shadow.
	var table := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6, 6)
	table.mesh = plane
	var catcher := StandardMaterial3D.new()
	catcher.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	catcher.shadow_to_opacity = true
	catcher.albedo_color = Color(Palette.INK, 0.55)
	table.material_override = catcher
	viewport.add_child(table)
	_die = Node3D.new()
	viewport.add_child(_die)
	_build_die()
	_rest = _rest_basis(5)
	_place(_rest, 0.0, 0.0)
	mouse_entered.connect(func() -> void: _hover = true)
	mouse_exited.connect(func() -> void: _hover = false)


func _environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Palette.WHITE
	env.ambient_light_energy = 0.55
	return env


## The die: a rounded white cube (three slabs, twelve edge rods, eight corner balls), pips sunk
## in each face.
func _build_die() -> void:
	_body_material = MeshKit.mat(Palette.DICE_FACE, 0.35).duplicate()  # its own: tint() changes it
	var inner := SIZE - 2.0 * ROUND
	for size in [Vector3(SIZE, inner, inner), Vector3(inner, SIZE, inner), Vector3(inner, inner, SIZE)]:
		var slab := BoxMesh.new()
		slab.size = size
		_part(slab, Vector3.ZERO, Basis.IDENTITY)
	var h := inner * 0.5
	var rod := CylinderMesh.new()
	rod.top_radius = ROUND
	rod.bottom_radius = ROUND
	rod.height = inner
	rod.radial_segments = 12
	rod.rings = 1
	var ball := SphereMesh.new()
	ball.radius = ROUND
	ball.height = ROUND * 2.0
	ball.radial_segments = 12
	ball.rings = 6
	for a in [-h, h]:
		for b in [-h, h]:
			_part(rod, Vector3(0, a, b), Basis(Vector3.BACK, PI * 0.5))  # along x
			_part(rod, Vector3(a, 0, b), Basis.IDENTITY)                 # along y
			_part(rod, Vector3(a, b, 0), Basis(Vector3.RIGHT, PI * 0.5))  # along z
			for c in [-h, h]:
				_part(ball, Vector3(a, b, c), Basis.IDENTITY)
	var pip := CylinderMesh.new()
	pip.top_radius = 0.085
	pip.bottom_radius = 0.085
	pip.height = 0.02
	pip.radial_segments = 16
	pip.rings = 1
	_pip_material = MeshKit.mat(Palette.DICE_PIP, 0.5).duplicate()
	for face: int in NORMALS:
		var normal: Vector3 = NORMALS[face]
		var turn := _basis_from_up(normal)
		for spot: Vector2 in PIPS[face]:
			var at := turn * Vector3(spot.x * 0.24, SIZE * 0.5 + 0.002, spot.y * 0.24)
			var mesh := MeshInstance3D.new()
			mesh.mesh = pip
			mesh.material_override = _pip_material
			mesh.transform = Transform3D(turn, at)
			_die.add_child(mesh)


func _part(mesh: Mesh, at: Vector3, basis: Basis) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _body_material
	instance.transform = Transform3D(basis, at)
	_die.add_child(instance)


## A rotation that takes +Y to `normal`.
static func _basis_from_up(normal: Vector3) -> Basis:
	if normal.is_equal_approx(Vector3.UP):
		return Basis.IDENTITY
	if normal.is_equal_approx(Vector3.DOWN):
		return Basis(Vector3.RIGHT, PI)
	return Basis(Quaternion(Vector3.UP, normal))


## The die at rest with `face` on top, turned a little about the vertical so it looks tossed.
static func _rest_basis(face: int) -> Basis:
	var yaw := Basis(Vector3.UP, randf_range(-0.5, 0.5) + PI * 0.25)
	return yaw * _basis_from_up(NORMALS[face]).inverse()


## Puts the die at `basis`, lifted `height` and shifted `slide` sideways.
func _place(basis: Basis, height: float, slide: float) -> void:
	_die.transform = Transform3D(basis, Vector3(slide, SIZE * 0.5 + height, 0))
	_redraw()


## Renders the die's little scene again on the next frame. It is only rendered when something
## in it changes: a still die costs nothing.
func _redraw() -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _viewport:
		_redraw()


## Shows `face` on top at once (0: leaves the die as it is).
func show_value(face: int) -> void:
	if face < 1 or face == value or rolling:
		return
	value = face
	_rest = _rest_basis(face)
	_place(_rest, 0.0, 0.0)


## Tosses the die: it drops in from the side, tumbling and bouncing, and settles on `face`.
func roll(face: int) -> void:
	rolling = true
	value = face
	_rest = _rest_basis(face)
	var axis := Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)).normalized()
	var turns := randf_range(2.0, 2.8) * TAU
	var from_x := -0.5 if randf() < 0.5 else 0.5
	# A tween runs in game time: scaled by Engine.time_scale, and stopped while paused.
	# It clatters from its first bounce (see _bounce).
	Audio.play_after(&"dice_land", 0.3 * ROLL_TIME)
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		var spin := Basis(axis, turns * pow(1.0 - t, 3.0))
		_place(spin * _rest, _bounce(t) * 1.2, from_x * pow(1.0 - t, 2.0))
		, 0.0, 1.0, ROLL_TIME)
	await tween.finished
	rolling = false
	_time = 0.0


## Height (0..1) of a dropped die over the roll: a fall, then two smaller hops.
static func _bounce(t: float) -> float:
	if t < 0.3:
		return 1.0 - pow(t / 0.3, 2.0)
	if t < 0.62:
		var u := (t - 0.3) / 0.32
		return 0.32 * (1.0 - pow(2.0 * u - 1.0, 2.0))
	if t < 0.82:
		var u := (t - 0.62) / 0.2
		return 0.09 * (1.0 - pow(2.0 * u - 1.0, 2.0))
	return 0.0


## A small hop in place, landing on the same face (a roll held from an earlier turn).
func hop() -> void:
	rolling = true
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		_place(Basis(Vector3.UP, sin(t * PI) * 0.6) * _rest, 0.7 * sin(t * PI), 0.0)
		, 0.0, 1.0, 0.4)
	await tween.finished
	rolling = false


## The colour of the die's body (Palette.DICE_FACE by default; red or green for a check
## result, with white pips).
func tint(color: Color) -> void:
	_body_material.albedo_color = color
	_pip_material.albedo_color = Palette.DICE_PIP if color == Palette.DICE_FACE else Palette.WHITE
	_redraw()


## While it can be clicked, the die bobs and rocks gently, more so under the mouse.
func _process(delta: float) -> void:
	if rolling:
		return
	if not clickable:
		if _time != 0.0:
			_time = 0.0
			_place(_rest, 0.0, 0.0)
		return
	_time += delta
	var lift := (0.18 if _hover else 0.08) * (0.5 + 0.5 * sin(_time * 4.0))
	var rock := Basis(Vector3(1, 0, 1).normalized(), (0.12 if _hover else 0.05) * sin(_time * 3.0))
	_place(rock * _rest, lift, 0.0)


func _gui_input(event: InputEvent) -> void:
	if clickable and not rolling and event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		pressed.emit()
