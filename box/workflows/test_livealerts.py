"""Tests of live alerts, against stand-ins for Twitch, YouTube and the
homeserver on this machine:

    docker run --rm -v ./workflows:/t -w /t miscord-workflows:local python -m unittest test_livealerts
"""

import os
import unittest
import unittest.mock

os.environ.setdefault("MISCORD_DOMAIN", "example.org")
os.environ.setdefault("WORKFLOWS_AS_TOKEN", "x")
os.environ.setdefault("WORKFLOWS_HS_TOKEN", "y")

import aiohttp  # noqa: E402
from aiohttp import web  # noqa: E402
from aiohttp.test_utils import TestClient, TestServer  # noqa: E402

import livealerts  # noqa: E402
import workflows as wf_mod  # noqa: E402
from test_workflows import SERVER, FakeHomeserver  # noqa: E402
from workflows import parse, tick  # noqa: E402

TWITCH = {
    "id": "w6", "name": "Kai's streams", "enabled": True,
    "when": {"type": "live", "platform": "twitch", "channel": "https://www.twitch.tv/Kai_Plays"},
    "then": {"type": "post", "room": "!streams:example.org", "text": "{name} is live: {title} ({game}) {url}"},
}
YOUTUBE = {
    "id": "w7", "name": "Sam on YouTube", "enabled": True,
    "when": {"type": "live", "platform": "youtube", "channel": "@sam", "name": "Sam"},
    "then": {"type": "post", "room": "!streams:example.org", "text": ""},
}


class Platforms:
    """Twitch and YouTube as they answer, with what each was asked."""

    def __init__(self):
        self.live = {"kai_plays": "stream1"}
        self.youtube_live = "vid2"
        self.asked: list[str] = []
        self.tokens = 0
        self.expire_next = False

    def app(self) -> web.Application:
        app = web.Application()

        async def token(request):
            form = await request.post()
            self.asked.append("token")
            if form.get("client_secret") != "s3cret":
                return web.json_response({"message": "invalid client secret"}, status=403)
            self.tokens += 1
            return web.json_response({"access_token": f"t{self.tokens}", "expires_in": 5000000})

        async def streams(request):
            self.asked.append("streams")
            if request.headers.get("Client-Id") != "cid":
                return web.json_response({}, status=400)
            if self.expire_next or request.headers.get("Authorization") != f"Bearer t{self.tokens}":
                self.expire_next = False
                return web.json_response({}, status=401)
            data = [
                {"id": sid, "user_login": login, "user_name": "Kai_Plays", "type": "live",
                 "title": "Raids", "game_name": "Helldivers 2"}
                for login in request.query.getall("user_login")
                if (sid := self.live.get(login))
            ]
            return web.json_response({"data": data})

        async def channels(request):
            self.asked.append("channels")
            assert request.query["key"] == "yt"
            if request.query.get("forHandle") != "@sam":
                return web.json_response({"items": []})
            return web.json_response({"items": [{"contentDetails": {"relatedPlaylists": {"uploads": "UUsam"}}}]})

        async def playlist(request):
            self.asked.append("playlistItems")
            assert request.query["playlistId"] == "UUsam"
            return web.json_response({"items": [{"contentDetails": {"videoId": v}} for v in ("vid2", "vid1")]})

        async def videos(request):
            self.asked.append("videos")
            items = [
                {"id": v, "snippet": {"title": f"Video {v}", "channelTitle": "Sam's channel",
                                      "liveBroadcastContent": "live" if v == self.youtube_live else "none"}}
                for v in request.query["id"].split(",")
            ]
            return web.json_response({"items": items})

        app.router.add_post("/oauth2/token", token)
        app.router.add_get("/helix/streams", streams)
        app.router.add_get("/yt/channels", channels)
        app.router.add_get("/yt/playlistItems", playlist)
        app.router.add_get("/yt/videos", videos)
        return app


