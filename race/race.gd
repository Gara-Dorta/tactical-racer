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
## The folder of the save slots (app/boot.gd sets SavedGame.DIR). Empty: no saving, so tools
## and tests leave the player's saves alone unless they pick a folder.
var save_dir := "":
	set(value):
		save_dir = value
		if exit_menu:
			exit_menu.slots.dir = value
			setup_menu.load_slots.dir = value
			setup_menu.title.set_can_load(SavedGame.any(value))

var _map_path := ""
## Something happened in the race since it was started, loaded or last saved.
var _unsaved := false


func _ready() -> void:
	world = WORLD_SCENE.instantiate()
	add_child(world)
	rig = CameraRig.new()
	rig.name = "Camera"
	add_child(rig)
	_show_map(initial_config.map_path)
	hud = Hud.new()
	add_child(hud)
	hud.minimap.rig = rig
	presenter = RacePresenter.new(board, hud)
	presenter.name = "Presenter"
	add_child(presenter)
	presenter.focus_changed.connect(rig.follow)
	presenter.close_up.connect(rig.close_up)
	presenter.trick_close_up.connect(rig.close_up.bind(CameraRig.TRICK_ZOOM))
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
	hud.pit_requested.connect(input.toggle_pit)
	hud.menu_requested.connect(exit_menu.open)
	hud.restart_requested.connect(restart_race)
	hud.setup_requested.connect(request_leave.bind(ExitMenu.Leave.SETUP))
	hud.camera_requested.connect(rig.run_action)
	setup_menu.start_requested.connect(_start_from_menu)
	setup_menu.quit_requested.connect(quit_game)
	setup_menu.load_requested.connect(load_game)
	setup_menu.map_selected.connect(_preview_map)
	setup_menu.page_changed.connect(func(_p: SetupMenu.Page) -> void: _frame_menu_view())
	save_dir = save_dir  # Hands it to the menus' slot lists.
	exit_menu.can_save = func() -> bool: return session != null and not save_dir.is_empty() \
		and session.state.phase != GameState.Phase.OVER
	exit_menu.save_requested.connect(save_game)
	exit_menu.restart_requested.connect(restart_race)
	exit_menu.leave_requested.connect(request_leave)
	exit_menu.leave_confirmed.connect(leave)
	setup_menu.open(initial_config)


## Starts a race. Returns the session, e.g. for tests and tools to drive.
func start_race(config: RaceConfig) -> RaceSession:
	_begin_session(config, {})
	session.start()
	return session


## Saves the race to save slot `slot`, replacing what was there. Returns whether it worked.
func save_game(slot: int) -> bool:
	var path := SavedGame.slot_path(save_dir, slot)
	var saved := session != null and not path.is_empty() and SavedGame.write(path, session)
	if saved:
		_unsaved = false
	exit_menu.show_save_result(saved, slot)
	return saved


## Carries on the race saved in slot `slot`. Returns the session, or null when there is no
## save there (or it is for a circuit that no longer exists).
func load_game(slot: int) -> RaceSession:
	var saved := SavedGame.read(SavedGame.slot_path(save_dir, slot))
	if saved.is_empty() or MapCatalog.find((saved["config"] as RaceConfig).map_path) == null:
		setup_menu.go_to(SetupMenu.Page.TITLE)
		setup_menu.title.note.text = tr("The saved game could not be loaded.")
		return null
	initial_config = saved["config"]
	_begin_session(saved["config"], saved["state"])
	session.resume()
	_unsaved = false
	return session


func _begin_session(config: RaceConfig, saved_state: Dictionary) -> void:
	presenter.clear()
	_show_map(config.map_path)
	setup_menu.visible = false
	exit_menu.enabled = true
	session = RaceSession.new(config, track, saved_state)
	session.events_applied.connect(func(_events: Array[Dictionary]) -> void: _unsaved = true)
	rig.reset_view()
	presenter.begin(session)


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


## Quits or goes back to the setup screen, but first offers to save a race that has changed
## since it was last saved.
func request_leave(how: ExitMenu.Leave) -> void:
	if needs_saving():
		exit_menu.ask_before_leaving(how)
	else:
		leave(how)


## Quits or goes back to the setup screen, now.
func leave(how: ExitMenu.Leave) -> void:
	if how == ExitMenu.Leave.QUIT:
		quit_game()
	else:
		exit_menu.close()
		show_setup()


## A race is on, can be saved, and has changed since it was started, loaded or saved.
func needs_saving() -> bool:
	return _unsaved and exit_menu.can_save.call()


func quit_game() -> void:
	get_tree().quit()


## Closing the window goes through request_leave too (app/boot.gd turns off auto_accept_quit).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not get_tree().auto_accept_quit:
		request_leave(ExitMenu.Leave.QUIT)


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
