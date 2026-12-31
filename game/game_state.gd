class_name GameState
extends RefCounted
## The rules and the state of one race, with no visuals (see docs/ruleset.md).
##
## Every change goes through apply_action() with a plain Dictionary naming the acting player:
##   {"type": "select_card", "player": 0, "card": index in hand, or -1 for none}  (before rolling)
##   {"type": "select_pit", "player": 0, "on": true}     (before rolling: stop at the next pit entry)
##   {"type": "roll", "player": 0, "value": 1..6, "check": 1..6}   (also a driver's roll in a
##       roll-off, and then, once it is their turn, using that roll: "value" is ignored)
##       "check" is the off-track check roll, needed when value is 6 (the session rolls both).
##   {"type": "move", "player": 0, "steps": 1..roll}
## It returns the events that happened, in order (empty when the action is illegal):
##   {"type": "grid_formed", "grid": [{"player", "time", "power"}, ...]}   (at the start, fastest
##       first; only when the drivers have power)
##   {"type": "turn_started", "player": p}
##   {"type": "card_selected", "player": p, "card": i}
##   {"type": "pit_selected", "player": p, "on": bool}
##   {"type": "dice_rolled", "player": p, "value": v}     (with "rolled_off": true when it is the
##       car's roll from a roll-off, not a new one)
##   {"type": "power_used", "player": p, "value": v}       (added to this roll, automatically)
##   {"type": "card_played", "player": p, "card": i, "value": v}   (the card marked before rolling)
##   {"type": "six_rolled", "player": p, "count": sixes so far}
##   {"type": "one_rolled", "player": p, "count": ones so far}
##   {"type": "deck_reshuffled", "count": n}   (the discard pile becomes the deck)
##   {"type": "card_drawn", "player": p, "value": v, "source": "deck" | "discard" | "new"}
##   {"type": "check_rolled", "player": p, "value": c, "off_track": bool}   (the off-track check
##       roll after every six; off_track: it was a 1, outside the pit lane)
##   {"type": "went_off_track", "player": p, "check": c}   (no move this turn)
##   {"type": "back_on_track", "player": p, "value": roll, "dice": d}  (the held roll is moved
##       now; dice: its die alone, the rest is power and card)
##   {"type": "car_moved", "player": p, "from": a, "to": b, "cost": c, "costs": [per square],
##       "overtook": bool, "pit": [per square: in the pit lane]}
##       (overtook: the cost was doubled for passing on red or blue)
##   {"type": "skid", "player": p, "count": skids so far}   (a move that cost 6 cl or more)
##   {"type": "tyres_worn", "player": p}   (the skid that wears out the tyres: a pit stop is owed)
##   {"type": "pit_stop", "player": p}     (a turn waiting in the pit box: new tyres, no skids)
##   {"type": "spin_reshuffled", "count": n}
##   {"type": "spun", "player": p, "card": v, "from": a, "to": b}
##   {"type": "player_blocked", "player": p}   (rolled, but a full space ahead allows no move)
##   {"type": "roll_off_started", "players": [...]}   (level cars, before the first has its turn)
##   {"type": "roll_off_turn", "player": p, "again": bool}   (p is to roll; again: after a tie)
##   {"type": "roll_off_rolled", "player": p, "value": v}
##   {"type": "rolled_off", "player": p, "rolls": [{"player", "values": [1..6, ...]}, ...]}
##       (everyone has rolled: p goes first, and the rolls are in the order they go; a car has as
##       many values as times it rolled, and moves the last one)
##   {"type": "player_finished", "player": p, "place": 1..}   (with "lapped": true for a lapped car.
##       The place can still change: see Finishing)
##   {"type": "player_lapped", "player": p}   (the first car has finished with p a lap or more down)
##   {"type": "player_stranded", "player": p}  (retired: cannot afford the next space)
##   {"type": "race_over", "winner": p, "results": [players, first place first]}
##       winner -1: nobody finished.
## Cheats and fixes (the developer console) go through apply_cheat() instead; see Cheats.
## Actions and events are plain data, so they can be logged, replayed or sent over a network.
## to_dict() / from_dict() save and restore the whole state.
##
## Turn order: at the start of each round the cars are ranked by distance covered and the
## leader goes first. When a car catches others up and stays on their square, they roll off when
## their turn comes (Phase.ROLL_OFF): each driver rolls, with their card and pit stop chosen as for
## any roll, ties again. The highest goes first, and each moves the number it rolled (no other roll).
## Otherwise (a car spun back level with another) level
## cars go in the order they got there. A car off track goes behind them, with no roll-off.
##
## Starting grid: the cars line up behind the start line, GRID_ROW to a square, the fastest
## qualifier first. So lap 1 is a few squares longer than the others, and it has no power.
##
## Space capacity: each space holds as many cars as it has lanes (1 to 3); the 2- and 3-lane
## spaces are the overtaking spaces. A full space can neither be entered nor passed, so a move
## stops before it; with no move left the turn passes. Cars off track, finished or out of petrol
## do not count. This holds past the finish line too, so traffic can keep a car from finishing.
##
## A move is made of parts: the dice, plus the driver's power on the first turn of a lap from
## lap 2 (added automatically), plus a bonus card. The dice and power pay the running maximum
## (FuelRules.step_costs); the card's squares pay only their own colour. Passing a car that
## stands on a red or blue space doubles the whole move's cost. A move with a card cannot cross
## the finish line: it stops before it, so the cards must be spent before the last move.
##
## Pit stops (circuits with a pit lane): after Track.skids_per_pit() skids, or by choice, a car turns
## into the pit lane at the next pit entry. Pit lane space k lies beside road space from + k, so
## the car's progress counts on as usual. It cannot pass its own pit box, waits there one turn
## (new tyres: skids back to 0), then drives out. Pit spaces cost nothing and block nobody; a car
## in the pit lane ranks behind a car that has reached the space before the entry, and crosses
## the finish line only when it is out.
##
## Finishing: in the round in which the first car finishes, the cars still to move have their turn,
## and those that finish too are placed by how far they got, so one of them can still win. In later
## rounds cars are placed in the order they cross the line. A car that would still have to cross the
## line twice when the first one finishes is lapped: it finishes the next time it crosses the line
## (finish_line()), behind every car that was not lapped.
##
## Bonus cards: every third six a player rolls gives them the top card of the deck. Spins:
## every third 1, after moving, the car goes back by the top card of the spin deck. Both decks
## are shuffled with a seeded generator kept in the state, so a race replays the same from its
## actions.

