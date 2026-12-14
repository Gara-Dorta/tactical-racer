class_name BoardTheme
extends RefCounted
## The look of a map's setting: the plateau the circuit sits on, what surrounds it, and the
## sky and sun. A map file picks one by name with "theme"; add a preset in named() for more.

var id := "island"
## Plateau: top surface, its rim, and the cliff with a darker band of rock.
var top := Palette.GRASS
var rim := Palette.SAND
var cliff := Palette.CLIFF
var cliff_band := Palette.CLIFF_BAND
## Second band of rock, lower down; transparent for none.
var cliff_band_low := Color(0, 0, 0, 0)
## The ground or water around the plateau, a lighter ring next to it, and the edge line.
var base := Palette.SEA
var base_roughness := 0.12
var base_metallic := 0.05
var near_base := Palette.SHALLOWS
var edge := Palette.FOAM
## Sky and sun.
var sky_top := Palette.SKY_TOP
var sky_horizon := Palette.SKY_HORIZON
var sky_ground := Palette.SEA
var sun_color := Palette.SUN_LIGHT
var sun_energy := 1.45


static func named(theme_id: String) -> BoardTheme:
	var t := BoardTheme.new()
	match theme_id:
		"desert":
			t.id = "desert"
			t.top = Palette.DESERT_TOP
			t.rim = Palette.DESERT_RIM
			t.cliff = Palette.DESERT_CLIFF
			t.cliff_band = Palette.DESERT_BAND
			t.cliff_band_low = Palette.DESERT_BAND_LOW
			t.base = Palette.DESERT_FLOOR
			t.base_roughness = 0.95
			t.base_metallic = 0.0
			t.near_base = Palette.DESERT_NEAR
			t.edge = Palette.DESERT_EDGE
			t.sky_top = Palette.DESERT_SKY_TOP
			t.sky_horizon = Palette.DESERT_SKY_HORIZON
			t.sky_ground = Palette.DESERT_FLOOR
			t.sun_color = Palette.DESERT_SUN_LIGHT
			t.sun_energy = 1.6
		"alpine":
			t.id = "alpine"
			t.top = Palette.ALPINE_TOP
			t.rim = Palette.ALPINE_RIM
			t.cliff = Palette.ALPINE_CLIFF
			t.cliff_band = Palette.ALPINE_BAND
			t.cliff_band_low = Palette.ALPINE_BAND_LOW
			t.base = Palette.ALPINE_LAKE
			t.base_roughness = 0.08
			t.base_metallic = 0.1
			t.near_base = Palette.ALPINE_NEAR
			t.edge = Palette.ALPINE_EDGE
			t.sky_top = Palette.ALPINE_SKY_TOP
			t.sky_horizon = Palette.ALPINE_SKY_HORIZON
			t.sky_ground = Palette.ALPINE_LAKE
			t.sun_color = Palette.ALPINE_SUN_LIGHT
			t.sun_energy = 1.15
		"volcanic":
			t.id = "volcanic"
			t.top = Palette.VOLCANIC_TOP
			t.rim = Palette.VOLCANIC_RIM
			t.cliff = Palette.VOLCANIC_CLIFF
			t.cliff_band = Palette.VOLCANIC_BAND
			t.cliff_band_low = Palette.VOLCANIC_BAND_LOW
			t.base = Palette.VOLCANIC_SEA
			t.base_roughness = 0.1
			t.base_metallic = 0.08
			t.near_base = Palette.VOLCANIC_NEAR
			t.edge = Palette.VOLCANIC_EDGE
			t.sky_top = Palette.VOLCANIC_SKY_TOP
			t.sky_horizon = Palette.VOLCANIC_SKY_HORIZON
			t.sky_ground = Palette.VOLCANIC_SEA
			t.sun_color = Palette.VOLCANIC_SUN_LIGHT
			t.sun_energy = 1.4
		"island", "":
			pass
		_:
			push_warning("BoardTheme: unknown theme %s, using island" % theme_id)
	return t
