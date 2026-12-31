class_name RacePresenter
extends Node
## Plays the session's events back on screen, one at a time: dice spins, cars driving, messages.
## The rules change instantly; this keeps the board and HUD in step with them, in order.
## While `busy`, local input is ignored.

signal idle
## The car the action is about changed (null when the race is cleared): the camera follows it.
signal focus_changed(car: CarView)
## A closer look at the car in focus: zoom in to `zoom` (CameraRig.CLOSE_UP_ZOOM for a pit stop,
## TRICK_ZOOM for a drive with overtaking tricks), or back out (0).
signal close_up(zoom: float)

## In _at: a car not shown anywhere yet.
const UNPLACED := -1000000
## Points a car drives through along a slip road to or from the pit lane.
const SLIP_POINTS := 4
## The sound an event starts with: [effect, pitch jitter] (0 for a jingle at its own pitch). Sounds
## that depend on more than the event's kind, or wait for an animation, are played where they happen.
const EVENT_SOUNDS := {
	"card_selected": [&"card_select", 0.04], "card_played": [&"card_play", 0.04],
	"card_drawn": [&"card_draw", 0.04], "power_used": [&"power_used", 0.04],
	"six_rolled": [&"dice_six", 0.0], "one_rolled": [&"dice_one", 0.0],
	"skid": [&"tyre_skid", 0.04], "tyres_worn": [&"tyre_squeal", 0.04],
	"back_on_track": [&"back_on_track", 0.04], "player_stranded": [&"engine_sputter", 0.04],
	"player_blocked": [&"car_blocked", 0.04], "player_finished": [&"player_finished", 0.0],
	"race_over": [&"race_over", 0.0],
	"spin_reshuffled": [&"deck_shuffle", 0.04], "deck_reshuffled": [&"deck_shuffle", 0.04],
	"car_shifted": [&"cheat", 0.04], "fuel_set": [&"cheat", 0.04], "counter_set": [&"cheat", 0.04],
}

var session: RaceSession
var board: BoardView
var hud: Hud
var cars: Array[CarView] = []
var busy := false

var _queue: Array[Dictionary] = []
## Where each car is shown (progress), the lane it took on that space, and which verge it is
## shown on: 0 none (on the road), 1 the right (gone off track for a turn), -1 the left
## (finished or out of petrol: out of everyone's way).
var _at: Array[int] = []
var _lane: Array[int] = []
var _verge: Array[int] = []
## Whether each car is shown in the pit lane.
var _in_pit: Array[bool] = []
## Bumped by clear(), so playback left over from an abandoned race stops.
var _generation := 0


func _init(p_board: BoardView, p_hud: Hud) -> void:
	board = p_board
	hud = p_hud


## Builds the cars for a new session and starts listening to it. A loaded race can be
## anywhere, so this rebuilds from the state the view state the event handlers in _show() set
## up step by step (_at, _lane, _verge, _in_pit); each car then stands at its rest spot, as it
## does after every event. tests/smoke_test.gd (_test_resume_view) checks that they agree.
func begin(p_session: RaceSession) -> void:
	clear()
	session = p_session
	session.events_applied.connect(present)
	for controller in session.controllers:
		controller.wait_for_view = wait_until_idle
	var seats := session.config.seats.size()
	var players := session.state.players
	_at.resize(seats)
	_at.fill(UNPLACED)
	_lane.resize(seats)
	_lane.fill(0)
	_verge.resize(seats)
	_in_pit.resize(seats)
	for i in seats:
		var p := players[i]
		# All false at the start; a restored race (RaceSession.resume) can be anywhere.
		_verge[i] = 1 if p.off_track else (-1 if p.finished or p.stranded else 0)
		_in_pit[i] = p.in_pit
	# Cars sharing a space take its lanes in the order they got there (on the grid, by power).
	var by_arrival := range(seats)
	by_arrival.sort_custom(func(a: int, b: int) -> bool:
		if players[a].arrived != players[b].arrived:
			return players[a].arrived < players[b].arrived
		return players[a].power > players[b].power if players[a].power != players[b].power else a < b)
	for i: int in by_arrival:
		_arrive(i, players[i].progress)
	for i in seats:
		var livery := RaceConfig.livery_of(session.config.seats[i])
		var car := CarView.new()
		car.name = "Car%d" % (i + 1)
		board.add_child(car)
		car.build(livery["color"], livery["helmet"])
		cars.append(car)
		_place_at_rest(i)
	var box_colors := []
	for box in Track.PIT_BOXES:
		box_colors.append([])
	for i in seats:
		box_colors[players[i].pit_box].append(cars[i].team_color)
	board.paint_pit_garages(box_colors)
	board.card_piles.show_piles(session.state.draw_pile.size(), session.state.discard_pile)
	board.card_piles.show_spin_piles(session.state.spin_pile.size(), session.state.spin_discard)
	hud.minimap.show_race(board, cars)
	hud.set_fuel_capacity(session.config.start_fuel(session.track))
	hud.show_game()
	focus_changed.emit(cars[session.state.current])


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
	close_up.emit(0.0)
	focus_changed.emit(null)