## ROLL_OFF: `current` is to roll in a roll-off, which is not their turn yet.
enum Phase { ROLL, MOVE, OVER, ROLL_OFF }

const DICE_SIDES := 6
## Bonus cards: value -> how many of them are in the deck.
const DECK := {10: 8, 9: 7, 8: 7, 7: 7}
## A card is drawn on every SIXES_PER_CARD-th six a player rolls.
const SIXES_PER_CARD := 3
## Spin cards: value (squares back) -> how many.
const SPIN_DECK := {3: 8, 2: 7, 1: 7, 0: 3}
## A spin follows every ONES_PER_SPIN-th 1 a player rolls.
const ONES_PER_SPIN := 3
## A move costing this much or more is a skid; Track.skids_per_pit() of them owe a pit stop.
const SKID_COST := 6
## The check roll after a six that sends the car off track.
const OFF_TRACK_CHECK := 1
## Cars on each square of the starting grid.
const GRID_ROW := 2


## Cards in a full deck.
static func deck_size() -> int:
	return DECK.values().reduce(func(a: int, b: int) -> int: return a + b)


static func spin_deck_size() -> int:
	return SPIN_DECK.values().reduce(func(a: int, b: int) -> int: return a + b)


var track: Track
var players: Array[PlayerState] = []
var current: int = 0
var phase: Phase = Phase.ROLL
## First place, once someone has finished; -1 before (and if nobody does).
var winner: int:
	get:
		return finishers[0] if not finishers.is_empty() else -1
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
## A third 1 was rolled this turn: the car spins once it has moved.
var spin_due: bool = false
## The roll-off going on: the cars in it, and those still to roll, the next one first.
var roll_off: Array[int] = []
var roll_off_waiting: Array[int] = []
## The lap the current player's turn started in.
var turn_lap: int = 1
## Card values; the top of each deck is the end of its array.
var draw_pile: Array[int] = []
var discard_pile: Array[int] = []
var spin_pile: Array[int] = []
var spin_discard: Array[int] = []
## The round in which the first car finished, 0 before.
var final_round: int = 0
## Players who finished, best placed first, and who retired, in order.
var finishers: Array[int] = []
var retirees: Array[int] = []
## Counts arrivals, for PlayerState.arrived.
var _arrivals: int = 0
var _deck_rng := RandomNumberGenerator.new()


