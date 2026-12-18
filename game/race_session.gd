class_name RaceSession
extends RefCounted
## Runs one race: owns the rules (GameState), the seats' controllers and the dice.
##
## There is no practice lap: the session draws each driver's qualifying time at random. The
## fastest gets starting power top_power() (less on a short circuit), the next one less, and so on; a car starts the race
## on the square matching its power (see GameState).
##
## It is the authority. Seats only ask: {"type": "roll", "player": p} is answered by the
## session rolling the dice itself (and, after a six, the off-track check roll), so an online
## host can run this and clients never pick their own numbers. Every accepted action is
## applied and its events are broadcast through `events_applied`, which the presentation plays
## back.

signal events_applied(events: Array[Dictionary])

## The fastest qualifier's starting power, and on a short circuit (about 60% of the length).
const TOP_POWER := 25
const SHORT_TOP_POWER := 15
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
		var grid := draw_grid(config.seats.size(), track.size(), _rng, top_power(track))
		for i in config.seats.size():
			var entry: Dictionary = config.seats[i].duplicate()
			entry.merge(grid[i], true)
			roster.append(entry)
		state.setup(track, roster, config.start_fuel, config.laps, _rng.randi())
	for seat in config.seats:
		var controller := _make_controller(str(seat.get("controller", RaceConfig.CONTROLLER_LOCAL_HUMAN)))
		controller.submit = submit
		controllers.append(controller)


## Random qualifying for `count` drivers on a circuit of `spaces` squares: one {"time" (ms),
## The fastest qualifier's starting power on `track`.
static func top_power(track: Track) -> int:
	return SHORT_TOP_POWER if track.short else TOP_POWER


## "power"} per seat, all times different, the fastest with `top`.
static func draw_grid(count: int, spaces: int, rng: RandomNumberGenerator, top := TOP_POWER) -> Array[Dictionary]:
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
	if state.phase == GameState.Phase.ROLL:
		controllers[player].on_turn_started.call_deferred(state, player)
	else:
		controllers[player].on_dice_rolled.call_deferred(state, player, state.dice)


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
