"""AutoMod: a server's rules, enforced by a bot, as Discord's AutoMod and
membership screening.

A server's admins write its rules in Miscord, kept in the server's own
state: `com.miscord.automod` for what messages may say, `com.miscord.join_gate`
for newcomers, who agree to the server's rules (a field in their membership
of the server, which anyone may set on their own) and maybe wait a while
before they can post. Miscord adds this bot to the server, its categories and
channels, as moderator; from a channel it finds the server through the
channels' parents.

While a server's locked down during a raid (`com.miscord.lockdown`, turned
on in Miscord, which also makes the server invite only), members who joined
shortly before it, or during it, can't post: what they send is deleted.

What it does with a message that breaks a rule: `block` deletes it, `warn`
replies to it saying which rule, `alert` tells the server's alert channel;
`block` tells the alert channel too, where there is one. Moderators (power 50
and up in the channel) are left alone. It can't read encrypted channels, so
there only the join gate applies, which needs only who sent a message.

An application service: Synapse passes it the events of rooms it's in.
"""

import asyncio
import fnmatch
import json
import logging
import os
import re
import time
import urllib.parse
from dataclasses import dataclass, field

import aiohttp
from aiohttp import web

DOMAIN = os.environ["MISCORD_DOMAIN"]
SYNAPSE = os.environ.get("SYNAPSE_URL", "http://synapse:8008")
AS_TOKEN = os.environ["AUTOMOD_AS_TOKEN"]
HS_TOKEN = os.environ["AUTOMOD_HS_TOKEN"]
BOT = f"@{os.environ.get('AUTOMOD_LOCALPART', 'automod')}:{DOMAIN}"
PORT = int(os.environ.get("AUTOMOD_PORT", "8080"))

AUTOMOD = "com.miscord.automod"
JOIN_GATE = "com.miscord.join_gate"
LOCKDOWN = "com.miscord.lockdown"
AGREED = "com.miscord.agreed"
MODERATOR = 50
# A newcomer is told why their message went once in this long, not each time.
NOTICE_EVERY = 600
# How long what's read from the homeserver is trusted before asking again,
# besides being dropped when the events that change it arrive.
CACHE_SECONDS = 300

log = logging.getLogger("automod")

LINK = re.compile(r"\b(?:https?://|www\.)([^\s/<>\"')]+)[^\s<>\"]*", re.IGNORECASE)
INVITE = re.compile(
    r"(?:matrix\.to/#/[#!][^\s]+|discord(?:app)?\.(?:gg|com/invite)/\S+|t\.me/(?:joinchat/|\+)\S+|chat\.whatsapp\.com/\S+)",
    re.IGNORECASE,
)


# ---- Rules: what breaks them, without the homeserver ----


def words_match(words: list, text: str) -> str | None:
    """The first word (or glob, `*` for any letters) found in `text`, whole
    words only and ignoring case."""
    lowered = text.lower()
    tokens = re.findall(r"[\w'*-]+", lowered)
    for word in words:
        if not isinstance(word, str) or not word.strip():
            continue
        w = word.strip().lower()
        if "*" in w or "?" in w:
            if any(fnmatch.fnmatchcase(t, w) for t in tokens):
                return word
        elif " " in w:
            if re.search(r"(?<!\w)" + re.escape(w) + r"(?!\w)", lowered):
                return word
        elif w in tokens:
            return word
    return None


def domain_allowed(host: str, allowed: list) -> bool:
    host = host.lower().split("@")[-1].split(":")[0].rstrip(".")
    for a in allowed:
        a = str(a).lower().strip().lstrip("*").lstrip(".")
        if a and (host == a or host.endswith("." + a)):
            return True
    return False


def mention_count(content: dict) -> int:
    mentions = content.get("m.mentions") or {}
    users = mentions.get("user_ids") or []
    return len(set(users)) + (1 if mentions.get("room") else 0)


