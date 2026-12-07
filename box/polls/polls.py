"""Anonymous polls: votes counted here instead of in the room's history.

In an ordinary poll (MSC3381) each vote is an event in the room, and anyone
in it can see who voted for what. For an anonymous one, Miscord sends each
vote here instead. This service keeps who voted only to let them change their
vote, and shows the room's members nothing but the totals (and each person
their own vote).

People prove who they are with an OpenID token from their homeserver, as for
calls, and this homeserver confirms they're in the room (MSC4502). A poll is
registered by whoever made it, straight after sending it; they alone can end
it, and it ends by itself at its end time.

    POST /polls/register {"room_id", "event_id", "openid_token", "answers": [ids],
                          "max_selections", "disclosed", "ends_at"?}   -> {}
    POST /polls/vote     {"room_id", "event_id", "openid_token", "answers": [ids]}  -> tally
    POST /polls/end      {"room_id", "event_id", "openid_token"}       -> tally
    POST /polls/tally    {"room_id", "event_id", "openid_token"}       -> tally

A tally is {"answers": {id: votes} or null while hidden, "voters", "ended", "mine": [ids]}.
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
AS_TOKEN = os.environ["POLLS_AS_TOKEN"]
DB = os.environ.get("POLLS_DB", "/data/polls.db")
PORT = int(os.environ.get("POLLS_PORT", "8080"))

MAX_ANSWERS = 20
MAX_ID = 64

log = logging.getLogger("polls")


class Refused(Exception):
    def __init__(self, status: int, errcode: str, error: str):
        self.status, self.errcode, self.error = status, errcode, error


def now_ms() -> int:
    return int(time.time() * 1000)


def open_db(path: str) -> sqlite3.Connection:
    db = sqlite3.connect(path)
    db.executescript(
        """
        CREATE TABLE IF NOT EXISTS polls (
            room_id TEXT NOT NULL, event_id TEXT NOT NULL, owner TEXT NOT NULL,
            answers TEXT NOT NULL, max_selections INTEGER NOT NULL, disclosed INTEGER NOT NULL,
            ends_at INTEGER, ended_at INTEGER,
            PRIMARY KEY (room_id, event_id)
        );
        CREATE TABLE IF NOT EXISTS votes (
            room_id TEXT NOT NULL, event_id TEXT NOT NULL, user_id TEXT NOT NULL, answers TEXT NOT NULL,
            PRIMARY KEY (room_id, event_id, user_id)
        );
        """
    )
    return db


async def federation_base(http: aiohttp.ClientSession, server: str) -> str:
    """Where another homeserver takes federation requests: its
    .well-known/matrix/server, else port 8448."""
    try:
        async with http.get(f"https://{server}/.well-known/matrix/server") as r:
            if r.status == 200:
                host = (await r.json(content_type=None)).get("m.server")
                if isinstance(host, str) and host:
                    return f"https://{host}" if ":" in host.rsplit("]", 1)[-1] else f"https://{host}:8448"
    except (aiohttp.ClientError, ValueError):
        pass
    return f"https://{server}:8448"


async def user_of(http: aiohttp.ClientSession, body: dict) -> tuple[str, str, str]:
    """Who's asking, from their OpenID token, and about which poll, once
    this homeserver says they're in its room."""
    room_id, event_id = body.get("room_id"), body.get("event_id")
    token = body.get("openid_token") or {}
    if not isinstance(room_id, str) or not room_id.startswith("!") or not isinstance(event_id, str) \
            or not event_id.startswith("$") or not isinstance(token, dict):
        raise Refused(400, "M_BAD_JSON", "room_id, event_id and openid_token are needed")
    server = token.get("matrix_server_name")
    if not isinstance(server, str) or not server or "/" in server or not token.get("access_token"):
        raise Refused(400, "M_BAD_JSON", "The OpenID token is incomplete")
    base = SYNAPSE if server == DOMAIN else await federation_base(http, server)
    query = urllib.parse.urlencode({"access_token": token["access_token"]})
    try:
        async with http.get(f"{base}/_matrix/federation/v1/openid/userinfo?{query}") as r:
            if r.status != 200:
                raise Refused(401, "M_UNKNOWN_TOKEN", "The OpenID token wasn't accepted")
            user = (await r.json(content_type=None)).get("sub", "")
    except aiohttp.ClientError:
        raise Refused(502, "M_UNKNOWN", f"Couldn't reach {server} to check who you are")
    if not isinstance(user, str) or not user.endswith(f":{server}"):
        raise Refused(401, "M_UNKNOWN_TOKEN", "The OpenID token wasn't accepted")
    path = f"/_matrix/client/unstable/io.element.msc4502/rooms/{urllib.parse.quote(room_id)}/is_joined"
    async with http.get(f"{SYNAPSE}{path}", params={"mxid": user}, headers={"Authorization": f"Bearer {AS_TOKEN}"}) as r:
        if r.status != 200:
            raise Refused(502, "M_UNKNOWN", "Couldn't check the room's members")
        if not (await r.json()).get("joined"):
            raise Refused(403, "M_FORBIDDEN", "You're not in that room")
    return user, room_id, event_id


