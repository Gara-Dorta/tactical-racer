extends Node3D
## Wires the race together: rules (GameState), seats (PlayerControllers), the 3D board and cars,
## the camera and the HUD.
##
## GameState changes instantly; its signals are queued here and played back one at a time
## (dice spin, car hops), so the screen never runs ahead of or behind the rules. Input from a
## local human is accepted only on their turn and when nothing is animating.

const TRACK_PATH := "res://maps/cliffside.json"
const START_FUEL := 120
const LANE_SPACING := 0.46
const DRIVERS := [
	{"name": "Rusty Gasket", "color": Color("ff5a4e"), "helmet": Color("ffd23f")},
	{"name": "Penny Pitstop", "color": Color("3d8bfd"), "helmet": Color("ffffff")},
	{"name": "Vroom Vroomski", "color": Color("a855f7"), "helmet": Color("7cc46a")},
	{"name": "Dotty Diesel", "color": Color("f97316"), "helmet": Color("3d8bfd")},
]

var track: Track
var state: GameState
var controllers: Array[PlayerController] = []
var board: BoardView
var cars: Array[CarView] = []
var rig: CameraRig
var hud: Hud
var rng := RandomNumberGenerator.new()

var _events: Array = []
var _presenting := false
var _preview_steps := 0


func _ready() -> void:
	rng.randomize()
	_build_environment()
	track = Track.load_json(TRACK_PATH)
	var problem := track.validate()
	assert(problem == "", "Invalid circuit: " + problem)
	board = BoardView.new()
	add_child(board)
	board.build(track)
	rig = CameraRig.new()
	add_child(rig)
	rig.set_home(Vector3(0, 0, 2), board.extent() * 0.5)
	rig.clicked.connect(_on_board_clicked)
	rig.hovered.connect(_on_board_hovered)
	hud = Hud.new()
	add_child(hud)
	hud.start_requested.connect(_start_race)
	hud.roll_requested.connect(_request_roll)
	hud.restart_requested.connect(func() -> void: hud.show_setup())
	hud.camera_requested.connect(_on_camera_requested)


func _start_race(player_count: int) -> void:
	for car in cars:
		car.queue_free()
	cars.clear()
	controllers.clear()
	_events.clear()
	board.clear_options()
	var roster := []
	for i in player_count:
		roster.append(DRIVERS[i])
		var controller := LocalHumanController.new()
		controller.submit = _submit
		controllers.append(controller)
	state = GameState.new()
	state.setup(track, roster, START_FUEL)
	state.turn_started.connect(func(p: int) -> void: _enqueue("turn", [p]))
	state.dice_rolled.connect(func(p: int, v: int) -> void: _enqueue("rolled", [p, v]))
	state.car_moved.connect(func(p: int, a: int, b: int, c: int) -> void: _enqueue("moved", [p, a, b, c]))
	state.player_stranded.connect(func(p: int) -> void: _enqueue("stranded", [p]))
	state.game_over.connect(func(w: int) -> void: _enqueue("over", [w]))
	for i in player_count:
		var car := CarView.new()
		add_child(car)
		car.build(DRIVERS[i]["color"], DRIVERS[i]["helmet"])
		car.place(_car_spot(i, 0), board.travel_direction(0))
		cars.append(car)
	hud.set_fuel_capacity(START_FUEL)
	hud.show_game()
	rig.reset_view()
	state.start()


## Applies an action for the current player, from any seat type.
func _submit(action: Dictionary) -> bool:
	if state == null or _presenting:
		return false
	return state.apply_action(action)


func _human_can_act() -> bool:
	return state != null and not _presenting and state.phase != GameState.Phase.OVER \
		and controllers[state.current].is_local_human()


func _request_roll() -> void:
	if _human_can_act() and state.phase == GameState.Phase.ROLL:
		# The dice value is decided here; an online host would decide it and send the action.
		_submit({"type": "roll", "value": rng.randi_range(1, GameState.DICE_SIDES)})


func _request_move(steps: int) -> void:
	if _human_can_act() and state.phase == GameState.Phase.MOVE:
		_submit({"type": "move", "steps": steps})


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_SPACE:
		_request_roll()
	elif key >= KEY_1 and key <= KEY_6:
		_request_move(key - KEY_0)


func _on_board_clicked(screen_position: Vector2) -> void:
	var steps := _steps_under(screen_position)
	if steps > 0:
		_request_move(steps)


func _on_board_hovered(screen_position: Vector2) -> void:
	if not _human_can_act() or state.phase != GameState.Phase.MOVE:
		return
	var steps := _steps_under(screen_position)
	if steps != _preview_steps:
		_preview_steps = steps
		board.set_preview(steps)
		if steps > 0:
			hud.set_message("Move %d: %s = %d cl" % [steps, _cost_breakdown(steps), state.move_cost(state.current, steps)])
		else:
			hud.refresh(state, true)


