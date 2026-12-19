"""Calendar feeds: a server's events for calendar apps to subscribe to.

Google Calendar, Apple Calendar, Outlook and Thunderbird can subscribe to an
iCalendar link and fetch it again every few hours. Miscord asks this service
for a link to one server's events, private to whoever asked: a secret in
the link stands for them and that server. Every fetch checks they're still
in the server, so leaving it ends the feed; asking again with "reset" makes
a new link and ends the old one.

People prove who they are with an OpenID token from their homeserver, as for
calls and polls. The events are MSC4569's, JSCalendar state in the server's
space, read through Synapse's admin API with a short-lived token MAS issues
this service (a personal session of its own account, `miscord-calendar`),
so it reads any space this homeserver is in without joining it.

A feed can also be every server someone's in ("server_id": "*all"), or of
those only the events they've said they're going to or interested in
("*going"), read from their MSC4569 answers.

    POST /calendar/feed   {"server_id", "openid_token", "reset"?}  -> {"url", "webcal"}
    POST /calendar/revoke {"server_id", "openid_token"}            -> {}
    GET  /calendar/f/<secret>.ics                                  -> text/calendar
"""

import base64
import json
import datetime as dt
import logging
import os
import re
import secrets
import sqlite3
import time
import urllib.parse
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

import aiohttp
from aiohttp import web

DOMAIN = os.environ["MISCORD_DOMAIN"]
SYNAPSE = os.environ.get("SYNAPSE_URL", "http://synapse:8008")
MAS = os.environ.get("MAS_URL", "http://mas:8080")
MAS_ADMIN = os.environ.get("MAS_ADMIN_URL", "http://mas:8081")
MAS_CLIENT_ID = os.environ.get("MAS_CLIENT_ID", "")
MAS_CLIENT_SECRET = os.environ.get("MAS_CLIENT_SECRET", "")
PUBLIC_URL = os.environ.get("CALENDAR_PUBLIC_URL", f"https://matrix.{DOMAIN}/calendar").rstrip("/")
DB = os.environ.get("CALENDAR_DB", "/data/calendar.db")
PORT = int(os.environ.get("CALENDAR_PORT", "8080"))

EVENT_TYPE = "de.connect2x.msc4569.jscalendar.event"
PATCH_TYPE = "de.connect2x.msc4569.jscalendar.patch"
# Feeds of more than one server, by what stands for the server.
EVERY = "*all"
GOING = "*going"
# Pages of someone's answers read per server, a hundred each.
ANSWER_PAGES = 10
MISCORD = "com.miscord.event"
ACCOUNT = "miscord-calendar"
# How long a feed's events and its server's members are kept between fetches.
CACHE_SECONDS = 300
# Past events kept in a feed, so last week's still shows.
KEEP_PAST = dt.timedelta(days=60)

log = logging.getLogger("calendar")


class Refused(Exception):
    def __init__(self, status: int, errcode: str, error: str):
        self.status, self.errcode, self.error = status, errcode, error


def open_db(path: str) -> sqlite3.Connection:
    db = sqlite3.connect(path)
    db.executescript(
        """
        CREATE TABLE IF NOT EXISTS feeds (
            secret TEXT PRIMARY KEY, user_id TEXT NOT NULL, room_id TEXT NOT NULL,
            created_at INTEGER NOT NULL, fetched_at INTEGER,
            UNIQUE (user_id, room_id)
        );
        CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        """
    )
    return db


# --- Who's asking ---------------------------------------------------------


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


async def user_of(http: aiohttp.ClientSession, token) -> str:
    """Who an OpenID token is for, as their homeserver says."""
    if not isinstance(token, dict):
        raise Refused(400, "M_BAD_JSON", "openid_token is needed")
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
    return user


# --- Reading the homeserver -----------------------------------------------