## roster: Array of {"name": String, "color": Color, "power": int, "time": int ms} (power and
## time optional). The cars line up on the grid behind the start line, most power first. laps 0
## keeps the track's own lap count. deck_seed decides the order of both decks.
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
		p.fuel = start_fuel
		players.append(p)
	var grid := starting_grid()
	for place in grid.size():
		@warning_ignore("integer_division")
		players[grid[place]["player"]].progress = -1 - place / GRID_ROW
	phase = Phase.ROLL
	round_number = 0
	order.clear()
	turn_index = 0
	_clear_turn()
	roll_off.clear()
	roll_off_waiting.clear()
	turn_lap = 1
	final_round = 0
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


## True when the current player is to roll, for their turn or in a roll-off.
func is_rolling() -> bool:
	return phase == Phase.ROLL or phase == Phase.ROLL_OFF


## True when the current player may still choose what goes with their roll (a card, a pit stop):
## not when it is their turn with the roll they made in a roll-off.
func can_choose() -> bool:
	return is_rolling() and current_player().next_roll == 0


## The last square of the starting grid: no car goes further back.
func grid_back() -> int:
	return -ceili(float(players.size()) / GRID_ROW)


## Squares to cover from the start line to finish.
func race_length() -> int:
	return track.size() * laps


## The progress at which `player` finishes: the race length, or less for a lapped car.
func finish_line(player: int) -> int:
	var at := players[player].finish_at
	return at if at > 0 else race_length()


## True when `player` was a lap or more down when the first car finished.
func is_lapped(player: int) -> bool:
	return finish_line(player) < race_length()


@warning_ignore("integer_division")
func lap_of(player: int) -> int:
	return clampi(players[player].progress / track.size() + 1, 1, laps)


## The lap the leading car is on.
func leader_lap() -> int:
	var lap := 1
	for i in players.size():
		lap = maxi(lap, lap_of(i))
	return lap


## True while `player` is still racing (not finished nor out of petrol).
func is_racing(player: int) -> bool:
	return players[player].is_racing()


## True when the current player's power will be added to this turn's roll: it is the first turn
## of a lap, from lap 2 on, and they have not rolled yet.
func power_ready() -> bool:
	var p := current_player()
	return is_rolling() and p.power > 0 and not p.off_track and turn_lap >= 2 \
		and turn_lap > p.last_turn_lap


## Players ranked by position, leader first, among those still racing.
func ranking() -> Array[int]:
	var out: Array[int] = []
	for i in players.size():
		if is_racing(i):
			out.append(i)
	out.sort_custom(_ahead_of)
	return out


## True when player `a` ranks ahead of `b`: further on; level, then not off track, then by
## precedence (the roll-off, or there first), then more power.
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
	if pa.precedence != pb.precedence:
		return pa.precedence < pb.precedence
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
	return track.has_pit() and not p.in_pit and (p.pit_wanted or pit_owed(player))


## True when `player` has worn out their tyres and must stop (only on a circuit with a pit lane).
func pit_owed(player: int) -> bool:
	return track.has_pit() and players[player].skids >= track.skids_per_pit()


## True when the current player may choose (or cancel) a stop at the next pit entry: before
## rolling, outside the pit lane, on track, and before the stop is owed anyway.
func can_select_pit() -> bool:
	var p := current_player()
	return can_choose() and track.has_pit() and not p.in_pit and not p.off_track \
		and not pit_owed(current)


## True when the current player may add a card to this roll: before rolling, on track, and not
## when the very next square is past the finish line, which a move with a card cannot cross.
func can_play_card() -> bool:
	var p := current_player()
	return can_choose() and not p.cards.is_empty() and not p.off_track and _card_has_room()


## False when the current player's very next square is past their finish line.
func _card_has_room() -> bool:
	var next := current_player().progress + 1
	return progress_after(current, 1) < finish_line(current) or on_pit(current, next)


## True when the current move has a card and would otherwise reach the finish line.
func card_stops_at_line() -> bool:
	return phase == Phase.MOVE and card_bonus > 0 and progress_after(current, roll) >= finish_line(current)


