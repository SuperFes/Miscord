"""Tests of the guide's own logic, without Discord, a bridge or a homeserver:

    docker run --rm -v ./discordsetup:/t -w /t miscord-discordsetup:local python -m unittest test_discordsetup
"""

import json
import os
import sqlite3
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


class Relays(unittest.TestCase):
    def test_text_channels_with_rooms_only(self):
        db = sqlite3.connect(":memory:")
        db.execute("CREATE TABLE portal (dcid TEXT, type INTEGER, dc_guild_id TEXT, mxid TEXT, plain_name TEXT,"
                   " relay_webhook_id TEXT)")
        db.executemany("INSERT INTO portal VALUES (?, ?, ?, ?, ?, ?)", [
            ("1", 0, "7", "!general:x", "general", "99"),
            ("2", 5, "7", "!news:x", "news", None),
            ("3", 4, "7", "!cat:x", "Text Channels", None),  # a category
            ("4", 2, "7", "!voice:x", "Lounge", None),
            ("5", 0, "7", None, "not bridged", None),
            ("6", 0, "8", "!other:x", "elsewhere", None),
            ("9", 0, "7", "!empty:x", "blank", ""),
        ])
        self.assertEqual(discordsetup.relay_channels(db, "7"), [
            {"room": "!empty:x", "name": "blank", "relay": False},
            {"room": "!general:x", "name": "general", "relay": True},
            {"room": "!news:x", "name": "news", "relay": False},
        ])


if __name__ == "__main__":
    unittest.main()


class Order(unittest.TestCase):
    def test_discords_order(self):
        channels = [
            {"id": "10", "type": 4, "position": 1},              # category "Voice"
            {"id": "11", "type": 4, "position": 0},              # category "Text"
            {"id": "20", "type": 2, "position": 0, "parent_id": "11"},  # voice, listed after text
            {"id": "21", "type": 0, "position": 2, "parent_id": "11"},
            {"id": "22", "type": 0, "position": 1, "parent_id": "11"},
            {"id": "23", "type": 0, "position": 0, "parent_id": "10"},
            {"id": "30", "type": 0, "position": 5},              # no category: first
        ]
        orders = discordsetup.channel_orders(channels)
        self.assertEqual(sorted(orders, key=orders.get), ["30", "11", "22", "21", "20", "10", "23"])
        self.assertTrue(all(len(o) == 4 for o in orders.values()))

    def test_ties_go_to_the_older(self):
        orders = discordsetup.channel_orders([{"id": "9", "type": 0, "position": 0}, {"id": "8", "type": 0, "position": 0}])
        self.assertLess(orders["8"], orders["9"])


class Roles(unittest.TestCase):
    GUILD = "100"

    def test_permissions_by_name(self):
        self.assertEqual(discordsetup.permissions_of(str((1 << 11) | (1 << 6) | (1 << 40))), "ADD_REACTIONS | SEND_MESSAGES")
        self.assertEqual(discordsetup.permissions_of(8), "ADMINISTRATOR")
        self.assertEqual(discordsetup.permissions_of(None), "")

    def test_roles_and_who_has_them(self):
        roles = [
            {"id": self.GUILD, "name": "@everyone", "position": 0, "color": 0, "permissions": str(1 << 11)},
            {"id": "1", "name": "Mods", "position": 2, "color": 0x3498DB, "permissions": str((1 << 13) | (1 << 33)), "mentionable": True},
            {"id": "2", "name": "Den Mover", "position": 3, "managed": True, "permissions": "8"},
            {"id": "3", "name": "Regulars", "position": 1, "color": 0, "permissions": "0"},
        ]
        members = [
            {"user": {"id": "500"}, "roles": ["1", "3"]},
            {"user": {"id": "501"}, "roles": []},
            {"user": {"id": "42", "bot": True}, "roles": ["2"]},
        ]
        config = discordsetup.roles_config(self.GUILD, roles, members)
        self.assertEqual([r["id"] for r in config["roles"]], ["1", "3", "everyone"], "the bot's own role left out")
        mods, regulars, everyone = config["roles"]
        self.assertEqual((mods["color"], mods["permissions"], mods.get("manage_events"), mods.get("mentionable")),
                         ("#3498db", "MANAGE_MESSAGES", True, True))
        self.assertIsNone(regulars["color"])
        self.assertEqual((everyone["name"], everyone["position"], everyone["permissions"]), ("everyone", 0, "SEND_MESSAGES"))
        self.assertEqual(config["members"], {"@discord_500:example.org": ["1", "3"]})

    def test_who_has_them_fits_in_an_event(self):
        roles = [{"id": self.GUILD, "position": 0}, {"id": "1", "name": "Big", "position": 2}, {"id": "2", "name": "Small", "position": 1}]
        members = [{"user": {"id": str(10**17 + i)}, "roles": ["1", "2"]} for i in range(5000)]
        config = discordsetup.roles_config(self.GUILD, roles, members)
        self.assertLessEqual(len(json.dumps(config)), discordsetup.ROLES_MAX_BYTES)
        self.assertTrue(config["members"])
        self.assertTrue(all(held[0] == "1" for held in config["members"].values()), "the senior role first")


ID = discordsetup.DISCORD_ID


class Packs(unittest.TestCase):
    def test_shortcodes(self):
        taken = {"wave"}
        self.assertEqual(discordsetup.shortcode("wave", taken), "wave_2")
        self.assertEqual(discordsetup.shortcode("Happy cat!", taken), "Happy_cat")
        self.assertEqual(discordsetup.shortcode("???", taken), "image")

    def test_merging_keeps_ours(self):
        existing = {"pack": {"display_name": "Ours"}, "images": {"wave": {"url": "mxc://x/ours"}}}
        theirs = {"url": "mxc://x/theirs", ID: "1"}
        pack = discordsetup.merged_pack(existing, "Den emoji", "emoticon", [("wave", theirs), ("cat", {"url": "mxc://x/cat", ID: "2"})])
        self.assertEqual(pack["pack"], {"display_name": "Ours"})
        self.assertEqual(pack["images"]["wave"], {"url": "mxc://x/ours"})
        self.assertEqual(pack["images"]["wave_2"], {**theirs, "usage": ["emoticon"]})
        self.assertIn("cat", pack["images"])
        self.assertEqual(discordsetup.brought_ids(pack), {"1", "2"})
        again = {"url": "mxc://x/reuploaded", ID: "1"}
        self.assertIsNone(discordsetup.merged_pack(pack, "Den emoji", "emoticon", [("wave", again)]),
                          "brought already, under any URL: nothing to write")

    def test_new_pack(self):
        pack = discordsetup.merged_pack(None, "Den stickers", "sticker", [("hi", {"url": "mxc://x/hi", "body": "Hi"})])
        self.assertEqual(pack["pack"], {"display_name": "Den stickers", "usage": ["sticker"]})
        self.assertEqual(pack["images"]["hi"]["usage"], ["sticker"])

    def test_urls(self):
        self.assertTrue(discordsetup.emoji_url({"id": "5", "animated": True}).endswith("/emojis/5.gif?size=128"))
        self.assertIsNone(discordsetup.sticker_url({"id": "6", "format_type": 3}), "Lottie stickers are skipped")
        self.assertTrue(discordsetup.sticker_url({"id": "6", "format_type": 4}).endswith("/stickers/6.gif?size=320"))
        self.assertIsNone(discordsetup.banner_url({"id": "7", "banner": None}))
        self.assertTrue(discordsetup.banner_url({"id": "7", "banner": "a_x"}).endswith("/banners/7/a_x.gif?size=1024"))
