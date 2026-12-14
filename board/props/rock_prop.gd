class_name RockProp
extends RefCounted
## A pile of chunky rocks: red desert rock, or grey granite with "grey": true. "size" scales it
## (default 1).


static func build(entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var s := float(entry.get("size", 1.0))
	var grey := bool(entry.get("grey", false))
	var light := Palette.GRANITE if grey else Palette.ROCK
	var dark := Palette.GRANITE_DARK if grey else Palette.ROCK_DARK
	for i in 3:
		var w := rng.randf_range(0.6, 1.1) * s
		var h := rng.randf_range(0.5, 1.2) * s * (1.0 if i == 0 else 0.6)
		var rock := MeshKit.box(root, Vector3(w, h, w * 0.8), Vector3(i * 0.5 * s - 0.4 * s, h * 0.5, (i % 2) * 0.4 * s),
			light if i != 1 else dark, 0.95)
		rock.rotation = Vector3(rng.randf_range(-0.15, 0.15), rng.randf_range(0, TAU), rng.randf_range(-0.15, 0.15))
	return root
