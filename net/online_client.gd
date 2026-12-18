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

## Delivers a message to the host: send.call(data).
var send: Callable
## This computer's number on the relay (the host's welcome confirms it).
var peer := 0
var session: ClientSession
## Waiting for the snapshot asked for after falling out of step: actions until then are ignored.
var _resyncing := false


func hello() -> void:
	send.call({"t": "hello", "version": OnlineHost.game_version()})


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
