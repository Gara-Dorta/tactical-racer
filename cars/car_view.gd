class_name CarView
extends Node3D
## A toy F1 car with an oversized bobblehead helmet on a spring.
## It hops square to square, squashes on landing and puffs smoke for each cl of petrol burned.

const HOP_TIME := 0.26
const HOP_HEIGHT := 0.55
const CAR_SCALE := 0.86

var _body: Node3D
var _bobble: Node3D
var _wobble := Vector2.ZERO
var _wobble_velocity := Vector2.ZERO


func build(color: Color, helmet_color: Color) -> void:
	_body = Node3D.new()
	_body.scale = Vector3.ONE * CAR_SCALE
	add_child(_body)
	var dark := color.darkened(0.35)
	var ink := Palette.CHARCOAL
	var b := _body
	# Forward is -Z.
	MeshKit.box(b, Vector3(0.36, 0.06, 1.2), Vector3(0, 0.1, 0), ink, 0.7)
	MeshKit.box(b, Vector3(0.24, 0.15, 1.0), Vector3(0, 0.2, -0.05), color, 0.3)
	MeshKit.box(b, Vector3(0.13, 0.09, 0.4), Vector3(0, 0.16, -0.68), color, 0.3)
	MeshKit.box(b, Vector3(0.46, 0.14, 0.44), Vector3(0, 0.19, 0.12), color, 0.3)
	MeshKit.box(b, Vector3(0.2, 0.17, 0.36), Vector3(0, 0.3, 0.28), dark, 0.3)
	MeshKit.box(b, Vector3(0.05, 0.01, 0.95), Vector3(0, 0.28, -0.1), Palette.WHITE, 0.4)
	MeshKit.box(b, Vector3(0.15, 0.06, 0.24), Vector3(0, 0.29, -0.12), ink, 0.3)
	# Wings.
	MeshKit.box(b, Vector3(0.66, 0.03, 0.15), Vector3(0, 0.07, -0.82), dark, 0.4)
	for x in [-0.33, 0.33]:
		MeshKit.box(b, Vector3(0.02, 0.1, 0.18), Vector3(x, 0.1, -0.82), ink)
		MeshKit.box(b, Vector3(0.02, 0.22, 0.2), Vector3(x * 0.85, 0.4, 0.56), ink)
	MeshKit.box(b, Vector3(0.58, 0.05, 0.16), Vector3(0, 0.5, 0.56), color, 0.3)
	for x in [-0.08, 0.08]:
		MeshKit.box(b, Vector3(0.03, 0.2, 0.04), Vector3(x, 0.38, 0.56), ink)
	# Wheels: slicks with grey rims.
	for w in [[0.28, -0.42, 0.13, 0.12], [-0.28, -0.42, 0.13, 0.12], [0.29, 0.38, 0.155, 0.16], [-0.29, 0.38, 0.155, 0.16]]:
		var tyre := MeshKit.cylinder(b, w[2], w[3], Vector3(w[0], w[2], w[1]), Palette.TYRE, 0.9)
		tyre.rotation.z = PI * 0.5
		var rim := MeshKit.cylinder(b, w[2] * 0.5, w[3] + 0.01, Vector3(w[0], w[2], w[1]), Palette.RIM, 0.3)
		rim.rotation.z = PI * 0.5
	# The bobblehead: spring, then a big helmet with a visor facing forward.
	_bobble = Node3D.new()
	_bobble.position = Vector3(0, 0.3, -0.12)
	b.add_child(_bobble)
	for i in 4:
		MeshKit.torus(_bobble, 0.025, 0.06, Vector3(0, 0.03 + i * 0.05, 0), Palette.RIM)
	MeshKit.sphere(_bobble, 0.26, Vector3(0, 0.42, 0), helmet_color, 0.25)
	MeshKit.box(_bobble, Vector3(0.34, 0.12, 0.14), Vector3(0, 0.44, -0.18), ink, 0.1)
	MeshKit.sphere(_bobble, 0.05, Vector3(-0.08, 0.6, -0.12), Palette.WHITE, 0.1)


## Places the car on `position_` facing `direction` without animating.
func place(position_: Vector3, direction: Vector3) -> void:
	position = position_
	rotation.y = _yaw_of(direction)


## Hops through each point in turn. smoke[i] is the petrol burned on that hop (one puff per cl).
func hop_along(points: Array[Vector3], directions: Array[Vector3], smoke: Array[int]) -> void:
	for i in points.size():
		var start := position
		var target := points[i]
		var face := target - start
		face.y = 0.0
		var from_yaw := rotation.y
		var to_yaw := _yaw_of(face) if face.length() > 0.01 else rotation.y
		_kick(Vector2(-1.2, 0.0))
		var tween := create_tween()
		tween.tween_method(_hop_step.bind(start, target, from_yaw, to_yaw), 0.0, 1.0, HOP_TIME) \
			.set_trans(Tween.TRANS_SINE)
		await tween.finished
		_land()
		for puff in smoke[i]:
			_puff(puff)
	if not directions.is_empty():
		var turn := create_tween()
		turn.tween_property(self, "rotation:y", _near_angle(_yaw_of(directions[-1])), 0.18)
		await turn.finished


func _hop_step(t: float, start: Vector3, target: Vector3, from_yaw: float, to_yaw: float) -> void:
	position = start.lerp(target, t) + Vector3.UP * (4.0 * HOP_HEIGHT * t * (1.0 - t))
	rotation.y = lerp_angle(from_yaw, to_yaw, minf(t * 2.0, 1.0))


func _process(delta: float) -> void:
	if _bobble == null:
		return
	# A damped spring keeps the helmet wobbling after every hop. It is stepped in slices of at
	# most 1/60 s: one big step (a slow frame, or a sped-up test) would make it blow up.
	var steps := ceili(delta * 60.0)
	var dt := delta / maxi(steps, 1)
	for i in steps:
		_wobble_velocity += (-_wobble * 90.0 - _wobble_velocity * 7.0) * dt
		_wobble += _wobble_velocity * dt
	_bobble.rotation = Vector3(_wobble.x, 0.0, _wobble.y)


func _kick(impulse: Vector2) -> void:
	_wobble_velocity += impulse * 6.0


func _land() -> void:
	_kick(Vector2(1.8, randf_range(-1.2, 1.2)))
	var squash := create_tween()
	squash.tween_property(_body, "scale", Vector3(1.12, 0.8, 1.12) * CAR_SCALE, 0.06)
	squash.tween_property(_body, "scale", Vector3.ONE * CAR_SCALE, 0.14).set_trans(Tween.TRANS_BACK)


func _puff(index: int) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Palette.SMOKE
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mesh := SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	var puff := MeshInstance3D.new()
	puff.mesh = mesh
	puff.material_override = m
	get_parent().add_child(puff)
	puff.global_position = to_global(Vector3(0.15 * (index % 2 - 0.5), 0.3, 0.6))
	var tween := puff.create_tween().set_parallel()
	tween.tween_property(puff, "global_position", puff.global_position + Vector3(0, 0.9 + 0.2 * index, 0), 0.9)
	tween.tween_property(puff, "scale", Vector3.ONE * 2.4, 0.9)
	tween.tween_property(m, "albedo_color:a", 0.0, 0.9)
	tween.chain().tween_callback(puff.queue_free)


func _yaw_of(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)


func _near_angle(target: float) -> float:
	return rotation.y + wrapf(target - rotation.y, -PI, PI)
