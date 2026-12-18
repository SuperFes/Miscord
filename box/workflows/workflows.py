"""Workflows: a server's automations, set up in Miscord with no code, as
Discord's: when someone joins, post this; every Monday at nine, post that;
a form in a channel whose answers go to another.

A server's admins make them in its settings, kept in the server's own state
as `com.miscord.workflows`:

    {"workflows": [
      {"id": "w1", "name": "Welcome", "enabled": true,
       "when": {"type": "join"},
       "then": {"type": "post", "room": "!lobby:x", "text": "Welcome, {user}!"}},
      {"id": "w2", "name": "Standup", "enabled": true,
       "when": {"type": "schedule", "every": "week", "weekday": 0, "time": "09:00",
                "tz": "Europe/Berlin"},
       "then": {"type": "post", "room": "!team:x", "text": "What's everyone on this week?"}},
      {"id": "w3", "name": "Applications", "enabled": true,
       "when": {"type": "form", "room": "!apply:x", "text": "Want to help run things?",
                "button": "Apply", "title": "Your application",
                "fields": [{"id": "name", "label": "Name"},
                           {"id": "why", "label": "Why", "style": "paragraph", "required": false}]},
       "then": {"type": "post", "room": "!mods:x", "text": "{user} applied:\\n{answers}"}}
    ]}

A game server's status, a card kept up to date (and pinned, where the bot
may) in the channel it posts in, asked once a minute: Minecraft (Java
edition's status ping) or `source`, Steam's A2S that Valve's games and most
others on Steam answer. Only public addresses are asked; see gameservers.py.

      {"id": "w5", "name": "Survival", "enabled": true,
       "when": {"type": "gameserver", "game": "minecraft",
                "address": "mc.example.org:25565", "name": "Survival"},
       "then": {"type": "post", "room": "!status:x", "text": ""}}

Following another server's announcement channel, as Discord's "Follow":

      {"id": "w4", "name": "Following Game Night", "enabled": true,
       "when": {"type": "follow", "room": "!news:other", "server": "!gn:other",
                "via": ["other"], "source": "Game Night #news"},
       "then": {"type": "post", "room": "!updates:x", "text": ""}}

A post when a Twitch or YouTube channel goes live, once a stream, with the
keys its admins gave the bot (see livealerts.py; they're never in here):

      {"id": "w6", "name": "Kai's streams", "enabled": true,
       "when": {"type": "live", "platform": "twitch", "channel": "kai"},
       "then": {"type": "post", "room": "!streams:x", "text": "🔴 {name} is live: {title}\n{url}"}}

The bot joins the followed channel (through its server first, if the channel
only lets the server's members in) and reposts each new message, marked as
forwarded (MSC2723) from there, with a line saying where it's from for apps
that don't show the mark. The channel can't be encrypted: the bot can't read
it.

`weekday` is 0 for Monday to 6 for Sunday, `every` is `day` or `week`, `tz` an
IANA zone (UTC without it). In the text, `{user}` is who joined or answered,
and `{answers}` a form's answers, a line each.

A form is a message with a button that opens it (MSC4139's prompts, with
Miscord's `com.miscord.form`; see docs/bot-prompts.md), posted when the
workflow's made or changed. An answer is a reply to it the bot reads, so
forms need a channel that isn't encrypted; joins and schedules work anywhere.

Miscord adds this bot to the server and its channels, as it does AutoMod.
What it's done is kept in its own account data: when each schedule last ran,
and which message is each form's. An application service: Synapse passes it
the events of rooms it's in.
"""

import asyncio
import hashlib
import html
import json
import logging
import os
import time
import urllib.parse
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

import aiohttp
from aiohttp import web

import gameservers
import livealerts

DOMAIN = os.environ["MISCORD_DOMAIN"]
SYNAPSE = os.environ.get("SYNAPSE_URL", "http://synapse:8008")
AS_TOKEN = os.environ["WORKFLOWS_AS_TOKEN"]
HS_TOKEN = os.environ["WORKFLOWS_HS_TOKEN"]
BOT = f"@{os.environ.get('WORKFLOWS_LOCALPART', 'workflows')}:{DOMAIN}"
PORT = int(os.environ.get("WORKFLOWS_PORT", "8080"))

