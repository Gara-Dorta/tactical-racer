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
	_test_finishing_round()
	_test_lapped_cars()
	_test_laps_override()
	_test_stranded()
	_test_save_and_load()
	_test_deck()
	_test_sixes_earn_cards()
	_test_playing_a_card()
	_test_reshuffle()
	_test_cheats()
	_test_turn_order()
	_test_starting_grid()
	_test_roll_off()
	_test_cards_and_the_finish()
	_test_power()
	_test_overtaking_cost()
	_test_skids()
	_test_spins()
	_test_off_track()
	_test_pit_lane()
	_test_ruleset_defaults()
	_test_console_commands()
	_test_session_rolls_the_dice()
	_test_grid_draw()
	await _test_session_notifies_controllers()
	await _test_session_uses_the_roll_off()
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


## A race on `track` with every car already on square 0, level (_test_starting_grid tests the grid).
func _game(track: Track, fuel := 10, count := 2, laps := 0) -> GameState:
	var roster := []
	for i in count:
		roster.append({"name": "P%d" % i, "color": Color.WHITE})
	var g := GameState.new()
	g.setup(track, roster, fuel, laps)
	_put_all(g, 0)
	g.start()
	return g


func _put_all(g: GameState, progress: int) -> void:
	for p in g.players:
		p.progress = progress


func _of_type(events: Array[Dictionary], type: String) -> Array[Dictionary]:
	return events.filter(func(e: Dictionary) -> bool: return e["type"] == type)


## Rolls `value`; a six also needs the off-track check roll (2 by default: stays on track).
func _roll(g: GameState, value: int, check := 2) -> Array[Dictionary]:
	return g.apply_action({"type": "roll", "player": g.current, "value": value, "check": check})


func _move(g: GameState, steps: int) -> Array[Dictionary]:
	return g.apply_action({"type": "move", "player": g.current, "steps": steps})


func _test_fuel_example() -> void:
	var Y := Track.SquareColor.YELLOW
	var R := Track.SquareColor.RED
	var B := Track.SquareColor.BLUE
	check(FuelRules.step_costs([Y, R, Y, B, Y]) == [0, 1, 1, 2, 2], "step costs of the rules example")
	check(FuelRules.path_cost([Y, R, Y, B, Y]) == 6, "rules example costs 6 cl")
	check(FuelRules.path_cost([]) == 0, "empty move is free")
	check(FuelRules.step_costs([Y, R, Y, B, Y], 0) == [0, 1, 0, 2, 0], "with a card each square costs its own colour")


