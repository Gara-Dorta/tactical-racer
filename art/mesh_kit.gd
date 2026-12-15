class_name MeshKit
extends RefCounted
## Small helpers to build the toy-like scenery from primitive meshes, with shared materials.

static var _materials := {}


static func mat(color: Color, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f" % [color.to_html(), roughness, metallic]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = roughness
		m.metallic = metallic
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materials[key] = m
	return _materials[key]


static func glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


## Text floating over the board, always facing the camera at the same size on screen and drawn
## over everything; `priority` orders labels that overlap.
static func billboard_label(text: String, font_size: int, color: Color, priority := 10) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0015
	label.font = UiTheme.LABEL_FONT
	label.font_size = font_size
	label.outline_size = roundi(font_size * 0.2)
	label.render_priority = priority
	label.outline_render_priority = priority - 1
	label.modulate = color
	label.outline_modulate = Palette.INK
	return label


## A word that pops up at `at` under `parent` (after `delay` seconds) and floats away.
static func pop_word(parent: Node, at: Vector3, text: String, color: Color, delay := 0.0, size := 40) -> void:
	var label := billboard_label(text, size, color, 11)
	label.scale = Vector3.ZERO
	label.rotation.z = randf_range(-0.25, 0.25)
	parent.add_child(label)
	label.global_position = at
	var tween := label.create_tween()
	tween.tween_interval(delay)
	tween.tween_property(label, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.set_parallel()
	tween.tween_property(label, "global_position", label.global_position + Vector3.UP * 0.9, 1.0).set_delay(0.25)
	tween.tween_property(label, "modulate:a", 0.0, 0.4).set_delay(0.85)
	tween.tween_property(label, "outline_modulate:a", 0.0, 0.4).set_delay(0.85)
	tween.chain().tween_callback(label.queue_free)


## The yaw (rotation about y) that turns a node's forward (-z) to point along `direction`.
static func yaw_of(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)


static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = material
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, roughness := 0.8) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add(parent, mesh, pos, mat(color, roughness))


## A vertical cylinder; top_radius 0 makes a cone.
static func cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color,
		roughness := 0.8, top_radius := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = 24
	return _add(parent, mesh, pos, mat(color, roughness))


static func sphere(parent: Node3D, radius: float, pos: Vector3, color: Color, roughness := 0.6) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	return _add(parent, mesh, pos, mat(color, roughness))


static func torus(parent: Node3D, inner: float, outer: float, pos: Vector3, color: Color,
		roughness := 0.4, metallic := 0.6) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	return _add(parent, mesh, pos, mat(color, roughness, metallic))


## A 2x2 chequered flag face (dark top-left), each cell `cell` wide, centred on `centre`.
## The cells are thin boxes facing +z.
static func chequer(parent: Node3D, cell: Vector2, centre: Vector3, dark := Palette.INK,
		light := Palette.WHITE) -> void:
	for col in 2:
		for row in 2:
			var offset := Vector3((col - 0.5) * cell.x, (0.5 - row) * cell.y, 0)
			box(parent, Vector3(cell.x, cell.y, 0.02), centre + offset, dark if col == row else light)


## A marshal's chequered flag on a pole, swinging to and fro about `at` (the marshal's hand).
## The pole's middle is at (`pole_x`, `pole_y`). Returns the swinging node, for the arm.
static func waving_flag(parent: Node3D, at: Vector3, pole_x := 0.0, pole_y := 0.5) -> Node3D:
	var flag := Motion.make(Motion.Kind.SWING_Z, 0.45, 5.0)
	flag.position = at
	parent.add_child(flag)
	cylinder(flag, 0.02, 1.0, Vector3(pole_x, pole_y, 0), Palette.INK)
	chequer(flag, Vector2(0.2, 0.16), Vector3(pole_x + 0.22, pole_y + 0.32, 0))
	return flag