def broken_rule(config: dict, content: dict) -> tuple[dict, str] | None:
    """The first of a server's rules a message breaks, with why, as its
    members would read it."""
    if not isinstance(config, dict) or config.get("enabled") is False:
        return None
    text = " ".join(
        s for s in (content.get("body"), (content.get("formatted_body") or "")) if isinstance(s, str)
    )
    for rule in config.get("rules") or []:
        if not isinstance(rule, dict) or rule.get("enabled") is False:
            continue
        kind = rule.get("kind")
        if kind == "words":
            found = words_match(rule.get("words") or [], text)
            if found:
                return rule, "a blocked word"
        elif kind == "patterns":
            for pattern in rule.get("patterns") or []:
                try:
                    if re.search(pattern, text, re.IGNORECASE):
                        return rule, "a blocked phrase"
                except (re.error, TypeError):
                    continue
        elif kind == "links":
            allowed = rule.get("allow") or []
            for m in LINK.finditer(text):
                if not domain_allowed(m.group(1), allowed):
                    return rule, "a link"
        elif kind == "invites":
            if INVITE.search(text):
                return rule, "an invite to somewhere else"
        elif kind == "mentions":
            limit = rule.get("max", 5)
            if isinstance(limit, int) and mention_count(content) > limit:
                return rule, f"more than {limit} mentions"
    return None


