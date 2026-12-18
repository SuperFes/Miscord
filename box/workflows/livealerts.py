"""Live alerts: a post when a Twitch or YouTube channel goes live, for the
Workflows bot, with keys a server's admin gives it.

Neither Miscord nor the box ships keys, and nobody else's are borrowed: an
admin makes their own (a Twitch application's client ID and secret, a
YouTube Data API key) and gives them to the bot through `/workflows/keys`,
proving who they are with an OpenID token. The bot keeps them in its own
account data (`com.miscord.workflows.keys`, by server), never in the
server's state, which every member can read; admins see only whether each
is set.

Twitch is asked once a minute with an app token (client credentials), the
streams of up to a hundred channels at a time. YouTube has no cheap "is it
live" for a key alone (search costs 100 of its 10,000 units a day), so its
uploads are looked at instead every five minutes: the channel's uploads
list, then whether the newest few are live, two or three units a time.
"""

import os
import time
import urllib.parse

import aiohttp

KEYS = "com.miscord.workflows.keys"
TWITCH_ID = os.environ.get("TWITCH_ID_URL", "https://id.twitch.tv")
TWITCH_API = os.environ.get("TWITCH_API_URL", "https://api.twitch.tv")
YOUTUBE_API = os.environ.get("YOUTUBE_API_URL", "https://www.googleapis.com/youtube/v3")
PLATFORMS = ("twitch", "youtube")
# How often each is asked, in seconds.
EVERY = {
    "twitch": float(os.environ.get("WORKFLOWS_TWITCH_EVERY", "60")),
    "youtube": float(os.environ.get("WORKFLOWS_YOUTUBE_EVERY", "300")),
}
DEFAULT_TEXT = "🔴 {name} is live: {title}\n{url}"


class NoKeys(Exception):
    """The server's admins haven't given the bot keys for this."""


class Refused(Exception):
    """The platform said no: a wrong key, or the quota's gone."""


def tidy_keys(given: dict) -> dict:
    """What an admin gave, kept to what's used: `{"twitch": {"client_id",
    "client_secret"}, "youtube": {"key"}}`, blanks left out."""
    kept = {}
    twitch = given.get("twitch")
    if isinstance(twitch, dict):
        cid, secret = twitch.get("client_id"), twitch.get("client_secret")
        if isinstance(cid, str) and isinstance(secret, str) and cid.strip() and secret.strip():
            kept["twitch"] = {"client_id": cid.strip()[:100], "client_secret": secret.strip()[:100]}
    youtube = given.get("youtube")
    if isinstance(youtube, dict) and isinstance(youtube.get("key"), str) and youtube["key"].strip():
        kept["youtube"] = {"key": youtube["key"].strip()[:100]}
    return kept


def which_set(keys: dict | None) -> dict:
    """Which are set, for admins to see: never the keys themselves."""
    keys = keys or {}
    return {p: p in keys for p in PLATFORMS}


def channel_of(platform: str, channel: str) -> str | None:
    """A channel as it's asked for: a Twitch login, or a YouTube channel ID
    (`UC…`) or handle (`@name`); also taken from the channel's address."""
    channel = channel.strip()
    if "://" in channel:
        parsed = urllib.parse.urlparse(channel)
        parts = [p for p in parsed.path.split("/") if p]
        if platform == "twitch" and parsed.hostname in ("twitch.tv", "www.twitch.tv", "m.twitch.tv") and parts:
            channel = parts[0]
        elif platform == "youtube" and parsed.hostname in ("youtube.com", "www.youtube.com", "m.youtube.com") and parts:
            channel = parts[1] if parts[0] == "channel" and len(parts) > 1 else parts[0]
        else:
            return None
    if platform == "twitch":
        login = channel.lower()
        return login if 0 < len(login) <= 25 and all(c.isalnum() or c == "_" for c in login) else None
    if platform == "youtube":
        if channel.startswith("@") and 1 < len(channel) <= 100 and " " not in channel:
            return channel
        if channel.startswith("UC") and len(channel) == 24 and all(c.isalnum() or c in "-_" for c in channel):
            return channel
    return None