## Returns once everything queued so far has been shown (straight away when nothing is).
func wait_until_idle() -> void:
	while busy:
		await idle


func present(events: Array[Dictionary]) -> void:
	_queue.append_array(events)
	if not busy:
		_play()


## Where a car stands on a space: in the lane it took there, behind its mark on the starting grid.
func car_spot(player: int, progress: int) -> Vector3:
	if _in_pit[player]:
		# Two cars can share a box: one a little ahead of the other.
		return board.pit_position(progress, 0.62 if player % 2 == 0 else 0.38)
	var lanes := session.track.lanes_at(progress)
	var lane := mini(_lane[player], lanes - 1)
	return board.grid_position(progress, lane) if progress < 0 else board.lane_position(progress, lane, lanes)


## Where `player`'s car stands between events, from the view state: on its verge, or at its
## car_spot().
func rest_spot(player: int) -> Vector3:
	if _verge[player] != 0:
		return board.verge_position(_at[player], _verge[player])
	return car_spot(player, _at[player])


## Puts `player`'s car at its rest spot at once, facing down the road.
func _place_at_rest(player: int) -> void:
	cars[player].place(rest_spot(player), _facing(player, _at[player]))


## Which way `player`'s car faces on the space reached after `progress`, on the road or in the
## pit lane.
func _facing(player: int, progress: int) -> Vector3:
	return board.pit_direction(progress) if _in_pit[player] else board.travel_direction(progress)


## The cars shown on the space reached after `progress`, leaving out `ignore`: the view's copy
## of GameState.cars_on(), over where the cars are shown (playback lags the rules).
func _cars_shown_on(progress: int, ignore: int) -> Array[int]:
	var size := session.track.size()
	var out: Array[int] = []
	for i in _at.size():
		if i != ignore and _at[i] != UNPLACED and _verge[i] == 0 and not _in_pit[i] \
				and posmod(_at[i], size) == posmod(progress, size):
			out.append(i)
	return out


## The car arrives on the space after `progress`: it takes the first lane nobody else is in.
func _arrive(player: int, progress: int) -> void:
	var taken := _taken_lanes(progress, player)
	_lane[player] = 0
	while taken.has(_lane[player]):
		_lane[player] += 1
	_at[player] = progress


## The lanes (keys) of the cars shown on the space after `progress`, leaving out `ignore`.
func _taken_lanes(progress: int, ignore: int) -> Dictionary:
	var taken := {}
	for i in _cars_shown_on(progress, ignore):
		taken[_lane[i]] = true
	return taken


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
		refresh_view(session.is_local_human(state.current))
		if state.phase == GameState.Phase.MOVE:
			_show_move_options()
	idle.emit()


