class_name TumbleweedProp
extends RefCounted
## A tumbleweed rolling to and fro. "range" is how far it rolls each way, in squares.


static func build(entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var roll := Motion.make(Motion.Kind.ROLL_X, float(entry.get("range", 1.5)) * BoardView.TILE, 0.5)
	roll.position.y = 0.35
	root.add_child(roll)
	var first := MeshKit.torus(roll, 0.28, 0.34, Vector3.ZERO, Palette.TUMBLEWEED, 0.95, 0.0)
	var mesh := first.mesh as TorusMesh
	mesh.rings = 24  # Thin twigs: a light mesh is plenty, and the six rings share it.
	mesh.ring_segments = 6
	for i in 6:
		var ring := first if i == 0 else first.duplicate() as MeshInstance3D
		if i > 0:
			roll.add_child(ring)
		ring.rotation = Vector3(rng.randf_range(0, TAU), rng.randf_range(0, TAU), rng.randf_range(0, TAU))
	return root
