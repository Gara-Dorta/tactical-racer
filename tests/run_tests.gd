extends SceneTree
## Rules tests (no visuals). Run headless:
##   flatpak run org.godotengine.Godot --headless --path . --script res://tests/run_tests.gd

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_fuel_example()
	_test_map_loads()
	_test_track_geometry()
	_test_capacity()
	_test_move_spends_fuel()
	_test_events()
	_test_illegal_actions()
	_test_fuel_limits_moves()
	_test_finish()
	_test_laps_override()
	_test_stranded()
	_test_save_and_load()
	_test_deck()
	_test_sixes_earn_cards()
	_test_playing_a_card()
	_test_reshuffle()
	_test_cheats()
	_test_console_commands()
	_test_session_rolls_the_dice()
	await _test_session_notifies_controllers()
	_test_bot_choices()
	_test_translations()
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + what)


## A 4-square loop: 0 Y, 1 R, 2 Y, 3 B.
func _small_track(laps := 3, lanes := "3333") -> Track:
	var track := Track.ring("YRYB", lanes)
	track.laps = laps
	return track


func _game(track: Track, fuel := 10, count := 2, laps := 0) -> GameState:
	var roster := []
	for i in count:
		roster.append({"name": "P%d" % i, "color": Color.WHITE})
	var g := GameState.new()
	g.setup(track, roster, fuel, laps)
	g.start()
	return g


func _roll(g: GameState, value: int) -> Array[Dictionary]:
	return g.apply_action({"type": "roll", "player": g.current, "value": value})


func _move(g: GameState, steps: int) -> Array[Dictionary]:
	return g.apply_action({"type": "move", "player": g.current, "steps": steps})


func _test_fuel_example() -> void:
	var Y := Track.SquareColor.YELLOW
	var R := Track.SquareColor.RED
	var B := Track.SquareColor.BLUE
	check(FuelRules.step_costs([Y, R, Y, B, Y]) == [0, 1, 1, 2, 2], "step costs of the rules example")
	check(FuelRules.path_cost([Y, R, Y, B, Y]) == 6, "rules example costs 6 cl")
	check(FuelRules.path_cost([]) == 0, "empty move is free")
	check(FuelRules.plain_step_costs([Y, R, Y, B, Y]) == [0, 1, 0, 2, 0], "with a card each square costs its own colour")


func _test_map_loads() -> void:
	var files := DirAccess.get_files_at("res://maps")
	check(files.has("cliffside.json") and files.has("mirage_mesa.json"), "both maps are present")
	for file in files:
		if not file.ends_with(".json"):
			continue
		var track := Track.load_json("res://maps/" + file)
		check(track != null, "%s parses" % file)
		if track == null:
			continue
		check(track.validate() == "", "%s is a closed loop: %s" % [file, track.validate()])
		check(track.colors[0] == Track.SquareColor.YELLOW, "%s starts on a yellow space" % file)
		check(track.lanes.all(func(n: int) -> bool: return n >= 1 and n <= 3), "%s: every space fits 1 to 3 cars" % file)
		check(track.pieces.any(func(p: Dictionary) -> bool: return p["kind"] == "curve" and absf(p["angle"]) not in [PI * 0.5, PI]),
			"%s has curves of other angles than 90 and 180 degrees" % file)
		check(BoardTheme.named(track.theme).id == track.theme, "%s uses a known theme" % file)
		for entry in track.props:
			check(Props.BUILDERS.has(entry["type"]), "%s: prop type %s has a builder" % [file, entry["type"]])


