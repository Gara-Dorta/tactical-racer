class_name GameState
extends RefCounted
## The rules and the state of one race, with no visuals.
##
## Every change goes through apply_action() with a plain Dictionary:
##   {"type": "roll", "value": 1..6}
##   {"type": "move", "steps": 1..roll}
## Local players, bots and (later) network peers all submit the same actions, and an online
## host can validate and relay them as they are.

signal turn_started(player: int)
signal dice_rolled(player: int, value: int)
signal car_moved(player: int, from_progress: int, to_progress: int, cost: int)
signal player_stranded(player: int)
## winner is -1 when every car ran out of petrol.
signal game_over(winner: int)

enum Phase { ROLL, MOVE, OVER }

const DICE_SIDES := 6


class PlayerState:
	var name: String = ""
	var color: Color = Color.WHITE
	## Squares travelled since the start; lap = progress / track size + 1.
	var progress: int = 0
	var fuel: int = 0
	## Out of petrol: cannot afford even one square, so out of the race.
	var stranded: bool = false


var track: Track
var players: Array[PlayerState] = []
var current: int = 0
var phase: Phase = Phase.ROLL
var roll: int = 0
var winner: int = -1
var round_number: int = 0


## roster: Array of {"name": String, "color": Color}.
func setup(p_track: Track, roster: Array, start_fuel: int) -> void:
	track = p_track
	players.clear()
	for entry in roster:
		var p := PlayerState.new()
		p.name = entry["name"]
		p.color = entry["color"]
		p.fuel = start_fuel
		players.append(p)
	phase = Phase.ROLL
	roll = 0
	winner = -1
	round_number = 0
	current = players.size() - 1


## Begins the race with the first player's turn.
func start() -> void:
	_advance_to_next_player()


func current_player() -> PlayerState:
	return players[current]


@warning_ignore("integer_division")
func lap_of(player: int) -> int:
	return mini(players[player].progress / track.size() + 1, track.laps)


## Colours of the squares a move of `steps` would enter, in order.
func path_colors(player: int, steps: int) -> Array[int]:
	var out: Array[int] = []
	var start_at := players[player].progress
	for s in range(1, steps + 1):
		out.append(track.color_at(start_at + s))
	return out


func move_cost(player: int, steps: int) -> int:
	return FuelRules.path_cost(path_colors(player, steps))


## Moves the current player may make now: 1..roll squares, as far as the petrol allows.
func legal_steps() -> Array[int]:
	var out: Array[int] = []
	if phase != Phase.MOVE:
		return out
	for s in range(1, roll + 1):
		if move_cost(current, s) <= players[current].fuel:
			out.append(s)
	return out


## Applies one action for the current player. Returns false and changes nothing if it is illegal.
func apply_action(action: Dictionary) -> bool:
	match str(action.get("type", "")):
		"roll":
			return _roll(int(action.get("value", 0)))
		"move":
			return _move(int(action.get("steps", 0)))
	return false


func _roll(value: int) -> bool:
	if phase != Phase.ROLL or value < 1 or value > DICE_SIDES:
		return false
	roll = value
	phase = Phase.MOVE
	dice_rolled.emit(current, value)
	return true


func _move(steps: int) -> bool:
	if not legal_steps().has(steps):
		return false
	var p := players[current]
	var cost := move_cost(current, steps)
	var from := p.progress
	p.progress += steps
	p.fuel -= cost
	car_moved.emit(current, from, p.progress, cost)
	if p.progress >= track.race_length():
		winner = current
		phase = Phase.OVER
		roll = 0
		game_over.emit(current)
		return true
	roll = 0
	phase = Phase.ROLL
	_advance_to_next_player()
	return true


## Hands the turn to the next player still in the race. A player who cannot afford even the
## next square is stranded: since every move enters that square first, they can never move again.
func _advance_to_next_player() -> void:
	for _i in players.size():
		current = (current + 1) % players.size()
		if current == 0:
			round_number += 1
		var p := players[current]
		if p.stranded:
			continue
		if move_cost(current, 1) > p.fuel:
			p.stranded = true
			player_stranded.emit(current)
			continue
		turn_started.emit(current)
		return
	phase = Phase.OVER
	game_over.emit(-1)
