"""Invite links: a link to a server here that lets anyone in, and lets
someone without an account sign up with it, as Discord's invites.

Someone who may invite people to a server asks Miscord for a link: it
proves who they are with an OpenID token, and this service, whose bot
("Invite links") is in the server, checks they're a member allowed to
invite (the space's `invite` power level). The bot joins a server when
its first link is made, once Miscord has invited it.

A link has a code and, as Discord's, may run out after so many uses or so
long. Each carries a registration token of its own from MAS's admin API,
so whoever opens it can make an account on this server with it, without
asking anyone for a code; a link signs up at most INVITE_SIGNUPS_PER_LINK
people and for at most a month, whatever it's set to, so that one link
posted somewhere isn't open sign-up (0: links never sign anyone up).

Using a link (claiming it, signed in, here or on another server) invites
you to the server when it isn't open to all, and counts a use. Whoever
made a link, and whoever may change the server's settings, can end it.

    POST /invites/create {openid_token, space, max_uses?, expires_in?} -> a link
    POST /invites/list   {openid_token, space}                         -> {links}
    POST /invites/revoke {openid_token, code}                          -> {}
    POST /invites/claim  {openid_token, code}                          -> {space, name, via}
    GET  /invite/CODE         the link's page, for browsers
    GET  /invite/CODE.json    what the link says, for Miscord's sign-in screen
    GET  /invite/CODE/icon    the server's icon
"""

import asyncio
import ipaddress
import logging
import os
import re
import secrets
import sqlite3
import time
import urllib.parse
from html import escape

import aiohttp
from aiohttp import web

DOMAIN = os.environ["MISCORD_DOMAIN"]
SYNAPSE = os.environ.get("SYNAPSE_URL", "http://synapse:8008")
AS_TOKEN = os.environ["INVITES_AS_TOKEN"]
BOT = os.environ.get("INVITES_BOT", f"@_miscord_invites:{DOMAIN}")
PUBLIC = os.environ["INVITES_PUBLIC_URL"].rstrip("/")
DB = os.environ.get("INVITES_DB", "/data/invites.db")
PORT = int(os.environ.get("INVITES_PORT", "8080"))
REGISTRATION = os.environ.get("REGISTRATION", "token")
SIGNUPS_PER_LINK = int(os.environ.get("INVITE_SIGNUPS_PER_LINK", "25"))
MAS_URL = os.environ.get("MAS_URL", "http://mas:8080")
MAS_ADMIN_URL = os.environ.get("MAS_ADMIN_URL", "http://mas:8081")
MAS_CLIENT_ID = os.environ.get("MAS_CLIENT_ID", "")
MAS_CLIENT_SECRET = os.environ.get("MAS_CLIENT_SECRET", "")
# The box's sign-up page, when it has one: newcomers make their account there.
SIGNUP_URL = os.environ.get("SIGNUP_URL", "")
# The site (signup/), when the box has one: a link opened in a browser goes to its page.
SITE_URL = os.environ.get("SITE_URL", "").rstrip("/")
DOWNLOAD_URL = os.environ.get("DOWNLOAD_URL", "https://github.com/SuperFes/Miscord/releases/latest")

# Discord's choices.
EXPIRIES = {0, 1800, 3600, 6 * 3600, 12 * 3600, 86400, 7 * 86400, 30 * 86400}
MAX_USES = {0, 1, 5, 10, 25, 50, 100}
SIGNUP_LONGEST = 30 * 86400
LIVE_LINKS_EACH = 100
CODE_LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789"

log = logging.getLogger("invites")


class Refused(Exception):
    def __init__(self, status: int, errcode: str, error: str, **extra):
        self.status, self.errcode, self.error, self.extra = status, errcode, error, extra


def now() -> int:
    return int(time.time())


