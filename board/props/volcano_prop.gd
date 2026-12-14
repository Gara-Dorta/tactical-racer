class_name VolcanoProp
extends RefCounted
## A dormant volcano rising out of the sea, with a pale pumice peak. Place it well off the
## plateau. "size" scales it (default 1).


static func build(entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var s := float(entry.get("size", 1.0))
	var y := BoardView.BASE_LEVEL
	MeshKit.cylinder(root, 11.0 * s, 4.0 * s, Vector3(0, y + 2.0 * s, 0), Palette.VOLCANO_DARK, 0.95, 7.5 * s)
	MeshKit.cylinder(root, 7.5 * s, 5.0 * s, Vector3(0, y + 6.5 * s, 0), Palette.VOLCANO, 0.95, 3.2 * s)
	MeshKit.cylinder(root, 3.2 * s, 2.6 * s, Vector3(0, y + 10.3 * s, 0), Palette.PUMICE, 0.95, 1.2 * s)
	MeshKit.cylinder(root, 1.0 * s, 0.1, Vector3(0, y + 11.62 * s, 0), Palette.VOLCANO_DARK, 0.95)
	return root
