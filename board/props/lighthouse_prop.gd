class_name LighthouseProp
extends RefCounted
## A striped lighthouse with a glowing lamp.


static func build(_entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	MeshKit.cylinder(root, 0.9, 0.4, Vector3(0, 0.2, 0), Palette.STONE)
	MeshKit.cylinder(root, 0.6, 4.0, Vector3(0, 2.4, 0), Palette.OFF_WHITE, 0.7, 0.45)
	MeshKit.cylinder(root, 0.6, 0.55, Vector3(0, 1.4, 0), Palette.KERB_RED, 0.7, 0.56)
	MeshKit.cylinder(root, 0.53, 0.55, Vector3(0, 3.0, 0), Palette.KERB_RED, 0.7, 0.49)
	var lamp := MeshKit.cylinder(root, 0.4, 0.6, Vector3(0, 4.7, 0), Palette.LAMP)
	lamp.material_override = MeshKit.glow(Palette.LAMP, 1.5)
	MeshKit.cylinder(root, 0.55, 0.6, Vector3(0, 5.3, 0), Palette.KERB_RED, 0.7, 0.0)
	return root
