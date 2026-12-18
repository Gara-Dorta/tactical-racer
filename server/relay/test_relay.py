"""Tests for the relay: python3 -m unittest server/relay/test_relay.py (needs websockets)."""

import asyncio
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import relay  # noqa: E402
from websockets.asyncio.client import connect  # noqa: E402


class RelayTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        ready = asyncio.get_running_loop().create_future()
        self.task = asyncio.create_task(relay.run("127.0.0.1", 0, ready))
        server = await ready
        self.url = "ws://127.0.0.1:%d" % server.sockets[0].getsockname()[1]
        self.open = []

    async def asyncTearDown(self):
        for ws in self.open:
            await ws.close()
        self.task.cancel()

    async def client(self, first):
        ws = await connect(self.url)
        self.open.append(ws)
        await ws.send(json.dumps(first))
        return ws, await self.recv(ws)

    async def recv(self, ws):
        return json.loads(await asyncio.wait_for(ws.recv(), 2))

    async def test_host_and_join(self):
        host, hosted = await self.client({"op": "host"})
        self.assertEqual(hosted["op"], "hosted")
        self.assertEqual(hosted["peer"], 1)
        self.assertEqual(len(hosted["room"]), relay.CODE_LENGTH)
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

    async def test_wrong_code(self):
        _, reply = await self.client({"op": "join", "room": "ZZZZ"})
        self.assertEqual(reply, {"op": "error", "reason": "no_room"})

    async def test_bad_first_message(self):
        _, reply = await self.client({"op": "send", "data": {}})
        self.assertEqual(reply, {"op": "error", "reason": "bad_request"})

    async def test_room_full(self):
        _, hosted = await self.client({"op": "host"})
        for _ in range(relay.MAX_PEERS - 1):
            _, joined = await self.client({"op": "join", "room": hosted["room"]})
            self.assertEqual(joined["op"], "joined")
        _, reply = await self.client({"op": "join", "room": hosted["room"]})
        self.assertEqual(reply, {"op": "error", "reason": "room_full"})

    async def test_code_guessing_is_limited(self):
        for _ in range(relay.MAX_BAD_JOINS_PER_MIN):
            await self.client({"op": "join", "room": "ZZZZ"})
        _, hosted = await self.client({"op": "host"})
        _, reply = await self.client({"op": "join", "room": hosted["room"]})
        self.assertEqual(reply, {"op": "error", "reason": "rate"})


if __name__ == "__main__":
    unittest.main()
