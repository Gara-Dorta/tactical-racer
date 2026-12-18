#!/usr/bin/env python3
"""Tactical Racer server: passes messages between the players of online races.

Each race is a room with a short code. The player who hosts it is peer 1; players who join
with the code get 2, 3, ... The server never reads the game's messages: it only forwards them,
from the host to one or all of the others, and from the others to the host. It keeps nothing
on disk and logs no names or game data.

The connection is encrypted (wss://) with a self-signed certificate the server makes the first
time it starts and keeps in its data folder. It has no domain name to get a real one for, so the
game trusts the certificate it sees on its first connection to an address and, from then on,
only that one (the server sends it as the first message for this).

Protocol: one JSON object per WebSocket text message, with an "op".
  client to server
    {"op": "host"}                          open a room (first message only)
    {"op": "join", "room": "K7QM"}          join one (first message only)
    {"op": "send", "to": n, "data": {...}}  the host sends to peer n, or 0 for everyone;
                                            the others always send to the host ("to" ignored)
  server to client
    {"op": "cert", "pem": "-----BEGIN CERTIFICATE-----..."}   first, on connecting
    {"op": "hosted", "room": "K7QM", "peer": 1}
    {"op": "joined", "room": "K7QM", "peer": n}
    {"op": "peer_joined", "peer": n}  /  {"op": "peer_left", "peer": n}   (to the host)
    {"op": "msg", "from": n, "data": {...}}
    {"op": "error", "reason": "..."}        then the server closes the connection, except "rate"
    {"op": "closed", "reason": "host_left"} the room is gone
  When the server closes a connection, the close frame carries the same reason with code 4000
  (some clients drop a message that arrives together with the close).

Run: python3 server.py [--host 0.0.0.0] [--port 8765] [--data DIR]
  (or the SERVER_HOST / SERVER_PORT / SERVER_DATA variables; the data folder, ./data by default,
  holds the certificate and its key; it needs openssl the first time)
"""

import argparse
import asyncio
import json
import logging
import os
import secrets
import ssl
import subprocess
import time

from websockets.asyncio.server import serve
from websockets.exceptions import ConnectionClosed

# No 0/O or 1/I, so a code read out loud or typed from a chat message is not mistaken.
CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
CODE_LENGTH = 4
MAX_PEERS = 8  # Per room, the host included (a race has at most 8 seats).
MAX_ROOMS = 100
MAX_CONNECTIONS = 200
MAX_CONNECTIONS_PER_IP = 10
MAX_MESSAGE_BYTES = 256 * 1024
HELLO_TIMEOUT_S = 10  # To say host or join after connecting.
ROOM_LIFETIME_S = 12 * 3600
# Messages per connection: a bucket of RATE_BURST refilled at RATE_PER_S.
RATE_PER_S = 20.0
RATE_BURST = 100.0
# Wrong room codes allowed per address per minute, so codes cannot be guessed.
MAX_BAD_JOINS_PER_MIN = 10
# The close code when the server ends a connection, with the reason as the close reason.
CLOSE_CODE = 4000
# The name in the certificate; the game checks for it instead of an address.
CERT_NAME = "tactical-racer-server"
CERT_DAYS = 10000

log = logging.getLogger("server")


class Room:
    def __init__(self, code, host):
        self.code = code
        self.peers = {1: host}
        self.next_peer = 2
        self.created = time.monotonic()


