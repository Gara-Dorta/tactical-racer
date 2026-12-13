class_name CactusProp
extends RefCounted
## A saguaro cactus with one or two arms and, sometimes, a pink flower on top.


static func build(_entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var h := rng.randf_range(1.4, 2.2)
	MeshKit.cylinder(root, 0.22, h, Vector3(0, h * 0.5, 0), Palette.CACTUS, 0.7)
	MeshKit.sphere(root, 0.22, Vector3(0, h, 0), Palette.CACTUS, 0.7)
	var sides := [-1.0, 1.0] if rng.randf() < 0.6 else [-1.0 if rng.randf() < 0.5 else 1.0]
	for side in sides:
		var y := rng.randf_range(h * 0.35, h * 0.6)
		var arm_h := rng.randf_range(0.4, 0.7)
		var elbow := MeshKit.cylinder(root, 0.14, 0.4, Vector3(side * 0.3, y, 0), Palette.CACTUS, 0.7)
		elbow.rotation.z = PI * 0.5
		MeshKit.cylinder(root, 0.14, arm_h, Vector3(side * 0.48, y + arm_h * 0.5, 0), Palette.CACTUS_LIGHT, 0.7)
		MeshKit.sphere(root, 0.14, Vector3(side * 0.48, y + arm_h, 0), Palette.CACTUS_LIGHT, 0.7)
	if rng.randf() < 0.5:
		MeshKit.sphere(root, 0.1, Vector3(0, h + 0.22, 0), Palette.FLOWER, 0.5)
	return root
