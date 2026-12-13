extends SceneTree
## Plays a few rounds through the real scene (board, cars, HUD, presenter), fast-forwarded,
## driving it through the race session like a player would.
##   flatpak run org.godotengine.Godot --headless --path . --script res://tests/smoke_test.gd

const TURNS := 24


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.time_scale = 20.0
	var race: Race = load("res://race/race.tscn").instantiate()
	root.add_child(race)
	await process_frame
	var session := race.start_race(RaceConfig.local_hot_seat(3))
	var moved := 0
	for turn in TURNS:
		if session.state.phase == GameState.Phase.OVER:
			break
		await _settle(race)
		race.input.roll()
		await _settle(race)
		var legal := session.state.legal_steps()
		if legal.is_empty():
			printerr("FAIL: no legal move after a roll")
			quit(1)
			return
		race.input.move(legal.max())
		moved += 1
	await _settle(race)
	var progress := []
	for p in session.state.players:
		progress.append("%s: %d squares, %d cl" % [p.name, p.progress, p.fuel])
	print("moves: %d | %s" % [moved, ", ".join(progress)])
	var ok := moved == TURNS and session.action_log.size() == TURNS * 2 and race.presenter.cars.size() == 3
	print("smoke test " + ("passed" if ok else "FAILED"))
	quit(0 if ok else 1)


func _settle(race: Race) -> void:
	await process_frame
	while race.presenter.busy:
		await process_frame