class Homeserver:
    """Synapse's admin API, with a token from MAS renewed as it runs out."""

    def __init__(self, http: aiohttp.ClientSession, db: sqlite3.Connection):
        self.http, self.db = http, db
        self.token, self.expires = None, 0.0
        self.cache: dict[tuple[str, str], tuple[float, object]] = {}

    async def _mas_token(self) -> str:
        basic = base64.b64encode(f"{MAS_CLIENT_ID}:{MAS_CLIENT_SECRET}".encode()).decode()
        async with self.http.post(
            f"{MAS}/oauth2/token",
            data={"grant_type": "client_credentials", "scope": "urn:mas:admin"},
            headers={"Authorization": f"Basic {basic}"},
        ) as r:
            if r.status != 200:
                raise Refused(502, "M_UNKNOWN", "The calendar service can't sign in to MAS")
            return (await r.json())["access_token"]

    async def _account(self, mas: dict) -> str:
        """MAS's ID for this service's own account, made the first time."""
        async with self.http.get(f"{MAS_ADMIN}/api/admin/v1/users/by-username/{ACCOUNT}", headers=mas) as r:
            if r.status == 200:
                user = (await r.json())["data"]
                if user["attributes"].get("admin"):
                    return user["id"]
                uid = user["id"]
            else:
                async with self.http.post(f"{MAS_ADMIN}/api/admin/v1/users", headers=mas, json={"username": ACCOUNT}) as made:
                    if made.status not in (200, 201):
                        raise Refused(502, "M_UNKNOWN", f"Couldn't make the calendar's account: {await made.text()}")
                    uid = (await made.json())["data"]["id"]
        # Allowed to ask for the admin API's scope, which it's given below.
        async with self.http.post(f"{MAS_ADMIN}/api/admin/v1/users/{uid}/set-admin", headers=mas, json={"admin": True}) as r:
            if r.status != 200:
                raise Refused(502, "M_UNKNOWN", "Couldn't let the calendar's account read the homeserver")
        return uid

    async def _renew(self):
        mas = {"Authorization": f"Bearer {await self._mas_token()}"}
        hour = {"expires_in": 3600}
        row = self.db.execute("SELECT value FROM settings WHERE key='session'").fetchone()
        body = None
        if row:
            # The same session each time, its token renewed.
            async with self.http.post(f"{MAS_ADMIN}/api/admin/v1/personal-sessions/{row[0]}/regenerate", headers=mas, json=hour) as r:
                if r.status == 200:
                    body = await r.json()
        if body is None:
            account = await self._account(mas)
            session = {
                "actor_user_id": account,
                "human_name": "Calendar feeds",
                "scope": "urn:matrix:client:api:* urn:synapse:admin:*",
            } | hour
            async with self.http.post(f"{MAS_ADMIN}/api/admin/v1/personal-sessions", headers=mas, json=session) as r:
                if r.status not in (200, 201):
                    raise Refused(502, "M_UNKNOWN", f"MAS wouldn't give the calendar a token: {await r.text()}")
                body = await r.json()
            with self.db:
                self.db.execute(
                    "INSERT INTO settings (key, value) VALUES ('session', ?) ON CONFLICT (key) DO UPDATE SET value=excluded.value",
                    (body["data"]["id"],),
                )
        self.token = body["data"]["attributes"]["access_token"]
        self.expires = time.monotonic() + 3600 - 300

    async def get(self, path: str):
        for attempt in range(2):
            if self.token is None or time.monotonic() > self.expires:
                await self._renew()
            async with self.http.get(f"{SYNAPSE}{path}", headers={"Authorization": f"Bearer {self.token}"}) as r:
                if r.status == 401 and attempt == 0:
                    self.token = None
                    continue
                if r.status == 404:
                    raise Refused(404, "M_NOT_FOUND", "That server isn't known here")
                if r.status != 200:
                    raise Refused(502, "M_UNKNOWN", f"The homeserver answered {r.status}")
                return await r.json()

    async def cached(self, kind: str, room_id: str, fetch):
        hit = self.cache.get((kind, room_id))
        if hit and time.monotonic() - hit[0] < CACHE_SECONDS:
            return hit[1]
        value = await fetch()
        self.cache[(kind, room_id)] = (time.monotonic(), value)
        return value

    async def members(self, room_id: str) -> set[str]:
        path = f"/_synapse/admin/v1/rooms/{urllib.parse.quote(room_id)}/members"
        return await self.cached("members", room_id, lambda: self._members(path))

    async def _members(self, path: str) -> set[str]:
        return set((await self.get(path)).get("members", []))

    async def state(self, room_id: str) -> list[dict]:
        path = f"/_synapse/admin/v1/rooms/{urllib.parse.quote(room_id)}/state"
        return await self.cached("state", room_id, lambda: self._state(path))

    async def _state(self, path: str) -> list[dict]:
        return (await self.get(path)).get("state", [])

    async def joined(self, user: str) -> list[str]:
        """The rooms someone's in."""
        path = f"/_synapse/admin/v1/users/{urllib.parse.quote(user)}/joined_rooms"
        return await self.cached("joined", user, lambda: self._joined(path))

    async def _joined(self, path: str) -> list[str]:
        return [r for r in (await self.get(path)).get("joined_rooms", []) if isinstance(r, str)]

    async def is_space(self, room_id: str) -> bool:
        path = f"/_synapse/admin/v1/rooms/{urllib.parse.quote(room_id)}"
        return await self.cached("space", room_id, lambda: self._is_space(path))

    async def _is_space(self, path: str) -> bool:
        return (await self.get(path)).get("room_type") == "m.space"

    async def answers(self, room_id: str, user: str) -> list[dict]:
        """Someone's MSC4569 answers in a server, newest first."""
        return await self.cached("answers", f"{room_id} {user}", lambda: self._answers(room_id, user))

    async def _answers(self, room_id: str, user: str) -> list[dict]:
        found, start = [], None
        query = {"dir": "b", "limit": "100", "filter": json.dumps({"types": [PATCH_TYPE], "senders": [user]})}
        for _ in range(ANSWER_PAGES):
            if start:
                query["from"] = start
            page = await self.get(f"/_synapse/admin/v1/rooms/{urllib.parse.quote(room_id)}/messages?"
                                  + urllib.parse.urlencode(query))
            found += [e for e in page.get("chunk", []) if isinstance(e, dict)]
            start = page.get("end")
            if not start or not page.get("chunk"):
                break
        return found

    async def room_name(self, room_id: str) -> str | None:
        try:
            state = await self.state(room_id)
        except Refused:
            return None
        return name_of(state)


