class_name TumbleweedProp
extends RefCounted
## A tumbleweed rolling to and fro. "range" is how far it rolls each way, in squares.


static func build(entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var roll := Motion.make(Motion.Kind.ROLL_X, float(entry.get("range", 1.5)) * BoardView.TILE, 0.5)
	roll.position.y = 0.35
	root.add_child(roll)
	for i in 6:
		var ring := MeshKit.torus(roll, 0.28, 0.34, Vector3.ZERO, Palette.TUMBLEWEED)
		ring.material_override = MeshKit.mat(Palette.TUMBLEWEED, 0.95)
		ring.rotation = Vector3(rng.randf_range(0, TAU), rng.randf_range(0, TAU), rng.randf_range(0, TAU))
	return root
