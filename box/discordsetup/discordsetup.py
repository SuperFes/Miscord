"""Bringing a Discord server over: Miscord's guide to the Discord bridge.

mautrix-discord (the `discord` service) is told what to do through its
provisioning API, which takes a shared secret and so can't be handed to
apps. This service stands in front of it for this server's people: they
prove who they are with an OpenID token, as for polls and calls, and it asks
the bridge on their behalf. Only bot logins: puppeting your own Discord
account breaks Discord's terms, so a person's token is turned away.

It also checks a bot token with Discord before the bridge takes it, to say
which of the bot's switches in Discord's Developer Portal are still off, and
makes the link that adds the bot to a Discord server.

Once a server is brought over, it makes it a Miscord server: whoever brought
it over gets the bridge's own power (100) in the server and its channels, so
it's theirs to run; every channel is suggested, so people joining the server
join its channels, as on Discord; and it's taken out of the bridge's
"Discord" space, which would otherwise make it a category of that.

Then, as the bridge brings only the channels, their names, topics and
icons, it brings the rest over itself (in the background, with the bot's
token, from Discord's API): the channels in Discord's order, the server's
banner and description, its custom emoji and stickers as the server's packs,
its scheduled events still to come as the server's events, and its roles,
with their colours, what they may do and who has them (the
Discord people's ghosts). What the server has already is kept: an order,
pack image, banner or roles set on our side aren't overwritten.

The bridge leaves voice and stage channels out, so the guide makes them as
Miscord voice channels, in their category and place: calls in them are
Miscord's (their topic says Discord's voice isn't connected), but the
server has the rooms it had, and they count as channels for everything
below.

Channels not everyone sees on Discord are closed on our side as they come
over (not suggested, invite only), then opened to the roles that see them
through role rooms (the bridge's bot makes one per such role, with the
role's people in it), as Miscord makes private channels. Each channel's
permission overrides for roles come over as Miscord's `com.miscord.overrides`.
Whenever it writes the roles, it marks them (`com.miscord.from_bridge`), so
the owner's Miscord writes them into every channel's power levels.

Every ten minutes it goes over the servers brought over again, so channels
made on Discord later are suggested (or closed), in their place, and their
owner's too, and new voice channels are made.

Then people move: the bot answers `/miscord` in the Discord server (through
an interactions endpoint here, which it points the bot's application at)
with a link of each person's own, seen only by them, or sends everyone
theirs in a DM when the owner asks. The link's page (and Miscord, given
the link) has them sign up here, with a registration token of their own
when the box hands those out, and claim their Discord ghost: its roles
become theirs, they're invited to the server and the role rooms, and the
ghost is linked to them (`com.miscord.discord.member`, keyed by their
Discord ID, with `user_id` and `ghost`). The owner sees how many have moved, and can make Discord's side
read only (only the bot and Miscord's webhooks still post there).

    POST /discord/status     {"openid_token"}                 -> status
    POST /discord/check      {"openid_token", "token"}        -> {"bot", "missing", "invite_url"}
    POST /discord/sign_in    {"openid_token", "token"}        -> status
    POST /discord/bring_over {"openid_token", "guild_id"}     -> {"space"}
    POST /discord/sign_out   {"openid_token"}                 -> status
    POST /discord/relays     {"openid_token", "space"}        -> {"bridge_bot", "channels"}
    POST /discord/moved      {"openid_token", "space"}        -> moved
    POST /discord/announce   {"openid_token", "space"}        -> moved
    POST /discord/send_links {"openid_token", "space"}        -> {"sent", "failed"}
    POST /discord/read_only  {"openid_token", "space", "on"}  -> moved
    POST /discord/claim      {"openid_token", "code"}         -> {"space", "guild"}
    GET  /discord/join/CODE                                   -> the link's page
    GET  /discord/join/CODE.json                              -> {"server", "guild", "name", "avatar_url",
                                                                  "registration_token", "claimed", "download_url"}
    POST /discord/interactions/APP_ID                         <- Discord

A moved is {"members", "invited", "moved", "people": [{"name", "user_id"}],
"read_only", "commands"}: Discord's people (bots left out), how many have
a link, how many have claimed theirs, who (newest first), whether Discord's
side is read only, and whether `/miscord` reaches us.

A status is {"signed_in", "connected", "bot": {"id", "name", "avatar_url"} or
null, "invite_url" or null, "guilds": [{"id", "name", "icon", "space"}]},
icon an mxc:// URI or "", space the server's room ID once brought over.
"""

import asyncio
import datetime
import json
import logging
import re
import os
import secrets
import sqlite3
import time
import urllib.parse

import aiohttp
from aiohttp import web
from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

DOMAIN = os.environ["MISCORD_DOMAIN"]
SYNAPSE = os.environ.get("SYNAPSE_URL", "http://synapse:8008")
BRIDGE = os.environ.get("BRIDGE_URL", "http://discord:29334")
AS_TOKEN = os.environ["DISCORD_AS_TOKEN"]
SECRET = os.environ["DISCORD_PROVISIONING_SECRET"]
BRIDGE_DB = os.environ.get("BRIDGE_DB", "/bridge/mautrix-discord.db")
BRIDGE_BOT = os.environ.get("BRIDGE_BOT", "discordbot")
DB = os.environ.get("DISCORDSETUP_DB", "/data/discordsetup.db")
PORT = int(os.environ.get("DISCORDSETUP_PORT", "8080"))
DISCORD_API = os.environ.get("DISCORD_API", "https://discord.com/api/v10")
DISCORD_CDN = os.environ.get("DISCORD_CDN", "https://cdn.discordapp.com")
DISCORD_MEDIA = os.environ.get("DISCORD_MEDIA", "https://media.discordapp.net")
SWEEP_SECONDS = int(os.environ.get("DISCORDSETUP_SWEEP_SECONDS", "600"))
# Where Discord and people's browsers reach this service.
PUBLIC_URL = os.environ.get("DISCORDSETUP_PUBLIC_URL", f"https://matrix.{DOMAIN}/discord").rstrip("/")
# Who may sign up here: token (each link brings a registration token of its
# own, from MAS's admin API), open or closed.
REGISTRATION = os.environ.get("REGISTRATION", "token")
MAS_URL = os.environ.get("MAS_URL", "http://mas:8080")
MAS_ADMIN_URL = os.environ.get("MAS_ADMIN_URL", "http://mas:8081")
MAS_CLIENT_ID = os.environ.get("MAS_CLIENT_ID", "")
MAS_CLIENT_SECRET = os.environ.get("MAS_CLIENT_SECRET", "")
DOWNLOAD_URL = os.environ.get("MISCORD_DOWNLOAD_URL", "https://github.com/SuperFes/Miscord/releases/latest")

# What the bot may do in a Discord server, asked for in its invite link:
# add reactions, view channels, send messages, manage messages (a moderator's
# delete on our side deletes there too), embed links, attach files, read
# message history, use external emoji, manage webhooks (our people's
# messages go out through them, with their names and pictures), create
# public threads, use external stickers, send messages in threads, and
# manage permissions (making Discord's side read only once people move).
BOT_PERMISSIONS = sum(1 << bit for bit in (6, 10, 11, 13, 14, 15, 16, 18, 28, 29, 35, 37, 38))

# The application flags that say a privileged intent is on: the plain one
# for verified bots, the limited one for bots in under 100 servers.
INTENTS = {
    "server_members": (1 << 14) | (1 << 15),
    "message_content": (1 << 18) | (1 << 19),
}

log = logging.getLogger("discordsetup")


class Refused(Exception):
    def __init__(self, status: int, errcode: str, error: str):
        self.status, self.errcode, self.error = status, errcode, error


def open_db(path: str) -> sqlite3.Connection:
    db = sqlite3.connect(path)
    db.executescript(
        """
        CREATE TABLE IF NOT EXISTS bots (
            user_id TEXT PRIMARY KEY, bot_id TEXT NOT NULL, app_id TEXT NOT NULL,
            name TEXT NOT NULL, avatar_url TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS brought_over (
            guild_id TEXT PRIMARY KEY, user_id TEXT NOT NULL, space TEXT NOT NULL, at INTEGER NOT NULL
        );
        -- Channels not everyone sees on Discord: closed as they came over,
        -- opened (restricted to role rooms) once those were made.
        -- Discord's voice channels, which the bridge doesn't bring: the
        -- Miscord voice rooms made for them.
        CREATE TABLE IF NOT EXISTS voice_rooms (
            guild_id TEXT NOT NULL, dcid TEXT NOT NULL, room TEXT NOT NULL, PRIMARY KEY (guild_id, dcid)
        );
        CREATE TABLE IF NOT EXISTS private_rooms (
            room TEXT PRIMARY KEY, guild_id TEXT NOT NULL, roles TEXT NOT NULL, opened INTEGER NOT NULL
        );
        -- Each Discord person's own link, and who claimed it.
        CREATE TABLE IF NOT EXISTS invites (
            code TEXT PRIMARY KEY, guild_id TEXT NOT NULL, discord_id TEXT NOT NULL,
            name TEXT NOT NULL, avatar_url TEXT NOT NULL, registration_token TEXT,
            created INTEGER NOT NULL, user_id TEXT, claimed INTEGER, dm_sent INTEGER,
            UNIQUE (guild_id, discord_id)
        );
        CREATE TABLE IF NOT EXISTS guild_names (guild_id TEXT PRIMARY KEY, name TEXT NOT NULL);
        -- Bots' applications, for checking what Discord sends us.
        CREATE TABLE IF NOT EXISTS apps (
            app_id TEXT PRIMARY KEY, public_key TEXT NOT NULL, endpoint_ok INTEGER NOT NULL
        );
        -- Discord channels made read only, and what @everyone was denied before.
        CREATE TABLE IF NOT EXISTS read_only (
            guild_id TEXT NOT NULL, channel_id TEXT NOT NULL, denied INTEGER NOT NULL,
            bot_overwrite INTEGER NOT NULL, PRIMARY KEY (guild_id, channel_id)
        );
        """
    )
    return db


def invite_url(app_id: str) -> str:
    query = urllib.parse.urlencode({"client_id": app_id, "scope": "bot applications.commands", "permissions": BOT_PERMISSIONS})
    return f"https://discord.com/oauth2/authorize?{query}"


def missing_intents(flags: int) -> list[str]:
    return [name for name, bits in INTENTS.items() if not flags & bits]


def avatar_of(user: dict) -> str:
    if user.get("avatar"):
        return f"https://cdn.discordapp.com/avatars/{user['id']}/{user['avatar']}.png?size=128"
    return ""


