"""Tests for the server: python3 -m unittest server/test_server.py (needs websockets)."""

import asyncio
import importlib.util
import json
import os
import ssl
import tempfile
import unittest
from unittest import mock

from websockets.asyncio.client import connect
from websockets.exceptions import ConnectionClosed

# Loaded from its file: "server" is also the name of the folder it is in.
_spec = importlib.util.spec_from_file_location(
    "tactical_racer_server", os.path.join(os.path.dirname(os.path.abspath(__file__)), "server.py"))
server = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(server)


class ServerTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        sweeps = mock.patch.object(server, "SWEEP_EVERY_S", 0.05)
        sweeps.start()
        self.addCleanup(sweeps.stop)
        self.data = tempfile.TemporaryDirectory()
        ready = asyncio.get_running_loop().create_future()
        self.task = asyncio.create_task(server.run("127.0.0.1", 0, self.data.name, ready))
        listening = await ready
        self.url = "wss://127.0.0.1:%d" % listening.sockets[0].getsockname()[1]
        # Trusts the server's own certificate, under its name, as the game does after first use.
        self.tls = ssl.create_default_context(cafile=os.path.join(self.data.name, "cert.pem"))
        self.open = []

    async def asyncTearDown(self):
        for ws in self.open:
            await ws.close()
        self.task.cancel()
        self.data.cleanup()

    async def connect(self):
        ws = await connect(self.url, ssl=self.tls, server_hostname=server.CERT_NAME)
        self.open.append(ws)
        return ws

    async def client(self, first):
        ws = await self.connect()
        cert = await self.recv(ws)
        self.assertEqual(cert["op"], "cert")
        await ws.send(json.dumps(first))
        return ws, await self.recv(ws)

    async def recv(self, ws):
        return json.loads(await asyncio.wait_for(ws.recv(), 2))

    async def test_host_and_join(self):
        host, hosted = await self.client({"op": "host"})
        self.assertEqual(hosted["op"], "hosted")
        self.assertEqual(hosted["peer"], 1)
        self.assertEqual(len(hosted["room"]), server.CODE_LENGTH)
        guest, joined = await self.client({"op": "join", "room": hosted["room"].lower()})
        self.assertEqual(joined, {"op": "joined", "room": hosted["room"], "peer": 2})
        self.assertEqual(await self.recv(host), {"op": "peer_joined", "peer": 2})

        await guest.send(json.dumps({"op": "send", "to": 99, "data": {"t": "hello"}}))
        self.assertEqual(await self.recv(host), {"op": "msg", "from": 2, "data": {"t": "hello"}})

        other, _ = await self.client({"op": "join", "room": hosted["room"]})
        await self.recv(host)  # peer_joined 3
        await host.send(json.dumps({"op": "send", "to": 3, "data": {"x": 1}}))
        self.assertEqual(await self.recv(other), {"op": "msg", "from": 1, "data": {"x": 1}})
        await host.send(json.dumps({"op": "send", "to": 0, "data": {"all": True}}))
        self.assertEqual((await self.recv(guest))["data"], {"all": True})
        self.assertEqual((await self.recv(other))["data"], {"all": True})

        await other.close()
        self.assertEqual(await self.recv(host), {"op": "peer_left", "peer": 3})
        await host.close()
        self.assertEqual(await self.recv(guest), {"op": "closed", "reason": "host_left"})

    async def test_certificate(self):
        ws = await self.connect()
        cert = await self.recv(ws)
        with open(os.path.join(self.data.name, "cert.pem"), encoding="ascii") as f:
            self.assertEqual(cert, {"op": "cert", "pem": f.read()})
        with self.assertRaises(ssl.SSLCertVerificationError):
            await connect(self.url)  # Not a certificate any authority signed.

    async def test_wrong_code(self):
        _, reply = await self.client({"op": "join", "room": "ZZZZ"})
        self.assertEqual(reply, {"op": "error", "reason": "no_room"})

    async def test_bad_first_message(self):
        _, reply = await self.client({"op": "send", "data": {}})
        self.assertEqual(reply, {"op": "error", "reason": "bad_request"})

    async def test_room_full(self):
        _, hosted = await self.client({"op": "host"})
        for _ in range(server.MAX_PEERS - 1):
            _, joined = await self.client({"op": "join", "room": hosted["room"]})
            self.assertEqual(joined["op"], "joined")
        _, reply = await self.client({"op": "join", "room": hosted["room"]})
        self.assertEqual(reply, {"op": "error", "reason": "room_full"})

    async def test_code_guessing_is_limited(self):
        for _ in range(server.MAX_BAD_JOINS_PER_MIN):
            await self.client({"op": "join", "room": "ZZZZ"})
        _, hosted = await self.client({"op": "host"})
        _, reply = await self.client({"op": "join", "room": hosted["room"]})
        self.assertEqual(reply, {"op": "error", "reason": "rate"})

    async def assert_closed(self, ws, reason):
        self.assertEqual(await self.recv(ws), {"op": "closed", "reason": reason})
        with self.assertRaises(ConnectionClosed) as closed:
            await self.recv(ws)
        self.assertEqual((closed.exception.rcvd.code, closed.exception.rcvd.reason), (server.CLOSE_CODE, reason))

    async def test_host_leaving_closes_the_room(self):
        host, hosted = await self.client({"op": "host"})
        guest, _ = await self.client({"op": "join", "room": hosted["room"]})
        await host.close()
        await self.assert_closed(guest, "host_left")
        _, reply = await self.client({"op": "join", "room": hosted["room"]})
        self.assertEqual(reply["reason"], "no_room")

    async def test_idle_room_is_closed(self):
        with mock.patch.object(server, "ROOM_IDLE_S", 0.3), mock.patch.object(server, "MAX_ROOMS", 1):
            host, hosted = await self.client({"op": "host"})
            guest, _ = await self.client({"op": "join", "room": hosted["room"]})
            await self.recv(host)  # peer_joined
            _, reply = await self.client({"op": "host"})
            self.assertEqual(reply["reason"], "server_full")
            await self.assert_closed(host, "expired")
            await self.assert_closed(guest, "expired")
            _, reply = await self.client({"op": "host"})
            self.assertEqual(reply["op"], "hosted", "and its place is free again")

    async def test_room_in_use_stays_open(self):
        with mock.patch.object(server, "ROOM_IDLE_S", 0.5):
            host, hosted = await self.client({"op": "host"})
            guest, _ = await self.client({"op": "join", "room": hosted["room"]})
            await self.recv(host)  # peer_joined
            for i in range(10):  # A second in all, twice the idle limit.
                await asyncio.sleep(0.1)
                await guest.send(json.dumps({"op": "send", "data": i}))
                self.assertEqual((await self.recv(host))["data"], i)

    async def test_ignored_messages_do_not_keep_a_room_open(self):
        with mock.patch.object(server, "ROOM_IDLE_S", 0.3):
            host, _ = await self.client({"op": "host"})

            async def junk():
                while True:
                    await host.send("junk")
                    await asyncio.sleep(0.1)
            sending = asyncio.create_task(junk())
            await self.assert_closed(host, "expired")
            sending.cancel()
            await asyncio.gather(sending, return_exceptions=True)

    async def test_old_room_is_closed_even_in_silence(self):
        with mock.patch.object(server, "ROOM_LIFETIME_S", 0.3):
            host, _ = await self.client({"op": "host"})
            await self.assert_closed(host, "expired")

    async def test_message_size_is_limited(self):
        host, hosted = await self.client({"op": "host"})
        guest, _ = await self.client({"op": "join", "room": hosted["room"]})
        await self.recv(host)  # peer_joined
        snapshot = "x" * 20000  # Several times the biggest the game sends.
        await host.send(json.dumps({"op": "send", "to": 2, "data": snapshot}))
        self.assertEqual((await self.recv(guest))["data"], snapshot)
        await guest.send("x" * (server.MAX_MESSAGE_BYTES + 1))
        with self.assertRaises(ConnectionClosed) as closed:
            await self.recv(guest)
        self.assertEqual(closed.exception.rcvd.code, 1009)  # Message too big.
        self.assertEqual(await self.recv(host), {"op": "peer_left", "peer": 2}, "the room goes on without them")


if __name__ == "__main__":
    unittest.main()