func _test_map_loads() -> void:
	var files := DirAccess.get_files_at("res://maps")
	check(files.has("cliffside.json") and files.has("mirage_mesa.json") and files.has("glacier_gap.json")
		and files.has("volcano_bay.json"), "the maps are present")
	check(RaceConfig.new().map_path == "res://maps/volcano_bay.json", "Volcano Bay is the default circuit")
	# The full-length circuits follow the ruleset: 50-80 squares, the colours of one of its
	# circuits (yellow, red, blue), a pit lane, and overtaking on some squares only. Volcano Bay is
	# circuit F as drawn on its board; Glacier Gap has three of circuit D's reds made yellow, to pay
	# for the longer first lap.
	for full in [["glacier_gap", "Glacier Gap", "D, less three reds", [37, 26, 6], 35],
			["volcano_bay", "Volcano Bay", "F", [34, 36, 10], 35]]:
		var track := Track.load_json("res://maps/%s.json" % full[0])
		check(track.size() >= 50 and track.size() <= 80 and track.laps == Track.ruleset_laps(track.size()),
			"%s has a ruleset length and lap count" % full[1])
		check([track.colors.count(Track.SquareColor.YELLOW), track.colors.count(Track.SquareColor.RED),
			track.colors.count(Track.SquareColor.BLUE)] == full[3], "%s has the colours of circuit %s" % [full[1], full[2]])
		check(track.has_pit() and track.lanes.count(1) >= full[4], "%s: a pit lane, and squares without overtaking" % full[1])
	# The short circuits are marked so, with a pit lane too; the full-length ones are not.
	for short in [["cliffside", true], ["mirage_mesa", true], ["glacier_gap", false], ["volcano_bay", false]]:
		var track := Track.load_json("res://maps/%s.json" % short[0])
		check(track.short == short[1] and track.has_pit(), "%s: short %s, with a pit lane" % short)
	# Cliffside and Glacier Gap are hidden: not offered in the menus, but found for a saved race.
	check(MapCatalog.listed().map(func(t: Track) -> String: return t.name) == ["Mirage Mesa", "Volcano Bay"],
		"the menus offer the circuits that are not hidden")
	for hidden in ["cliffside", "glacier_gap"]:
		var path := "res://maps/%s.json" % hidden
		check(MapCatalog.index_of(path) == -1 and MapCatalog.find(path) != null, "%s is hidden but still loads" % hidden)
	for file in files:
		if not file.ends_with(".json"):
			continue
		var track := Track.load_json("res://maps/" + file)
		check(track != null, "%s parses" % file)
		if track == null:
			continue
		check(track.validate() == "", "%s is a closed loop: %s" % [file, track.validate()])
		check(track.lanes.all(func(n: int) -> bool: return n >= 1 and n <= 3), "%s: every space fits 1 to 3 cars" % file)
		for back in range(1, ceili(float(RaceConfig.MAX_SEATS) / GameState.GRID_ROW) + 1):
			check(track.lanes_at(-back) >= GameState.GRID_ROW, "%s: the starting grid fits two cars %d before the line" % [file, back])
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
	g.dice = 3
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
	_put_all(g, 0)
	check(g.start() == [{"type": "turn_started", "player": 0}], "start announces player 0")
	check(_roll(g, 2) == [{"type": "dice_rolled", "player": 0, "value": 2}], "roll event")
	check(_move(g, 2) == [
		{"type": "car_moved", "player": 0, "from": 0, "to": 2, "cost": 2, "costs": [1, 1], "overtook": false,
			"pit": [false, false]},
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
	check(g.winner == 0 and g.players[0].finished and g.players[0].place == 1, "a full lap of a 1-lap race wins")
	check(events.has({"type": "player_finished", "player": 0, "place": 1}), "player_finished event")
	check(g.phase == GameState.Phase.ROLL and g.current == 1, "the others race on")
	check(g.cars_on(4, 1) == 0, "a finished car takes no room")
	_roll(g, 4)
	events = _move(g, 4)
	check(g.phase == GameState.Phase.OVER and g.players[1].place == 2, "the race ends when the last car finishes")
	check(events.back() == {"type": "race_over", "winner": 0, "results": [0, 1]}, "race_over gives the results")
	check(_roll(g, 1).is_empty(), "nothing is accepted after the race")


## A race on 10 squares a lap, the cars on these squares of it and to move in that order.
func _finish_game(squares: Array, laps := 1, colors := "YYYYYYYYYY") -> GameState:
	var g := _game(_ring(colors, "3333333333", laps), 100, squares.size())
	for i in squares.size():
		g.players[i].progress = squares[i]
	_give_turn(g, 0)
	g.order.assign(range(squares.size()))
	return g


func _test_finishing_round() -> void:
	var g := _finish_game([8, 7, 6, 5], 1, "YBYYYYYYYR")
	_roll(g, 4)
	_move(g, 4)  # squares 9 R, 0 Y, 1 B, 2 Y: 1 + 1 + 2 + 2
	check(g.players[0].fuel == 94, "the squares after the finish line cost petrol")
	check(g.phase != GameState.Phase.OVER and g.winner == 0, "the first over the line leads")
	_roll(g, 5)
	_move(g, 5)
	check(g.finishers == [0, 1], "level with it is behind it")
	_roll(g, 6)
	var events := _move(g, 6)
	check(g.finishers == [0, 1, 2], "level again")
	check(events.has({"type": "player_finished", "player": 2, "place": 3}), "in third place")
	g.players[3].progress = 8
	_roll(g, 5)
	events = _move(g, 5)
	check(g.winner == 3 and g.players[3].place == 1 and g.players[0].place == 2, "further on in that round wins")
	check(events.back()["results"] == [3, 0, 1, 2], "and the others move down a place")
	# Full spaces past the line block as anywhere, also the first one.
	var traffic := _game(_ring("YYYYYYYYYY", "1111111111", 3), 100, 2)
	traffic.players[0].progress = 28
	traffic.players[1].progress = 13
	_give_turn(traffic, 0)
	_roll(traffic, 6)
	check(traffic.legal_steps() == [1, 2, 3, 4], "a full space past the finish line stops a car before it")
	traffic.players[1].progress = 10
	check(traffic.legal_steps() == [1], "right after the line it keeps the car from finishing")
	_move(traffic, 1)
	_give_turn(traffic, 0)
	check(_of_type(_roll(traffic, 6), "player_blocked").size() == 1 and not traffic.players[0].finished,
		"which loses the turn when it is right before the line")
	# In the next round it is too late, also for a car that went off track in this one.
	var late := _finish_game([9, 8, 7])
	_roll(late, 1)
	_move(late, 1)
	_roll(late, 2)
	_move(late, 2)
	_roll(late, 6, 1)
	check(late.phase == GameState.Phase.MOVE and late.round_number == late.final_round + 1, "a car off track moves its six a round later")
	var loaded := GameState.from_dict(late.track, JSON.parse_string(JSON.stringify(late.to_dict())))
	check(loaded.to_dict() == late.to_dict(), "the finishing round is saved")
	_move(late, 6)
	check(late.phase == GameState.Phase.OVER and late.finishers == [0, 1, 2], "the furthest car, but a round late: last")


func _test_lapped_cars() -> void:
	# Three laps of 10: the first car finishes with one on its last lap, two a lap down, one two down.
	var g := _finish_game([29, 21, 17, 18, 8], 3)
	_roll(g, 1)
	var events := _move(g, 1)
	check(_of_type(events, "player_lapped").map(func(e: Dictionary) -> int: return e["player"]) == [2, 3, 4],
		"cars with the line to cross twice are lapped")
	check(not g.is_lapped(1) and g.finish_line(2) == 20 and g.finish_line(4) == 10, "they finish the next time over the line")
	_roll(g, 1)
	_move(g, 1)
	g.players[2].cards.assign([7])
	g.apply_action({"type": "select_card", "player": 2, "card": 0})
	_roll(g, 1)
	check(g.legal_steps() == [1, 2], "a card does not take a lapped car over its line either")
	_move(g, 2)
	_roll(g, 1)
	_move(g, 1)
	_roll(g, 3)
	events = _move(g, 3)
	check(_of_type(events, "player_finished") == [{"type": "player_finished", "player": 4, "place": 5, "lapped": true}],
		"a lapped car over the line is behind those still racing")
	check(g.standings() == [0, 1, 2, 3, 4], "also in the standings")
	var loaded := GameState.from_dict(g.track, JSON.parse_string(JSON.stringify(g.to_dict())))
	check(loaded.to_dict() == g.to_dict() and loaded.is_lapped(2), "lapped cars are saved")
	_give_turn(g, 3)  # instead of the roll-off of the cars level on 19
	g.order.assign([3, 2, 1])
	_roll(g, 1)
	_move(g, 1)
	check(g.players[3].finished and g.players[3].place == 3, "lapped cars race each other")
	_roll(g, 5)
	_move(g, 5)
	check(g.finishers == [0, 3, 2, 4], "in the order they cross the line after the finishing round")
	g.players[1].fuel = 0
	g.players[1].progress = 27
	_roll(g, 3)
	events = _move(g, 3)
	check(events.back()["results"] == [0, 1, 3, 2, 4] and g.players[4].place == 5, "a car not lapped goes ahead of them all")
	# A car off track with a card in its held move, right before the line where it now finishes.
	var held := _finish_game([29, 19], 3)
	held.players[1].off_track = true
	held.players[1].held = {"dice": 6, "power": 0, "card": 8}
	_roll(held, 1)
	_move(held, 1)
	check(held.current == 1 and held.roll == 6 and held.legal_steps().size() == 6, "it still moves its dice")
	# Out of petrol is last, behind the lapped cars, whose places move up.
	var dry := _finish_game([29, 25, 19], 3, "YYYYYYRYYY")
	dry.players[1].fuel = 0
	dry.order.assign([0, 2, 1])
	_roll(dry, 1)
	_move(dry, 1)
	_roll(dry, 1)
	events = _move(dry, 1)
	check(events.back()["results"] == [0, 2, 1] and dry.players[2].place == 2, "retired cars are last")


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
	# Results: finishers in order, then those out of petrol, the last to retire first.
	var r := _game(_small_track(1), 10, 3)
	r.players[1].fuel = 0
	r.players[2].fuel = 0
	_roll(r, 1)
	events = _move(r, 1)
	check(r.retirees == [1, 2] and r.current == 0, "two players retire in turn order")
	_roll(r, 3)
	events = _move(r, 3)
	check(events.back() == {"type": "race_over", "winner": 0, "results": [0, 2, 1]},
		"the finisher, then the last to retire, then the first")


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
	# 0 Y, 1 R, 2 Y, 3 B: the dice's R, Y cost 1 + 1, the card's B, Y their own 2 + 0.
	check(g.move_cost(0, 4) == 4, "the dice squares carry the maximum, the card's pay their own colour")
	check(g.move_cost(0, 2) == 2, "a move within the dice pays the usual rule")
	check(g.apply_action({"type": "select_card", "player": 0, "card": 0}).is_empty(), "no marking after the roll")
	events = _move(g, 4)
	check(g.players[0].fuel == 6 and events[0]["costs"] == [1, 1, 2, 0], "the move is charged that way")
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
	check(g.players[1].progress == -1, "not back past the starting grid")
	g.players[1].progress = 0
	g.apply_cheat({"type": "set_fuel", "player": 0, "fuel": 3})
	g.apply_cheat({"type": "set_counter", "player": 0, "counter": "sixes", "value": 2})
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
	check(g.winner == 0 and g.players[0].finished and g.current == 1, "moving past the line finishes")
	g.apply_cheat({"type": "shift_car", "player": 1, "squares": 4})
	check(g.phase == GameState.Phase.OVER, "and when everyone has, the race is over")
	check(g.apply_cheat({"type": "set_fuel", "player": 0, "fuel": 9}).is_empty(), "no cheats after the race")


## A 10-square loop of the given colours and lanes, `laps` laps.
func _ring(colors: String, lanes: String, laps := 3) -> Track:
	var track := Track.ring(colors, lanes)
	track.laps = laps
	return track


## Rolls `value` and moves `steps` (all of the roll by default) for whoever's turn it is.
func _play(g: GameState, value: int, steps := -1) -> Array[Dictionary]:
	var events := _roll(g, value)
	if g.phase == GameState.Phase.MOVE:
		events.append_array(_move(g, value if steps < 0 else steps))
	return events


func _test_turn_order() -> void:
	var g := _game(_ring("YYYYYYYYYY", "3333333333"), 100, 3)
	check(g.order == [0, 1, 2] and g.current == 0, "level on the grid: seat order")
	_play(g, 1)
	_play(g, 3)
	_play(g, 2)
	check(g.order == [1, 2, 0] and g.current == 1, "the next round starts with the leader")
	var powered := GameState.new()
	powered.setup(_ring("YYYYYYYYYY", "3333333333"), [{"name": "A", "color": Color.WHITE, "power": 2},
		{"name": "B", "color": Color.WHITE, "power": 5}], 100)
	powered.start()
	check(powered.players[1].progress == -1 and powered.players[0].progress == -1, "cars start behind the line")
	check(powered.current == 1, "level on the grid, the most power goes first")


func _test_starting_grid() -> void:
	var roster := []
	for i in 5:
		roster.append({"name": "P%d" % i, "color": Color.WHITE, "power": 20 + i})
	var g := GameState.new()
	g.setup(_ring("YYYYYYYYYY", "3333333322"), roster, 100)
	var events := g.start()
	check(events[0]["type"] == "grid_formed", "the grid is announced")
	check(g.players.map(func(p: PlayerState) -> int: return p.progress) == [-3, -2, -2, -1, -1],
		"two cars a square behind the line, most power in front")
	check(g.order == [4, 3, 2, 1, 0], "the front of the grid goes first")
	check(g.is_full(-1) and g.lap_of(0) == 1 and g.grid_back() == -3, "cars on the grid take up room, on lap 1")
	check(not g.power_ready(), "no power on the first turn")
	# Crossing the start line is not a new lap: no power until lap 2.
	_play(g, 3)
	check(g.players[4].progress == 2 and g.lap_of(4) == 1, "over the line, still lap 1")
	g.players[4].progress = 9
	_give_turn(g, 4)
	g.turn_lap = g.lap_of(4)
	check(not g.power_ready(), "nor at the end of lap 1")
	# Spins stop at the back of the grid.
	var s := _game(_ring("YYYYYYYYYY", "3333333333"), 100, 1)
	s.players[0].progress = -1
	s.players[0].ones = 2
	s.spin_pile.assign([3])
	events = _play(s, 1)
	check(_of_type(events, "spun")[0]["to"] == -1, "a spin goes back over the line, but not past the grid")


func _test_roll_off() -> void:
	# 0 and 1 end level on square 4, and 2 behind: then each driver rolls, 0 (there first) first.
	var level := func(count: int) -> GameState:
		var g := _game(_ring("YYYYYYYYYY", "3333333333"), 100, count)
		_play(g, 4)
		_play(g, 4)
		return g
	var g: GameState = level.call(3)
	check(g.phase == GameState.Phase.ROLL, "catching a car up does not roll off yet")
	var events := _play(g, 1)
	check(_of_type(events, "roll_off_started") == [{"type": "roll_off_started", "players": [0, 1]}]
		and events.back() == {"type": "roll_off_turn", "player": 0, "again": false}, "it waits for the first driver to roll")
	check(g.phase == GameState.Phase.ROLL_OFF and g.current == 0 and g.is_rolling(), "in a phase of its own")
	check(_move(g, 1).is_empty() and g.apply_action({"type": "roll", "player": 1, "value": 3}).is_empty(), "nobody else rolls")
	events = _roll(g, 2)
	check(events == [{"type": "roll_off_rolled", "player": 0, "value": 2}, {"type": "roll_off_turn", "player": 1, "again": false}],
		"then the other driver rolls")
	var copy := GameState.from_dict(g.track, JSON.parse_string(JSON.stringify(g.to_dict())))
	check(copy.to_dict() == g.to_dict() and copy.phase == GameState.Phase.ROLL_OFF and copy.players[0].off_rolls == [2],
		"a roll-off is saved half-way")
	events = _roll(g, 5)
	check(_of_type(events, "rolled_off") == [{"type": "rolled_off", "player": 1,
		"rolls": [{"player": 1, "values": [5]}, {"player": 0, "values": [2]}]}], "the highest wins")
	check(g.current == 1 and g.phase == GameState.Phase.ROLL and g.order == [1, 0, 2], "and goes first")
	check(not g.can_choose(), "with nothing left to choose")
	events = _roll(g, 3)
	check(events[0] == {"type": "dice_rolled", "player": 1, "value": 5, "rolled_off": true} and g.dice == 5,
		"it moves the roll it made, not another")
	_move(g, 5)
	check(g.current == 0 and g.phase == GameState.Phase.ROLL, "then the other car, with no new roll-off")
	_roll(g, 6)
	check(g.dice == 2 and g.players[0].sixes == 0, "with its own roll")
	_move(g, 2)
	check(not _roll(g, 3)[0].has("rolled_off") and g.dice == 3, "the others roll as usual")
	# Ties roll again, and the last roll is the one moved. Only that one counts as a six or a one.
	var tie: GameState = level.call(2)
	_roll(tie, 6)
	events = _roll(tie, 6)
	check(events.back() == {"type": "roll_off_turn", "player": 0, "again": true}, "a tie rolls again")
	_roll(tie, 1)
	events = _roll(tie, 6)
	check(_of_type(events, "rolled_off")[0]["rolls"] == [{"player": 1, "values": [6, 6]}, {"player": 0, "values": [6, 1]}],
		"until one is higher")
	check(tie.players[1].sixes == 0 and _roll(tie, 6, 0).is_empty(), "a six counts when moved, and needs its check then")
	_roll(tie, 6)
	check(tie.players[1].sixes == 1 and tie.dice == 6, "and counts once")
	_move(tie, 6)
	_roll(tie, 2)
	check(tie.players[0].ones == 1 and tie.players[0].sixes == 0, "the tied six does not count")
	# Three, two of which tie: only those roll again, for the places they tied for.
	var three := _game(_ring("YYYYYYYYYY", "3333333333"), 100, 3)
	for i in 3:
		_play(three, 4)
	_roll(three, 3)
	_roll(three, 5)
	events = _roll(three, 3)
	check(three.current == 0 and three.roll_off_waiting == [0, 2], "only those who tied roll again")
	_roll(three, 1)
	_roll(three, 6)
	check(three.order == [1, 2, 0] and three.players[1].next_roll == 5, "behind the one who beat both")
	# A card is marked before that driver's roll, and played with it when they move.
	var cards: GameState = level.call(2)
	cards.players[0].cards.assign([7])
	cards.apply_action({"type": "select_card", "player": 0, "card": 0})
	_roll(cards, 4)
	check(cards.selected_card == -1, "the other driver's hand is untouched")
	_roll(cards, 1)
	check(cards.current == 0 and cards.selected_card == 0, "the card is still marked when the turn comes")
	check(cards.apply_action({"type": "select_card", "player": 0, "card": -1}).is_empty(), "and cannot be changed knowing the roll")
	_roll(cards, 1)
	check(cards.roll == 11 and cards.players[0].cards.is_empty(), "it is played with that roll")
	# The console's skip in a roll-off ends that driver's turn, and calls the roll-off off.
	var skip: GameState = level.call(3)
	_play(skip, 1)
	_roll(skip, 2)
	skip.apply_cheat({"type": "skip_turn"})
	check(skip.phase == GameState.Phase.ROLL and skip.current == 0 and skip.can_choose(), "a skip gives the turn to the other car")
	_play(skip, 3)
	check(skip.current == 2, "and the round goes on")
	# No roll-off against a car a lap ahead, or off track, or when the car spins back.
	var lapped := _game(_ring("YYYYYYYYYY", "3333333333"), 100, 2)
	lapped.players[1].progress = 14
	_play(lapped, 4)
	check(not lapped.players[0].caught_up, "not with a car on another lap")
	var off_track := _game(_ring("YYYYYYYYYY", "3333333333"), 100, 2)
	off_track.players[1].progress = 4
	off_track.players[1].off_track = true
	_play(off_track, 4)
	check(not off_track.players[0].caught_up, "not with a car off track")
	var spun := _game(_ring("YYYYYYYYYY", "3333333333"), 100, 2)
	spun.players[0].ones = 2
	spun.players[1].progress = 1
	spun.spin_pile.assign([1])
	_play(spun, 1)
	check(not spun.players[0].caught_up, "not when the car spins off that square")


func _test_cards_and_the_finish() -> void:
	# One lap of 10 squares, from square 5: 5 to go.
	var g := _game(_ring("YYYYYYYYYY", "3333333333", 1), 100, 1)
	var p := g.players[0]
	p.progress = 5
	p.cards.assign([7])
	g.apply_action({"type": "select_card", "player": 0, "card": 0})
	_roll(g, 5)
	check(g.legal_steps() == [1, 2, 3, 4] and g.card_stops_at_line(), "a move with a card stops before the finish line")
	check(_move(g, 5).is_empty(), "and cannot cross it, even with the dice's squares")
	_move(g, 4)
	check(not p.finished and p.progress == 9, "it waits before the line")
	p.cards.assign([8])
	check(not g.can_play_card() and g.apply_action({"type": "select_card", "player": 0, "card": 0}).is_empty(),
		"no card can be played right before the line")
	check(BotController.choose_card(g) == -1, "nor does a bot try")
	_play(g, 1)
	check(p.finished, "a plain roll finishes")
	var bot := _game(_ring("YYYYYYYYYYYYYYYYYYYY", "33333333333333333333", 1), 100, 1)
	bot.players[0].cards.assign([7])
	bot.players[0].progress = 13
	check(BotController.choose_card(bot) == 0, "a bot plays its card when the dice cannot finish")
	bot.players[0].progress = 14
	check(BotController.choose_card(bot) == -1, "and keeps it when they can")


func _test_power() -> void:
	var track := _ring("YYYYYYYYYY", "3333333333")
	var g := GameState.new()
	g.setup(track, [{"name": "A", "color": Color.WHITE, "power": 4}], 100)
	_put_all(g, 4)
	g.start()
	check(not g.power_ready(), "no power on lap 1")
	check(g.apply_action({"type": "select_power", "player": 0, "on": true}).is_empty(), "and there is no action to choose it")
	_play(g, 5)  # 4 to 9
	_play(g, 3)  # 9 to 12: crosses into lap 2 on this turn
	check(g.lap_of(0) == 2 and g.power_ready(), "the first turn that starts in lap 2 has the power ready")
	var events := _roll(g, 2)
	check(events.has({"type": "power_used", "player": 0, "value": 4}) and g.roll == 6, "it adds to the dice by itself")
	_move(g, 6)
	check(g.players[0].progress == 18 and not g.power_ready(), "used once, not again this lap")
	_play(g, 1)
	check(not g.power_ready(), "nor later in the lap")
	_play(g, 1)  # 19 to 20: lap 3 starts on the next turn
	check(g.power_ready(), "ready again on the next lap")
	events = _play(g, 1, 5)
	check(events.has({"type": "power_used", "player": 0, "value": 4}) and not g.power_ready(), "used again, then gone for that lap")
	# Power pays the running maximum, a card only its own colour.
	var c := GameState.new()
	c.setup(_ring("YRYYYYYYBY", "3333333333", 9), [{"name": "A", "color": Color.WHITE, "power": 3}], 100)
	c.players[0].progress = 10
	c.start()
	c.players[0].cards.assign([7])
	c.apply_action({"type": "select_card", "player": 0, "card": 0})
	_roll(c, 1)
	# From 10: squares 11 R, 12..14 Y (dice + power: 1 1 1 1), 15..21: Y Y Y B Y Y R (card: own colour).
	check(c.roll == 11 and c.step_costs(0, 11) == [1, 1, 1, 1, 0, 0, 0, 2, 0, 0, 1], "dice and power carry, the card does not")


func _test_overtaking_cost() -> void:
	# 0 Y, 1 R (two lanes), 2 Y, 3 B (two lanes), 4..9 Y.
	var g := _game(_ring("YRYBYYYYYY", "1213111111"), 100, 2)
	g.players[1].progress = 1
	_roll(g, 3)
	check(g.overtakes_on_colour(0, 3) and g.step_costs(0, 3) == [2, 2, 4], "passing a car on red doubles the move")
	check(g.step_costs(0, 1) == [1], "drawing level is not passing")
	var events := _move(g, 3)
	check(events[0]["overtook"] and g.players[0].fuel == 92, "the doubled cost is charged")
	var y := _game(_ring("YYYBYYYYYY", "1313111111"), 100, 2)
	y.players[1].progress = 1
	_roll(y, 3)
	check(not y.overtakes_on_colour(0, 3) and y.move_cost(0, 3) == 2, "passing on yellow costs the usual")
	var one := _game(_ring("YRYBYYYYYY", "1113111111"), 100, 2)
	one.players[1].progress = 1
	_roll(one, 3)
	check(one.legal_steps().is_empty(), "a one-lane square cannot be passed")
	var off := _game(_ring("YRYBYYYYYY", "1113111111"), 100, 2)
	off.players[1].progress = 1
	off.players[1].off_track = true
	_roll(off, 3)
	check(off.legal_steps() == [1, 2, 3] and off.move_cost(0, 3) == 4, "a car off track is passed anywhere, at no extra cost")


func _test_skids() -> void:
	var g := _game(_ring("YBBBBBYYYY", "3333333333"), 100, 1)
	var events := _play(g, 3)  # B B B: 2 + 2 + 2
	check(events.has({"type": "skid", "player": 0, "count": 1}), "a move of 6 cl is a skid")
	events = _play(g, 2)
	check(g.players[0].skids == 1 and not events.any(func(e: Dictionary) -> bool: return e["type"] == "skid"),
		"4 cl is not")


func _test_spins() -> void:
	var g := _game(_ring("YYYYYYYYYY", "3333333333", 9), 100, 1)
	check(g.spin_pile.size() == 25 and GameState.spin_deck_size() == 25, "the spin deck has 25 cards")
	for value in GameState.SPIN_DECK:
		check(g.spin_pile.count(value) == GameState.SPIN_DECK[value], "%d spin cards of %d" % [GameState.SPIN_DECK[value], value])
	_play(g, 5)
	_play(g, 1)
	var events := _play(g, 1)
	check(g.players[0].ones == 2 and not events.any(func(e: Dictionary) -> bool: return e["type"] == "spun"), "two ones: no spin")
	g.spin_pile.assign([3])
	events = _play(g, 1)
	check(events.has({"type": "one_rolled", "player": 0, "count": 3}), "ones are counted")
	check(events.has({"type": "spun", "player": 0, "card": 3, "from": 8, "to": 5}), "the third 1 moves, then spins back")
	check(g.players[0].fuel == 100 and g.spin_discard == [3], "a spin costs no petrol; the card is discarded")
	g.spin_pile.assign([3])
	g.players[0].ones = 5
	var b := _game(_ring("YYYYYYYYYY", "3313333333", 9), 100, 2)
	b.players[1].progress = 2
	b.players[0].progress = 3
	b.players[0].ones = 2
	b.order = [0, 1]
	b.turn_index = 0
	b.current = 0
	b.spin_pile.assign([3])
	events = _play(b, 1)
	check(events.has({"type": "spun", "player": 0, "card": 3, "from": 4, "to": 3}), "a spin stops before a full one-lane square")
	check(events.has({"type": "spin_reshuffled", "count": 0}) == false, "no reshuffle while cards are left")
	var r := _game(_ring("YYYYYYYYYY", "3333333333", 9), 100, 1)
	r.spin_discard.assign(r.spin_pile)
	r.spin_pile.clear()
	r.players[0].ones = 2
	events = _play(r, 1)
	check(events.has({"type": "spin_reshuffled", "count": 25}) and r.spin_pile.size() == 24, "an empty spin deck is reshuffled")


func _test_off_track() -> void:
	var g := _game(_ring("YYYYYYYYYY", "1111111111"), 100, 2)
	check(_roll(g, 6, 0).is_empty(), "a six needs its check roll")
	var events := _roll(g, 6, 1)
	check(events.has({"type": "check_rolled", "player": 0, "value": 1, "off_track": true})
		and events.has({"type": "went_off_track", "player": 0, "check": 1}), "a check of 1 sends the car off track")
	check(g.players[0].off_track and g.players[0].progress == 0 and g.current == 1, "it does not move; the turn passes")
	check(g.players[0].sixes == 1, "the six still counts")
	_play(g, 3)
	check(g.order == [1, 0], "next round, the car off track goes after the one that passed")
	events = _play(g, 2)
	check(g.current == 0 and g.phase == GameState.Phase.MOVE and g.roll == 6, "then it moves the held six without rolling")
	check(events.has({"type": "back_on_track", "player": 0, "value": 6, "dice": 6}), "the held roll is announced")
	check(_roll(g, 4).is_empty(), "no roll on that turn")
	_move(g, 4)
	check(g.players[0].progress == 4 and not g.players[0].off_track, "back on track")
	# The car that catches up with one off track goes first.
	var c := _game(_ring("YYYYYYYYYY", "3333333333"), 100, 2)
	_play(c, 2)
	_play(c, 1)
	check(c.order == [0, 1], "the leader goes first")
	_roll(c, 6, 1)
	_play(c, 1)
	check(c.players[1].progress == 2 and c.order == [1, 0] and c.current == 1,
		"level with the car off track: the one that caught up goes first")
	_play(c, 1)
	_move(c, 6)
	check(c.players[0].progress == 8, "the held move is the six")
	var held := _game(_ring("YYYYYYYYYY", "3333333333", 9), 100, 1)
	held.players[0].cards.assign([7])
	held.apply_action({"type": "select_card", "player": 0, "card": 0})
	_roll(held, 6, 1)
	check(held.phase == GameState.Phase.MOVE and held.roll == 13, "a card played with the six is held too")


## A ring of `colors` (3 lanes) with a pit lane `codes` beside spaces `from`...
func _pit_ring(colors: String, from: int, codes: String, laps := 3) -> Track:
	var pieces := []
	for i in colors.length():
		pieces.append({"curve": 360.0 / colors.length(), "radius": 4.0, "spaces": colors[i], "lanes": "3"})
	var track := Track.from_dict({"pieces": pieces, "laps": laps, "pit": {"from": from, "spaces": codes, "side": "left"}})
	return track


## Puts `player` first in this round, in the roll phase.
func _give_turn(g: GameState, player: int) -> void:
	g.order = [player]
	g.turn_index = 0
	g.current = player
	g.phase = GameState.Phase.ROLL


func _test_pit_lane() -> void:
	# 20 squares; the pit lane is beside squares 5..10: E at 5, boxes at 6..9, X at 10.
	var track := _pit_ring("YYYYYRRRRRBRYYYYYYYY", 5, "EPPPPX")
	check(track.validate() == "" and track.has_pit() and track.pit_length() == 6, "a circuit with a pit lane")
	check(track.pit["side"] == -1 and track.pit_box_space(0) == 1 and track.pit_box_space(3) == 4, "pit boxes along the lane")
	var bad := Track.from_dict({"pieces": track.pieces.map(func(_p: Dictionary) -> Dictionary: return {}),
		"pit": {"from": 5, "spaces": "EPPX"}})
	check(bad.validate() != "", "a pit lane needs four boxes")
	var odd := _pit_ring("YYYYYRRRRRBYYYYYYYYY", 5, "EPXPPP")
	check(odd.validate().contains("pit lane"), "entry, boxes, then exit")
	check(track.distance_to_road(track.space_point(7, 0.5, -Track.PIT_OFFSET)) < 0.2, "the pit lane counts as road for props")
	var g := _game(track, 100, 4)
	var boxes := g.players.map(func(p: PlayerState) -> int: return p.pit_box)
	boxes.sort()
	check(boxes == [0, 1, 2, 3], "each driver gets a pit box, spread evenly")
	var eight := _game(track, 100, 8)
	for box in Track.PIT_BOXES:
		check(eight.players.filter(func(p: PlayerState) -> bool: return p.pit_box == box).size() == 2,
			"with eight drivers two share each box")
	# Choosing to stop.
	var p := g.players[0]
	p.pit_box = 2  # box at lane space 3: square 8
	p.progress = 3
	_give_turn(g, 0)
	check(not g.pit_bound(0), "nobody pits unless they must or choose to")
	var events := g.apply_action({"type": "select_pit", "player": 0, "on": true})
	check(events == [{"type": "pit_selected", "player": 0, "on": true}] and g.pit_bound(0), "a driver can choose to pit")
	_roll(g, 6)
	# From 3: square 4 on the road, then 5 (E), 6, 7 in the pit lane; box at 8, so no further than 8.
	check(g.legal_steps() == [1, 2, 3, 4, 5], "a car cannot drive past its pit box")
	check(g.step_costs(0, 5) == [0, 0, 0, 0, 0], "pit lane squares cost nothing")
	g.players[1].progress = 6
	check(g.legal_steps().has(5), "and nobody blocks in the pit lane")
	events = _move(g, 5)
	check(p.in_pit and p.progress == 8 and events[0]["pit"] == [false, true, true, true, true], "the car is in its pit box")
	check(g.cars_on(8) == 0, "a car in the pit lane takes no room on the road")
	# Its next turn is the stop.
	p.skids = 3
	_give_turn(g, 1)
	g.order = [1, 0]
	_play(g, 1)
	check(p.pit_served and p.skids == 0 and g.current != 0, "one turn waiting in the box: new tyres")
	_give_turn(g, 0)
	_roll(g, 5)
	check(g.step_costs(0, 5) == [0, 0, 1, 1, 1], "out of the pit lane the road costs again")
	events = _move(g, 5)
	check(not p.in_pit and p.progress == 13 and not p.pit_wanted and not p.pit_served, "back on the road")
	# Worn tyres: forced to pit at the next entry.
	var w := _game(track, 100, 1)
	var q := w.players[0]
	q.skids = 4
	q.progress = 8
	_give_turn(w, 0)
	_roll(w, 4)  # R B R Y: 1 + 2 + 2 + 2 = 7 cl, the fifth skid
	events = _move(w, 4)
	check(events.has({"type": "tyres_worn", "player": 0}) and w.pit_owed(0) and w.pit_bound(0), "the fifth skid owes a stop")
	check(w.apply_action({"type": "select_pit", "player": 0, "on": false}).is_empty(), "which cannot be refused")
	check(w.pit_start_of(0) == 25, "at the next pit entry, a lap on")
	# The pit lane across the finish line: the lap counts once the car is out.
	var f := _game(_pit_ring("YYYYYYYYYYYYYYYYYYYY", 17, "EPPPPX", 1), 100, 1)
	var r := f.players[0]
	r.pit_wanted = true
	r.progress = 16
	r.pit_box = 0
	_give_turn(f, 0)
	_roll(f, 5)
	check(f.legal_steps() == [1, 2], "the box limits the move")
	_move(f, 2)
	check(r.in_pit and not r.finished, "in the pit lane: not finished yet")
	_give_turn(f, 0)
	f.order = [0]
	f.turn_index = 0
	f._advance_to_next_player([])
	_give_turn(f, 0)
	_roll(f, 5)
	events = _move(f, 5)
	check(r.finished and events.has({"type": "player_finished", "player": 0, "place": 1}), "out of the pit lane, past the line: finished")
	# A pit lane with more squares than the road beside it: 7 of them, back on the road at square 10.
	var long := Track.from_dict({"pieces": track.pieces.map(func(_p: Dictionary) -> Dictionary:
			return {"curve": 18.0, "radius": 4.0, "spaces": "Y", "lanes": "3"}), "laps": 3,
		"pit": {"from": 5, "spaces": "EPPPPXX", "to": 10, "cuts": [6, 6.7, 7.4, 8.1, 8.8, 9.5]}})
	check(long.validate() == "" and long.pit_extra() == 2, "a pit lane may have more squares than the road: %s" % long.validate())
	check(is_equal_approx(long.pit_place(1), 6.35) and is_equal_approx(long.pit_place(6, 1.0), 10.0), "its squares share the road beside them")
	var l := _game(long, 100, 2)
	var out := l.players[0]
	l.players[1].progress = 1
	out.progress = 9  # box 4, served
	out.in_pit = true
	out.pit_start = 5
	out.pit_box = 3
	out.pit_served = true
	_give_turn(l, 0)
	_roll(l, 4)
	check(range(1, 5).map(func(n: int) -> int: return l.progress_after(0, n)) == [10, 11, 10, 11],
		"two exit squares, then the road from where the lane leads back")
	check(l.move_options().map(func(o: Dictionary) -> bool: return o["pit"].back()) == [true, true, false, false],
		"the first two are in the pit lane")
	events = _move(l, 3)
	check(not out.in_pit and out.progress == 10 and events[0]["to"] == 10, "the third is the road square there")
	check(l.pit_start_of(0) == 25, "and the next pit entry is a lap on")
	# Ranking: a car in the pit lane goes behind a car on the space before the entry.
	var k := _game(track, 100, 2)
	k.players[0].in_pit = true
	k.players[0].pit_start = 5
	k.players[0].progress = 7
	k.players[1].progress = 4
	check(k.ranking() == [1, 0], "the car that reached the pit entry goes first")
	k.players[1].progress = 3
	check(k.ranking() == [0, 1], "a car further back does not")
	var saved := GameState.from_dict(track, JSON.parse_string(JSON.stringify(k.to_dict())))
	check(saved.to_dict() == k.to_dict(), "pit state is saved")
	# Whole races of bot moves with worn tyres: they stop in the pits and the race still ends.
	var stops := 0
	var finished := 0
	for race_seed in 6:
		var rng := RandomNumberGenerator.new()
		rng.seed = race_seed
		var race := _game(_pit_ring("YYRRBBYYRRBBYRBRYYBB", 5, "EPPPPXX", 4), 230, 3)
		for driver in race.players:
			driver.skids = 4  # worn already
		var actions := 0
		while race.phase != GameState.Phase.OVER and actions < 4000:
			actions += 1
			var happened: Array[Dictionary] = []
			if race.is_rolling():
				happened = _roll(race, rng.randi_range(1, 6), rng.randi_range(1, 6))
			else:
				happened = _move(race, BotController.choose_steps(race))
			stops += happened.filter(func(e: Dictionary) -> bool: return e["type"] == "pit_stop").size()
		if race.phase == GameState.Phase.OVER:
			finished += 1
	check(finished == 6, "every race with pit stops reaches the end")
	check(stops > 0, "worn tyres send cars into the pits")


func _test_ruleset_defaults() -> void:
	check(Track.ruleset_laps(64) == 4 and Track.ruleset_laps(79) == 3 and Track.ruleset_laps(50) == 5,
		"laps closest to 250 squares")
	check(Track.from_dict({"pieces": []}).laps >= 1, "a map without laps gets the ruleset's")
	check(RaceConfig.MAX_SEATS == 8 and RaceConfig.DEFAULT_NAMES.size() == 8, "up to eight drivers")
	# A short circuit scales the race down: less petrol, less power, fewer skids per pit stop.
	var long_track := Track.from_dict({"pieces": []})
	var short_track := Track.from_dict({"pieces": [], "short": true})
	check(not long_track.short and short_track.short, "\"short\" in a map marks a short circuit")
	check(RaceConfig.new().start_fuel(long_track) == 230 and long_track.fuel_options() == [260, 230, 200],
		"a full-length circuit offers the ruleset's petrol, 230 cl by default")
	var short_fuel := short_track.fuel_options()
	check(short_fuel[0] > short_fuel[1] and short_fuel[1] > short_fuel[2] and short_fuel[0] < 230
		and RaceConfig.new().start_fuel(short_track) == short_fuel[1], "a short circuit offers less petrol, easy to hard")
	check(long_track.top_power() == 25 and short_track.top_power() < 25, "less power on a short circuit")
	var short_game := _game(Track.load_json("res://maps/cliffside.json"))
	var long_game := _game(Track.load_json("res://maps/volcano_bay.json"))
	check(long_game.track.skids_per_pit() == 5 and short_game.track.skids_per_pit() < 5,
		"the tyres wear out sooner on a short circuit")
	short_game.players[0].skids = short_game.track.skids_per_pit()
	check(short_game.pit_owed(0), "worn out after the short circuit's skids")
	check(RaceConfig.local_hot_seat(8).seats.size() == 8, "eight seats with default names")


## A 50-square loop (one blue square).
func _session_track() -> Track:
	var track := Track.ring("YYYYYYYYYYYYYYYYYYYYYYYYYYYYYBYYYYYYYYYYYYYYYYYYYY", "", 12.0)
	track.laps = 3
	return track


func _test_console_commands() -> void:
	var session := RaceSession.new(RaceConfig.local_hot_seat(2), _session_track())
	session.start()
	var me := session.state.current
	var other := 1 - me
	var console := ConsoleCommands.new()
	check(console.run("help", session).contains("card"), "help lists the commands")
	check(console.run("fly", session).begins_with("!"), "unknown commands are errors")
	check(console.run("players", null).begins_with("!"), "no race, no cheats")
	check(ConsoleCommands.find_player("p2", session) == 1 and ConsoleCommands.find_player("me", session) == me,
		"players by seat or me")
	var second := session.driver_name(1)
	check(ConsoleCommands.find_player(second.split(" ")[-1].to_lower(), session) == 1, "players by name")
	check(ConsoleCommands.find_player("p9", session) == -1, "no seat 9")
	console.run("card 9", session)
	check(session.state.players[me].cards == [9], "card 9 gives me a 9")
	console.run("card p%d" % (other + 1), session)
	check(session.state.players[other].cards.size() == 1, "card pN gives another driver a card")
	check(console.run("card 4", session).begins_with("!"), "card values are checked")
	var start_me := session.state.players[me].progress
	var start_other := session.state.players[other].progress
	console.run("move 3", session)
	console.run("move 2 p%d" % (other + 1), session)
	console.run("move -1 p%d" % (other + 1), session)
	check(session.state.players[me].progress == start_me + 3 and session.state.players[other].progress == start_other + 1,
		"move me and others")
	console.run("fuel 50", session)
	console.run("fuel -8", session)
	console.run("fuel +3 p%d" % (other + 1), session)
	check(session.state.players[me].fuel == 42 and session.state.players[other].fuel == session.config.start_fuel(session.track) + 3,
		"set, take and add petrol")
	check(console.run("move", session).begins_with("!"), "move needs a number")
	console.run("ones 2", session)
	console.run("skids 3 p%d" % (other + 1), session)
	console.run("power 7", session)
	check(session.state.players[me].ones == 2 and session.state.players[other].skids == 3
		and session.state.players[me].power == 7, "set ones, skids and power")
	check(console.run("pit", session).begins_with("!"), "no pit lane, no pit stop")
	var pit_session := RaceSession.new(RaceConfig.local_hot_seat(2), _pit_ring("YYRRBBYYRRBBYRBRYYBBYYYYYYYYYYYYYYYYYY", 30, "EPPPPXX", 2))
	pit_session.start()
	console.run("pit p1", pit_session)
	check(pit_session.state.players[0].skids == pit_session.state.track.skids_per_pit() and pit_session.state.pit_owed(0),
		"pit sends a driver to the pits")
	console.run("dice 5 2", session)
	session.submit({"type": "roll", "player": me})
	check(session.state.dice == 5 and session.forced_dice == [2], "dice forces the next rolls")
	console.run("skip", session)
	check(session.state.current == other, "skip ends the turn")
	session.submit({"type": "roll", "player": other})
	check(session.state.dice == 2, "the second forced roll")
	check(session.action_log.any(func(a: Dictionary) -> bool: return a["type"] == "cheat"), "cheats are logged")


func _test_session_rolls_the_dice() -> void:
	var config := RaceConfig.local_hot_seat(2)
	var session := RaceSession.new(config, _session_track())
	var heard: Array[Dictionary] = []
	session.events_applied.connect(func(events: Array[Dictionary]) -> void: heard.append_array(events))
	session.roll_dice = func() -> int: return 4
	session.start()
	var first := session.state.current
	check(session.submit({"type": "roll", "player": first, "value": 6}), "session accepts a roll request")
	check(session.state.roll == 4, "the session decides the dice, not the request")
	check(not session.submit({"type": "move", "player": 1 - first, "steps": 1}), "session refuses the wrong player")
	check(session.submit({"type": "move", "player": first, "steps": 2}), "session applies a move")
	check(session.action_log.size() == 2 and session.action_log[0]["value"] == 4, "accepted actions are logged")
	check(heard.size() == 5 and heard[0]["type"] == "grid_formed", "every event is broadcast, the grid first")
	# A six comes with its off-track check roll.
	var dice := [6, 1]
	session.roll_dice = func() -> int: return dice.pop_front()
	session.submit({"type": "roll", "player": session.state.current})
	check(session.action_log.back()["check"] == 1 and session.state.players[1 - first].off_track,
		"after a six the session rolls the check too")


func _test_grid_draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var grid := RaceSession.draw_grid(8, 64, rng, 25)
	var powers := grid.map(func(row: Dictionary) -> int: return row["power"])
	powers.sort()
	check(powers == [18, 19, 20, 21, 22, 23, 24, 25], "powers 25 down, one per driver")
	var fastest: Dictionary = grid[0]
	for row in grid:
		check(absi(row["time"] - 64000) <= RaceSession.QUALIFYING_SPREAD_MS, "times are near the 1:04.000 benchmark")
		if row["time"] < fastest["time"]:
			fastest = row
	check(fastest["power"] == 25, "the fastest time gets power 25")
	var short_powers := RaceSession.draw_grid(3, 41, rng, Track.SHORT_RULES["top_power"]).map(
		func(row: Dictionary) -> int: return row["power"])
	short_powers.sort()
	check(short_powers == [13, 14, 15], "a short circuit's grid starts from its top power")
	var session := RaceSession.new(RaceConfig.local_hot_seat(3), _session_track())
	var state := session.state
	for p in state.players:
		check(p.progress == (-1 if p.power >= 24 else -2) and p.power >= 23 and p.qualifying_ms > 0,
			"the cars line up behind the line, two a square")
	var events := state.start()
	check(events[0]["type"] == "grid_formed" and events[0]["grid"][0]["power"] == 25, "the grid is announced, pole first")
	check(state.current == events[0]["grid"][0]["player"], "pole position rolls first")
	check(Hud.format_time(64250) == "1:04.250" and Hud.format_time(59005) == "0:59.005", "lap times read m:ss.mmm")
	var copy := GameState.from_dict(state.track, JSON.parse_string(JSON.stringify(state.to_dict())))
	check(copy.starting_grid() == state.starting_grid(), "the grid is saved with the state")


## The session uses a roll-off's roll by itself, without spending another die on it.
func _test_session_uses_the_roll_off() -> void:
	var session := RaceSession.new(RaceConfig.local_hot_seat(2), _session_track())
	session.start()
	session.forced_dice = [4, 4, 2, 5, 3]
	for i in 2:
		session.submit({"type": "roll", "player": session.state.current})
		session.submit({"type": "move", "player": session.state.current, "steps": 4})
	check(session.state.phase == GameState.Phase.ROLL_OFF, "level cars roll off")
	var second := session.state.roll_off[1]
	await process_frame
	check(session.state.phase == GameState.Phase.ROLL_OFF and session.forced_dice == [2, 5, 3], "waiting for each driver")
	session.submit({"type": "roll", "player": session.state.current})
	session.submit({"type": "roll", "player": session.state.current})
	await process_frame
	check(session.state.current == second and session.state.phase == GameState.Phase.MOVE and session.state.dice == 5
		and session.forced_dice == [3], "then the winner is straight on to moving that roll")


## Records what a controller is told.
class SpyController extends PlayerController:
	var heard: Array[String] = []

	func on_turn_started(_state: GameState, player: int) -> void:
		heard.append("turn %d" % player)


func _test_session_notifies_controllers() -> void:
	var config := RaceConfig.local_hot_seat(2)
	var session := RaceSession.new(config, _session_track())
	var first := session.state.ranking()[0]
	var spy := SpyController.new()
	session.controllers[first] = spy
	session.start()
	check(spy.heard.is_empty(), "controllers hear about events after the broadcast, not inside it")
	await process_frame
	check(spy.heard == ["turn %d" % first], "the current player's controller is told its turn started")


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
	check(BotController.choose_steps(_bot_game(100, 6, 2, 1)) == 6, "it finishes the race as far on as it can")
	# 2 cl left, roll 2 from square 3: Y costs 0, then R costs 1 and leaves 1 cl for the Y after it.
	var g := _bot_game(2, 2, 3)
	var choice := BotController.choose_steps(g)
	var fuel_after := 2 - g.move_cost(0, choice)
	check(fuel_after >= Track.cost_of(g.track.color_at(3 + choice + 1)), "it never strands itself when it can avoid it")
	# Skids weigh against a move on a circuit with a pit lane.
	var pit_track := _pit_ring("YYYYYYYYYYYYYYYYYYYYBBBBBB", 22, "EPPPPX", 9)
	var skid := _game(pit_track, 2000, 1)
	skid.players[0].progress = 19
	_give_turn(skid, 0)
	_roll(skid, 4)
	# 20..23: B B B B, running 2 each: 2 cl, 4, 6 (skid), 8 (skid).
	check(BotController.choose_steps(skid) == 2, "it stops short of a skid when it can")
	var plain := _game(_ring("YYYYYYYYYYYYYYYYYYYYBBBBBB", "33333333333333333333333333", 9), 2000, 1)
	plain.players[0].progress = 19
	_give_turn(plain, 0)
	_roll(plain, 4)
	check(BotController.choose_steps(plain) == 4, "skids do not matter without a pit lane")
	# Pitting by choice.
	var worn := _game(pit_track, 200, 1)
	_give_turn(worn, 0)
	worn.players[0].progress = 26 * 2 + 18  # 4 squares before the entry on lap 3
	check(not BotController.wants_pit(worn), "fresh tyres: no pit stop")
	worn.players[0].skids = 3
	check(BotController.wants_pit(worn), "three skids and the entry near: pit")
	worn.players[0].progress = 26 * 2 + 5
	check(not BotController.wants_pit(worn), "not while the entry is far")
	worn.players[0].progress = 26 * 8 + 18
	check(not BotController.wants_pit(worn), "not when the stop would end after the finish")
	worn.players[0].progress = 26 * 2 + 18
	worn.players[0].skids = 5
	check(not BotController.wants_pit(worn), "nor when it is owed anyway")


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