class Server:
    def __init__(self, cert_pem=""):
        self.cert_pem = cert_pem
        self.rooms = {}
        self.connections = 0
        self.per_ip = {}
        self.bad_joins = {}  # address -> times of recent wrong codes

    def new_code(self):
        while True:
            code = "".join(secrets.choice(CODE_ALPHABET) for _ in range(CODE_LENGTH))
            if code not in self.rooms:
                return code

    def bad_join(self, ip):
        now = time.monotonic()
        recent = [t for t in self.bad_joins.get(ip, []) if now - t < 60]
        recent.append(now)
        self.bad_joins[ip] = recent

    def too_many_bad_joins(self, ip):
        now = time.monotonic()
        return len([t for t in self.bad_joins.get(ip, []) if now - t < 60]) >= MAX_BAD_JOINS_PER_MIN

    async def handle(self, ws):
        ip = ws.remote_address[0] if ws.remote_address else "?"
        if self.connections >= MAX_CONNECTIONS or self.per_ip.get(ip, 0) >= MAX_CONNECTIONS_PER_IP:
            await refuse(ws, "server_full")
            return
        self.connections += 1
        self.per_ip[ip] = self.per_ip.get(ip, 0) + 1
        try:
            if self.cert_pem:
                await send(ws, {"op": "cert", "pem": self.cert_pem})
            await self.serve_client(ws, ip)
        except ConnectionClosed:
            pass
        finally:
            self.connections -= 1
            self.per_ip[ip] -= 1
            if self.per_ip[ip] == 0:
                del self.per_ip[ip]

    async def serve_client(self, ws, ip):
        try:
            first = parse(await asyncio.wait_for(ws.recv(), HELLO_TIMEOUT_S))
        except (asyncio.TimeoutError, ValueError):
            await refuse(ws, "bad_request")
            return
        op = first.get("op")
        if op == "host":
            if len(self.rooms) >= MAX_ROOMS:
                await refuse(ws, "server_full")
                return
            room = Room(self.new_code(), ws)
            self.rooms[room.code] = room
            peer = 1
            log.info("room opened (%d open)", len(self.rooms))
            await send(ws, {"op": "hosted", "room": room.code, "peer": 1})
        elif op == "join":
            if self.too_many_bad_joins(ip):
                await refuse(ws, "rate")
                return
            room = self.rooms.get(str(first.get("room", "")).strip().upper())
            if room is None:
                self.bad_join(ip)
                await refuse(ws, "no_room")
                return
            if len(room.peers) >= MAX_PEERS:
                await refuse(ws, "room_full")
                return
            peer = room.next_peer
            room.next_peer += 1
            room.peers[peer] = ws
            await send(ws, {"op": "joined", "room": room.code, "peer": peer})
            await send(room.peers[1], {"op": "peer_joined", "peer": peer})
        else:
            await refuse(ws, "bad_request")
            return
        try:
            await self.forward(ws, room, peer)
        finally:
            await self.leave(room, peer)

    async def forward(self, ws, room, peer):
        tokens = RATE_BURST
        last = time.monotonic()
        async for text in ws:
            now = time.monotonic()
            if now - room.created > ROOM_LIFETIME_S:
                return
            tokens = min(RATE_BURST, tokens + (now - last) * RATE_PER_S)
            last = now
            if tokens < 1:
                await send(ws, {"op": "error", "reason": "rate"})
                continue
            tokens -= 1
            try:
                message = parse(text)
            except ValueError:
                continue
            if message.get("op") != "send" or "data" not in message:
                continue
            out = {"op": "msg", "from": peer, "data": message["data"]}
            if peer == 1:
                to = message.get("to", 0)
                if not isinstance(to, int):
                    continue
                targets = [p for p in room.peers if p != 1] if to == 0 else [to]
            else:
                targets = [1]
            for target in targets:
                other = room.peers.get(target)
                if other is not None:
                    await send(other, out)

    async def leave(self, room, peer):
        room.peers.pop(peer, None)
        if peer == 1:
            self.rooms.pop(room.code, None)
            log.info("room closed (%d open)", len(self.rooms))
            for other in list(room.peers.values()):
                await send(other, {"op": "closed", "reason": "host_left"})
                await other.close(CLOSE_CODE, "host_left")
            room.peers.clear()
        elif 1 in room.peers:
            await send(room.peers[1], {"op": "peer_left", "peer": peer})


def parse(text):
    if not isinstance(text, str):
        raise ValueError("not text")
    message = json.loads(text)
    if not isinstance(message, dict):
        raise ValueError("not an object")
    return message


async def send(ws, message):
    try:
        await ws.send(json.dumps(message, separators=(",", ":")))
    except ConnectionClosed:
        pass


async def refuse(ws, reason):
    await send(ws, {"op": "error", "reason": reason})
    await ws.close(CLOSE_CODE, reason)


def ensure_certificate(data_dir):
    """The paths of the certificate and key in `data_dir`, made with openssl if missing."""
    os.makedirs(data_dir, exist_ok=True)
    cert = os.path.join(data_dir, "cert.pem")
    key = os.path.join(data_dir, "key.pem")
    if not (os.path.exists(cert) and os.path.exists(key)):
        subprocess.run(
            ["openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1",
             "-nodes", "-days", str(CERT_DAYS), "-subj", "/CN=" + CERT_NAME,
             "-addext", "subjectAltName=DNS:" + CERT_NAME, "-keyout", key, "-out", cert],
            check=True, capture_output=True)
        os.chmod(key, 0o600)
        log.info("made a new certificate in %s", data_dir)
    return cert, key


async def run(host, port, data_dir, ready=None):
    cert, key = ensure_certificate(data_dir)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(cert, key)
    with open(cert, encoding="ascii") as f:
        rooms = Server(f.read())
    async with serve(rooms.handle, host, port, ssl=context, max_size=MAX_MESSAGE_BYTES,
                     ping_interval=20, ping_timeout=20) as listening:
        if ready is not None:
            ready.set_result(listening)
        log.info("listening on %s:%d", host, port)
        await asyncio.get_running_loop().create_future()


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--host", default=os.environ.get("SERVER_HOST", "0.0.0.0"))
    parser.add_argument("--port", type=int, default=int(os.environ.get("SERVER_PORT", "8765")))
    parser.add_argument("--data", default=os.environ.get("SERVER_DATA", "data"))
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s")
    # No per-connection lines, nor tracebacks for port scanners that do not speak WebSocket.
    logging.getLogger("websockets").setLevel(logging.CRITICAL)
    try:
        asyncio.run(run(args.host, args.port, args.data))
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