def bot_token(body: dict) -> str:
    token = body.get("token")
    if not isinstance(token, str) or not token.strip():
        raise Refused(400, "M_BAD_JSON", "token is needed")
    token = token.strip()
    if token.lower().startswith("bot "):
        token = token[4:].strip()
    if not token or len(token) > 200 or any(c.isspace() for c in token):
        raise Refused(400, "M_BAD_JSON", "That doesn't look like a bot token")
    return token


async def check_token(http: aiohttp.ClientSession, token: str) -> dict:
    """The bot behind `token`, as Discord describes it, with the intents it
    still lacks."""
    headers = {"Authorization": f"Bot {token}"}
    try:
        async with http.get(f"{DISCORD_API}/users/@me", headers=headers) as r:
            if r.status == 401:
                raise Refused(400, "COM_MISCORD_BAD_TOKEN",
                              "Discord didn't accept that token. Copy it again from the bot's page (Reset Token).")
            if r.status != 200:
                raise Refused(502, "M_UNKNOWN", f"Discord answered {r.status}; try again in a moment")
            user = await r.json(content_type=None)
        async with http.get(f"{DISCORD_API}/applications/@me", headers=headers) as r:
            if r.status != 200:
                raise Refused(502, "M_UNKNOWN", f"Discord answered {r.status}; try again in a moment")
            app = await r.json(content_type=None)
    except aiohttp.ClientError:
        raise Refused(502, "M_UNKNOWN", "Couldn't reach Discord from the server")
    if not user.get("bot"):
        raise Refused(400, "COM_MISCORD_NOT_A_BOT", "That's an account's token, not a bot's: only bots can be bridged")
    return {
        "bot": {"id": user["id"], "name": user.get("global_name") or user.get("username", ""), "avatar_url": avatar_of(user)},
        "app_id": str(app.get("id") or user["id"]),
        "missing": missing_intents(int(app.get("flags") or 0)),
    }


async def federation_base(http: aiohttp.ClientSession, server: str) -> str:
    try:
        async with http.get(f"https://{server}/.well-known/matrix/server") as r:
            if r.status == 200:
                host = (await r.json(content_type=None)).get("m.server")
                if isinstance(host, str) and host:
                    return f"https://{host}" if ":" in host.rsplit("]", 1)[-1] else f"https://{host}:8448"
    except (aiohttp.ClientError, ValueError):
        pass
    return f"https://{server}:8448"


async def user_of(http: aiohttp.ClientSession, body: dict) -> str:
    """Who's asking, from their OpenID token: someone with an account here."""
    token = body.get("openid_token") or {}
    if not isinstance(token, dict):
        raise Refused(400, "M_BAD_JSON", "openid_token is needed")
    server = token.get("matrix_server_name")
    if not isinstance(server, str) or not server or "/" in server or not token.get("access_token"):
        raise Refused(400, "M_BAD_JSON", "The OpenID token is incomplete")
    if server != DOMAIN:
        raise Refused(403, "M_FORBIDDEN", f"Only people with an account on {DOMAIN} can bring servers over here")
    query = urllib.parse.urlencode({"access_token": token["access_token"]})
    try:
        async with http.get(f"{SYNAPSE}/_matrix/federation/v1/openid/userinfo?{query}") as r:
            if r.status != 200:
                raise Refused(401, "M_UNKNOWN_TOKEN", "The OpenID token wasn't accepted")
            user = (await r.json(content_type=None)).get("sub", "")
    except aiohttp.ClientError:
        raise Refused(502, "M_UNKNOWN", "Couldn't check who you are")
    if not isinstance(user, str) or not user.endswith(f":{DOMAIN}"):
        raise Refused(401, "M_UNKNOWN_TOKEN", "The OpenID token wasn't accepted")
    return user


async def bridge(http: aiohttp.ClientSession, method: str, path: str, user: str, body=None) -> tuple[int, dict]:
    url = f"{BRIDGE}/_matrix/provision/v1/{path}?{urllib.parse.urlencode({'user_id': user})}"
    try:
        async with http.request(method, url, json=body, headers={"Authorization": f"Bearer {SECRET}"}) as r:
            text = await r.text()
            try:
                return r.status, json.loads(text) if text else {}
            except ValueError:
                return r.status, {}
    except aiohttp.ClientError:
        raise Refused(502, "M_UNKNOWN", "The Discord bridge isn't answering: is it running? (docker compose logs discord)")


async def matrix(http: aiohttp.ClientSession, method: str, path: str, body=None):
    """The homeserver, as the bridge's bot."""
    async with http.request(method, f"{SYNAPSE}{path}", json=body, headers={"Authorization": f"Bearer {AS_TOKEN}"}) as r:
        data = await r.json(content_type=None) if r.content_type == "application/json" else {}
        if r.status >= 400:
            raise Refused(502, "M_UNKNOWN", f"The homeserver refused {method} {path.split('?')[0]}: {data.get('error', r.status)}")
        return data


def bot_of(db: sqlite3.Connection, user: str):
    return db.execute("SELECT bot_id, app_id, name, avatar_url FROM bots WHERE user_id=?", (user,)).fetchone()


async def status(app: web.Application, user: str) -> dict:
    http, db = app["http"], app["db"]
    code, ping = await bridge(http, "GET", "ping", user)
    if code != 200:
        raise Refused(502, "M_UNKNOWN", ping.get("error") or f"The Discord bridge answered {code}")
    # mautrix-discord v0.7.7 sends it as "Discord": its Go field has no
    # JSON name of its own. Either, should a later one name it.
    discord = ping.get("Discord") or ping.get("discord") or {}
    signed_in = bool(discord.get("logged_in"))
    result = {"signed_in": signed_in, "connected": bool(discord.get("connected")), "bot": None, "invite_url": None, "guilds": []}
    row = bot_of(db, user)
    # The bot signed in through here, even while the bridge is still
    # connecting (it doesn't say who it is until it has): its link to add
    # it to a server is what the owner needs next.
    if row and discord.get("id") in (None, "", row[0]):
        result["bot"] = {"id": row[0], "name": row[2], "avatar_url": row[3]}
        result["invite_url"] = invite_url(row[1])
    if not signed_in:
        return result
    if not result["bot"] and discord.get("id"):
        result["bot"] = {"id": discord["id"], "name": "", "avatar_url": ""}
        result["invite_url"] = invite_url(discord["id"])
    code, listed = await bridge(http, "GET", "guilds", user)
    if code == 200:
        result["guilds"] = [
            {"id": g["id"], "name": g.get("name", ""), "icon": g.get("avatar_url") or "",
             "space": (g.get("mxid") or None) if g.get("bridging_mode") not in (None, "nothing") else None}
            for g in listed.get("guilds", []) if isinstance(g, dict) and g.get("id")
        ]
    return result


async def check(app: web.Application, user: str, body: dict) -> dict:
    found = await check_token(app["http"], bot_token(body))
    return {"bot": found["bot"], "missing": found["missing"], "invite_url": invite_url(found["app_id"])}


async def sign_in(app: web.Application, user: str, body: dict) -> dict:
    token = bot_token(body)
    found = await check_token(app["http"], token)
    if found["missing"]:
        names = {"server_members": "Server Members Intent", "message_content": "Message Content Intent"}
        raise Refused(400, "COM_MISCORD_MISSING_INTENTS",
                      "Turn on " + " and ".join(names[m] for m in found["missing"]) + " on the bot's page first")
    current = await status(app, user)
    if current["signed_in"]:
        if current["bot"] and current["bot"]["id"] == found["bot"]["id"]:
            return current
        await bridge(app["http"], "POST", "logout", user)
    code, answer = await bridge(app["http"], "POST", "login/token", user, {"token": f"Bot {token}"})
    if code != 200:
        if code == 403 or answer.get("errcode") == "M_FORBIDDEN":
            raise Refused(403, "M_FORBIDDEN", "This server doesn't let your account use the Discord bridge")
        raise Refused(502, "M_UNKNOWN", "The bridge couldn't connect to Discord with that bot: "
                      + (answer.get("error") or f"it answered {code}"))
    bot = found["bot"]
    with app["db"]:
        app["db"].execute("INSERT OR REPLACE INTO bots VALUES (?, ?, ?, ?, ?)",
                          (user, bot["id"], found["app_id"], bot["name"], bot["avatar_url"]))
    log.info("%s signed the bridge in as bot %s", user, bot["id"])
    return await status(app, user)


async def sign_out(app: web.Application, user: str, body: dict) -> dict:
    await bridge(app["http"], "POST", "logout", user)
    with app["db"]:
        app["db"].execute("DELETE FROM bots WHERE user_id=?", (user,))
    return await status(app, user)


def raised(levels: dict, user: str, level: int = 100) -> dict | None:
    """`levels` with `user` at `level`, or None when they're there already."""
    users = dict(levels.get("users") or {})
    if users.get(user, levels.get("users_default", 0)) >= level:
        return None
    users[user] = level
    return {**levels, "users": users}


def suggested(child: dict) -> dict | None:
    """A space's child link, suggested; None if it is, or is no link."""
    if not child.get("via") or child.get("suggested") is True:
        return None
    return {**child, "suggested": True}


def personal_space(user: str) -> str | None:
    """The bridge's "Discord" space for `user`, from the bridge's database."""
    rows = read_bridge('SELECT space_room FROM "user" WHERE mxid=?', (user,))
    return rows[0][0] if rows and rows[0][0] else None


# Discord's text and announcement channels: the ones a webhook can speak in.
RELAYABLE_TYPES = (0, 5)


def relay_channels(db: sqlite3.Connection, guild_id: str) -> list[dict]:
    """The guild's channels the bridge has rooms for, and whether each has a
    relay webhook: how anyone but the owner reaches Discord."""
    marks = ",".join("?" * len(RELAYABLE_TYPES))
    rows = db.execute(
        f"SELECT mxid, plain_name, relay_webhook_id FROM portal WHERE dc_guild_id=? AND mxid IS NOT NULL"
        f" AND type IN ({marks}) ORDER BY plain_name", (guild_id, *RELAYABLE_TYPES)).fetchall()
    return [{"room": mxid, "name": name, "relay": bool(webhook)} for mxid, name, webhook in rows]