def open_db(path: str) -> sqlite3.Connection:
    db = sqlite3.connect(path)
    db.executescript("""
        CREATE TABLE IF NOT EXISTS links (
            code TEXT PRIMARY KEY, space TEXT NOT NULL, creator TEXT NOT NULL, created INTEGER NOT NULL,
            max_uses INTEGER NOT NULL, expires_at INTEGER, uses INTEGER NOT NULL DEFAULT 0,
            revoked INTEGER NOT NULL DEFAULT 0, signup_token TEXT, signup_token_id TEXT);
        CREATE TABLE IF NOT EXISTS claims (
            code TEXT NOT NULL, user_id TEXT NOT NULL, at INTEGER NOT NULL, PRIMARY KEY (code, user_id));
        CREATE INDEX IF NOT EXISTS links_space ON links (space);
    """)
    return db


def new_code() -> str:
    return "".join(secrets.choice(CODE_LETTERS) for _ in range(10))


def link_url(code: str) -> str:
    return f"{PUBLIC}/invite/{code}"


def live(row: dict, at: int | None = None) -> bool:
    at = now() if at is None else at
    return (not row["revoked"] and (row["expires_at"] is None or row["expires_at"] > at)
            and (row["max_uses"] == 0 or row["uses"] < row["max_uses"]))


LINK_COLUMNS = "code, space, creator, created, max_uses, expires_at, uses, revoked, signup_token, signup_token_id"


def link_of(db: sqlite3.Connection, code) -> dict | None:
    if not isinstance(code, str) or not re.fullmatch(r"[A-Za-z0-9]{6,32}", code):
        return None
    row = db.execute(f"SELECT {LINK_COLUMNS} FROM links WHERE code=?", (code,)).fetchone()
    return dict(zip(LINK_COLUMNS.split(", "), row)) if row else None


def shown(link: dict) -> dict:
    """A link as Miscord shows it to people who may see it."""
    return {
        "code": link["code"], "url": link_url(link["code"]), "space": link["space"], "creator": link["creator"],
        "created": link["created"], "uses": link["uses"], "max_uses": link["max_uses"],
        "expires_at": link["expires_at"], "signs_up": bool(link["signup_token"]),
    }


def signup_terms(max_uses: int, expires_in: int) -> tuple[int, int] | None:
    """How many may sign up with a link, and for how long: within the
    link's own uses and time, at most SIGNUPS_PER_LINK and a month."""
    if REGISTRATION != "token" or SIGNUPS_PER_LINK <= 0:
        return None
    uses = SIGNUPS_PER_LINK if max_uses == 0 else min(max_uses, SIGNUPS_PER_LINK)
    seconds = SIGNUP_LONGEST if expires_in == 0 else min(expires_in, SIGNUP_LONGEST)
    return uses, seconds


def checked_terms(body: dict) -> tuple[int, int]:
    max_uses, expires_in = body.get("max_uses", 0), body.get("expires_in", 7 * 86400)
    if not isinstance(max_uses, int) or isinstance(max_uses, bool) or max_uses not in MAX_USES:
        raise Refused(400, "M_BAD_JSON", f"max_uses must be one of {sorted(MAX_USES)}")
    if not isinstance(expires_in, int) or isinstance(expires_in, bool) or expires_in not in EXPIRIES:
        raise Refused(400, "M_BAD_JSON", f"expires_in must be one of {sorted(EXPIRIES)}")
    return max_uses, expires_in


# Room versions whose creators have unlimited power and aren't in the power
# levels (MSC4289).
CREATORS_PRIVILEGED = {"12", "org.matrix.hydra.11"}


def creators_of(create: dict | None) -> set[str]:
    """Who made the room (with whoever they named) when its version gives
    them unlimited power: from its m.room.create event."""
    if not isinstance(create, dict):
        return set()
    content = create.get("content") if isinstance(create.get("content"), dict) else {}
    version = str(content.get("room_version") or "1")
    if version not in CREATORS_PRIVILEGED and not (version.isdigit() and int(version) >= 12):
        return set()
    extra = content.get("additional_creators")
    return {create.get("sender"), *(extra if isinstance(extra, list) else [])} - {None}


def power(levels: dict, user: str) -> int | float:
    if user in levels.get("_creators", ()):
        return float("inf")
    users = levels.get("users") if isinstance(levels.get("users"), dict) else {}
    value = users.get(user, levels.get("users_default", 0))
    return value if isinstance(value, int) else 0