## Plays one event. Per-car view state set here must also be rebuilt from the state in begin().
func _show(event: Dictionary) -> void:
	var state := session.state
	var about: int = event.get("player", -1)
	if about >= 0 and about < cars.size():
		focus_changed.emit(cars[about])
	var sound: Array = EVENT_SOUNDS.get(event["type"], [])
	if not sound.is_empty():
		Audio.play(sound[0], 0.0, sound[1])
	match event["type"]:
		"grid_formed":
			refresh_view(false)
			var rows: Array[Dictionary] = []
			for row: Dictionary in event["grid"]:
				var p: int = row["player"]
				rows.append({"color": state.players[p].color, "name": session.driver_name(p),
					"time": row["time"], "power": row["power"]})
			await hud.show_grid(rows)
			_start_lights()
		"turn_started":
			refresh_view(false)
		"card_selected":
			await hud.show_selected_card(event["card"])
		"pit_selected":
			refresh_view(session.is_local_human(event["player"]))
		"tyres_worn":
			await _say(tr("%s's tyres are worn out: into the pits at the next entry!") % session.driver_name(event["player"]), 1.0)
		"pit_stop":
			var stopped: int = event["player"]
			hud.set_message(tr("%s waits in the pit box: new tyres") % session.driver_name(stopped))
			var car := cars[stopped]
			close_up.emit(CameraRig.CLOSE_UP_ZOOM)
			# A moment for the camera to swoop in before the crew comes out.
			await get_tree().create_timer(0.35, false).timeout
			var garage := board.pit_garage(_at[stopped])
			if garage:
				await PitCrew.service(car, garage)
			else:
				Audio.play(&"pit_wrench")
				car.say(tr("New tyres!"), Palette.SUN)
				await get_tree().create_timer(1.2, false).timeout
			close_up.emit(0.0)
		"power_used":
			hud.set_message(tr("%s adds their power: +%d squares") % [session.driver_name(event["player"]), event["value"]])
			hud.show_bonus(event["value"])
			await get_tree().create_timer(0.5, false).timeout
		"dice_rolled":
			if event.get("rolled_off", false):
				await hud.use_roll(event["value"])
			else:
				await hud.animate_roll(event["value"])
		"card_played":
			var drop := board.card_piles.screen_spot(board.card_piles.discard_drop_point())
			await hud.animate_play_card(event["card"], event["value"], drop["center"], drop["scale"])
			await board.card_piles.drop_on_discard(event["value"])
		"six_rolled":
			await hud.animate_six(event["count"])
		"one_rolled":
			hud.animate_one(event["count"])
			var ones: int = event["count"] % GameState.ONES_PER_SPIN
			hud.set_message(tr("%s rolled a 1: a spin after this move!") % session.driver_name(event["player"]) if ones == 0
				else tr("%s rolled a 1 (%d of 3 towards a spin)") % [session.driver_name(event["player"]), ones])
			await get_tree().create_timer(0.8, false).timeout
		"skid":
			hud.set_message(tr("%s skids: %d of %d") % [session.driver_name(event["player"]), event["count"],
				session.state.track.skids_per_pit()])
			await get_tree().create_timer(0.8, false).timeout
		"check_rolled":
			var checker: int = event["player"]
			hud.set_message(tr("%s rolled a six! Off-track check: a 1 sends the car off the road…") % session.driver_name(checker))
			await hud.animate_check(event["value"], event["off_track"])
			if event["off_track"]:
				hud.set_message(tr("%s rolled a 1 on the check: off track!") % session.driver_name(checker))
				await get_tree().create_timer(0.8, false).timeout
			else:
				hud.set_message(tr("Check %d: %s stays on the road") % [event["value"], session.driver_name(checker)])
				await get_tree().create_timer(0.5, false).timeout
		"went_off_track":
			var off: int = event["player"]
			await _animate_off_track(off)
			await _say(tr("%s is off track: the six is moved next turn") % session.driver_name(off), 2.0)
		"back_on_track":
			var back: int = event["player"]
			_verge[back] = 0
			var held_dice: int = event.get("dice", event["value"])
			cars[back].say(tr("Back on track!"), Palette.SUN)
			hud.set_message(tr("%s is back on track and moves the held roll: %d") % [session.driver_name(back), event["value"]])
			await hud.show_held_roll(held_dice, event["value"] - held_dice)
			await get_tree().create_timer(0.8, false).timeout
		"spin_reshuffled":
			hud.set_message(tr("The spin deck is empty: shuffling it"))
			board.card_piles.show_spin_piles(event["count"], [] as Array[int])
			await get_tree().create_timer(0.6, false).timeout
		"spun":
			board.clear_options()
			var spinner: int = event["player"]
			hud.set_message(tr("%s spins and goes back %d squares") % [session.driver_name(spinner), event["card"]])
			await board.card_piles.draw_spin(event["card"])
			await _animate_spin(spinner, event["from"], event["to"])
		"roll_off_started":
			await _say(tr("Level cars roll off: the highest goes first"), 1.0)
		"roll_off_turn":
			refresh_view(false)
			if event["again"]:
				await _say(tr("A tie: %s rolls again") % session.driver_name(event["player"]), 0.8)
		"roll_off_rolled":
			await hud.animate_roll(event["value"])
			cars[event["player"]].say(str(event["value"]), Palette.SUN)
			await get_tree().create_timer(0.8, false).timeout
		"rolled_off":
			await _say(tr("%s goes first and moves the %d")
				% [session.driver_name(event["player"]), event["rolls"][0]["values"].back()], 1.2)
		"player_finished":
			var done: int = event["player"]
			board.audience_cheer(1.35, 2.5)
			var text := tr("%s finishes a lap or more down") % session.driver_name(done) if event.has("lapped") \
				else tr("%s finishes in place %d!") % [session.driver_name(done), event["place"]]
			await _say(text, 0.9)
			_verge[done] = -1
			_place_at_rest(done)
		"player_lapped":
			await _say(tr("%s is lapped and finishes the next time over the line")
				% session.driver_name(event["player"]), 1.2)
		"deck_reshuffled":
			hud.set_message(tr("The deck is empty: shuffling the discard pile"))
			await board.card_piles.animate_reshuffle(event["count"])
		"card_drawn":
			await _show_card_drawn(event)
		"car_shifted":
			board.clear_options()
			var squares: int = event["to"] - event["from"]
			hud.set_message(tr("Console: %s moves %+d squares") % [session.driver_name(event["player"]), squares])
			await _animate_shift(event["player"], event["from"], event["to"])
		"fuel_set":
			hud.set_message(tr("Console: %s now has %d cl") % [session.driver_name(event["player"]), event["fuel"]])
			refresh_view(false)
		"counter_set":
			var texts := {"sixes": tr("Console: %s has rolled %d sixes"), "ones": tr("Console: %s has rolled %d ones"),
				"skids": tr("Console: %s has %d skids"), "power": tr("Console: %s has %d power")}
			hud.set_message(texts[event["counter"]] % [session.driver_name(event["player"]), event["value"]])
			refresh_view(false)
		"car_moved":
			board.clear_options()
			# The crowd cheers a car across the line.
			var pit: Array = event.get("pit", [])
			if _laps_done(event["to"], not pit.is_empty() and pit.back()) > _laps_done(event["from"], _in_pit[event["player"]]):
				board.audience_cheer()
				if not session.state.players[event["player"]].finished:
					_lap_sound(event["to"])
			Audio.play(&"engine_short" if absi(event["to"] - event["from"]) <= 2 else &"engine_rev")
			await _animate_move(event["player"], event["from"], event["to"], event["costs"], event.get("pit", []))
		"player_stranded":
			var stranded: int = event["player"]
			await _say(tr("%s is out of petrol!") % session.driver_name(stranded), 0.6)
			# Pushed onto the left verge, so it blocks nobody.
			_verge[stranded] = -1
			_place_at_rest(stranded)
			await get_tree().create_timer(0.6, false).timeout
		"player_blocked":
			await _say(tr("%s is blocked by a full space and loses the turn") % session.driver_name(event["player"]), 1.4)
		"race_over":
			refresh_view(false)
			show_results(event["winner"], event.get("results", []))