async def relays(app: web.Application, user: str, body: dict) -> dict:
    """The channels of a server `user` brought over, for setting up their
    relays: the bridge only takes its set-relay command from the owner, so
    Miscord sends it to the bridge's bot for them and asks here how it went."""
    guild_id, _ = owned(app["db"], user, body)
    try:
        db = sqlite3.connect(f"file:{BRIDGE_DB}?mode=ro", uri=True, timeout=5)
        try:
            channels = relay_channels(db, guild_id)
        finally:
            db.close()
    except sqlite3.Error as e:
        log.warning("couldn't read the bridge's database: %s", e)
        raise Refused(502, "M_UNKNOWN", "Couldn't read the Discord bridge's database")
    return {"bridge_bot": f"@{BRIDGE_BOT}:{DOMAIN}", "channels": channels}


def owned(db: sqlite3.Connection, user: str, body: dict) -> tuple[str, str]:
    """The guild and space of `body`'s server, which `user` brought over."""
    space = body.get("space")
    if not isinstance(space, str) or not space.startswith("!"):
        raise Refused(400, "M_BAD_JSON", "space is needed")
    row = db.execute("SELECT guild_id FROM brought_over WHERE space=? AND user_id=?", (space, user)).fetchone()
    if row is None:
        raise Refused(404, "M_NOT_FOUND", "You haven't brought that server over")
    return row[0], space


def quoted(room: str) -> str:
    return urllib.parse.quote(room, safe="")


def read_bridge(query: str, args: tuple) -> list[tuple]:
    """Rows from the bridge's database, read only; none if it can't be read."""
    try:
        db = sqlite3.connect(f"file:{BRIDGE_DB}?mode=ro", uri=True, timeout=5)
        try:
            return db.execute(query, args).fetchall()
        finally:
            db.close()
    except sqlite3.Error as e:
        log.warning("couldn't read the bridge's database: %s", e)
        return []


def bot_token_of(owner: str) -> str | None:
    """The bot token `owner` gave the bridge, without its "Bot " prefix."""
    rows = read_bridge('SELECT discord_token FROM "user" WHERE mxid=?', (owner,))
    token = rows[0][0] if rows and rows[0][0] else None
    if token and token.lower().startswith("bot "):
        token = token[4:]
    return token or None


def channel_rooms(guild_id: str) -> dict[str, str]:
    """The guild's channels and categories the bridge has rooms for: Discord
    ID → room ID."""
    rows = read_bridge("SELECT dcid, mxid FROM portal WHERE dc_guild_id=? AND mxid IS NOT NULL", (guild_id,))
    return {dcid: mxid for dcid, mxid in rows}


def guild_rooms(db: sqlite3.Connection, guild_id: str) -> dict[str, str]:
    """[channel_rooms], and the voice rooms made for the voice channels the
    bridge leaves out."""
    voice = db.execute("SELECT dcid, room FROM voice_rooms WHERE guild_id=?", (guild_id,)).fetchall()
    return {**dict(voice), **channel_rooms(guild_id)}


# Miscord's voice channels: Element Call's room type (servers.rs).
VOICE_ROOM_TYPE = "org.matrix.msc3417.call"
CALL_MEMBER_EVENT = "org.matrix.msc3401.call.member"


def voice_room_request(channel: dict, space: str, owner: str) -> dict:
    """What makes a Miscord voice channel for Discord voice `channel`, in
    `space`'s server: open to its members, everyone allowed to join the call
    (as Miscord makes them), `owner` running it."""
    name = (channel.get("name") or "voice").strip()
    return {
        "preset": "private_chat",
        "name": name,
        "topic": "Calls here are Miscord's: Discord's voice channel isn't connected to it.",
        "creation_content": {"type": VOICE_ROOM_TYPE},
        "initial_state": [
            {"type": "m.room.join_rules", "state_key": "",
             "content": {"join_rule": "restricted", "allow": [{"type": "m.room_membership", "room_id": space}]}},
            {"type": "m.space.parent", "state_key": space, "content": {"canonical": True, "via": [DOMAIN]}},
        ],
        "power_level_content_override": {"events": {CALL_MEMBER_EVENT: 0}, "users": {owner: 100}},
    }


async def make_voice_channels(http: aiohttp.ClientSession, db: sqlite3.Connection, owner: str, guild_id: str,
                              space: str, channels: list[dict], rooms: dict[str, str]) -> dict[str, str]:
    """Miscord voice channels for the guild's voice and stage channels that
    have none: in their category (or the server), in Discord's order, as
    the bridge doesn't bring voice. Discord ID → room for the ones made."""
    orders = channel_orders(channels)
    made = {}
    for channel in channels:
        dcid = channel.get("id")
        if channel.get("type") not in VOICE_TYPES or not dcid or dcid in rooms:
            continue
        parent = rooms.get(channel.get("parent_id")) or space
        try:
            room = (await matrix(http, "POST", "/_matrix/client/v3/createRoom",
                                 voice_room_request(channel, space, owner)))["room_id"]
            child = {"via": [DOMAIN], "suggested": True, "order": orders.get(dcid, "9999")}
            await matrix(http, "PUT", f"/_matrix/client/v3/rooms/{quoted(parent)}/state/m.space.child/{quoted(room)}", child)
        except Refused as e:
            log.warning("couldn't make voice channel %s of guild %s: %s", channel.get("name"), guild_id, e.error)
            continue
        with db:
            db.execute("INSERT OR REPLACE INTO voice_rooms VALUES (?, ?, ?)", (guild_id, dcid, room))
        made[dcid] = room
    if made:
        log.info("guild %s: %d voice channels made", guild_id, len(made))
    return made


# Discord's voice and stage channels, which it lists after the others.
VOICE_TYPES = (2, 13)


def channel_orders(channels: list[dict]) -> dict[str, str]:
    """Discord ID → an `m.space.child` order putting channels as Discord
    does: categories by position, and in each, text channels before voice
    ones, each by position, ties broken by ID (older first)."""
    def key(c: dict):
        return (c.get("type") in VOICE_TYPES, int(c.get("position") or 0), int(c["id"]))

    categories = sorted((c for c in channels if c.get("type") == 4), key=key)
    within: dict[str | None, list[dict]] = {}
    for c in channels:
        if c.get("type") != 4:
            within.setdefault(c.get("parent_id"), []).append(c)
    ordered = sorted(within.pop(None, []), key=key)
    for category in categories:
        ordered.append(category)
        ordered.extend(sorted(within.pop(category["id"], []), key=key))
    return {c["id"]: f"{i:04d}" for i, c in enumerate(ordered)}


# Discord's permission bits → Miscord's (miscord-model's roles.rs), by name.
PERMISSIONS = {
    0: "INVITE",
    1: "KICK",
    2: "BAN",
    3: "ADMINISTRATOR",
    4: "MANAGE_CHANNELS",
    6: "ADD_REACTIONS",
    8: "PRIORITY_SPEAKER",
    11: "SEND_MESSAGES",
    13: "MANAGE_MESSAGES",
    17: "MENTION_EVERYONE",
    20: "CONNECT_VOICE",
    28: "MANAGE_ROLES",
}
MANAGE_EVENTS_BIT = 33
EVERYONE = "everyone"
# A state event may be 64 KiB; the roles, with who has them, stay well under.
ROLES_MAX_BYTES = 48 * 1024


def permissions_of(bits) -> str:
    """Discord's permissions as Miscord writes them: flag names joined by " | "."""
    bits = int(bits or 0)
    return " | ".join(name for bit, name in PERMISSIONS.items() if bits & (1 << bit))


def ghost(user_id: str) -> str:
    """The bridge's Matrix user for a Discord person (its username_template)."""
    return f"@discord_{user_id}:{DOMAIN}"


def roles_config(guild_id: str, roles: list[dict], members: list[dict]) -> dict:
    """A `com.miscord.roles` from Discord's roles and who has them. Roles
    the integrations manage (a bot's own role) are left out. Who has which
    role is added from the most senior role down, for as long as it fits."""
    ours = []
    for role in roles:
        if role.get("managed") and role["id"] != guild_id:
            continue
        is_everyone = role["id"] == guild_id
        bits = int(role.get("permissions") or 0)
        entry = {
            "id": EVERYONE if is_everyone else role["id"],
            "name": "everyone" if is_everyone else (role.get("name") or "role")[:100],
            "color": f"#{role['color']:06x}" if role.get("color") and not is_everyone else None,
            "position": 0 if is_everyone else max(1, int(role.get("position") or 0)),
            "permissions": permissions_of(bits),
        }
        if role.get("mentionable") and not is_everyone:
            entry["mentionable"] = True
        if bits & (1 << MANAGE_EVENTS_BIT):
            entry["manage_events"] = True
        ours.append(entry)
    ours.sort(key=lambda r: -r["position"])
    config = {"roles": ours, "members": {}}
    size = len(json.dumps(config))
    for role in ours:
        if role["id"] == EVERYONE:
            continue
        for member in members:
            user = (member.get("user") or {})
            if user.get("bot") or role["id"] not in (member.get("roles") or []):
                continue
            who = ghost(user["id"])
            held = config["members"].get(who)
            entry_size = len(json.dumps(role["id"])) + (len(json.dumps(who)) + 6 if held is None else 2)
            if size + entry_size > ROLES_MAX_BYTES:
                log.info("guild %s: who has which role cut short at %s, to fit in an event", guild_id, role["name"])
                return config
            size += entry_size
            if held is None:
                config["members"][who] = held = []
            held.append(role["id"])
    return config


VIEW_BIT, ADMIN_BIT = 10, 3


def _sees(bits: int, everyone_overwrite: dict | None, role_overwrite: dict | None) -> bool:
    """Whether `bits` (the server-wide permissions) see a channel with these
    overwrites, as Discord works it out: administrators see everything,
    then @everyone's overwrite, then the role's."""
    if bits & (1 << ADMIN_BIT):
        return True
    for overwrite in (everyone_overwrite, role_overwrite):
        if overwrite:
            bits = (bits & ~int(overwrite.get("deny") or 0)) | int(overwrite.get("allow") or 0)
    return bool(bits & (1 << VIEW_BIT))


def role_overwrites(channel: dict) -> dict[str, dict]:
    """A channel's overwrites for roles (not single people), by role ID."""
    return {o["id"]: o for o in channel.get("permission_overwrites") or []
            if str(o.get("type")) == "0" and o.get("id")}


def viewers(guild_id: str, channel: dict, roles: list[dict]) -> list[str] | None:
    """Who sees a channel that not everyone does: the Discord IDs of the
    roles that do (integrations' own left out), or None when everyone does.
    Overwrites for single people are left out: Miscord has none."""
    base = {r["id"]: int(r.get("permissions") or 0) for r in roles}
    overwrites = role_overwrites(channel)
    everyone = base.get(guild_id, 0)
    if _sees(everyone, overwrites.get(guild_id), None):
        return None
    return [r["id"] for r in roles
            if r["id"] != guild_id and not r.get("managed")
            and _sees(everyone | base[r["id"]], overwrites.get(guild_id), overwrites.get(r["id"]))]


