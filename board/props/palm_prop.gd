class_name PalmProp
extends RefCounted
## A leaning palm tree.


static func build(_entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var lean := rng.randf_range(0.12, 0.25)
	var top := Vector3.ZERO
	for i in 5:
		var seg := MeshKit.cylinder(root, 0.12 - i * 0.012, 0.6, top + Vector3(0, 0.3, 0), Palette.PALM_BARK)
		seg.rotation.z = -lean * i * 0.5
		top += Vector3(sin(lean * i * 0.5) * 0.6, cos(lean * i * 0.5) * 0.6, 0)
	for i in 6:
		var leaf := Node3D.new()
		leaf.position = top
		leaf.rotation = Vector3(0, TAU * i / 6.0, 0)
		root.add_child(leaf)
		var blade := MeshKit.box(leaf, Vector3(0.24, 0.04, 1.2), Vector3(0, -0.12, 0.55), Palette.PALM_LEAF)
		blade.rotation.x = 0.35
	return root
