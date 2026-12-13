extends SceneTree
## Rules tests. Run headless:
##   flatpak run org.godotengine.Godot --headless --path . --script res://tests/run_tests.gd

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_fuel_example()
	_test_map_loads()
	_test_move_spends_fuel()
	_test_illegal_actions()
	_test_fuel_limits_moves()
	_test_finish()
	_test_stranded()
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + what)


## A 4-square loop: 0 Y, 1 R, 2 Y, 3 B.
func _small_track(laps := 3) -> Track:
	return Track.from_dict({
		"laps": laps,
		"squares": [
			{"x": 0, "z": 0, "color": "Y"}, {"x": 1, "z": 0, "color": "R"},
			{"x": 1, "z": 1, "color": "Y"}, {"x": 0, "z": 1, "color": "B"},
		],
	})


func _game(track: Track, fuel := 10, count := 2) -> GameState:
	var roster := []
	for i in count:
		roster.append({"name": "P%d" % i, "color": Color.WHITE})
	var g := GameState.new()
	g.setup(track, roster, fuel)
	g.start()
	return g


func _test_fuel_example() -> void:
	var Y := Track.SquareColor.YELLOW
	var R := Track.SquareColor.RED
	var B := Track.SquareColor.BLUE
	check(FuelRules.step_costs([Y, R, Y, B, Y]) == [0, 1, 1, 2, 2], "step costs of the rules example")
	check(FuelRules.path_cost([Y, R, Y, B, Y]) == 6, "rules example costs 6 cl")
	check(FuelRules.path_cost([]) == 0, "empty move is free")


func _test_map_loads() -> void:
	var track := Track.load_json("res://maps/cliffside.json")
	check(track != null, "cliffside map parses")
	if track:
		check(track.validate() == "", "cliffside is a closed loop: " + track.validate())
		check(track.size() == 36, "cliffside has 36 squares")


func _test_move_spends_fuel() -> void:
	var g := _game(_small_track())
	check(g.current == 0 and g.phase == GameState.Phase.ROLL, "player 0 starts by rolling")
	check(g.apply_action({"type": "roll", "value": 3}), "roll accepted")
	check(g.legal_steps() == [1, 2, 3], "all three steps affordable")
	check(g.move_cost(0, 3) == 4, "R, Y, B costs 1 + 1 + 2")
	check(g.apply_action({"type": "move", "steps": 3}), "move accepted")
	check(g.players[0].progress == 3 and g.players[0].fuel == 6, "progress and fuel updated")
	check(g.current == 1 and g.phase == GameState.Phase.ROLL, "turn passes to player 1")


func _test_illegal_actions() -> void:
	var g := _game(_small_track())
	check(not g.apply_action({"type": "move", "steps": 1}), "cannot move before rolling")
	check(not g.apply_action({"type": "roll", "value": 7}), "dice has six sides")
	g.apply_action({"type": "roll", "value": 2})
	check(not g.apply_action({"type": "roll", "value": 2}), "cannot roll twice")
	check(not g.apply_action({"type": "move", "steps": 3}), "cannot move past the roll")
	check(not g.apply_action({"type": "move", "steps": 0}), "must move at least one square")
	check(not g.apply_action({"type": "fly"}), "unknown actions are refused")


func _test_fuel_limits_moves() -> void:
	var g := _game(_small_track(), 2)
	g.apply_action({"type": "roll", "value": 3})
	check(g.legal_steps() == [1, 2], "with 2 cl, R then Y is affordable but not the blue square")


func _test_finish() -> void:
	var g := _game(_small_track(1), 50)
	g.apply_action({"type": "roll", "value": 4})
	g.apply_action({"type": "move", "steps": 4})
	check(g.phase == GameState.Phase.OVER and g.winner == 0, "a full lap of a 1-lap race wins")


func _test_stranded() -> void:
	var g := _game(_small_track(), 10)
	g.players[1].fuel = 0
	g.apply_action({"type": "roll", "value": 1})
	g.apply_action({"type": "move", "steps": 1})
	check(g.players[1].stranded, "player 1 cannot afford the red square: stranded")
	check(g.current == 0, "stranded player is skipped")

	var solo := _game(_small_track(), 0, 1)
	check(solo.phase == GameState.Phase.OVER and solo.winner == -1, "race ends when nobody can move")
