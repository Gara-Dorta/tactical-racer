extends SceneTree
## Online play tests, without a network: the host (OnlineHost and RaceSession) and two clients
## (OnlineClient and ClientSession) pass their messages through an in-memory queue, as JSON
## text the way the server carries them. Run headless:
##   flatpak run org.godotengine.Godot --headless --path . --script res://tests/online_test.gd

const MAP := "res://maps/volcano_bay.json"
const CLIENT_PEERS := [2, 3]

var _checks := 0
var _failures := 0
## Messages in flight: {"to": peer (1 the host), "from": peer, "text": JSON}.
var _wire: Array[Dictionary] = []


func _initialize() -> void:
	_test_clean_action()
	_test_hello()
	await _test_mirrored_race()
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + what)


func _test_clean_action() -> void:
	check(OnlineHost.clean_action({"type": "move", "player": 1.0, "steps": 4.0, "extra": 1}) \
		== {"type": "move", "player": 1, "steps": 4}, "a move keeps only its fields, as ints")
	check(OnlineHost.clean_action({"type": "roll", "player": 0, "value": 6, "check": 1}) \
		== {"type": "roll", "player": 0}, "a client cannot pick its dice")
	check(OnlineHost.clean_action({"type": "select_pit", "player": 2, "on": true}) \
		== {"type": "select_pit", "player": 2, "on": true}, "pit choice")
	check(OnlineHost.clean_action({"type": "cheat", "player": 0}).is_empty(), "no cheats from clients")
	check(OnlineHost.clean_action({"type": "move", "player": "x", "steps": 1}).is_empty(), "a bad player is refused")
	check(OnlineHost.clean_action({"type": "move", "player": 0, "steps": {}}).is_empty(), "a bad field is refused")


func _test_hello() -> void:
	var host := OnlineHost.new()
	var sent: Array = []
	host.send = func(to: int, data: Dictionary) -> void: sent.append([to, data])
	host.receive(5, {"t": "hello", "version": "0.0.0-not-this"})
	check(sent.size() == 1 and sent[0][1]["t"] == "refused" and host.peers.is_empty(),
		"a client on another game version is turned away")
	host.host_name = "Hosty"
	host.setup = {"step": 0, "config": {"map_path": MAP}}
	host.receive(5, {"t": "hello", "version": OnlineHost.game_version(), "name": "  Ana Banana Bonanza The Third  "})
	check(sent.size() == 3 and sent[1] == [5, {"t": "welcome", "peer": 5}] and host.peers == [5],
		"a client on the same version is welcomed")
	check(host.name_of(5) == "Ana Banana Bonanza T" and host.name_of(1) == "Hosty", "names are trimmed to 20 letters")
	check(sent[2] == [0, {"t": "lobby", "players": [{"peer": 1, "name": "Hosty"}, {"peer": 5, "name": "Ana Banana Bonanza T"}], "setup": host.setup}],
		"everyone hears who is in the room and the host's setup")
	host.receive(6, {"t": "act", "action": {"type": "roll", "player": 0}})
	check(sent.size() == 3, "a client that never said hello is ignored")
	host.receive(7, {"t": "hello", "version": OnlineHost.game_version(), "name": 42})
	check(host.name_of(7) == "Player 7", "a missing name becomes Player n")
	var asked: Array = []
	host.player_updated.connect(func(peer: int, player_name: String, livery: int) -> void: asked.append([peer, player_name, livery]))
	host.receive(5, {"t": "me", "name": "  Anna "})
	host.receive(5, {"t": "me", "livery": 4.0})
	host.receive(5, {"t": "me", "livery": "red"})
	host.receive(9, {"t": "me", "name": "Nobody"})
	check(asked == [[5, "Anna", -1], [5, "", 4], [5, "", -1]] and host.name_of(5) == "Anna",
		"players in the room can change their name and ask for a livery")
	var seats: Array[Dictionary] = [RaceConfig.default_seat(0), RaceConfig.default_seat(1)]
	seats[1].merge({"controller": RaceConfig.CONTROLLER_REMOTE, "peer": 5}, true)
	check(not RaceConfig.update_player_seat(seats, 5, "", 0) and seats[1]["livery"] == 1, "not one another car wears")
	check(not RaceConfig.update_player_seat(seats, 5, "", 99), "nor one that does not exist")
	check(RaceConfig.update_player_seat(seats, 5, "Anna", 4) and seats[1]["livery"] == 4 and seats[1]["name"] == "Anna",
		"but a free one")
	check(not RaceConfig.update_player_seat(seats, 6, "X", 5), "a player without a car changes none")
	host.peer_left(5)
	check(host.peers == [7] and host.name_of(5) == "", "a player who leaves is forgotten")


