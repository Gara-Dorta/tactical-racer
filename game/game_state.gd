class_name GameState
extends RefCounted
## The rules and the state of one race, with no visuals (see docs/ruleset.md).
##
## Every change goes through apply_action() with a plain Dictionary naming the acting player:
##   {"type": "select_card", "player": 0, "card": index in hand, or -1 for none}  (before rolling)
##   {"type": "select_power", "player": 0, "on": true}   (before rolling, when power_ready())
##   {"type": "select_pit", "player": 0, "on": true}     (before rolling: stop at the next pit entry)
##   {"type": "roll", "player": 0, "value": 1..6, "check": 1..6}
##       "check" is the off-track check roll, needed when value is 6 (the session rolls both).
##   {"type": "move", "player": 0, "steps": 1..roll}
## It returns the events that happened, in order (empty when the action is illegal):
##   {"type": "grid_formed", "grid": [{"player", "time", "power"}, ...]}   (at the start, fastest
##       first; only when the drivers have power)
##   {"type": "turn_started", "player": p}
##   {"type": "card_selected", "player": p, "card": i}
##   {"type": "power_selected", "player": p, "on": bool}
##   {"type": "pit_selected", "player": p, "on": bool}
##   {"type": "dice_rolled", "player": p, "value": v}
##   {"type": "power_used", "player": p, "value": v}       (added to this roll)
##   {"type": "card_played", "player": p, "card": i, "value": v}   (the card marked before rolling)
##   {"type": "six_rolled", "player": p, "count": sixes so far}
##   {"type": "one_rolled", "player": p, "count": ones so far}
##   {"type": "deck_reshuffled", "count": n}   (the discard pile becomes the deck)
##   {"type": "card_drawn", "player": p, "value": v, "source": "deck" | "discard" | "new"}
##   {"type": "went_off_track", "player": p, "check": c}   (no move this turn)
##   {"type": "back_on_track", "player": p, "value": roll}  (the held roll is moved now)
##   {"type": "car_moved", "player": p, "from": a, "to": b, "cost": c, "costs": [per square],
##       "overtook": bool, "pit": [per square: in the pit lane]}
##       (overtook: the cost was doubled for passing on red or blue)
##   {"type": "skid", "player": p, "count": skids so far}   (a move that cost 6 cl or more)
##   {"type": "tyres_worn", "player": p}   (the fifth skid: a pit stop is owed)
##   {"type": "pit_stop", "player": p}     (a turn waiting in the pit box: new tyres, no skids)
##   {"type": "spin_reshuffled", "count": n}
##   {"type": "spun", "player": p, "card": v, "from": a, "to": b}
##   {"type": "player_blocked", "player": p}   (rolled, but a full space ahead allows no move)
##   {"type": "player_finished", "player": p, "place": 1..}
##   {"type": "player_stranded", "player": p}  (retired: cannot afford the next space)
##   {"type": "race_over", "winner": p, "results": [players, first place first]}
##       winner -1: nobody finished.
## Cheats and fixes (the developer console) go through apply_cheat() instead; see there.
## Actions and events are plain data, so they can be logged, replayed or sent over a network.
## to_dict() / from_dict() save and restore the whole state.
##
## Turn order: at the start of each round the cars are ranked by distance covered and the
## leader goes first. Level cars go in the order they got there, a car off track behind them.
##
## Space capacity: each space holds as many cars as it has lanes (1 to 3); the 2- and 3-lane
## spaces are the overtaking spaces. A full space can neither be entered nor passed, so a move
## stops before it; with no move left the turn passes. Cars on the starting grid (progress 0),
## off track, finished or out of petrol do not count.
##
## A move is made of parts: the dice, plus the driver's power on the first turn of a lap from
## lap 2 (when they choose to), plus a bonus card. The dice and power pay the running maximum
## (FuelRules.step_costs); the card's squares pay only their own colour. Passing a car that
## stands on a red or blue space doubles the whole move's cost.
##
## Pit stops (circuits with a pit lane): after SKIDS_PER_PIT skids, or by choice, a car turns
## into the pit lane at the next pit entry. Pit lane space k lies beside road space from + k, so
## the car's progress counts on as usual. It cannot pass its own pit box, waits there one turn
## (new tyres: skids back to 0), then drives out. Pit spaces cost nothing and block nobody; a car
## in the pit lane ranks behind a car that has reached the space before the entry, and crosses
## the finish line only when it is out.
##
## Bonus cards: every third six a player rolls gives them the top card of the deck. Spins:
## every third 1, after moving, the car goes back by the top card of the spin deck. Both decks
## are shuffled with a seeded generator kept in the state, so a race replays the same from its
## actions.

