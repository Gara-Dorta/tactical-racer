class_name Race
extends Node3D
## The main scene: puts the world, board, camera, HUD, menus, presenter and local input
## together, and moves between the setup screen and races. The rules live in RaceSession /
## GameState; this file only composes and switches screens. Online games go through
## OnlineGame: the host's races are sent to the other players, and a joined player's races
## come from the host as a ClientSession.

const WORLD_SCENE := preload("res://world/world.tscn")
## How long the host's setup changes are gathered before the joined players see them.
const SHARE_DELAY_S := 0.15

var world: Node3D
var track: Track
var session: RaceSession
var board: BoardView
var rig: CameraRig
var hud: Hud
var setup_menu: SetupMenu
var exit_menu: ExitMenu
var presenter: RacePresenter
var input: LocalInput
var console: DevConsole
var online: OnlineGame

## The setup the menu opens with. app/boot.gd passes the last race; otherwise the defaults.
var initial_config := RaceConfig.new()
## Whether starting a race from the menu saves its setup for next time (on in the game, off
## in tools and tests).
var remembers_setups := false
## The folder of the save slots (app/boot.gd sets SavedGame.DIR). Empty: no saving, so tools
## and tests leave the player's saves alone unless they pick a folder.
var save_dir := "":
	set(value):
		save_dir = value
		if exit_menu:
			exit_menu.slots.dir = value
			setup_menu.load_slots.dir = value
			setup_menu.title.set_can_load(SavedGame.any(value))

var _map_path := ""
## Hosting: a change to the setup is about to be sent (see _queue_share_setup).
var _share_queued := false
## Something happened in the race since it was started, loaded or last saved.
var _unsaved := false


func _ready() -> void:
	world = WORLD_SCENE.instantiate()
	add_child(world)
	rig = CameraRig.new()
	rig.name = "Camera"
	add_child(rig)
	_show_map(initial_config.map_path)
	hud = Hud.new()
	add_child(hud)
	hud.minimap.rig = rig
	presenter = RacePresenter.new(board, hud)
	presenter.name = "Presenter"
	add_child(presenter)
	presenter.focus_changed.connect(rig.follow)
	presenter.close_up.connect(rig.close_up)
	input = LocalInput.new(presenter, rig)
	input.name = "LocalInput"
	add_child(input)
	setup_menu = SetupMenu.new()
	add_child(setup_menu)
	exit_menu = ExitMenu.new()
	add_child(exit_menu)
	console = DevConsole.new(func() -> RaceSession: return session)
	console.name = "DevConsole"
	add_child(console)
	online = OnlineGame.new()
	online.name = "Online"
	online.process_mode = Node.PROCESS_MODE_ALWAYS  # The connection lives on while paused.
	add_child(online)
	setup_menu.online_requested.connect(_connect_online)
	setup_menu.online_left.connect(online.leave)
	setup_menu.local.setup_changed.connect(_queue_share_setup)
	setup_menu.online_wait.name_requested.connect(func(player_name: String) -> void:
		if online.is_client():
			online.client.change_name(player_name)
			if remembers_setups:
				UserSettings.set_online_name(player_name))
	setup_menu.online_wait.livery_requested.connect(func(livery: int) -> void:
		if online.is_client():
			online.client.change_livery(livery))
	online.room_opened.connect(_on_room_opened)
	online.room_joined.connect(func(_code: String) -> void: _show_wait())
	online.lobby_changed.connect(_on_lobby_changed)
	online.player_updated.connect(_on_player_updated)
	online.race_started.connect(_begin_client_race)
	online.race_stopped.connect(_on_race_stopped)
	online.seats_changed.connect(_refresh_after_seats)
	online.player_left.connect(func(peer: int) -> void: _hand_to_bots(peer))
	online.ended.connect(_on_online_ended)
	hud.roll_requested.connect(input.roll)
	hud.card_clicked.connect(input.toggle_card)
	hud.pit_requested.connect(input.toggle_pit)
	hud.menu_requested.connect(exit_menu.open)
	hud.help_requested.connect(exit_menu.open_tutorial)
	hud.restart_requested.connect(restart_race)
	hud.setup_requested.connect(request_leave.bind(ExitMenu.Leave.SETUP))
	hud.camera_requested.connect(rig.run_action)
	setup_menu.start_requested.connect(_start_from_menu)
	setup_menu.quit_requested.connect(quit_game)
	setup_menu.load_requested.connect(load_game)
	setup_menu.map_selected.connect(_preview_map)
	setup_menu.page_changed.connect(func(p: SetupMenu.Page) -> void:
		rig.pans_by_keys = p != SetupMenu.Page.TUTORIAL  # The arrow keys turn its pages.
		_frame_menu_view())
	save_dir = save_dir  # Hands it to the menus' slot lists.
	exit_menu.can_save = func() -> bool: return session != null and not save_dir.is_empty() \
		and session.state.phase != GameState.Phase.OVER and not session is ClientSession
	exit_menu.can_restart = func() -> bool: return not online.is_client()
	exit_menu.save_requested.connect(save_game)
	exit_menu.restart_requested.connect(restart_race)
	exit_menu.leave_requested.connect(request_leave)
	exit_menu.language_changed.connect(_rewrite_hud)
	exit_menu.leave_confirmed.connect(leave)
	setup_menu.open(initial_config)
	Audio.menu_music()