def name_of(state: list[dict]) -> str | None:
    for e in state:
        if e.get("type") == "m.room.name" and e.get("state_key") == "":
            name = (e.get("content") or {}).get("name")
            if isinstance(name, str) and name.strip():
                return name.strip()
    return None


# --- iCalendar --------------------------------------------------------------

DAYS = {"mo", "tu", "we", "th", "fr", "sa", "su"}
FREQUENCIES = {"yearly", "monthly", "weekly", "daily", "hourly", "minutely", "secondly"}
# JSCalendar's rule parts and iCalendar's names for them.
PARTS = {
    "byMonthDay": "BYMONTHDAY",
    "byMonth": "BYMONTH",
    "byYearDay": "BYYEARDAY",
    "byWeekNo": "BYWEEKNO",
    "byHour": "BYHOUR",
    "byMinute": "BYMINUTE",
    "bySecond": "BYSECOND",
    "bySetPosition": "BYSETPOS",
}


def text(s: str) -> str:
    return s.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,").replace("\r\n", "\\n").replace("\n", "\\n")


def fold(line: str) -> str:
    """Lines longer than 75 octets go on in the next, after a space."""
    out, count = [], 0
    for ch in line:
        size = len(ch.encode())
        if count + size > 74:
            out.append("\r\n ")
            count = 1
        out.append(ch)
        count += size
    return "".join(out)


