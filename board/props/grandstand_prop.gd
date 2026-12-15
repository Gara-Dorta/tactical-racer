class_name GrandstandProp
extends RefCounted
## Two rows of seats full of fans under a red roof. "length" is in squares.

static var _fan_mesh := _make_fan_mesh()


static func build(entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var w := float(entry.get("length", 4)) * BoardView.TILE
	MeshKit.box(root, Vector3(w, 0.5, 0.8), Vector3(0, 0.25, 0.4), Palette.CONCRETE)
	MeshKit.box(root, Vector3(w, 1.0, 0.8), Vector3(0, 0.5, -0.4), Palette.CONCRETE)
	var crowd := Crowd.new()
	crowd.name = "Crowd"
	root.add_child(crowd)
	for row in [[0.5, 0.4], [1.0, -0.4]]:
		var x := -w * 0.5 + 0.2
		while x < w * 0.5 - 0.1:
			var color: Color = Palette.CROWD[rng.randi() % Palette.CROWD.size()]
			crowd.add_fan(Vector3(x + rng.randf_range(-0.04, 0.04), row[0] + 0.12, row[1]), color, rng)
			x += 0.26
	MeshKit.box(root, Vector3(w + 0.3, 0.08, 1.2), Vector3(0, 1.9, -0.25), Palette.KERB_RED)
	for x in [-w * 0.5, 0.0, w * 0.5]:
		MeshKit.box(root, Vector3(0.08, 0.9, 0.08), Vector3(x, 1.45, -0.75), Palette.OFF_WHITE)
	return root


static func _make_fan_mesh() -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = 0.11
	mesh.height = 0.22
	return mesh


## The fans in a grandstand, each bobbing and swaying in its own rhythm, all of them moved by
## this one node. excite() gets them jumping harder and faster for a while.
class Crowd extends Node3D:
	var _fans: Array[MeshInstance3D] = []
	var _base: PackedVector3Array = []
	var _amplitude: PackedFloat32Array = []
	var _speed: PackedFloat32Array = []
	var _phase: PackedFloat32Array = []
	var _excited_time := 0.0
	var _excited_intensity := 0.0

	func add_fan(at: Vector3, color: Color, rng: RandomNumberGenerator) -> void:
		var fan := MeshInstance3D.new()
		fan.mesh = GrandstandProp._fan_mesh
		fan.material_override = MeshKit.mat(color, 0.6)
		fan.position = at
		add_child(fan)
		_fans.append(fan)
		_base.append(at)
		_amplitude.append(rng.randf_range(0.045, 0.075))
		_speed.append(rng.randf_range(3.0, 4.5))
		_phase.append(rng.randf_range(0.0, TAU))

	## Cheers for `duration` seconds, `intensity` times more wildly.
	func excite(duration := 0.9, intensity := 1.0) -> void:
		_excited_time = maxf(_excited_time, duration)
		_excited_intensity = maxf(_excited_intensity, intensity)

	func _process(delta: float) -> void:
		_excited_time = maxf(_excited_time - delta, 0.0)
		if _excited_time <= 0.0:
			_excited_intensity = 0.0
		var multiplier := 1.0 + 1.4 * _excited_intensity
		for i in _fans.size():
			_phase[i] += delta * _speed[i] * multiplier
			var swing := _amplitude[i] * multiplier
			_fans[i].position.y = _base[i].y + sin(_phase[i]) * swing
			_fans[i].rotation.z = sin(_phase[i] * 0.7) * swing
