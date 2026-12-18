"""Tests of asking game servers, against small stand-ins on this machine:

    docker run --rm -v ./workflows:/t -w /t miscord-workflows:local python -m unittest test_gameservers
"""

import asyncio
import json
import os
import socket
import struct
import unittest
from datetime import datetime, timezone
from unittest import mock

os.environ.setdefault("MISCORD_DOMAIN", "example.org")
os.environ.setdefault("WORKFLOWS_AS_TOKEN", "x")
os.environ.setdefault("WORKFLOWS_HS_TOKEN", "y")

import gameservers  # noqa: E402
from gameservers import Refused, a2s_status, card, changed, motd_text, split_address  # noqa: E402
from test_workflows import FakeHomeserver, SERVER  # noqa: E402
from workflows import parse, tick  # noqa: E402


def a2s_answer(name="My server", map_name="de_dust2", players=12, most=20, bots=2) -> bytes:
    return (
        b"\xff\xff\xff\xffI\x11"
        + name.encode() + b"\x00" + map_name.encode() + b"\x00" + b"csgo\x00" + b"Counter-Strike\x00"
        + struct.pack("<H", 730) + bytes([players, most, bots]) + b"dl\x00\x01"
    )


async def minecraft_server(status: dict):
    """A Minecraft server that answers the status ping; its port."""

    async def answer(reader, writer):
        def varint(n):
            out = bytearray()
            while True:
                b, n = n & 0x7F, n >> 7
                out.append(b | (0x80 if n else 0))
                if not n:
                    return bytes(out)

        await reader.read(1024)
        data = json.dumps(status).encode()
        body = varint(0) + varint(len(data)) + data
        writer.write(varint(len(body)) + body)
        await writer.drain()
        writer.close()

    server = await asyncio.start_server(answer, "127.0.0.1", 0)
    return server, server.sockets[0].getsockname()[1]


class SourceServer(asyncio.DatagramProtocol):
    """A Steam server that asks for its challenge first, as newer ones do."""

    def connection_made(self, transport):
        self.transport = transport

    def datagram_received(self, data, addr):
        if data == gameservers.A2S_INFO:
            self.transport.sendto(b"\xff\xff\xff\xffA" + b"CHAL", addr)
        elif data == gameservers.A2S_INFO + b"CHAL":
            self.transport.sendto(a2s_answer(), addr)


async def local(host, port, kind):
    return "127.0.0.1"


class Reading(unittest.TestCase):
    def test_addresses(self):
        self.assertEqual(split_address("mc.example.org", "minecraft"), ("mc.example.org", 25565))
        self.assertEqual(split_address("203.0.113.5:27016", "source"), ("203.0.113.5", 27016))
        self.assertEqual(split_address("[2001:db8::1]:25566", "minecraft"), ("2001:db8::1", 25566))
        with self.assertRaises(Refused):
            split_address("x.org:0", "minecraft")

    def test_a2s_counts_people_not_bots(self):
        status = a2s_status(a2s_answer())
        self.assertEqual((status["players"], status["max"], status["map"]), (10, 20, "de_dust2"))
        self.assertEqual(status["motd"], "My server")
        with self.assertRaises(ValueError):
            a2s_status(b"\xff\xff\xff\xffX")

    def test_minecraft_descriptions_without_their_colours(self):
        self.assertEqual(motd_text("§aWelcome §lhome"), "Welcome home")
        self.assertEqual(motd_text({"text": "A ", "extra": [{"text": "Survival"}, " world"]}), "A Survival world")

    def test_the_card_says_it_in_text_and_for_miscord(self):
        up = card("Survival", "minecraft", "mc.example.org", {"up": True, "players": 3, "max": 20}, 1000)
        self.assertEqual(up["body"], "🟢 Survival: 3/20 playing\nmc.example.org")
        self.assertIn("<b>Survival</b>", up["formatted_body"])
        self.assertEqual(up["com.miscord.game_server"]["since"], 1_000_000)
        self.assertEqual(up["m.mentions"], {}, "pings nobody")
        down = card("<b>x</b>", "source", "203.0.113.5", {"up": False})
        self.assertTrue(down["body"].startswith("🔴"))
        self.assertNotIn("<b>x</b>", down["formatted_body"], "a name isn't markup")
        self.assertTrue(changed({"up": True, "players": 3}, {"up": True, "players": 4}))
        self.assertFalse(changed({"up": False}, {"up": False}))


