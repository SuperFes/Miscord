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
and its roles, with their colours, what they may do and who has them (the
Discord people's ghosts). What the server has already is kept: an order,
pack image, banner or roles set on our side aren't overwritten.

Every ten minutes it goes over the servers brought over again, so channels
made on Discord later are suggested, in their place, and their owner's too.

    POST /discord/status     {"openid_token"}                 -> status
    POST /discord/check      {"openid_token", "token"}        -> {"bot", "missing", "invite_url"}
    POST /discord/sign_in    {"openid_token", "token"}        -> status
    POST /discord/bring_over {"openid_token", "guild_id"}     -> {"space"}
    POST /discord/sign_out   {"openid_token"}                 -> status
    POST /discord/relays     {"openid_token", "space"}        -> {"bridge_bot", "channels"}

A status is {"signed_in", "connected", "bot": {"id", "name", "avatar_url"} or
null, "invite_url" or null, "guilds": [{"id", "name", "icon", "space"}]},
icon an mxc:// URI or "", space the server's room ID once brought over.
"""

import asyncio
import json
import logging
import re
import os
import sqlite3
import time
import urllib.parse

import aiohttp
from aiohttp import web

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

# What the bot may do in a Discord server, asked for in its invite link:
# add reactions, view channels, send messages, manage messages (a moderator's
# delete on our side deletes there too), embed links, attach files, read
# message history, use external emoji, manage webhooks (our people's
# messages go out through them, with their names and pictures), create
# public threads, use external stickers, send messages in threads.
BOT_PERMISSIONS = sum(1 << bit for bit in (6, 10, 11, 13, 14, 15, 16, 18, 29, 35, 37, 38))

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
        """
    )
    return db


def invite_url(app_id: str) -> str:
    query = urllib.parse.urlencode({"client_id": app_id, "scope": "bot", "permissions": BOT_PERMISSIONS})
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
    discord = ping.get("discord") or {}
    signed_in = bool(discord.get("logged_in"))
    result = {"signed_in": signed_in, "connected": bool(discord.get("connected")), "bot": None, "invite_url": None, "guilds": []}
    if not signed_in:
        return result
    row = bot_of(db, user)
    if row and row[0] == discord.get("id"):
        result["bot"] = {"id": row[0], "name": row[2], "avatar_url": row[3]}
        result["invite_url"] = invite_url(row[1])
    elif discord.get("id"):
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
    space = body.get("space")
    if not isinstance(space, str) or not space.startswith("!"):
        raise Refused(400, "M_BAD_JSON", "space is needed")
    row = app["db"].execute("SELECT guild_id FROM brought_over WHERE space=? AND user_id=?", (space, user)).fetchone()
    if row is None:
        raise Refused(404, "M_NOT_FOUND", "You haven't brought that server over")
    try:
        db = sqlite3.connect(f"file:{BRIDGE_DB}?mode=ro", uri=True, timeout=5)
        try:
            channels = relay_channels(db, row[0])
        finally:
            db.close()
    except sqlite3.Error as e:
        log.warning("couldn't read the bridge's database: %s", e)
        raise Refused(502, "M_UNKNOWN", "Couldn't read the Discord bridge's database")
    return {"bridge_bot": f"@{BRIDGE_BOT}:{DOMAIN}", "channels": channels}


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
                              orders: dict[str, str] | None = None, tidy: bool = True):
    """The bridged server as a Miscord server for `owner`; see the top.
    `orders` are room ID → `m.space.child` order, set on links without one."""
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
            content = suggested(event["content"]) or dict(event["content"])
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


async def orders_for(http: aiohttp.ClientSession, token: str | None, guild_id: str) -> dict[str, str]:
    """Room ID → its place in Discord's order, for the guild's bridged rooms."""
    if not token:
        return {}
    channels = await discord_get(http, token, f"/guilds/{guild_id}/channels")
    if not isinstance(channels, list):
        return {}
    rooms = channel_rooms(guild_id)
    return {rooms[dcid]: order for dcid, order in channel_orders(channels).items() if dcid in rooms}


# The pack event clients read most (MSC2545), and the banner's (MSC4221).
PACK_EVENT = "im.ponies.room_emotes"
BANNER_EVENT = "page.codeberg.everypizza.room.banner"
ROLES_EVENT = "com.miscord.roles"


async def arrive_whole(http: aiohttp.ClientSession, owner: str, guild_id: str, space: str):
    """What the bridge leaves behind, brought over from Discord; see the top."""
    token = bot_token_of(owner)
    if not token:
        log.warning("no bot token for %s in the bridge's database: guild %s comes over bare", owner, guild_id)
        return
    guild = await discord_get(http, token, f"/guilds/{guild_id}")
    if not isinstance(guild, dict):
        return
    name = guild.get("name") or "Discord"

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
            emoji.append((code, {"url": mxc, "body": f":{code}:", DISCORD_ID: e["id"]}))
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

    if await state_of(http, space, ROLES_EVENT) is None:
        roles = await discord_get(http, token, f"/guilds/{guild_id}/roles")
        if isinstance(roles, list) and roles:
            config = roles_config(guild_id, roles, await guild_members(http, token, guild_id))
            await put_state(http, space, ROLES_EVENT, config)
    log.info("guild %s arrived whole: %d emoji, %d stickers", guild_id, len(emoji), len(stickers))


async def sweep(app: web.Application):
    """Goes over the servers brought over now and then; see the top."""
    while True:
        await asyncio.sleep(SWEEP_SECONDS)
        for guild_id, owner, space in app["db"].execute("SELECT guild_id, user_id, space FROM brought_over").fetchall():
            try:
                orders = await orders_for(app["http"], bot_token_of(owner), guild_id)
                await make_miscord_server(app["http"], owner, space, orders, tidy=False)
            except Exception as e:  # noqa: BLE001: one server's trouble mustn't stop the rest
                log.warning("going over guild %s: %s", guild_id, e)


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
    await make_miscord_server(app["http"], user, space, await orders_for(app["http"], bot_token_of(user), guild_id))
    in_background(app, arrive_whole(app["http"], user, guild_id, space))
    return {"space": space}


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
    }
    for name, action in actions.items():
        app.router.add_post(f"/discord/{name}", lambda r, a=action: handle(r, a))
    app.router.add_get("/discord/health", health)
    return app


def main():
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    web.run_app(make_app(), port=PORT, access_log=None, print=None)


if __name__ == "__main__":
    main()