func _test_track_geometry() -> void:
	var ring := Track.ring("YRYB", "1232")
	check(ring.validate() == "" and ring.size() == 4, "a ring of curves closes")
	check(ring.lanes == [1, 2, 3, 2] and ring.lanes_at(5) == 2, "lanes per space, wrapping around")
	check(ring.space_point(0, 0.0).distance_to(Vector2.ZERO) < 0.001, "space 0 begins at the start")
	check(ring.space_point(3, 1.0).distance_to(Vector2.ZERO) < 0.001, "the last space ends there")
	var open := Track.from_dict({"pieces": [{"straight": 4, "spaces": "YYYY", "lanes": "3333"}]})
	check(open.validate().contains("not back at its start"), "an open road is refused")
	var bad := Track.from_dict({"pieces": [{"straight": 4, "spaces": "YYY", "lanes": "33"}]})
	check(bad.validate().contains("same"), "spaces and lanes must match")
	bad = Track.from_dict({"pieces": [{"straight": 4, "spaces": "YXY", "lanes": "343"}]})
	check(bad.validate() != "", "unknown colours and lane counts are refused")
	# A square of four straights and four quarter turns.
	var pieces := []
	for i in 4:
		pieces.append({"straight": 2, "spaces": "YY", "lanes": "33"})
		pieces.append({"curve": 90, "radius": 1, "spaces": "R", "lanes": "2"})
	var square := Track.from_dict({"pieces": pieces})
	check(square.validate() == "" and square.size() == 12, "straights and curves join into a lap")
	check(square.space_point(2, 0.0).distance_to(Vector2(2, 0)) < 0.001, "the curve starts where the straight ends")
	check(absf(square.space_heading(2, 1.0) - PI * 0.5) < 0.001, "a quarter turn right turns 90 degrees")
	check(absf(square.space_point(2, 0.5, 0.0).distance_to(Vector2(2, 1)) - 1.0) < 0.001, "it follows its radius")


func _test_capacity() -> void:
	# Spaces after the start: 1 fits 1 car, 2 fits 1, 3 fits 3.
	var g := _game(_small_track(3, "3113"), 50, 3)
	g.players[1].progress = 2
	_roll(g, 3)
	check(g.legal_steps() == [1], "a full space can be neither entered nor passed")
	g.players[1].progress = 0
	g.roll = 3
	check(g.legal_steps() == [1, 2, 3], "free again once the car has gone")
	g.players[1].progress = 6  # space 2 on the second lap is the same place
	check(g.legal_steps() == [1], "cars on another lap take up room too")
	g.players[1].stranded = true
	check(g.legal_steps() == [1, 2, 3], "a car out of petrol is off the road")
	g.players[1].stranded = false
	g.players[1].progress = 1
	g.players[2].progress = 3
	check(g.cars_on(3) == 1 and not g.is_full(3), "a three-lane space with one car has room")
	var events := g.apply_action({"type": "move", "player": 0, "steps": 2})
	check(events.is_empty(), "moving past a full space is refused")
	# Blocked right away: the roll passes the turn.
	var b := _game(_small_track(3, "3113"), 50, 2)
	b.players[1].progress = 1
	events = _roll(b, 4)
	check(events.has({"type": "player_blocked", "player": 0}), "no move at all: blocked")
	check(b.current == 1 and b.phase == GameState.Phase.ROLL and b.roll == 0, "and the turn passes")
	# The starting grid holds everyone.
	var grid := _game(_small_track(3, "1111"), 50, 4)
	check(grid.cars_on(0) == 0, "cars on the grid do not fill the start space")
	_roll(grid, 4)
	check(grid.legal_steps() == [1, 2, 3, 4], "so nobody is blocked by the grid")


func _test_move_spends_fuel() -> void:
	var g := _game(_small_track())
	check(g.current == 0 and g.phase == GameState.Phase.ROLL, "player 0 starts by rolling")
	check(not _roll(g, 3).is_empty(), "roll accepted")
	check(g.legal_steps() == [1, 2, 3], "all three steps affordable")
	check(g.move_cost(0, 3) == 4, "R, Y, B costs 1 + 1 + 2")
	check(not _move(g, 3).is_empty(), "move accepted")
	check(g.players[0].progress == 3 and g.players[0].fuel == 6, "progress and fuel updated")
	check(g.current == 1 and g.phase == GameState.Phase.ROLL, "turn passes to player 1")


func _test_events() -> void:
	var g := GameState.new()
	g.setup(_small_track(), [{"name": "A", "color": Color.RED}, {"name": "B", "color": Color.BLUE}], 10)
	check(g.start() == [{"type": "turn_started", "player": 0}], "start announces player 0")
	check(_roll(g, 2) == [{"type": "dice_rolled", "player": 0, "value": 2}], "roll event")
	check(_move(g, 2) == [
		{"type": "car_moved", "player": 0, "from": 0, "to": 2, "cost": 2, "costs": [1, 1]},
		{"type": "turn_started", "player": 1},
	], "move then next turn")


