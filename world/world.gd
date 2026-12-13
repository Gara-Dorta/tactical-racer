extends Node3D
## Sky, ambient light and sun. The values in world.tscn are the island look; apply_theme()
## recolours them for the current map's setting.

@onready var _environment: Environment = $WorldEnvironment.environment
@onready var _sun: DirectionalLight3D = $Sun


func apply_theme(theme: BoardTheme) -> void:
	var sky := _environment.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color = theme.sky_top
	sky.sky_horizon_color = theme.sky_horizon
	sky.ground_horizon_color = theme.sky_horizon
	sky.ground_bottom_color = theme.sky_ground
	_sun.light_color = theme.sun_color
	_sun.light_energy = theme.sun_energy
