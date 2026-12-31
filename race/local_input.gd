class_name LocalInput
extends Node
## Turns the mouse and keyboard of this computer into actions for the local human whose turn
## it is: mark a bonus card (click it in the hand), roll (Space, the HUD button or a click on the die), move (click a lit square or press 1-6) and the move
## preview while hovering. Ignored while it is not a local human's turn or the presenter is busy.

var presenter: RacePresenter
var rig: CameraRig

var _preview_steps := 0


func _init(p_presenter: RacePresenter, p_rig: CameraRig) -> void:
	presenter = p_presenter
	rig = p_rig


func _ready() -> void:
	rig.clicked.connect(_on_clicked)
	rig.hovered.connect(_on_hovered)
	presenter.idle.connect(func() -> void: _preview_steps = 0)


func can_act() -> bool:
	var session := presenter.session
	return session != null and not presenter.busy and session.state.phase != GameState.Phase.OVER \
		and session.is_local_human(session.state.current)


func roll() -> void:
	if can_act() and presenter.session.state.can_choose():
		presenter.session.submit({"type": "roll", "player": presenter.session.state.current})


## Marks card `index` of the current hand to play with the roll, or unmarks it if it already is.
func toggle_card(index: int) -> void:
	var state := presenter.session.state if presenter.session else null
	if can_act() and state.can_choose():
		presenter.session.submit({"type": "select_card", "player": state.current,
			"card": -1 if state.selected_card == index else index})


## Chooses to stop at the next pit entry, or not.
func toggle_pit() -> void:
	var state := presenter.session.state if presenter.session else null
	if can_act() and state.can_choose():
		presenter.session.submit({"type": "select_pit", "player": state.current,
			"on": not state.current_player().pit_wanted})


func move(steps: int) -> void:
	if can_act() and presenter.session.state.phase == GameState.Phase.MOVE:
		presenter.session.submit({"type": "move", "player": presenter.session.state.current, "steps": steps})


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"roll"):
		roll()
		return
	for n in range(1, GameState.DICE_SIDES + 1):
		if event.is_action_pressed(StringName("move_%d" % n)):
			move(n)
			return


func _on_clicked(screen_position: Vector2) -> void:
	var steps := _steps_under(screen_position)
	if steps > 0:
		move(steps)


func _on_hovered(screen_position: Vector2) -> void:
	if not can_act() or presenter.session.state.phase != GameState.Phase.MOVE:
		return
	var steps := _steps_under(screen_position)
	if steps == _preview_steps:
		return
	_preview_steps = steps
	presenter.preview_move(steps)


## How many squares ahead of the current car the square under the mouse is (0 if none or illegal).
func _steps_under(screen_position: Vector2) -> int:
	var session := presenter.session
	if session == null or session.state.phase != GameState.Phase.MOVE:
		return 0
	var cam := rig.camera
	var from := cam.project_ray_origin(screen_position)
	var query := PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(screen_position) * 500.0,
		1 << (BoardView.SQUARE_PICK_LAYER - 1))
	var hit := rig.get_world_3d().direct_space_state.intersect_ray(query)
	var square := BoardView.square_of(hit.get("collider"))
	if square < 0:
		return 0
	# Of the squares it could go to, the one there: a pit lane square and the road square beside it
	# can have the same number, so the right kind first.
	var state := session.state
	var in_pit := BoardView.is_pit_square(hit.get("collider"))
	var other := 0
	for option in state.move_options():
		var steps: int = option["steps"]
		if posmod(state.progress_after(state.current, steps), session.track.size()) != square:
			continue
		if option["pit"].back() == in_pit:
			return steps
		other = steps
	return other if session.track.pit_extra() == 0 else 0
