class_name CamelMarshalProp
extends RefCounted
## A camel waving the chequered flag with its head.


static func build(_entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var body := MeshKit.sphere(root, 0.4, Vector3(0, 0.85, 0), Palette.CAMEL)
	body.scale = Vector3(0.8, 0.7, 1.3)
	MeshKit.sphere(root, 0.25, Vector3(0, 1.18, -0.05), Palette.CAMEL_DARK)
	for x in [-0.15, 0.15]:
		for z in [-0.3, 0.3]:
			MeshKit.cylinder(root, 0.06, 0.7, Vector3(x, 0.35, z), Palette.CAMEL)
	var neck := MeshKit.cylinder(root, 0.08, 0.6, Vector3(0, 1.2, 0.5), Palette.CAMEL)
	neck.rotation.x = 0.5
	var head := Motion.make(Motion.Kind.SWING_Z, 0.35, 3.0)
	head.position = Vector3(0, 1.5, 0.62)
	root.add_child(head)
	var face := MeshKit.sphere(head, 0.16, Vector3(0, 0, 0.08), Palette.CAMEL)
	face.scale = Vector3(0.9, 0.8, 1.4)
	for x in [-0.07, 0.07]:
		MeshKit.sphere(head, 0.05, Vector3(x, 0.06, 0.2), Palette.WHITE, 0.3)
		MeshKit.sphere(head, 0.025, Vector3(x, 0.07, 0.24), Palette.INK, 0.3)
	# The flag is held in its mouth.
	MeshKit.cylinder(head, 0.02, 0.7, Vector3(0.12, 0.3, 0.22), Palette.INK)
	for i in 4:
		var col := i % 2
		var row := 0 if i < 2 else 1
		MeshKit.box(head, Vector3(0.18, 0.14, 0.02), Vector3(0.21 + 0.18 * col, 0.58 - 0.14 * row, 0.22),
			Palette.INK if col == row else Palette.WHITE)
	return root