## The finish screen for `winner` (-1: nobody) over the drivers in `order`, first place first.
func show_results(winner: int, order: Array) -> void:
	var state := session.state
	var rows: Array[Dictionary] = []
	for p: int in order:
		var status := tr("out of petrol")
		if state.players[p].finished:
			status = tr("lapped") if state.is_lapped(p) else tr("finished")
		rows.append({"color": state.players[p].color, "name": session.driver_name(p), "status": status})
	hud.show_game_over(tr("Nobody made it home. Everyone is out of petrol!") if winner < 0
		else tr("%s wins the %s!") % [session.driver_name(winner), tr(session.track.name)], rows)


## The start lights after the grid: three beeps, then lights out. It runs on alongside the first
## turn rather than holding it up.
func _start_lights() -> void:
	for i in 3:
		Audio.play_after(&"start_beep", 0.5 * i)
	Audio.play_after(&"start_go", 1.6)


## A car crossed the line onto space `to`: a chime for a new lap, a fanfare-ish one for the
## last (finishing has its own, in player_finished).
func _lap_sound(to: int) -> void:
	var lap := floori(float(to) / session.track.size())  # laps done
	if lap < 1 or lap >= session.state.laps:  # leaving the grid is not a lap done
		return
	Audio.play(&"final_lap" if lap == session.state.laps - 1 else &"lap_complete", 0.0, 0.0)


