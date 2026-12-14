class_name Props
extends RefCounted
## Builds the props a map file lists. Each entry's "type" names a builder below; adding a prop
## means adding one file in this folder and one line here.
## Every builder returns a Node3D whose origin sits on the ground; +Z is its front.

const BUILDERS := {
	"grandstand": preload("res://board/props/grandstand_prop.gd"),
	"giant_dice": preload("res://board/props/giant_dice_prop.gd"),
	"garage": preload("res://board/props/garage_prop.gd"),
	"fuel_can": preload("res://board/props/fuel_can_prop.gd"),
	"lighthouse": preload("res://board/props/lighthouse_prop.gd"),
	"crab_marshal": preload("res://board/props/crab_marshal_prop.gd"),
	"tree": preload("res://board/props/tree_prop.gd"),
	"palm": preload("res://board/props/palm_prop.gd"),
	"rubber_duck": preload("res://board/props/rubber_duck_prop.gd"),
	"seagull": preload("res://board/props/seagull_prop.gd"),
	"cactus": preload("res://board/props/cactus_prop.gd"),
	"rock": preload("res://board/props/rock_prop.gd"),
	"pump_jack": preload("res://board/props/pump_jack_prop.gd"),
	"camel_marshal": preload("res://board/props/camel_marshal_prop.gd"),
	"tumbleweed": preload("res://board/props/tumbleweed_prop.gd"),
	"dune": preload("res://board/props/dune_prop.gd"),
	"pine": preload("res://board/props/pine_prop.gd"),
	"snowman_marshal": preload("res://board/props/snowman_marshal_prop.gd"),
	"dragon_tree": preload("res://board/props/dragon_tree_prop.gd"),
	"beach_umbrella": preload("res://board/props/beach_umbrella_prop.gd"),
	"volcano": preload("res://board/props/volcano_prop.gd"),
	"silbo_whistler": preload("res://board/props/silbo_whistler_prop.gd"),
	"canary_marshal": preload("res://board/props/canary_marshal_prop.gd"),
}


static func build(entry: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var type := str(entry.get("type", ""))
	if not BUILDERS.has(type):
		push_warning("Props: unknown prop type %s" % type)
		return null
	var node: Node3D = BUILDERS[type].build(entry, rng)
	node.name = type.to_pascal_case()
	return node