## A full race with two host bots and two remote players: every client's copy matches the host
## after every action, a cheat reaches the clients, out-of-turn actions are refused, and a
## client whose copy goes wrong gets a fresh snapshot.
func _test_mirrored_race() -> void:
	RaceSession.fixed_seed = 4242
	var config := RaceConfig.new()
	config.map_path = MAP
	config.laps = 1
	config.seats.append({"name": "Host Bot", "livery": 0, "controller": RaceConfig.CONTROLLER_BOT})
	config.seats.append({"name": "Two", "livery": 1, "controller": RaceConfig.CONTROLLER_REMOTE, "peer": 2})
	config.seats.append({"name": "Other Bot", "livery": 2, "controller": RaceConfig.CONTROLLER_BOT})
	config.seats.append({"name": "Three", "livery": 3, "controller": RaceConfig.CONTROLLER_REMOTE, "peer": 3})

	var host := OnlineHost.new()
	host.send = func(to: int, data: Dictionary) -> void:
		for peer: int in (CLIENT_PEERS if to == 0 else [to]):
			_wire.append({"to": peer, "from": 1, "text": JSON.stringify(data)})
	var clients := {}
	var resyncs := {}
	var host_events: Array[String] = []
	var client_events := {}
	for peer: int in CLIENT_PEERS:
		var client := OnlineClient.new()
		client.peer = peer
		client.send = func(data: Dictionary) -> void:
			if data["t"] == "resync":
				resyncs[peer] = resyncs.get(peer, 0) + 1
			_wire.append({"to": 1, "from": peer, "text": JSON.stringify(data)})
		client_events[peer] = [] as Array[String]
		client.race_started.connect(func(s: ClientSession, resume: bool) -> void:
			s.events_applied.connect(func(events: Array[Dictionary]) -> void:
				for e in events:
					client_events[peer].append(JSON.stringify(e)))
			if resume:
				s.resume()
			else:
				s.start())
		clients[peer] = client
		client.hello()
	_pump(host, clients)
	check(host.peers == CLIENT_PEERS, "both clients are welcomed")

	var session := RaceSession.new(config, MapCatalog.find(MAP))
	for controller in session.controllers:
		if controller is BotController:
			controller.think_time = 0.0
	session.events_applied.connect(func(events: Array[Dictionary]) -> void:
		for e in events:
			host_events.append(JSON.stringify(e)))
	host.begin_race(session)
	session.start()

	var out_of_turn_refused := false
	var cheated := false
	var tampered := false
	var mismatches := 0
	for frame in 20000:
		await process_frame
		_pump(host, clients)
		for peer: int in CLIENT_PEERS:
			var s: ClientSession = clients[peer].session
			if s and not _wire.any(func(m: Dictionary) -> bool: return m["to"] == peer):
				if s.next_seq == session.action_log.size() and s.state_hash() != session.state_hash():
					mismatches += 1
				_drive(s)
		if not out_of_turn_refused and session.action_log.size() == 3:
			# Peer 3 asks to roll for peer 2's seat, and for its own seat out of turn.
			var before := session.action_log.size()
			host.receive(3, {"t": "act", "action": {"type": "roll", "player": 1}})
			host.receive(3, {"t": "act", "action": {"type": "roll", "player": 3}})
			out_of_turn_refused = session.action_log.size() == before or session.state.current == 3
		if not cheated and session.action_log.size() >= 12:
			cheated = session.cheat({"type": "give_card", "player": 1, "value": 0})
		if not tampered and session.action_log.size() >= 20 and clients[2].session:
			clients[2].session.state.players[0].fuel += 5  # A copy gone wrong.
			tampered = true
		if session.state.phase == GameState.Phase.OVER and _wire.is_empty():
			break
	check(session.state.phase == GameState.Phase.OVER, "the online race reaches the finish")
	check(out_of_turn_refused, "a client cannot act for another seat or out of turn")
	check(cheated, "the host's cheat was applied")
	check(mismatches == 0, "a copy that goes wrong is put right before anyone sees it")
	for peer: int in CLIENT_PEERS:
		var s: ClientSession = clients[peer].session
		check(s != null and s.state_hash() == session.state_hash(), "client %d ends with the host's state" % peer)
		check(s != null and s.next_seq == session.action_log.size(), "client %d applied every action" % peer)
	check(resyncs.get(2, 0) == 1, "the tampered client asked for a fresh snapshot once")
	check(resyncs.get(3, 0) == 0, "the other client never needed one")
	check(client_events[3] == host_events, "an untouched client saw exactly the host's events")
	check(clients[3].session.is_local_human(3) and not clients[3].session.is_local_human(1),
		"a client plays only its own seats")
	check(clients[3].session.is_bot(0) and not clients[3].session.is_bot(1), "the host's bots show as bots")
	RaceSession.fixed_seed = 0


## Plays a client's seat like a bot: card, pit, roll, move, one action at a time.
func _drive(s: ClientSession) -> void:
	var state := s.state
	if s.pending or state.phase == GameState.Phase.OVER or not s.is_local_human(state.current):
		return
	var me := state.current
	if state.is_rolling():
		var card := BotController.choose_card(state)
		if card >= 0 and state.selected_card != card and not state.current_player().off_track:
			s.submit({"type": "select_card", "player": me, "card": card})
		elif BotController.wants_pit(state):
			s.submit({"type": "select_pit", "player": me, "on": true})
		else:
			s.submit({"type": "roll", "player": me})
	else:
		s.submit({"type": "move", "player": me, "steps": BotController.choose_steps(state)})


## Delivers every message in flight, and those they cause, in order.
func _pump(host: OnlineHost = null, clients := {}) -> void:
	while not _wire.is_empty():
		var message: Dictionary = _wire.pop_front()
		var data: Dictionary = JSON.parse_string(message["text"])
		if message["to"] == 1:
			if host:
				host.receive(message["from"], data)
		elif clients.has(message["to"]):
			clients[message["to"]].receive(data)