def level(levels: dict, key: str, default: int) -> int:
    value = levels.get(key, default)
    return value if isinstance(value, int) else default


def may_invite(levels: dict, user: str) -> bool:
    return power(levels, user) >= level(levels, "invite", 0)


def may_manage(levels: dict, user: str) -> bool:
    """May change the server's settings: Discord's Manage Server."""
    return power(levels, user) >= level(levels, "state_default", 50)


# --- the homeserver, as the bot ----------------------------------------------------------------------------------

def quoted(value: str) -> str:
    return urllib.parse.quote(value, safe="")


async def matrix(http: aiohttp.ClientSession, method: str, path: str, body=None) -> tuple[int, dict]:
    async with http.request(method, f"{SYNAPSE}{path}", json=body,
                            headers={"Authorization": f"Bearer {AS_TOKEN}"}) as r:
        try:
            answer = await r.json(content_type=None)
        except ValueError:
            answer = {}
        return r.status, answer if isinstance(answer, dict) else {}


async def state(http: aiohttp.ClientSession, room: str, kind: str, key: str = "") -> dict | None:
    code, answer = await matrix(http, "GET", f"/_matrix/client/v3/rooms/{quoted(room)}/state/{kind}/{quoted(key)}")
    return answer if code == 200 else None


async def levels_of(http: aiohttp.ClientSession, space: str) -> dict | None:
    """The space's power levels, with its privileged creators as `_creators`."""
    if (levels := await state(http, space, "m.room.power_levels")) is None:
        return None
    _, create = await matrix(http, "GET", f"/_matrix/client/v3/rooms/{quoted(space)}/state/m.room.create/?format=event")
    return {**levels, "_creators": creators_of(create)}


async def bot_in(http: aiohttp.ClientSession, space: str) -> dict:
    """The space's power levels, with the bot in it: it joins if it may (it
    was invited, or anyone may); BOT_NEEDED if it can't."""
    if (levels := await levels_of(http, space)) is not None:
        return levels
    code, answer = await matrix(http, "POST", f"/_matrix/client/v3/join/{quoted(space)}", {})
    if code == 200 and (levels := await levels_of(http, space)) is not None:
        log.info("joined %s", space)
        await set_name(http)
        return levels
    raise Refused(409, "COM_MISCORD_INVITES_BOT_NEEDED",
                  "Invite links need their bot in the server: invite it first", bot=BOT)


async def set_name(http: aiohttp.ClientSession):
    await matrix(http, "PUT", f"/_matrix/client/v3/profile/{quoted(BOT)}/displayname", {"displayname": "Invite links"})


async def member(http: aiohttp.ClientSession, space: str, user: str) -> bool:
    joined = await state(http, space, "m.room.member", user)
    return bool(joined and joined.get("membership") == "join")


# --- who's asking ------------------------------------------------------------------------------------------------

SERVER_NAME = re.compile(r"^(?=.{1,255}$)[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+(?::\d{1,5})?$")


def federation_host(server: str) -> str | None:
    """Where a server name's federation API is, before delegation: only
    names with a dot, not IP addresses or this box's own hosts."""
    if not SERVER_NAME.match(server):
        return None
    host = server.rsplit(":", 1)[0]
    try:
        ipaddress.ip_address(host)
        return None
    except ValueError:
        pass
    if host.endswith((".local", ".internal", ".localhost", ".lan")):
        return None
    return server


async def federation_base(http: aiohttp.ClientSession, server: str) -> str | None:
    """A remote server's federation API, through its .well-known when it
    delegates (SRV records aside)."""
    if federation_host(server) is None:
        return None
    try:
        async with http.get(f"https://{server}/.well-known/matrix/server", allow_redirects=False) as r:
            if r.status == 200:
                delegated = (await r.json(content_type=None)).get("m.server")
                if isinstance(delegated, str) and federation_host(delegated):
                    return f"https://{delegated if ':' in delegated else delegated + ':8448'}"
    except (aiohttp.ClientError, asyncio.TimeoutError, ValueError, AttributeError):
        pass
    return f"https://{server if ':' in server else server + ':8448'}"