WORKFLOWS = "com.miscord.workflows"
KEPT = "com.miscord.workflows.kept"
PROMPTS = "org.matrix.msc4139.prompts"
USED = ("org.matrix.msc4139.used_prompt", "m.used_prompt")
FIELDS = "com.miscord.fields"
# How often schedules and forms are looked at, in seconds.
TICK = float(os.environ.get("WORKFLOWS_TICK", "30"))
# How long a server's workflows are trusted before asking again, besides
# being dropped when they change.
CACHE_SECONDS = 120
# A schedule that was due longer ago than this (the box was down) is let go.
LATE = 6 * 3600
# How often a game server is asked how it is, in seconds.
GAME_EVERY = float(os.environ.get("WORKFLOWS_GAME_EVERY", "60"))

log = logging.getLogger("workflows")


# ---- Workflows: what they say, without the homeserver ----


def parse(content: dict | None) -> list[dict]:
    """A server's workflows that make sense, the rest left out."""
    found = []
    for wf in (content or {}).get("workflows") or []:
        if not isinstance(wf, dict) or not isinstance(wf.get("id"), str):
            continue
        when, then = wf.get("when") or {}, wf.get("then") or {}
        if when.get("type") not in ("join", "schedule", "form", "follow", "gameserver", "live"):
            continue
        if then.get("type") != "post" or not isinstance(then.get("room"), str):
            continue
        if when["type"] == "form" and (not isinstance(when.get("room"), str) or not form_fields(when)):
            continue
        if when["type"] == "schedule" and parse_time(when.get("time")) is None:
            continue
        if when["type"] == "follow" and not isinstance(when.get("room"), str):
            continue
        if when["type"] == "gameserver" and not (
            when.get("game") in gameservers.DEFAULT_PORTS and isinstance(when.get("address"), str)
        ):
            continue
        if when["type"] == "live" and not (
            when.get("platform") in livealerts.PLATFORMS
            and isinstance(when.get("channel"), str)
            and livealerts.channel_of(when["platform"], when["channel"])
        ):
            continue
        found.append(wf)
    return found


def parse_time(value) -> tuple[int, int] | None:
    try:
        h, m = str(value).split(":")
        h, m = int(h), int(m)
    except (ValueError, AttributeError):
        return None
    return (h, m) if 0 <= h < 24 and 0 <= m < 60 else None


def zone(name) -> timezone | ZoneInfo:
    try:
        return ZoneInfo(name) if name else timezone.utc
    except (ZoneInfoNotFoundError, ValueError):
        return timezone.utc


def latest_slot(when: dict, now: datetime) -> datetime:
    """The latest time at or before `now` the schedule was due."""
    h, m = parse_time(when.get("time")) or (9, 0)
    local = now.astimezone(zone(when.get("tz")))
    slot = local.replace(hour=h, minute=m, second=0, microsecond=0)
    if slot > local:
        slot -= timedelta(days=1)
    if when.get("every") == "week":
        weekday = int(when.get("weekday", 0)) % 7
        while slot.weekday() != weekday:
            slot -= timedelta(days=1)
    # Through a clock change, the wall time again, not the hours.
    return slot.replace(hour=h, minute=m)


def due(when: dict, last_run: float, now: datetime) -> bool:
    """Whether a schedule last run at `last_run` (seconds) is due again."""
    slot = latest_slot(when, now).timestamp()
    return slot > last_run and now.timestamp() - slot < LATE


def form_fields(when: dict) -> list[dict]:
    fields = []
    for f in (when.get("fields") or [])[:5]:
        if isinstance(f, dict) and isinstance(f.get("id"), str) and f["id"]:
            fields.append(f)
    return fields


def prompt_id(wf: dict) -> str:
    return f"workflow:{wf['id']}"


def form_message(wf: dict) -> dict:
    """The message a form workflow posts: its text, and a button opening it."""
    when = wf["when"]
    text = when.get("text") or wf.get("name") or "Fill this in"
    button = when.get("button") or "Open"
    fields = [
        {
            "id": f["id"],
            "label": f.get("label") or f["id"],
            "style": "paragraph" if f.get("style") == "paragraph" else "short",
            "required": f.get("required", True) is not False,
            **({"placeholder": f["placeholder"]} if f.get("placeholder") else {}),
        }
        for f in form_fields(when)
    ]
    return {
        "msgtype": "m.notice",
        "body": f"{text}\n\n(Open it in Miscord to fill it in.)",
        PROMPTS: {
            "intro": {"type": "m.message", "content": {"m.text": [{"body": text}]}},
            "prompts": [
                {
                    "type": "com.miscord.form",
                    "id": prompt_id(wf),
                    "label": {"m.text": [{"body": button}]},
                    "title": when.get("title") or button,
                    "fields": fields,
                }
            ],
        },
    }


