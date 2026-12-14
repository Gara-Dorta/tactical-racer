class_name SnowmanMarshalProp
extends RefCounted
## A snowman in a top hat waving the chequered flag.


static func build(_entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	MeshKit.sphere(root, 0.34, Vector3(0, 0.3, 0), Palette.SNOW, 0.7)
	MeshKit.sphere(root, 0.25, Vector3(0, 0.78, 0), Palette.SNOW, 0.7)
	var head := Vector3(0, 1.14, 0)
	MeshKit.sphere(root, 0.18, head, Palette.SNOW, 0.7)
	for x in [-0.07, 0.07]:
		MeshKit.sphere(root, 0.03, head + Vector3(x, 0.04, 0.16), Palette.COAL, 0.4)
	for y in [0.7, 0.84]:
		MeshKit.sphere(root, 0.035, Vector3(0, y, 0.24), Palette.COAL, 0.4)
	var nose := MeshKit.cylinder(root, 0.035, 0.18, head + Vector3(0, 0, 0.24), Palette.CARROT, 0.6, 0.0)
	nose.rotation.x = PI * 0.5
	MeshKit.cylinder(root, 0.2, 0.03, head + Vector3(0, 0.15, 0), Palette.COAL, 0.5)
	MeshKit.cylinder(root, 0.13, 0.2, head + Vector3(0, 0.26, 0), Palette.COAL, 0.5)
	MeshKit.cylinder(root, 0.135, 0.04, head + Vector3(0, 0.19, 0), Palette.KERB_RED, 0.5)
	var flag := Motion.make(Motion.Kind.SWING_Z, 0.45, 5.0)
	flag.position = Vector3(0.42, 0.8, 0.05)
	root.add_child(flag)
	var arm := MeshKit.cylinder(flag, 0.02, 0.32, Vector3(-0.15, -0.06, 0), Palette.BARK)
	arm.rotation.z = 1.0
	MeshKit.cylinder(flag, 0.02, 1.0, Vector3(0, 0.45, 0), Palette.INK)
	MeshKit.chequer(flag, Vector2(0.2, 0.16), Vector3(0.22, 0.78, 0))
	return root
