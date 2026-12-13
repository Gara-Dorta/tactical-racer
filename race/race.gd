class_name Race
extends Node3D
## The main scene: puts the world, board, camera, HUD, presenter and local input together and
## starts races. The rules live in RaceSession / GameState; this file only composes.

const WORLD_SCENE := preload("res://world/world.tscn")
const DEFAULT_MAP := "res://maps/cliffside.json"

var track: Track
var session: RaceSession
var board: BoardView
var rig: CameraRig
var hud: Hud
var presenter: RacePresenter
var input: LocalInput

var _map_path := ""


func _ready() -> void:
	add_child(WORLD_SCENE.instantiate())
	rig = CameraRig.new()
	rig.name = "Camera"
	add_child(rig)
	_load_map(DEFAULT_MAP)
	hud = Hud.new()
	add_child(hud)
	presenter = RacePresenter.new(board, hud)
	presenter.name = "Presenter"
	add_child(presenter)
	input = LocalInput.new(presenter, rig)
	input.name = "LocalInput"
	add_child(input)
	hud.start_requested.connect(func(n: int) -> void: start_race(RaceConfig.local_hot_seat(n)))
	hud.roll_requested.connect(input.roll)
	hud.restart_requested.connect(hud.show_setup)
	hud.camera_requested.connect(rig.run_action)


## Starts a race on the loaded map. Returns the session, e.g. for tests and tools to drive.
func start_race(config: RaceConfig) -> RaceSession:
	if config.map_path != _map_path:
		presenter.clear()
		_load_map(config.map_path)
		presenter.board = board
	session = RaceSession.new(config, track)
	presenter.begin(session)
	rig.reset_view()
	session.start()
	return session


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
	rig.set_home(Vector3(0, 0, 2), board.extent() * 0.5)
	_map_path = path