def channel_overrides(guild_id: str, channel: dict, kept: set[str]) -> dict | None:
    """A channel's `com.miscord.overrides` from its overwrites for roles
    we have (`kept`, Discord IDs, and @everyone); None when there are none.
    Who sees it isn't among them: that's its join rule."""
    out = []
    for role_id, overwrite in role_overwrites(channel).items():
        ours = EVERYONE if role_id == guild_id else role_id
        if ours != EVERYONE and role_id not in kept:
            continue
        entry = {"role_id": ours}
        if allow := permissions_of(overwrite.get("allow")):
            entry["allow"] = allow
        if deny := permissions_of(overwrite.get("deny")):
            entry["deny"] = deny
        if len(entry) > 1:
            out.append(entry)
    return {"overrides": out} if out else None


# What a read-only Discord channel denies @everyone: sending, and threads.
# Only what the bot has itself, as Discord lets a bot set no other.
SENDING = (1 << 11) | (1 << 35) | (1 << 38)
# The text channels people write in: text, announcement, forum.
WRITABLE_TYPES = (0, 5, 15)


def read_only_overwrite(channel: dict, guild_id: str) -> tuple[dict, int]:
    """@everyone's overwrite with sending denied, and what of it was denied
    already (put back when Discord's side opens again)."""
    current = role_overwrites(channel).get(guild_id) or {}
    allow, deny = int(current.get("allow") or 0), int(current.get("deny") or 0)
    return {"type": 0, "allow": str(allow & ~SENDING), "deny": str(deny | SENDING)}, deny & SENDING


def reopened_overwrite(channel: dict, guild_id: str, denied: int) -> dict:
    """@everyone's overwrite as it was before Discord's side was made read only."""
    current = role_overwrites(channel).get(guild_id) or {}
    allow, deny = int(current.get("allow") or 0), int(current.get("deny") or 0)
    return {"type": 0, "allow": str(allow), "deny": str((deny & ~SENDING) | denied)}


def shortcode(name: str, taken: set[str]) -> str:
    """A pack shortcode from a Discord name: letters, digits, `_` and `-`,
    made unique among `taken`."""
    base = re.sub(r"[^\w-]+", "_", name, flags=re.UNICODE).strip("_")[:60] or "image"
    code, n = base, 2
    while code in taken:
        code, n = f"{base}_{n}", n + 1
    taken.add(code)
    return code


def emoji_url(emoji: dict) -> str:
    return f"{DISCORD_CDN}/emojis/{emoji['id']}.{'gif' if emoji.get('animated') else 'png'}?size=128"


# Discord's sticker formats: PNG, APNG, Lottie (vector, which we skip), GIF.
STICKER_EXTENSIONS = {1: "png", 2: "png", 4: "gif"}


def sticker_url(sticker: dict) -> str | None:
    ext = STICKER_EXTENSIONS.get(sticker.get("format_type"))
    return f"{DISCORD_MEDIA}/stickers/{sticker['id']}.{ext}?size=320" if ext else None


def banner_url(guild: dict) -> str | None:
    banner = guild.get("banner")
    if not banner:
        return None
    return f"{DISCORD_CDN}/banners/{guild['id']}/{banner}.{'gif' if banner.startswith('a_') else 'png'}?size=1024"


# Each image brought over carries its Discord ID, so it's brought only once.
DISCORD_ID = "com.miscord.discord_id"


def brought_ids(pack: dict | None) -> set[str]:
    images = (pack or {}).get("images") or {}
    return {i[DISCORD_ID] for i in images.values() if isinstance(i, dict) and isinstance(i.get(DISCORD_ID), str)}


def merged_pack(existing: dict | None, display_name: str, usage: str, images: list[tuple[str, dict]]) -> dict | None:
    """An image pack with Discord's `images` (name, image) added, under a
    name of their own where theirs is taken; None when there's nothing new."""
    pack = dict(existing or {})
    have = dict(pack.get("images") or {})
    taken, brought = set(have), brought_ids(existing)
    added = False
    for name, image in images:
        if image.get(DISCORD_ID) in brought:
            continue
        have[shortcode(name, taken)] = {**image, "usage": [usage]}
        added = True
    if not added:
        return None
    pack["images"] = have
    pack.setdefault("pack", {"display_name": display_name, "usage": [usage]})
    return pack


# Miscord's server events: MSC4569's JSCalendar event as state in the space,
# under its uid, with what the MSC leaves out in com.miscord.event
# (server_events.rs).
SERVER_EVENT_TYPE = "de.connect2x.msc4569.jscalendar.event"
SERVER_EVENT_EXTRA = "com.miscord.event"
# Discord's scheduled event statuses still to come or on now.
EVENT_LIVE = {1, 2}
# Discord's recurrence frequencies, and its weekdays from Monday.
EVENT_FREQUENCIES = {0: "yearly", 1: "monthly", 2: "weekly", 3: "daily"}
DAY_CODES = ["mo", "tu", "we", "th", "fr", "sa", "su"]


def event_key(event: dict) -> str:
    return f"discord-{event['id']}"


def event_cover_url(event: dict) -> str | None:
    image = event.get("image")
    return f"{DISCORD_CDN}/guild-events/{event['id']}/{image}.png?size=1024" if image else None


def utc_time(iso: str | None) -> tuple[str, int] | None:
    """A Discord time as JSCalendar's in UTC, and in seconds since the epoch."""
    if not iso:
        return None
    try:
        at = datetime.datetime.fromisoformat(iso.replace("Z", "+00:00")).astimezone(datetime.timezone.utc)
    except ValueError:
        return None
    return at.strftime("%Y-%m-%dT%H:%M:%S"), int(at.timestamp())


def jscalendar_rule(rule: dict | None) -> dict | None:
    """Discord's recurrence rule as JSCalendar's, if Miscord can follow it."""
    if not isinstance(rule, dict) or (frequency := EVENT_FREQUENCIES.get(rule.get("frequency"))) is None:
        return None
    out = {"@type": "RecurrenceRule", "frequency": frequency, "interval": max(int(rule.get("interval") or 1), 1)}
    days = [{"@type": "NDay", "day": DAY_CODES[d]} for d in rule.get("by_weekday") or [] if d in range(7)]
    days += [{"@type": "NDay", "day": DAY_CODES[n["day"]], "nthOfPeriod": n["n"]}
             for n in rule.get("by_n_weekday") or [] if n.get("day") in range(7) and n.get("n")]
    if days:
        out["byDay"] = days
    if months := [str(m) for m in rule.get("by_month") or [] if m in range(1, 13)]:
        out["byMonth"] = months
    if month_days := [d for d in rule.get("by_month_day") or [] if isinstance(d, int) and 1 <= abs(d) <= 31]:
        out["byMonthDay"] = month_days
    if rule.get("count"):
        out["count"] = int(rule["count"])
    if until := utc_time(rule.get("end")):
        out["until"] = until[0]
    return out


def server_event(event: dict, rooms: dict[str, str], cover: str | None) -> dict | None:
    """A Discord scheduled event as a Miscord server event's content; None
    when it's over, cancelled or has no time."""
    if event.get("status") not in EVENT_LIVE or not (title := (event.get("name") or "").strip()):
        return None
    if (start := utc_time(event.get("scheduled_start_time"))) is None:
        return None
    content = {
        "@type": "Event",
        "uid": event_key(event),
        "title": title,
        "start": start[0],
        "timeZone": "Etc/UTC",
        "updated": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "sequence": 0,
        "status": "confirmed",
    }
    if (end := utc_time(event.get("scheduled_end_time"))) and end[1] > start[1]:
        content["duration"] = f"PT{end[1] - start[1]}S"
    if description := (event.get("description") or "").strip():
        content["description"] = description
    if rule := jscalendar_rule(event.get("recurrence_rule")):
        content["recurrenceRules"] = [rule]
    extra = {DISCORD_ID: event["id"]}
    location = ((event.get("entity_metadata") or {}).get("location") or "").strip()
    if (room := rooms.get(str(event.get("channel_id")))) and event.get("entity_type") in (1, 2):
        content["virtualLocations"] = {"voice": {
            "@type": "VirtualLocation",
            "uri": f"matrix:roomid/{room.lstrip('!')}?action=join",
            "features": ["audio", "video", "screen"],
        }}
        extra["channel"] = room
    elif re.match(r"https?://", location):
        content["virtualLocations"] = {"link": {"@type": "VirtualLocation", "uri": location}}
    elif location:
        content["locations"] = {"place": {"@type": "Location", "name": location}}
    if cover:
        extra["cover"] = cover
    content[SERVER_EVENT_EXTRA] = extra
    return content


async def bring_events(http: aiohttp.ClientSession, token: str, guild_id: str, space: str, rooms: dict[str, str]) -> int:
    """Discord's scheduled events still to come, as the server's events; one
    already here is left as it is. How many came."""
    brought = 0
    for event in await discord_get(http, token, f"/guilds/{guild_id}/scheduled-events") or []:
        if not isinstance(event, dict) or not event.get("id") or server_event(event, rooms, None) is None:
            continue
        if await state_of(http, space, SERVER_EVENT_TYPE, event_key(event)) is not None:
            continue
        cover = None
        if url := event_cover_url(event):
            cover = await reupload(http, url, "cover.png")
        if await put_state(http, space, SERVER_EVENT_TYPE, server_event(event, rooms, cover), event_key(event)):
            brought += 1
    return brought


async def discord_get(http: aiohttp.ClientSession, token: str, path: str):
    """GET from Discord's API as the bot; None when it doesn't answer."""
    try:
        async with http.get(f"{DISCORD_API}{path}", headers={"Authorization": f"Bot {token}"}) as r:
            if r.status == 429:
                await asyncio.sleep(min(float((await r.json(content_type=None)).get("retry_after") or 1), 30))
                return await discord_get(http, token, path)
            if r.status != 200:
                log.info("Discord answered %s to %s", r.status, path.split("?")[0])
                return None
            return await r.json(content_type=None)
    except (aiohttp.ClientError, ValueError) as e:
        log.info("couldn't ask Discord for %s: %s", path.split("?")[0], e)
        return None


