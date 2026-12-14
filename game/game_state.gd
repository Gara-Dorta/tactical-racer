class_name GameState
extends RefCounted
## The rules and the state of one race, with no visuals.
##
## Every change goes through apply_action() with a plain Dictionary naming the acting player:
##   {"type": "select_card", "player": 0, "card": index in hand, or -1 for none}  (before rolling)
##   {"type": "roll", "player": 0, "value": 1..6}
##   {"type": "move", "player": 0, "steps": 1..roll}
## It returns the events that happened, in order (empty when the action is illegal):
##   {"type": "turn_started", "player": p}
##   {"type": "card_selected", "player": p, "card": i}
##   {"type": "dice_rolled", "player": p, "value": v}
##   {"type": "card_played", "player": p, "card": i, "value": v}   (the card marked before rolling)
##   {"type": "six_rolled", "player": p, "count": sixes so far}
##   {"type": "deck_reshuffled", "count": n}   (the discard pile becomes the deck)
##   {"type": "card_drawn", "player": p, "value": v, "source": "deck" | "discard" | "new"}
##   {"type": "car_moved", "player": p, "from": a, "to": b, "cost": c, "costs": [per square]}
##   {"type": "player_blocked", "player": p}   (rolled, but a full space ahead allows no move)
##   {"type": "player_stranded", "player": p}
##   {"type": "race_over", "winner": p}     (winner -1: every car ran out of petrol)
## Cheats and fixes (the developer console) go through apply_cheat() instead; see there.
## Actions and events are plain data, so they can be logged, replayed or sent over a network.
## to_dict() / from_dict() save and restore the whole state.
##
## Space capacity: each space holds as many cars as it has lanes (1 to 3). A full space can
## neither be entered nor passed, so a move stops before it; with no move left the turn passes.
## Cars still on the starting grid (progress 0) do not count, so every car fits at the start,
## and a car out of petrol is pushed off the road and blocks nobody.
##
## Bonus cards: every third six a player rolls (3rd, 6th, 9th, ...) gives them the top card of
## the deck. Before rolling they may mark one card; its value is added to the dice, and that
## move costs the plain sum of each square's own cost (no carry-over). Played cards go to the
## discard pile, which is shuffled back into the deck when the deck runs out. The shuffles use
## a seeded generator kept in the state, so a race replays the same from its actions.

enum Phase { ROLL, MOVE, OVER }

const DICE_SIDES := 6
## Bonus cards: value -> how many of them are in the deck.
const DECK := {10: 8, 9: 7, 8: 7, 7: 7}
## A card is drawn on every SIXES_PER_CARD-th six a player rolls.
const SIXES_PER_CARD := 3


## Cards in a full deck.
static func deck_size() -> int:
	var total := 0
	for value in DECK:
		total += DECK[value]
	return total


class PlayerState:
	var name: String = ""
	var color: Color = Color.WHITE
	## Squares travelled since the start; lap = progress / track size + 1.
	var progress: int = 0
	var fuel: int = 0
	## Out of petrol: cannot afford even one square, so out of the race.
	var stranded: bool = false
	## Sixes rolled so far, and the bonus cards held (their values).
	var sixes: int = 0
	var cards: Array[int] = []


var track: Track
var players: Array[PlayerState] = []
var current: int = 0
var phase: Phase = Phase.ROLL
var winner: int = -1
var round_number: int = 0
var laps: int = 3
## The dice alone and the card played with it this turn.
var dice: int = 0
var card_bonus: int = 0
## Squares the current player may move this turn: the dice plus the card.
var roll: int:
	get:
		return dice + card_bonus
## Card the current player marked to play with the next roll (index in their hand), -1 none.
var selected_card: int = -1
## Card values; the top of the deck is the end of the array.
var draw_pile: Array[int] = []
var discard_pile: Array[int] = []
var _deck_rng := RandomNumberGenerator.new()


## roster: Array of {"name": String, "color": Color}. laps 0 keeps the track's own lap count.
## deck_seed decides the order of the bonus cards.
func setup(p_track: Track, roster: Array, start_fuel: int, p_laps := 0, deck_seed := 0) -> void:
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
	winner = -1
	round_number = 0
	dice = 0
	card_bonus = 0
	selected_card = -1
	_deck_rng.seed = deck_seed
	draw_pile.clear()
	discard_pile.clear()
	for value in DECK:
		for _i in DECK[value]:
			draw_pile.append(value)
	_shuffle(draw_pile)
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


## True while `player` is moving with a card: each square then costs only its own colour.
func plays_card(player: int) -> bool:
	return player == current and phase == Phase.MOVE and card_bonus > 0


## Cost of each square of a move of `steps`, in order, under the rule that applies now.
func step_costs(player: int, steps: int) -> Array[int]:
	var colors := path_colors(player, steps)
	return FuelRules.plain_step_costs(colors) if plays_card(player) else FuelRules.step_costs(colors)


func move_cost(player: int, steps: int) -> int:
	return FuelRules.total(step_costs(player, steps))


