class_name Race
extends Node3D
## The main scene: puts the world, board, camera, HUD, menus, presenter and local input
## together, and moves between the setup screen and races. The rules live in RaceSession /
## GameState; this file only composes and switches screens.

const WORLD_SCENE := preload("res://world/world.tscn")

var world: Node3D
var track: Track
var session: RaceSession
var board: BoardView
var rig: CameraRig
var hud: Hud
var setup_menu: SetupMenu
var exit_menu: ExitMenu
var presenter: RacePresenter
var input: LocalInput

var _map_path := ""


func _ready() -> void:
	UserSettings.apply()
	world = WORLD_SCENE.instantiate()
	add_child(world)
	rig = CameraRig.new()
	rig.name = "Camera"
	add_child(rig)
	var config := RaceConfig.load_last()
	_load_map(config.map_path)
	hud = Hud.new()
	add_child(hud)
	presenter = RacePresenter.new(board, hud)
	presenter.name = "Presenter"
	add_child(presenter)
	input = LocalInput.new(presenter, rig)
	input.name = "LocalInput"
	add_child(input)
	setup_menu = SetupMenu.new()
	add_child(setup_menu)
	exit_menu = ExitMenu.new()
	add_child(exit_menu)
	hud.roll_requested.connect(input.roll)
	hud.menu_requested.connect(exit_menu.open)
	hud.restart_requested.connect(restart_race)
	hud.setup_requested.connect(show_setup)
	hud.camera_requested.connect(rig.run_action)
	setup_menu.start_requested.connect(_start_from_menu)
	setup_menu.quit_requested.connect(quit_game)
	setup_menu.map_selected.connect(_preview_map)
	setup_menu.page_changed.connect(func(_p: SetupMenu.Page) -> void: _frame_menu_view())
	exit_menu.restart_requested.connect(restart_race)
	exit_menu.setup_requested.connect(show_setup)
	exit_menu.quit_requested.connect(quit_game)
	setup_menu.open(config)


## Starts a race. Returns the session, e.g. for tests and tools to drive.
func start_race(config: RaceConfig) -> RaceSession:
	if config.map_path != _map_path:
		presenter.clear()
		_load_map(config.map_path)
		presenter.board = board
	setup_menu.visible = false
	exit_menu.enabled = true
	session = RaceSession.new(config, track)
	presenter.begin(session)
	rig.reset_view()
	session.start()
	return session


## Same drivers and settings, from the start line.
func restart_race() -> void:
	if session:
		start_race(session.config)


## Abandons any race and returns to the setup screen.
func show_setup() -> void:
	exit_menu.enabled = false
	presenter.clear()
	hud.hide_game()
	var config := session.config if session else RaceConfig.load_last()
	session = null
	setup_menu.open(config)
	_frame_menu_view()


## Shows circuit `path` behind the menu.
func _preview_map(path: String) -> void:
	if path != _map_path:
		_load_map(path)
		presenter.board = board
	_frame_menu_view()


## Frames the whole circuit: centred on the title and settings screens, to the right of the
## side panel during the local game steps.
func _frame_menu_view() -> void:
	rig.reset_view()
	if not SetupMenu.STEPS.has(setup_menu.page):
		return
	var view := get_viewport().get_visible_rect().size
	var free_width := view.x - SetupMenu.SIDE_PANEL_WIDTH
	if free_width < SetupMenu.SIDE_PANEL_WIDTH * 0.5 or view.y <= 0.0:
		return  # Too narrow (or no window, in headless tests) to keep the map clear of the panel.
	# Zoom out so the circuit fits the free part of the screen, then slide it right.
	var zoom := rig.home_zoom * maxf(1.0, view.x / free_width)
	var shift := SetupMenu.SIDE_PANEL_WIDTH * 0.5 * zoom / view.y
	var yaw := CameraRig.ISO_YAW
	rig.frame(rig.home_target - Vector3(cos(yaw), 0, -sin(yaw)) * shift, zoom)


func _start_from_menu(config: RaceConfig) -> void:
	config.save_as_last()
	start_race(config)


func quit_game() -> void:
	get_tree().quit()


func _load_map(path: String) -> void:
	track = Track.load_json(path)
	var problem := track.validate()
	assert(problem == "", "Invalid circuit %s: %s" % [path, problem])
	if board:
		board.queue_free()
	board = BoardView.new()
	board.name = "Board"
	add_child(board)
	board.build(track)
	world.apply_theme(board.theme)
	rig.set_home(Vector3(0, 0, 2), board.extent() * 0.5)
	_map_path = path
