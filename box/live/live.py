"""Stream keys for going live from OBS into a call.

A Miscord client asks for its user's key for a room: it proves who it is
with an OpenID token from the homeserver, as it does to the JWT service,
and the homeserver confirms the user is in the room (MSC4502). The key is a
LiveKit WHIP ingress into the room's call, as the user's own participant
`@user:server:obs`, which Miscord shows as their screen. OBS's encoding is
passed through as it is, so the server doesn't transcode.

    POST   /live/stream_key  {"room_id", "openid_token": {...}}           -> {"url", "stream_key"}
    POST   /live/stream_key  {..., "reset": true}   a new key, the old one stops working
    DELETE /live/stream_key  {"room_id", "openid_token": {...}}           -> {}
"""

import base64
import hashlib
import json
import logging
import os
import urllib.parse

import aiohttp
from aiohttp import web
from livekit import api

DOMAIN = os.environ["MISCORD_DOMAIN"]
SYNAPSE = os.environ.get("SYNAPSE_URL", "http://synapse:8008")
AS_TOKEN = os.environ["LIVE_AS_TOKEN"]
LIVEKIT = os.environ.get("LIVEKIT_API_URL", "http://livekit:7880")
KEY = os.environ["LIVEKIT_KEY"]
SECRET = os.environ["LIVEKIT_SECRET"]

log = logging.getLogger("live")


def livekit_room(room_id: str) -> str:
    """The LiveKit room of a Matrix room's call, as the JWT service names it."""
    data = json.dumps([room_id, "m.call#room"], separators=(",", ":"), ensure_ascii=False).encode()
    return base64.b64encode(hashlib.sha256(data).digest()).decode().rstrip("=")


class Refused(Exception):
    def __init__(self, status: int, errcode: str, error: str):
        self.status, self.errcode, self.error = status, errcode, error


async def user_of(http: aiohttp.ClientSession, body: dict) -> tuple[str, str]:
    """Who's asking, from their OpenID token, and for which room."""
    room_id = body.get("room_id")
    token = body.get("openid_token") or {}
    if not isinstance(room_id, str) or not room_id.startswith("!") or not isinstance(token, dict):
        raise Refused(400, "M_BAD_JSON", "room_id and openid_token are needed")
    # This server's users only: it's this server's LiveKit.
    if token.get("matrix_server_name") != DOMAIN or not token.get("access_token"):
        raise Refused(403, "M_FORBIDDEN", "Only this server's users can go live here")
    query = urllib.parse.urlencode({"access_token": token["access_token"]})
    async with http.get(f"{SYNAPSE}/_matrix/federation/v1/openid/userinfo?{query}") as r:
        if r.status != 200:
            raise Refused(401, "M_UNKNOWN_TOKEN", "The OpenID token wasn't accepted")
        user = (await r.json()).get("sub", "")
    if not user.endswith(f":{DOMAIN}"):
        raise Refused(403, "M_FORBIDDEN", "Only this server's users can go live here")
    path = f"/_matrix/client/unstable/io.element.msc4502/rooms/{urllib.parse.quote(room_id)}/is_joined"
    async with http.get(f"{SYNAPSE}{path}", params={"mxid": user}, headers={"Authorization": f"Bearer {AS_TOKEN}"}) as r:
        if r.status != 200:
            raise Refused(502, "M_UNKNOWN", "Couldn't check the room's members")
        if not (await r.json()).get("joined"):
            raise Refused(403, "M_FORBIDDEN", "You're not in that room")
    return user, room_id


async def ingresses_of(lk: api.LiveKitAPI, room: str, identity: str) -> list:
    found = await lk.ingress.list_ingress(api.ListIngressRequest(room_name=room))
    return [i for i in found.items if i.participant_identity == identity]


async def stream_key(request: web.Request) -> web.Response:
    http: aiohttp.ClientSession = request.app["http"]
    lk: api.LiveKitAPI = request.app["livekit"]
    try:
        body = await request.json()
    except ValueError:
        body = None
    try:
        if not isinstance(body, dict):
            raise Refused(400, "M_NOT_JSON", "The body isn't JSON")
        user, room_id = await user_of(http, body)
    except Refused as e:
        return web.json_response({"errcode": e.errcode, "error": e.error}, status=e.status)
    room = livekit_room(room_id)
    identity = f"{user}:obs"
    existing = await ingresses_of(lk, room, identity)
    if request.method == "DELETE" or body.get("reset"):
        for i in existing:
            await lk.ingress.delete_ingress(api.DeleteIngressRequest(ingress_id=i.ingress_id))
        existing = []
        log.info("%s's stream key for %s removed", user, room_id)
        if request.method == "DELETE":
            return web.json_response({})
    if existing:
        info = existing[0]
    else:
        info = await lk.ingress.create_ingress(
            api.CreateIngressRequest(
                input_type=api.IngressInput.WHIP_INPUT,
                name=f"{user} in {room_id}",
                room_name=room,
                participant_identity=identity,
                participant_name=user,
                # OBS's own encoding, passed through: no transcoding here.
                enable_transcoding=False,
                video=api.IngressVideoOptions(source=api.TrackSource.SCREEN_SHARE),
                audio=api.IngressAudioOptions(source=api.TrackSource.SCREEN_SHARE_AUDIO),
            )
        )
        log.info("%s has a stream key for %s", user, room_id)
    return web.json_response({"url": info.url, "stream_key": info.stream_key})


async def health(_: web.Request) -> web.Response:
    return web.Response(text="ok")


async def lifecycle(app: web.Application):
    app["http"] = aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=10))
    app["livekit"] = api.LiveKitAPI(LIVEKIT, KEY, SECRET)
    yield
    await app["livekit"].aclose()
    await app["http"].close()


def main():
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    app = web.Application(client_max_size=64 * 1024)
    app.cleanup_ctx.append(lifecycle)
    app.router.add_post("/live/stream_key", stream_key)
    app.router.add_delete("/live/stream_key", stream_key)
    app.router.add_get("/live/health", health)
    web.run_app(app, port=8080, access_log=None, print=None)


if __name__ == "__main__":
    main()
