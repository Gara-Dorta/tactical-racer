class_name SilboWhistlerProp
extends RefCounted
## A La Gomera shepherd on a rock outcrop, whistling in silbo gomero with two fingers in the
## mouth: rings of sound travel out in front. Leans on the long shepherd's staff (lanza).
## "size" scales it (default 1).


static func build(entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	body.scale = Vector3.ONE * 1.4 * float(entry.get("size", 1.0))
	root.add_child(body)
	# The outcrop: chunky blocks of ravine rock, the shepherd standing on the tallest.
	var blocks := [[Vector3(0, 0.35, 0), Vector3(1.0, 0.7, 0.9)], [Vector3(-0.6, 0.22, 0.3), Vector3(0.8, 0.45, 0.7)],
		[Vector3(0.55, 0.18, -0.35), Vector3(0.7, 0.36, 0.8)], [Vector3(0.2, 0.12, 0.6), Vector3(0.6, 0.24, 0.5)]]
	for i in blocks.size():
		var rock := MeshKit.box(body, blocks[i][1], blocks[i][0], Palette.GOMERA_ROCK if i % 2 == 0 else Palette.GOMERA_ROCK_DARK, 0.95)
		rock.rotation.y = rng.randf_range(-0.5, 0.5)
	var feet := 0.7
	# Legs, shirt and red waistcoat, head and straw hat.
	for x in [-0.09, 0.09]:
		MeshKit.cylinder(body, 0.065, 0.5, Vector3(x, feet + 0.25, 0), Palette.TROUSERS)
	MeshKit.cylinder(body, 0.17, 0.5, Vector3(0, feet + 0.73, 0), Palette.SHIRT, 0.8, 0.15)
	MeshKit.cylinder(body, 0.185, 0.36, Vector3(0, feet + 0.68, 0), Palette.WAISTCOAT, 0.8, 0.165)
	var head := Vector3(0, feet + 1.12, 0)
	MeshKit.sphere(body, 0.15, head, Palette.SKIN)
	MeshKit.cylinder(body, 0.27, 0.03, head + Vector3(0, 0.1, 0), Palette.STRAW, 0.9)
	MeshKit.cylinder(body, 0.13, 0.13, head + Vector3(0, 0.17, 0), Palette.STRAW, 0.9, 0.11)
	MeshKit.cylinder(body, 0.135, 0.03, head + Vector3(0, 0.13, 0), Palette.WAISTCOAT, 0.9)
	# The right arm bent up, two fingers at the mouth.
	var upper := MeshKit.cylinder(body, 0.05, 0.3, Vector3(0.2, feet + 0.82, 0.06), Palette.SHIRT)
	upper.rotation = Vector3(0.6, 0, 0.35)
	var fore := MeshKit.cylinder(body, 0.045, 0.28, Vector3(0.12, feet + 1.0, 0.15), Palette.SHIRT)
	fore.rotation = Vector3(-0.3, 0, -0.9)
	MeshKit.sphere(body, 0.055, head + Vector3(0.02, -0.06, 0.15), Palette.SKIN)
	# The left arm down along the staff, planted in the rock and leaning a little.
	var arm := MeshKit.cylinder(body, 0.05, 0.42, Vector3(-0.24, feet + 0.68, 0.04), Palette.SHIRT)
	arm.rotation.z = -0.25
	var staff := MeshKit.cylinder(body, 0.025, 2.0, Vector3(-0.36, feet + 0.7, 0.08), Palette.BARK)
	staff.rotation.z = 0.08
	MeshKit.cylinder(body, 0.03, 0.1, Vector3(-0.44, feet + 1.68, 0.08), Palette.RIM, 0.4, 0.0)
	# The whistle: rings leaving the mouth one after another.
	for k in 3:
		var wave := Motion.make(Motion.Kind.RIPPLE_Z, 2.2, 0.45)
		wave.phase = k / 3.0
		wave.position = head + Vector3(0, -0.04, 0.3)
		body.add_child(wave)
		var ring := MeshKit.torus(wave, 0.2, 0.26, Vector3.ZERO, Palette.WHISTLE, 0.3, 0.0)
		ring.rotation.x = PI * 0.5
	return root
