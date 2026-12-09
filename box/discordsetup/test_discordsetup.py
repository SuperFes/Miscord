"""Tests of the guide's own logic, without Discord, a bridge or a homeserver:

    docker run --rm -v ./discordsetup:/t -w /t miscord-discordsetup:local python -m unittest test_discordsetup
"""

import os
import unittest
import urllib.parse

os.environ.setdefault("MISCORD_DOMAIN", "example.org")
os.environ.setdefault("DISCORD_AS_TOKEN", "x")
os.environ.setdefault("DISCORD_PROVISIONING_SECRET", "y")

import discordsetup  # noqa: E402
from discordsetup import Refused  # noqa: E402

OWNER = "@owner:example.org"


class Tokens(unittest.TestCase):
    def test_bot_prefix_and_spaces_are_dropped(self):
        self.assertEqual(discordsetup.bot_token({"token": "  Bot abc.def.ghi \n"}), "abc.def.ghi")
        self.assertEqual(discordsetup.bot_token({"token": "abc.def.ghi"}), "abc.def.ghi")

    def test_junk_is_refused(self):
        for body in ({}, {"token": ""}, {"token": "two words"}, {"token": 5}, {"token": "x" * 300}):
            with self.assertRaises(Refused, msg=body):
                discordsetup.bot_token(body)


class Intents(unittest.TestCase):
    def test_limited_flags_count(self):
        self.assertEqual(discordsetup.missing_intents((1 << 15) | (1 << 19)), [])
        self.assertEqual(discordsetup.missing_intents((1 << 14) | (1 << 18)), [])

    def test_missing_ones_are_named(self):
        self.assertEqual(discordsetup.missing_intents(0), ["server_members", "message_content"])
        self.assertEqual(discordsetup.missing_intents(1 << 15), ["message_content"])
        # Presence alone is no help.
        self.assertEqual(discordsetup.missing_intents(1 << 13), ["server_members", "message_content"])


class Invite(unittest.TestCase):
    def test_link_asks_for_the_bot_and_its_permissions(self):
        url = urllib.parse.urlparse(discordsetup.invite_url("1234"))
        query = urllib.parse.parse_qs(url.query)
        self.assertEqual((url.netloc, url.path), ("discord.com", "/oauth2/authorize"))
        self.assertEqual(query["client_id"], ["1234"])
        self.assertEqual(query["scope"], ["bot"])
        permissions = int(query["permissions"][0])
        for bit in (10, 11, 16, 29):  # view, send, history, webhooks
            self.assertTrue(permissions & (1 << bit), bit)
        self.assertFalse(permissions & (1 << 3), "never administrator")


class MiscordServer(unittest.TestCase):
    def test_owner_raised_to_100(self):
        levels = {"users": {"@discordbot:example.org": 100}, "users_default": 0}
        self.assertEqual(discordsetup.raised(levels, OWNER)["users"], {"@discordbot:example.org": 100, OWNER: 100})
        self.assertEqual(levels["users"], {"@discordbot:example.org": 100}, "the original is left alone")

    def test_owner_already_there(self):
        self.assertIsNone(discordsetup.raised({"users": {OWNER: 100}}, OWNER))

    def test_channels_suggested(self):
        self.assertEqual(discordsetup.suggested({"via": ["example.org"]}), {"via": ["example.org"], "suggested": True})
        self.assertIsNone(discordsetup.suggested({"via": ["example.org"], "suggested": True}))
        self.assertIsNone(discordsetup.suggested({}), "a removed link stays removed")


if __name__ == "__main__":
    unittest.main()
