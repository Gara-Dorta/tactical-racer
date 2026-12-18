class_name OnlineHost
extends RefCounted
## The host's side of an online race. It runs the real RaceSession and keeps the clients' copies
## (ClientSession) in step: it sends each a snapshot when a race starts or when it joins late
## or falls out of step, then every accepted action. Actions from players at other computers
## arrive here, are checked (their seat, their turn, a known kind of action) and submitted.
##
## It does not know how messages travel: `send` delivers them (through the server, or straight
## to a ClientSession's OnlineClient in tests). Messages are JSON-safe Dictionaries with a "t":
##   client to host:
##     {"t": "hello", "version": game version, "name": player's name, "token": text}
##                                               first, on joining; the token, made up by the
##                                               client, gives back the cars of a player who
##                                               comes back after leaving a race
##     {"t": "act", "action": {...}}             an action for one of the client's seats
##     {"t": "resync"}                           the client's copy is out of step
##   host to client:
##     {"t": "welcome", "peer": n} or {"t": "refused", "reason": "version", "version": host's}
##     {"t": "lobby", "map": circuit path, "players": [{"peer", "name"}, ...]}   who is in the
##                                               room (the host first) and the circuit picked
##     {"t": "seats", "seats": [...]}            the race's seats changed (a player left and a
##                                               bot took over their car)
##     {"t": "start", "config": RaceConfig.to_dict(), "state": GameState.to_dict(),
##      "seq": actions so far, "resume": bool}   false only for a race about to start
##     {"t": "act", "seq": n, "action": {...}, "hash": state hash after it}
##     {"t": "refused_act"}                      the client's last action was not accepted
##     {"t": "race_stopped"}                     the host left the race for the setup screen

## Who is in the room changed (a player said hello or left).
signal players_changed
## Player `peer` came back to the race and drives their cars again (the host refreshes the screen).
signal seats_reclaimed(peer: int)

## Longest player name kept.
const MAX_NAME := 20

## Delivers a message: send.call(peer, data), peer 0 for every client.
var send: Callable
var session: RaceSession
## Clients that said hello with the right version, in the order they came.
var peers: Array[int] = []
## Each client's name, by peer.
var names := {}
## The host player's own name, shown to the others.
var host_name := ""
## The circuit picked in the lobby, shown to the clients.
var lobby_map := ""
## Each client's token (see hello), by peer, kept after they leave.
var tokens := {}


static func game_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## Hands a race to the clients. Call it before session.start() for a new race (`fresh`), or
## before resume() for a loaded one.
func begin_race(p_session: RaceSession, fresh := true) -> void:
	end_race()
	session = p_session
	session.online = true
	session.action_accepted.connect(_on_accepted)
	for peer in peers:
		_send_start(peer, not fresh)


## Stops sending the race (the host left it, or a new one begins). Tells the clients when `tell`.
func end_race(tell := false) -> void:
	if session and session.action_accepted.is_connected(_on_accepted):
		session.action_accepted.disconnect(_on_accepted)
	if session and tell:
		send.call(0, {"t": "race_stopped"})
	session = null


func peer_left(peer: int) -> void:
	if not peers.has(peer):
		return
	peers.erase(peer)
	names.erase(peer)
	players_changed.emit()
	send_lobby()


## Everyone in the room, the host first: [{"peer", "name"}].
func players() -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"peer": 1, "name": host_name}]
	for peer in peers:
		out.append({"peer": peer, "name": names[peer]})
	return out


## The name of peer `peer`, or "" when not in the room.
func name_of(peer: int) -> String:
	return host_name if peer == 1 else str(names.get(peer, ""))


## Tells peer `to` (0: everyone) who is in the room and which circuit is picked.
func send_lobby(to := 0) -> void:
	if to != 0 or not peers.is_empty():
		send.call(to, {"t": "lobby", "map": lobby_map, "players": players()})


## Tells the clients the race's seats changed (RaceConfig.seats).
func send_seats() -> void:
	if session:
		send.call(0, {"t": "seats", "seats": session.config.to_dict()["seats"]})


## A name to show for a player: what they sent, trimmed, or "Player n".
static func clean_name(value: Variant, peer: int) -> String:
	var text := str(value).strip_edges().left(MAX_NAME) if value is String else ""
	return text if not text.is_empty() else "Player %d" % peer


## A message from client `from`.
func receive(from: int, data: Dictionary) -> void:
	match str(data.get("t", "")):
		"hello":
			if str(data.get("version", "")) != game_version():
				send.call(from, {"t": "refused", "reason": "version", "version": game_version()})
				return
			if not peers.has(from):
				peers.append(from)
			names[from] = clean_name(data.get("name"), from)
			var token: Variant = data.get("token")
			if token is String and not token.is_empty():
				tokens[from] = token.left(64)
			send.call(from, {"t": "welcome", "peer": from})
			send_lobby()
			var reclaimed := _reclaim_seats(from)
			if session:
				_send_start(from, true)
			if reclaimed:
				send_seats()
				seats_reclaimed.emit(from)
			players_changed.emit()
		"act":
			if peers.has(from) and not _submit_for(from, data.get("action")):
				send.call(from, {"t": "refused_act"})
		"resync":
			if peers.has(from) and session:
				_send_start(from, true)


## Hands back to player `peer` the cars a bot took over when they left the race (seats marked
## "left" with their token). Returns whether there were any.
func _reclaim_seats(peer: int) -> bool:
	var token: String = tokens.get(peer, "")
	if session == null or token.is_empty():
		return false
	var found := false
	for i in session.config.seats.size():
		var seat: Dictionary = session.config.seats[i]
		if seat.get("left", "") != token:
			continue
		seat.erase("left")
		seat["controller"] = RaceConfig.CONTROLLER_REMOTE
		seat["peer"] = peer
		session.controllers[i].submit = Callable()  # The bot stops mid-thought.
		var remote := RemoteSeatController.new()
		remote.submit = session.submit
		session.controllers[i] = remote
		found = true
	return found


func _send_start(peer: int, resume: bool) -> void:
	send.call(peer, {"t": "start", "config": session.config.to_dict(), "state": session.state.to_dict(),
		"seq": session.action_log.size(), "resume": resume})


func _on_accepted(action: Dictionary, seq: int) -> void:
	send.call(0, {"t": "act", "seq": seq, "action": action, "hash": session.state_hash()})


## Submits `action` from client `from` if it is that client's turn. Returns whether it was accepted.
func _submit_for(from: int, action: Variant) -> bool:
	if session == null or not action is Dictionary:
		return false
	var current := session.state.current
	var seat: Dictionary = session.config.seats[current]
	if str(seat.get("controller", "")) != RaceConfig.CONTROLLER_REMOTE or int(seat.get("peer", 0)) != from:
		return false
	var clean := clean_action(action)
	if clean.is_empty() or clean["player"] != current:
		return false
	return session.submit(clean)


## `action` rebuilt from its known fields only, or empty when it is not a player's action. The
## session fills in a roll's dice itself.
static func clean_action(action: Dictionary) -> Dictionary:
	var fields := {"select_card": "card", "select_pit": "on", "roll": "", "move": "steps"}
	var type := str(action.get("type", ""))
	if not fields.has(type) or not _is_number(action.get("player")):
		return {}
	var clean := {"type": type, "player": int(action["player"])}
	var field: String = fields[type]
	if not field.is_empty():
		if not _is_number(action.get(field)):
			return {}
		clean[field] = bool(action[field]) if field == "on" else int(action[field])
	return clean


static func _is_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]
