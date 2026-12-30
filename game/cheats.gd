class_name Cheats
extends RefCounted
## Cheats and fixes from the developer console, applied to a GameState for any player and
## outside the turn order. apply() returns the events, or an empty array when the cheat is
## refused (bad values, race over):
##   {"type": "give_card", "player": p, "value": 7..10, or 0 for the top of the deck}
##       Takes that card from the deck, else the discard pile, else makes a new one.
##   {"type": "shift_car", "player": p, "squares": n}   n < 0 goes back (not past the grid)
##   {"type": "set_fuel", "player": p, "fuel": n}
##   {"type": "set_counter", "player": p, "counter": one of COUNTERS, "value": n}
##   {"type": "skip_turn"}   the current player's turn ends where it stands
## Events: card_drawn, deck_reshuffled, car_shifted {player, from, to}, fuel_set {player, fuel},
## counter_set {player, counter, value}, turn_started, player_finished, player_stranded,
## race_over.

## The PlayerState counters set_counter may change.
const COUNTERS := ["sixes", "ones", "skids", "power"]


static func apply(state: GameState, cheat: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if state.phase == GameState.Phase.OVER:
		return events
	var player := int(cheat.get("player", state.current))
	if player < 0 or player >= state.players.size():
		return events
	var p := state.players[player]
	match str(cheat.get("type", "")):
		"give_card":
			_give_card(state, player, int(cheat.get("value", 0)), events)
		"shift_car":
			if p.finished:
				return events
			var from := p.progress
			p.progress = maxi(p.progress + int(cheat.get("squares", 0)), state.grid_back())
			if p.progress == from:
				return events
			state._arrive(player)
			events.append({"type": "car_shifted", "player": player, "from": from, "to": p.progress})
			_unstrand(state, player)
			if state._check_finish(player, events) and player == state.current \
					and state.phase != GameState.Phase.OVER:
				state._end_turn(events)
		"set_fuel":
			p.fuel = maxi(int(cheat.get("fuel", p.fuel)), 0)
			events.append({"type": "fuel_set", "player": player, "fuel": p.fuel})
			_unstrand(state, player)
		"set_counter":
			var counter := str(cheat.get("counter", ""))
			if not counter in COUNTERS:
				return events
			p.set(counter, maxi(int(cheat.get("value", 0)), 0))
			events.append({"type": "counter_set", "player": player, "counter": counter, "value": p.get(counter)})
		"skip_turn":
			state._end_turn(events)
	return events


## Gives `player` a card of `value` (7..10): from the deck, else the discard pile, else a new
## one. Value 0 draws the top card instead.
static func _give_card(state: GameState, player: int, value: int, events: Array[Dictionary]) -> void:
	if value == 0:
		state._draw_card(events, player)
		return
	if not GameState.DECK.has(value):
		return
	var source := "new"
	for pile: Array[int] in [state.draw_pile, state.discard_pile]:
		if pile.has(value):
			pile.erase(value)
			source = "deck" if pile == state.draw_pile else "discard"
			break
	state.players[player].cards.append(value)
	events.append({"type": "card_drawn", "player": player, "value": value, "source": source})


## A stranded player who can afford the next square again is back in the race.
static func _unstrand(state: GameState, player: int) -> void:
	var p := state.players[player]
	if p.stranded and state.can_go_on(player):
		p.stranded = false
		state.retirees.erase(player)
		state._update_places()