class Plain(unittest.TestCase):
    def test_channels_from_names_and_addresses(self):
        self.assertEqual(livealerts.channel_of("twitch", "https://www.twitch.tv/Kai_Plays/videos"), "kai_plays")
        self.assertEqual(livealerts.channel_of("twitch", " Kai "), "kai")
        self.assertIsNone(livealerts.channel_of("twitch", "no spaces"))
        self.assertIsNone(livealerts.channel_of("twitch", "https://evil.example/kai"))
        self.assertEqual(livealerts.channel_of("youtube", "https://www.youtube.com/@sam"), "@sam")
        cid = "UC" + "a" * 22
        self.assertEqual(livealerts.channel_of("youtube", f"https://youtube.com/channel/{cid}"), cid)
        self.assertIsNone(livealerts.channel_of("youtube", "sam"))
        # Not a whole workflow without a channel that makes sense.
        bad = {**TWITCH, "when": {**TWITCH["when"], "channel": "not a channel"}}
        self.assertEqual([w["id"] for w in parse({"workflows": [TWITCH, YOUTUBE, bad]})], ["w6", "w7"])

    def test_keys_kept_tidy_and_only_said_to_be_set(self):
        given = {"twitch": {"client_id": " cid ", "client_secret": "s3cret"}, "youtube": {"key": " "}, "x": 1}
        kept = livealerts.tidy_keys(given)
        self.assertEqual(kept, {"twitch": {"client_id": "cid", "client_secret": "s3cret"}})
        self.assertEqual(livealerts.which_set(kept), {"twitch": True, "youtube": False})

    def test_the_post_says_who_and_what(self):
        live = {"name": "Kai", "title": "Raids", "game": "", "url": "https://www.twitch.tv/kai"}
        self.assertEqual(livealerts.message("", live), "🔴 Kai is live: Raids\nhttps://www.twitch.tv/kai")


