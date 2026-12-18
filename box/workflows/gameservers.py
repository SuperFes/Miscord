"""Asking game servers how they are, for the Workflows bot's status cards:
Minecraft (Java edition's status ping) and Steam's A2S_INFO, which Valve's
games and most others hosted for Steam answer.

Addresses come from a server's admins, and anyone with an account on the box
can make a server, so only public addresses are asked: never this machine,
the box's own network, or anything else private, which would let the bot be
used to look around inside.
"""

import asyncio
import ipaddress
import json
import re
import socket
import struct
import time

TIMEOUT = 5.0
DEFAULT_PORTS = {"minecraft": 25565, "source": 27015}
# Minecraft's colour and style codes, left out of the text shown.
_CODES = re.compile("§.")


class Refused(Exception):
    """An address the bot won't ask."""


def split_address(address: str, game: str) -> tuple[str, int]:
    """`host` or `host:port` (`[v6]:port` for IPv6), with the game's usual
    port when there's none."""
    address = address.strip()
    if address.startswith("["):
        host, _, rest = address[1:].partition("]")
        port = rest[1:] if rest.startswith(":") else ""
    elif address.count(":") == 1:
        host, port = address.split(":")
    else:
        host, port = address, ""
    if not host:
        raise Refused("no host")
    try:
        number = int(port) if port else DEFAULT_PORTS[game]
    except ValueError:
        raise Refused("not a port") from None
    if not 0 < number < 65536:
        raise Refused("not a port")
    return host, number


async def public_ip(host: str, port: int, kind: socket.SocketKind) -> str:
    """The address to ask, resolved: refused unless it's public."""
    loop = asyncio.get_running_loop()
    try:
        found = await asyncio.wait_for(loop.getaddrinfo(host, port, type=kind), TIMEOUT)
    except (OSError, asyncio.TimeoutError) as e:
        raise Refused(f"can't find {host}") from e
    for _family, _type, _proto, _name, sockaddr in found:
        ip = ipaddress.ip_address(sockaddr[0])
        if ip.is_global and not ip.is_multicast:
            return str(ip)
    raise Refused(f"{host} isn't a public address")


def _varint(n: int) -> bytes:
    n &= 0xFFFFFFFF
    out = bytearray()
    while True:
        byte = n & 0x7F
        n >>= 7
        if n:
            out.append(byte | 0x80)
        else:
            out.append(byte)
            return bytes(out)


async def _read_varint(reader: asyncio.StreamReader) -> int:
    n = 0
    for i in range(5):
        byte = (await reader.readexactly(1))[0]
        n |= (byte & 0x7F) << (7 * i)
        if not byte & 0x80:
            return n
    raise ValueError("varint too long")


def _packet(packet_id: int, payload: bytes) -> bytes:
    body = _varint(packet_id) + payload
    return _varint(len(body)) + body


def motd_text(description) -> str:
    """A Minecraft server's description as plain text: a string, or chat
    components with `text` and `extra`."""

    def text(part) -> str:
        if isinstance(part, str):
            return part
        if isinstance(part, dict):
            inner = part.get("text")
            return (inner if isinstance(inner, str) else "") + "".join(text(e) for e in part.get("extra") or [])
        if isinstance(part, list):
            return "".join(text(p) for p in part)
        return ""

    return _CODES.sub("", text(description)).strip()


def minecraft_status(data: dict) -> dict:
    players = data.get("players") or {}
    return {
        "up": True,
        "players": int(players.get("online") or 0),
        "max": int(players.get("max") or 0),
        "motd": motd_text(data.get("description"))[:200],
        "version": str((data.get("version") or {}).get("name") or "")[:60],
        "map": "",
    }


async def ask_minecraft(host: str, port: int) -> dict:
    ip = await public_ip(host, port, socket.SOCK_STREAM)
    reader, writer = await asyncio.wait_for(asyncio.open_connection(ip, port), TIMEOUT)
    try:
        name = host.encode()
        handshake = _varint(-1) + _varint(len(name)) + name + struct.pack(">H", port) + _varint(1)
        writer.write(_packet(0, handshake) + _packet(0, b""))
        await writer.drain()

        async def answer():
            await _read_varint(reader)
            if await _read_varint(reader) != 0:
                raise ValueError("not a status answer")
            size = await _read_varint(reader)
            if size > 1 << 20:
                raise ValueError("status too big")
            return json.loads(await reader.readexactly(size))

        return minecraft_status(await asyncio.wait_for(answer(), TIMEOUT))
    finally:
        writer.close()