class Asking(unittest.IsolatedAsyncioTestCase):
    async def test_private_addresses_are_never_asked(self):
        for host in ("127.0.0.1", "10.0.0.5", "192.168.1.2", "169.254.169.254", "::1", "localhost", "postgres"):
            with self.assertRaises(Refused, msg=host):
                await gameservers.ask("minecraft", host)

    async def test_a_minecraft_server_is_asked(self):
        server, port = await minecraft_server(
            {"players": {"online": 4, "max": 30}, "description": {"text": "§6Hi"}, "version": {"name": "1.21.4"}}
        )
        async with server:
            with mock.patch.object(gameservers, "public_ip", local):
                status = await gameservers.ask("minecraft", f"mc.example.org:{port}")
        self.assertEqual(status, {"up": True, "players": 4, "max": 30, "motd": "Hi", "version": "1.21.4", "map": ""})

    async def test_a_steam_server_is_asked_with_its_challenge(self):
        loop = asyncio.get_running_loop()
        transport, _ = await loop.create_datagram_endpoint(SourceServer, local_addr=("127.0.0.1", 0))
        port = transport.get_extra_info("sockname")[1]
        try:
            with mock.patch.object(gameservers, "public_ip", local):
                status = await gameservers.ask("source", f"cs.example.org:{port}")
        finally:
            transport.close()
        self.assertTrue(status["up"])
        self.assertEqual(status["players"], 10)

    async def test_a_server_that_doesnt_answer_is_down(self):
        sock = socket.socket()
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
        sock.close()
        with mock.patch.object(gameservers, "public_ip", local):
            self.assertEqual(await gameservers.ask("minecraft", f"x.example.org:{port}"), {"up": False})


SURVIVAL = {
    "id": "g1",
    "name": "Survival",
    "enabled": True,
    "when": {"type": "gameserver", "game": "minecraft", "address": "mc.example.org", "name": "Survival"},
    "then": {"type": "post", "room": "!status:example.org", "text": ""},
}


class Cards(unittest.TestCase):
    def test_parsed_only_with_a_game_and_address(self):
        broken = SURVIVAL | {"id": "g2", "when": {"type": "gameserver", "game": "doom", "address": "x"}}
        self.assertEqual([w["id"] for w in parse({"workflows": [SURVIVAL, broken]})], ["g1"])

    def test_posted_and_pinned_then_edited_only_when_it_changes(self):
        hs = FakeHomeserver([SURVIVAL])
        answers = iter([
            {"up": True, "players": 2, "max": 20},
            {"up": True, "players": 2, "max": 20},
            {"up": False},
        ])

        async def ask(game, address):
            self.assertEqual((game, address), ("minecraft", "mc.example.org"))
            return next(answers)

        now = datetime(2026, 12, 18, 12, tzinfo=timezone.utc)
        with mock.patch.object(gameservers, "ask", ask), mock.patch("workflows.GAME_EVERY", 0):
            asyncio.run(tick(hs, now))
            self.assertEqual(len(hs.sent), 1)
            room, first = hs.sent[0]
            self.assertEqual(room, "!status:example.org")
            self.assertEqual(first["com.miscord.game_server"]["players"], 2)
            self.assertIn(("PUT", "/rooms/%21status%3Aexample.org/state/m.room.pinned_events/"), hs.calls)
            asyncio.run(tick(hs, now))
            self.assertEqual(len(hs.sent), 1, "nothing changed, nothing sent")
            asyncio.run(tick(hs, now))
            self.assertEqual(len(hs.sent), 2)
            edit = hs.sent[1][1]
            self.assertEqual(edit["m.relates_to"], {"rel_type": "m.replace", "event_id": "$sent1"})
            self.assertFalse(edit["m.new_content"]["com.miscord.game_server"]["up"])
        self.assertEqual(hs.kept["games"][f"{SERVER}|g1"]["event"], "$sent1")

    def test_asked_once_a_minute(self):
        hs = FakeHomeserver([SURVIVAL])
        asked = []

        async def ask(game, address):
            asked.append(address)
            return {"up": True, "players": 1, "max": 5}

        now = datetime(2026, 12, 18, 12, tzinfo=timezone.utc)
        with mock.patch.object(gameservers, "ask", ask):
            asyncio.run(tick(hs, now))
            asyncio.run(tick(hs, now))
        self.assertEqual(len(asked), 1)


if __name__ == "__main__":
    unittest.main()
