class_name Palette
extends RefCounted
## Every colour the game's art uses, in one place. Change a colour here to restyle it everywhere.

# Ink and paper: outlines, text and the cream UI panels.
const INK := Color("2b2118")
const PAPER := Color("fdf3e1")
const SUN := Color("ffd23f")
const CHARCOAL := Color("1d1d1d")
const WHITE := Color("ffffff")

# Board squares.
const SQUARE_YELLOW := Color("e39a1e")
const SQUARE_RED := Color("d9483b")
const SQUARE_BLUE := Color("1a3f8f")
# Corner brackets on the squares a player can move to; the path under the mouse is framed in
# the driver's colour (MOVE_PATH when there is none).
const MOVE_OPTION := Color("fffaf0")
const MOVE_PATH := Color(1.0, 0.55, 0.1)

# The felt mat the bonus card piles sit on, and its rim.
const CARD_MAT := Color("2f7a55")
## Bonus card accents, by value.
const CARD_7 := Color("3f9a4a")
const CARD_8 := Color("2f78d6")
const CARD_9 := SQUARE_RED
const CARD_10 := Color("e0a21a")
const CARD_MAT_EDGE := Color("6b4a2f")

# Circuit.
const ASPHALT := Color("4a4d52")
const KERB_RED := Color("d63a2f")
const KERB_WHITE := Color("ffffff")

# Island and sea.
const GRASS := Color("76b453")
const SAND := Color("e9d29a")
const CLIFF := Color("9a7552")
const CLIFF_BAND := Color("6e523a")
const SEA := Color("2c86a8")
const SHALLOWS := Color("4fb3cc")
const FOAM := Color("e6f4f7")

# Sky and sunlight: the island (world/world.tscn holds the same values) and the desert.
const SKY_TOP := Color("6fb6e6")
const SKY_HORIZON := Color("cfe8ff")
const SUN_LIGHT := Color("fff4e0")
const DESERT_SKY_TOP := Color("7fb8e0")
const DESERT_SKY_HORIZON := Color("ffe1b0")
const DESERT_SUN_LIGHT := Color("ffe2b8")
const ALPINE_SKY_TOP := Color("5b9bd5")
const ALPINE_SKY_HORIZON := Color("e4f0fb")
const ALPINE_SUN_LIGHT := Color("eef3ff")
const VOLCANIC_SKY_TOP := Color("4a9fe0")
const VOLCANIC_SKY_HORIZON := Color("d6eefa")
const VOLCANIC_SUN_LIGHT := Color("fff0d2")

# Desert: mesa, rock bands and the dunes around it.
const DESERT_TOP := Color("d6a06a")
const DESERT_RIM := Color("b47a46")
const DESERT_CLIFF := Color("b85b30")
const DESERT_BAND := Color("8a3f22")
const DESERT_BAND_LOW := Color("e08a52")
const DESERT_FLOOR := Color("f0c98a")
const DESERT_NEAR := Color("e9bb78")
const DESERT_EDGE := Color("b8743f")

# Alpine: a snowy plateau of granite above a glacier lake.
const ALPINE_TOP := Color("d3dee7")
const ALPINE_RIM := Color("aebdca")
const ALPINE_CLIFF := Color("7c8693")
const ALPINE_BAND := Color("5c6572")
const ALPINE_BAND_LOW := Color("9ba5b1")
const ALPINE_LAKE := Color("3c7ea8")
const ALPINE_NEAR := Color("86c0dc")
const ALPINE_EDGE := Color("eef7fb")

# Volcanic: a golden beach on black basalt cliffs, banded with red and ochre ash, in the Atlantic.
const VOLCANIC_TOP := Color("dcb46a")
const VOLCANIC_RIM := Color("5b524c")
const VOLCANIC_CLIFF := Color("3a3434")
const VOLCANIC_BAND := Color("9c4a2f")
const VOLCANIC_BAND_LOW := Color("c48a4c")
const VOLCANIC_SEA := Color("1d6c9c")
const VOLCANIC_NEAR := Color("3fbcc4")
const VOLCANIC_EDGE := Color("f2fafb")

# Scenery.
const CONCRETE := Color("c9ced2")
const OFF_WHITE := Color("f6f1e8")
const BUILDING := Color("eef0f2")
const DOOR := Color("39414a")
const STONE := Color("bdb6a8")
const LAMP := Color("ffe27a")
const BARK := Color("6b4a2f")
const PALM_BARK := Color("8a6440")
const LEAF_DARK := Color("3f7f36")
const LEAF := Color("4f9441")
const LEAF_LIGHT := Color("6fb25a")
const PALM_LEAF := Color("3f8f3a")
const CRAB := Color("e8553f")
const DUCK := Color("ffd23f")
const BEAK := Color("f08a24")
const GULL_BEAK := Color("f4a259")
const DICE_FACE := Color("fbfaf7")
const DICE_PIP := Color("d63a2f")
const CACTUS := Color("4f8f4a")
const CACTUS_LIGHT := Color("6fae5c")
const FLOWER := Color("ff6fa8")
const ROCK := Color("b5653a")
const ROCK_DARK := Color("8a4527")
const GRANITE := Color("8e97a3")
const GRANITE_DARK := Color("666f7c")
const PINE := Color("2f6b45")
const PINE_DARK := Color("245538")
const SNOW := Color("f8fbfd")
const COAL := Color("2a2a2e")
const CARROT := Color("f07c24")
const BASALT := Color("4a4444")
const BASALT_DARK := Color("2f2b2b")
const DRAGO_BARK := Color("b8ab92")
const DRAGO_LEAF := Color("4f8a4a")
const DRAGO_LEAF_DARK := Color("3a6d3a")
const VOLCANO := Color("7a5340")
const VOLCANO_DARK := Color("5a3c30")
const PUMICE := Color("d9c4a0")
const GOMERA_ROCK := Color("8f6c52")
const GOMERA_ROCK_DARK := Color("6e523f")
const SKIN := Color("e0a878")
const STRAW := Color("e6c770")
const SHIRT := Color("f6f1e8")
const WAISTCOAT := Color("b8322b")
const TROUSERS := Color("3a3f4a")
const WHISTLE := Color("ffffff")
const CANARY := Color("ffd83a")
const CANARY_WING := Color("e9b824")
const UMBRELLA := [Color("ff5a4e"), Color("3d8bfd"), Color("ffd23f"), Color("2bb3a0")]
const TOWEL := [Color("ff8fb1"), Color("7fd1f0"), Color("ffe27a")]
const CAMEL := Color("d9a35f")
const CAMEL_DARK := Color("a8733a")
const TUMBLEWEED := Color("a47a45")
const PUMP := Color("3b3f45")
const VULTURE := Color("3a2f2b")
const VULTURE_HEAD := Color("e8a0a0")
const CROWD := [Color("ff5a4e"), Color("3d8bfd"), Color("ffd23f"), Color("a855f7"), Color("ffffff"), Color("4d9a3f")]

# Cars.
const TYRE := Color("161616")
const RIM := Color("9aa3ad")
const SMOKE := Color(0.85, 0.85, 0.88, 0.8)
