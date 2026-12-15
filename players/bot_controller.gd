class_name BotController
extends PlayerController
## A simple computer driver. It rolls, then picks how far to go by weighing squares gained
## against petrol spent, given how much petrol it has left for the rest of the race:
## - a move that finishes the race always wins;
## - it never makes a move that leaves it unable to afford the next square (stranded);
## - with plenty of petrol it goes as far as it can, when short it avoids pricey squares;
## - it plays its best bonus card as soon as it has one (a card only adds options and makes
##   the move cheaper);
## - it adds its power whenever it may (more squares to choose from: the move weighs them);
## - on a circuit with a pit lane each skid counts against a move, and with SKIDS_TO_PIT skids
##   or more it pits by choice when the entry is near, unless that would end after the finish.

## A skid weighs as much as this many squares (a fifth of a pit stop's lost turns).
const SKID_PENALTY := 2.0
## Skids from which the bot pits by choice, and how near the entry must be (squares).
const SKIDS_TO_PIT := 3
const PIT_REACH := 8

## Seconds the bot "thinks" before each action, so people can follow it.
var think_time := 0.6


func is_bot() -> bool:
	return true


func on_turn_started(state: GameState, player: int) -> void:
	await _think()
	if not _still_my_turn(state, player, GameState.Phase.ROLL):
		return
	var choices: Array[Dictionary] = []
	var card := choose_card(state)
	if card >= 0 and state.selected_card != card:
		choices.append({"type": "select_card", "player": player, "card": card})
	if state.power_ready() and not state.power_selected:
		choices.append({"type": "select_power", "player": player, "on": true})
	if wants_pit(state):
		choices.append({"type": "select_pit", "player": player, "on": true})
	for choice in choices:
		submit.call(choice)
		await _think()
		if not _still_my_turn(state, player, GameState.Phase.ROLL):
			return
	submit.call({"type": "roll", "player": player})


## True when the current player should choose to stop at the next pit entry: worn tyres, the
## entry close, and the stop over before the finish.
static func wants_pit(state: GameState) -> bool:
	var p := state.current_player()
	if not state.can_select_pit() or p.pit_wanted or p.skids < SKIDS_TO_PIT:
		return false
	var entry := state.pit_start_of(state.current)
	return entry - p.progress <= PIT_REACH and entry + state.track.pit_length() < state.race_length()


## The card the current player should play with this roll (index in hand), -1 for none.
static func choose_card(state: GameState) -> int:
	var cards := state.current_player().cards
	if cards.is_empty():
		return -1
	return cards.find(cards.max())


func on_dice_rolled(state: GameState, player: int, _value: int) -> void:
	await _think()
	if _still_my_turn(state, player, GameState.Phase.MOVE):
		submit.call({"type": "move", "player": player, "steps": choose_steps(state)})


## The move this bot makes in `state` (the current player has rolled). Pure, so it is testable.
static func choose_steps(state: GameState) -> int:
	var options := state.move_options()
	var p := state.current_player()
	var remaining := state.race_length() - p.progress
	for option in options:
		if option["steps"] >= remaining:
			return option["steps"]
	# Petrol per square still to cover; a small budget makes each cl weigh more.
	var budget := float(p.fuel) / remaining
	var cl_weight := clampf(0.6 / maxf(budget, 0.05), 0.2, 4.0)
	var best: int = options[0]["steps"]
	var best_score := -INF
	for option in options:
		var steps: int = option["steps"]
		var cost: int = option["cost"]
		var fuel_left := p.fuel - cost
		var score := steps - cost * cl_weight
		if cost >= GameState.SKID_COST and state.track.has_pit():
			score -= SKID_PENALTY
		if not state.can_afford_next(p.progress + steps, fuel_left):
			score -= 1000.0  # would be stranded on the next turn
		if score >= best_score:
			best = steps
			best_score = score
	return best


func _think() -> void:
	if wait_for_view.is_valid():
		await wait_for_view.call()
	if think_time > 0.0:
		await (Engine.get_main_loop() as SceneTree).create_timer(think_time, false).timeout


## False if the race moved on while thinking (abandoned, restarted, or not our turn any more).
func _still_my_turn(state: GameState, player: int, phase: GameState.Phase) -> bool:
	return submit.is_valid() and state.current == player and state.phase == phase