def local_time(value) -> dt.datetime | None:
    """A JSCalendar LocalDateTime: 2026-12-19T19:00:00."""
    if not isinstance(value, str):
        return None
    try:
        at = dt.datetime.fromisoformat(value)
    except ValueError:
        return None
    return at.replace(tzinfo=None) if at.tzinfo is None else None


def zone_of(name) -> ZoneInfo | None:
    if not isinstance(name, str) or not name:
        return None
    try:
        return ZoneInfo(name)
    except (ZoneInfoNotFoundError, ValueError):
        return None


def basic(at: dt.datetime) -> str:
    return at.strftime("%Y%m%dT%H%M%S")


def rrule(rule: dict, zone: ZoneInfo | None) -> str | None:
    """A JSCalendar recurrence rule as an iCalendar RRULE, or None when it
    can't be said in one."""
    frequency = rule.get("frequency")
    if frequency not in FREQUENCIES or rule.get("rscale", "gregorian") != "gregorian":
        return None
    parts = [f"FREQ={frequency.upper()}"]
    interval = rule.get("interval", 1)
    if isinstance(interval, int) and interval > 1:
        parts.append(f"INTERVAL={interval}")
    days = rule.get("byDay")
    if isinstance(days, list) and days:
        said = []
        for d in days:
            day = d.get("day") if isinstance(d, dict) else None
            if day not in DAYS:
                return None
            nth = d.get("nthOfPeriod")
            said.append(f"{nth if isinstance(nth, int) and nth != 0 else ''}{day.upper()}")
        parts.append(f"BYDAY={','.join(said)}")
    for key, name in PARTS.items():
        values = rule.get(key)
        if isinstance(values, list) and values:
            if not all(isinstance(v, (int, str)) and re.fullmatch(r"-?\d+", str(v)) for v in values):
                return None
            parts.append(f"{name}={','.join(str(v) for v in values)}")
    week_start = rule.get("firstDayOfWeek")
    if week_start in DAYS and week_start != "mo":
        parts.append(f"WKST={week_start.upper()}")
    count = rule.get("count")
    if isinstance(count, int) and count > 0:
        parts.append(f"COUNT={count}")
    until = local_time(rule.get("until"))
    if until is not None:
        # With a zone, UNTIL is in UTC; floating, it floats too.
        if zone is not None:
            utc = until.replace(tzinfo=zone).astimezone(dt.timezone.utc)
            parts.append(f"UNTIL={basic(utc)}Z")
        else:
            parts.append(f"UNTIL={basic(until)}")
    return f"RRULE:{';'.join(parts)}"


def duration_of(value) -> str:
    if isinstance(value, str) and re.fullmatch(r"P(\d+W)?(\d+D)?(T(\d+H)?(\d+M)?(\d+S)?)?", value) and value not in ("P", "PT"):
        return value
    return "PT1H"


def uid_of(event_id: str, room_id: str) -> str:
    """As Miscord's own .ics files have it, so a feed and a file agree."""
    return f"{event_id}@{re.sub(r'[^A-Za-z0-9.-]', '', room_id.replace(':', '.'))}"


def still_shown(content: dict, start: dt.datetime, zone: ZoneInfo | None, now: dt.datetime) -> bool:
    """Whether an event belongs in the feed: repeating ones always (unless
    they ended long ago), single ones from a while back on."""
    rules = content.get("recurrenceRules")
    if isinstance(rules, list) and rules:
        until = local_time(rules[0].get("until")) if isinstance(rules[0], dict) else None
        if until is None:
            return True
        start = until
    when = start.replace(tzinfo=zone) if zone else start.replace(tzinfo=now.tzinfo)
    return when > now - KEEP_PAST