async def user_of(http: aiohttp.ClientSession, body: dict, anywhere: bool = False) -> str:
    """Who's asking, from their OpenID token: someone here, or with
    `anywhere`, on any Matrix server."""
    token = body.get("openid_token") or {}
    if not isinstance(token, dict) or not isinstance(token.get("access_token"), str):
        raise Refused(400, "M_BAD_JSON", "openid_token is needed")
    server = token.get("matrix_server_name")
    if not isinstance(server, str) or not server:
        raise Refused(400, "M_BAD_JSON", "The OpenID token is incomplete")
    if server == DOMAIN:
        base = SYNAPSE
    elif not anywhere:
        raise Refused(403, "M_FORBIDDEN", f"Only people with an account on {DOMAIN} can do that")
    elif (base := await federation_base(http, server)) is None:
        raise Refused(403, "M_FORBIDDEN", "That server can't be checked from here")
    query = urllib.parse.urlencode({"access_token": token["access_token"]})
    try:
        async with http.get(f"{base}/_matrix/federation/v1/openid/userinfo?{query}", allow_redirects=False) as r:
            user = (await r.json(content_type=None)).get("sub", "") if r.status == 200 else ""
    except (aiohttp.ClientError, asyncio.TimeoutError, ValueError, AttributeError):
        raise Refused(502, "M_UNKNOWN", "Couldn't check who you are")
    if not isinstance(user, str) or not user.startswith("@") or not user.endswith(f":{server}"):
        raise Refused(401, "M_UNKNOWN_TOKEN", "The OpenID token wasn't accepted")
    return user


# --- MAS's registration tokens -------------------------------------------------------------------------------------

async def mas_admin(http: aiohttp.ClientSession) -> str | None:
    if not (MAS_CLIENT_ID and MAS_CLIENT_SECRET):
        return None
    async with http.post(f"{MAS_URL}/oauth2/token", data={"grant_type": "client_credentials", "scope": "urn:mas:admin"},
                         auth=aiohttp.BasicAuth(MAS_CLIENT_ID, MAS_CLIENT_SECRET)) as r:
        if r.status != 200:
            log.warning("MAS wouldn't give us an admin token: %s", r.status)
            return None
        return (await r.json(content_type=None))["access_token"]


async def signup_token(http: aiohttp.ClientSession, uses: int, seconds: int) -> tuple[str, str] | None:
    """A registration token from MAS for `uses` sign-ups over `seconds`: the
    token and its ID."""
    try:
        if not (access := await mas_admin(http)):
            return None
        expires = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now() + seconds))
        async with http.post(f"{MAS_ADMIN_URL}/api/admin/v1/user-registration-tokens",
                             json={"usage_limit": uses, "expires_at": expires},
                             headers={"Authorization": f"Bearer {access}"}) as r:
            if r.status not in (200, 201):
                log.warning("MAS wouldn't make a registration token: %s %s", r.status, await r.text())
                return None
            data = (await r.json(content_type=None))["data"]
            return data["attributes"]["token"], data["id"]
    except (aiohttp.ClientError, asyncio.TimeoutError, ValueError, KeyError, TypeError) as e:
        log.warning("couldn't get a registration token from MAS: %s", e)
        return None


async def revoke_signup_token(http: aiohttp.ClientSession, token_id: str):
    try:
        if access := await mas_admin(http):
            async with http.post(f"{MAS_ADMIN_URL}/api/admin/v1/user-registration-tokens/{quoted(token_id)}/revoke",
                                 headers={"Authorization": f"Bearer {access}"}) as r:
                if r.status not in (200, 201):
                    log.warning("MAS wouldn't revoke registration token %s: %s", token_id, r.status)
    except (aiohttp.ClientError, asyncio.TimeoutError) as e:
        log.warning("couldn't revoke registration token %s: %s", token_id, e)


# --- what people ask -----------------------------------------------------------------------------------------------

