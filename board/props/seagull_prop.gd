class_name SeagullProp
extends RefCounted
## A bird circling high above its spot. "radius" is in squares, "height" in world units.
## "variant": "vulture" makes it a dark vulture with a pink head, for the desert.


static func build(entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var orbit := Motion.make(Motion.Kind.SPIN_Y, 0.0, 0.25)
	orbit.position.y = float(entry.get("height", 7.0))
	root.add_child(orbit)
	var gull := Node3D.new()
	gull.position = Vector3(float(entry.get("radius", 7.0)) * BoardView.TILE, 0, 0)
	gull.rotation.y = PI
	orbit.add_child(gull)
	var vulture: bool = entry.get("variant", "") == "vulture"
	var feathers := Palette.VULTURE if vulture else Palette.WHITE
	var span := 1.3 if vulture else 1.0
	MeshKit.sphere(gull, 0.15 * span, Vector3.ZERO, feathers)
	for side in [-1.0, 1.0]:
		var wing := MeshKit.box(gull, Vector3(0.7, 0.04, 0.25) * span, Vector3(side * 0.38 * span, 0.12, 0), feathers)
		wing.rotation.z = side * 0.35
	if vulture:
		MeshKit.sphere(gull, 0.11, Vector3(0, 0.05, 0.24), Palette.VULTURE_HEAD)
	MeshKit.box(gull, Vector3(0.06, 0.06, 0.16), Vector3(0, 0, 0.2 + (0.14 if vulture else 0.0)), Palette.GULL_BEAK)
	return root
