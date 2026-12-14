class_name BotController
extends PlayerController
## A simple computer driver. It rolls, then picks how far to go by weighing squares gained
## against petrol spent, given how much petrol it has left for the rest of the race:
## - a move that finishes the race always wins;
## - it never makes a move that leaves it unable to afford the next square (stranded);
## - with plenty of petrol it goes as far as it can, when short it avoids pricey squares;
## - it plays its best bonus card as soon as it has one (a card only adds options and makes
##   the move cheaper).

## Seconds the bot "thinks" before each action, so people can follow it.
var think_time := 0.6


func is_bot() -> bool:
	return true


func on_turn_started(state: GameState, player: int) -> void:
	await _think()
	if not _still_my_turn(state, player, GameState.Phase.ROLL):
		return
	var card := choose_card(state)
	if card >= 0 and state.selected_card != card:
		submit.call({"type": "select_card", "player": player, "card": card})
		await _think()
		if not _still_my_turn(state, player, GameState.Phase.ROLL):
			return
	submit.call({"type": "roll", "player": player})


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
	var legal := state.legal_steps()
	var p := state.current_player()
	var remaining := state.race_length() - p.progress
	for steps in legal:
		if steps >= remaining:
			return steps
	# Petrol per square still to cover; a small budget makes each cl weigh more.
	var budget := float(p.fuel) / remaining
	var cl_weight := clampf(0.6 / maxf(budget, 0.05), 0.2, 4.0)
	var best := legal[0]
	var best_score := -INF
	for steps in legal:
		var cost := state.move_cost(state.current, steps)
		var fuel_left := p.fuel - cost
		var score := steps - cost * cl_weight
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
