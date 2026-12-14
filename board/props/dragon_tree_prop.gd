class_name DragonTreeProp
extends RefCounted
## A dragon tree: a thick pale trunk that forks into a ring of branches, each ending in a
## tuft of spiky leaves, making an umbrella-shaped crown.


static func build(_entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var s := rng.randf_range(0.85, 1.2)
	var trunk := 0.9 * s
	MeshKit.cylinder(root, 0.24 * s, trunk, Vector3(0, trunk * 0.5, 0), Palette.DRAGO_BARK, 0.9, 0.18 * s)
	var branches := rng.randi_range(5, 7)
	var turn := rng.randf_range(0, TAU)
	for i in branches:
		var pivot := Node3D.new()
		pivot.position = Vector3(0, trunk - 0.05, 0)
		pivot.rotation.y = turn + TAU * i / branches
		root.add_child(pivot)
		var tilt := rng.randf_range(0.6, 0.9)
		var length := rng.randf_range(0.6, 0.8) * s
		var branch := MeshKit.cylinder(pivot, 0.09 * s, length, Vector3(sin(tilt), cos(tilt), 0) * length * 0.5,
			Palette.DRAGO_BARK, 0.9, 0.06 * s)
		branch.rotation.z = -tilt
		var tip := Vector3(sin(tilt), cos(tilt), 0) * length
		var tuft := MeshKit.sphere(pivot, 0.3 * s, tip + Vector3(0, 0.08 * s, 0),
			Palette.DRAGO_LEAF if i % 2 == 0 else Palette.DRAGO_LEAF_DARK, 0.85)
		tuft.scale = Vector3(1.0, 0.55, 1.0)
		# The spiky leaves poking up out of each tuft.
		for k in 3:
			var spike := MeshKit.cylinder(pivot, 0.06 * s, 0.3 * s,
				tip + Vector3((k - 1) * 0.1 * s, 0.25 * s, (k % 2) * 0.08 * s), Palette.DRAGO_LEAF, 0.85, 0.0)
			spike.rotation.z = (k - 1) * 0.5
	return root