func _test_illegal_actions() -> void:
	var g := _game(_small_track())
	check(_move(g, 1).is_empty(), "cannot move before rolling")
	check(_roll(g, 7).is_empty(), "dice has six sides")
	check(g.apply_action({"type": "roll", "player": 1, "value": 3}).is_empty(), "not player 1's turn")
	check(g.apply_action({"type": "roll", "value": 3}).is_empty(), "an action must name its player")
	_roll(g, 2)
	check(_roll(g, 2).is_empty(), "cannot roll twice")
	check(_move(g, 3).is_empty(), "cannot move past the roll")
	check(_move(g, 0).is_empty(), "must move at least one square")
	check(g.apply_action({"type": "fly", "player": 0}).is_empty(), "unknown actions are refused")


func _test_fuel_limits_moves() -> void:
	var g := _game(_small_track(), 2)
	_roll(g, 3)
	check(g.legal_steps() == [1, 2], "with 2 cl, R then Y is affordable but not the blue square")


func _test_finish() -> void:
	var g := _game(_small_track(1), 50)
	_roll(g, 4)
	var events := _move(g, 4)
	check(g.phase == GameState.Phase.OVER and g.winner == 0, "a full lap of a 1-lap race wins")
	check(events.back() == {"type": "race_over", "winner": 0}, "race_over event")
	check(_roll(g, 1).is_empty(), "nothing is accepted after the race")


func _test_laps_override() -> void:
	var g := _game(_small_track(3), 50, 2, 1)
	check(g.laps == 1 and g.race_length() == 4, "race settings can override the map's laps")


func _test_stranded() -> void:
	var g := _game(_small_track(), 10)
	g.players[1].fuel = 0
	_roll(g, 1)
	var events := _move(g, 1)
	check(g.players[1].stranded, "player 1 cannot afford the red square: stranded")
	check(events.has({"type": "player_stranded", "player": 1}), "stranded event")
	check(g.current == 0, "stranded player is skipped")

	var solo := _game(_small_track(), 0, 1)
	check(solo.phase == GameState.Phase.OVER and solo.winner == -1, "race ends when nobody can move")


func _test_save_and_load() -> void:
	var track := _small_track()
	var g := _game(track, 10, 3)
	_roll(g, 3)
	_move(g, 3)
	_roll(g, 2)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict()))
	var loaded := GameState.from_dict(track, saved)
	check(loaded.to_dict() == g.to_dict(), "state survives a JSON round trip")
	check(loaded.legal_steps() == g.legal_steps(), "loaded state allows the same moves")
	g.players[1].cards.assign([8, 10])
	g.players[0].sixes = 2
	var copy := GameState.from_dict(track, JSON.parse_string(JSON.stringify(g.to_dict())))
	check(copy.to_dict() == g.to_dict() and copy.players[1].cards == [8, 10], "hands and piles are saved")
	g.discard_pile.assign(g.draw_pile)
	g.draw_pile.clear()
	copy = GameState.from_dict(track, JSON.parse_string(JSON.stringify(g.to_dict())))
	copy.current = g.current
	g._draw_card([])
	copy._draw_card([])
	check(copy.draw_pile == g.draw_pile, "a loaded state shuffles the same way")


func _test_deck() -> void:
	var g := _game(_small_track())
	check(g.draw_pile.size() == 29 and g.discard_pile.is_empty(), "the deck has 29 cards")
	for value in GameState.DECK:
		check(g.draw_pile.count(value) == GameState.DECK[value], "%d cards of %d" % [GameState.DECK[value], value])
	var again := GameState.new()
	again.setup(_small_track(), [{"name": "A", "color": Color.WHITE}], 10, 0, 0)
	check(again.draw_pile == g.draw_pile, "the same seed deals the same deck")
	var other := GameState.new()
	other.setup(_small_track(), [{"name": "A", "color": Color.WHITE}], 10, 0, 1234)
	check(other.draw_pile != g.draw_pile, "another seed shuffles differently")


## Player 0 rolls `value`, then moves one square, so it is player 0's turn again (one player).
func _turn(g: GameState, value: int) -> Array[Dictionary]:
	var events := _roll(g, value)
	_move(g, 1)
	return events


