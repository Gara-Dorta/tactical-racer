class_name ServerLink
extends Node
## This computer's connection to the server (server/server.py), which passes messages
## between the players of an online race. host() opens a room and gets its code; join() enters
## one. Then send() delivers game messages (JSON-safe Dictionaries) and `message` brings them in.
## Peer 1 is the host; the others get 2, 3...
##
## The connection is encrypted (wss://). The server's certificate is self-signed (it has no
## domain name for a real one), so the game trusts the certificate it is sent on its first
## connection to an address, keeps it, and from then on accepts only that one: a server that
## answers at the same address with another certificate is refused ("changed"), which is the
## only time the player hears about certificates (see forget_server).

## The room is open: share `room`. This computer is `peer` (1).
signal hosted(room: String, peer: int)
signal joined(room: String, peer: int)
## To the host: a player came in, or left.
signal peer_joined(peer: int)
signal peer_left(peer: int)
signal message(from: int, data: Dictionary)
## The link is gone: `reason` is a server error ("no_room", "room_full", "server_full", "rate",
## "bad_request"), "host_left", "expired" (the room was unused or open too long), "unreachable"
## (no server at that address), "timeout", "lost" or "changed" (the server at that address is not
## the one this computer knew there).
signal closed(reason: String)

const CONNECT_TIMEOUT_S := 8.0
## Big enough for a race snapshot.
const BUFFER_BYTES := 1 << 20
## The server closes with this code and the reason (see "closed") when it ends a connection.
const SERVER_CLOSE_CODE := 4000
## The name in the server's certificate, checked instead of the address (server/server.py).
const CERT_NAME := "tactical-racer-server"

## The file the known servers' certificates are kept in (app/boot.gd sets it). Empty: only in
## memory, so tools and tests leave the player's file alone.
static var known_servers_path := ""
## Certificate (PEM) by server URL, as loaded from known_servers_path.
static var _known: Dictionary = {}
static var _known_loaded := false

var room := ""
var peer := 0
var _socket: WebSocketPeer
## The first message once connected: {"op": "host"} or {"op": "join", ...}.
var _hello := {}
var _opened := false
var _connecting_for := 0.0
var _url := ""
## No certificate was known for this server: the one it sends is kept.
var _first_use := false
## The known certificate was refused: connecting once more without checking, only to see
## whether the server now has another one ("changed") or is just not there.
var _probing := false


## "wss://ip:port" from what the player typed ("1.2.3.4:8765", or with ws:// or wss:// in
## front), or "" when it is not an address.
static func url_of(address: String) -> String:
	var text := address.strip_edges()
	for scheme in ["wss://", "ws://"]:
		text = text.trim_prefix(scheme)
	var colon := text.rfind(":")
	if colon <= 0 or not text.substr(colon + 1).is_valid_int():
		return ""
	var port := text.substr(colon + 1).to_int()
	return "wss://" + text if port > 0 and port < 65536 else ""


## The certificate (PEM) kept for the server at `address`, or "" for a server never seen.
static func known_certificate(address: String) -> String:
	_load_known()
	return str(_known.get(url_of(address), ""))


## Forgets the server at `address`: the next connection trusts whatever certificate it has.
## For when its owner reinstalled it and it made a new one.
static func forget_server(address: String) -> void:
	_load_known()
	_known.erase(url_of(address))
	_save_known()


static func _remember(url: String, pem: String) -> void:
	_load_known()
	_known[url] = pem
	_save_known()


static func _load_known() -> void:
	if _known_loaded:
		return
	_known_loaded = true
	var file := ConfigFile.new()
	if known_servers_path.is_empty() or file.load(known_servers_path) != OK or not file.has_section("servers"):
		return
	for url in file.get_section_keys("servers"):
		_known[url] = str(file.get_value("servers", url, ""))


static func _save_known() -> void:
	if known_servers_path.is_empty():
		return
	var file := ConfigFile.new()
	for url: String in _known:
		file.set_value("servers", url, _known[url])
	file.save(known_servers_path)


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
	_url = url_of(address)
	_hello = hello
	_probing = false
	_connect(known_certificate(address))


## Connects to _url trusting only certificate `pem`, or any when it is "".
func _connect(pem: String) -> void:
	var tls := TLSOptions.client_unsafe()
	var cert := X509Certificate.new()
	_first_use = pem.is_empty() or cert.load_from_string(pem) != OK
	if not _first_use:
		tls = TLSOptions.client(cert, CERT_NAME)
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = BUFFER_BYTES
	_socket.outbound_buffer_size = BUFFER_BYTES
	_opened = false
	_connecting_for = 0.0
	if _url.is_empty() or _socket.connect_to_url(_url, tls) != OK:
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
				# On first use the certificate has to come first (see _receive).
				if not _probing and not _first_use:
					_socket.send_text(JSON.stringify(_hello))
		WebSocketPeer.STATE_CLOSED:
			if _socket.get_close_code() == SERVER_CLOSE_CODE and not _socket.get_close_reason().is_empty():
				_fail(_socket.get_close_reason())
			elif not _opened and not _first_use and not _probing:
				# Refused with the known certificate: is it another server, or none at all?
				_probing = true
				_connect("")
			else:
				_fail("lost" if _opened else "unreachable")


func _receive(text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return
	var data: Dictionary = parsed
	match str(data.get("op", "")):
		"cert":
			var pem := str(data.get("pem", ""))
			if _probing:
				_fail("changed" if pem != str(_known.get(_url, "")) else "unreachable")
			elif _first_use and not pem.is_empty():
				_first_use = false
				_remember(_url, pem)
				# Only now: a refusal closes the connection, and messages that arrive together
				# with the close can be lost, the certificate too if it was still on its way.
				_opened = true  # So _process does not send it again.
				_socket.send_text(JSON.stringify(_hello))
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