def form_hash(wf: dict) -> str:
    """What a form's message shows, so a change posts it again."""
    when = wf["when"]
    shown = {k: when.get(k) for k in ("room", "text", "button", "title", "fields")}
    return hashlib.sha256(json.dumps(shown, sort_keys=True).encode()).hexdigest()[:16]


def answers_of(wf: dict, content: dict) -> list[tuple[str, str]] | None:
    """A form's answers in a reply, as (label, value), its order; None when
    the reply isn't to this form."""
    used = next((content[k] for k in USED if isinstance(content.get(k), dict)), None)
    if not used or used.get("id") != prompt_id(wf):
        return None
    filled = used.get(FIELDS) or {}
    return [
        (f.get("label") or f["id"], str(filled[f["id"]]))
        for f in form_fields(wf["when"])
        if isinstance(filled.get(f["id"]), (str, int, float)) and str(filled[f["id"]]).strip()
    ]


def fill(text: str, user: str | None = None, answers: list[tuple[str, str]] | None = None) -> dict:
    """`text` as a message, `{user}` a mention and `{answers}` a line each."""
    body, rich = text, html.escape(text)
    if user:
        body = body.replace("{user}", user)
        pill = f'<a href="https://matrix.to/#/{html.escape(user)}">{html.escape(user)}</a>'
        rich = rich.replace("{user}", pill)
    lines = answers or []
    body = body.replace("{answers}", "\n".join(f"{k}: {v}" for k, v in lines))
    rich = rich.replace(
        "{answers}", "<br>".join(f"<b>{html.escape(k)}</b>: {html.escape(v)}" for k, v in lines)
    )
    return {
        "msgtype": "m.text",
        "body": body,
        "format": "org.matrix.custom.html",
        "formatted_body": rich.replace("\n", "<br>"),
        "m.mentions": {"user_ids": [user] if user and "{user}" in text else []},
    }


FORWARD_INFO = "org.matrix.msc2723.forward_info"
# What a repost leaves behind: it's its own message here.
NOT_REPOSTED = ("m.relates_to", "m.new_content", "m.mentions", FORWARD_INFO, "m.forwarded")


def repost(event: dict, source: str) -> dict | None:
    """A followed channel's message as it's posted here: marked forwarded
    from there, and for apps that don't show that, a line naming `source`.
    `None` for what isn't a new message (an edit, a reaction)."""
    content = event.get("content") or {}
    if event.get("type") != "m.room.message" or not isinstance(content.get("msgtype"), str):
        return None
    if (content.get("m.relates_to") or {}).get("rel_type") == "m.replace":
        return None
    out = {k: v for k, v in content.items() if k not in NOT_REPOSTED}
    out[FORWARD_INFO] = {
        "event_id": event.get("event_id"),
        "room_id": event.get("room_id"),
        "sender": event.get("sender"),
        "origin_server_ts": event.get("origin_server_ts"),
    }
    out["m.mentions"] = {}
    if content["msgtype"] in ("m.text", "m.notice", "m.emote") and source:
        out["body"] = f"📣 {source}\n{content.get('body', '')}"
        rich = content.get("formatted_body") if content.get("format") == "org.matrix.custom.html" else None
        rich = rich if isinstance(rich, str) else html.escape(content.get("body", "")).replace("\n", "<br>")
        out["format"] = "org.matrix.custom.html"
        out["formatted_body"] = f"<p><b>📣 {html.escape(source)}</b></p>{rich}"
    return out


def joined_now(event: dict) -> bool:
    """A member event that's someone coming in, not a profile change."""
    if event.get("content", {}).get("membership") != "join":
        return False
    before = (event.get("unsigned") or {}).get("prev_content") or {}
    return before.get("membership") != "join"


# ---- The homeserver ----