enum Phase { ROLL, MOVE, OVER }

const DICE_SIDES := 6
## Bonus cards: value -> how many of them are in the deck.
const DECK := {10: 8, 9: 7, 8: 7, 7: 7}
## A card is drawn on every SIXES_PER_CARD-th six a player rolls.
const SIXES_PER_CARD := 3
## Spin cards: value (squares back) -> how many.
const SPIN_DECK := {3: 8, 2: 7, 1: 7, 0: 3}
## A spin follows every ONES_PER_SPIN-th 1 a player rolls.
const ONES_PER_SPIN := 3
## A move costing this much or more is a skid; SKIDS_PER_PIT of them owe a pit stop.
const SKID_COST := 6
const SKIDS_PER_PIT := 5
## The check roll after a six that sends the car off track.
const OFF_TRACK_CHECK := 1


## Cards in a full deck.
static func deck_size() -> int:
	return _count(DECK)


static func spin_deck_size() -> int:
	return _count(SPIN_DECK)


static func _count(deck: Dictionary) -> int:
	var total := 0
	for value in deck:
		total += deck[value]
	return total


class PlayerState:
	var name: String = ""
	var color: Color = Color.WHITE
	## Starting power: an extra move of this many squares once a lap from lap 2.
	var power: int = 0
	## Qualifying time in milliseconds (0: none), which decided the power.
	var qualifying_ms: int = 0
	## Squares travelled since the start line; lap = progress / track size + 1.
	var progress: int = 0
	var fuel: int = 0
	## Out of petrol: cannot afford the next square, so out of the race.
	var stranded: bool = false
	## Crossed the line after the last lap; place 1 won.
	var finished: bool = false
	var place: int = 0
	## Sixes and ones rolled so far, skids made, and the bonus cards held (their values).
	var sixes: int = 0
	var ones: int = 0
	var skids: int = 0
	var cards: Array[int] = []
	## Off track: the roll is held ({"dice", "power", "card"}) and moved on the next turn.
	var off_track: bool = false
	var held: Dictionary = {}
	## When the car reached the square it is on (a counter), for ranking level cars.
	var arrived: int = 0
	## The lap the player's last turn started in: power is ready on the first turn of a lap.
	var last_turn_lap: int = 1
	## Pit lane: the player's pit box, whether they are in the pit lane (and the progress where
	## it began), have had their stop on this visit, or chose to stop at the next entry.
	var pit_box: int = 0
	var in_pit: bool = false
	var pit_start: int = 0
	var pit_served: bool = false
	var pit_wanted: bool = false


var track: Track
var players: Array[PlayerState] = []
var current: int = 0
var phase: Phase = Phase.ROLL
## First place, once someone has finished; -1 before (and if nobody does).
var winner: int = -1
var round_number: int = 0
## This round's turn order (players), and whose turn in it is now.
var order: Array[int] = []
var turn_index: int = 0
var laps: int = 3
## The dice alone, the power and the card played with it this turn.
var dice: int = 0
var power_bonus: int = 0
var card_bonus: int = 0
## Squares the current player may move this turn: the dice, power and card.
var roll: int:
	get:
		return dice + power_bonus + card_bonus
## Card the current player marked to play with the next roll (index in their hand), -1 none.
var selected_card: int = -1
## The current player chose to add their power to the next roll.
var power_selected: bool = false
## A third 1 was rolled this turn: the car spins once it has moved.
var spin_due: bool = false
## The lap the current player's turn started in.
var turn_lap: int = 1
## Card values; the top of each deck is the end of its array.
var draw_pile: Array[int] = []
var discard_pile: Array[int] = []
var spin_pile: Array[int] = []
var spin_discard: Array[int] = []
## Players who finished, in order, and who retired, in order.
var finishers: Array[int] = []
var retirees: Array[int] = []
## Counts arrivals, for PlayerState.arrived.
var _arrivals: int = 0
var _deck_rng := RandomNumberGenerator.new()


