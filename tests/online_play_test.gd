extends SceneTree
## Two real race scenes in one process, a host and a joined player, through a running server:
## opening a room, joining it, the host's setup giving the player a car, a race begun on both,
## the player's turn played from their screen, the host stopping the race, the player leaving.
## tools/test_online.sh starts a server and runs this; by hand, with a server on port 8765:
##   flatpak run org.godotengine.Godot --headless --path . --script res://tests/online_play_test.gd -- 127.0.0.1:8765

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, what: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + what)
	return condition


func _wait(condition: Callable, seconds := 10.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < end:
		await process_frame
	return condition.call()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var address: String = args[0] if not args.is_empty() else "127.0.0.1:8765"
	Engine.time_scale = 20.0
	TranslationServer.set_locale("en")
	var host: Race = load("res://race/race.tscn").instantiate()
	var guest: Race = load("res://race/race.tscn").instantiate()
	root.add_child(host)
	root.add_child(guest)
	await process_frame
	await _play(host, guest, address)
	host.online.leave()
	guest.online.leave()
	print("online play test: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## The player's screen follows the host's setup, and they change their own name and colour.
func _follow(host: Race, guest: Race, ana_seat: int) -> void:
	var local := host.setup_menu.local
	var wait := guest.setup_menu.online_wait
	check(await _wait(func() -> bool: return wait.map_index == 1 and wait.step == LocalGameSetup.Step.CIRCUIT),
		"their screen shows the circuit step")
	local.show_step(LocalGameSetup.Step.DRIVERS)
	local.drivers.set_count(4)
	check(await _wait(func() -> bool: return wait.step == LocalGameSetup.Step.DRIVERS and wait.drivers.count == 4),
		"and follows the host to the drivers")

	# The player renames themselves while the host is typing a driver's name.
	var typing := local.drivers._rows.get_child(0).get_node("Name") as LineEdit
	typing.edit()
	typing.caret_column = 2
	wait.name_edit.text = "Anna"
	wait.name_edit.text_changed.emit("Anna")
	check(await _wait(func() -> bool: return local.drivers.seats[ana_seat]["name"] == "Anna"), "the player's new name reaches the host")
	check(host.online.host.name_of(2) == "Anna" and local._room_players.text.contains("Anna"), "in the room too")
	typing = local.drivers._rows.get_child(0).get_node("Name")
	check(typing.is_editing() and typing.caret_column == 2, "without interrupting the host's typing")
	check(await _wait(func() -> bool: return wait.drivers.seats[ana_seat]["name"] == "Anna"), "and comes back to the player's screen")

	var taken: int = local.drivers.seats[0]["livery"]
	var free := RaceConfig.free_livery(local.drivers.racing_seats().map(func(s: Dictionary) -> int: return s["livery"]))
	wait.livery_requested.emit(taken)
	wait.livery_requested.emit(free)
	check(await _wait(func() -> bool: return wait.drivers.seats[ana_seat]["livery"] == free), "the player picks a free colour")
	check(local.drivers.seats[ana_seat]["livery"] == free and local.drivers.seats[0]["livery"] == taken, "also on the host")

	local.show_step(LocalGameSetup.Step.OPTIONS)
	local.laps.select(3)
	local.laps.item_selected.emit(3)
	check(await _wait(func() -> bool: return wait.step == LocalGameSetup.Step.OPTIONS and wait.laps.get_selected_id() == 4),
		"and the player sees the laps")
	local.drivers.set_count(2)
	local._set_laps(1)


func _play(host: Race, guest: Race, address: String) -> void:
	# A wrong address is reported on the connect page.
	guest.setup_menu.open_connect(false)
	guest._connect_online("127.0.0.1:1", "ABCD", "Ana")
	check(await _wait(func() -> bool: return not guest.setup_menu.online_connect.connect_button.disabled),
		"a server that is not there is reported")
	check(guest.setup_menu.page == SetupMenu.Page.ONLINE_CONNECT and guest.setup_menu.online_connect.status.text != "",
		"on the connect page, which says so")

	host.setup_menu.open_connect(true)
	host._connect_online(address, "", "Hosty")
	if not check(await _wait(func() -> bool: return host.online.code != ""), "the host opens a room"):
		return
	var menu := host.setup_menu
	check(menu.page == SetupMenu.Page.CIRCUIT and menu.local.is_online(), "the host sets up the online game")

	guest._connect_online(address, host.online.code.to_lower(), "Ana")
	check(await _wait(func() -> bool: return guest.setup_menu.page == SetupMenu.Page.ONLINE_WAIT),
		"the player joins with the code and waits for the race")
	check(await _wait(func() -> bool: return guest.online.players().size() == 2), "the player sees who is in the room")
	check(await _wait(func() -> bool: return menu.local.drivers.racing_seats().any(
		func(seat: Dictionary) -> bool: return seat["controller"] == RaceConfig.CONTROLLER_REMOTE)),
		"the player who joined gets a car in the host's setup")
	var ana_seat := menu.local.drivers.racing_seats().find_custom(
		func(seat: Dictionary) -> bool: return seat["controller"] == RaceConfig.CONTROLLER_REMOTE)
	check(menu.local.drivers.racing_seats()[ana_seat]["name"] == "Ana", "named after the player")

	menu.local.select_map(1)
	var picked := menu.local.maps[1].path
	check(await _wait(func() -> bool: return guest.online.lobby_map() == picked), "the player sees the circuit the host picks")
	await _follow(host, guest, ana_seat)

	var config := menu.local.build_config()
	for seat in config.seats:
		if seat["controller"] == RaceConfig.CONTROLLER_LOCAL_HUMAN:
			seat["controller"] = RaceConfig.CONTROLLER_BOT  # Nobody at the host's keyboard here.
	host._start_from_menu(config)
	check(await _wait(func() -> bool: return guest.session != null), "the race begins on the player's screen")
	check(guest.session is ClientSession and not guest.setup_menu.visible, "as a copy of the host's race")
	check(guest.session.is_local_human(ana_seat), "the player drives their own car")

	# The player's turn, played from their screen.
	check(await _wait(func() -> bool: return guest.input.can_act() and guest.session.state.can_choose(), 60.0),
		"the player's turn comes")
	var before := host.session.action_log.size()
	guest.input.roll()
	check(await _wait(func() -> bool: return host.session.action_log.size() > before), "their roll reaches the host")
	check(await _wait(func() -> bool: return guest.input.can_act() and guest.session.state.phase == GameState.Phase.MOVE),
		"and comes back to their screen")
	var steps: int = guest.session.state.legal_steps().max()
	before = host.session.action_log.size()
	guest.input.move(steps)
	var moved := func() -> bool: return host.session.action_log.size() > before and host.session.action_log[before]["type"] == "move"
	check(await _wait(moved), "their move is played on the host")
	check(await _wait(func() -> bool: return guest.session.state_hash() == host.session.state_hash()),
		"both screens show the same race")

	# Cheats: only the host's, and only ones everyone sees.
	var console := ConsoleCommands.new()
	check(console.run("move 3", guest.session).begins_with("! Only the host"), "a joined player cannot cheat")
	check(console.run("dice 6", host.session).begins_with("! No forced dice"), "the host cannot force hidden dice")

	# The player drops out mid-race: a bot takes their car; back with the code, it is theirs again.
	var code := host.online.code
	guest.leave(ExitMenu.Leave.SETUP)
	check(guest.online.role == OnlineGame.Role.NONE and guest.setup_menu.page == SetupMenu.Page.TITLE,
		"a player who leaves mid-race leaves the game")
	check(await _wait(func() -> bool: return host.session.config.seats[ana_seat]["controller"] == RaceConfig.CONTROLLER_BOT),
		"a bot takes over their car on the host")
	guest._connect_online(address, code, "Ana")
	check(await _wait(func() -> bool: return guest.session != null and guest.session.is_local_human(ana_seat)),
		"coming back, the player drives their car again")
	check(host.session.config.seats[ana_seat]["controller"] == RaceConfig.CONTROLLER_REMOTE
		and host.session.controllers[ana_seat] is RemoteSeatController, "the host hands it back")
	check(await _wait(func() -> bool: return guest.session.state_hash() == host.session.state_hash()),
		"and both screens show the same race again")

	# The player cannot restart or save; the host stops the race.
	check(not guest.exit_menu.can_restart.call() and not guest.exit_menu.can_save.call(),
		"a joined player can neither restart nor save the race")
	host.show_setup()
	check(await _wait(func() -> bool: return guest.setup_menu.page == SetupMenu.Page.ONLINE_WAIT and guest.session == null),
		"when the host stops the race the player goes back to waiting")
	check(guest.setup_menu.online_wait.note.text != "", "and is told why")

	# The player leaves: the host's setup gives their car to a bot.
	guest.setup_menu.online_wait.leave_requested.emit()
	check(await _wait(func() -> bool: return not menu.local.drivers.racing_seats().any(
		func(seat: Dictionary) -> bool: return seat["controller"] == RaceConfig.CONTROLLER_REMOTE)),
		"when the player leaves, a bot takes their car")
	check(guest.setup_menu.page == SetupMenu.Page.TITLE and guest.online.role == OnlineGame.Role.NONE,
		"and the player is back on the title screen")

	# They join again, and the host closes the room.
	guest._connect_online(address, host.online.code, "Ana")
	check(await _wait(func() -> bool: return guest.setup_menu.page == SetupMenu.Page.ONLINE_WAIT), "the player joins again")
	menu.local.title_requested.emit()
	check(await _wait(func() -> bool: return guest.setup_menu.page == SetupMenu.Page.TITLE), "when the host closes the room the player is told")
	check(guest.setup_menu.title.note.text == Race.online_reason("host_left"), "that the host left")
