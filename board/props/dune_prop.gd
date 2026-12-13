class_name DuneProp
extends RefCounted
## A smooth sand dune on the desert floor around the mesa. Place it off the plateau.
## "size" scales it (default 1).


static func build(entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var s := float(entry.get("size", 1.0))
	var dune := MeshKit.sphere(root, 3.0 * s, Vector3(0, BoardView.BASE_LEVEL, 0), Palette.DESERT_NEAR, 0.95)
	dune.scale = Vector3(1.6, 0.45, 1.0)
	var crest := MeshKit.sphere(root, 2.0 * s, Vector3(0.8 * s, BoardView.BASE_LEVEL + 0.3 * s, 0), Palette.DESERT_FLOOR, 0.95)
	crest.scale = Vector3(1.5, 0.5, 0.9)
	return root
