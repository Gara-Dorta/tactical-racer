class_name BeachUmbrellaProp
extends RefCounted
## A striped beach umbrella over a towel, in a random colour.


static func build(_entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var color: Color = Palette.UMBRELLA[rng.randi() % Palette.UMBRELLA.size()]
	var pole := Node3D.new()
	pole.rotation = Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12))
	root.add_child(pole)
	MeshKit.cylinder(pole, 0.03, 1.3, Vector3(0, 0.65, 0), Palette.OFF_WHITE)
	MeshKit.cylinder(pole, 0.75, 0.3, Vector3(0, 1.3, 0), color, 0.7, 0.0)
	MeshKit.cylinder(pole, 0.5, 0.1, Vector3(0, 1.235, 0), Palette.WHITE, 0.7, 0.36)
	MeshKit.cylinder(pole, 0.25, 0.1, Vector3(0, 1.335, 0), color, 0.7, 0.13)
	var towel := MeshKit.box(root, Vector3(0.5, 0.02, 0.9), Vector3(0.45, 0.01, 0.2),
		Palette.TOWEL[rng.randi() % Palette.TOWEL.size()], 0.95)
	towel.rotation.y = rng.randf_range(-0.4, 0.4)
	return root
