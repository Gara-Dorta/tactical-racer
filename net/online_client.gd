class_name OnlineClient
extends RefCounted
## A client's side of an online race (see OnlineHost for the messages). It builds a
## ClientSession from the host's snapshot and feeds it the host's actions; when the copy falls
## out of step it asks for a fresh snapshot.

signal welcomed(peer: int)
## The host turned this computer away: `reason` "version" (its game version is `host_version`)
## or "map" (the race is on a circuit this computer does not have).
signal refused(reason: String, host_version: String)
## A race began, or a fresh snapshot replaced the copy: show `session`, then call its start()
## (when `resume` is false) or resume().
signal race_started(session: ClientSession, resume: bool)
## Who is in the room and the host's setup screen: see lobby.
signal lobby_changed(lobby: Dictionary)
## The race's seats changed (a player left and a bot drives their car now).
signal seats_changed
## The host left the race for the setup screen.
signal race_stopped

## Delivers a message to the host: send.call(data).
var send: Callable
## This computer's number on the server (the host's welcome confirms it).
var peer := 0
var session: ClientSession
## Waiting for the snapshot asked for after falling out of step: actions until then are ignored.
var _resyncing := false


## The last lobby the host sent: {"players": [{"peer", "name"}], "setup": see OnlineHost.setup}.
var lobby := {}


func hello(player_name := "", token := "") -> void:
	send.call({"t": "hello", "version": OnlineHost.game_version(), "name": player_name, "token": token})


## Asks the host to call this player `player_name`.
func change_name(player_name: String) -> void:
	send.call({"t": "me", "name": player_name})


## Asks the host to paint this player's car in RaceConfig.LIVERIES[livery].
func change_livery(livery: int) -> void:
	send.call({"t": "me", "livery": livery})


## A message from the host.
func receive(data: Dictionary) -> void:
	match str(data.get("t", "")):
		"welcome":
			peer = int(data.get("peer", 0))
			welcomed.emit(peer)
		"refused":
			refused.emit(str(data.get("reason", "")), str(data.get("version", "")))
		"start":
			_start(data)
		"act":
			if session == null or _resyncing:
				return
			var action: Variant = data.get("action")
			if not action is Dictionary \
					or not session.receive_action(int(data.get("seq", -1)), action, int(data.get("hash", 0))):
				_resyncing = true
				send.call({"t": "resync"})
		"lobby":
			var setup: Variant = data.get("setup")
			lobby = {"players": data.get("players", []) if data.get("players") is Array else [],
				"setup": setup if setup is Dictionary and setup.get("config") is Dictionary else {}}
			lobby_changed.emit(lobby)
		"seats":
			var seats: Variant = data.get("seats")
			if session and seats is Array and seats.size() == session.config.seats.size() \
					and seats.all(func(seat: Variant) -> bool: return seat is Dictionary):
				session.config.seats.clear()
				for i in seats.size():
					session.config.seats.append(RaceConfig._upgrade_seat(seats[i], i))
				session._create_controllers()
				seats_changed.emit()
		"race_stopped":
			if session:
				session = null
				race_stopped.emit()
		"refused_act":
			if session:
				session.action_refused()


func _start(data: Dictionary) -> void:
	var config := RaceConfig.from_dict(data.get("config", {}))
	var track := MapCatalog.find(config.map_path)
	if track == null or not data.get("state") is Dictionary:
		refused.emit("map", "")
		return
	_resyncing = false
	session = ClientSession.new(config, track, data["state"], peer, _send_action, int(data.get("seq", 0)))
	race_started.emit(session, bool(data.get("resume", false)))


func _send_action(action: Dictionary) -> void:
	send.call({"t": "act", "action": action})