## Progress where `player`'s pit lane begins: the visit they are on, or the next entry ahead.
func pit_start_of(player: int) -> int:
	var p := players[player]
	if p.in_pit:
		return p.pit_start
	return p.progress + posmod(int(track.pit["from"]) - p.progress - 1, track.size()) + 1


## Where `player` is after `steps` squares of their next move. A pit lane can have more squares
## than the road beside it; a car coming out of it is then that much less further on.
func progress_after(player: int, steps: int) -> int:
	var to := players[player].progress + steps
	var lane := _pit_span(player)
	return to - track.pit_extra() if lane.y > 0 and to >= lane.y else to


## True when square `progress` of `player`'s next move is in the pit lane.
func on_pit(player: int, progress: int) -> bool:
	var lane := _pit_span(player)
	return progress >= lane.x and progress < lane.y


## The progress span [x, y) of the pit lane on `player`'s next move: empty unless they are in it
## or bound for it.
func _pit_span(player: int) -> Vector2i:
	if not (players[player].in_pit or pit_bound(player)):
		return Vector2i.ZERO
	var start := pit_start_of(player)
	return Vector2i(start, start + track.pit_length())


## Progress of `player`'s pit box on their (next) visit.
func pit_box_progress(player: int) -> int:
	return pit_start_of(player) + track.pit_box_space(players[player].pit_box)


## Colours of the squares a move of `steps` would enter, in order.
func path_colors(player: int, steps: int) -> Array[int]:
	var out: Array[int] = []
	for s in range(1, steps + 1):
		out.append(track.color_at(progress_after(player, s)))
	return out


## One walk over the next `steps` squares of `player`'s move, which every move query reads.
## Per square: "costs" before any doubling (the dice and power squares carry the running
## maximum, the card's pay their own colour, the pit lane nothing), "pit" (in the pit lane) and
## "passes" (a car stands there on red or blue, so going beyond it doubles the move).
func _walk(player: int, steps: int) -> Dictionary:
	var from := players[player].progress
	var colors := path_colors(player, steps)
	var lane := _pit_span(player)
	var pit: Array[bool] = []
	var passes: Array[bool] = []
	for s in range(1, steps + 1):
		var in_lane := from + s >= lane.x and from + s < lane.y
		pit.append(in_lane)
		passes.append(not in_lane and colors[s - 1] != Track.SquareColor.YELLOW
			and cars_on(progress_after(player, s), player) > 0)
	var plain_from := steps
	if player == current and phase == Phase.MOVE and card_bonus > 0:
		plain_from = dice + power_bonus
	return {"costs": FuelRules.step_costs(colors, plain_from, pit), "pit": pit, "passes": passes}


## True when the first `steps` squares of a walk pass a car on red or blue (drawing level with
## it on the last square is not passing).
static func _passes_within(walk: Dictionary, steps: int) -> bool:
	return walk["passes"].slice(0, steps - 1).has(true)


## The per-square costs of a move of `steps` cut from a walk: all doubled when it overtakes on
## colour.
static func _costs_within(walk: Dictionary, steps: int) -> Array[int]:
	var costs: Array[int] = []
	costs.assign(walk["costs"].slice(0, steps))
	if _passes_within(walk, steps):
		for i in costs.size():
			costs[i] *= 2
	return costs


## True when a move of `steps` by `player` passes a car standing on a red or blue square.
func overtakes_on_colour(player: int, steps: int) -> bool:
	return _passes_within(_walk(player, steps), steps)


## Cost of each square of a move of `steps`, in order: the dice and power squares pay the
## running maximum, the card's squares their own colour, pit lane squares nothing, all doubled
## when overtaking on colour.
func step_costs(player: int, steps: int) -> Array[int]:
	return _costs_within(_walk(player, steps), steps)


func move_cost(player: int, steps: int) -> int:
	return FuelRules.total(step_costs(player, steps))


## True when a car at `progress` with `fuel` can afford the next square. Every move enters that
## square first, so a car that cannot is out of the race.
func can_afford_next(progress: int, fuel: int) -> bool:
	return Track.cost_of(track.color_at(progress + 1)) <= fuel


## True when `player` can afford their next square (always in the pit lane, where it is free).
func can_go_on(player: int) -> bool:
	var p := players[player]
	return on_pit(player, p.progress + 1) or can_afford_next(progress_after(player, 1) - 1, p.fuel)


