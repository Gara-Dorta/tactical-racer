class_name OnlineGame
extends Node
## This computer's part in an online game, for the race scene and the menus: its connection to
## the server (ServerLink) and its role, hosting (OnlineHost) or joined (OnlineClient).

## Hosting: the room is open, under `code`.
signal room_opened(code: String)
## Joined: the host welcomed this computer into room `code`.
signal room_joined(code: String)
## Who is in the room or the host's setup changed: see players and lobby_setup.
signal lobby_changed
## Joined: a race began on the host (or a fresh copy replaced this one).
signal race_started(session: ClientSession, resume: bool)
## The race's seats changed: a player left and a bot took their car, or they came back.
signal seats_changed
## Joined: the host left the race for the setup screen.
signal race_stopped
## Hosting: a player changed their name or asked for a livery (see OnlineHost.player_updated).
signal player_updated(peer: int, player_name: String, livery: int)
## Hosting: player `peer` left the room.
signal player_left(peer: int)
## The game is over for this computer: `reason` says why (see ServerLink.closed, plus
## "version" when the host runs another version and "map" when it races on an unknown circuit).
signal ended(reason: String)

enum Role { NONE, HOST, CLIENT }

var role := Role.NONE
var link: ServerLink
var host: OnlineHost
var client: OnlineClient
## The room's code, once open or joined.
var code := ""
## The name to say hello with, once joined.
var _join_name := ""
## Made up once per run: a player who rejoins with it gets their cars back (see OnlineHost).
var _token := "%08x%08x" % [randi(), randi()]


func _ready() -> void:
	link = ServerLink.new()
	link.name = "ServerLink"
	add_child(link)
	link.hosted.connect(_on_hosted)
	link.joined.connect(_on_joined)
	link.peer_left.connect(_on_peer_left)
	link.message.connect(_on_message)
	link.closed.connect(_end)


func is_host() -> bool:
	return role == Role.HOST


func is_client() -> bool:
	return role == Role.CLIENT


## Opens a room on the server at `address`; the other players join with its code.
func host_game(address: String, player_name: String) -> void:
	leave()
	role = Role.HOST
	host = OnlineHost.new()
	host.host_name = OnlineHost.clean_name(player_name, 1)
	host.send = link.send
	host.players_changed.connect(lobby_changed.emit)
	host.player_updated.connect(player_updated.emit)
	host.seats_reclaimed.connect(func(_peer: int) -> void: seats_changed.emit())
	link.host(address)


## Joins room `room_code` on the server at `address` as `player_name`.
func join_game(address: String, room_code: String, player_name: String) -> void:
	leave()
	role = Role.CLIENT
	client = OnlineClient.new()
	client.send = _send_to_host
	client.welcomed.connect(func(_peer: int) -> void: room_joined.emit(code))
	client.refused.connect(func(reason: String, _version: String) -> void: _end(reason))
	client.race_started.connect(race_started.emit)
	client.lobby_changed.connect(func(_lobby: Dictionary) -> void: lobby_changed.emit())
	client.seats_changed.connect(seats_changed.emit)
	client.race_stopped.connect(race_stopped.emit)
	_join_name = player_name
	link.join(address, room_code)


## Leaves the room, closing it for everyone when hosting. Emits nothing.
func leave() -> void:
	if host:
		host.end_race()
	link.close()
	role = Role.NONE
	host = null
	client = null
	code = ""


## Everyone in the room, the host first: [{"peer", "name"}].
func players() -> Array:
	if host:
		return host.players()
	return client.lobby.get("players", []) if client else []


## The host's setup screen (see OnlineHost.setup; empty when not known yet).
func lobby_setup() -> Dictionary:
	if host:
		return host.setup
	return client.lobby.get("setup", {}) if client else {}


## The circuit the host has picked ("" when not known yet).
func lobby_map() -> String:
	return str(lobby_setup().get("config", {}).get("map_path", ""))


func _send_to_host(data: Dictionary) -> void:
	link.send(1, data)


func _on_hosted(room: String, _peer: int) -> void:
	code = room
	room_opened.emit(room)


func _on_joined(room: String, _peer: int) -> void:
	code = room
	client.peer = link.peer
	client.hello(_join_name, _token)


func _on_peer_left(peer: int) -> void:
	if host:
		host.peer_left(peer)
		player_left.emit(peer)


func _on_message(from: int, data: Dictionary) -> void:
	if host:
		host.receive(from, data)
	elif client and from == 1:
		client.receive(data)


func _end(reason: String) -> void:
	if role == Role.NONE:
		return
	leave()
	ended.emit(reason)