class Homeserver:
    def __init__(self, http: aiohttp.ClientSession):
        self.http = http
        self.workflows: dict[str, tuple[float, list[dict]]] = {}
        self.kept: dict = {"runs": {}, "forms": {}, "games": {}, "lives": {}}
        # The keys each server's admins gave, by server: kept apart from
        # the rest, and never logged.
        self.keys: dict[str, dict] = {}
        self.twitch = livealerts.Twitch(http)
        self.youtube = livealerts.YouTube(http)
        # When each game server was last asked (not kept: asked again on
        # starting).
        self.asked: dict[str, float] = {}
        # Followed channels: which servers' workflows repost from each.
        self.follows: dict[str, list[tuple[str, dict]]] = {}

    async def call(self, method: str, path: str, body: dict | None = None, ok_missing: bool = False):
        sep = "&" if "?" in path else "?"
        url = f"{SYNAPSE}/_matrix/client/v3{path}{sep}user_id={q(BOT)}"
        headers = {"Authorization": f"Bearer {AS_TOKEN}"}
        async with self.http.request(method, url, json=body, headers=headers) as r:
            if ok_missing and r.status == 404:
                return None
            data = await r.json(content_type=None) if r.content_length != 0 else {}
            if r.status >= 400:
                raise RuntimeError(f"{method} {path}: {r.status} {data}")
            return data

    async def server_workflows(self, room: str) -> list[dict]:
        cached = self.workflows.get(room)
        if cached and time.monotonic() - cached[0] < CACHE_SECONDS:
            return cached[1]
        try:
            content = await self.call("GET", f"/rooms/{q(room)}/state/{q(WORKFLOWS)}/", ok_missing=True)
        except RuntimeError as e:
            log.debug("no workflows in %s: %s", room, e)
            content = None
        found = parse(content)
        self.workflows[room] = (time.monotonic(), found)
        return found

    def forget(self, room: str):
        self.workflows.pop(room, None)

    async def rooms(self) -> list[str]:
        return (await self.call("GET", "/joined_rooms")).get("joined_rooms", [])

    async def send(self, room: str, content: dict) -> str:
        txn = f"workflows{time.time_ns()}"
        sent = await self.call("PUT", f"/rooms/{q(room)}/send/m.room.message/{txn}", content)
        return sent.get("event_id", "")

    async def edit(self, room: str, event_id: str, content: dict):
        new = {k: v for k, v in content.items() if k != "m.mentions"}
        await self.send(
            room,
            {
                **content,
                "body": f"* {content['body']}",
                "m.new_content": new,
                "m.relates_to": {"rel_type": "m.replace", "event_id": event_id},
            },
        )

    async def pin(self, room: str, event_id: str, instead_of: str | None = None):
        """Pins a card, unpinning the one it takes the place of; fine if the
        bot may not."""
        try:
            state = await self.call("GET", f"/rooms/{q(room)}/state/m.room.pinned_events/", ok_missing=True) or {}
            pinned = [e for e in state.get("pinned") or [] if isinstance(e, str) and e != instead_of]
            await self.call("PUT", f"/rooms/{q(room)}/state/m.room.pinned_events/", {"pinned": [event_id, *pinned]})
        except RuntimeError as e:
            log.info("couldn't pin in %s: %s", room, e)

    async def load_kept(self):
        try:
            kept = await self.call("GET", f"/user/{q(BOT)}/account_data/{q(KEPT)}", ok_missing=True)
        except RuntimeError as e:
            log.warning("couldn't read what was kept: %s", e)
            kept = None
        if kept:
            self.kept = {
                "runs": kept.get("runs") or {},
                "forms": kept.get("forms") or {},
                "games": kept.get("games") or {},
                "lives": kept.get("lives") or {},
            }
        try:
            keys = await self.call("GET", f"/user/{q(BOT)}/account_data/{q(livealerts.KEYS)}", ok_missing=True)
        except RuntimeError as e:
            log.warning("couldn't read the keys given: %s", e)
            keys = None
        self.keys = {k: v for k, v in (keys or {}).items() if isinstance(v, dict)}

    async def save_keys(self):
        await self.call("PUT", f"/user/{q(BOT)}/account_data/{q(livealerts.KEYS)}", self.keys)

    async def save_kept(self):
        try:
            await self.call("PUT", f"/user/{q(BOT)}/account_data/{q(KEPT)}", self.kept)
        except RuntimeError as e:
            log.warning("couldn't keep what was done: %s", e)


def q(s: str) -> str:
    return urllib.parse.quote(s, safe="")


def key(server: str, wf: dict) -> str:
    return f"{server}|{wf['id']}"


