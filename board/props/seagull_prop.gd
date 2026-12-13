class_name SeagullProp
extends RefCounted
## A seagull circling high above its spot. "radius" is in squares, "height" in world units.


static func build(entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var orbit := Motion.make(Motion.Kind.SPIN_Y, 0.0, 0.25)
	orbit.position.y = float(entry.get("height", 7.0))
	root.add_child(orbit)
	var gull := Node3D.new()
	gull.position = Vector3(float(entry.get("radius", 7.0)) * BoardView.TILE, 0, 0)
	gull.rotation.y = PI
	orbit.add_child(gull)
	MeshKit.sphere(gull, 0.15, Vector3.ZERO, Palette.WHITE)
	for side in [-1.0, 1.0]:
		var wing := MeshKit.box(gull, Vector3(0.7, 0.04, 0.25), Vector3(side * 0.38, 0.12, 0), Palette.WHITE)
		wing.rotation.z = side * 0.35
	MeshKit.box(gull, Vector3(0.06, 0.06, 0.16), Vector3(0, 0, 0.2), Palette.GULL_BEAK)
	return root