A2S_INFO = b"\xff\xff\xff\xffTSource Engine Query\x00"


def _cstring(data: bytes, at: int) -> tuple[str, int]:
    end = data.index(b"\x00", at)
    return data[at:end].decode("utf-8", "replace"), end + 1


def a2s_status(data: bytes) -> dict:
    """Reads an A2S_INFO answer (`I`, after the four-byte header)."""
    if data[:5] != b"\xff\xff\xff\xffI":
        raise ValueError("not an A2S_INFO answer")
    at = 6  # past the protocol version
    name, at = _cstring(data, at)
    map_name, at = _cstring(data, at)
    _folder, at = _cstring(data, at)
    game, at = _cstring(data, at)
    at += 2  # Steam app ID
    players, most, bots = data[at], data[at + 1], data[at + 2]
    return {
        "up": True,
        "players": max(0, players - bots),
        "max": most,
        "motd": name[:200],
        "version": game[:60],
        "map": map_name[:80],
    }


class _Udp(asyncio.DatagramProtocol):
    def __init__(self):
        self.answers: asyncio.Queue[bytes] = asyncio.Queue()

    def datagram_received(self, data, addr):
        self.answers.put_nowait(data)


async def ask_source(host: str, port: int) -> dict:
    ip = await public_ip(host, port, socket.SOCK_DGRAM)
    loop = asyncio.get_running_loop()
    transport, protocol = await loop.create_datagram_endpoint(_Udp, remote_addr=(ip, port))
    try:
        transport.sendto(A2S_INFO)
        data = await asyncio.wait_for(protocol.answers.get(), TIMEOUT)
        # Newer servers ask for their challenge back first.
        if data[:5] == b"\xff\xff\xff\xffA":
            transport.sendto(A2S_INFO + data[5:9])
            data = await asyncio.wait_for(protocol.answers.get(), TIMEOUT)
        return a2s_status(data)
    finally:
        transport.close()


async def ask(game: str, address: str) -> dict:
    """How the server is: `up`, and when it is `players`, `max`, `motd`,
    `version`, `map`. Down when it doesn't answer; `Refused` for an address
    the bot won't ask."""
    host, port = split_address(address, game)
    asker = {"minecraft": ask_minecraft, "source": ask_source}.get(game)
    if asker is None:
        raise Refused(f"no such game: {game}")
    try:
        return await asker(host, port)
    except Refused:
        raise
    except (OSError, ValueError, IndexError, asyncio.TimeoutError, asyncio.IncompleteReadError, json.JSONDecodeError):
        return {"up": False}


def card(name: str, game: str, address: str, status: dict, since: float | None = None) -> dict:
    """The status message: text for every app, and the status itself as
    `com.miscord.game_server` for Miscord's card with its copy button;
    `since` is when it last changed, as the card is only edited then."""
    up = status.get("up", False)
    title = name or address
    if up:
        line = f"🟢 {title}: {status.get('players', 0)}/{status.get('max', 0)} playing"
        if status.get("map"):
            line += f" · {status['map']}"
    else:
        line = f"🔴 {title}: not answering"
    body = f"{line}\n{address}"
    html_title = (
        title.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    )
    rest = line[len(f"🟢 {title}") :] if up else ": not answering"
    rest = rest.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    dot = "🟢" if up else "🔴"
    formatted = f"{dot} <b>{html_title}</b>{rest}<br><code>{address}</code>"
    return {
        "msgtype": "m.notice",
        "body": body,
        "format": "org.matrix.custom.html",
        "formatted_body": formatted,
        "m.mentions": {},
        "com.miscord.game_server": {
            "game": game,
            "address": address,
            "name": name,
            **{k: status[k] for k in ("up", "players", "max", "map", "motd", "version") if k in status},
            "since": int((since if since is not None else time.time()) * 1000),
        },
    }


def changed(before: dict | None, now: dict) -> bool:
    """Whether the card needs editing: what it shows changed."""
    shown = ("up", "players", "max", "map", "motd", "version")
    return before is None or any(before.get(k) != now.get(k) for k in shown)