def space_of(body: dict) -> str:
    space = body.get("space")
    if not isinstance(space, str) or not re.fullmatch(r"![^\s/]{1,255}", space):
        raise Refused(400, "M_BAD_JSON", "space is needed")
    return space


async def create(app: web.Application, body: dict) -> dict:
    http, db = app["http"], app["db"]
    space = space_of(body)
    max_uses, expires_in = checked_terms(body)
    user = await user_of(http, body)
    levels = await bot_in(http, space)
    if not await member(http, space, user) or not may_invite(levels, user):
        raise Refused(403, "M_FORBIDDEN", "You can't invite people to that server")
    live_count = sum(1 for row in db.execute(f"SELECT {LINK_COLUMNS} FROM links WHERE creator=?", (user,))
                     if live(dict(zip(LINK_COLUMNS.split(", "), row))))
    if live_count >= LIVE_LINKS_EACH:
        raise Refused(429, "M_LIMIT_EXCEEDED", f"You have {LIVE_LINKS_EACH} links already: end some first")
    token = None
    if terms := signup_terms(max_uses, expires_in):
        token = await signup_token(http, *terms)
    code = new_code()
    with db:
        db.execute("INSERT INTO links (code, space, creator, created, max_uses, expires_at, signup_token, signup_token_id)"
                   " VALUES (?,?,?,?,?,?,?,?)",
                   (code, space, user, now(), max_uses, now() + expires_in if expires_in else None,
                    token[0] if token else None, token[1] if token else None))
    log.info("%s made an invite link to %s", user, space)
    return shown(link_of(db, code))


async def list_links(app: web.Application, body: dict) -> dict:
    http, db = app["http"], app["db"]
    space = space_of(body)
    user = await user_of(http, body)
    levels = await bot_in(http, space)
    if not await member(http, space, user):
        raise Refused(403, "M_FORBIDDEN", "You're not in that server")
    everyone = may_manage(levels, user)
    rows = [dict(zip(LINK_COLUMNS.split(", "), r))
            for r in db.execute(f"SELECT {LINK_COLUMNS} FROM links WHERE space=? ORDER BY created DESC", (space,))]
    return {"links": [shown(r) for r in rows if live(r) and (everyone or r["creator"] == user)],
            "may_manage": everyone}


async def revoke(app: web.Application, body: dict) -> dict:
    http, db = app["http"], app["db"]
    link = link_of(db, body.get("code"))
    if link is None:
        raise Refused(404, "M_NOT_FOUND", "No such invite link")
    user = await user_of(http, body)
    if link["creator"] != user:
        levels = await bot_in(http, link["space"])
        if not may_manage(levels, user):
            raise Refused(403, "M_FORBIDDEN", "Only whoever made the link, or the server's admins, can end it")
    with db:
        db.execute("UPDATE links SET revoked=1 WHERE code=?", (link["code"],))
    if link["signup_token_id"]:
        await revoke_signup_token(http, link["signup_token_id"])
    log.info("%s ended invite link %s to %s", user, link["code"], link["space"])
    return {}


async def claim(app: web.Application, body: dict) -> dict:
    """Uses a link: invites the person to its server unless anyone may join,
    and counts a use (once a person)."""
    http, db = app["http"], app["db"]
    link = link_of(db, body.get("code"))
    if link is None or not live(link):
        raise Refused(404, "M_NOT_FOUND", "That invite link has run out or doesn't work")
    user = await user_of(http, body, anywhere=True)
    space = link["space"]
    name = ((await state(http, space, "m.room.name")) or {}).get("name") or "the server"
    if await member(http, space, user):
        return {"space": space, "name": name, "via": [DOMAIN]}
    rule = ((await state(http, space, "m.room.join_rules")) or {}).get("join_rule")
    if rule != "public":
        code, answer = await matrix(http, "POST", f"/_matrix/client/v3/rooms/{quoted(space)}/invite", {"user_id": user})
        if code != 200 and "already" not in str(answer.get("error", "")).lower():
            raise Refused(502, "COM_MISCORD_INVITES_CANT_INVITE",
                          "This server's invite links can't invite people: its admins need to let them",
                          detail=answer.get("error"))
    with db:
        if db.execute("INSERT OR IGNORE INTO claims VALUES (?,?,?)", (link["code"], user, now())).rowcount:
            db.execute("UPDATE links SET uses = uses + 1 WHERE code=?", (link["code"],))
    log.info("%s used invite link %s to %s", user, link["code"], space)
    return {"space": space, "name": name, "via": [DOMAIN]}


