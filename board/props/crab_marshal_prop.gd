class_name CrabMarshalProp
extends RefCounted
## A crab waving the chequered flag.


static func build(_entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var body := MeshKit.sphere(root, 0.3, Vector3(0, 0.2, 0), Palette.CRAB)
	body.scale = Vector3(1.3, 0.6, 1.0)
	MeshKit.sphere(root, 0.13, Vector3(-0.42, 0.25, 0.12), Palette.CRAB)
	for x in [-0.1, 0.1]:
		MeshKit.cylinder(root, 0.025, 0.25, Vector3(x, 0.4, 0.12), Palette.CRAB)
		MeshKit.sphere(root, 0.07, Vector3(x, 0.55, 0.12), Palette.WHITE, 0.3)
		MeshKit.sphere(root, 0.035, Vector3(x, 0.56, 0.18), Palette.INK, 0.3)
	var flag := MeshKit.waving_flag(root, Vector3(0.38, 0.25, 0.1))
	MeshKit.sphere(flag, 0.12, Vector3.ZERO, Palette.CRAB)
	return root
