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
var console: DevConsole

## The setup the menu opens with. app/boot.gd passes the last race; otherwise the defaults.
var initial_config := RaceConfig.new()
## Whether starting a race from the menu saves its setup for next time (on in the game, off
## in tools and tests).
var remembers_setups := false

var _map_path := ""


func _ready() -> void:
	world = WORLD_SCENE.instantiate()
	add_child(world)
	rig = CameraRig.new()
	rig.name = "Camera"
	add_child(rig)
	_show_map(initial_config.map_path)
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
	console = DevConsole.new(func() -> RaceSession: return session)
	console.name = "DevConsole"
	add_child(console)
	hud.roll_requested.connect(input.roll)
	hud.card_clicked.connect(input.toggle_card)
	hud.power_requested.connect(input.toggle_power)
	hud.pit_requested.connect(input.toggle_pit)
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
	setup_menu.open(initial_config)


## Starts a race. Returns the session, e.g. for tests and tools to drive.
func start_race(config: RaceConfig) -> RaceSession:
	presenter.clear()
	_show_map(config.map_path)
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
	var config := session.config if session else initial_config
	session = null
	setup_menu.open(config)
	_frame_menu_view()


## Shows circuit `path` behind the menu.
func _preview_map(path: String) -> void:
	_show_map(path)
	_frame_menu_view()


## Frames the whole circuit, clear of the menu's panel.
func _frame_menu_view() -> void:
	rig.frame_home_beside(setup_menu.covered_width())


func _start_from_menu(config: RaceConfig) -> void:
	if remembers_setups:
		config.save_as_last()
	initial_config = config
	start_race(config)


func quit_game() -> void:
	get_tree().quit()


## Builds the board for circuit `path` (from MapCatalog) unless it is already showing. An
## unknown path, e.g. from an old save, falls back to the first circuit.
func _show_map(path: String) -> void:
	if path == _map_path and board:
		return
	track = MapCatalog.find(path)
	if track == null:
		push_warning("Race: no circuit %s, using the first one" % path)
		track = MapCatalog.all()[0]
	if board:
		board.queue_free()
	board = BoardView.new()
	board.name = "Board"
	add_child(board)
	board.build(track)
	world.apply_theme(board.theme)
	rig.set_home(Vector3(0, 0, 2), board.extent() * 0.5)
	_map_path = path
	if presenter:
		presenter.board = board
