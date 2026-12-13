class_name GiantDiceProp
extends RefCounted
## A dice the size of a building, showing five on top.

const SIZE := 2.2


static func build(_entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var s := SIZE
	MeshKit.box(root, Vector3(s, s, s), Vector3(0, s * 0.5, 0), Palette.DICE_FACE, 0.35)
	var top := s + 0.01
	var o := s * 0.28
	for p in [Vector2(0, 0), Vector2(o, o), Vector2(-o, o), Vector2(o, -o), Vector2(-o, -o)]:
		MeshKit.cylinder(root, 0.18, 0.04, Vector3(p.x, top, p.y), Palette.DICE_PIP, 0.4)
	var front := MeshKit.cylinder(root, 0.18, 0.04, Vector3(0, s * 0.5, s * 0.5 + 0.01), Palette.INK, 0.4)
	front.rotation.x = PI * 0.5
	for p in [Vector2(o, o), Vector2(-o, -o)]:
		var side := MeshKit.cylinder(root, 0.18, 0.04, Vector3(s * 0.5 + 0.01, s * 0.5 + p.x, p.y), Palette.INK, 0.4)
		side.rotation.z = PI * 0.5
	return root