## How many squares of the roll the current player's petrol pays for, leaving traffic aside.
func affordable_steps() -> int:
	return _affordable(_walk(current, roll))


## How many squares of a walk of the current player's the petrol pays for. Costs only grow
## with the length of a move, so the first square too dear ends it.
func _affordable(walk: Dictionary) -> int:
	var fuel := players[current].fuel
	var total := 0
	var doubled := false
	for k in walk["costs"].size():
		total += walk["costs"][k]
		if total * (2 if doubled else 1) > fuel:
			return k
		doubled = doubled or walk["passes"][k]
	return walk["costs"].size()


## Moves the current player may make now, shortest first: 1..roll squares, as far as the
## petrol allows and no further than the first full space ahead (or their own pit box, or, with
## a card, the finish line). Each is
## {"steps", "costs": [per square], "cost", "overtook", "pit": [per square: in the pit lane]}.
func move_options() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if phase != Phase.MOVE:
		return out
	var p := players[current]
	var walk := _walk(current, roll)
	var box := pit_box_progress(current) if p.in_pit or pit_bound(current) else -1
	for s in range(1, _affordable(walk) + 1):
		var at := progress_after(current, s)
		if walk["pit"][s - 1]:
			if not p.pit_served and at > box:
				break  # no driving past your own pit box
		elif is_full(at, current) or (card_bonus > 0 and at >= finish_line(current)):
			break  # a card cannot take a car over the finish line
		var costs := _costs_within(walk, s)
		var pit: Array[bool] = []
		pit.assign(walk["pit"].slice(0, s))
		out.append({"steps": s, "costs": costs, "cost": FuelRules.total(costs),
			"overtook": _passes_within(walk, s), "pit": pit})
	return out


## The step counts of move_options().
func legal_steps() -> Array[int]:
	var out: Array[int] = []
	for option in move_options():
		out.append(option["steps"])
	return out


## Cars standing on the space reached after `progress` (any lap), leaving out `ignore` and the
## cars that take no room: off track, in the pit lane, finished or out of the race.
func cars_on(progress: int, ignore := -1) -> int:
	var space := posmod(progress, track.size())
	var count := 0
	for i in players.size():
		var p := players[i]
		if i != ignore and is_racing(i) and not p.off_track and not p.in_pit \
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
		"select_pit":
			_select_pit(bool(action.get("on", false)), events)
		"roll":
			_roll(int(action.get("value", 0)), int(action.get("check", 0)), events)
		"move":
			_move(int(action.get("steps", 0)), events)
	return events


func _select_card(card: int, events: Array[Dictionary]) -> void:
	if not can_choose() or card < -1 or card >= current_player().cards.size():
		return
	if card >= 0 and not can_play_card():
		return
	selected_card = card
	events.append({"type": "card_selected", "player": current, "card": card})


## Choosing to stop at the next pit entry (or not): only with a pit lane, outside it, and
## before the stop is owed anyway.
func _select_pit(on: bool, events: Array[Dictionary]) -> void:
	if not can_select_pit():
		return
	current_player().pit_wanted = on
	events.append({"type": "pit_selected", "player": current, "on": on})


func _roll(value: int, check: int, events: Array[Dictionary]) -> void:
	if not is_rolling() or current_player().off_track:
		return
	var p := current_player()
	var from_roll_off := p.next_roll > 0
	if from_roll_off:
		value = p.next_roll
	if value < 1 or value > DICE_SIDES or (value == DICE_SIDES and (check < 1 or check > DICE_SIDES)):
		return
	if phase == Phase.ROLL_OFF:
		_roll_in_roll_off(value, events)
		return
	p.next_roll = 0
	var with_power := power_ready()
	dice = value
	power_bonus = 0
	card_bonus = 0
	phase = Phase.MOVE
	var rolled := {"type": "dice_rolled", "player": current, "value": value}
	if from_roll_off:
		rolled["rolled_off"] = true
	events.append(rolled)
	if with_power:
		power_bonus = p.power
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
		var crashed := check == OFF_TRACK_CHECK and not p.in_pit
		events.append({"type": "check_rolled", "player": current, "value": check, "off_track": crashed})
		if crashed:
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
	var value := _draw_from(draw_pile, discard_pile, "deck_reshuffled", events)
	if value < 0:
		return
	players[player].cards.append(value)
	events.append({"type": "card_drawn", "player": player, "value": value, "source": "deck"})