# ---- What sets them off ----


async def run(hs: Homeserver, wf: dict, user: str | None = None, answers=None):
    then = wf["then"]
    try:
        await hs.send(then["room"], fill(then.get("text") or "", user, answers))
        log.info("ran %s (%s)", wf.get("name") or wf["id"], wf["when"]["type"])
    except RuntimeError as e:
        log.warning("workflow %s couldn't post in %s: %s", wf["id"], then["room"], e)


async def on_event(hs: Homeserver, event: dict):
    kind, room, sender = event.get("type"), event.get("room_id"), event.get("sender")
    if not room or not sender:
        return
    if "state_key" in event:
        if kind == WORKFLOWS:
            hs.forget(room)
            return
        if kind != "m.room.member":
            return
        member = event["state_key"]
        if member == BOT:
            if event.get("content", {}).get("membership") == "invite":
                try:
                    await hs.call("POST", f"/join/{q(room)}", {})
                    log.info("joined %s", room)
                except RuntimeError as e:
                    log.warning("couldn't join %s: %s", room, e)
            return
        if joined_now(event):
            for wf in await hs.server_workflows(room):
                if wf.get("enabled", True) and wf["when"]["type"] == "join":
                    await run(hs, wf, user=member)
        return
    if kind != "m.room.message" or sender == BOT:
        return
    for server, wf in hs.follows.get(room, []):
        content = repost(event, wf["when"].get("source") or "")
        if content is None:
            continue
        try:
            await hs.send(wf["then"]["room"], content)
            log.info("reposted from %s for %s", room, server)
        except RuntimeError as e:
            log.warning("follow %s couldn't post in %s: %s", wf["id"], wf["then"]["room"], e)
    content = event.get("content") or {}
    if not any(isinstance(content.get(k), dict) for k in USED):
        return
    replied = ((content.get("m.relates_to") or {}).get("m.in_reply_to") or {}).get("event_id")
    for form_key, posted in hs.kept["forms"].items():
        if posted.get("event") != replied or posted.get("room") != room:
            continue
        server = form_key.split("|", 1)[0]
        for wf in await hs.server_workflows(server):
            if key(server, wf) != form_key or not wf.get("enabled", True):
                continue
            answers = answers_of(wf, content)
            if answers is not None:
                await run(hs, wf, user=sender, answers=answers)


async def tick(hs: Homeserver, now: datetime):
    """Runs the schedules that are due, posts forms new or changed, and
    joins channels newly followed."""
    changed = False
    joined = await hs.rooms()
    follows: dict[str, list[tuple[str, dict]]] = {}
    for server in joined:
        for wf in await hs.server_workflows(server):
            if not wf.get("enabled", True):
                continue
            k, when = key(server, wf), wf["when"]
            if when["type"] == "follow":
                follows.setdefault(when["room"], []).append((server, wf))
                if when["room"] not in joined:
                    await follow(hs, when)
                    joined.append(when["room"])
                continue
            if when["type"] == "schedule":
                last = hs.kept["runs"].get(k)
                if last is None:
                    # Made just now: from the next time it comes round.
                    hs.kept["runs"][k] = now.timestamp()
                    changed = True
                elif due(when, last, now):
                    hs.kept["runs"][k] = now.timestamp()
                    changed = True
                    await run(hs, wf)
            elif when["type"] == "gameserver":
                changed = await game_server(hs, k, wf, now) or changed
            elif when["type"] == "live":
                changed = await live_alert(hs, k, server, wf) or changed
            elif when["type"] == "form":
                posted = hs.kept["forms"].get(k) or {}
                if posted.get("hash") == form_hash(wf):
                    continue
                try:
                    event_id = await hs.send(when["room"], form_message(wf))
                except RuntimeError as e:
                    log.warning("couldn't post form %s in %s: %s", wf["id"], when["room"], e)
                    continue
                hs.kept["forms"][k] = {"room": when["room"], "event": event_id, "hash": form_hash(wf)}
                changed = True
    hs.follows = follows
    if changed:
        await hs.save_kept()


def game_hash(wf: dict) -> str:
    when = wf["when"]
    what = [when.get("game"), when.get("address"), when.get("name"), wf["then"].get("room")]
    return hashlib.sha256(json.dumps(what).encode()).hexdigest()[:16]