## Starts a race. Returns the session, e.g. for tests and tools to drive.
func start_race(config: RaceConfig) -> RaceSession:
	_begin_session(config, {})
	if online.is_host():
		online.host.begin_race(session)
	session.start()
	return session


## Saves the race to save slot `slot`, replacing what was there. Returns whether it worked.
func save_game(slot: int) -> bool:
	var path := SavedGame.slot_path(save_dir, slot)
	var saved := session != null and not path.is_empty() and SavedGame.write(path, session)
	if saved:
		_unsaved = false
	exit_menu.show_save_result(saved, slot)
	return saved


## Carries on the race saved in slot `slot`. Returns the session, or null when there is no
## save there (or it is for a circuit that no longer exists).
func load_game(slot: int) -> RaceSession:
	var saved := SavedGame.read(SavedGame.slot_path(save_dir, slot))
	if saved.is_empty() or MapCatalog.find((saved["config"] as RaceConfig).map_path) == null:
		setup_menu.go_to(SetupMenu.Page.TITLE)
		setup_menu.title.note.text = tr("The saved game could not be loaded.")
		return null
	initial_config = saved["config"]
	for seat in initial_config.seats:
		if seat["controller"] == RaceConfig.CONTROLLER_REMOTE:
			# An online race carries on here: the other players' cars are driven at this computer.
			seat["controller"] = RaceConfig.CONTROLLER_LOCAL_HUMAN
			seat.erase("peer")
	_begin_session(saved["config"], saved["state"])
	session.resume()
	_unsaved = false
	return session


func _begin_session(config: RaceConfig, saved_state: Dictionary) -> void:
	presenter.clear()
	_show_map(config.map_path)
	setup_menu.visible = false
	exit_menu.enabled = true
	session = RaceSession.new(config, track, saved_state)
	session.events_applied.connect(func(_events: Array[Dictionary]) -> void: _unsaved = true)
	hud.can_restart = true
	presenter.begin(session)
	Audio.race_music()


## A joined player's race from the host (or a fresh copy of it after falling out of step).
func _begin_client_race(client_session: ClientSession, resume: bool) -> void:
	var was_racing := session != null
	presenter.clear()
	_show_map(client_session.config.map_path)
	setup_menu.visible = false
	exit_menu.enabled = true
	session = client_session
	hud.can_restart = false
	presenter.begin(session)
	if not was_racing:
		Audio.race_music()
	if resume:
		session.resume()
	else:
		session.start()


## Writes the HUD's text again in the language just picked. During an animation it is left alone:
## the HUD is refreshed when that ends.
func _rewrite_hud() -> void:
	if session and not presenter.busy:
		presenter.refresh_view(session.state.phase != GameState.Phase.OVER and session.is_local_human(session.state.current))


## Same drivers and settings, from the start line.
func restart_race() -> void:
	if session and not online.is_client():
		start_race(session.config)