## True when a car at `progress` with `fuel` can afford the next square. Every move enters that
## square first, so a car that cannot is stranded for good.
func can_afford_next(progress: int, fuel: int) -> bool:
	return Track.cost_of(track.color_at(progress + 1)) <= fuel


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
	var from := players[current].progress
	for s in range(1, affordable_steps() + 1):
		if from + s < race_length() and is_full(from + s, current):
			break
		out.append(s)
	return out


## Cars standing on the space reached after `progress` (any lap), leaving out `ignore`, cars
## still on the starting grid and cars out of the race.
func cars_on(progress: int, ignore := -1) -> int:
	var space := posmod(progress, track.size())
	var count := 0
	for i in players.size():
		var p := players[i]
		if i != ignore and p.progress > 0 and not p.stranded and posmod(p.progress, track.size()) == space:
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
		"roll":
			_roll(int(action.get("value", 0)), events)
		"move":
			_move(int(action.get("steps", 0)), events)
	return events


func _select_card(card: int, events: Array[Dictionary]) -> void:
	if phase != Phase.ROLL or card < -1 or card >= players[current].cards.size():
		return
	selected_card = card
	events.append({"type": "card_selected", "player": current, "card": card})


func _roll(value: int, events: Array[Dictionary]) -> void:
	if phase != Phase.ROLL or value < 1 or value > DICE_SIDES:
		return
	var p := players[current]
	dice = value
	card_bonus = 0
	phase = Phase.MOVE
	events.append({"type": "dice_rolled", "player": current, "value": value})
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
	if legal_steps().is_empty():
		# A full space right ahead: the roll (and any card played) is lost.
		events.append({"type": "player_blocked", "player": current})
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
##   {"type": "skip_turn"}   the current player's turn ends where it stands
## Events: card_drawn, deck_reshuffled, car_shifted {player, from, to}, fuel_set {player, fuel},
## sixes_set {player, sixes}, turn_started, player_stranded, race_over.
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
			var from := p.progress
			p.progress = maxi(p.progress + int(cheat.get("squares", 0)), 0)
			if p.progress == from:
				return events
			events.append({"type": "car_shifted", "player": player, "from": from, "to": p.progress})
			_unstrand(player)
			_check_finish(player, events)
		"set_fuel":
			p.fuel = maxi(int(cheat.get("fuel", p.fuel)), 0)
			events.append({"type": "fuel_set", "player": player, "fuel": p.fuel})
			_unstrand(player)
		"set_sixes":
			p.sixes = maxi(int(cheat.get("sixes", p.sixes)), 0)
			events.append({"type": "sixes_set", "player": player, "sixes": p.sixes})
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
	if p.stranded and can_afford_next(p.progress, p.fuel):
		p.stranded = false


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
	var p := players[current]
	var costs := step_costs(current, steps)
	var cost := FuelRules.total(costs)
	var from := p.progress
	p.progress += steps
	p.fuel -= cost
	events.append({"type": "car_moved", "player": current, "from": from, "to": p.progress, "cost": cost, "costs": costs})
	if not _check_finish(current, events):
		_end_turn(events)


## Clears this turn's roll and card and hands the turn on.
func _end_turn(events: Array[Dictionary]) -> void:
	dice = 0
	card_bonus = 0
	selected_card = -1
	phase = Phase.ROLL
	_advance_to_next_player(events)


## Ends the race if `player` has covered its length. Returns true when it did.
func _check_finish(player: int, events: Array[Dictionary]) -> bool:
	if players[player].progress < race_length():
		return false
	dice = 0
	card_bonus = 0
	winner = player
	phase = Phase.OVER
	events.append({"type": "race_over", "winner": player})
	return true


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
		if not can_afford_next(p.progress, p.fuel):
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
			"fuel": p.fuel, "stranded": p.stranded, "sixes": p.sixes, "cards": p.cards.duplicate()})
	# The generator state is a 64-bit integer, too big for a JSON number: kept as text.
	return {"players": roster, "current": current, "phase": phase, "roll": roll,
		"winner": winner, "round": round_number, "laps": laps, "dice": dice,
		"card_bonus": card_bonus, "selected_card": selected_card, "draw_pile": draw_pile.duplicate(),
		"discard_pile": discard_pile.duplicate(), "deck_rng": str(_deck_rng.state)}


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
		p.sixes = int(entry.get("sixes", 0))
		p.cards = _ints(entry.get("cards", []))
		state.players.append(p)
	state.current = int(data["current"])
	state.phase = int(data["phase"]) as Phase
	state.winner = int(data["winner"])
	state.round_number = int(data["round"])
	state.laps = int(data["laps"])
	state.dice = int(data.get("dice", data["roll"]))
	state.card_bonus = int(data.get("card_bonus", 0))
	state.selected_card = int(data.get("selected_card", -1))
	state.draw_pile = _ints(data.get("draw_pile", []))
	state.discard_pile = _ints(data.get("discard_pile", []))
	state._deck_rng.state = str(data.get("deck_rng", "0")).to_int()
	return state


## JSON gives numbers back as floats.
static func _ints(values: Array) -> Array[int]:
	var out: Array[int] = []
	for v in values:
		out.append(int(v))
	return out