## roster: Array of {"name": String, "color": Color, "power": int, "time": int ms} (power and
## time optional). Each car starts on the square matching its power (0: the grid behind the
## line). laps 0 keeps the track's
## own lap count. deck_seed decides the order of both decks.
func setup(p_track: Track, roster: Array, start_fuel: int, p_laps := 0, deck_seed := 0) -> void:
	track = p_track
	laps = p_laps if p_laps > 0 else track.laps
	players.clear()
	for entry in roster:
		var p := PlayerState.new()
		p.name = entry["name"]
		p.color = entry["color"]
		p.power = int(entry.get("power", 0))
		p.qualifying_ms = int(entry.get("time", 0))
		p.progress = p.power
		p.fuel = start_fuel
		players.append(p)
	phase = Phase.ROLL
	winner = -1
	round_number = 0
	order.clear()
	turn_index = 0
	dice = 0
	power_bonus = 0
	card_bonus = 0
	selected_card = -1
	power_selected = false
	spin_due = false
	turn_lap = 1
	finishers.clear()
	retirees.clear()
	_arrivals = 0
	_deck_rng.seed = deck_seed
	draw_pile = _new_deck(DECK)
	discard_pile.clear()
	spin_pile = _new_deck(SPIN_DECK)
	spin_discard.clear()
	if track.has_pit():
		# Pit boxes at random, spread evenly (two cars share a box with more than four).
		var seats: Array[int] = []
		for i in players.size():
			seats.append(i)
		_shuffle(seats)
		for i in seats.size():
			players[seats[i]].pit_box = i % Track.PIT_BOXES


## Begins the race with the leader's turn.
func start() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var grid := starting_grid()
	if grid.any(func(row: Dictionary) -> bool: return row["power"] > 0):
		events.append({"type": "grid_formed", "grid": grid})
	turn_index = -1
	_advance_to_next_player(events)
	return events


## The starting grid, most power first: [{"player", "time" (ms), "power"}, ...].
func starting_grid() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in players.size():
		out.append({"player": i, "time": players[i].qualifying_ms, "power": players[i].power})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["power"] > b["power"] if a["power"] != b["power"] else a["player"] < b["player"])
	return out


func current_player() -> PlayerState:
	return players[current]


## Squares to cover from the start line to finish.
func race_length() -> int:
	return track.size() * laps


@warning_ignore("integer_division")
func lap_of(player: int) -> int:
	return clampi(players[player].progress / track.size() + 1, 1, laps)


## True while `player` is still racing (not finished nor out of petrol).
func is_racing(player: int) -> bool:
	return not players[player].finished and not players[player].stranded


## True when the current player may add their power to this turn's roll: it is the first turn
## of a lap, from lap 2 on, and they have not rolled yet.
func power_ready() -> bool:
	var p := current_player()
	return phase == Phase.ROLL and p.power > 0 and not p.off_track and turn_lap >= 2 \
		and turn_lap > p.last_turn_lap


## Players ranked by position, leader first, among those still racing.
func ranking() -> Array[int]:
	var out: Array[int] = []
	for i in players.size():
		if is_racing(i):
			out.append(i)
	out.sort_custom(_ahead_of)
	return out


## True when player `a` ranks ahead of `b`: further on; level, then not off track, then there
## first, then more power.
func _ahead_of(a: int, b: int) -> bool:
	var pa := players[a]
	var pb := players[b]
	var ra := _rank_progress(a)
	var rb := _rank_progress(b)
	if ra != rb:
		return ra > rb
	var behind_a := pa.off_track or pa.in_pit
	var behind_b := pb.off_track or pb.in_pit
	if behind_a != behind_b:
		return behind_b
	if pa.arrived != pb.arrived:
		return pa.arrived < pb.arrived
	if pa.power != pb.power:
		return pa.power > pb.power
	return a < b


## Where `player` counts for the race order: a car in the pit lane as if it were on the space
## before the pit entry.
func _rank_progress(player: int) -> int:
	var p := players[player]
	return p.pit_start - 1 if p.in_pit else p.progress


## True when `player` turns into the pit lane at the next pit entry (owed or chosen).
func pit_bound(player: int) -> bool:
	var p := players[player]
	return track.has_pit() and not p.in_pit and (p.pit_wanted or p.skids >= SKIDS_PER_PIT)


## True when `player` has worn out their tyres and must stop.
func pit_owed(player: int) -> bool:
	return players[player].skids >= SKIDS_PER_PIT


## Progress where `player`'s pit lane begins: the visit they are on, or the next entry ahead.
func pit_start_of(player: int) -> int:
	var p := players[player]
	if p.in_pit:
		return p.pit_start
	return p.progress + posmod(int(track.pit["from"]) - p.progress - 1, track.size()) + 1