## Abandons any race and returns to the setup screen.
## Online, the host goes back to the room's setup and a joined player to waiting for the next
## race; a joined player who leaves a race before the end leaves the game.
func show_setup() -> void:
	exit_menu.enabled = false
	presenter.clear()
	hud.hide_game()
	var config := session.config if session else initial_config
	var mid_race := session != null and session.state.phase != GameState.Phase.OVER
	session = null
	if online.is_host():
		online.host.end_race(true)
		setup_menu.open_online_setup(online.code, config, online.players())
	elif online.is_client() and not mid_race:
		_show_wait()
	else:
		online.leave()
		setup_menu.open(config)
	Audio.menu_music()
	_frame_menu_view()


## Shows circuit `path` behind the menu.
func _preview_map(path: String) -> void:
	_show_map(path)
	_frame_menu_view()


## Frames the whole circuit, clear of the menu's panel.
func _frame_menu_view() -> void:
	rig.frame_home_beside(setup_menu.covered_width())


func _start_from_menu(config: RaceConfig) -> void:
	if remembers_setups and not online.is_host():
		config.save_as_last()
	initial_config = config
	start_race(config)


## Quits or goes back to the setup screen, but first offers to save a race that has changed
## since it was last saved.
func request_leave(how: ExitMenu.Leave) -> void:
	if needs_saving():
		exit_menu.ask_before_leaving(how)
	else:
		leave(how)


## Quits or goes back to the setup screen, now.
func leave(how: ExitMenu.Leave) -> void:
	if how == ExitMenu.Leave.QUIT:
		quit_game()
	else:
		exit_menu.close()
		show_setup()


## A race is on, can be saved, and has changed since it was started, loaded or saved.
func needs_saving() -> bool:
	return _unsaved and exit_menu.can_save.call()


func quit_game() -> void:
	online.leave()
	get_tree().quit()


## Opens a room (`code` empty) or joins room `code` on the server at `address`.
func _connect_online(address: String, code: String, player_name: String) -> void:
	if code.is_empty():
		setup_menu.online_connect.show_status(tr("Opening a room on the server…"))
		online.host_game(address, player_name)
	else:
		setup_menu.online_connect.show_status(tr("Joining room %s…") % code.to_upper())
		online.join_game(address, code, player_name)


func _on_room_opened(code: String) -> void:
	setup_menu.open_online_setup(code, initial_config, online.players())
	_share_setup()


func _show_wait() -> void:
	setup_menu.online_wait.set_note("")
	setup_menu.open_wait()
	_on_lobby_changed()
	_frame_menu_view()


## Hosting: the setup screen changed. The others see it a moment later, so that typing a name
## or a change that sets several things sends few messages.
func _queue_share_setup() -> void:
	if _share_queued or not online.is_host():
		return
	_share_queued = true
	await get_tree().create_timer(SHARE_DELAY_S, true, false, true).timeout
	_share_queued = false
	_share_setup()


## Hosting: shows the joined players the setup screen as it is now, or the race's setup during one.
func _share_setup() -> void:
	if not online.is_host():
		return
	var local := setup_menu.local
	if session:
		online.host.share_setup({"step": LocalGameSetup.Step.OPTIONS, "config": session.config.to_dict()})
	elif local.is_online():
		online.host.share_setup({"step": local.step, "config": local.build_config().to_dict()})


## Hosting: player `peer` changed their name or asked for a livery, while setting up or after a
## race (its setup is the next one's).
func _on_player_updated(peer: int, player_name: String, livery: int) -> void:
	if session:
		RaceConfig.update_player_seat(session.config.seats, peer, player_name, livery)
	else:
		setup_menu.local.update_player(peer, player_name, livery, online.players())
	_share_setup()


func _on_lobby_changed() -> void:
	if online.is_host() and setup_menu.visible and setup_menu.local.is_online():
		setup_menu.local.set_players(online.players())
	elif online.is_client() and session == null:
		setup_menu.online_wait.show_lobby(online.code, online.players(), online.lobby_setup(), online.client.peer)
		# Only a new circuit moves the camera: the player may be looking around.
		if online.lobby_map() != _map_path and MapCatalog.find(online.lobby_map()):
			_preview_map(online.lobby_map())


## A joined player: the host left the race before its end.
func _on_race_stopped() -> void:
	if session and session.state.phase != GameState.Phase.OVER:
		exit_menu.close()
		exit_menu.enabled = false
		presenter.clear()
		hud.hide_game()
		session = null
		_show_wait()
		setup_menu.online_wait.set_note(tr("The host stopped the race."))
		Audio.menu_music()