## Shows `text` as the message for `seconds`.
func _say(text: String, seconds: float) -> void:
	hud.set_message(text)
	await get_tree().create_timer(seconds, false).timeout


## Brings the HUD and the board's card piles up to date with the rules.
func refresh_view(can_act: bool) -> void:
	hud.refresh(session, can_act)
	board.card_piles.show_piles(session.state.draw_pile.size(), session.state.discard_pile)
	board.card_piles.show_spin_piles(session.state.spin_pile.size(), session.state.spin_discard)


## Previews a move of `steps` for the current player: its square lights up and the message
## breaks down its cost. 0 ends the preview.
func preview_move(steps: int) -> void:
	board.set_preview(steps)
	if steps == 0:
		hud.restore_message()
		return
	var state := session.state
	var costs := state.step_costs(state.current, steps)
	hud.set_message(tr("Move %d: %s = %d cl") % [steps, " + ".join(PackedStringArray(costs.map(func(c: int) -> String: return str(c)))),
		FuelRules.total(costs)])


## A card joins a hand: off the board's deck when it comes from there, then (for the driver
## whose hand is on screen) into the hand with the reveal.
func _show_card_drawn(event: Dictionary) -> void:
	var player: int = event["player"]
	var cheat := bool(event.get("cheat", false))
	hud.set_message(tr("Console: %s gets a +%d card") % [session.driver_name(player), event["value"]] if cheat
		else tr("Another three sixes: %s draws a bonus card!") % session.driver_name(player))
	var spot := {"center": hud.get_viewport().get_visible_rect().get_center(), "scale": 0.3}
	if event.get("source", "deck") == "deck":
		var card := await board.card_piles.take_from_deck()
		spot = board.card_piles.screen_spot(card.global_position)
		card.queue_free()
	if player == session.state.current:
		await hud.animate_draw_card(event["value"], spot["center"], spot["scale"])
	else:
		await get_tree().create_timer(0.6, false).timeout


func _show_move_options() -> void:
	var state := session.state
	var options := []
	for option in state.move_options():
		var to := state.progress_after(state.current, option["steps"])
		options.append({"square": posmod(to, session.track.size()), "steps": option["steps"],
			"cost": option["cost"], "pit": option["pit"].back()})
	board.show_options(options, state.current_player().color)


## A spin card: the car fishtails forward, spins out and slides back from `from` to `to` (on
## the road, or along the pit lane).
func _animate_spin(player: int, from: int, to: int) -> void:
	# Through the lane it is in where that is free, round the cars standing on the squares.
	var ahead: Array[Vector3] = [_spin_ahead(player, from, 1), _spin_ahead(player, from, 2)]
	var passing: Array[Vector3] = []
	for progress in range(to + 1, from):
		passing.append(_clear_spot(player, progress))
	_arrive(player, to)
	var road: Array[Vector3] = [car_spot(player, to)]
	road.append_array(passing)
	var here := road.size()
	road.append(cars[player].position)
	road.append_array(ahead)
	await cars[player].spin_back(road, here, _facing(player, to), _facing(player, from + 2))
	_place_at_rest(player)