async def game_server(hs: Homeserver, k: str, wf: dict, now: datetime) -> bool:
    """Asks a game server how it is, once a minute, and posts its card (or
    edits it when what it shows changed); whether anything kept changed."""
    if time.monotonic() - hs.asked.get(k, float("-inf")) < GAME_EVERY:
        return False
    hs.asked[k] = time.monotonic()
    when, room = wf["when"], wf["then"]["room"]
    game, address, name = when.get("game", ""), when.get("address", ""), when.get("name", "")
    try:
        status = await gameservers.ask(game, address)
    except gameservers.Refused as e:
        log.warning("won't ask %s's game server %s: %s", wf["id"], address, e)
        return False
    posted = hs.kept["games"].get(k)
    fresh = posted is None or posted.get("hash") != game_hash(wf)
    if not fresh and not gameservers.changed(posted.get("status"), status):
        return False
    content = gameservers.card(name, game, address, status, now.timestamp())
    try:
        if fresh:
            event_id = await hs.send(room, content)
            await hs.pin(room, event_id, instead_of=(posted or {}).get("event") if posted and posted.get("room") == room else None)
        else:
            event_id = posted["event"]
            await hs.edit(room, event_id, content)
    except RuntimeError as e:
        log.warning("couldn't post %s's game server card in %s: %s", wf["id"], room, e)
        return False
    hs.kept["games"][k] = {"room": room, "event": event_id, "hash": game_hash(wf), "status": status}
    return True


async def live_alert(hs: Homeserver, k: str, server: str, wf: dict) -> bool:
    """Asks whether a channel's live, as often as its platform allows, and
    posts once a stream; whether anything kept changed."""
    when = wf["when"]
    platform = when["platform"]
    if time.monotonic() - hs.asked.get(k, float("-inf")) < livealerts.EVERY[platform]:
        return False
    hs.asked[k] = time.monotonic()
    keys = hs.keys.get(server, {}).get(platform)
    if not keys:
        log.info("%s has no %s keys for %s", server, platform, wf["id"])
        return False
    channel = livealerts.channel_of(platform, when["channel"])
    try:
        if platform == "twitch":
            live = (await hs.twitch.live(keys, [channel])).get(channel)
        else:
            live = await hs.youtube.live(keys, channel)
    except (livealerts.Refused, aiohttp.ClientError, KeyError, ValueError) as e:
        log.warning("couldn't ask %s about %s for %s: %s", platform, channel, wf["id"], e)
        return False
    was = hs.kept["lives"].get(k)
    if live is None:
        if was is None:
            return False
        hs.kept["lives"].pop(k, None)
        return True
    if was and was.get("stream") == live["id"]:
        return False
    if when.get("name"):
        live = {**live, "name": when["name"]}
    try:
        await hs.send(wf["then"]["room"], fill(livealerts.message(wf["then"].get("text") or "", live)))
    except RuntimeError as e:
        log.warning("couldn't post %s's live alert: %s", wf["id"], e)
        return False
    hs.kept["lives"][k] = {"stream": live["id"]}
    return True


async def follow(hs: Homeserver, when: dict):
    """Joins a followed channel, through its server first if it only lets
    the server's members in."""
    via = "&".join(f"server_name={q(v)}" for v in when.get("via") or [] if isinstance(v, str))
    path = f"/join/{q(when['room'])}" + (f"?{via}" if via else "")
    try:
        await hs.call("POST", path, {})
        log.info("following %s", when["room"])
        return
    except RuntimeError as e:
        if not isinstance(when.get("server"), str):
            log.warning("couldn't follow %s: %s", when["room"], e)
            return
    try:
        await hs.call("POST", f"/join/{q(when['server'])}" + (f"?{via}" if via else ""), {})
        await hs.call("POST", path, {})
        log.info("following %s, through %s", when["room"], when["server"])
    except RuntimeError as e:
        log.warning("couldn't follow %s: %s", when["room"], e)


async def ticking(hs: Homeserver):
    await hs.load_kept()
    while True:
        try:
            await tick(hs, datetime.now(timezone.utc))
        except Exception:
            log.exception("workflows tick")
        await asyncio.sleep(TICK)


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
    return web.json_response({"errcode": "M_NOT_FOUND"}, status=404)


class Refused(Exception):
    def __init__(self, status: int, errcode: str, error: str):
        self.status, self.errcode, self.error = status, errcode, error