def answer_ids(value, at_most: int) -> list[str]:
    if not isinstance(value, list) or len(value) > at_most \
            or not all(isinstance(a, str) and 0 < len(a) <= MAX_ID for a in value) or len(set(value)) != len(value):
        raise Refused(400, "M_BAD_JSON", "answers must be a list of answer IDs")
    return value


def poll_of(db: sqlite3.Connection, room_id: str, event_id: str):
    row = db.execute(
        "SELECT owner, answers, max_selections, disclosed, ends_at, ended_at FROM polls WHERE room_id=? AND event_id=?",
        (room_id, event_id),
    ).fetchone()
    if row is None:
        raise Refused(404, "M_NOT_FOUND", "This poll isn't counted here")
    owner, answers, max_selections, disclosed, ends_at, ended_at = row
    ended = ended_at is not None or (ends_at is not None and ends_at <= now_ms())
    return {"owner": owner, "answers": json.loads(answers), "max": max_selections, "disclosed": bool(disclosed), "ended": ended}


def tally(db: sqlite3.Connection, room_id: str, event_id: str, user: str) -> dict:
    poll = poll_of(db, room_id, event_id)
    counts = {a: 0 for a in poll["answers"]}
    voters = 0
    mine: list[str] = []
    for voter, answers in db.execute("SELECT user_id, answers FROM votes WHERE room_id=? AND event_id=?", (room_id, event_id)):
        picked = [a for a in json.loads(answers) if a in counts]
        if not picked:
            continue
        voters += 1
        for a in picked:
            counts[a] += 1
        if voter == user:
            mine = picked
    shown = poll["disclosed"] or poll["ended"]
    return {"answers": counts if shown else None, "voters": voters, "ended": poll["ended"], "mine": mine}


async def handle(request: web.Request, action) -> web.Response:
    try:
        try:
            body = await request.json()
        except ValueError:
            body = None
        if not isinstance(body, dict):
            raise Refused(400, "M_NOT_JSON", "The body isn't JSON")
        user, room_id, event_id = await user_of(request.app["http"], body)
        return web.json_response(action(request.app["db"], user, room_id, event_id, body))
    except Refused as e:
        return web.json_response({"errcode": e.errcode, "error": e.error}, status=e.status)


def register(db, user, room_id, event_id, body):
    answers = answer_ids(body.get("answers"), MAX_ANSWERS)
    max_selections, disclosed, ends_at = body.get("max_selections", 1), body.get("disclosed", False), body.get("ends_at")
    if len(answers) < 2 or not isinstance(max_selections, int) or not 1 <= max_selections <= len(answers) \
            or not isinstance(disclosed, bool) or not (ends_at is None or isinstance(ends_at, int)):
        raise Refused(400, "M_BAD_JSON", "The poll's settings aren't right")
    try:
        with db:
            db.execute(
                "INSERT INTO polls (room_id, event_id, owner, answers, max_selections, disclosed, ends_at) VALUES (?,?,?,?,?,?,?)",
                (room_id, event_id, user, json.dumps(answers), max_selections, int(disclosed), ends_at),
            )
    except sqlite3.IntegrityError:
        raise Refused(409, "M_UNKNOWN", "This poll is counted here already")
    log.info("a poll in %s is counted here", room_id)
    return {}


def vote(db, user, room_id, event_id, body):
    poll = poll_of(db, room_id, event_id)
    if poll["ended"]:
        raise Refused(403, "M_FORBIDDEN", "This poll has ended")
    answers = answer_ids(body.get("answers"), poll["max"])
    if any(a not in poll["answers"] for a in answers):
        raise Refused(400, "M_BAD_JSON", "That's not one of the poll's answers")
    with db:
        if answers:
            db.execute(
                "INSERT INTO votes (room_id, event_id, user_id, answers) VALUES (?,?,?,?) "
                "ON CONFLICT (room_id, event_id, user_id) DO UPDATE SET answers=excluded.answers",
                (room_id, event_id, user, json.dumps(answers)),
            )
        else:
            db.execute("DELETE FROM votes WHERE room_id=? AND event_id=? AND user_id=?", (room_id, event_id, user))
    return tally(db, room_id, event_id, user)


def end(db, user, room_id, event_id, body):
    poll = poll_of(db, room_id, event_id)
    if poll["owner"] != user:
        raise Refused(403, "M_FORBIDDEN", "Only whoever made the poll can end it")
    with db:
        db.execute("UPDATE polls SET ended_at=? WHERE room_id=? AND event_id=? AND ended_at IS NULL", (now_ms(), room_id, event_id))
    return tally(db, room_id, event_id, user)


def show(db, user, room_id, event_id, body):
    return tally(db, room_id, event_id, user)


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
    for name, action in [("register", register), ("vote", vote), ("end", end), ("tally", show)]:
        app.router.add_post(f"/polls/{name}", lambda r, a=action: handle(r, a))
    app.router.add_get("/polls/health", health)
    return app


def main():
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    web.run_app(make_app(), port=PORT, access_log=None, print=None)


if __name__ == "__main__":
    main()
