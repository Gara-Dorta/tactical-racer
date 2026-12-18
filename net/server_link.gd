class_name ServerLink
extends Node
## This computer's connection to the server (server/server.py), which passes messages
## between the players of an online race. host() opens a room and gets its code; join() enters
## one. Then send() delivers game messages (JSON-safe Dictionaries) and `message` brings them in.
## Peer 1 is the host; the others get 2, 3...

## The room is open: share `room`. This computer is `peer` (1).
signal hosted(room: String, peer: int)
signal joined(room: String, peer: int)
## To the host: a player came in, or left.
signal peer_joined(peer: int)
signal peer_left(peer: int)
signal message(from: int, data: Dictionary)
## The link is gone: `reason` is a server error ("no_room", "room_full", "server_full", "rate",
## "bad_request"), "host_left", "unreachable" (no server at that address), "timeout" or "lost".
signal closed(reason: String)

const CONNECT_TIMEOUT_S := 8.0
## Big enough for a race snapshot.
const BUFFER_BYTES := 1 << 20
## The server closes with this code and the reason (see "closed") when it ends a connection.
const SERVER_CLOSE_CODE := 4000

var room := ""
var peer := 0
var _socket: WebSocketPeer
## The first message once connected: {"op": "host"} or {"op": "join", ...}.
var _hello := {}
var _opened := false
var _connecting_for := 0.0


## "ws://ip:port" from what the player typed ("1.2.3.4:8765", or a full ws:// address), or "" when
## it is not an address.
static func url_of(address: String) -> String:
	var text := address.strip_edges()
	if text.is_empty():
		return ""
	if not text.begins_with("ws://") and not text.begins_with("wss://"):
		text = "ws://" + text
	var rest := text.split("://", true, 1)[1]
	var colon := rest.rfind(":")
	if colon <= 0 or not rest.substr(colon + 1).is_valid_int():
		return ""
	var port := rest.substr(colon + 1).to_int()
	return text if port > 0 and port < 65536 else ""


## Opens a room on the server at `address`.
func host(address: String) -> void:
	_open(address, {"op": "host"})


## Joins room `code` on the server at `address`.
func join(address: String, code: String) -> void:
	_open(address, {"op": "join", "room": code.strip_edges().to_upper()})


func is_open() -> bool:
	return _socket != null and _opened and peer > 0


## Sends `data` to peer `to` (the host: any peer, or 0 for all; the others: always the host).
func send(to: int, data: Dictionary) -> void:
	if is_open():
		_socket.send_text(JSON.stringify({"op": "send", "to": to, "data": data}))


## Leaves the room (as host, this closes it for everyone).
func close() -> void:
	if _socket:
		_socket.close()
	_socket = null
	_opened = false
	peer = 0
	room = ""
	set_process(false)


func _open(address: String, hello: Dictionary) -> void:
	close()
	var url := url_of(address)
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = BUFFER_BYTES
	_socket.outbound_buffer_size = BUFFER_BYTES
	_hello = hello
	_connecting_for = 0.0
	if url.is_empty() or _socket.connect_to_url(url) != OK:
		_fail.call_deferred("unreachable")
		return
	set_process(true)


func _init() -> void:
	set_process(false)


func _process(delta: float) -> void:
	if _socket == null:
		return
	_socket.poll()
	var state := _socket.get_ready_state()
	# Read what arrived even when closing: a server error comes just before it closes.
	while _socket and state != WebSocketPeer.STATE_CONNECTING and _socket.get_available_packet_count() > 0:
		_receive(_socket.get_packet().get_string_from_utf8())
	if _socket == null:
		return
	match state:
		WebSocketPeer.STATE_CONNECTING:
			_connecting_for += delta
			if _connecting_for > CONNECT_TIMEOUT_S:
				_fail("timeout")
		WebSocketPeer.STATE_OPEN:
			if not _opened:
				_opened = true
				_socket.send_text(JSON.stringify(_hello))
		WebSocketPeer.STATE_CLOSED:
			if _socket.get_close_code() == SERVER_CLOSE_CODE and not _socket.get_close_reason().is_empty():
				_fail(_socket.get_close_reason())
			else:
				_fail("lost" if _opened else "unreachable")


func _receive(text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return
	var data: Dictionary = parsed
	match str(data.get("op", "")):
		"hosted", "joined":
			room = str(data.get("room", ""))
			peer = int(data.get("peer", 0))
			(hosted if data["op"] == "hosted" else joined).emit(room, peer)
		"peer_joined":
			peer_joined.emit(int(data.get("peer", 0)))
		"peer_left":
			peer_left.emit(int(data.get("peer", 0)))
		"msg":
			if data.get("data") is Dictionary:
				message.emit(int(data.get("from", 0)), data["data"])
		"error":
			if str(data.get("reason", "")) != "rate":
				_fail(str(data.get("reason", "")))
		"closed":
			_fail(str(data.get("reason", "host_left")))


func _fail(reason: String) -> void:
	if _socket == null:
		return
	close()
	closed.emit(reason)
