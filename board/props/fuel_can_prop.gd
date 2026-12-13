class_name FuelCanProp
extends RefCounted
## A big red jerrycan.


static func build(_entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	MeshKit.box(root, Vector3(0.5, 0.7, 0.32), Vector3(0, 0.35, 0), Palette.KERB_RED, 0.4)
	MeshKit.box(root, Vector3(0.3, 0.2, 0.34), Vector3(0, 0.35, 0), Palette.SUN)
	MeshKit.cylinder(root, 0.06, 0.16, Vector3(0.14, 0.76, 0), Palette.INK)
	MeshKit.box(root, Vector3(0.24, 0.06, 0.08), Vector3(-0.08, 0.74, 0), Palette.INK)
	return root
