class_name GameState
extends RefCounted
## The rules and the state of one race, with no visuals.
##
## Every change goes through apply_action() with a plain Dictionary naming the acting player:
##   {"type": "roll", "player": 0, "value": 1..6}
##   {"type": "move", "player": 0, "steps": 1..roll}
## It returns the events that happened, in order (empty when the action is illegal):
##   {"type": "turn_started", "player": p}
##   {"type": "dice_rolled", "player": p, "value": v}
##   {"type": "car_moved", "player": p, "from": a, "to": b, "cost": c}
##   {"type": "player_stranded", "player": p}
##   {"type": "race_over", "winner": p}     (winner -1: every car ran out of petrol)
## Actions and events are plain data, so they can be logged, replayed or sent over a network.
## to_dict() / from_dict() save and restore the whole state.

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
var laps: int = 3


## roster: Array of {"name": String, "color": Color}. laps 0 keeps the track's own lap count.
func setup(p_track: Track, roster: Array, start_fuel: int, p_laps := 0) -> void:
	track = p_track
	laps = p_laps if p_laps > 0 else track.laps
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
func start() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	_advance_to_next_player(events)
	return events


func current_player() -> PlayerState:
	return players[current]


## Squares to cover from the start to win.
func race_length() -> int:
	return track.size() * laps


@warning_ignore("integer_division")
func lap_of(player: int) -> int:
	return mini(players[player].progress / track.size() + 1, laps)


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


## Applies one action. Returns the resulting events, or an empty array (and changes nothing)
## when the action is illegal, including when it is not that player's turn.
func apply_action(action: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if phase == Phase.OVER or int(action.get("player", -1)) != current:
		return events
	match str(action.get("type", "")):
		"roll":
			_roll(int(action.get("value", 0)), events)
		"move":
			_move(int(action.get("steps", 0)), events)
	return events


func _roll(value: int, events: Array[Dictionary]) -> void:
	if phase != Phase.ROLL or value < 1 or value > DICE_SIDES:
		return
	roll = value
	phase = Phase.MOVE
	events.append({"type": "dice_rolled", "player": current, "value": value})


func _move(steps: int, events: Array[Dictionary]) -> void:
	if not legal_steps().has(steps):
		return
	var p := players[current]
	var cost := move_cost(current, steps)
	var from := p.progress
	p.progress += steps
	p.fuel -= cost
	roll = 0
	events.append({"type": "car_moved", "player": current, "from": from, "to": p.progress, "cost": cost})
	if p.progress >= race_length():
		winner = current
		phase = Phase.OVER
		events.append({"type": "race_over", "winner": current})
		return
	phase = Phase.ROLL
	_advance_to_next_player(events)


## Hands the turn to the next player still in the race. A player who cannot afford even the
## next square is stranded: since every move enters that square first, they can never move again.
func _advance_to_next_player(events: Array[Dictionary]) -> void:
	for _i in players.size():
		current = (current + 1) % players.size()
		if current == 0:
			round_number += 1
		var p := players[current]
		if p.stranded:
			continue
		if move_cost(current, 1) > p.fuel:
			p.stranded = true
			events.append({"type": "player_stranded", "player": current})
			continue
		events.append({"type": "turn_started", "player": current})
		return
	phase = Phase.OVER
	events.append({"type": "race_over", "winner": -1})


## The whole state as plain data (JSON-safe), for saving or sending to another machine.
func to_dict() -> Dictionary:
	var roster := []
	for p in players:
		roster.append({"name": p.name, "color": p.color.to_html(), "progress": p.progress,
			"fuel": p.fuel, "stranded": p.stranded})
	return {"players": roster, "current": current, "phase": phase, "roll": roll,
		"winner": winner, "round": round_number, "laps": laps}


## Rebuilds a state saved with to_dict(); the track is passed in, not saved.
static func from_dict(p_track: Track, data: Dictionary) -> GameState:
	var state := GameState.new()
	state.track = p_track
	for entry in data["players"]:
		var p := PlayerState.new()
		p.name = entry["name"]
		p.color = Color.html(entry["color"])
		p.progress = int(entry["progress"])
		p.fuel = int(entry["fuel"])
		p.stranded = bool(entry["stranded"])
		state.players.append(p)
	state.current = int(data["current"])
	state.phase = int(data["phase"]) as Phase
	state.roll = int(data["roll"])
	state.winner = int(data["winner"])
	state.round_number = int(data["round"])
	state.laps = int(data["laps"])
	return state