## Applies a cheat or fix from the developer console: see Cheats.
func apply_cheat(cheat: Dictionary) -> Array[Dictionary]:
	return Cheats.apply(self, cheat)


## Takes the top card of `pile`, first shuffling `discard` back into it when it is empty (the
## `reshuffled` event). -1 when both are empty.
func _draw_from(pile: Array[int], discard: Array[int], reshuffled: String,
		events: Array[Dictionary]) -> int:
	if pile.is_empty() and not discard.is_empty():
		pile.append_array(discard)
		discard.clear()
		_shuffle(pile)
		events.append({"type": reshuffled, "count": pile.size()})
	return -1 if pile.is_empty() else pile.pop_back()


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
	var options := move_options().filter(func(o: Dictionary) -> bool: return o["steps"] == steps)
	if options.is_empty():
		return
	var option: Dictionary = options[0]
	var p := current_player()
	var cost: int = option["cost"]
	var from := p.progress
	var pit_path: Array[bool] = option["pit"]
	var start := pit_start_of(current) if pit_path.has(true) else 0
	var to := progress_after(current, steps)
	p.progress = to
	p.fuel -= cost
	if pit_path.back():
		p.in_pit = true
		p.pit_start = start
	elif pit_path.has(true) or p.in_pit:
		p.leave_pit()
	_arrive(current)
	events.append({"type": "car_moved", "player": current, "from": from, "to": p.progress, "cost": cost,
		"costs": option["costs"], "overtook": option["overtook"], "pit": pit_path})
	if cost >= SKID_COST:
		p.skids += 1
		events.append({"type": "skid", "player": current, "count": p.skids})
		if p.skids == track.skids_per_pit() and pit_owed(current):
			events.append({"type": "tyres_worn", "player": current})
	if _check_finish(current, events):
		if phase != Phase.OVER:
			_end_turn(events)
		return
	_spin_if_due(events)
	p.caught_up = p.progress == to and _level_with(current).size() > 1  # not when it spun back
	_end_turn(events)


func _arrive(player: int) -> void:
	_arrivals += 1
	players[player].arrived = _arrivals
	players[player].precedence = _arrivals


## `player` and the cars level with it that would roll off: on the same square of the same lap, on
## the road (cars off track or in the pit lane rank behind anyway) and able to go on.
func _level_with(player: int) -> Array[int]:
	var out: Array[int] = []
	for i in players.size():
		var p := players[i]
		if p.progress == players[player].progress and p.is_racing() and not p.off_track \
				and not p.in_pit and can_go_on(i):
			out.append(i)
	return out


## Before the turn of the next player in the order: if a car caught others up here, those still to
## go this round roll off, one driver at a time. Returns whether a roll-off began.
func _start_roll_off(events: Array[Dictionary]) -> bool:
	var level := _level_with(order[turn_index])
	level.assign(level.filter(func(i: int) -> bool: return order.find(i) >= turn_index and players[i].next_roll == 0))
	if level.size() < 2 or not level.has(order[turn_index]) \
			or not level.any(func(i: int) -> bool: return players[i].caught_up):
		return false
	level.sort_custom(func(a: int, b: int) -> bool: return order.find(a) < order.find(b))
	for i in level:
		players[i].caught_up = false
		players[i].off_rolls.clear()
		players[i].next_card = -1
	roll_off.assign(level)
	roll_off_waiting.assign(level)
	phase = Phase.ROLL_OFF
	events.append({"type": "roll_off_started", "players": level.duplicate()})
	_next_in_roll_off(events, false)
	return true


## The next driver waiting is to roll, with the card they marked before a tie still marked.
func _next_in_roll_off(events: Array[Dictionary], again: bool) -> void:
	current = roll_off_waiting[0]
	turn_lap = lap_of(current)
	selected_card = current_player().next_card
	events.append({"type": "roll_off_turn", "player": current, "again": again})