func _test_sixes_earn_cards() -> void:
	var g := _game(_small_track(20), 1000, 1)
	var top: int = g.draw_pile.back()
	_turn(g, 6)
	_turn(g, 3)
	var events := _turn(g, 6)
	check(g.players[0].sixes == 2 and g.players[0].cards.is_empty(), "two sixes: no card yet")
	check(events.has({"type": "six_rolled", "player": 0, "count": 2}), "sixes are counted")
	events = _turn(g, 6)
	check(g.players[0].cards == [top], "the third six gives the top card")
	check(events.has({"type": "card_drawn", "player": 0, "value": top, "source": "deck"}), "card drawn event")
	check(g.draw_pile.size() == 28, "the card left the deck")
	for i in 6:
		_turn(g, 6)
	check(g.players[0].sixes == 9 and g.players[0].cards.size() == 3, "a card on every third six")
	_turn(g, 6)
	check(g.players[0].cards.size() == 3, "not on the tenth")
	for i in 30:
		_turn(g, 6)
	check(g.players[0].cards.size() == 13, "it never stops: a card every third six")


func _test_playing_a_card() -> void:
	var g := _game(_small_track(), 10, 2)
	g.players[0].cards.assign([9, 7])
	check(g.apply_action({"type": "select_card", "player": 0, "card": 2}).is_empty(), "only cards in the hand")
	check(g.apply_action({"type": "select_card", "player": 1, "card": 0}).is_empty(), "only on your turn")
	var events := g.apply_action({"type": "select_card", "player": 0, "card": 1})
	check(events == [{"type": "card_selected", "player": 0, "card": 1}], "a card is marked")
	events = _roll(g, 2)
	check(events.has({"type": "card_played", "player": 0, "card": 1, "value": 7}), "the marked card is played")
	check(g.roll == 9 and g.dice == 2 and g.card_bonus == 7, "its value is added to the dice")
	check(g.players[0].cards == [9] and g.discard_pile == [7], "it goes to the discard pile")
	check(g.legal_steps().max() == 9, "the move can go up to dice + card")
	# 0 Y, 1 R, 2 Y, 3 B: R, Y, B, Y costs 1 + 0 + 2 + 0 with a card (1 + 1 + 2 + 2 without).
	check(g.move_cost(0, 4) == 3, "with a card the cost is the plain sum")
	check(g.apply_action({"type": "select_card", "player": 0, "card": 0}).is_empty(), "no marking after the roll")
	events = _move(g, 4)
	check(g.players[0].fuel == 7 and events[0]["costs"] == [1, 0, 2, 0], "the move is charged the plain sum")
	check(g.card_bonus == 0 and g.selected_card == -1, "the card is spent")
	_roll(g, 2)
	_move(g, 2)
	_roll(g, 3)
	check(g.roll == 3 and g.move_cost(0, 3) == FuelRules.path_cost(g.path_colors(0, 3)),
		"without a card the usual rule is back")


func _test_reshuffle() -> void:
	var g := _game(_small_track(50), 1000, 1)
	g.discard_pile.assign(g.draw_pile)
	g.draw_pile.clear()
	g.players[0].sixes = 2
	var events := _roll(g, 6)
	check(events.has({"type": "deck_reshuffled", "count": 29}), "an empty deck takes the discard pile back")
	check(g.draw_pile.size() == 28 and g.discard_pile.is_empty() and g.players[0].cards.size() == 1,
		"then the card is drawn from it")
	_move(g, 1)
	g.discard_pile.clear()
	g.draw_pile.clear()
	g.players[0].sixes = 5
	events = _roll(g, 6)
	check(not events.any(func(e: Dictionary) -> bool: return e["type"] == "card_drawn"), "no card when none are left")