async def info(app: web.Application, code: str) -> tuple[dict, dict]:
    """What a link says, for its page and for Miscord before signing in."""
    http, db = app["http"], app["db"]
    link = link_of(db, code)
    if link is None or not live(link):
        raise Refused(404, "M_NOT_FOUND", "That invite link has run out or doesn't work")
    space = link["space"]
    name = ((await state(http, space, "m.room.name")) or {}).get("name") or "A server"
    topic = ((await state(http, space, "m.room.topic")) or {}).get("topic") or ""
    inviter = ((await state(http, space, "m.room.member", link["creator"])) or {}).get("displayname") or link["creator"]
    _, joined = await matrix(http, "GET", f"/_matrix/client/v3/rooms/{quoted(space)}/joined_members")
    members = len(joined.get("joined") or {}) - 1  # not the bot
    icon = ((await state(http, space, "m.room.avatar")) or {}).get("url")
    signs_up = bool(link["signup_token"]) and REGISTRATION == "token"
    return link, {
        "code": link["code"], "url": link_url(link["code"]), "server": DOMAIN, "space": space, "name": name, "topic": topic,
        "members": max(members, 0), "inviter": link["creator"], "inviter_name": inviter,
        "icon_url": f"{link_url(link['code'])}/icon" if isinstance(icon, str) and icon.startswith("mxc://") else None,
        "registration": REGISTRATION, "registration_token": link["signup_token"] if signs_up else None,
        "expires_at": link["expires_at"], "download_url": DOWNLOAD_URL,
    }


def page(details: dict) -> str:
    e = escape
    icon = f'<img class="icon" src="{e(details["icon_url"])}" alt="">' if details["icon_url"] else ""
    token = details["registration_token"]
    code = f'<p>Your invite code, if Miscord asks for one: <code>{e(token)}</code></p>' if token else ""
    web = ""
    if token and SIGNUP_URL:
        signup = f"{SIGNUP_URL}?{urllib.parse.urlencode({'code': token})}"
        web = f'<li>Or <a href="{e(signup)}">make your account on the web</a> first, with your invite code filled in.</li>'

    if details["registration"] == "closed" or (details["registration"] == "token" and not token):
        new = f"Ask the server's admin for an account on <b>{e(details['server'])}</b>, then"
    else:
        new = f"New here? Paste this link into Miscord's sign-in screen: it makes your account on <b>{e(details['server'])}</b>, then"
    topic = f'<p class="topic">{e(details["topic"])}</p>' if details["topic"] else ""
    members = details["members"]
    link = link_url(details["code"])
    return f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Join {e(details['name'])} on Miscord</title>