def gate_says(gate: dict, member: dict | None, now_ms: int) -> str | None:
    """Why someone can't post yet under a server's join gate: they haven't
    agreed to its rules, or joined too recently. None when they can."""
    if not isinstance(gate, dict) or gate.get("enabled") is False:
        return None
    version = gate.get("version", 1)
    content = (member or {}).get("content") or {}
    if content.get("membership") != "join":
        return "join the server and agree to its rules first"
    agreed = content.get(AGREED)
    if not isinstance(agreed, int) or agreed < version:
        return "agree to the server's rules first"
    wait = gate.get("wait_minutes") or 0
    joined = (member or {}).get("origin_server_ts") or 0
    if isinstance(wait, int) and wait > 0 and now_ms - joined < wait * 60_000:
        left = max(1, (wait * 60_000 - (now_ms - joined)) // 60_000)
        return f"wait {left} more minute{'s' if left != 1 else ''} as a newcomer"
    return None


def lockdown_says(lockdown: dict, member: dict | None, now_ms: int) -> str | None:
    """Why someone can't post while a server's locked down: they joined
    too recently. None when they can, or it's over."""
    if not isinstance(lockdown, dict) or not isinstance(lockdown.get("since"), int):
        return None
    until = lockdown.get("until")
    if isinstance(until, int) and now_ms >= until:
        return None
    minutes = lockdown.get("newcomers_minutes") or 0
    if not isinstance(minutes, int) or minutes <= 0:
        return None
    joined = (member or {}).get("origin_server_ts")
    if not isinstance(joined, int) or joined < lockdown["since"] - minutes * 60_000:
        return None
    return "the server is locked down, and newcomers can post once it's lifted"


# ---- The homeserver ----


@dataclass
class Cached:
    value: object
    at: float = field(default_factory=time.monotonic)

    def fresh(self) -> bool:
        return time.monotonic() - self.at < CACHE_SECONDS


class Homeserver:
    def __init__(self, http: aiohttp.ClientSession):
        self.http = http
        self.state: dict[tuple[str, str, str], Cached] = {}
        self.noticed: dict[tuple[str, str], float] = {}

    async def call(self, method: str, path: str, body=None, ok_missing=False):
        sep = "&" if "?" in path else "?"
        url = f"{SYNAPSE}/_matrix/client/v3{path}{sep}user_id={urllib.parse.quote(BOT)}"
        async with self.http.request(method, url, json=body, headers={"Authorization": f"Bearer {AS_TOKEN}"}) as r:
            if ok_missing and r.status == 404:
                return None
            data = await r.json(content_type=None) if r.content_length != 0 else {}
            if r.status >= 400:
                raise RuntimeError(f"{method} {path}: {r.status} {data}")
            return data

    async def get_state(self, room: str, kind: str, key: str = ""):
        cached = self.state.get((room, kind, key))
        if cached and cached.fresh():
            return cached.value
        path = f"/rooms/{q(room)}/state/{q(kind)}/{q(key)}?format=event"
        try:
            value = await self.call("GET", path, ok_missing=True)
        except RuntimeError as e:
            log.debug("no %s in %s: %s", kind, room, e)
            value = None
        self.state[(room, kind, key)] = Cached(value)
        return value

    async def parents(self, room: str) -> list[str]:
        cached = self.state.get((room, "m.space.parent", "*"))
        if cached and cached.fresh():
            return cached.value
        try:
            events = await self.call("GET", f"/rooms/{q(room)}/state")
        except RuntimeError:
            events = []
        found = [
            e["state_key"] for e in events
            if e.get("type") == "m.space.parent" and e.get("content", {}).get("via")
        ]
        self.state[(room, "m.space.parent", "*")] = Cached(found)
        return found

    def forget(self, room: str, kind: str, key: str):
        self.state.pop((room, kind, key), None)
        if kind == "m.space.parent":
            self.state.pop((room, "m.space.parent", "*"), None)

    async def server_of(self, room: str) -> tuple[str, dict | None, dict | None, dict | None] | None:
        """The server a channel is in (up through its category), with its
        AutoMod rules, join gate and lockdown; None for a room in no server
        with any."""
        seen, todo = set(), [room]
        for _ in range(4):
            next_todo = []
            for r in todo:
                if r in seen:
                    continue
                seen.add(r)
                rules = await self.get_state(r, AUTOMOD)
                gate = await self.get_state(r, JOIN_GATE)
                lockdown = await self.get_state(r, LOCKDOWN)
                if rules or gate or (lockdown or {}).get("content"):
                    return (
                        r,
                        (rules or {}).get("content"),
                        (gate or {}).get("content"),
                        (lockdown or {}).get("content"),
                    )
                next_todo += await self.parents(r)
            todo = next_todo
            if not todo:
                break
        return None

    async def level(self, room: str, user: str) -> int:
        pl = ((await self.get_state(room, "m.room.power_levels")) or {}).get("content") or {}
        return int((pl.get("users") or {}).get(user, pl.get("users_default", 0)))

    async def redact(self, room: str, event_id: str, reason: str):
        txn = f"automod{time.time_ns()}"
        await self.call("PUT", f"/rooms/{q(room)}/redact/{q(event_id)}/{txn}", {"reason": reason})

    async def send(self, room: str, content: dict):
        txn = f"automod{time.time_ns()}"
        await self.call("PUT", f"/rooms/{q(room)}/send/m.room.message/{txn}", content)

    def should_notice(self, room: str, user: str) -> bool:
        now = time.monotonic()
        if now - self.noticed.get((room, user), 0) < NOTICE_EVERY:
            return False
        self.noticed[(room, user)] = now
        return True


def q(s: str) -> str:
    return urllib.parse.quote(s, safe="")


def notice(text: str, user: str | None = None, reply_to: str | None = None) -> dict:
    content = {"msgtype": "m.notice", "body": text, "m.mentions": {"user_ids": [user] if user else []}}
    if reply_to:
        content["m.relates_to"] = {"m.in_reply_to": {"event_id": reply_to}}
    return content


# ---- Events ----


async def on_event(hs: Homeserver, event: dict):
    kind, room, sender = event.get("type"), event.get("room_id"), event.get("sender")
    if not room or not sender:
        return
    if "state_key" in event:
        hs.forget(room, kind, event["state_key"])
        if kind == "m.room.member" and event["state_key"] == BOT and event.get("content", {}).get("membership") == "invite":
            try:
                await hs.call("POST", f"/join/{q(room)}", {})
                log.info("joined %s", room)
            except RuntimeError as e:
                log.warning("couldn't join %s: %s", room, e)
        return
    if sender == BOT or kind not in ("m.room.message", "m.room.encrypted", "m.sticker"):
        return
    found = await hs.server_of(room)
    if not found:
        return
    server, rules, gate, lockdown = found
    if await hs.level(room, sender) >= MODERATOR:
        return
    event_id = event.get("event_id")

    member = await hs.get_state(server, "m.room.member", sender)
    now = int(time.time() * 1000)
    if why := (lockdown_says(lockdown, member, now) if lockdown else None):
        await hs.redact(room, event_id, f"Lockdown: {why}")
        if hs.should_notice(room, sender):
            await hs.send(room, notice(f"Your message was removed: {why}.", sender))
        return
    why = gate_says(gate, member, now) if gate else None
    if why:
        await hs.redact(room, event_id, f"Join gate: {why}")
        if hs.should_notice(room, sender):
            await hs.send(room, notice(f"Your message was removed: {why}. Open the server in Miscord to see its rules.", sender))
        return

    content = event.get("content") or {}
    if kind == "m.room.encrypted" or not rules:
        return
    broken = broken_rule(rules, content)
    if not broken:
        return
    rule, why = broken
    action = rule.get("action", "block")
    name = rule.get("name") or why
    alert_room = rules.get("alert_room")
    if action == "block":
        await hs.redact(room, event_id, f"AutoMod: {name}")
        if hs.should_notice(room, sender):
            await hs.send(room, notice(f"AutoMod removed a message: it had {why}.", sender))
    elif action == "warn":
        await hs.send(room, notice(f"Heads up: that message has {why}, against this server's rules.", sender, event_id))
    if alert_room and action in ("block", "alert"):
        quoted = (content.get("body") or "")[:300]
        done = "removed" if action == "block" else "flagged"
        await hs.send(alert_room, notice(f"AutoMod {done} a message by {sender} in {room} ({name}):\n> {quoted}"))


async def transactions(request: web.Request) -> web.Response:
    token = request.headers.get("Authorization", "").removeprefix("Bearer ") or request.query.get("access_token")
    if token != HS_TOKEN:
        return web.json_response({"errcode": "M_FORBIDDEN"}, status=403)
    body = await request.json()
    hs: Homeserver = request.app["hs"]
    for event in body.get("events", []):
        try:
            await on_event(hs, event)
        except Exception:  # one bad event mustn't stop the rest
            log.exception("couldn't handle an event in %s", event.get("room_id"))
    return web.json_response({})


async def empty(request: web.Request) -> web.Response:
    token = request.headers.get("Authorization", "").removeprefix("Bearer ") or request.query.get("access_token")
    if token != HS_TOKEN:
        return web.json_response({"errcode": "M_FORBIDDEN"}, status=403)
    # Users and rooms nobody asked for aren't this bot's.
    return web.json_response({"errcode": "M_NOT_FOUND"}, status=404)


async def health(_: web.Request) -> web.Response:
    return web.Response(text="ok")


async def set_profile(hs: Homeserver):
    for _ in range(30):
        try:
            await hs.call("PUT", f"/profile/{q(BOT)}/displayname", {"displayname": "AutoMod"})
            return
        except (RuntimeError, aiohttp.ClientError):
            await asyncio.sleep(2)


async def lifecycle(app: web.Application):
    http = aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=15))
    app["hs"] = Homeserver(http)
    task = asyncio.create_task(set_profile(app["hs"]))
    yield
    task.cancel()
    await http.close()


def make_app() -> web.Application:
    app = web.Application(client_max_size=4 * 1024 * 1024)
    app.cleanup_ctx.append(lifecycle)
    for prefix in ("/_matrix/app/v1", ""):
        app.router.add_put(f"{prefix}/transactions/{{txn}}", transactions)
        app.router.add_get(f"{prefix}/users/{{user}}", empty)
        app.router.add_get(f"{prefix}/rooms/{{alias}}", empty)
    app.router.add_get("/health", health)
    return app


def main():
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    logging.getLogger("aiohttp").setLevel(logging.WARNING)
    web.run_app(make_app(), port=PORT, access_log=None, print=None)


if __name__ == "__main__":
    main()
