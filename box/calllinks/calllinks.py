"""Call links: a link anyone can join a voice channel's call from, in a
browser, without an account, as Signal's and Element Call's.

Someone in the channel asks Miscord for a link: it proves who they are with
an OpenID token, as for calls, and this homeserver confirms they're in the
room (MSC4502). The link carries a code; whoever opens it gets a page here
that asks their name and joins the call's LiveKit room as a guest
(`guest:...`), with their microphone and camera. Links last a day unless
asked otherwise, and whoever made one can end it.

Guests can't take part in end-to-end encrypted calls (they'd need the
members' keys), so Miscord offers links only for channels that aren't
encrypted.

    POST   /calllinks/create {"room_id", "openid_token", "hours"?}  -> {"url", "code", "expires_at"}
    POST   /calllinks/join   {"code", "name"}                      -> {"url", "token"}
    DELETE /calllinks/create {"code", "openid_token"}              -> {}
    GET    /call/            the guest's page
"""

import base64
import hashlib
import json
import logging
import os
import secrets
import sqlite3
import time
import urllib.parse
from datetime import timedelta

import aiohttp
from aiohttp import web
from livekit import api

DOMAIN = os.environ["MISCORD_DOMAIN"]
SYNAPSE = os.environ.get("SYNAPSE_URL", "http://synapse:8008")
AS_TOKEN = os.environ["CALLLINKS_AS_TOKEN"]
KEY = os.environ["LIVEKIT_KEY"]
SECRET = os.environ["LIVEKIT_SECRET"]
# Where browsers reach LiveKit, and where links point.
LIVEKIT_PUBLIC = os.environ["LIVEKIT_PUBLIC_URL"]
PUBLIC = os.environ["CALLLINKS_PUBLIC_URL"].rstrip("/")
DB = os.environ.get("CALLLINKS_DB", "/data/calllinks.db")
STATIC = os.environ.get("CALLLINKS_STATIC", "/static")
PORT = int(os.environ.get("CALLLINKS_PORT", "8080"))

MAX_HOURS = 24 * 7
GUEST_TTL = timedelta(hours=6)

log = logging.getLogger("calllinks")


class Refused(Exception):
    def __init__(self, status: int, errcode: str, error: str):
        self.status, self.errcode, self.error = status, errcode, error


def livekit_room(room_id: str) -> str:
    """The LiveKit room of a Matrix room's call, as the JWT service names it."""
    data = json.dumps([room_id, "m.call#room"], separators=(",", ":"), ensure_ascii=False).encode()
    return base64.b64encode(hashlib.sha256(data).digest()).decode().rstrip("=")


def open_db(path: str) -> sqlite3.Connection:
    db = sqlite3.connect(path)
    db.execute(
        "CREATE TABLE IF NOT EXISTS links (code TEXT PRIMARY KEY, room_id TEXT NOT NULL, creator TEXT NOT NULL,"
        " expires_at INTEGER NOT NULL)"
    )
    return db


def now_ms() -> int:
    return int(time.time() * 1000)


def clean_name(name) -> str:
    """A guest's name as others see it: printable, short, marked a guest."""
    if not isinstance(name, str):
        name = ""
    name = "".join(ch for ch in name if ch.isprintable()).strip()[:40]
    return f"{name or 'Guest'} (guest)"


def create(db: sqlite3.Connection, room_id: str, creator: str, hours) -> dict:
    if hours is None:
        hours = 24
    if not isinstance(hours, int) or not 1 <= hours <= MAX_HOURS:
        raise Refused(400, "M_BAD_JSON", f"hours must be 1 to {MAX_HOURS}")
    code = secrets.token_urlsafe(18)
    expires = now_ms() + hours * 3_600_000
    with db:
        db.execute("INSERT INTO links VALUES (?,?,?,?)", (code, room_id, creator, expires))
    return {"code": code, "url": f"{PUBLIC}/call/#{code}", "expires_at": expires}


def room_of(db: sqlite3.Connection, code) -> str:
    if not isinstance(code, str) or not 10 <= len(code) <= 64:
        raise Refused(404, "M_NOT_FOUND", "That call link doesn't work")
    row = db.execute("SELECT room_id, expires_at FROM links WHERE code=?", (code,)).fetchone()
    if row is None or row[1] <= now_ms():
        raise Refused(404, "M_NOT_FOUND", "That call link has ended")
    return row[0]


def guest_token(room_id: str, name: str) -> str:
    identity = f"guest:{secrets.token_hex(8)}"
    token = (
        api.AccessToken(KEY, SECRET)
        .with_identity(identity)
        .with_name(clean_name(name))
        .with_ttl(GUEST_TTL)
        .with_grants(api.VideoGrants(room_join=True, room=livekit_room(room_id), can_publish=True, can_subscribe=True))
    )
    return token.to_jwt()


