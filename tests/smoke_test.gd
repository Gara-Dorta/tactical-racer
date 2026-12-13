extends SceneTree
## Plays a few rounds through the real scene (board, cars, HUD, animation queue), fast-forwarded.
##   flatpak run org.godotengine.Godot --headless --path . --script res://tests/smoke_test.gd

const TURNS := 24


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.time_scale = 20.0
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._start_race(3)
	var moved := 0
	for turn in TURNS:
		if main.state.phase == GameState.Phase.OVER:
			break
		await _settle(main)
		main._request_roll()
		await _settle(main)
		var legal: Array[int] = main.state.legal_steps()
		if legal.is_empty():
			printerr("FAIL: no legal move after a roll")
			quit(1)
			return
		main._request_move(legal.max())
		moved += 1
	await _settle(main)
	var progress := []
	for p in main.state.players:
		progress.append("%s: %d squares, %d cl" % [p.name, p.progress, p.fuel])
	print("moves: %d | %s" % [moved, ", ".join(progress)])
	var ok: bool = moved == TURNS and main.state.players[0].progress > 0
	print("smoke test " + ("passed" if ok else "FAILED"))
	quit(0 if ok else 1)


func _settle(main: Node) -> void:
	await process_frame
	while main._presenting:
		await process_frame