<meta property="og:title" content="Join {e(details['name'])} on Miscord">
<meta property="og:description" content="{e(details['inviter_name'])} invited you. {members} member{'s' if members != 1 else ''}.">
<style>
:root {{ color-scheme: light dark; --bg: #f2f3f5; --card: #fff; --text: #1e1f22; --muted: #5c5e66; --accent: #5865f2; }}
@media (prefers-color-scheme: dark) {{ :root {{ --bg: #1e1f22; --card: #2b2d31; --text: #f2f3f5; --muted: #b5bac1; }} }}
body {{ margin: 0; background: var(--bg); color: var(--text); font: 16px/1.5 system-ui, sans-serif; }}
main {{ max-width: 34rem; margin: 3rem auto; padding: 1.5rem; background: var(--card); border-radius: 12px; text-align: center; }}
.icon {{ width: 80px; height: 80px; border-radius: 24px; object-fit: cover; }}
.muted, .topic {{ color: var(--muted); }} ol {{ text-align: left; }} li {{ margin: .6rem 0; }}
.button {{ display: inline-block; padding: .4rem 1rem; border-radius: 6px; background: var(--accent); color: #fff; text-decoration: none; }}
code {{ word-break: break-all; }} .link {{ color: var(--muted); font-size: .9em; }}
</style></head>
<body><main>
{icon}
<p class="muted">{e(details['inviter_name'])} invited you to join</p>
<h1>{e(details['name'])}</h1>
{topic}
<p class="muted">{members} member{'s' if members != 1 else ''}</p>
<ol>
  <li><a class="button" href="{e(details['download_url'])}">Get Miscord</a></li>
  <li>{new} takes you to {e(details['name'])}.</li>
  {web}
  <li>Already on Miscord, here or on another server? Paste this link into <b>+</b> → <b>Join a server</b>.</li>
</ol>
{code}
<p class="link"><code>{e(link)}</code></p>
</main></body></html>"""


# --- the web side ----------------------------------------------------------------------------------------------------

def refused(e: Refused) -> web.Response:
    return web.json_response({"errcode": e.errcode, "error": e.error, **e.extra}, status=e.status)


async def handle(request: web.Request, action) -> web.Response:
    try:
        try:
            body = await request.json()
        except ValueError:
            raise Refused(400, "M_NOT_JSON", "The body isn't JSON")
        if not isinstance(body, dict):
            raise Refused(400, "M_BAD_JSON", "The body isn't a JSON object")
        return web.json_response(await action(request.app, body))
    except Refused as e:
        return refused(e)


async def invite_page(request: web.Request) -> web.Response:
    code = request.match_info["code"]
    as_json = code.endswith(".json")
    if SITE_URL and not as_json:
        raise web.HTTPFound(f"{SITE_URL}/invite/{urllib.parse.quote(code, safe='')}")
    try:
        _, details = await info(request.app, code.removesuffix(".json"))
    except Refused as e:
        if as_json:
            return refused(e)
        return web.Response(status=e.status, text=e.error)
    if as_json:
        return web.json_response(details, headers={"Access-Control-Allow-Origin": "*"})
    return web.Response(text=page(details), content_type="text/html", headers={
        "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; img-src 'self'",
        "Referrer-Policy": "no-referrer",
    })


async def icon(request: web.Request) -> web.Response:
    link = link_of(request.app["db"], request.match_info["code"])
    if link is None or not live(link):
        raise web.HTTPNotFound()
    url = ((await state(request.app["http"], link["space"], "m.room.avatar")) or {}).get("url")
    if not isinstance(url, str) or not (m := re.fullmatch(r"mxc://([^/]+)/([A-Za-z0-9_-]+)", url)):
        raise web.HTTPNotFound()
    path = f"/_matrix/client/v1/media/thumbnail/{quoted(m[1])}/{quoted(m[2])}?width=160&height=160&method=crop"
    async with request.app["http"].get(f"{SYNAPSE}{path}", headers={"Authorization": f"Bearer {AS_TOKEN}"}) as r:
        kind = r.headers.get("Content-Type", "")
        if r.status != 200 or not kind.startswith("image/"):
            raise web.HTTPNotFound()
        return web.Response(body=await r.read(), content_type=kind.split(";")[0],
                            headers={"Cache-Control": "public, max-age=3600"})


async def health(_: web.Request) -> web.Response:
    return web.Response(text="ok")


async def lifecycle(app: web.Application):
    app["http"] = aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=15))
    app["db"] = open_db(DB)
    yield
    app["db"].close()
    await app["http"].close()


def make_app() -> web.Application:
    app = web.Application(client_max_size=16 * 1024)
    app.cleanup_ctx.append(lifecycle)
    for name, action in {"create": create, "list": list_links, "revoke": revoke, "claim": claim}.items():
        app.router.add_post(f"/invites/{name}", lambda r, a=action: handle(r, a))
    app.router.add_get("/invites/health", health)
    app.router.add_get("/invite/{code}", invite_page)
    app.router.add_get("/invite/{code}/icon", icon)
    return app


def main():
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    web.run_app(make_app(), port=PORT, access_log=None, print=None)


if __name__ == "__main__":
    main()