def end(db: sqlite3.Connection, code, user: str):
    row = db.execute("SELECT creator FROM links WHERE code=?", (code,)).fetchone()
    if row is None:
        raise Refused(404, "M_NOT_FOUND", "No such call link")
    if row[0] != user:
        raise Refused(403, "M_FORBIDDEN", "Only whoever made the link can end it")
    with db:
        db.execute("DELETE FROM links WHERE code=?", (code,))


async def user_of(http: aiohttp.ClientSession, body: dict, room_id: str) -> str:
    """Who's asking, from their OpenID token, once this homeserver says
    they're in `room_id`."""
    token = body.get("openid_token") or {}
    if not isinstance(token, dict) or token.get("matrix_server_name") != DOMAIN or not token.get("access_token"):
        raise Refused(403, "M_FORBIDDEN", "Only this server's users can make call links here")
    query = urllib.parse.urlencode({"access_token": token["access_token"]})
    async with http.get(f"{SYNAPSE}/_matrix/federation/v1/openid/userinfo?{query}") as r:
        if r.status != 200:
            raise Refused(401, "M_UNKNOWN_TOKEN", "The OpenID token wasn't accepted")
        user = (await r.json()).get("sub", "")
    path = f"/_matrix/client/unstable/io.element.msc4502/rooms/{urllib.parse.quote(room_id)}/is_joined"
    async with http.get(f"{SYNAPSE}{path}", params={"mxid": user}, headers={"Authorization": f"Bearer {AS_TOKEN}"}) as r:
        if r.status != 200:
            raise Refused(502, "M_UNKNOWN", "Couldn't check the room's members")
        if not (await r.json()).get("joined"):
            raise Refused(403, "M_FORBIDDEN", "You're not in that room")
    return user


async def body_of(request: web.Request) -> dict:
    try:
        body = await request.json()
    except ValueError:
        body = None
    if not isinstance(body, dict):
        raise Refused(400, "M_NOT_JSON", "The body isn't JSON")
    return body


def refused(e: Refused) -> web.Response:
    return web.json_response({"errcode": e.errcode, "error": e.error}, status=e.status)


async def make_link(request: web.Request) -> web.Response:
    db = request.app["db"]
    try:
        body = await body_of(request)
        if request.method == "DELETE":
            code = body.get("code")
            room_id = room_of(db, code)
            user = await user_of(request.app["http"], body, room_id)
            end(db, code, user)
            log.info("%s ended a call link for %s", user, room_id)
            return web.json_response({})
        room_id = body.get("room_id")
        if not isinstance(room_id, str) or not room_id.startswith("!"):
            raise Refused(400, "M_BAD_JSON", "room_id is needed")
        user = await user_of(request.app["http"], body, room_id)
        link = create(db, room_id, user, body.get("hours"))
        log.info("%s made a call link for %s", user, room_id)
        return web.json_response(link)
    except Refused as e:
        return refused(e)


async def join(request: web.Request) -> web.Response:
    try:
        body = await body_of(request)
        room_id = room_of(request.app["db"], body.get("code"))
        return web.json_response({"url": LIVEKIT_PUBLIC, "token": guest_token(room_id, body.get("name"))})
    except Refused as e:
        return refused(e)


async def page(_: web.Request) -> web.Response:
    return web.FileResponse(os.path.join(STATIC, "index.html"), headers={
        "Cache-Control": "no-cache",
        # The page and LiveKit, nothing else.
        "Content-Security-Policy": "default-src 'self'; connect-src 'self' wss: https:; media-src 'self' blob:; "
        "style-src 'self' 'unsafe-inline'; img-src 'self' data:",
        "Referrer-Policy": "no-referrer",
    })


async def health(_: web.Request) -> web.Response:
    return web.Response(text="ok")


async def lifecycle(app: web.Application):
    app["http"] = aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=10))
    app["db"] = open_db(DB)
    yield
    app["db"].close()
    await app["http"].close()


def make_app() -> web.Application:
    app = web.Application(client_max_size=16 * 1024)
    app.cleanup_ctx.append(lifecycle)
    app.router.add_post("/calllinks/create", make_link)
    app.router.add_delete("/calllinks/create", make_link)
    app.router.add_post("/calllinks/join", join)
    app.router.add_get("/calllinks/health", health)
    app.router.add_get("/call/", page)
    app.router.add_static("/call/static/", STATIC)
    return app


def main():
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    web.run_app(make_app(), port=PORT, access_log=None, print=None)


if __name__ == "__main__":
    main()