## True when square `progress` of `player`'s next move is in the pit lane.
func on_pit(player: int, progress: int) -> bool:
	if not (players[player].in_pit or pit_bound(player)):
		return false
	var start := pit_start_of(player)
	return progress >= start and progress < start + track.pit_length()


## Progress of `player`'s pit box on their (next) visit.
func pit_box_progress(player: int) -> int:
	return pit_start_of(player) + track.pit_box_space(players[player].pit_box)


## Colours of the squares a move of `steps` would enter, in order.
func path_colors(player: int, steps: int) -> Array[int]:
	var out: Array[int] = []
	var start_at := players[player].progress
	for s in range(1, steps + 1):
		out.append(track.color_at(start_at + s))
	return out


## True when a move of `steps` by `player` passes a car standing on a red or blue square.
func overtakes_on_colour(player: int, steps: int) -> bool:
	var from := players[player].progress
	for s in range(1, steps):
		if not on_pit(player, from + s) and track.color_at(from + s) != Track.SquareColor.YELLOW \
				and cars_on(from + s, player) > 0:
			return true
	return false


## Cost of each square of a move of `steps`, in order: the dice and power squares pay the
## running maximum, the card's squares their own colour, pit lane squares nothing, all doubled
## when overtaking on colour.
func step_costs(player: int, steps: int) -> Array[int]:
	var colors := path_colors(player, steps)
	var plain_from := steps
	if player == current and phase == Phase.MOVE and card_bonus > 0:
		plain_from = mini(dice + power_bonus, steps)
	var costs: Array[int] = []
	var running := 0
	var from := players[player].progress
	for i in steps:
		var cost := Track.cost_of(colors[i])
		if on_pit(player, from + i + 1):
			cost = 0
		elif i < plain_from:
			running = maxi(running, cost)
			cost = running
		costs.append(cost)
	if overtakes_on_colour(player, steps):
		for i in costs.size():
			costs[i] *= 2
	return costs


func move_cost(player: int, steps: int) -> int:
	return FuelRules.total(step_costs(player, steps))


## True when a car at `progress` with `fuel` can afford the next square. Every move enters that
## square first, so a car that cannot is out of the race.
func can_afford_next(progress: int, fuel: int) -> bool:
	return Track.cost_of(track.color_at(progress + 1)) <= fuel


## True when `player` can afford their next square (always in the pit lane, where it is free).
func can_go_on(player: int) -> bool:
	var p := players[player]
	return on_pit(player, p.progress + 1) or can_afford_next(p.progress, p.fuel)


## How many squares of the roll the current player's petrol pays for, leaving traffic aside.
func affordable_steps() -> int:
	var steps := 0
	while steps < roll and move_cost(current, steps + 1) <= players[current].fuel:
		steps += 1
	return steps


## Moves the current player may make now: 1..roll squares, as far as the petrol allows and
## no further than the first full space ahead.
func legal_steps() -> Array[int]:
	var out: Array[int] = []
	if phase != Phase.MOVE:
		return out
	var p := players[current]
	var from := p.progress
	var box := pit_box_progress(current) if p.in_pit or pit_bound(current) else -1
	for s in range(1, affordable_steps() + 1):
		if on_pit(current, from + s):
			if not p.pit_served and from + s > box:
				break  # no driving past your own pit box
		elif from + s < race_length() and is_full(from + s, current):
			break
		out.append(s)
	return out


## Cars standing on the space reached after `progress` (any lap), leaving out `ignore` and the
## cars that take no room: on the starting grid, off track, in the pit lane, finished or out of
## the race.
func cars_on(progress: int, ignore := -1) -> int:
	var space := posmod(progress, track.size())
	var count := 0
	for i in players.size():
		var p := players[i]
		if i != ignore and p.progress > 0 and is_racing(i) and not p.off_track and not p.in_pit \
				and posmod(p.progress, track.size()) == space:
			count += 1
	return count


## True when the space reached after `progress` has no free lane (for anyone but `ignore`).
func is_full(progress: int, ignore := -1) -> bool:
	return cars_on(progress, ignore) >= track.lanes_at(progress)


