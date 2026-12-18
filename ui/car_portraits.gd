class_name CarPortraits
extends Node
## A small photo studio: one off-screen viewport per livery, each holding a parked car in those
## colours, drawn once. Menus show the photos (texture_of) instead of plain colour swatches.

## Pixels of each photo; screens scale it down, so it stays sharp.
const SIZE := Vector2i(192, 128)

var _viewports: Array[SubViewport] = []


func _ready() -> void:
	for livery: Dictionary in RaceConfig.LIVERIES:
		_viewports.append(_studio(livery["color"], livery["helmet"]))


## The photo of the car in RaceConfig.LIVERIES[livery].
func texture_of(livery: int) -> Texture2D:
	return _viewports[livery].get_texture()


func _studio(color: Color, helmet: Color) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Palette.SKY_HORIZON
	env.ambient_light_energy = 0.7
	var world := WorldEnvironment.new()
	world.environment = env
	viewport.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Palette.SUN_LIGHT
	sun.rotation_degrees = Vector3(-55, -30, 0)
	viewport.add_child(sun)
	var car := CarView.new()
	car.build(color, helmet)
	car.process_mode = Node.PROCESS_MODE_DISABLED  # A still photo: no wobbling helmet.
	# Nose to the left, turned a little towards the camera.
	car.rotation_degrees.y = 112
	viewport.add_child(car)
	var camera := Camera3D.new()
	camera.fov = 27
	camera.position = Vector3(0, 1.5, 2.6)
	viewport.add_child(camera)
	camera.look_at(Vector3(-0.1, 0.3, 0))
	return viewport
