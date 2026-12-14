class_name PineProp
extends RefCounted
## A snowy pine of random height: three stacked cones, each with snow on top.


static func build(_entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var s := rng.randf_range(0.85, 1.25)
	MeshKit.cylinder(root, 0.1 * s, 0.5 * s, Vector3(0, 0.25 * s, 0), Palette.BARK)
	for i in 3:
		var r := (0.58 - i * 0.15) * s
		var h := (0.85 - i * 0.12) * s
		var y := (0.35 + i * 0.5) * s
		MeshKit.cylinder(root, r, h, Vector3(0, y + h * 0.5, 0), Palette.PINE if i % 2 == 0 else Palette.PINE_DARK,
			0.9, 0.0)
		# A cap of snow on the upper part of each cone.
		MeshKit.cylinder(root, r * 0.45, h * 0.42, Vector3(0, y + h * 0.79 + 0.01, 0), Palette.SNOW, 0.7, 0.0)
	return root
