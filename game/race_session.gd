class_name RaceSession
extends RefCounted
## Runs one race: owns the rules (GameState), the seats' controllers and the dice.
##
## There is no practice lap: the session draws each driver's qualifying time at random. The
## fastest gets the circuit's Track.top_power() as starting power, the next one less, and so
## on; the cars line up on the starting grid in that order (see GameState).
##
## It is the authority. Seats only ask: {"type": "roll", "player": p} is answered by the
## session rolling the dice itself (and, after a six, the off-track check roll), so an online
## host can run this and clients never pick their own numbers. Every accepted action is
## applied and its events are broadcast through `events_applied`, which the presentation plays
## back.
##
## Online, the host runs this and sends each accepted action (`action_accepted`) to the
## clients, whose ClientSession applies it to a copy of the state.

signal events_applied(events: Array[Dictionary])
## An action (or logged cheat) was accepted, as it went into action_log at index `seq`.
signal action_accepted(action: Dictionary, seq: int)

## Qualifying times are drawn within this many milliseconds of the circuit's benchmark (one
## second a square, as in the ruleset's practice table).
const QUALIFYING_SPREAD_MS := 8000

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
## The race is played online (see OnlineHost): other computers see it, so cheats must be ones
## they see too.
var online := false
var _rng := RandomNumberGenerator.new()
## When not 0, every new session seeds its dice, grid and decks with this instead of a random
## seed, so a scripted run plays the same every time (tests set it).
static var fixed_seed := 0


## `saved_state` (GameState.to_dict, e.g. from SavedGame) carries on a saved race instead of
## drawing a new grid; call resume() rather than start() then.
func _init(p_config: RaceConfig, p_track: Track, saved_state := {}) -> void:
	config = p_config
	track = p_track
	if fixed_seed != 0:
		_rng.seed = fixed_seed
	else:
		_rng.randomize()
	roll_dice = _rng.randi_range.bind(1, GameState.DICE_SIDES)
	if not saved_state.is_empty():
		state = GameState.from_dict(track, saved_state)
	else:
		state = GameState.new()
		var roster: Array[Dictionary] = []
		var grid := draw_grid(config.seats.size(), track.size(), _rng, track.top_power())
		for i in config.seats.size():
			var entry: Dictionary = config.seats[i].duplicate()
			entry["color"] = RaceConfig.livery_of(config.seats[i])["color"]
			entry.merge(grid[i], true)
			roster.append(entry)
		state.setup(track, roster, config.start_fuel(track), config.laps, _rng.randi())
	_create_controllers()


func _create_controllers() -> void:
	controllers.clear()
	for seat in config.seats:
		var controller := _make_controller(seat)
		controller.submit = submit
		controllers.append(controller)


## Random qualifying for `count` drivers on a circuit of `spaces` squares: one {"time" (ms),
## "power"} per seat, all times different, the fastest with `top`.
static func draw_grid(count: int, spaces: int, rng: RandomNumberGenerator, top: int) -> Array[Dictionary]:
	var times: Array[int] = []
	while times.size() < count:
		var time := spaces * 1000 + rng.randi_range(-QUALIFYING_SPREAD_MS, QUALIFYING_SPREAD_MS)
		if not times.has(time):
			times.append(time)
	var ranked := times.duplicate()
	ranked.sort()
	var out: Array[Dictionary] = []
	for time in times:
		out.append({"time": time, "power": top - ranked.find(time)})
	return out


func start() -> void:
	_broadcast(state.start())


## Carries on a restored race (see _init): tells the screen whose turn it is and hands the turn
## back to that seat's controller, before or after its roll.
func resume() -> void:
	if state.phase == GameState.Phase.OVER:
		return
	var player := state.current
	events_applied.emit([{"type": "turn_started", "player": player}] as Array[Dictionary])
	if state.is_rolling():
		controllers[player].on_turn_started.call_deferred(state, player)
		_use_roll_off_roll.call_deferred(player)
	else:
		controllers[player].on_dice_rolled.call_deferred(state, player, state.dice)


## Applies an action from any seat. Returns false when it is refused.
func submit(action: Dictionary) -> bool:
	var accepted := action.duplicate()
	if accepted.get("type") == "roll":
		# In its turn after a roll-off a car already has its roll.
		var rolled_off := state.current_player().next_roll
		accepted["value"] = rolled_off if rolled_off > 0 else _next_dice()
		accepted.erase("check")
		if accepted["value"] == GameState.DICE_SIDES:
			accepted["check"] = _next_dice()
	var events := state.apply_action(accepted)
	if events.is_empty():
		return false
	_accept(accepted, events)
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
	for event in events:
		event["cheat"] = true
	_accept(logged, events)
	return true


## Logs an accepted action, tells the network about it, then shows its events.
func _accept(action: Dictionary, events: Array[Dictionary]) -> void:
	action_log.append(action)
	action_accepted.emit(action, action_log.size() - 1)
	_broadcast(events)


## A fingerprint of the whole state, for checking that a client's copy matches the host's.
func state_hash() -> int:
	return JSON.stringify(state.to_dict()).hash()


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
			"turn_started", "roll_off_turn":
				controllers[event["player"]].on_turn_started.call_deferred(state, event["player"])
				_use_roll_off_roll.call_deferred(event["player"])
			"dice_rolled", "back_on_track":
				controllers[event["player"]].on_dice_rolled.call_deferred(state, event["player"], event["value"])


## When it is `player`'s turn with the roll they made in a roll-off, there is nothing left to
## decide before moving: uses it for them, once the screen has caught up.
func _use_roll_off_roll(player: int) -> void:
	var due := func() -> bool:
		return state.current == player and state.phase == GameState.Phase.ROLL and state.players[player].next_roll > 0
	if not due.call():
		return
	if controllers[player].wait_for_view.is_valid():
		await controllers[player].wait_for_view.call()
	if due.call():
		submit({"type": "roll", "player": player})


## The controller for `seat` (a RaceConfig seat). Remote seats wait for their peer's actions,
## which the online host submits for them.
func _make_controller(seat: Dictionary) -> PlayerController:
	var kind := str(seat.get("controller", RaceConfig.CONTROLLER_LOCAL_HUMAN))
	match kind:
		RaceConfig.CONTROLLER_LOCAL_HUMAN:
			return LocalHumanController.new()
		RaceConfig.CONTROLLER_BOT:
			return BotController.new()
		RaceConfig.CONTROLLER_REMOTE:
			return RemoteSeatController.new()
	push_error("RaceSession: unknown controller kind %s, using a local human" % kind)
	return LocalHumanController.new()