async def discord_send(http: aiohttp.ClientSession, token: str, method: str, path: str, body=None) -> tuple[int, object]:
    """A change through Discord's API as the bot: its status and answer
    (0 when Discord can't be reached)."""
    try:
        async with http.request(method, f"{DISCORD_API}{path}", json=body, headers={"Authorization": f"Bot {token}"}) as r:
            text = await r.text()
            try:
                data = json.loads(text) if text else None
            except ValueError:
                data = None
            if r.status == 429:
                await asyncio.sleep(min(float((data or {}).get("retry_after") or 1), 30))
                return await discord_send(http, token, method, path, body)
            if r.status >= 400:
                log.info("Discord answered %s to %s %s: %s", r.status, method, path.split("?")[0], (data or {}).get("message"))
            return r.status, data
    except aiohttp.ClientError as e:
        log.info("couldn't reach Discord for %s: %s", path.split("?")[0], e)
        return 0, None


async def guild_members(http: aiohttp.ClientSession, token: str, guild_id: str, pages: int = 50) -> list[dict]:
    """The guild's members, a thousand at a time (the Server Members intent)."""
    members, after = [], "0"
    for _ in range(pages):
        page = await discord_get(http, token, f"/guilds/{guild_id}/members?limit=1000&after={after}")
        if not isinstance(page, list) or not page:
            break
        members.extend(page)
        if len(page) < 1000:
            break
        after = page[-1]["user"]["id"]
    return members


async def reupload(http: aiohttp.ClientSession, url: str, name: str) -> str | None:
    """A Discord image, put in the homeserver's media as the bridge's bot."""
    try:
        async with http.get(url) as r:
            if r.status != 200:
                return None
            data, kind = await r.read(), r.content_type or "application/octet-stream"
        if len(data) > 8 * 1024 * 1024:
            return None
        query = urllib.parse.urlencode({"filename": name})
        async with http.post(f"{SYNAPSE}/_matrix/media/v3/upload?{query}", data=data,
                             headers={"Authorization": f"Bearer {AS_TOKEN}", "Content-Type": kind}) as r:
            if r.status != 200:
                return None
            return (await r.json(content_type=None)).get("content_uri")
    except aiohttp.ClientError as e:
        log.info("couldn't bring %s over: %s", name, e)
        return None


async def state_of(http: aiohttp.ClientSession, room: str, event_type: str, key: str = "") -> dict | None:
    """A state event's content, or None when there's none."""
    try:
        return await matrix(http, "GET", f"/_matrix/client/v3/rooms/{quoted(room)}/state/{event_type}/{quoted(key)}")
    except Refused:
        return None


async def put_state(http: aiohttp.ClientSession, room: str, event_type: str, content: dict, key: str = "") -> bool:
    try:
        await matrix(http, "PUT", f"/_matrix/client/v3/rooms/{quoted(room)}/state/{event_type}/{quoted(key)}", content)
        return True
    except Refused as e:
        log.warning("couldn't set %s in %s: %s", event_type, room, e.error)
        return False


async def make_miscord_server(http: aiohttp.ClientSession, owner: str, space: str,
                              orders: dict[str, str] | None = None, tidy: bool = True,
                              private: set[str] | frozenset = frozenset()):
    """The bridged server as a Miscord server for `owner`; see the top.
    `orders` are room ID → `m.space.child` order, set on links without one;
    `private` rooms aren't suggested."""
    orders = orders or {}
    rooms, categories = [space], [space]
    state = await matrix(http, "GET", f"/_matrix/client/v3/rooms/{quoted(space)}/state")
    for parent in categories:
        if parent != space:
            state = await matrix(http, "GET", f"/_matrix/client/v3/rooms/{quoted(parent)}/state")
        for event in state:
            if event.get("type") != "m.space.child" or not event.get("content", {}).get("via"):
                continue
            child = event["state_key"]
            if child not in rooms:
                rooms.append(child)
                if parent == space:
                    create = await state_of(http, child, "m.room.create")
                    if create and create.get("type") == "m.space":
                        categories.append(child)
            content = dict(event["content"])
            if child in private:
                content.pop("suggested", None)
            else:
                content = suggested(content) or content
            if child in orders and not isinstance(content.get("order"), str):
                content["order"] = orders[child]
            if content != event["content"]:
                await matrix(http, "PUT", f"/_matrix/client/v3/rooms/{quoted(parent)}/state/m.space.child/{quoted(child)}", content)
    for room in rooms:
        try:
            levels = await matrix(http, "GET", f"/_matrix/client/v3/rooms/{quoted(room)}/state/m.room.power_levels/")
            if (content := raised(levels, owner)) is not None:
                await matrix(http, "PUT", f"/_matrix/client/v3/rooms/{quoted(room)}/state/m.room.power_levels/", content)
        except Refused as e:
            log.warning("couldn't make %s an admin of %s: %s", owner, room, e.error)
    if tidy and (mine := personal_space(owner)) is not None:
        for step in (
            ("PUT", f"/_matrix/client/v3/rooms/{quoted(mine)}/state/m.space.child/{quoted(space)}", {}),
            ("POST", f"/_matrix/client/v3/rooms/{quoted(mine)}/kick", {"user_id": owner, "reason": "Brought over into Miscord"}),
        ):
            try:
                await matrix(http, *step)
            except Refused as e:
                log.info("tidying the bridge's own space: %s", e.error)


async def discord_layout(http: aiohttp.ClientSession, token: str | None, guild_id: str) -> tuple[list[dict], list[dict]]:
    """The guild's channels and roles, from Discord; none it doesn't answer."""
    if not token:
        return [], []
    channels = await discord_get(http, token, f"/guilds/{guild_id}/channels")
    roles = await discord_get(http, token, f"/guilds/{guild_id}/roles")
    return (channels if isinstance(channels, list) else []), (roles if isinstance(roles, list) else [])


def orders_of(channels: list[dict], rooms: dict[str, str]) -> dict[str, str]:
    """Room ID → its place in Discord's order, for the guild's bridged rooms."""
    return {rooms[dcid]: order for dcid, order in channel_orders(channels).items() if dcid in rooms}


# The pack event clients read most (MSC2545), and the banner's (MSC4221).
PACK_EVENT = "im.ponies.room_emotes"
BANNER_EVENT = "page.codeberg.everypizza.room.banner"
ROLES_EVENT = "com.miscord.roles"
OVERRIDES_EVENT = "com.miscord.overrides"
ROLE_ROOM_TYPE = "com.miscord.role"
# On roles we wrote: the owner's Miscord writes them into power levels.
FROM_BRIDGE = "com.miscord.from_bridge"
# A Discord person's ghost, linked to who they are here, keyed by their
# Discord ID (a state key that looks like a user ID is only theirs to set).
GHOST_LINK = "com.miscord.discord.member"


async def close_private(http: aiohttp.ClientSession, db: sqlite3.Connection, guild_id: str,
                        channels: list[dict], roles: list[dict], rooms: dict[str, str]) -> set[str]:
    """The guild's rooms not everyone sees on Discord, new ones closed now
    (invite only) until their role rooms open them."""
    if roles:
        for channel in channels:
            room = rooms.get(channel.get("id"))
            who = viewers(guild_id, channel, roles) if room else None
            if who is None or db.execute("SELECT 1 FROM private_rooms WHERE room=?", (room,)).fetchone():
                continue
            if await put_state(http, room, "m.room.join_rules", {"join_rule": "invite"}):
                with db:
                    db.execute("INSERT OR REPLACE INTO private_rooms VALUES (?, ?, ?, 0)", (room, guild_id, json.dumps(who)))
    return {room for (room,) in db.execute("SELECT room FROM private_rooms WHERE guild_id=?", (guild_id,))}


async def bring_overrides(http: aiohttp.ClientSession, guild_id: str, channels: list[dict],
                          roles: list[dict], rooms: dict[str, str]):
    """Each channel's overwrites for roles, as Miscord's overrides, where it has none."""
    kept = {r["id"] for r in roles if not r.get("managed")}
    for channel in channels:
        room = rooms.get(channel.get("id"))
        if room is None or (content := channel_overrides(guild_id, channel, kept)) is None:
            continue
        if await state_of(http, room, OVERRIDES_EVENT) is None:
            await put_state(http, room, OVERRIDES_EVENT, content)


async def ensure_ghost(http: aiohttp.ClientSession, user_id: str, name: str | None):
    """A Discord person's ghost made now if the bridge hasn't yet (it makes
    them as they post), so it can hold a role room."""
    body = {"type": "m.login.application_service", "username": user_id[1:].split(":", 1)[0], "inhibit_login": True}
    try:
        async with http.post(f"{SYNAPSE}/_matrix/client/v3/register", json=body,
                             headers={"Authorization": f"Bearer {AS_TOKEN}"}) as r:
            if r.status != 200:
                return  # M_USER_IN_USE: there already
        if name:
            await matrix(http, "PUT", f"/_matrix/client/v3/profile/{quoted(user_id)}/displayname?user_id={quoted(user_id)}",
                         {"displayname": name})
    except (aiohttp.ClientError, Refused) as e:
        log.info("making %s: %s", user_id, e)


def is_ghost(user_id: str) -> bool:
    return user_id.startswith("@discord_") and user_id.endswith(f":{DOMAIN}")


async def make_role_room(http: aiohttp.ClientSession, owner: str, guild_name: str, role: dict,
                         holders: list[str], names: dict[str, str]) -> str | None:
    """A role's hidden room, as Miscord makes them, with its ghosts in it and
    everyone else holding it (and the owner) invited."""
    name = (role.get("name") or "role").strip()
    try:
        made = await matrix(http, "POST", "/_matrix/client/v3/createRoom", {
            "preset": "private_chat", "name": name, "topic": f"Who has the {name} role in {guild_name}",
            "creation_content": {"type": ROLE_ROOM_TYPE},
            # Nobody talks in it; only admins change who's in it.
            "power_level_content_override": {"events_default": 100, "invite": 100, "kick": 100},
            "invite": [owner],
        })
    except Refused as e:
        log.warning("couldn't make a room for the %s role: %s", name, e.error)
        return None
    room = made["room_id"]
    levels = await state_of(http, room, "m.room.power_levels") or {}
    if (content := raised(levels, owner)) is not None:
        await put_state(http, room, "m.room.power_levels", content)
    for user in holders:
        if user == owner:
            continue
        try:
            if is_ghost(user):
                await ensure_ghost(http, user, names.get(user))
            await matrix(http, "POST", f"/_matrix/client/v3/rooms/{quoted(room)}/invite", {"user_id": user})
            if is_ghost(user):
                await matrix(http, "POST", f"/_matrix/client/v3/join/{quoted(room)}?user_id={quoted(user)}", {})
        except Refused as e:
            log.info("putting %s in the %s role room: %s", user, name, e.error)
    return room