## Hosting: bots take over the cars of player `peer` (0: every player at another computer),
## who left the room.
func _hand_to_bots(peer: int) -> void:
	if session == null or session is ClientSession:
		return
	var changed := false
	for i in session.config.seats.size():
		var seat: Dictionary = session.config.seats[i]
		if seat.get("controller") != RaceConfig.CONTROLLER_REMOTE or (peer != 0 and int(seat.get("peer", 0)) != peer):
			continue
		seat["controller"] = RaceConfig.CONTROLLER_BOT
		if online.is_host() and online.host.tokens.has(int(seat.get("peer", 0))):
			seat["left"] = online.host.tokens[int(seat["peer"])]  # Theirs again if they come back.
		seat.erase("peer")
		session.controllers[i].submit = Callable()
		var bot := BotController.new()
		bot.submit = session.submit
		bot.wait_for_view = presenter.wait_until_idle
		session.controllers[i] = bot
		changed = true
		var state := session.state
		if i == state.current and state.is_rolling():
			bot.on_turn_started.call_deferred(state, i)
		elif i == state.current and state.phase == GameState.Phase.MOVE:
			bot.on_dice_rolled.call_deferred(state, i, state.dice)
	if changed:
		if online.is_host():
			online.host.send_seats()
		_refresh_after_seats()


func _refresh_after_seats() -> void:
	if session and not presenter.busy and session.state.phase != GameState.Phase.OVER:
		presenter.refresh_view(session.is_local_human(session.state.current))


func _on_online_ended(reason: String) -> void:
	var text := online_reason(reason)
	if setup_menu.visible and setup_menu.page == SetupMenu.Page.ONLINE_CONNECT:
		setup_menu.online_connect.show_error(text, reason == "changed")
		return
	if session and not session is ClientSession:
		# The host carries on: bots drive the other players' cars.
		_hand_to_bots(0)
		if session.state.phase != GameState.Phase.OVER:
			hud.set_message(text + " " + tr("Bots drive the online players' cars."))
		return
	if session and session.state.phase == GameState.Phase.OVER:
		return  # A joined player's race is over: they keep the results; the game is gone.
	exit_menu.close()
	exit_menu.enabled = false
	presenter.clear()
	hud.hide_game()
	session = null
	setup_menu.open_title(text)
	Audio.menu_music()
	_frame_menu_view()


## What to tell the player when an online game ends for `reason` (see OnlineGame.ended).
static func online_reason(reason: String) -> String:
	match reason:
		"no_room":
			return TranslationServer.translate("There is no room with that code.")
		"room_full":
			return TranslationServer.translate("That room is full.")
		"server_full":
			return TranslationServer.translate("The server is busy. Try again later.")
		"rate":
			return TranslationServer.translate("Too many tries. Wait a minute and try again.")
		"host_left":
			return TranslationServer.translate("The host left the game.")
		"unreachable", "bad_request":
			return TranslationServer.translate("Could not reach the server at that address.")
		"timeout":
			return TranslationServer.translate("The server did not answer.")
		"version":
			return TranslationServer.translate("The host has a different version of the game. You both need the same one.")
		"map":
			return TranslationServer.translate("The host's circuit is not in your version of the game.")
		"changed":
			return TranslationServer.translate("This is not the server you connected to before at this address, so the game did not trust it. If its owner set it up again, choose Forget server and connect again.")
	return TranslationServer.translate("The connection to the server was lost.")


## Closing the window goes through request_leave too (app/boot.gd turns off auto_accept_quit).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not get_tree().auto_accept_quit:
		request_leave(ExitMenu.Leave.QUIT)


## Builds the board for circuit `path` (from MapCatalog) unless it is already showing. An
## unknown path, e.g. from an old save, falls back to the first listed circuit.
func _show_map(path: String) -> void:
	if path == _map_path and board:
		return
	track = MapCatalog.find(path)
	if track == null:
		push_warning("Race: no circuit %s, using the first one" % path)
		track = MapCatalog.listed()[0]
	if board:
		board.queue_free()
	board = BoardView.new()
	board.name = "Board"
	add_child(board)
	board.build(track)
	world.apply_theme(board.theme)
	rig.set_home(Vector3(0, 0, 2), board.extent() * 0.5)
	_map_path = path
	if presenter:
		presenter.board = board
