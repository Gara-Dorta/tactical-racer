class_name GarageProp
extends RefCounted
## Pit garages, one door per square of "length".


static func build(entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var doors := int(entry.get("length", 3))
	var w := doors * BoardView.TILE
	MeshKit.box(root, Vector3(w, 1.2, 1.4), Vector3(0, 0.6, 0), Palette.BUILDING, 0.6)
	MeshKit.box(root, Vector3(w + 0.1, 0.2, 1.5), Vector3(0, 1.25, 0), Palette.KERB_RED)
	for i in doors:
		var x := -w * 0.5 + BoardView.TILE * (i + 0.5)
		MeshKit.box(root, Vector3(1.4, 0.85, 0.05), Vector3(x, 0.45, 0.71), Palette.DOOR)
	return root