async def open_private(http: aiohttp.ClientSession, db: sqlite3.Connection, owner: str, guild_id: str,
                       space: str, names: dict[str, str] | None = None):
    """Opens the guild's closed rooms to the roles that see them on Discord,
    through role rooms made for those roles. A room no role of ours sees
    (only administrators, or roles not in the server's roles) stays invite
    only."""
    rows = db.execute("SELECT room, roles FROM private_rooms WHERE guild_id=? AND opened=0", (guild_id,)).fetchall()
    if not rows:
        return
    config = await state_of(http, space, ROLES_EVENT)
    if not config or not isinstance(config.get("roles"), list):
        return
    by_id = {r.get("id"): r for r in config["roles"] if isinstance(r, dict)}
    members = config.get("members") if isinstance(config.get("members"), dict) else {}
    guild_name = (await state_of(http, space, "m.room.name") or {}).get("name") or "the server"
    made = False
    for _, roles in rows:
        for role_id in json.loads(roles):
            role = by_id.get(role_id)
            if role is None or role.get("room"):
                continue
            holders = [user for user, ids in members.items() if role_id in (ids or [])]
            if room := await make_role_room(http, owner, guild_name, role, holders, names or {}):
                role["room"], made = room, True
    if made and not await put_state(http, space, ROLES_EVENT, {**config, FROM_BRIDGE: True}):
        return
    for room, roles in rows:
        allow = [by_id[r]["room"] for r in json.loads(roles) if (by_id.get(r) or {}).get("room")]
        rule = {"join_rule": "restricted", "allow": [{"type": "m.room_membership", "room_id": a} for a in allow]}
        if not allow or await put_state(http, room, "m.room.join_rules", rule):
            with db:
                db.execute("UPDATE private_rooms SET opened=1 WHERE room=?", (room,))


async def arrive_whole(http: aiohttp.ClientSession, db: sqlite3.Connection, owner: str, guild_id: str, space: str):
    """What the bridge leaves behind, brought over from Discord; see the top."""
    token = bot_token_of(owner)
    if not token:
        log.warning("no bot token for %s in the bridge's database: guild %s comes over bare", owner, guild_id)
        return
    guild = await discord_get(http, token, f"/guilds/{guild_id}")
    if not isinstance(guild, dict):
        return
    name = guild.get("name") or "Discord"
    remember_guild_name(db, guild_id, guild.get("name") or "")

    if (url := banner_url(guild)) and not (await state_of(http, space, BANNER_EVENT) or {}).get("url"):
        if mxc := await reupload(http, url, "banner.png"):
            await put_state(http, space, BANNER_EVENT, {"url": mxc})
    if (description := (guild.get("description") or "").strip()) and not (await state_of(http, space, "m.room.topic") or {}).get("topic"):
        await put_state(http, space, "m.room.topic", {"topic": description})

    existing = await state_of(http, space, PACK_EVENT)
    emoji, brought = [], brought_ids(existing)
    for e in guild.get("emojis") or []:
        if e.get("available") is False or not e.get("id") or e["id"] in brought:
            continue
        code = e.get("name") or "emoji"
        if mxc := await reupload(http, emoji_url(e), f"{code}.{'gif' if e.get('animated') else 'png'}"):
            mimetype = "image/gif" if e.get("animated") else "image/png"
            emoji.append((code, {"url": mxc, "body": f":{code}:", "info": {"mimetype": mimetype}, DISCORD_ID: e["id"]}))
    if (pack := merged_pack(existing, f"{name} emoji", "emoticon", emoji)) is not None:
        await put_state(http, space, PACK_EVENT, pack)

    existing = await state_of(http, space, PACK_EVENT, "stickers")
    stickers, brought = [], brought_ids(existing)
    for s in await discord_get(http, token, f"/guilds/{guild_id}/stickers") or []:
        if not (url := sticker_url(s)) or s.get("available") is False or s.get("id") in brought:
            continue
        label = s.get("name") or "sticker"
        if mxc := await reupload(http, url, f"{label}.{url.rsplit('.', 1)[1].split('?')[0]}"):
            stickers.append((label, {"url": mxc, "body": s.get("description") or label, DISCORD_ID: s["id"]}))
    if (pack := merged_pack(existing, f"{name} stickers", "sticker", stickers)) is not None:
        await put_state(http, space, PACK_EVENT, pack, "stickers")

    channels, roles = await discord_layout(http, token, guild_id)
    members = await guild_members(http, token, guild_id)
    if roles and await state_of(http, space, ROLES_EVENT) is None:
        await put_state(http, space, ROLES_EVENT, {**roles_config(guild_id, roles, members), FROM_BRIDGE: True})
    rooms = guild_rooms(db, guild_id)
    await bring_overrides(http, guild_id, channels, roles, rooms)
    names = {ghost(u["id"]): u.get("global_name") or u.get("username") or ""
             for m in members if (u := m.get("user") or {}).get("id")}
    await open_private(http, db, owner, guild_id, space, names)
    events = await bring_events(http, token, guild_id, space, rooms)
    log.info("guild %s arrived whole: %d emoji, %d stickers, %d events", guild_id, len(emoji), len(stickers), events)


async def sweep(app: web.Application):
    """Goes over the servers brought over now and then; see the top."""
    while True:
        await asyncio.sleep(SWEEP_SECONDS)
        for guild_id, owner, space in app["db"].execute("SELECT guild_id, user_id, space FROM brought_over").fetchall():
            try:
                await go_over(app, owner, guild_id, space)
            except Exception as e:  # noqa: BLE001: one server's trouble mustn't stop the rest
                log.warning("going over guild %s: %s", guild_id, e)


async def go_over(app: web.Application, owner: str, guild_id: str, space: str, tidy: bool = False):
    """Discord's layout on our side: channels in order, private ones closed
    (and opened through role rooms), the rest suggested, their overrides."""
    http, db = app["http"], app["db"]
    channels, roles = await discord_layout(http, bot_token_of(owner), guild_id)
    rooms = guild_rooms(db, guild_id)
    rooms.update(await make_voice_channels(http, db, owner, guild_id, space, channels, rooms))
    private = await close_private(http, db, guild_id, channels, roles, rooms)
    await make_miscord_server(http, owner, space, orders_of(channels, rooms), tidy=tidy, private=private)
    if not tidy:
        await bring_overrides(http, guild_id, channels, roles, rooms)
        await open_private(http, db, owner, guild_id, space)
        if (token := bot_token_of(owner)) and (events := await bring_events(http, token, guild_id, space, rooms)):
            log.info("guild %s: %d events brought over", guild_id, events)


def in_background(app: web.Application, work) -> None:
    task = asyncio.ensure_future(work)
    app["tasks"].add(task)
    task.add_done_callback(app["tasks"].discard)
    task.add_done_callback(lambda t: t.cancelled() or t.exception() is None
                           or log.warning("bringing the rest over: %s", t.exception()))


async def bring_over(app: web.Application, user: str, body: dict) -> dict:
    guild_id = body.get("guild_id")
    if not isinstance(guild_id, str) or not guild_id.isdigit():
        raise Refused(400, "M_BAD_JSON", "guild_id is needed")
    current = await status(app, user)
    if not current["signed_in"]:
        raise Refused(400, "COM_MISCORD_NOT_SIGNED_IN", "Give the bridge your bot first")
    guild = next((g for g in current["guilds"] if g["id"] == guild_id), None)
    if guild is None:
        raise Refused(404, "M_NOT_FOUND", "Your bot isn't in that server: add it with its invite link first")
    row = app["db"].execute("SELECT user_id FROM brought_over WHERE guild_id=?", (guild_id,)).fetchone()
    if row and row[0] != user:
        raise Refused(403, "M_FORBIDDEN", f"{row[0]} has brought that server over already: ask them to invite you")
    code, answer = await bridge(app["http"], "POST", f"guilds/{guild_id}", user, {"auto_create_channels": True})
    space = answer.get("mxid")
    if code not in (200, 201) or not space:
        raise Refused(502, "M_UNKNOWN", "The bridge couldn't bring the server over: " + (answer.get("error") or f"it answered {code}"))
    with app["db"]:
        app["db"].execute("INSERT OR REPLACE INTO brought_over VALUES (?, ?, ?, ?)", (guild_id, user, space, int(time.time())))
    log.info("%s brought guild %s over as %s", user, guild_id, space)
    await go_over(app, user, guild_id, space, tidy=True)
    in_background(app, arrive_whole(app["http"], app["db"], user, guild_id, space))
    in_background(app, set_up_commands(app, user, guild_id))
    return {"space": space}


# Moving people over: their own links, `/miscord`, claims, the count.

MISCORD_COMMAND = {"name": "miscord", "description": "Get your own link to this server on Miscord", "type": 1}
LINK_TEXT = ("Here's your own link to **{guild}** on Miscord: {link}\n"
             "It's only for you: it brings your name, your roles and the channels you're in along.")
ANNOUNCEMENT = ("**{guild} is moving to Miscord.** Type `/miscord` to get your own link: it brings your name, "
                "your roles and the channels you're in along. Until everyone's over, what's said on either side "
                "shows on both.")
ANNOUNCEMENT_BY_DM = ("**{guild} is moving to Miscord.** Look out for a DM from me with your own link: it brings "
                      "your name, your roles and the channels you're in along. Until everyone's over, what's said "
                      "on either side shows on both.")
MOVED_NOTICE = ("**{guild} has moved to Miscord**, so it's read only here now. Type `/miscord` to get your own "
                "link; what's said there still shows here.")


def join_link(code: str) -> str:
    return f"{PUBLIC_URL}/join/{code}"


def invite_code(db: sqlite3.Connection, guild_id: str, user: dict) -> str:
    """The Discord person's own link code, made the first time it's asked for."""
    name = user.get("global_name") or user.get("username") or "someone"
    row = db.execute("SELECT code FROM invites WHERE guild_id=? AND discord_id=?", (guild_id, user["id"])).fetchone()
    with db:
        if row:
            db.execute("UPDATE invites SET name=?, avatar_url=? WHERE code=?", (name, avatar_of(user), row[0]))
            return row[0]
        code = secrets.token_urlsafe(12)
        db.execute("INSERT INTO invites (code, guild_id, discord_id, name, avatar_url, created) VALUES (?, ?, ?, ?, ?, ?)",
                   (code, guild_id, user["id"], name, avatar_of(user), int(time.time())))
    return code