async def admin_of(hs: Homeserver, body: dict) -> str:
    """The server whose keys these are, if who's asking may change its
    workflows: proved with an OpenID token, a member of it, with the level
    to change them."""
    server, token = body.get("server"), body.get("openid_token") or {}
    if not isinstance(server, str) or not server.startswith("!") or not isinstance(token, dict):
        raise Refused(400, "M_BAD_JSON", "server and openid_token are needed")
    # This server's users only: the keys are this box's to keep.
    if token.get("matrix_server_name") != DOMAIN or not isinstance(token.get("access_token"), str):
        raise Refused(403, "M_FORBIDDEN", "Only this server's users can give the bot keys")
    query = urllib.parse.urlencode({"access_token": token["access_token"]})
    async with hs.http.get(f"{SYNAPSE}/_matrix/federation/v1/openid/userinfo?{query}") as r:
        if r.status != 200:
            raise Refused(401, "M_UNKNOWN_TOKEN", "The OpenID token wasn't accepted")
        user = (await r.json()).get("sub", "")
    if not user.endswith(f":{DOMAIN}"):
        raise Refused(403, "M_FORBIDDEN", "Only this server's users can give the bot keys")
    try:
        member = await hs.call("GET", f"/rooms/{q(server)}/state/m.room.member/{q(user)}", ok_missing=True) or {}
        levels = await hs.call("GET", f"/rooms/{q(server)}/state/m.room.power_levels/", ok_missing=True) or {}
    except RuntimeError as e:
        raise Refused(403, "M_FORBIDDEN", "The bot isn't in that server") from e
    users = levels.get("users") or {}
    mine = users.get(user, levels.get("users_default", 0))
    needed = (levels.get("events") or {}).get(WORKFLOWS, levels.get("state_default", 50))
    if member.get("membership") != "join" or not isinstance(mine, int) or mine < needed:
        raise Refused(403, "M_FORBIDDEN", "Only those who can change the server's workflows can give it keys")
    return server


async def keys(request: web.Request) -> web.Response:
    """POST /workflows/keys {"server", "openid_token", "twitch"?, "youtube"?,
    "clear"?: ["twitch"]}: keeps or forgets an admin's keys; says which are
    set, never what they are. Without keys or clear, only says."""
    hs: Homeserver = request.app["hs"]
    try:
        body = await request.json()
        if not isinstance(body, dict):
            raise ValueError
    except ValueError:
        return web.json_response({"errcode": "M_NOT_JSON"}, status=400)
    try:
        server = await admin_of(hs, body)
    except Refused as e:
        return web.json_response({"errcode": e.errcode, "error": e.error}, status=e.status)
    given = livealerts.tidy_keys(body)
    clear = [p for p in body.get("clear") or [] if p in livealerts.PLATFORMS]
    if given or clear:
        mine = {**hs.keys.get(server, {}), **given}
        for p in clear:
            mine.pop(p, None)
        before = hs.keys.get(server)
        hs.keys[server] = mine
        try:
            await hs.save_keys()
        except RuntimeError as e:
            if before is None:
                hs.keys.pop(server, None)
            else:
                hs.keys[server] = before
            log.warning("couldn't keep %s's keys: %s", server, e)
            return web.json_response({"errcode": "M_UNKNOWN", "error": "Couldn't keep the keys"}, status=502)
        log.info("%s's keys: %s", server, livealerts.which_set(mine))
    return web.json_response(livealerts.which_set(hs.keys.get(server)))


async def health(_: web.Request) -> web.Response:
    return web.Response(text="ok")


async def set_profile(hs: Homeserver):
    for _ in range(30):
        try:
            await hs.call("PUT", f"/profile/{q(BOT)}/displayname", {"displayname": "Workflows"})
            return
        except (RuntimeError, aiohttp.ClientError):
            await asyncio.sleep(2)


async def lifecycle(app: web.Application):
    http = aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=15))
    app["hs"] = Homeserver(http)
    tasks = [asyncio.create_task(set_profile(app["hs"])), asyncio.create_task(ticking(app["hs"]))]
    yield
    for task in tasks:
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
    app.router.add_post("/workflows/keys", keys)
    return app


def main():
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    logging.getLogger("aiohttp").setLevel(logging.WARNING)
    web.run_app(make_app(), port=PORT, access_log=None, print=None)


if __name__ == "__main__":
    main()
