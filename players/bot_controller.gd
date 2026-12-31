class_name BotController
extends PlayerController
## A simple computer driver. It rolls, then picks how far to go by weighing squares gained
## against petrol spent, given how much petrol it has left for the rest of the race:
## - when it can finish the race it goes as far as it can, since the furthest car may win;
## - it never makes a move that leaves it unable to afford the next square (stranded);
## - with plenty of petrol it goes as far as it can, when short it avoids pricey squares;
## - it plays its best bonus card as soon as it has one (a card adds options and makes the
##   move cheaper), unless the roll alone could finish the race, as a card cannot;
## - on a circuit with a pit lane each skid counts against a move, and once its tyres are
##   PIT_WEAR worn it pits by choice when the entry is near, unless that would end after the finish.

## A pit stop's lost turns weigh as much as this many squares, shared out among the skids that
## wear out a set of tyres (2 squares a skid on a full-length circuit).
const PIT_PENALTY := 10.0
## How worn the tyres (a share of the skids that wear them out) before the bot pits by choice:
## 3 skids of 5, 2 of 3 on a short circuit. And how near the entry must be (squares).
const PIT_WEAR := 0.6
const PIT_REACH := 8

## Seconds the bot "thinks" before each action, so people can follow it.
var think_time := 0.6


func is_bot() -> bool:
	return true


func on_turn_started(state: GameState, player: int) -> void:
	await _think()
	if not _still_to_roll(state, player):
		return
	var choices: Array[Dictionary] = []
	var card := choose_card(state)
	if card >= 0 and state.selected_card != card:
		choices.append({"type": "select_card", "player": player, "card": card})
	if wants_pit(state):
		choices.append({"type": "select_pit", "player": player, "on": true})
	for choice in choices:
		submit.call(choice)
		await _think()
		if not _still_to_roll(state, player):
			return
	submit.call({"type": "roll", "player": player})


## Skids from which the bot pits by choice.
static func skids_to_pit(state: GameState) -> int:
	return roundi(state.track.skids_per_pit() * PIT_WEAR)


## True when the current player should choose to stop at the next pit entry: worn tyres, the
## entry close, and the stop over before the finish.
static func wants_pit(state: GameState) -> bool:
	var p := state.current_player()
	if not state.can_select_pit() or p.pit_wanted or p.skids < skids_to_pit(state):
		return false
	var entry := state.pit_start_of(state.current)
	return entry - p.progress <= PIT_REACH and entry + state.track.pit_length() - state.track.pit_extra() < state.finish_line(state.current)


## The card the current player should play with this roll (index in hand), -1 for none.
static func choose_card(state: GameState) -> int:
	if not state.can_play_card():
		return -1
	var p := state.current_player()
	var reach := GameState.DICE_SIDES + (p.power if state.power_ready() else 0)
	if p.progress + reach >= state.finish_line(state.current):
		return -1  # it may finish without one
	var cards := p.cards
	return cards.find(cards.max())


func on_dice_rolled(state: GameState, player: int, _value: int) -> void:
	await _think()
	if _still_my_turn(state, player, GameState.Phase.MOVE):
		submit.call({"type": "move", "player": player, "steps": choose_steps(state)})


## The move this bot makes in `state` (the current player has rolled). Pure, so it is testable.
static func choose_steps(state: GameState) -> int:
	var options := state.move_options()
	var p := state.current_player()
	var remaining := state.finish_line(state.current) - p.progress
	if state.progress_after(state.current, options.back()["steps"]) >= state.finish_line(state.current):
		return options.back()["steps"]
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
			score -= PIT_PENALTY / state.track.skids_per_pit()
		if not state.can_afford_next(state.progress_after(state.current, steps), fuel_left):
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


## The same while it is this bot's to roll, unless it only has the roll it made in a roll-off left
## to move, which the session uses by itself.
func _still_to_roll(state: GameState, player: int) -> bool:
	return submit.is_valid() and state.current == player and state.can_choose()