## How many squares ahead of the current car the square under the mouse is (0 if none or illegal).
func _steps_under(screen_position: Vector2) -> int:
	if state == null or state.phase != GameState.Phase.MOVE:
		return 0
	var cam := rig.camera
	var from := cam.project_ray_origin(screen_position)
	var query := PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(screen_position) * 500.0,
		1 << (BoardView.SQUARE_PICK_LAYER - 1))
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not hit["collider"].has_meta("square"):
		return 0
	var square: int = hit["collider"].get_meta("square")
	var steps := posmod(square - state.current_player().progress, track.size())
	return steps if state.legal_steps().has(steps) else 0


func _cost_breakdown(steps: int) -> String:
	var parts: PackedStringArray = []
	for cost in FuelRules.step_costs(state.path_colors(state.current, steps)):
		parts.append(str(cost))
	return " + ".join(parts)


func _on_camera_requested(action: String) -> void:
	match action:
		"orbit_left":
			rig.orbit_step(-1)
		"orbit_right":
			rig.orbit_step(1)
		"zoom_in":
			rig.zoom_step(-1)
		"zoom_out":
			rig.zoom_step(1)
		"reset":
			rig.reset_view()


# --- Presentation queue -------------------------------------------------------------------

func _enqueue(kind: String, args: Array) -> void:
	_events.append([kind, args])
	if not _presenting:
		_pump()


func _pump() -> void:
	_presenting = true
	while not _events.is_empty():
		var event: Array = _events.pop_front()
		await _present(event[0], event[1])
	_presenting = false
	if state and state.phase != GameState.Phase.OVER:
		hud.refresh(state, _human_can_act())
		if state.phase == GameState.Phase.MOVE:
			_show_move_options()


func _present(kind: String, args: Array) -> void:
	match kind:
		"turn":
			var p: int = args[0]
			hud.refresh(state, false)
			controllers[p].on_turn_started(state, p)
		"rolled":
			await hud.animate_roll(args[1])
			controllers[args[0]].on_dice_rolled(state, args[0], args[1])
		"moved":
			board.clear_options()
			_preview_steps = 0
			await _animate_move(args[0], args[1], args[2])
		"stranded":
			hud.set_message("%s is out of petrol!" % state.players[args[0]].name)
			await get_tree().create_timer(1.2).timeout
		"over":
			var w: int = args[0]
			hud.refresh(state, false)
			hud.show_game_over("Nobody made it home. Everyone is out of petrol!" if w < 0
				else "%s wins the %s!" % [state.players[w].name, track.name])


func _show_move_options() -> void:
	var options := []
	var p := state.current_player()
	for steps in state.legal_steps():
		options.append({"square": posmod(p.progress + steps, track.size()), "steps": steps,
			"cost": state.move_cost(state.current, steps)})
	board.show_options(options)
	_preview_steps = 0


func _animate_move(player: int, from: int, to: int) -> void:
	var points: Array[Vector3] = []
	var directions: Array[Vector3] = []
	var smoke: Array[int] = []
	var start_fuel_costs := FuelRules.step_costs(_colors_between(from, to))
	for progress in range(from + 1, to + 1):
		points.append(_car_spot(player, progress))
		directions.append(board.travel_direction(progress))
	for cost in start_fuel_costs:
		smoke.append(cost)
	await cars[player].hop_along(points, directions, smoke)


func _colors_between(from: int, to: int) -> Array[int]:
	var out: Array[int] = []
	for progress in range(from + 1, to + 1):
		out.append(track.color_at(progress))
	return out


## Where a car sits on a square: each player keeps a lane so cars sharing a square stand side by side.
func _car_spot(player: int, progress: int) -> Vector3:
	var lanes := cars.size() if not cars.is_empty() else controllers.size()
	lanes = maxi(lanes, controllers.size())
	var offset := (player - (lanes - 1) * 0.5) * LANE_SPACING
	var forward := board.travel_direction(progress)
	var side := Vector3(-forward.z, 0, forward.x)
	return board.square_position(progress) + side * offset


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("6fb6e6")
	sky_material.sky_horizon_color = Color("cfe8ff")
	sky_material.ground_horizon_color = Color("cfe8ff")
	sky_material.ground_bottom_color = Color("2c86a8")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.5
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-55), deg_to_rad(-35), 0)
	sun.light_energy = 1.45
	sun.light_color = Color("fff4e0")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	add_child(sun)