## Where a spin carries `player`'s car past, `spaces` (1 or 2) ahead of `from`. In the pit lane
## it stays in what is left of the lane, short of its end.
func _spin_ahead(player: int, from: int, spaces: int) -> Vector3:
	if not _in_pit[player]:
		return _clear_spot(player, from + spaces)
	var left := posmod(int(session.track.pit["from"]) + session.track.pit_length() - from, session.track.size())
	var x := from + minf(spaces + 0.5, left - 0.45 + 0.2 * spaces)
	return board.pit_position(floori(x), x - floori(x))


## Where `player`'s car can pass over the space after `progress` without driving through the
## cars on it: its own lane if that is free, else the nearest free one.
func _clear_spot(player: int, progress: int) -> Vector3:
	if _in_pit[player]:
		return board.pit_position(progress)
	var lanes := session.track.lanes_at(progress)
	var taken := _taken_lanes(progress, player)
	var lane := mini(_lane[player], lanes - 1)
	var best := lane
	for l in lanes:
		if not taken.has(l) and (taken.has(best) or absi(l - lane) < absi(best - lane)):
			best = l
	return board.lane_position(progress, best, lanes)


## Off track: the car loses control and skids off the road into the grass a space on, then
## backs up slowly onto the verge beside its own space, where it waits, still off the track.
func _animate_off_track(player: int) -> void:
	var at := _at[player]
	var facing := board.travel_direction(at)
	_verge[player] = 1
	Audio.play(&"off_track")
	await cars[player].skid_off(board.verge_position(at + 1, 1.35), facing)
	cars[player].say(tr("Crash!"), Palette.SQUARE_RED)
	Audio.play(&"car_crash")
	await get_tree().create_timer(0.7, false).timeout
	Audio.play(&"car_reverse")
	await cars[player].drive_along([rest_spot(player)] as Array[Vector3], facing, [1], [], true, 2.2)
	_place_at_rest(player)


## A console move: drives square by square (backing up for negative moves), burning no petrol.
func _animate_shift(player: int, from: int, to: int) -> void:
	_verge[player] = 0
	_arrive(player, to)
	if absi(to - from) > 12:
		_place_at_rest(player)  # too far to drive
		await get_tree().create_timer(0.3, false).timeout
		return
	await _drive(player, _drive_line(player, from, to, [], []), to < from)


func _animate_move(player: int, from: int, to: int, costs: Array, pit: Array) -> void:
	_arrive(player, to)
	var was_in_pit := _in_pit[player]
	_in_pit[player] = not pit.is_empty() and pit.back()
	await _drive(player, _drive_line(player, from, to, costs, pit, was_in_pit))


## Drives `player`'s car along `line` (see _drive_line) to its rest spot, backing up when
## `reverse`. When it overtakes on the way, the camera takes a closer look at the tricks for
## the whole drive.
func _drive(player: int, line: Dictionary, reverse := false) -> void:
	var car := cars[player]
	var generation := _generation
	var tricks: bool = line["rivals"].any(func(passed: Array) -> bool: return not passed.is_empty())
	if tricks:
		close_up.emit(CameraRig.TRICK_ZOOM)
	await car.drive_along(line["points"], _facing(player, _at[player]), line["smoke"], line["rivals"], reverse)
	if tricks and generation == _generation:
		if car.is_tricking():
			await car.trick_finished
		close_up.emit(0.0)
	# The race may have been cleared meanwhile (left, restarted, or replaced by a fresh copy online).
	if generation == _generation:
		_place_at_rest(player)


## Laps completed after `progress` spaces. A car in the pit lane crosses the line as it comes out.
func _laps_done(progress: int, in_pit: bool) -> int:
	var spaces := session.track.size()
	if in_pit:
		progress -= posmod(progress - int(session.track.pit["from"]), spaces) + 1  # before the entry
	return floori(float(progress) / spaces)


