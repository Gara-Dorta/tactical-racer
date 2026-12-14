class_name RacePresenter
extends Node
## Plays the session's events back on screen, one at a time: dice spins, car hops, messages.
## The rules change instantly; this keeps the board and HUD in step with them, in order.
## While `busy`, local input is ignored.

signal idle

const LANE_SPACING := 0.46

var session: RaceSession
var board: BoardView
var hud: Hud
var cars: Array[CarView] = []
var busy := false

var _queue: Array[Dictionary] = []
## Bumped by clear(), so playback left over from an abandoned race stops.
var _generation := 0


func _init(p_board: BoardView, p_hud: Hud) -> void:
	board = p_board
	hud = p_hud


## Builds the cars for a new session and starts listening to it.
func begin(p_session: RaceSession) -> void:
	clear()
	session = p_session
	session.events_applied.connect(present)
	for controller in session.controllers:
		controller.wait_for_view = wait_until_idle
	for i in session.config.seats.size():
		var seat: Dictionary = session.config.seats[i]
		var car := CarView.new()
		car.name = "Car%d" % (i + 1)
		board.add_child(car)
		car.build(seat["color"], seat["helmet"])
		car.place(car_spot(i, 0), board.travel_direction(0))
		cars.append(car)
	board.card_piles.show_piles(session.state.draw_pile.size(), session.state.discard_pile)
	hud.set_fuel_capacity(session.config.start_fuel)
	hud.show_game()


func clear() -> void:
	if session and session.events_applied.is_connected(present):
		session.events_applied.disconnect(present)
	session = null
	_generation += 1
	busy = false
	for car in cars:
		car.queue_free()
	cars.clear()
	_queue.clear()
	board.clear_options()
	board.card_piles.reset()


## Returns once everything queued so far has been shown (straight away when nothing is).
func wait_until_idle() -> void:
	while busy:
		await idle


func present(events: Array[Dictionary]) -> void:
	_queue.append_array(events)
	if not busy:
		_play()


## Where a car sits on a square: each seat keeps its own lane, so cars sharing a square stand
## side by side.
func car_spot(player: int, progress: int) -> Vector3:
	var lanes := session.config.seats.size()
	var offset := (player - (lanes - 1) * 0.5) * LANE_SPACING
	var forward := board.travel_direction(progress)
	var side := Vector3(-forward.z, 0, forward.x)
	return board.square_position(progress) + side * offset


func _play() -> void:
	busy = true
	var generation := _generation
	while not _queue.is_empty():
		await _show(_queue.pop_front())
		if generation != _generation:
			return
	busy = false
	var state := session.state if session else null
	if state and state.phase != GameState.Phase.OVER:
		_refresh(session.is_local_human(state.current))
		if state.phase == GameState.Phase.MOVE:
			_show_move_options()
	idle.emit()


func _show(event: Dictionary) -> void:
	var state := session.state
	match event["type"]:
		"turn_started":
			_refresh(false)
		"card_selected":
			await hud.show_selected_card(event["card"])
		"dice_rolled":
			await hud.animate_roll(event["value"])
		"card_played":
			var drop := board.card_piles.screen_spot(board.card_piles.discard_drop_point())
			await hud.animate_play_card(event["card"], event["value"], drop["center"], drop["scale"])
			await board.card_piles.drop_on_discard(event["value"])
		"six_rolled":
			await hud.animate_six(event["count"])
		"deck_reshuffled":
			hud.set_message(tr("The deck is empty: shuffling the discard pile"))
			await board.card_piles.animate_reshuffle(event["count"])
		"card_drawn":
			hud.set_message(tr("Another three sixes: %s draws a bonus card!") % session.driver_name(event["player"]))
			var card := await board.card_piles.take_from_deck()
			var lift := board.card_piles.screen_spot(card.global_position)
			card.queue_free()
			await hud.animate_draw_card(event["value"], lift["center"], lift["scale"])
		"car_moved":
			board.clear_options()
			await _animate_move(event["player"], event["from"], event["to"], event["costs"])
		"player_stranded":
			hud.set_message(tr("%s is out of petrol!") % session.driver_name(event["player"]))
			await get_tree().create_timer(1.2, false).timeout
		"race_over":
			var w: int = event["winner"]
			_refresh(false)
			hud.show_game_over(tr("Nobody made it home. Everyone is out of petrol!") if w < 0
				else tr("%s wins the %s!") % [session.driver_name(w), tr(session.track.name)])


## Brings the HUD and the board's card piles up to date with the rules.
func _refresh(can_act: bool) -> void:
	hud.refresh(session, can_act)
	board.card_piles.show_piles(session.state.draw_pile.size(), session.state.discard_pile)


func _show_move_options() -> void:
	var state := session.state
	var options := []
	for steps in state.legal_steps():
		options.append({"square": posmod(state.current_player().progress + steps, session.track.size()),
			"steps": steps, "cost": state.move_cost(state.current, steps)})
	board.show_options(options, state.current_player().color)


func _animate_move(player: int, from: int, to: int, costs: Array) -> void:
	var points: Array[Vector3] = []
	var directions: Array[Vector3] = []
	for progress in range(from + 1, to + 1):
		points.append(car_spot(player, progress))
		directions.append(board.travel_direction(progress))
	var step_costs: Array[int] = []
	step_costs.assign(costs)
	await cars[player].hop_along(points, directions, step_costs)
