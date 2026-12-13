class_name RaceSession
extends RefCounted
## Runs one race: owns the rules (GameState), the seats' controllers and the dice.
##
## It is the authority. Seats only ask: {"type": "roll", "player": p} is answered by the
## session rolling the dice itself, so an online host can run this and clients never pick
## their own numbers. Every accepted action is applied and its events are broadcast through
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
## When true, controllers only hear about events once release_controllers() is called; the
## race sets it so bots wait until the screen has finished showing the previous move.
var hold_controllers := false

var _pending_notices: Array[Callable] = []

var _rng := RandomNumberGenerator.new()


func _init(p_config: RaceConfig, p_track: Track) -> void:
	config = p_config
	track = p_track
	_rng.randomize()
	roll_dice = _rng.randi_range.bind(1, GameState.DICE_SIDES)
	state = GameState.new()
	state.setup(track, config.seats, config.start_fuel, config.laps)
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
		accepted["value"] = roll_dice.call()
	var events := state.apply_action(accepted)
	if events.is_empty():
		return false
	action_log.append(accepted)
	_broadcast(events)
	return true


func is_local_human(player: int) -> bool:
	return controllers[player].is_local_human()


## Lets controllers react to the events held back while hold_controllers is on.
func release_controllers() -> void:
	var notices := _pending_notices
	_pending_notices = []
	for notice in notices:
		notice.call_deferred()


func _broadcast(events: Array[Dictionary]) -> void:
	# Queue the notices before telling the presentation, which may release them straight away.
	for event in events:
		match event["type"]:
			"turn_started":
				_pending_notices.append(controllers[event["player"]].on_turn_started.bind(state, event["player"]))
			"dice_rolled":
				_pending_notices.append(controllers[event["player"]].on_dice_rolled.bind(state, event["player"], event["value"]))
	events_applied.emit(events)
	# Deferred so a controller that answers straight away does not nest inside this call.
	if not hold_controllers:
		release_controllers()


func _make_controller(kind: String) -> PlayerController:
	match kind:
		RaceConfig.CONTROLLER_LOCAL_HUMAN:
			return LocalHumanController.new()
		RaceConfig.CONTROLLER_BOT:
			return BotController.new()
	push_error("RaceSession: unknown controller kind %s, using a local human" % kind)
	return LocalHumanController.new()