def vevent(state_key: str, content: dict, room_id: str, server_name: str | None, channels: dict, now: dt.datetime) -> list[str]:
    title = content.get("title")
    start = local_time(content.get("start"))
    if not isinstance(title, str) or not title.strip() or start is None:
        return []
    zone_name = content.get("timeZone")
    zone = zone_of(zone_name)
    if not still_shown(content, start, zone, now):
        return []
    when = f";TZID={zone_name}:{basic(start)}" if zone else f":{basic(start)}"
    lines = [
        "BEGIN:VEVENT",
        f"UID:{uid_of(state_key, room_id)}",
        f"DTSTAMP:{basic(now.astimezone(dt.timezone.utc))}Z",
        f"DTSTART{when}",
        f"DURATION:{duration_of(content.get('duration'))}",
        f"SUMMARY:{text(title.strip())}",
    ]
    for rule in content.get("recurrenceRules") or []:
        said = rrule(rule, zone) if isinstance(rule, dict) else None
        if said:
            lines.append(said)
    overrides = content.get("recurrenceOverrides")
    if isinstance(overrides, dict):
        skipped = sorted(basic(at) for key, patch in overrides.items()
                         if isinstance(patch, dict) and patch.get("excluded") is True and (at := local_time(key)) is not None)
        if skipped:
            lines.append(f"EXDATE{';TZID=' + zone_name if zone else ''}:{','.join(skipped)}")
    description = content.get("description")
    about = [d for d in [description.strip() if isinstance(description, str) else None,
                         f"In {server_name} on Miscord" if server_name else None] if d]
    if about:
        lines.append("DESCRIPTION:" + text("\n\n".join(about)))
    miscord = content.get(MISCORD) if isinstance(content.get(MISCORD), dict) else {}
    place = None
    channel = miscord.get("channel")
    if isinstance(channel, str):
        place = f"🔊 {channels.get(channel) or 'Voice channel'}"
    for location in (content.get("locations") or {}).values() if isinstance(content.get("locations"), dict) else []:
        if isinstance(location, dict) and isinstance(location.get("name"), str):
            place = place or location["name"]
    link = None
    for location in (content.get("virtualLocations") or {}).values() if isinstance(content.get("virtualLocations"), dict) else []:
        uri = location.get("uri") if isinstance(location, dict) else None
        if isinstance(uri, str) and uri.startswith(("https://", "http://")):
            link = uri
    if place:
        lines.append(f"LOCATION:{text(place)}")
    elif link:
        lines.append(f"LOCATION:{text(link)}")
    if link:
        lines.append(f"URL:{link}")
    lines.append("STATUS:CANCELLED" if content.get("status") == "cancelled" else "STATUS:CONFIRMED")
    sequence = content.get("sequence")
    if isinstance(sequence, int) and sequence >= 0:
        lines.append(f"SEQUENCE:{sequence}")
    updated = content.get("updated")
    if isinstance(updated, str):
        try:
            changed = dt.datetime.fromisoformat(updated.replace("Z", "+00:00"))
            if changed.tzinfo:
                lines.append(f"LAST-MODIFIED:{basic(changed.astimezone(dt.timezone.utc))}Z")
        except ValueError:
            pass
    lines.append("END:VEVENT")
    # A time moved: that one again, by when it would have been.
    if isinstance(overrides, dict) and content.get("status") != "cancelled":
        for key, patch in sorted(overrides.items()):
            was = local_time(key)
            to = local_time(patch.get("start")) if isinstance(patch, dict) and not patch.get("excluded") else None
            if was is None or to is None:
                continue
            tz = f";TZID={zone_name}" if zone else ""
            lines += [
                "BEGIN:VEVENT",
                lines[1],
                lines[2],
                f"RECURRENCE-ID{tz}:{basic(was)}",
                f"DTSTART{tz}:{basic(to)}",
                lines[4],
                lines[5],
                "END:VEVENT",
            ]
    return lines


