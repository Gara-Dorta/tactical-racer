extends SceneTree
## A whole online race through a running server: a host and two clients, each with its own
## ServerLink, as on three computers. tools/test_online.sh starts a server and runs this; by hand:
##   python3 server/server.py --port 8765 &
##   flatpak run org.godotengine.Godot --headless --path . --script res://tests/server_test.gd -- 127.0.0.1:8765

const MAP := "res://maps/cliffside.json"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var address: String = args[0] if not args.is_empty() else "127.0.0.1:8765"
	await _test_certificates(address)
	await _test_race_over_server(address)
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + what)


func _link() -> ServerLink:
	var link := ServerLink.new()
	root.add_child(link)
	return link


func _wait(condition: Callable, seconds := 5.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < end:
		await process_frame
	return condition.call()


## Joins a room that does not exist at `address` and returns why the link closed: "no_room"
## means the server was reached and trusted.
func _try(address: String) -> String:
	var link := _link()
	var reason := [""]
	link.closed.connect(func(r: String) -> void: reason[0] = r)
	link.join(address, "ZZZZ")
	await _wait(func() -> bool: return reason[0] != "", 15.0)
	link.queue_free()
	return reason[0]


## The server's certificate is trusted on first connection and kept; another one at the same
## address is refused until forgotten.
func _test_certificates(address: String) -> void:
	ServerLink.forget_server(address)
	check(await _try(address) == "no_room", "a server never seen before is trusted")
	var pem := ServerLink.known_certificate(address)
	check(pem.begins_with("-----BEGIN CERTIFICATE-----"), "and its certificate is kept")
	check(await _try(address) == "no_room", "the next time, the kept certificate is checked and matches")

	var crypto := Crypto.new()
	var impostor := crypto.generate_self_signed_certificate(crypto.generate_rsa(2048), "CN=" + ServerLink.CERT_NAME)
	ServerLink._remember(ServerLink.url_of(address), impostor.save_to_string())
	check(await _try(address) == "changed", "a server with another certificate than the kept one is refused")
	ServerLink.forget_server(address)
	check(await _try(address) == "no_room", "once forgotten, it is trusted again")
	check(ServerLink.known_certificate(address) == pem, "with its certificate kept again")

	ServerLink._remember(ServerLink.url_of("127.0.0.1:1"), pem)
	check(await _try("127.0.0.1:1") == "unreachable", "a known server that is not there is just unreachable")


func _test_race_over_server(address: String) -> void:
	check(ServerLink.url_of("1.2.3.4:8765") == "wss://1.2.3.4:8765", "an ip and port make an encrypted server address")
	check(ServerLink.url_of("ws://1.2.3.4:8765") == "wss://1.2.3.4:8765", "always encrypted")
	check(ServerLink.url_of("1.2.3.4") == "" and ServerLink.url_of("x:99999") == "", "a bad address is refused")

	var wrong := _link()
	var wrong_reason := [""]
	wrong.closed.connect(func(reason: String) -> void: wrong_reason[0] = reason)
	wrong.join(address, "ZZZZ")
	check(await _wait(func() -> bool: return wrong_reason[0] != ""), "joining a room that is not there fails")
	check(wrong_reason[0] == "no_room", "and says why (%s)" % wrong_reason[0])

	var host_link := _link()
	var host := OnlineHost.new()
	host.send = host_link.send
	host_link.message.connect(host.receive)
	host_link.peer_left.connect(host.peer_left)
	host_link.host(address)
	if not check_true(await _wait(func() -> bool: return host_link.room != ""), "the host opens a room on the server at %s" % address):
		return

	var clients: Array[OnlineClient] = []
	for i in 2:
		var link := _link()
		var client := OnlineClient.new()
		client.send = func(data: Dictionary) -> void: link.send(1, data)
		link.message.connect(func(_from: int, data: Dictionary) -> void: client.receive(data))
		link.joined.connect(func(_room: String, peer: int) -> void:
			client.peer = peer
			client.hello())
		client.race_started.connect(func(s: ClientSession, resume: bool) -> void:
			if resume:
				s.resume()
			else:
				s.start())
		link.join(address, host_link.room.to_lower())
		clients.append(client)
	check(await _wait(func() -> bool: return host.peers.size() == 2), "both clients join with the code and say hello")

	var config := RaceConfig.new()
	config.map_path = MAP
	config.laps = 1
	config.seats.append({"name": "Bot", "livery": 0, "controller": RaceConfig.CONTROLLER_BOT})
	for client in clients:
		config.seats.append({"name": "P%d" % client.peer, "livery": client.peer, "controller": RaceConfig.CONTROLLER_REMOTE, "peer": client.peer})
	var session := RaceSession.new(config, MapCatalog.find(MAP))
	for controller in session.controllers:
		if controller is BotController:
			controller.think_time = 0.0
	host.begin_race(session)
	session.start()
	var done := func() -> bool:
		for client in clients:
			if client.session == null or client.session.next_seq != session.action_log.size():
				return false
			_drive(client.session)
		return session.state.phase == GameState.Phase.OVER
	check(await _wait(done, 60.0), "the race is played to the end over the server")
	for client in clients:
		check(client.session != null and client.session.state_hash() == session.state_hash(),
			"client %d ends with the host's state" % client.peer)

	var gone := [""]
	var client_links := root.get_children().filter(func(n: Node) -> bool: return n is ServerLink and n != host_link and n != wrong)
	(client_links[0] as ServerLink).closed.connect(func(reason: String) -> void: gone[0] = reason)
	host_link.close()
	check(await _wait(func() -> bool: return gone[0] != ""), "when the host leaves, the clients are told")
	check(gone[0] == "host_left", "that the host left (%s)" % gone[0])


func check_true(condition: bool, what: String) -> bool:
	check(condition, what)
	return condition


func _drive(s: ClientSession) -> void:
	var state := s.state
	if s.pending or state.phase == GameState.Phase.OVER or not s.is_local_human(state.current):
		return
	var me := state.current
	if state.phase == GameState.Phase.ROLL:
		var card := BotController.choose_card(state)
		if card >= 0 and state.selected_card != card and not state.current_player().off_track:
			s.submit({"type": "select_card", "player": me, "card": card})
		elif BotController.wants_pit(state):
			s.submit({"type": "select_pit", "player": me, "on": true})
		else:
			s.submit({"type": "roll", "player": me})
	else:
		s.submit({"type": "move", "player": me, "steps": BotController.choose_steps(state)})
