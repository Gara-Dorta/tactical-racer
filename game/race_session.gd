class_name RaceSession
extends RefCounted
## Runs one race: owns the rules (GameState), the seats' controllers and the dice.
##
## It is the authority. Seats only ask: {"type": "roll", "player": p} is answered by the
## session rolling the dice itself (and, after a six, the off-track check roll), so an online
## host can run this and clients never pick their own numbers. Every accepted action is applied and its events are broadcast through
## `events_applied`, which the presentation plays back.

signal events_applied(events: Array[Dictionary])

var config: RaceConfig
var track: Track
var state: GameState
var controllers: Array[PlayerController] = []
## Returns the next dice value. Defaults to a random roll; tests and tools can replace it.
var roll_dice: Callable
## Every accepted action, in order, with the dice values filled in: enough to replay the race.
var action_log: Array[Dictionary] = []
## Dice values to use for the next rolls, in order, before going back to random (console cheat).
var forced_dice: Array[int] = []
var _rng := RandomNumberGenerator.new()


func _init(p_config: RaceConfig, p_track: Track) -> void:
	config = p_config
	track = p_track
	_rng.randomize()
	roll_dice = _rng.randi_range.bind(1, GameState.DICE_SIDES)
	state = GameState.new()
	state.setup(track, config.seats, config.start_fuel, config.laps, _rng.randi())
	for seat in config.seats:
		var controller := _make_controller(str(seat.get("controller", RaceConfig.CONTROLLER_LOCAL_HUMAN)))
		controller.submit = submit
		controllers.append(controller)


func start() -> void:
	_broadcast(state.start())


## Applies an action from any seat. Returns false when it is refused.
func submit(action: Dictionary) -> bool:
	var accepted := action.duplicate()
	if accepted.get("type") == "roll":
		accepted["value"] = _next_dice()
		accepted.erase("check")
		if accepted["value"] == GameState.DICE_SIDES:
			accepted["check"] = _next_dice()
	var events := state.apply_action(accepted)
	if events.is_empty():
		return false
	action_log.append(accepted)
	_broadcast(events)
	return true


## Applies a cheat or fix from the developer console (see GameState.apply_cheat). It is logged
## as {"type": "cheat", "cheat": its type, ...}, in order with the actions, so a replay can
## apply it at the same point. Returns false when it is refused.
func cheat(command: Dictionary) -> bool:
	var events := state.apply_cheat(command)
	if events.is_empty():
		return false
	var logged := command.duplicate()
	logged["cheat"] = logged["type"]
	logged["type"] = "cheat"
	action_log.append(logged)
	for event in events:
		event["cheat"] = true
	_broadcast(events)
	return true


func _next_dice() -> int:
	return forced_dice.pop_front() if not forced_dice.is_empty() else roll_dice.call()


func is_local_human(player: int) -> bool:
	return controllers[player].is_local_human()


## True when seat `player` is driven by the computer.
func is_bot(player: int) -> bool:
	return controllers[player].is_bot()


## Driver `player`'s name as shown on screen: default names are message ids, translated here.
func driver_name(player: int) -> String:
	return TranslationServer.translate(state.players[player].name)


func _broadcast(events: Array[Dictionary]) -> void:
	events_applied.emit(events)
	# Deferred, so a controller that answers straight away does not nest inside this call.
	for event in events:
		match event["type"]:
			"turn_started":
				controllers[event["player"]].on_turn_started.call_deferred(state, event["player"])
			"dice_rolled", "back_on_track":
				controllers[event["player"]].on_dice_rolled.call_deferred(state, event["player"], event["value"])


func _make_controller(kind: String) -> PlayerController:
	match kind:
		RaceConfig.CONTROLLER_LOCAL_HUMAN:
			return LocalHumanController.new()
		RaceConfig.CONTROLLER_BOT:
			return BotController.new()
	push_error("RaceSession: unknown controller kind %s, using a local human" % kind)
	return LocalHumanController.new()