func _test_cheats() -> void:
	var g := _game(_small_track(1), 10, 2)
	var top: int = g.draw_pile.back()
	var events := g.apply_cheat({"type": "give_card", "player": 1, "value": 0})
	check(g.players[1].cards == [top] and events[0]["source"] == "deck", "a cheat gives the top card to any player")
	g.draw_pile.assign([7])
	g.discard_pile.assign([9])
	g.apply_cheat({"type": "give_card", "player": 0, "value": 9})
	check(g.discard_pile.is_empty() and g.players[0].cards == [9], "a card of a value comes from the discard pile if needed")
	events = g.apply_cheat({"type": "give_card", "player": 0, "value": 10})
	check(events[0]["source"] == "new" and g.players[0].cards == [9, 10], "or is made when none is left")
	check(g.apply_cheat({"type": "give_card", "player": 0, "value": 5}).is_empty(), "no card of value 5")
	check(g.apply_cheat({"type": "give_card", "player": 7}).is_empty(), "no player 8")
	events = g.apply_cheat({"type": "shift_car", "player": 1, "squares": 2})
	check(g.players[1].progress == 2 and g.players[1].fuel == 10, "a car moves without using petrol")
	check(events == [{"type": "car_shifted", "player": 1, "from": 0, "to": 2}], "car_shifted event")
	g.apply_cheat({"type": "shift_car", "player": 1, "squares": -5})
	check(g.players[1].progress == 0, "not back past the start")
	g.apply_cheat({"type": "set_fuel", "player": 0, "fuel": 3})
	g.apply_cheat({"type": "set_sixes", "player": 0, "sixes": 2})
	check(g.players[0].fuel == 3 and g.players[0].sixes == 2, "petrol and sixes can be set")
	_roll(g, 6)
	check(g.players[0].cards.size() == 3, "the set sixes count towards the next card")
	events = g.apply_cheat({"type": "skip_turn"})
	check(g.current == 1 and g.phase == GameState.Phase.ROLL and events.back()["type"] == "turn_started", "skip ends the turn")
	g.players[1].fuel = 0
	g.players[1].stranded = true
	g.apply_cheat({"type": "set_fuel", "player": 1, "fuel": 5})
	check(not g.players[1].stranded, "petrol brings a stranded driver back")
	events = g.apply_cheat({"type": "shift_car", "player": 0, "squares": 4})
	check(g.phase == GameState.Phase.OVER and g.winner == 0, "moving past the line wins")
	check(g.apply_cheat({"type": "set_fuel", "player": 0, "fuel": 9}).is_empty(), "no cheats after the race")


func _test_console_commands() -> void:
	var session := RaceSession.new(RaceConfig.local_hot_seat(2), _small_track(3))
	session.start()
	var console := ConsoleCommands.new()
	check(console.run("help", session).contains("card"), "help lists the commands")
	check(console.run("fly", session).begins_with("!"), "unknown commands are errors")
	check(console.run("players", null).begins_with("!"), "no race, no cheats")
	check(ConsoleCommands.find_player("p2", session) == 1 and ConsoleCommands.find_player("me", session) == 0,
		"players by seat or me")
	var second := session.driver_name(1)
	check(ConsoleCommands.find_player(second.split(" ")[-1].to_lower(), session) == 1, "players by name")
	check(ConsoleCommands.find_player("p9", session) == -1, "no seat 9")
	console.run("card 9", session)
	check(session.state.players[0].cards == [9], "card 9 gives me a 9")
	console.run("card p2", session)
	check(session.state.players[1].cards.size() == 1, "card p2 gives the second driver a card")
	check(console.run("card 4", session).begins_with("!"), "card values are checked")
	console.run("move 3", session)
	console.run("move -1 p2", session)
	console.run("move 2 p2", session)
	check(session.state.players[0].progress == 3 and session.state.players[1].progress == 2, "move me and others")
	console.run("fuel 50", session)
	console.run("fuel -8", session)
	console.run("fuel +3 p2", session)
	check(session.state.players[0].fuel == 42 and session.state.players[1].fuel == 123, "set, take and add petrol")
	check(console.run("move", session).begins_with("!"), "move needs a number")
	console.run("dice 6 2", session)
	session.submit({"type": "roll", "player": 0})
	check(session.state.dice == 6 and session.forced_dice == [2], "dice forces the next rolls")
	console.run("skip", session)
	check(session.state.current == 1, "skip ends the turn")
	session.submit({"type": "roll", "player": 1})
	check(session.state.dice == 2, "the second forced roll")
	check(session.action_log.any(func(a: Dictionary) -> bool: return a["type"] == "cheat"), "cheats are logged")


