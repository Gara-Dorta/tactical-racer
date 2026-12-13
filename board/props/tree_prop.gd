class_name TreeProp
extends RefCounted
## A round, toy-like tree of random height.


static func build(_entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var h := rng.randf_range(0.9, 1.3)
	MeshKit.cylinder(root, 0.12, h, Vector3(0, h * 0.5, 0), Palette.BARK)
	MeshKit.sphere(root, 0.7, Vector3(0, h + 0.4, 0), Palette.LEAF_DARK)
	MeshKit.sphere(root, 0.5, Vector3(-0.25, h + 0.65, 0.2), Palette.LEAF)
	MeshKit.sphere(root, 0.3, Vector3(-0.35, h + 0.85, 0.35), Palette.LEAF_LIGHT)
	return root
