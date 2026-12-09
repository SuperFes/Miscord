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

    POST /discord/status     {"openid_token"}                 -> status
    POST /discord/check      {"openid_token", "token"}        -> {"bot", "missing", "invite_url"}
    POST /discord/sign_in    {"openid_token", "token"}        -> status
    POST /discord/bring_over {"openid_token", "guild_id"}     -> {"space"}
    POST /discord/sign_out   {"openid_token"}                 -> status

A status is {"signed_in", "connected", "bot": {"id", "name", "avatar_url"} or
null, "invite_url" or null, "guilds": [{"id", "name", "icon", "space"}]},
icon an mxc:// URI or "", space the server's room ID once brought over.
"""

import json
import logging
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
DB = os.environ.get("DISCORDSETUP_DB", "/data/discordsetup.db")
PORT = int(os.environ.get("DISCORDSETUP_PORT", "8080"))
DISCORD_API = os.environ.get("DISCORD_API", "https://discord.com/api/v10")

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
    try:
        db = sqlite3.connect(f"file:{BRIDGE_DB}?mode=ro", uri=True, timeout=5)
        try:
            row = db.execute('SELECT space_room FROM "user" WHERE mxid=?', (user,)).fetchone()
        finally:
            db.close()
    except sqlite3.Error as e:
        log.warning("couldn't read the bridge's database: %s", e)
        return None
    return row[0] if row and row[0] else None


def quoted(room: str) -> str:
    return urllib.parse.quote(room, safe="")


async def make_miscord_server(http: aiohttp.ClientSession, owner: str, space: str):
    """The bridged server as a Miscord server for `owner`; see the top."""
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
                    try:
                        create = await matrix(http, "GET", f"/_matrix/client/v3/rooms/{quoted(child)}/state/m.room.create/")
                        if create.get("type") == "m.space":
                            categories.append(child)
                    except Refused:
                        pass
            if (content := suggested(event["content"])) is not None:
                await matrix(http, "PUT", f"/_matrix/client/v3/rooms/{quoted(parent)}/state/m.space.child/{quoted(child)}", content)
    for room in rooms:
        try:
            levels = await matrix(http, "GET", f"/_matrix/client/v3/rooms/{quoted(room)}/state/m.room.power_levels/")
            if (content := raised(levels, owner)) is not None:
                await matrix(http, "PUT", f"/_matrix/client/v3/rooms/{quoted(room)}/state/m.room.power_levels/", content)
        except Refused as e:
            log.warning("couldn't make %s an admin of %s: %s", owner, room, e.error)
    if (mine := personal_space(owner)) is not None:
        for step in (
            ("PUT", f"/_matrix/client/v3/rooms/{quoted(mine)}/state/m.space.child/{quoted(space)}", {}),
            ("POST", f"/_matrix/client/v3/rooms/{quoted(mine)}/kick", {"user_id": owner, "reason": "Brought over into Miscord"}),
        ):
            try:
                await matrix(http, *step)
            except Refused as e:
                log.info("tidying the bridge's own space: %s", e.error)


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
    await make_miscord_server(app["http"], user, space)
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
    yield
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