func _test_session_rolls_the_dice() -> void:
	var config := RaceConfig.local_hot_seat(2)
	var session := RaceSession.new(config, _small_track())
	var heard: Array[Dictionary] = []
	session.events_applied.connect(func(events: Array[Dictionary]) -> void: heard.append_array(events))
	session.roll_dice = func() -> int: return 4
	session.start()
	check(session.submit({"type": "roll", "player": 0, "value": 6}), "session accepts a roll request")
	check(session.state.roll == 4, "the session decides the dice, not the request")
	check(not session.submit({"type": "move", "player": 1, "steps": 1}), "session refuses the wrong player")
	check(session.submit({"type": "move", "player": 0, "steps": 2}), "session applies a move")
	check(session.action_log.size() == 2 and session.action_log[0]["value"] == 4, "accepted actions are logged")
	check(heard.size() == 4, "every event is broadcast")


## Records what a controller is told.
class SpyController extends PlayerController:
	var heard: Array[String] = []

	func on_turn_started(_state: GameState, player: int) -> void:
		heard.append("turn %d" % player)


func _test_session_notifies_controllers() -> void:
	var config := RaceConfig.local_hot_seat(2)
	var session := RaceSession.new(config, _small_track())
	var spy := SpyController.new()
	session.controllers[0] = spy
	session.start()
	check(spy.heard.is_empty(), "controllers hear about events after the broadcast, not inside it")
	await process_frame
	check(spy.heard == ["turn 0"], "the current player's controller is told its turn started")


## A 6-square loop, 0 Y, 1 Y, 2 Y, 3 B, 4 Y, 5 R, for bot decisions.
func _bot_game(fuel: int, roll: int, progress := 0, laps := 3) -> GameState:
	var track := Track.ring("YYYBYR")
	track.laps = laps
	var g := _game(track, fuel, 1)
	g.players[0].progress = progress
	_roll(g, roll)
	return g


func _test_bot_choices() -> void:
	check(BotController.choose_steps(_bot_game(100, 5)) == 5, "with plenty of petrol the bot goes all the way")
	var with_cards := _game(_small_track(), 10, 1)
	check(BotController.choose_card(with_cards) == -1, "no card to play")
	with_cards.players[0].cards.assign([7, 10, 8])
	check(BotController.choose_card(with_cards) == 1, "the bot plays its best card")
	check(BotController.choose_steps(_bot_game(3, 5)) == 2, "short of petrol it stops before the blue square")
	check(BotController.choose_steps(_bot_game(100, 6, 2, 1)) == 4, "it takes the move that finishes the race")
	# 2 cl left, roll 2 from square 3: Y costs 0, then R costs 1 and leaves 1 cl for the Y after it.
	var g := _bot_game(2, 2, 3)
	var choice := BotController.choose_steps(g)
	var fuel_after := 2 - g.move_cost(0, choice)
	check(fuel_after >= Track.cost_of(g.track.color_at(3 + choice + 1)), "it never strands itself when it can avoid it")


## Every string in locale/messages.pot has a translation in each locale, with the same
## placeholders in the same order (a missing %d would break the formatting at runtime).
func _test_translations() -> void:
	var pot := FileAccess.get_file_as_string("res://locale/messages.pot")
	var ids: Array[String] = []
	for line in pot.split("\n"):
		if line.begins_with("msgid \"") and line != "msgid \"\"":
			ids.append(str(JSON.parse_string(line.trim_prefix("msgid "))))
	check(ids.size() > 40, "messages.pot lists the game's strings")
	var placeholders := RegEx.create_from_string("%[ds]")
	for path in ProjectSettings.get_setting("internationalization/locale/translations"):
		var translation: Translation = load(path)
		check(translation != null, "%s loads" % path)
		if translation == null:
			continue
		for id in ids:
			var text := translation.get_message(id)
			check(text != "", "%s translates \"%s\"" % [path, id])
			var want := placeholders.search_all(id).map(func(m: RegExMatch) -> String: return m.get_string())
			var got := placeholders.search_all(text).map(func(m: RegExMatch) -> String: return m.get_string())
			check(want == got, "%s keeps the placeholders of \"%s\"" % [path, id])
