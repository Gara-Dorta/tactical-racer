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
	var flag := Motion.make(Motion.Kind.SWING_Z, 0.45, 5.0)
	flag.position = Vector3(0.38, 0.25, 0.1)
	root.add_child(flag)
	MeshKit.sphere(flag, 0.12, Vector3.ZERO, Palette.CRAB)
	MeshKit.cylinder(flag, 0.02, 1.0, Vector3(0, 0.5, 0), Palette.INK)
	for i in 4:
		var col := i % 2
		var row := 0 if i < 2 else 1
		var color := Palette.INK if col == row else Palette.WHITE
		MeshKit.box(flag, Vector3(0.2, 0.16, 0.02), Vector3(0.12 + 0.2 * col, 0.9 - 0.16 * row, 0), color)
	return root