def guild_name(db: sqlite3.Connection, guild_id: str) -> str:
    row = db.execute("SELECT name FROM guild_names WHERE guild_id=?", (guild_id,)).fetchone()
    return row[0] if row else "This server"


def remember_guild_name(db: sqlite3.Connection, guild_id: str, name: str):
    if name:
        with db:
            db.execute("INSERT OR REPLACE INTO guild_names VALUES (?, ?)", (guild_id, name))


def private_reply(text: str) -> dict:
    """An answer to a command only its sender sees."""
    return {"type": 4, "data": {"content": text, "flags": 64}}


def answer_interaction(db: sqlite3.Connection, event: dict) -> dict:
    """What we answer something Discord sends us: its ping, and `/miscord`
    with the sender's own link."""
    if event.get("type") == 1:
        return {"type": 1}
    if event.get("type") != 2 or (event.get("data") or {}).get("name") != MISCORD_COMMAND["name"]:
        return private_reply("I only know /miscord.")
    guild_id, user = event.get("guild_id"), (event.get("member") or {}).get("user")
    if not guild_id or not isinstance(user, dict) or not user.get("id"):
        return private_reply("Use /miscord in the server that's moving.")
    if not db.execute("SELECT 1 FROM brought_over WHERE guild_id=?", (guild_id,)).fetchone():
        return private_reply("This server isn't on Miscord yet.")
    return private_reply(LINK_TEXT.format(guild=guild_name(db, guild_id), link=join_link(invite_code(db, guild_id, user))))


def verified(public_key: str, signature: str, timestamp: str, body: bytes) -> bool:
    """Whether Discord signed this, with the application's key."""
    try:
        Ed25519PublicKey.from_public_bytes(bytes.fromhex(public_key)).verify(bytes.fromhex(signature), timestamp.encode() + body)
        return True
    except (ValueError, InvalidSignature):
        return False


async def interactions(request: web.Request) -> web.Response:
    db = request.app["db"]
    row = db.execute("SELECT public_key FROM apps WHERE app_id=?", (request.match_info["app_id"],)).fetchone()
    body = await request.read()
    if row is None or not verified(row[0], request.headers.get("X-Signature-Ed25519", ""),
                                   request.headers.get("X-Signature-Timestamp", ""), body):
        return web.Response(status=401, text="invalid request signature")
    try:
        event = json.loads(body)
    except ValueError:
        return web.Response(status=400)
    return web.json_response(answer_interaction(db, event) if isinstance(event, dict) else {"type": 1})


async def set_up_commands(app: web.Application, owner: str, guild_id: str) -> bool:
    """Points the bot's application at us for `/miscord` and adds the command
    to the guild: whether Discord took both. Discord checks the endpoint
    answers from the internet before taking it."""
    http, db = app["http"], app["db"]
    token = bot_token_of(owner)
    me = await discord_get(http, token, "/applications/@me") if token else None
    if not isinstance(me, dict) or not me.get("id") or not me.get("verify_key"):
        return False
    app_id, url = str(me["id"]), f"{PUBLIC_URL}/interactions/{me['id']}"
    with db:
        db.execute("INSERT INTO apps VALUES (?, ?, 0) ON CONFLICT(app_id) DO UPDATE SET public_key=excluded.public_key",
                   (app_id, me["verify_key"]))
    ok = me.get("interactions_endpoint_url") == url
    if not ok:
        code, _ = await discord_send(http, token, "PATCH", "/applications/@me", {"interactions_endpoint_url": url})
        ok = code == 200
        if not ok:
            log.warning("Discord won't send /miscord to %s: is it reachable from the internet?", url)
    code, _ = await discord_send(http, token, "PUT", f"/applications/{app_id}/guilds/{guild_id}/commands", [MISCORD_COMMAND])
    ok = ok and code == 200
    with db:
        db.execute("UPDATE apps SET endpoint_ok=? WHERE app_id=?", (int(ok), app_id))
    return ok


def commands_work(db: sqlite3.Connection, owner: str) -> bool:
    row = db.execute("SELECT a.endpoint_ok FROM bots b JOIN apps a ON a.app_id=b.app_id WHERE b.user_id=?", (owner,)).fetchone()
    return bool(row and row[0])


MEMBER_COUNT_SECONDS = 600


async def member_count(app: web.Application, token: str | None, guild_id: str) -> int:
    """Discord's people in the guild, bots left out; counted every ten minutes at most."""
    counted = app["member_counts"].get(guild_id)
    if counted and time.time() - counted[0] < MEMBER_COUNT_SECONDS:
        return counted[1]
    members = await guild_members(app["http"], token, guild_id) if token else []
    count = sum(1 for m in members if not (m.get("user") or {}).get("bot"))
    if members:
        app["member_counts"][guild_id] = (time.time(), count)
    return count


async def moved(app: web.Application, user: str, body: dict) -> dict:
    db = app["db"]
    guild_id, _ = owned(db, user, body)
    people = db.execute("SELECT name, user_id FROM invites WHERE guild_id=? AND user_id IS NOT NULL ORDER BY claimed DESC",
                        (guild_id,)).fetchall()
    invited = db.execute("SELECT COUNT(*) FROM invites WHERE guild_id=?", (guild_id,)).fetchone()[0]
    read_only_now = db.execute("SELECT 1 FROM read_only WHERE guild_id=?", (guild_id,)).fetchone() is not None
    return {
        "members": await member_count(app, bot_token_of(user), guild_id),
        "invited": invited,
        "moved": len(people),
        "people": [{"name": name, "user_id": who} for name, who in people[:100]],
        "read_only": read_only_now,
        "commands": commands_work(db, user),
    }


async def post_notice(app: web.Application, token: str, guild_id: str, text: str) -> bool:
    """Posts in the guild's system channel, or its first text channel."""
    http = app["http"]
    guild = await discord_get(http, token, f"/guilds/{guild_id}")
    if not isinstance(guild, dict):
        return False
    remember_guild_name(app["db"], guild_id, guild.get("name") or "")
    channel = guild.get("system_channel_id")
    if not channel:
        channels, _ = await discord_layout(http, token, guild_id)
        orders = channel_orders(channels)
        writable = sorted((c for c in channels if c.get("type") in (0, 5)), key=lambda c: orders.get(c["id"], ""))
        channel = writable[0]["id"] if writable else None
    if not channel:
        return False
    code, _ = await discord_send(http, token, "POST", f"/channels/{channel}/messages",
                                 {"content": text.format(guild=guild.get("name") or "This server")})
    return code == 200


async def announce(app: web.Application, user: str, body: dict) -> dict:
    guild_id, _ = owned(app["db"], user, body)
    token = bot_token_of(user)
    if not token:
        raise Refused(400, "COM_MISCORD_NOT_SIGNED_IN", "Give the bridge your bot first")
    commands = await set_up_commands(app, user, guild_id)
    if not await post_notice(app, token, guild_id, ANNOUNCEMENT if commands else ANNOUNCEMENT_BY_DM):
        raise Refused(502, "M_UNKNOWN", "The bot couldn't post in the Discord server")
    return await moved(app, user, body)


async def send_links(app: web.Application, user: str, body: dict) -> dict:
    """Sends everyone on Discord who hasn't moved their own link, in a DM, a
    second apart (in the background): how many it'll send."""
    db, http = app["db"], app["http"]
    guild_id, _ = owned(db, user, body)
    token = bot_token_of(user)
    if not token:
        raise Refused(400, "COM_MISCORD_NOT_SIGNED_IN", "Give the bridge your bot first")
    guild = await discord_get(http, token, f"/guilds/{guild_id}")
    name = (guild or {}).get("name") or guild_name(db, guild_id)
    remember_guild_name(db, guild_id, name)
    done = {d for (d,) in db.execute("SELECT discord_id FROM invites WHERE guild_id=? AND (user_id IS NOT NULL OR dm_sent IS NOT NULL)",
                                     (guild_id,))}
    people = [u for m in await guild_members(http, token, guild_id)
              if (u := m.get("user") or {}).get("id") and not u.get("bot") and u["id"] not in done]

    async def send():
        sent = failed = 0
        for person in people:
            code = invite_code(db, guild_id, person)
            status_code, dm = await discord_send(http, token, "POST", "/users/@me/channels", {"recipient_id": person["id"]})
            if status_code == 200 and isinstance(dm, dict):
                status_code, _ = await discord_send(http, token, "POST", f"/channels/{dm['id']}/messages",
                                                    {"content": LINK_TEXT.format(guild=name, link=join_link(code))})
            if status_code == 200:
                sent += 1
                with db:
                    db.execute("UPDATE invites SET dm_sent=? WHERE code=?", (int(time.time()), code))
            else:
                failed += 1
            await asyncio.sleep(1)
        log.info("guild %s: sent %d links, %d couldn't be sent", guild_id, sent, failed)

    in_background(app, send())
    return {"sending": len(people)}


async def read_only(app: web.Application, user: str, body: dict) -> dict:
    """Makes Discord's side read only (sending denied to @everyone in every
    text channel, the bot still allowed, so the owner and Miscord's webhooks
    still post), or opens it again as it was."""
    db, http = app["db"], app["http"]
    guild_id, _ = owned(db, user, body)
    token = bot_token_of(user)
    bot = bot_of(db, user)
    if not token or not bot:
        raise Refused(400, "COM_MISCORD_NOT_SIGNED_IN", "Give the bridge your bot first")
    channels = await discord_get(http, token, f"/guilds/{guild_id}/channels")
    if not isinstance(channels, list):
        raise Refused(502, "M_UNKNOWN", "Couldn't ask Discord for the server's channels")
    by_id = {c["id"]: c for c in channels}
    done = {c: (d, b) for c, d, b in db.execute("SELECT channel_id, denied, bot_overwrite FROM read_only WHERE guild_id=?", (guild_id,))}
    tried = failed = 0
    if body.get("on") is True:
        for channel in channels:
            if channel.get("type") not in WRITABLE_TYPES or channel["id"] in done:
                continue
            tried += 1
            overwrite, denied = read_only_overwrite(channel, guild_id)
            code, _ = await discord_send(http, token, "PUT", f"/channels/{channel['id']}/permissions/{guild_id}", overwrite)
            if code not in (200, 204):
                failed += 1
                continue
            has_own = any(o.get("id") == bot[0] for o in channel.get("permission_overwrites") or [])
            if not has_own:
                code, _ = await discord_send(http, token, "PUT", f"/channels/{channel['id']}/permissions/{bot[0]}",
                                             {"type": 1, "allow": str(SENDING), "deny": "0"})
            with db:
                db.execute("INSERT OR REPLACE INTO read_only VALUES (?, ?, ?, ?)",
                           (guild_id, channel["id"], denied, int(not has_own and code in (200, 204))))
        if tried and failed == tried:
            raise Refused(403, "COM_MISCORD_BOT_PERMISSIONS",
                          "The bot may not change the channels' permissions on Discord. Add it to the server again "
                          "with its invite link, which now asks for Manage Permissions, and try again.")
        if tried > failed:
            await post_notice(app, token, guild_id, MOVED_NOTICE)
    else:
        for channel_id, (denied, bot_overwrite) in done.items():
            if (channel := by_id.get(channel_id)) is not None:
                code, _ = await discord_send(http, token, "PUT", f"/channels/{channel_id}/permissions/{guild_id}",
                                             reopened_overwrite(channel, guild_id, denied))
                if code not in (200, 204):
                    continue
                if bot_overwrite:
                    await discord_send(http, token, "DELETE", f"/channels/{channel_id}/permissions/{bot[0]}")
            with db:
                db.execute("DELETE FROM read_only WHERE guild_id=? AND channel_id=?", (guild_id, channel_id))
    return await moved(app, user, body)


