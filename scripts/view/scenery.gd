class_name Scenery
extends RefCounted
## Builders for the props a map file lists (grandstand, giant dice, lighthouse, ...).
## Every builder returns a Node3D whose origin sits on the ground; +Z is its front.

const TILE := 2.0
const INK := Color("2b2118")
const PAPER := Color("f6f1e8")
const RED := Color("d63a2f")
const CROWD := [Color("ff5a4e"), Color("3d8bfd"), Color("ffd23f"), Color("a855f7"), Color("ffffff"), Color("4d9a3f")]


static func build(entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	match str(entry.get("type", "")):
		"grandstand":
			return grandstand(float(entry.get("length", 4)), rng)
		"giant_dice":
			return giant_dice()
		"garage":
			return garage(int(entry.get("length", 3)))
		"fuel_can":
			return fuel_can()
		"lighthouse":
			return lighthouse()
		"crab_marshal":
			return crab_marshal()
		"tree":
			return tree(rng)
		"palm":
			return palm(rng)
	push_warning("Scenery: unknown prop type %s" % entry.get("type"))
	return null


static func grandstand(length: float, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var w := length * TILE
	var concrete := Color("c9ced2")
	MeshKit.box(root, Vector3(w, 0.5, 0.8), Vector3(0, 0.25, 0.4), concrete)
	MeshKit.box(root, Vector3(w, 1.0, 0.8), Vector3(0, 0.5, -0.4), concrete)
	for row in [[0.5, 0.4], [1.0, -0.4]]:
		var x := -w * 0.5 + 0.2
		while x < w * 0.5 - 0.1:
			var color: Color = CROWD[rng.randi() % CROWD.size()]
			MeshKit.sphere(root, 0.11, Vector3(x + rng.randf_range(-0.04, 0.04), row[0] + 0.12, row[1]), color)
			x += 0.26
	MeshKit.box(root, Vector3(w + 0.3, 0.08, 1.2), Vector3(0, 1.9, -0.25), RED)
	for x in [-w * 0.5, 0.0, w * 0.5]:
		MeshKit.box(root, Vector3(0.08, 0.9, 0.08), Vector3(x, 1.45, -0.75), PAPER)
	return root


static func giant_dice() -> Node3D:
	var root := Node3D.new()
	var s := 2.2
	MeshKit.box(root, Vector3(s, s, s), Vector3(0, s * 0.5, 0), Color("fbfaf7"), 0.35)
	var pip := Color("d63a2f")
	var top := s + 0.01
	var o := s * 0.28
	for p in [Vector2(0, 0), Vector2(o, o), Vector2(-o, o), Vector2(o, -o), Vector2(-o, -o)]:
		MeshKit.cylinder(root, 0.18, 0.04, Vector3(p.x, top, p.y), pip, 0.4)
	var front := MeshKit.cylinder(root, 0.18, 0.04, Vector3(0, s * 0.5, s * 0.5 + 0.01), INK, 0.4)
	front.rotation.x = PI * 0.5
	for p in [Vector2(o, o), Vector2(-o, -o)]:
		var side := MeshKit.cylinder(root, 0.18, 0.04, Vector3(s * 0.5 + 0.01, s * 0.5 + p.x, p.y), INK, 0.4)
		side.rotation.z = PI * 0.5
	return root


static func garage(doors: int) -> Node3D:
	var root := Node3D.new()
	var w := doors * TILE
	MeshKit.box(root, Vector3(w, 1.2, 1.4), Vector3(0, 0.6, 0), Color("eef0f2"), 0.6)
	MeshKit.box(root, Vector3(w + 0.1, 0.2, 1.5), Vector3(0, 1.25, 0), RED)
	for i in doors:
		var x := -w * 0.5 + TILE * (i + 0.5)
		MeshKit.box(root, Vector3(1.4, 0.85, 0.05), Vector3(x, 0.45, 0.71), Color("39414a"))
	return root


static func fuel_can() -> Node3D:
	var root := Node3D.new()
	MeshKit.box(root, Vector3(0.5, 0.7, 0.32), Vector3(0, 0.35, 0), RED, 0.4)
	MeshKit.box(root, Vector3(0.3, 0.2, 0.34), Vector3(0, 0.35, 0), Color("ffd23f"))
	MeshKit.cylinder(root, 0.06, 0.16, Vector3(0.14, 0.76, 0), INK)
	MeshKit.box(root, Vector3(0.24, 0.06, 0.08), Vector3(-0.08, 0.74, 0), INK)
	return root


static func lighthouse() -> Node3D:
	var root := Node3D.new()
	MeshKit.cylinder(root, 0.9, 0.4, Vector3(0, 0.2, 0), Color("bdb6a8"))
	MeshKit.cylinder(root, 0.6, 4.0, Vector3(0, 2.4, 0), PAPER, 0.7, 0.45)
	MeshKit.cylinder(root, 0.6, 0.55, Vector3(0, 1.4, 0), RED, 0.7, 0.56)
	MeshKit.cylinder(root, 0.53, 0.55, Vector3(0, 3.0, 0), RED, 0.7, 0.49)
	var lamp := MeshKit.cylinder(root, 0.4, 0.6, Vector3(0, 4.7, 0), Color("ffe27a"))
	lamp.material_override = MeshKit.glow(Color("ffe27a"), 1.5)
	MeshKit.cylinder(root, 0.55, 0.6, Vector3(0, 5.3, 0), RED, 0.7, 0.0)
	return root


static func crab_marshal() -> Node3D:
	var root := Node3D.new()
	var shell := Color("e8553f")
	var body := MeshKit.sphere(root, 0.3, Vector3(0, 0.2, 0), shell)
	body.scale = Vector3(1.3, 0.6, 1.0)
	MeshKit.sphere(root, 0.13, Vector3(-0.42, 0.25, 0.12), shell)
	for x in [-0.1, 0.1]:
		MeshKit.cylinder(root, 0.025, 0.25, Vector3(x, 0.4, 0.12), shell)
		MeshKit.sphere(root, 0.07, Vector3(x, 0.55, 0.12), Color.WHITE, 0.3)
		MeshKit.sphere(root, 0.035, Vector3(x, 0.56, 0.18), INK, 0.3)
	# The waving flag sits on a pivot that the board animates.
	var flag := Node3D.new()
	flag.name = "Flag"
	flag.position = Vector3(0.38, 0.25, 0.1)
	root.add_child(flag)
	MeshKit.sphere(flag, 0.12, Vector3.ZERO, shell)
	MeshKit.cylinder(flag, 0.02, 1.0, Vector3(0, 0.5, 0), INK)
	for i in 4:
		var color := INK if (i % 2) == (i / 2) else Color.WHITE
		MeshKit.box(flag, Vector3(0.2, 0.16, 0.02), Vector3(0.12 + 0.2 * (i % 2), 0.9 - 0.16 * (i / 2), 0), color)
	return root


static func tree(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var h := rng.randf_range(0.9, 1.3)
	MeshKit.cylinder(root, 0.12, h, Vector3(0, h * 0.5, 0), Color("6b4a2f"))
	MeshKit.sphere(root, 0.7, Vector3(0, h + 0.4, 0), Color("3f7f36"))
	MeshKit.sphere(root, 0.5, Vector3(-0.25, h + 0.65, 0.2), Color("4f9441"))
	MeshKit.sphere(root, 0.3, Vector3(-0.35, h + 0.85, 0.35), Color("6fb25a"))
	return root


static func palm(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var lean := rng.randf_range(0.12, 0.25)
	var top := Vector3.ZERO
	for i in 5:
		var seg := MeshKit.cylinder(root, 0.12 - i * 0.012, 0.6, top + Vector3(0, 0.3, 0), Color("8a6440"))
		seg.rotation.z = -lean * i * 0.5
		top += Vector3(sin(lean * i * 0.5) * 0.6, cos(lean * i * 0.5) * 0.6, 0)
	for i in 6:
		var leaf := Node3D.new()
		leaf.position = top
		leaf.rotation = Vector3(0, TAU * i / 6.0, 0)
		root.add_child(leaf)
		var blade := MeshKit.box(leaf, Vector3(0.24, 0.04, 1.2), Vector3(0, -0.12, 0.55), Color("3f8f3a"))
		blade.rotation.x = 0.35
	return root


static func rubber_duck() -> Node3D:
	var root := Node3D.new()
	var yellow := Color("ffd23f")
	var body := MeshKit.sphere(root, 0.6, Vector3(0, 0.2, 0), yellow, 0.3)
	body.scale = Vector3(1.0, 0.65, 1.3)
	MeshKit.sphere(root, 0.36, Vector3(0, 0.75, 0.45), yellow, 0.3)
	MeshKit.box(root, Vector3(0.3, 0.1, 0.3), Vector3(0, 0.7, 0.85), Color("f08a24"))
	for x in [-0.17, 0.17]:
		MeshKit.sphere(root, 0.06, Vector3(x, 0.86, 0.72), INK, 0.2)
	return root


static func seagull() -> Node3D:
	var root := Node3D.new()
	MeshKit.sphere(root, 0.15, Vector3.ZERO, Color.WHITE)
	for side in [-1.0, 1.0]:
		var wing := MeshKit.box(root, Vector3(0.7, 0.04, 0.25), Vector3(side * 0.38, 0.12, 0), Color.WHITE)
		wing.rotation.z = side * 0.35
	MeshKit.box(root, Vector3(0.06, 0.06, 0.16), Vector3(0, 0, 0.2), Color("f4a259"))
	return root