## The current player's roll in the roll-off. After the last one, those who tied roll again, or
## else the cars go in the order of their rolls, each to move its last one (PlayerState.next_roll).
func _roll_in_roll_off(value: int, events: Array[Dictionary]) -> void:
	var p := current_player()
	p.off_rolls.append(value)
	p.next_card = selected_card
	selected_card = -1
	events.append({"type": "roll_off_rolled", "player": current, "value": value})
	roll_off_waiting.pop_front()
	# A cheat may have taken a car over the finish line meanwhile.
	roll_off_waiting.assign(roll_off_waiting.filter(is_racing))
	if not roll_off_waiting.is_empty():
		_next_in_roll_off(events, p.off_rolls.size() > 1)
		return
	var level: Array[int] = []
	level.assign(roll_off.filter(is_racing))
	var values := {}
	for i in level:
		values[i] = players[i].off_rolls
	roll_off_waiting.assign(_tied(level, values))
	if not roll_off_waiting.is_empty():
		_next_in_roll_off(events, true)
		return
	# Arrays compare value by value, so a later roll only separates the cars that tied before it.
	var ranked := level.duplicate()
	ranked.sort_custom(func(a: int, b: int) -> bool: return values[a] > values[b])
	var places := level.map(func(i: int) -> int: return players[i].precedence)
	places.sort()
	var turns := level.map(func(i: int) -> int: return order.find(i))
	turns.sort()
	var rolls: Array[Dictionary] = []
	for k in ranked.size():
		var car := players[ranked[k]]
		rolls.append({"player": ranked[k], "values": car.off_rolls.duplicate()})
		car.precedence = places[k]
		car.next_roll = car.off_rolls.back()
		order[turns[k]] = ranked[k]
	events.append({"type": "rolled_off", "player": ranked[0], "rolls": rolls})
	_end_roll_off()
	turn_index -= 1  # Back to the turn the roll-off came before.
	_advance_to_next_player(events)


func _end_roll_off() -> void:
	for i in roll_off:
		players[i].off_rolls.clear()
	roll_off.clear()
	roll_off_waiting.clear()
	phase = Phase.ROLL


## The players of `level` whose rolls so far are the same as someone else's.
static func _tied(level: Array[int], values: Dictionary) -> Array[int]:
	return level.filter(func(i: int) -> bool:
		return level.any(func(j: int) -> bool: return j != i and values[j] == values[i]))


## After a third 1: the car goes back by the top spin card, stopping before a full space and
## never past the back of the starting grid. Costs no petrol.
func _spin_if_due(events: Array[Dictionary]) -> void:
	if not spin_due:
		return
	spin_due = false
	var card := _draw_from(spin_pile, spin_discard, "spin_reshuffled", events)
	spin_discard.append(card)
	var p := current_player()
	var from := p.progress
	var lowest := p.pit_start if p.in_pit else grid_back()  # not back out of the pit entry
	for _i in card:
		var back := p.progress - 1
		if p.progress <= lowest or (not p.in_pit and is_full(back, current)):
			break
		p.progress = back
	if p.progress != from:
		_arrive(current)
	events.append({"type": "spun", "player": current, "card": card, "from": from, "to": p.progress})


## Clears this turn's roll and cards and hands the turn on.
func _end_turn(events: Array[Dictionary]) -> void:
	var p := current_player()
	if phase == Phase.ROLL_OFF:
		# Skipped by a cheat: the roll-off is off, and this player has had the turn it came before.
		order[order.find(current)] = order[turn_index]
		order[turn_index] = current
		_end_roll_off()
	p.last_turn_lap = maxi(p.last_turn_lap, turn_lap)
	p.next_roll = 0
	p.next_card = -1
	_clear_turn()
	phase = Phase.ROLL
	_advance_to_next_player(events)


## Forgets this turn's roll and choices.
func _clear_turn() -> void:
	dice = 0
	power_bonus = 0
	card_bonus = 0
	selected_card = -1
	spin_due = false


## Marks `player` finished if they have reached their finish line, and places them. The first to
## finish settles who is lapped. Ends the race when nobody is left racing. Returns true when they finished.
func _check_finish(player: int, events: Array[Dictionary]) -> bool:
	var p := players[player]
	if p.finished or p.in_pit or p.progress < finish_line(player):
		return false
	p.finished = true
	p.off_track = false
	var first := finishers.is_empty()
	if first:
		final_round = round_number
	var at := 0
	while at < finishers.size() and not _finishes_ahead(player, finishers[at]):
		at += 1
	finishers.insert(at, player)
	_update_places()
	var event := {"type": "player_finished", "player": player, "place": p.place}
	if is_lapped(player):
		event["lapped"] = true
	events.append(event)
	if first:
		_mark_lapped(events)
	_end_if_nobody_racing(events)
	return true