async def registration_token(http: aiohttp.ClientSession) -> str | None:
    """A one-use registration token from MAS's admin API, good for a month."""
    if REGISTRATION != "token" or not (MAS_CLIENT_ID and MAS_CLIENT_SECRET):
        return None
    try:
        async with http.post(f"{MAS_URL}/oauth2/token", data={"grant_type": "client_credentials", "scope": "urn:mas:admin"},
                             auth=aiohttp.BasicAuth(MAS_CLIENT_ID, MAS_CLIENT_SECRET)) as r:
            if r.status != 200:
                log.warning("MAS wouldn't give us an admin token: %s", r.status)
                return None
            access = (await r.json(content_type=None))["access_token"]
        expires = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 30 * 86400))
        async with http.post(f"{MAS_ADMIN_URL}/api/admin/v1/user-registration-tokens",
                             json={"usage_limit": 1, "expires_at": expires},
                             headers={"Authorization": f"Bearer {access}"}) as r:
            if r.status not in (200, 201):
                log.warning("MAS wouldn't make a registration token: %s %s", r.status, await r.text())
                return None
            return (await r.json(content_type=None))["data"]["attributes"]["token"]
    except (aiohttp.ClientError, ValueError, KeyError, TypeError) as e:
        log.warning("couldn't get a registration token from MAS: %s", e)
        return None


async def join_info(app: web.Application, code: str) -> dict:
    db = app["db"]
    row = db.execute("SELECT guild_id, name, avatar_url, registration_token, user_id FROM invites WHERE code=?",
                     (code,)).fetchone()
    if row is None or not db.execute("SELECT 1 FROM brought_over WHERE guild_id=?", (row[0],)).fetchone():
        raise Refused(404, "M_NOT_FOUND", "That link isn't known here")
    guild_id, name, avatar, token, claimed_by = row
    if token is None and claimed_by is None and (token := await registration_token(app["http"])):
        with db:
            db.execute("UPDATE invites SET registration_token=? WHERE code=?", (token, code))
    return {
        "server": DOMAIN,
        "guild": guild_name(db, guild_id),
        "name": name,
        "avatar_url": avatar,
        "registration": REGISTRATION,
        "registration_token": token if claimed_by is None else None,
        "claimed": claimed_by is not None,
        "download_url": DOWNLOAD_URL,
    }


def join_page(info: dict, link: str) -> str:
    """The link's page, for whoever opens it in a browser."""
    from html import escape as e
    avatar = f'<img class="face" src="{e(info["avatar_url"])}" alt="">' if info["avatar_url"] else ""
    if info["claimed"]:
        steps = f"<p>This link has been used. {e(info['guild'])} is waiting in Miscord.</p>"
    else:
        token = info["registration_token"]
        code = (f'<p>Your invite code, if Miscord asks for one: <code>{e(token)}</code></p>' if token else "")
        closed = info["registration"] == "closed"
        steps = f"""
<ol>
  <li><a class="button" href="{e(info['download_url'])}">Get Miscord</a></li>
  <li>{"Ask the server's admin for an account on" if closed else "Paste this link into Miscord's sign-in screen to make your account on"}
      <b>{e(info['server'])}</b>{"" if closed else ": it fills in the server for you"}.</li>
  <li>Once you're in, Miscord takes you to {e(info['guild'])}. Already have an account on {e(info['server'])}?
      Paste this link into <b>+</b> → <b>Join a server</b>.</li>
</ol>
{code}
<p class="link"><code>{e(link)}</code></p>"""
    return f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>{e(info['guild'])} on Miscord</title>
<style>
:root {{ color-scheme: light dark; --bg: #f2f3f5; --card: #fff; --text: #1e1f22; --muted: #5c5e66; --accent: #5865f2; }}
@media (prefers-color-scheme: dark) {{ :root {{ --bg: #1e1f22; --card: #2b2d31; --text: #f2f3f5; --muted: #b5bac1; }} }}
body {{ margin: 0; background: var(--bg); color: var(--text); font: 16px/1.5 system-ui, sans-serif; }}
main {{ max-width: 34rem; margin: 3rem auto; padding: 1.5rem; background: var(--card); border-radius: 12px; }}
.face {{ width: 64px; height: 64px; border-radius: 50%; }}
.button {{ display: inline-block; padding: .4rem 1rem; border-radius: 6px; background: var(--accent); color: #fff; text-decoration: none; }}
li {{ margin: .6rem 0; }} code {{ word-break: break-all; }} .link {{ color: var(--muted); font-size: .9em; }}
</style></head>
<body><main>
{avatar}
<h1>Hi {e(info['name'])}!</h1>
<p><b>{e(info['guild'])}</b> is moving to Miscord, and this link is yours: it brings your name, your roles and the
channels you're in along.</p>
{steps}
</main></body></html>"""


async def join(request: web.Request) -> web.Response:
    code = request.match_info["code"]
    as_json = code.endswith(".json")
    code = code.removesuffix(".json")
    try:
        info = await join_info(request.app, code)
    except Refused as e:
        if as_json:
            return web.json_response({"errcode": e.errcode, "error": e.error}, status=e.status)
        return web.Response(status=e.status, text=e.error)
    if as_json:
        return web.json_response(info, headers={"Access-Control-Allow-Origin": "*"})
    return web.Response(text=join_page(info, join_link(code)), content_type="text/html")


async def claim(app: web.Application, user: str, body: dict) -> dict:
    """`user` claims a Discord person's link: their ghost is linked to them,
    its roles are theirs, and they're invited to the server and its role
    rooms."""
    db, http = app["db"], app["http"]
    code = body.get("code")
    if not isinstance(code, str) or not code:
        raise Refused(400, "M_BAD_JSON", "code is needed")
    row = db.execute("SELECT guild_id, discord_id, user_id FROM invites WHERE code=?", (code,)).fetchone()
    if row is None:
        raise Refused(404, "M_NOT_FOUND", "That link isn't known here")
    guild_id, discord_id, claimed_by = row
    if claimed_by is not None and claimed_by != user:
        raise Refused(403, "M_FORBIDDEN", "Someone else has used that link already")
    server = db.execute("SELECT space FROM brought_over WHERE guild_id=?", (guild_id,)).fetchone()
    if server is None:
        raise Refused(404, "M_NOT_FOUND", "That server isn't on Miscord any more")
    space, ghost_id = server[0], ghost(discord_id)
    with db:
        db.execute("UPDATE invites SET user_id=?, claimed=COALESCE(claimed, ?) WHERE code=?", (user, int(time.time()), code))
    await put_state(http, space, GHOST_LINK, {"user_id": user, "ghost": ghost_id}, discord_id)
    role_rooms = []
    config = await state_of(http, space, ROLES_EVENT)
    if config and isinstance(config.get("members"), dict) and isinstance(config.get("roles"), list):
        theirs = config["members"].get(ghost_id) or []
        mine = config["members"].get(user) or []
        held = mine + [r for r in theirs if r not in mine]
        if held != mine:
            config["members"][user] = held
            await put_state(http, space, ROLES_EVENT, {**config, FROM_BRIDGE: True})
        role_rooms = [r["room"] for r in config["roles"] if isinstance(r, dict) and r.get("id") in held and r.get("room")]
    for room in [space, *role_rooms]:
        try:
            await matrix(http, "POST", f"/_matrix/client/v3/rooms/{quoted(room)}/invite", {"user_id": user})
        except Refused as e:
            log.info("inviting %s to %s: %s", user, room, e.error)  # there already, most likely
    log.info("%s claimed Discord person %s in guild %s", user, discord_id, guild_id)
    return {"space": space, "guild": guild_name(db, guild_id)}


async def handle(request: web.Request, action) -> web.Response:
    try:
        try:
            body = await request.json()
        except ValueError:
            raise Refused(400, "M_NOT_JSON", "The body isn't JSON")
        if not isinstance(body, dict):
            raise Refused(400, "M_BAD_JSON", "The body isn't a JSON object")
        user = await user_of(request.app["http"], body)
        result = await action(request.app, user, body)
    except Refused as e:
        return web.json_response({"errcode": e.errcode, "error": e.error}, status=e.status)
    return web.json_response(result)


async def health(_: web.Request) -> web.Response:
    return web.Response(text="ok")


async def lifecycle(app: web.Application):
    # Bringing a big server over makes a room for each of its channels.
    app["http"] = aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=600))
    app["db"] = open_db(DB)
    app["tasks"] = set()
    app["member_counts"] = {}
    in_background(app, sweep(app))
    yield
    for task in list(app["tasks"]):
        task.cancel()
    app["db"].close()
    await app["http"].close()


def make_app() -> web.Application:
    app = web.Application(client_max_size=16 * 1024)
    app.cleanup_ctx.append(lifecycle)
    actions = {
        "status": lambda a, u, _: status(a, u),
        "check": check,
        "sign_in": sign_in,
        "bring_over": bring_over,
        "sign_out": sign_out,
        "relays": relays,
        "moved": moved,
        "announce": announce,
        "send_links": send_links,
        "read_only": read_only,
        "claim": claim,
    }
    for name, action in actions.items():
        app.router.add_post(f"/discord/{name}", lambda r, a=action: handle(r, a))
    app.router.add_get("/discord/health", health)
    app.router.add_get("/discord/join/{code}", join)
    app.router.add_post("/discord/interactions/{app_id}", interactions)
    return app


def main():
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    web.run_app(make_app(), port=PORT, access_log=None, print=None)


if __name__ == "__main__":
    main()
