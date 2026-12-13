class_name RubberDuckProp
extends RefCounted
## A giant rubber duck bobbing in the sea. Place it off the island; it floats at sea level.


static func build(_entry: Dictionary, _rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var duck := Motion.make(Motion.Kind.BOB, 0.06, 1.6)
	duck.position.y = BoardView.BASE_LEVEL + 0.05
	root.add_child(duck)
	var body := MeshKit.sphere(duck, 0.6, Vector3(0, 0.2, 0), Palette.DUCK, 0.3)
	body.scale = Vector3(1.0, 0.65, 1.3)
	MeshKit.sphere(duck, 0.36, Vector3(0, 0.75, 0.45), Palette.DUCK, 0.3)
	MeshKit.box(duck, Vector3(0.3, 0.1, 0.3), Vector3(0, 0.7, 0.85), Palette.BEAK)
	for x in [-0.17, 0.17]:
		MeshKit.sphere(duck, 0.06, Vector3(x, 0.86, 0.72), Palette.INK, 0.2)
	return root