## The line a car drives from space `from` to `to`: down the middle of the road, swerving into a
## free lane past the cars it overtakes, and into its own lane on the last space. Each point
## carries the petrol burned on reaching it (`costs`, one per space) and the CarViews it
## overtakes there (only going forward). `pit` says, per space, whether it is in the pit lane
## (`start_in_pit`: whether the car starts there); going into or out of it, the car takes the
## slip road beside the road space before or after it.
func _drive_line(player: int, from: int, to: int, costs: Array, pit: Array, start_in_pit := false) -> Dictionary:
	var points: Array[Vector3] = []
	var smoke: Array[int] = []
	var rivals: Array = []
	var add := func(point: Vector3, burned: int, passed: Array = []) -> void:
		points.append(point)
		smoke.append(burned)
		rivals.append(passed)
	var step := 1 if to > from or not pit.is_empty() else -1
	# The squares on the way: a car coming out of the pit lane skips the numbers of its extra ones.
	var stops: Array = range(from + step, to + step, step)
	if not pit.is_empty():
		stops = range(from + 1, from + 1 + pit.size())
		for n in stops.size():
			if start_in_pit and not pit[n]:
				stops[n] -= session.track.pit_extra()
	var pit_at := func(k: int) -> bool: return pit[k] if k >= 0 and k < pit.size() else false
	# Along the slip road from `u0` to `u1` of the way from the road to the pit lane.
	var slip := func(into_pit: bool, u0: float, u1: float, burned: int) -> void:
		for n in SLIP_POINTS:
			var u := lerpf(u0, u1, float(n + 1) / SLIP_POINTS)
			add.call(board.slip_position(into_pit, u), burned if n == SLIP_POINTS - 1 else 0)
	if step > 0 and pit_at.call(0) and not start_in_pit:
		# Off the entry's slip road beside it, from where it stands.
		slip.call(true, 0.55, 1.0, 0)
	var k := 0
	var was_in_pit := start_in_pit
	for progress: int in stops:
		var last := k == stops.size() - 1
		var cost: int = costs[k] if k < costs.size() else 0
		var in_pit: bool = pit[k] if k < pit.size() else (_in_pit[player] and step < 0)
		var into_pit_next: bool = step > 0 and not in_pit and pit_at.call(k + 1)
		var leaving_pit := step > 0 and was_in_pit and not in_pit
		k += 1
		was_in_pit = in_pit
		if into_pit_next:
			# Down the entry's slip road into the pit lane.
			slip.call(true, 0.1, 1.0, cost)
			continue
		if leaving_pit:
			# Up the exit's slip road back onto the road, and into its lane if it stops here.
			if last:
				slip.call(false, 1.0, 0.6, 0)
				add.call(car_spot(player, to), cost)
			else:
				slip.call(false, 1.0, 0.1, cost)
			continue
		if in_pit:
			add.call(board.pit_position(progress, 0.25), 0)
			if last:
				add.call(car_spot(player, to), cost)
			else:
				add.call(board.pit_position(progress, 0.75), cost)
			continue
		var lanes := session.track.lanes_at(progress)
		if last:
			if lanes > 1:
				# Into its own lane before it reaches the cars beside it.
				add.call(board.lane_position(progress, mini(_lane[player], lanes - 1), lanes, 0.5 - 0.35 * step), 0)
			add.call(car_spot(player, to), cost)
			continue
		var here := _cars_shown_on(progress, player)
		if here.is_empty():
			add.call(board.square_position(progress), cost)
			continue
		var taken := {}
		for i in here:
			taken[mini(_lane[i], lanes - 1)] = true
		# Squeeze by in the free lane nearest the middle.
		var middle := (lanes - 1) * 0.5
		var lane := -1
		for l in lanes:
			if not taken.has(l) and (lane < 0 or absf(l - middle) < absf(lane - middle)):
				lane = l
		lane = maxi(lane, 0)
		add.call(board.lane_position(progress, lane, lanes, 0.5 - 0.3 * step), 0,
			here.map(func(i: int) -> CarView: return cars[i]) if step > 0 else [])
		add.call(board.lane_position(progress, lane, lanes, 0.5 + 0.3 * step), cost)
	return {"points": points, "smoke": smoke, "rivals": rivals}

