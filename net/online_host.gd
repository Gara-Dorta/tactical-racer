class_name OnlineHost
extends RefCounted
## The host's side of an online race. It runs the real RaceSession and keeps the clients' copies
## (ClientSession) in step: it sends each a snapshot when a race starts or when it joins late
## or falls out of step, then every accepted action. Actions from players at other computers
## arrive here, are checked (their seat, their turn, a known kind of action) and submitted.
##
## It does not know how messages travel: `send` delivers them (through the relay, or straight
## to a ClientSession's OnlineClient in tests). Messages are JSON-safe Dictionaries with a "t":
##   client to host:
##     {"t": "hello", "version": game version}   first, on joining
##     {"t": "act", "action": {...}}             an action for one of the client's seats
##     {"t": "resync"}                           the client's copy is out of step
##   host to client:
##     {"t": "welcome", "peer": n} or {"t": "refused", "reason": "version", "version": host's}
##     {"t": "start", "config": RaceConfig.to_dict(), "state": GameState.to_dict(),
##      "seq": actions so far, "resume": bool}   false only for a race about to start
##     {"t": "act", "seq": n, "action": {...}, "hash": state hash after it}
##     {"t": "refused_act"}                      the client's last action was not accepted

## Delivers a message: send.call(peer, data), peer 0 for every client.
var send: Callable
var session: RaceSession
## Clients that said hello with the right version.
var peers: Array[int] = []


static func game_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## Hands a race to the clients. Call it before session.start() for a new race (`fresh`), or
## before resume() for a loaded one.
func begin_race(p_session: RaceSession, fresh := true) -> void:
	end_race()
	session = p_session
	session.action_accepted.connect(_on_accepted)
	for peer in peers:
		_send_start(peer, not fresh)


func end_race() -> void:
	if session and session.action_accepted.is_connected(_on_accepted):
		session.action_accepted.disconnect(_on_accepted)
	session = null


func peer_left(peer: int) -> void:
	peers.erase(peer)


## A message from client `from`.
func receive(from: int, data: Dictionary) -> void:
	match str(data.get("t", "")):
		"hello":
			if str(data.get("version", "")) != game_version():
				send.call(from, {"t": "refused", "reason": "version", "version": game_version()})
				return
			if not peers.has(from):
				peers.append(from)
			send.call(from, {"t": "welcome", "peer": from})
			if session:
				_send_start(from, true)
		"act":
			if peers.has(from) and not _submit_for(from, data.get("action")):
				send.call(from, {"t": "refused_act"})
		"resync":
			if peers.has(from) and session:
				_send_start(from, true)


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