def going_to(user: str, answers: list[dict]) -> set[str]:
    """The event IDs someone has said they're going to or interested in, at
    least one time of, by their latest word on each (as Miscord tallies)."""
    whole = f"participants/{user}/participationStatus"
    once = f"/participants~1{user}~1participationStatus"
    latest: dict[tuple[str, str], tuple[int, str]] = {}
    for e in answers:
        content = e.get("content") or {}
        relates = content.get("m.relates_to") or {}
        target, ts, patch = relates.get("event_id"), e.get("origin_server_ts"), content.get(PATCH_TYPE)
        if e.get("sender") != user or not isinstance(target, str) or not isinstance(ts, int) or not isinstance(patch, dict):
            continue
        for path, status in patch.items():
            if isinstance(status, str) and (path == whole or path.endswith(once)):
                if (target, path) not in latest or latest[(target, path)][0] < ts:
                    latest[(target, path)] = (ts, status)
    return {target for (target, _), (_, status) in latest.items() if status in ("accepted", "tentative")}


def calendar(room_id: str, state: list[dict], channels: dict, now: dt.datetime) -> str:
    return combined(f"{name_of(state) or 'Server'} events", [(room_id, state, None)], channels, now)


def combined(title: str, servers: list[tuple[str, list[dict], set[str] | None]], channels: dict, now: dt.datetime) -> str:
    """Servers' events in one calendar; for each, only the events whose IDs
    are given, if any are."""
    lines = [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        "PRODID:-//Miscord//Calendar feed//EN",
        "CALSCALE:GREGORIAN",
        "METHOD:PUBLISH",
        f"X-WR-CALNAME:{text(title)}",
        "REFRESH-INTERVAL;VALUE=DURATION:PT1H",
        "X-PUBLISHED-TTL:PT1H",
    ]
    for room_id, state, only in servers:
        server_name = name_of(state)
        for e in state:
            if e.get("type") != EVENT_TYPE or not isinstance(e.get("state_key"), str) or not isinstance(e.get("content"), dict):
                continue
            if only is not None and e.get("event_id") not in only:
                continue
            lines += vevent(e["state_key"], e["content"], room_id, server_name, channels, now)
    lines.append("END:VCALENDAR")
    return "\r\n".join(fold(line) for line in lines) + "\r\n"


# --- The service --------------------------------------------------------------


def feed_url(secret: str) -> dict:
    url = f"{PUBLIC_URL}/f/{secret}.ics"
    return {"url": url, "webcal": "webcal://" + url.split("://", 1)[1]}


async def asked(request: web.Request) -> tuple[str, str, dict]:
    """Who's asking about which server, once they're shown to be in it."""
    try:
        body = await request.json()
    except ValueError:
        body = None
    if not isinstance(body, dict):
        raise Refused(400, "M_NOT_JSON", "The body isn't JSON")
    room_id = body.get("server_id")
    if room_id not in (EVERY, GOING) and (not isinstance(room_id, str) or not room_id.startswith("!")):
        raise Refused(400, "M_BAD_JSON", "server_id is needed")
    user = await user_of(request.app["http"], body.get("openid_token"))
    if room_id not in (EVERY, GOING) and user not in await request.app["homeserver"].members(room_id):
        raise Refused(403, "M_FORBIDDEN", "You're not in that server")
    return user, room_id, body


async def respond(action, request: web.Request) -> web.Response:
    try:
        return await action(request)
    except Refused as e:
        return web.json_response({"errcode": e.errcode, "error": e.error}, status=e.status)


async def make_feed(request: web.Request) -> web.Response:
    user, room_id, body = await asked(request)
    db: sqlite3.Connection = request.app["db"]
    row = db.execute("SELECT secret FROM feeds WHERE user_id=? AND room_id=?", (user, room_id)).fetchone()
    if row and not body.get("reset"):
        return web.json_response(feed_url(row[0]))
    secret = secrets.token_urlsafe(24)
    with db:
        db.execute("DELETE FROM feeds WHERE user_id=? AND room_id=?", (user, room_id))
        db.execute("INSERT INTO feeds (secret, user_id, room_id, created_at) VALUES (?,?,?,?)",
                   (secret, user, room_id, int(time.time())))
    log.info("a calendar feed for %s", room_id)
    return web.json_response(feed_url(secret))


