class_name CanaryMarshalProp
extends RefCounted
## A plump canary waving the chequered flag with one wing.


static func build(_entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	for x in [-0.1, 0.1]:
		MeshKit.cylinder(root, 0.025, 0.25, Vector3(x, 0.12, 0), Palette.BEAK)
	var body := MeshKit.sphere(root, 0.32, Vector3(0, 0.52, 0), Palette.CANARY)
	body.scale = Vector3(1.0, 1.1, 0.95)
	var tail := MeshKit.box(root, Vector3(0.22, 0.05, 0.35), Vector3(0, 0.4, -0.35), Palette.CANARY_WING)
	tail.rotation.x = 0.5
	var head := Vector3(0, 0.98, 0.05)
	MeshKit.sphere(root, 0.22, head, Palette.CANARY)
	for x in [-0.08, 0.08]:
		MeshKit.sphere(root, 0.06, head + Vector3(x, 0.05, 0.17), Palette.WHITE, 0.3)
		MeshKit.sphere(root, 0.03, head + Vector3(x, 0.05, 0.22), Palette.INK, 0.3)
	var beak := MeshKit.cylinder(root, 0.06, 0.14, head + Vector3(0, -0.04, 0.25), Palette.BEAK, 0.6, 0.0)
	beak.rotation.x = PI * 0.5
	var wing := MeshKit.sphere(root, 0.16, Vector3(-0.3, 0.55, 0), Palette.CANARY_WING)
	wing.scale = Vector3(0.45, 1.0, 0.8)
	var flag := Motion.make(Motion.Kind.SWING_Z, 0.45, 5.0)
	flag.position = Vector3(0.32, 0.62, 0.05)
	root.add_child(flag)
	var arm := MeshKit.sphere(flag, 0.15, Vector3.ZERO, Palette.CANARY_WING)
	arm.scale = Vector3(0.45, 1.0, 0.8)
	MeshKit.cylinder(flag, 0.02, 1.0, Vector3(0.05, 0.5, 0), Palette.INK)
	MeshKit.chequer(flag, Vector2(0.2, 0.16), Vector3(0.27, 0.82, 0))
	return root