class Alerts(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.platforms = Platforms()
        self.server = TestServer(self.platforms.app())
        await self.server.start_server()
        base = f"http://127.0.0.1:{self.server.port}"
        self.patches = [
            unittest.mock.patch.object(livealerts, "TWITCH_ID", base),
            unittest.mock.patch.object(livealerts, "TWITCH_API", base),
            unittest.mock.patch.object(livealerts, "YOUTUBE_API", f"{base}/yt"),
            unittest.mock.patch.dict(livealerts.EVERY, {"twitch": 0, "youtube": 0}),
        ]
        for p in self.patches:
            p.start()
        self.http = aiohttp.ClientSession()

    async def asyncTearDown(self):
        await self.http.close()
        await self.server.close()
        for p in self.patches:
            p.stop()

    def homeserver(self, workflows, keys):
        hs = FakeHomeserver(workflows)
        hs.http = self.http
        hs.twitch = livealerts.Twitch(self.http)
        hs.youtube = livealerts.YouTube(self.http)
        hs.keys = {SERVER: keys}
        return hs

    async def test_twitch_posts_once_a_stream(self):
        hs = self.homeserver([TWITCH], {"twitch": {"client_id": "cid", "client_secret": "s3cret"}})
        now = wf_mod.datetime.now(wf_mod.timezone.utc)
        await tick(hs, now)
        self.assertEqual(len(hs.sent), 1)
        room, content = hs.sent[0]
        self.assertEqual(room, "!streams:example.org")
        self.assertEqual(content["body"], "Kai_Plays is live: Raids (Helldivers 2) https://www.twitch.tv/kai_plays")

        # Still the same stream: nothing more. A token that's run out is
        # got again.
        self.platforms.expire_next = True
        await tick(hs, now)
        self.assertEqual(len(hs.sent), 1)
        self.assertEqual(self.platforms.tokens, 2)

        # Off, then a new stream: posted again.
        self.platforms.live = {}
        await tick(hs, now)
        self.platforms.live = {"kai_plays": "stream2"}
        await tick(hs, now)
        self.assertEqual(len(hs.sent), 2)

    async def test_youtube_looks_at_the_newest_uploads_cheaply(self):
        hs = self.homeserver([YOUTUBE], {"youtube": {"key": "yt"}})
        now = wf_mod.datetime.now(wf_mod.timezone.utc)
        await tick(hs, now)
        self.assertEqual(hs.sent[0][1]["body"], "🔴 Sam is live: Video vid2\nhttps://www.youtube.com/watch?v=vid2")
        self.assertEqual(self.platforms.asked, ["channels", "playlistItems", "videos"])
        # The uploads list is known now: two calls a look.
        await tick(hs, now)
        self.assertEqual(self.platforms.asked[3:], ["playlistItems", "videos"])
        self.assertEqual(len(hs.sent), 1)

    async def test_without_keys_or_with_wrong_ones_nothing_is_posted(self):
        hs = self.homeserver([TWITCH, YOUTUBE], {})
        await tick(hs, wf_mod.datetime.now(wf_mod.timezone.utc))
        self.assertEqual(hs.sent, [])
        self.assertEqual(self.platforms.asked, [])
        hs = self.homeserver([TWITCH], {"twitch": {"client_id": "cid", "client_secret": "wrong"}})
        await tick(hs, wf_mod.datetime.now(wf_mod.timezone.utc))
        self.assertEqual(hs.sent, [])


class Keys(unittest.IsolatedAsyncioTestCase):
    """The keys endpoint, with a homeserver that knows two users' OpenID
    tokens: an admin of the server and a member."""

    async def asyncSetUp(self):
        synapse = web.Application()

        async def userinfo(request):
            who = {"admin-token": "@admin:example.org", "member-token": "@member:example.org"}
            sub = who.get(request.query.get("access_token"))
            return web.json_response({"sub": sub} if sub else {"errcode": "M_UNKNOWN_TOKEN"}, status=200 if sub else 401)

        synapse.router.add_get("/_matrix/federation/v1/openid/userinfo", userinfo)
        self.synapse = TestServer(synapse)
        await self.synapse.start_server()
        self.patch = unittest.mock.patch.object(wf_mod, "SYNAPSE", f"http://127.0.0.1:{self.synapse.port}")
        self.patch.start()

        self.http = aiohttp.ClientSession()
        hs = FakeHomeserver([])
        hs.http = self.http
        self.saved = []

        async def call(method, path, body=None, ok_missing=False):
            if path.endswith("/m.room.power_levels/"):
                return {"users": {"@admin:example.org": 100}, "users_default": 0, "state_default": 50}
            if "/m.room.member/" in path:
                return {"membership": "join"}
            if "account_data" in path and method == "PUT":
                self.saved.append(body)
                return {}
            return {}

        hs.call = call
        app = wf_mod.make_app()
        app.cleanup_ctx.clear()
        app["hs"] = hs
        self.hs = hs
        self.client = TestClient(TestServer(app))
        await self.client.start_server()

    async def asyncTearDown(self):
        await self.client.close()
        await self.http.close()
        await self.synapse.close()
        self.patch.stop()

    def token(self, who):
        return {"access_token": f"{who}-token", "matrix_server_name": "example.org", "token_type": "Bearer"}

    async def test_an_admin_gives_keys_and_sees_only_that_theyre_set(self):
        r = await self.client.post("/workflows/keys", json={
            "server": SERVER, "openid_token": self.token("admin"),
            "twitch": {"client_id": "cid", "client_secret": "s3cret"},
        })
        self.assertEqual(r.status, 200)
        said = await r.json()
        self.assertEqual(said, {"twitch": True, "youtube": False})
        self.assertNotIn("s3cret", str(said))
        self.assertEqual(self.hs.keys[SERVER]["twitch"]["client_secret"], "s3cret")
        self.assertEqual(self.saved[-1], self.hs.keys)

        # Asked again: only whether.
        r = await self.client.post("/workflows/keys", json={"server": SERVER, "openid_token": self.token("admin")})
        self.assertEqual(await r.json(), {"twitch": True, "youtube": False})
        # Forgotten.
        r = await self.client.post("/workflows/keys", json={
            "server": SERVER, "openid_token": self.token("admin"), "clear": ["twitch"],
        })
        self.assertEqual(await r.json(), {"twitch": False, "youtube": False})

    async def test_a_member_or_a_stranger_cant(self):
        r = await self.client.post("/workflows/keys", json={
            "server": SERVER, "openid_token": self.token("member"), "youtube": {"key": "yt"},
        })
        self.assertEqual(r.status, 403)
        r = await self.client.post("/workflows/keys", json={
            "server": SERVER, "openid_token": self.token("nobody"), "youtube": {"key": "yt"},
        })
        self.assertEqual(r.status, 401)
        other = {**self.token("admin"), "matrix_server_name": "other.org"}
        r = await self.client.post("/workflows/keys", json={"server": SERVER, "openid_token": other})
        self.assertEqual(r.status, 403)
        self.assertEqual(self.hs.keys, {})


if __name__ == "__main__":
    unittest.main()
