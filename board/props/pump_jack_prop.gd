class_name PumpJackProp
extends RefCounted
## A nodding oil pump: where the petrol comes from.


static func build(_entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	MeshKit.box(root, Vector3(1.6, 0.15, 0.7), Vector3(0, 0.075, 0), Palette.CONCRETE)
	for x in [-0.12, 0.12]:
		var leg := MeshKit.box(root, Vector3(0.08, 1.2, 0.08), Vector3(0, 0.7, x * 2.0), Palette.PUMP)
		leg.rotation.x = -x * 1.5
	# The beam nods on a pivot at the top of the legs.
	var beam := Motion.make(Motion.Kind.SWING_Z, 0.25, 1.4)
	beam.position = Vector3(0, 1.3, 0)
	root.add_child(beam)
	MeshKit.box(beam, Vector3(1.8, 0.14, 0.14), Vector3(0, 0, 0), Palette.KERB_RED, 0.5)
	MeshKit.box(beam, Vector3(0.18, 0.5, 0.2), Vector3(0.95, -0.15, 0), Palette.SUN, 0.5)
	MeshKit.box(beam, Vector3(0.3, 0.3, 0.3), Vector3(-0.85, -0.1, 0), Palette.PUMP)
	MeshKit.cylinder(root, 0.06, 0.6, Vector3(0.95, 0.4, 0), Palette.PUMP)
	return root
