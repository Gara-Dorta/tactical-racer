class_name GrandstandProp
extends RefCounted
## Two rows of seats full of fans under a red roof. "length" is in squares.


static func build(entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var w := float(entry.get("length", 4)) * BoardView.TILE
	MeshKit.box(root, Vector3(w, 0.5, 0.8), Vector3(0, 0.25, 0.4), Palette.CONCRETE)
	MeshKit.box(root, Vector3(w, 1.0, 0.8), Vector3(0, 0.5, -0.4), Palette.CONCRETE)
	for row in [[0.5, 0.4], [1.0, -0.4]]:
		var x := -w * 0.5 + 0.2
		while x < w * 0.5 - 0.1:
			var color: Color = Palette.CROWD[rng.randi() % Palette.CROWD.size()]
			var fan := Motion.make(Motion.Kind.BOB, rng.randf_range(0.045, 0.075), rng.randf_range(3.0, 4.5))
			fan.phase = rng.randf_range(0.0, TAU)
			fan.position = Vector3(x + rng.randf_range(-0.04, 0.04), row[0] + 0.12, row[1])
			root.add_child(fan)
			MeshKit.sphere(fan, 0.11, Vector3.ZERO, color)
			x += 0.26
	MeshKit.box(root, Vector3(w + 0.3, 0.08, 1.2), Vector3(0, 1.9, -0.25), Palette.KERB_RED)
	for x in [-w * 0.5, 0.0, w * 0.5]:
		MeshKit.box(root, Vector3(0.08, 0.9, 0.08), Vector3(x, 1.45, -0.75), Palette.OFF_WHITE)
	return root