async def revoke(request: web.Request) -> web.Response:
    user, room_id, _ = await asked(request)
    with request.app["db"]:
        request.app["db"].execute("DELETE FROM feeds WHERE user_id=? AND room_id=?", (user, room_id))
    return web.json_response({})


async def feed(request: web.Request) -> web.Response:
    secret = request.match_info["secret"]
    db: sqlite3.Connection = request.app["db"]
    row = db.execute("SELECT user_id, room_id FROM feeds WHERE secret=?", (secret,)).fetchone()
    if row is None:
        return web.Response(status=404, text="No such calendar")
    user, room_id = row
    homeserver: Homeserver = request.app["homeserver"]
    if room_id in (EVERY, GOING):
        return await many(request, secret, user, room_id == GOING)
    try:
        if user not in await homeserver.members(room_id):
            # Gone from the server: the feed goes too.
            with db:
                db.execute("DELETE FROM feeds WHERE secret=?", (secret,))
            return web.Response(status=404, text="No such calendar")
        state = await homeserver.state(room_id)
    except Refused as e:
        return web.Response(status=e.status if e.status == 404 else 503, text=e.error)
    channels = {}
    await channel_names(homeserver, state, channels)
    with db:
        db.execute("UPDATE feeds SET fetched_at=? WHERE secret=?", (int(time.time()), secret))
    return ics(calendar(room_id, state, channels, dt.datetime.now(dt.timezone.utc)))


def ics(body: str) -> web.Response:
    return web.Response(
        body=body.encode(),
        content_type="text/calendar",
        charset="utf-8",
        headers={"Cache-Control": "private, max-age=300", "X-Robots-Tag": "noindex"},
    )


async def channel_names(homeserver: "Homeserver", state: list[dict], channels: dict):
    for e in state:
        channel = ((e.get("content") or {}).get(MISCORD) or {}).get("channel") if e.get("type") == EVENT_TYPE else None
        if isinstance(channel, str) and channel not in channels:
            channels[channel] = await homeserver.room_name(channel)


async def many(request: web.Request, secret: str, user: str, going: bool) -> web.Response:
    """Every server someone's in, or what they're going to in them."""
    homeserver: Homeserver = request.app["homeserver"]
    servers, channels = [], {}
    try:
        for room_id in await homeserver.joined(user):
            try:
                if not await homeserver.is_space(room_id):
                    continue
                state = await homeserver.state(room_id)
                if not any(e.get("type") == EVENT_TYPE for e in state):
                    continue
                only = going_to(user, await homeserver.answers(room_id, user)) if going else None
            except Refused:
                continue
            await channel_names(homeserver, state, channels)
            servers.append((room_id, state, only))
    except Refused as e:
        return web.Response(status=503, text=e.error)
    with request.app["db"]:
        request.app["db"].execute("UPDATE feeds SET fetched_at=? WHERE secret=?", (int(time.time()), secret))
    title = "Miscord: going and interested" if going else "Miscord events"
    return ics(combined(title, servers, channels, dt.datetime.now(dt.timezone.utc)))


async def health(_: web.Request) -> web.Response:
    return web.Response(text="ok")


async def lifecycle(app: web.Application):
    app["http"] = aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=15))
    app["db"] = open_db(DB)
    app["homeserver"] = Homeserver(app["http"], app["db"])
    yield
    app["db"].close()
    await app["http"].close()


def make_app() -> web.Application:
    app = web.Application(client_max_size=16 * 1024)
    app.cleanup_ctx.append(lifecycle)
    app.router.add_post("/calendar/feed", lambda r: respond(make_feed, r))
    app.router.add_post("/calendar/revoke", lambda r: respond(revoke, r))
    app.router.add_get(r"/calendar/f/{secret:[A-Za-z0-9_-]{16,64}}.ics", feed)
    app.router.add_get("/calendar/health", health)
    return app


def main():
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    web.run_app(make_app(), port=PORT, access_log=None, print=None)


if __name__ == "__main__":
    main()