## True when `player`, finishing now, is placed ahead of `other`, who already has: with more laps
## done, or further on in the round in which the first car finished.
func _finishes_ahead(player: int, other: int) -> bool:
	if finish_line(player) != finish_line(other):
		return finish_line(player) > finish_line(other)
	return round_number == final_round and players[player].progress > players[other].progress


## The first car has finished: those still a lap or more down finish the next time they cross
## the line.
func _mark_lapped(events: Array[Dictionary]) -> void:
	for i in players.size():
		var p := players[i]
		if p.finished:
			continue
		# From the pit lane a car crosses the line only as it comes out.
		var next_line := (floori(float(_rank_progress(i)) / track.size()) + 1) * track.size()
		p.finish_at = clampi(next_line, track.size(), race_length())  # the start is no finish
		if is_lapped(i) and p.is_racing():
			events.append({"type": "player_lapped", "player": i})


## Places the cars that have finished. A lapped one is behind the cars still racing that were not
## lapped, so its place can change until the race is over.
func _update_places() -> void:
	var order_now := standings()
	for i in finishers:
		players[i].place = order_now.find(i) + 1


## Ends the race when every car has finished or retired.
func _end_if_nobody_racing(events: Array[Dictionary]) -> bool:
	for i in players.size():
		if is_racing(i):
			return false
	_clear_turn()
	phase = Phase.OVER
	events.append({"type": "race_over", "winner": winner, "results": standings()})
	return true


## The order now: finishers first to last, then the cars still racing, leader first; the lapped
## cars after the others, in the same way; then retirees, the last to retire first. Once the race
## is over these are the results.
func standings() -> Array[int]:
	var going := finishers.duplicate()
	going.append_array(ranking())
	var out := going.duplicate()
	out.sort_custom(func(a: int, b: int) -> bool:
		if finish_line(a) != finish_line(b):
			return finish_line(a) > finish_line(b)
		return going.find(a) < going.find(b))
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
		if _start_roll_off(events):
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
			_update_places()
			events.append({"type": "player_stranded", "player": current})
			if _end_if_nobody_racing(events):
				return
			continue
		p.caught_up = false
		turn_lap = lap_of(current)
		if p.next_roll > 0 and p.next_card < p.cards.size():
			selected_card = p.next_card  # marked with the roll it made in the roll-off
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
	if not _card_has_room():
		card_bonus = 0  # lapped since, right before its finish line: only the dice can cross it
	phase = Phase.MOVE
	events.append({"type": "back_on_track", "player": current, "value": roll, "dice": dice})
	_check_blocked(events)


## Top-level fields saved as they are, under their own names: ints and bools, and int arrays.
const _SAVED := ["current", "turn_index", "laps", "dice", "power_bonus", "card_bonus",
	"selected_card", "spin_due", "turn_lap", "order", "roll_off", "roll_off_waiting", "draw_pile",
	"discard_pile", "spin_pile", "spin_discard", "final_round", "finishers", "retirees"]


## The whole state as plain data (JSON-safe), for saving or sending to another machine.
func to_dict() -> Dictionary:
	# The generator state is a 64-bit integer, too big for a JSON number: kept as text.
	var out := {"players": players.map(func(p: PlayerState) -> Dictionary: return p.to_dict()),
		"phase": phase, "winner": winner, "round": round_number, "arrivals": _arrivals,
		"deck_rng": str(_deck_rng.state)}
	for key in _SAVED:
		var value: Variant = get(key)
		out[key] = value.duplicate() if value is Array else value
	return out


## Rebuilds a state saved with to_dict(); the track is passed in, not saved.
static func from_dict(p_track: Track, data: Dictionary) -> GameState:
	var state := GameState.new()
	state.track = p_track
	for entry: Dictionary in data["players"]:
		state.players.append(PlayerState.from_dict(entry))
	state.phase = int(data["phase"]) as Phase
	state.round_number = int(data["round"])
	state._arrivals = int(data.get("arrivals", 0))
	state._deck_rng.state = str(data.get("deck_rng", "0")).to_int()
	for key in _SAVED:
		if not data.has(key):
			continue
		var value: Variant = state.get(key)
		if value is Array:
			value.assign(PlayerState.ints(data[key]))
		else:
			# JSON gives every number back as a float.
			state.set(key, bool(data[key]) if value is bool else int(data[key]))
	return state
