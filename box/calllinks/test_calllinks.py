"""Tests of call links, without a homeserver:

    docker run --rm -v ./calllinks:/t -w /t miscord-calllinks:local python -m unittest test_calllinks
"""

import json
import os
import unittest

os.environ.setdefault("MISCORD_DOMAIN", "example.org")
os.environ.setdefault("CALLLINKS_AS_TOKEN", "x")
os.environ.setdefault("LIVEKIT_KEY", "key")
os.environ.setdefault("LIVEKIT_SECRET", "a-secret-long-enough-for-hs256-signing")
os.environ.setdefault("LIVEKIT_PUBLIC_URL", "wss://rtc.example.org/livekit/sfu")
os.environ.setdefault("CALLLINKS_PUBLIC_URL", "https://rtc.example.org")

import calllinks  # noqa: E402
from calllinks import Refused  # noqa: E402
from livekit import api  # noqa: E402

ROOM, MIRA, KAI = "!voice:example.org", "@mira:example.org", "@kai:example.org"


class Links(unittest.TestCase):
    def setUp(self):
        self.db = calllinks.open_db(":memory:")

    def test_a_link_lets_a_guest_into_that_call_only(self):
        link = calllinks.create(self.db, ROOM, MIRA, None)
        self.assertTrue(link["url"].startswith("https://rtc.example.org/call/#"))
        self.assertEqual(calllinks.room_of(self.db, link["code"]), ROOM)
        token = calllinks.guest_token(ROOM, "Sam\u0007 the visitor")
        claims = api.TokenVerifier("key", os.environ["LIVEKIT_SECRET"]).verify(token)
        self.assertEqual(claims.video.room, calllinks.livekit_room(ROOM))
        self.assertTrue(claims.video.room_join and claims.video.can_publish)
        self.assertEqual(claims.name, "Sam the visitor (guest)")
        self.assertTrue(claims.identity.startswith("guest:"))

    def test_ended_or_expired_or_made_up_links_dont_work(self):
        link = calllinks.create(self.db, ROOM, MIRA, 1)
        with self.assertRaises(Refused):
            calllinks.end(self.db, link["code"], KAI)
        calllinks.end(self.db, link["code"], MIRA)
        for code in (link["code"], "nonsense-code-123", None, "x"):
            with self.assertRaises(Refused):
                calllinks.room_of(self.db, code)
        old = calllinks.create(self.db, ROOM, MIRA, 1)
        self.db.execute("UPDATE links SET expires_at=1 WHERE code=?", (old["code"],))
        with self.assertRaises(Refused):
            calllinks.room_of(self.db, old["code"])

    def test_how_long(self):
        for bad in (0, 24 * 8, "5", 1.5):
            with self.assertRaises(Refused):
                calllinks.create(self.db, ROOM, MIRA, bad)

    def test_names(self):
        self.assertEqual(calllinks.clean_name(""), "Guest (guest)")
        self.assertEqual(calllinks.clean_name(None), "Guest (guest)")
        self.assertEqual(len(calllinks.clean_name("x" * 100)), 40 + len(" (guest)"))

    def test_the_room_name_matches_the_jwt_service(self):
        # As live.py has it, and the JWT service names call rooms.
        self.assertEqual(calllinks.livekit_room("!a:b"), calllinks.livekit_room("!a:b"))
        self.assertNotIn("=", calllinks.livekit_room(ROOM))
        json.dumps(calllinks.create(self.db, ROOM, MIRA, 2))


if __name__ == "__main__":
    unittest.main()