def message(text: str, live: dict) -> str:
    """The post's text, `{name}`, `{title}`, `{game}` and `{url}` filled in."""
    out = text or DEFAULT_TEXT
    for k in ("name", "title", "game", "url"):
        out = out.replace("{" + k + "}", live.get(k) or "")
    return out


class Twitch:
    """Twitch's Helix API with an admin's application, its app token kept
    until a little before it ends."""

    def __init__(self, http: aiohttp.ClientSession):
        self.http = http
        self.tokens: dict[str, tuple[str, float]] = {}

    async def token(self, keys: dict, fresh: bool = False) -> str:
        cid = keys["client_id"]
        known = self.tokens.get(cid)
        if known and not fresh and known[1] > time.time():
            return known[0]
        form = {"client_id": cid, "client_secret": keys["client_secret"], "grant_type": "client_credentials"}
        async with self.http.post(f"{TWITCH_ID}/oauth2/token", data=form) as r:
            if r.status != 200:
                raise Refused(f"Twitch refused the application's keys ({r.status})")
            got = await r.json()
        self.tokens[cid] = (got["access_token"], time.time() + int(got.get("expires_in", 3600)) - 300)
        return got["access_token"]

    async def live(self, keys: dict, logins: list[str]) -> dict[str, dict]:
        """Which of `logins` are live: their stream's ID, title, game and
        link, by login."""
        found: dict[str, dict] = {}
        for start in range(0, len(logins), 100):
            batch = logins[start : start + 100]
            query = "&".join(f"user_login={urllib.parse.quote(lg)}" for lg in batch)
            for attempt in (0, 1):
                headers = {"Client-Id": keys["client_id"], "Authorization": f"Bearer {await self.token(keys, attempt == 1)}"}
                async with self.http.get(f"{TWITCH_API}/helix/streams?{query}", headers=headers) as r:
                    if r.status == 401 and attempt == 0:
                        continue
                    if r.status != 200:
                        raise Refused(f"Twitch said {r.status}")
                    data = (await r.json()).get("data") or []
                    break
            for s in data:
                if s.get("type") != "live":
                    continue
                login = (s.get("user_login") or "").lower()
                found[login] = {
                    "id": str(s.get("id") or ""),
                    "name": s.get("user_name") or login,
                    "title": s.get("title") or "",
                    "game": s.get("game_name") or "",
                    "url": f"https://www.twitch.tv/{login}",
                }
        return found


class YouTube:
    """YouTube's Data API with an admin's key: a channel's uploads looked at
    for one that's live."""

    def __init__(self, http: aiohttp.ClientSession):
        self.http = http
        # Each channel's uploads list, which doesn't change.
        self.uploads: dict[str, str] = {}

    async def get(self, path: str, params: dict) -> dict:
        async with self.http.get(f"{YOUTUBE_API}/{path}", params=params) as r:
            if r.status != 200:
                raise Refused(f"YouTube said {r.status}")
            return await r.json()

    async def live(self, keys: dict, channel: str) -> dict | None:
        """`channel`'s live stream, if it has one now."""
        key = keys["key"]
        uploads = self.uploads.get(channel)
        if uploads is None:
            which = {"forHandle": channel} if channel.startswith("@") else {"id": channel}
            items = (await self.get("channels", {"part": "contentDetails", "key": key, **which})).get("items") or []
            if not items:
                raise Refused(f"YouTube has no channel {channel}")
            uploads = items[0]["contentDetails"]["relatedPlaylists"]["uploads"]
            self.uploads[channel] = uploads
        listed = await self.get(
            "playlistItems", {"part": "contentDetails", "playlistId": uploads, "maxResults": "3", "key": key}
        )
        ids = [i["contentDetails"]["videoId"] for i in listed.get("items") or [] if i.get("contentDetails")]
        if not ids:
            return None
        videos = await self.get("videos", {"part": "snippet", "id": ",".join(ids), "key": key})
        for v in videos.get("items") or []:
            snippet = v.get("snippet") or {}
            if snippet.get("liveBroadcastContent") == "live":
                return {
                    "id": v["id"],
                    "name": snippet.get("channelTitle") or channel,
                    "title": snippet.get("title") or "",
                    "game": "",
                    "url": f"https://www.youtube.com/watch?v={v['id']}",
                }
        return None