## Applies one action. Returns the resulting events, or an empty array (and changes nothing)
## when the action is illegal, including when it is not that player's turn.
func apply_action(action: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if phase == Phase.OVER or int(action.get("player", -1)) != current:
		return events
	match str(action.get("type", "")):
		"select_card":
			_select_card(int(action.get("card", -1)), events)
		"select_power":
			_select_power(bool(action.get("on", false)), events)
		"select_pit":
			_select_pit(bool(action.get("on", false)), events)
		"roll":
			_roll(int(action.get("value", 0)), int(action.get("check", 0)), events)
		"move":
			_move(int(action.get("steps", 0)), events)
	return events


func _select_card(card: int, events: Array[Dictionary]) -> void:
	if phase != Phase.ROLL or current_player().off_track or card < -1 or card >= current_player().cards.size():
		return
	selected_card = card
	events.append({"type": "card_selected", "player": current, "card": card})


func _select_power(on: bool, events: Array[Dictionary]) -> void:
	if not power_ready():
		return
	power_selected = on
	events.append({"type": "power_selected", "player": current, "on": on})


## Choosing to stop at the next pit entry (or not): only with a pit lane, outside it, and
## before the stop is owed anyway.
func _select_pit(on: bool, events: Array[Dictionary]) -> void:
	var p := current_player()
	if phase != Phase.ROLL or not track.has_pit() or p.in_pit or p.off_track or pit_owed(current):
		return
	p.pit_wanted = on
	events.append({"type": "pit_selected", "player": current, "on": on})


func _roll(value: int, check: int, events: Array[Dictionary]) -> void:
	if phase != Phase.ROLL or current_player().off_track or value < 1 or value > DICE_SIDES:
		return
	if value == DICE_SIDES and (check < 1 or check > DICE_SIDES):
		return
	var p := current_player()
	dice = value
	power_bonus = 0
	card_bonus = 0
	phase = Phase.MOVE
	events.append({"type": "dice_rolled", "player": current, "value": value})
	if power_selected:
		power_bonus = p.power
		power_selected = false
		events.append({"type": "power_used", "player": current, "value": power_bonus})
	if selected_card >= 0:
		card_bonus = p.cards[selected_card]
		p.cards.remove_at(selected_card)
		discard_pile.append(card_bonus)
		events.append({"type": "card_played", "player": current, "card": selected_card, "value": card_bonus})
		selected_card = -1
	if value == DICE_SIDES:
		p.sixes += 1
		events.append({"type": "six_rolled", "player": current, "count": p.sixes})
		if p.sixes % SIXES_PER_CARD == 0:
			_draw_card(events)
		if check == OFF_TRACK_CHECK and not p.in_pit:
			p.off_track = true
			p.held = {"dice": dice, "power": power_bonus, "card": card_bonus}
			events.append({"type": "went_off_track", "player": current, "check": check})
			_end_turn(events)
			return
	if value == 1:
		p.ones += 1
		events.append({"type": "one_rolled", "player": current, "count": p.ones})
		spin_due = p.ones % ONES_PER_SPIN == 0
	_check_blocked(events)


## No move at all (a full space right ahead): the roll, and anything played with it, is lost.
func _check_blocked(events: Array[Dictionary]) -> void:
	if legal_steps().is_empty():
		events.append({"type": "player_blocked", "player": current})
		_spin_if_due(events)
		_end_turn(events)


## Gives `player` (default: the current one) the top card, shuffling the discard pile in first
## if the deck is empty. Nothing happens when every card is in someone's hand.
func _draw_card(events: Array[Dictionary], player := -1) -> void:
	if player < 0:
		player = current
	if draw_pile.is_empty() and not discard_pile.is_empty():
		draw_pile = discard_pile.duplicate()
		discard_pile.clear()
		_shuffle(draw_pile)
		events.append({"type": "deck_reshuffled", "count": draw_pile.size()})
	if draw_pile.is_empty():
		return
	var value: int = draw_pile.pop_back()
	players[player].cards.append(value)
	events.append({"type": "card_drawn", "player": player, "value": value, "source": "deck"})


## Applies a cheat or fix from the developer console, for any player and outside the turn
## order. Returns the events, or an empty array when it is refused (bad values, race over):
##   {"type": "give_card", "player": p, "value": 7..10, or 0 for the top of the deck}
##       Takes that card from the deck, else the discard pile, else makes a new one.
##   {"type": "shift_car", "player": p, "squares": n}   n < 0 goes back (not past the start)
##   {"type": "set_fuel", "player": p, "fuel": n}
##   {"type": "set_sixes", "player": p, "sixes": n}
##   {"type": "set_counter", "player": p, "counter": "ones" | "skids" | "power", "value": n}
##   {"type": "skip_turn"}   the current player's turn ends where it stands
## Events: card_drawn, deck_reshuffled, car_shifted {player, from, to}, fuel_set {player, fuel},
## sixes_set {player, sixes}, counter_set {player, counter, value}, turn_started, player_finished, player_stranded, race_over.
func apply_cheat(cheat: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if phase == Phase.OVER:
		return events
	var player := int(cheat.get("player", current))
	if player < 0 or player >= players.size():
		return events
	var p := players[player]
	match str(cheat.get("type", "")):
		"give_card":
			_give_card(player, int(cheat.get("value", 0)), events)
		"shift_car":
			if p.finished:
				return events
			var from := p.progress
			p.progress = maxi(p.progress + int(cheat.get("squares", 0)), 0)
			if p.progress == from:
				return events
			_arrive(player)
			events.append({"type": "car_shifted", "player": player, "from": from, "to": p.progress})
			_unstrand(player)
			if _check_finish(player, events) and player == current and phase != Phase.OVER:
				_end_turn(events)
		"set_fuel":
			p.fuel = maxi(int(cheat.get("fuel", p.fuel)), 0)
			events.append({"type": "fuel_set", "player": player, "fuel": p.fuel})
			_unstrand(player)
		"set_sixes":
			p.sixes = maxi(int(cheat.get("sixes", p.sixes)), 0)
			events.append({"type": "sixes_set", "player": player, "sixes": p.sixes})
		"set_counter":
			var counter := str(cheat.get("counter", ""))
			if not counter in ["ones", "skids", "power"]:
				return events
			p.set(counter, maxi(int(cheat.get("value", 0)), 0))
			events.append({"type": "counter_set", "player": player, "counter": counter, "value": p.get(counter)})
		"skip_turn":
			_end_turn(events)
	return events


## Gives `player` a card of `value` (7..10): from the deck, else the discard pile, else a new
## one. Value 0 draws the top card instead.
func _give_card(player: int, value: int, events: Array[Dictionary]) -> void:
	if value == 0:
		_draw_card(events, player)
		return
	if not DECK.has(value):
		return
	var source := "new"
	for pile: Array[int] in [draw_pile, discard_pile]:
		if pile.has(value):
			pile.erase(value)
			source = "deck" if pile == draw_pile else "discard"
			break
	players[player].cards.append(value)
	events.append({"type": "card_drawn", "player": player, "value": value, "source": source})


## A stranded player who can afford the next square again is back in the race.
func _unstrand(player: int) -> void:
	var p := players[player]
	if p.stranded and can_go_on(player):
		p.stranded = false
		retirees.erase(player)


func _new_deck(deck: Dictionary) -> Array[int]:
	var cards: Array[int] = []
	for value in deck:
		for _i in deck[value]:
			cards.append(value)
	_shuffle(cards)
	return cards


## Fisher-Yates with the state's own generator, so shuffles are reproducible.
func _shuffle(cards: Array[int]) -> void:
	for i in range(cards.size() - 1, 0, -1):
		var j := _deck_rng.randi_range(0, i)
		var swap := cards[i]
		cards[i] = cards[j]
		cards[j] = swap


func _move(steps: int, events: Array[Dictionary]) -> void:
	if not legal_steps().has(steps):
		return
	var p := current_player()
	var costs := step_costs(current, steps)
	var cost := FuelRules.total(costs)
	var from := p.progress
	var overtook := overtakes_on_colour(current, steps)
	var pit_path: Array[bool] = []
	for s in range(1, steps + 1):
		pit_path.append(on_pit(current, from + s))
	var start := pit_start_of(current) if pit_path.has(true) else 0
	p.progress += steps
	p.fuel -= cost
	if pit_path.back():
		p.in_pit = true
		p.pit_start = start
	elif pit_path.has(true) or p.in_pit:
		_leave_pit(p)
	_arrive(current)
	events.append({"type": "car_moved", "player": current, "from": from, "to": p.progress, "cost": cost,
		"costs": costs, "overtook": overtook, "pit": pit_path})
	if cost >= SKID_COST:
		p.skids += 1
		events.append({"type": "skid", "player": current, "count": p.skids})
		if p.skids == SKIDS_PER_PIT and track.has_pit():
			events.append({"type": "tyres_worn", "player": current})
	if _check_finish(current, events):
		if phase != Phase.OVER:
			_end_turn(events)
		return
	_spin_if_due(events)
	_end_turn(events)


## Back on the road after the pit lane: ready for the next stop.
func _leave_pit(p: PlayerState) -> void:
	p.in_pit = false
	p.pit_served = false
	p.pit_wanted = false


func _arrive(player: int) -> void:
	_arrivals += 1
	players[player].arrived = _arrivals


## After a third 1: the car goes back by the top spin card, stopping before a full space and
## never past the start. Costs no petrol.
func _spin_if_due(events: Array[Dictionary]) -> void:
	if not spin_due:
		return
	spin_due = false
	if spin_pile.is_empty():
		spin_pile = spin_discard.duplicate()
		spin_discard.clear()
		_shuffle(spin_pile)
		events.append({"type": "spin_reshuffled", "count": spin_pile.size()})
	var card: int = spin_pile.pop_back()
	spin_discard.append(card)
	var p := current_player()
	var from := p.progress
	var lowest := p.pit_start if p.in_pit else 0  # not back out of the pit entry
	for _i in card:
		var back := p.progress - 1
		if p.progress <= lowest or (not p.in_pit and back > 0 and is_full(back, current)):
			break
		p.progress = back
	if p.progress != from:
		_arrive(current)
	events.append({"type": "spun", "player": current, "card": card, "from": from, "to": p.progress})


## Clears this turn's roll and cards and hands the turn on.
func _end_turn(events: Array[Dictionary]) -> void:
	var p := current_player()
	p.last_turn_lap = maxi(p.last_turn_lap, turn_lap)
	dice = 0
	power_bonus = 0
	card_bonus = 0
	selected_card = -1
	power_selected = false
	spin_due = false
	phase = Phase.ROLL
	_advance_to_next_player(events)


## Marks `player` finished if they have covered the race length. Ends the race when nobody is
## left racing. Returns true when they finished.
func _check_finish(player: int, events: Array[Dictionary]) -> bool:
	var p := players[player]
	if p.finished or p.in_pit or p.progress < race_length():
		return false
	p.finished = true
	p.off_track = false
	finishers.append(player)
	p.place = finishers.size()
	if winner < 0:
		winner = player
	events.append({"type": "player_finished", "player": player, "place": p.place})
	_end_if_nobody_racing(events)
	return true


## Ends the race when every car has finished or retired.
func _end_if_nobody_racing(events: Array[Dictionary]) -> bool:
	for i in players.size():
		if is_racing(i):
			return false
	dice = 0
	power_bonus = 0
	card_bonus = 0
	phase = Phase.OVER
	events.append({"type": "race_over", "winner": winner, "results": results()})
	return true


## Final order: finishers first to last, then retirees, the last to retire first.
func results() -> Array[int]:
	var out := finishers.duplicate()
	for i in range(retirees.size() - 1, -1, -1):
		out.append(retirees[i])
	return out


## Hands the turn to the next player of this round still in the race, starting a new round
## (ranked by position) after the last. A player who cannot afford the next square retires:
## since every move enters that square first, they can never move again.
func _advance_to_next_player(events: Array[Dictionary]) -> void:
	while true:
		turn_index += 1
		if turn_index >= order.size():
			order = ranking()
			turn_index = 0
			round_number += 1
			if order.is_empty():
				_end_if_nobody_racing(events)
				return
		current = order[turn_index]
		var p := players[current]
		if not is_racing(current):
			continue
		if p.in_pit and not p.pit_served and p.progress == pit_box_progress(current):
			# The turn in the pit box: new tyres.
			p.pit_served = true
			p.pit_wanted = false
			p.skids = 0
			p.last_turn_lap = maxi(p.last_turn_lap, lap_of(current))
			events.append({"type": "pit_stop", "player": current})
			continue
		if not p.off_track and not can_go_on(current):
			p.stranded = true
			retirees.append(current)
			events.append({"type": "player_stranded", "player": current})
			if _end_if_nobody_racing(events):
				return
			continue
		turn_lap = lap_of(current)
		events.append({"type": "turn_started", "player": current})
		if p.off_track:
			_back_on_track(events)
		return


## The car that went off track moves the roll it held, without rolling again.
func _back_on_track(events: Array[Dictionary]) -> void:
	var p := current_player()
	p.off_track = false
	dice = int(p.held.get("dice", DICE_SIDES))
	power_bonus = int(p.held.get("power", 0))
	card_bonus = int(p.held.get("card", 0))
	p.held = {}
	phase = Phase.MOVE
	events.append({"type": "back_on_track", "player": current, "value": roll})
	_check_blocked(events)


## The whole state as plain data (JSON-safe), for saving or sending to another machine.
func to_dict() -> Dictionary:
	var roster := []
	for p in players:
		roster.append({"name": p.name, "color": p.color.to_html(), "power": p.power,
			"time": p.qualifying_ms, "progress": p.progress,
			"fuel": p.fuel, "stranded": p.stranded, "finished": p.finished, "place": p.place,
			"sixes": p.sixes, "ones": p.ones, "skids": p.skids, "cards": p.cards.duplicate(),
			"off_track": p.off_track, "held": p.held.duplicate(), "arrived": p.arrived,
			"last_turn_lap": p.last_turn_lap, "pit_box": p.pit_box, "in_pit": p.in_pit,
			"pit_start": p.pit_start, "pit_served": p.pit_served, "pit_wanted": p.pit_wanted})
	# The generator state is a 64-bit integer, too big for a JSON number: kept as text.
	return {"players": roster, "current": current, "phase": phase, "winner": winner,
		"round": round_number, "order": order.duplicate(), "turn_index": turn_index, "laps": laps,
		"dice": dice, "power_bonus": power_bonus, "card_bonus": card_bonus,
		"selected_card": selected_card, "power_selected": power_selected, "spin_due": spin_due,
		"turn_lap": turn_lap,
		"draw_pile": draw_pile.duplicate(), "discard_pile": discard_pile.duplicate(),
		"spin_pile": spin_pile.duplicate(), "spin_discard": spin_discard.duplicate(),
		"finishers": finishers.duplicate(), "retirees": retirees.duplicate(), "arrivals": _arrivals,
		"deck_rng": str(_deck_rng.state)}


## Rebuilds a state saved with to_dict(); the track is passed in, not saved.
static func from_dict(p_track: Track, data: Dictionary) -> GameState:
	var state := GameState.new()
	state.track = p_track
	for entry in data["players"]:
		var p := PlayerState.new()
		p.name = entry["name"]
		p.color = Color.html(entry["color"])
		p.power = int(entry.get("power", 0))
		p.qualifying_ms = int(entry.get("time", 0))
		p.progress = int(entry["progress"])
		p.fuel = int(entry["fuel"])
		p.stranded = bool(entry["stranded"])
		p.finished = bool(entry.get("finished", false))
		p.place = int(entry.get("place", 0))
		p.sixes = int(entry.get("sixes", 0))
		p.ones = int(entry.get("ones", 0))
		p.skids = int(entry.get("skids", 0))
		p.cards = _ints(entry.get("cards", []))
		p.off_track = bool(entry.get("off_track", false))
		var held: Dictionary = entry.get("held", {})
		for key in held:
			p.held[key] = int(held[key])
		p.arrived = int(entry.get("arrived", 0))
		p.last_turn_lap = int(entry.get("last_turn_lap", 1))
		p.pit_box = int(entry.get("pit_box", 0))
		p.in_pit = bool(entry.get("in_pit", false))
		p.pit_start = int(entry.get("pit_start", 0))
		p.pit_served = bool(entry.get("pit_served", false))
		p.pit_wanted = bool(entry.get("pit_wanted", false))
		state.players.append(p)
	state.current = int(data["current"])
	state.phase = int(data["phase"]) as Phase
	state.winner = int(data["winner"])
	state.round_number = int(data["round"])
	state.order = _ints(data.get("order", []))
	state.turn_index = int(data.get("turn_index", 0))
	state.laps = int(data["laps"])
	state.dice = int(data.get("dice", 0))
	state.power_bonus = int(data.get("power_bonus", 0))
	state.card_bonus = int(data.get("card_bonus", 0))
	state.selected_card = int(data.get("selected_card", -1))
	state.power_selected = bool(data.get("power_selected", false))
	state.spin_due = bool(data.get("spin_due", false))
	state.turn_lap = int(data.get("turn_lap", 1))
	state.draw_pile = _ints(data.get("draw_pile", []))
	state.discard_pile = _ints(data.get("discard_pile", []))
	state.spin_pile = _ints(data.get("spin_pile", []))
	state.spin_discard = _ints(data.get("spin_discard", []))
	state.finishers = _ints(data.get("finishers", []))
	state.retirees = _ints(data.get("retirees", []))
	state._arrivals = int(data.get("arrivals", 0))
	state._deck_rng.state = str(data.get("deck_rng", "0")).to_int()
	return state


## JSON gives numbers back as floats.
static func _ints(values: Array) -> Array[int]:
	var out: Array[int] = []
	for v in values:
		out.append(int(v))
	return out
