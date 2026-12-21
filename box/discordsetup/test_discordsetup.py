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
        self.assertEqual(query["scope"], ["bot applications.commands"])
        permissions = int(query["permissions"][0])
        for bit in (10, 11, 16, 28, 29):  # view, send, history, permissions, webhooks
            self.assertTrue(permissions & (1 << bit), bit)
        self.assertFalse(permissions & (1 << 3), "never administrator")


class Status(unittest.TestCase):
    """What the app's "Pick the server" step is told, from a stand-in bridge."""

    guilds: list = []

    def status(self, ping: dict, saved: bool = True) -> dict:
        import asyncio
        db = discordsetup.open_db(":memory:")
        asked = self.asked = []
        if saved:
            db.execute("INSERT INTO bots VALUES (?, ?, ?, ?, ?)", (OWNER, "42", "4242", "Relay", ""))

        async def bridge(http, method, path, user, body=None):
            asked.append(path)
            # As mautrix-discord v0.7.7 answers: "Discord", capitalised.
            return (200, {"Discord": ping, "mxid": OWNER}) if path == "ping" else (200, {"guilds": self.guilds})

        real, discordsetup.bridge = discordsetup.bridge, bridge
        try:
            return asyncio.run(discordsetup.status({"http": None, "db": db}, OWNER))
        finally:
            discordsetup.bridge = real

    def test_the_link_is_there_while_the_bridge_is_still_connecting(self):
        result = self.status({"logged_in": False, "connected": False})
        self.assertIn("client_id=4242", result["invite_url"])
        self.assertEqual(result["bot"]["name"], "Relay")

    def test_signed_in_without_saying_who(self):
        result = self.status({"logged_in": True, "connected": False})
        self.assertIn("client_id=4242", result["invite_url"])

    def test_another_bot_signed_in_elsewhere(self):
        result = self.status({"logged_in": True, "connected": True, "id": "99"})
        self.assertEqual(result["bot"]["id"], "99")
        self.assertIn("client_id=99", result["invite_url"])

    def test_the_servers_are_asked_for_once_signed_in(self):
        self.guilds = [{"id": "7", "name": "The Den", "avatar_url": "", "mxid": "", "bridging_mode": "nothing"}]
        result = self.status({"id": "42", "logged_in": True, "connected": True})
        self.assertEqual(self.asked, ["ping", "guilds"])
        self.assertEqual(result["guilds"], [{"id": "7", "name": "The Den", "icon": "", "space": None}])
        self.assertTrue(result["signed_in"])

    def test_nothing_signed_in(self):
        result = self.status({"logged_in": False}, saved=False)
        self.assertIsNone(result["invite_url"])


class Voice(unittest.TestCase):
    """Discord's voice channels, which the bridge leaves out, made here."""

    CHANNELS = [
        {"id": "1", "type": 4, "name": "Hangout", "position": 0},
        {"id": "2", "type": 0, "name": "general", "position": 0, "parent_id": "1"},
        {"id": "3", "type": 2, "name": "Lounge", "position": 1, "parent_id": "1"},
        {"id": "4", "type": 13, "name": "Stage", "position": 2},
        {"id": "5", "type": 2, "name": "Made already", "position": 3},
    ]

    def make(self, rooms: dict, db=None):
        import asyncio
        db = db or discordsetup.open_db(":memory:")
        calls = []

        async def matrix(http, method, path, body=None):
            calls.append((method, path, body))
            return {"room_id": f"!voice{len(calls)}:example.org"} if path.endswith("createRoom") else {}

        real, discordsetup.matrix = discordsetup.matrix, matrix
        try:
            made = asyncio.run(discordsetup.make_voice_channels(None, db, OWNER, "g", "!space:example.org", self.CHANNELS, rooms))
        finally:
            discordsetup.matrix = real
        return made, calls, db

    def test_voice_channels_are_made_in_their_category_and_place(self):
        made, calls, db = self.make({"1": "!cat:example.org", "2": "!general:example.org", "5": "!old:example.org"})
        self.assertEqual(sorted(made), ["3", "4"], "not the text channel, nor one with a room")
        creates = [b for m, p, b in calls if p.endswith("createRoom")]
        self.assertEqual([b["name"] for b in creates], ["Lounge", "Stage"])
        self.assertEqual(creates[0]["creation_content"], {"type": "org.matrix.msc3417.call"})
        self.assertEqual(creates[0]["power_level_content_override"]["users"], {OWNER: 100})
        joins = creates[0]["initial_state"][0]["content"]
        self.assertEqual(joins["allow"], [{"type": "m.room_membership", "room_id": "!space:example.org"}])
        links = [(p.split("/rooms/")[1].split("/")[0], b) for m, p, b in calls if "m.space.child" in p]
        self.assertEqual(links[0][0], "%21cat%3Aexample.org", "the Lounge goes in its category")
        self.assertEqual(links[1][0], "%21space%3Aexample.org", "the stage, with none, in the server")
        orders = discordsetup.channel_orders(self.CHANNELS)
        self.assertEqual(links[0][1]["order"], orders["3"])
        self.assertTrue(links[0][1]["suggested"])

    def test_made_once(self):
        made, _, db = self.make({"1": "!cat:example.org"})
        stored = dict(db.execute("SELECT dcid, room FROM voice_rooms WHERE guild_id='g'").fetchall())
        self.assertEqual(stored, made)
        again, calls, _ = self.make({"1": "!cat:example.org", **stored}, db)
        self.assertEqual(again, {})
        self.assertEqual(calls, [])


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


GUILD = "100"
EVERYONE_ROLE = {"id": GUILD, "permissions": str((1 << 10) | (1 << 11))}
MODS = {"id": "200", "name": "Mods", "permissions": str(1 << 13), "position": 2}
ADMINS = {"id": "300", "name": "Admins", "permissions": str(1 << 3), "position": 3}
BOT_ROLE = {"id": "400", "name": "Bot", "permissions": "0", "managed": True}
ROLES = [EVERYONE_ROLE, MODS, ADMINS, BOT_ROLE]


def channel(*overwrites, **extra):
    return {"id": "1", "type": 0, "permission_overwrites": list(overwrites), **extra}


def overwrite(role_id, allow=0, deny=0, kind=0):
    return {"id": role_id, "type": kind, "allow": str(allow), "deny": str(deny)}


class Private(unittest.TestCase):
    def test_everyone_sees_an_open_channel(self):
        self.assertIsNone(discordsetup.viewers(GUILD, channel(), ROLES))
        self.assertIsNone(discordsetup.viewers(GUILD, channel(overwrite(MODS["id"], deny=1 << 11)), ROLES))

    def test_hidden_from_everyone_seen_by_its_roles_and_admins(self):
        mods_only = channel(overwrite(GUILD, deny=1 << 10), overwrite(MODS["id"], allow=1 << 10))
        self.assertEqual(discordsetup.viewers(GUILD, mods_only, ROLES), ["200", "300"], "never the bot's own role")

    def test_a_role_denied_stays_out(self):
        hidden = channel(overwrite(GUILD, deny=1 << 10), overwrite(MODS["id"], deny=1 << 10))
        self.assertEqual(discordsetup.viewers(GUILD, hidden, ROLES), ["300"])

    def test_people_alone_are_left_out(self):
        hidden = channel(overwrite(GUILD, deny=1 << 10), overwrite("999", allow=1 << 10, kind=1))
        self.assertEqual(discordsetup.viewers(GUILD, hidden, ROLES), ["300"])

    def test_overrides_by_name(self):
        read_only = channel(overwrite(GUILD, deny=(1 << 11) | (1 << 10)), overwrite(MODS["id"], allow=1 << 11),
                            overwrite(BOT_ROLE["id"], allow=1 << 11), overwrite("999", allow=1 << 11, kind=1))
        kept = {r["id"] for r in ROLES if not r.get("managed")}
        self.assertEqual(discordsetup.channel_overrides(GUILD, read_only, kept), {"overrides": [
            {"role_id": "everyone", "deny": "SEND_MESSAGES"},
            {"role_id": "200", "allow": "SEND_MESSAGES"},
        ]}, "who sees it is its join rule; the bot's role and single people left out")
        self.assertIsNone(discordsetup.channel_overrides(GUILD, channel(overwrite(GUILD, deny=1 << 10)), kept))


class ReadOnly(unittest.TestCase):
    def test_sending_denied_and_put_back(self):
        before = channel(overwrite(GUILD, allow=(1 << 11) | (1 << 6), deny=(1 << 38) | (1 << 2)))
        new, denied = discordsetup.read_only_overwrite(before, GUILD)
        self.assertEqual(int(new["allow"]), 1 << 6)
        self.assertEqual(int(new["deny"]), discordsetup.SENDING | (1 << 2))
        self.assertEqual(denied, 1 << 38)
        after = channel(overwrite(GUILD, allow=int(new["allow"]), deny=int(new["deny"])))
        self.assertEqual(discordsetup.reopened_overwrite(after, GUILD, denied),
                         {"type": 0, "allow": str(1 << 6), "deny": str((1 << 38) | (1 << 2))})

    def test_no_overwrite_before(self):
        new, denied = discordsetup.read_only_overwrite(channel(), GUILD)
        self.assertEqual((new["allow"], int(new["deny"]), denied), ("0", discordsetup.SENDING, 0))


class Moving(unittest.TestCase):
    def setUp(self):
        self.db = discordsetup.open_db(":memory:")
        self.db.execute("INSERT INTO brought_over VALUES (?, ?, ?, 0)", (GUILD, OWNER, "!space:example.org"))
        self.addCleanup(self.db.close)
        discordsetup.remember_guild_name(self.db, GUILD, "The Den")

    def command(self, user_id="7", guild=GUILD):
        return {"type": 2, "guild_id": guild, "data": {"name": "miscord"},
                "member": {"user": {"id": user_id, "username": "mira", "global_name": "Mira", "avatar": None}}}

    def test_ping(self):
        self.assertEqual(discordsetup.answer_interaction(self.db, {"type": 1}), {"type": 1})

    def test_each_person_gets_their_own_link_privately(self):
        first = discordsetup.answer_interaction(self.db, self.command())
        again = discordsetup.answer_interaction(self.db, self.command())
        other = discordsetup.answer_interaction(self.db, self.command("8"))
        self.assertEqual(first["data"]["flags"], 64, "only they see it")
        self.assertIn("**The Den**", first["data"]["content"])
        self.assertIn(f"{discordsetup.PUBLIC_URL}/join/", first["data"]["content"])
        self.assertEqual(first, again, "the same link each time")
        self.assertNotEqual(first, other)
        self.assertEqual(self.db.execute("SELECT name FROM invites WHERE discord_id='7'").fetchone(), ("Mira",))

    def test_elsewhere(self):
        self.assertIn("isn't on Miscord", discordsetup.answer_interaction(self.db, self.command(guild="5"))["data"]["content"])
        self.assertIn("only know", discordsetup.answer_interaction(self.db, {"type": 2, "data": {"name": "x"}})["data"]["content"])

    def test_signatures(self):
        from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
        from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat
        key = Ed25519PrivateKey.generate()
        public = key.public_key().public_bytes(Encoding.Raw, PublicFormat.Raw).hex()
        body, ts = b'{"type":1}', "1700000000"
        signature = key.sign(ts.encode() + body).hex()
        self.assertTrue(discordsetup.verified(public, signature, ts, body))
        self.assertFalse(discordsetup.verified(public, signature, ts, b'{"type":2}'))
        self.assertFalse(discordsetup.verified(public, "zz", ts, body))

    def test_page_escapes_and_says_what_to_do(self):
        info = {"server": "example.org", "guild": "<Den>", "name": "Mi<ra", "avatar_url": "", "registration": "token",
                "registration_token": "abc", "claimed": False, "download_url": "https://x/dl"}
        page = discordsetup.join_page(info, "https://matrix.example.org/discord/join/c")
        self.assertIn("Hi Mi&lt;ra!", page)
        self.assertNotIn("<Den>", page)
        self.assertIn("<code>abc</code>", page)
        self.assertIn("Join a server", page)
        self.assertIn("has been used", discordsetup.join_page({**info, "claimed": True}, "x"))


class Events(unittest.TestCase):
    VOICE_ROOM = "!voice:example.org"

    def event(self, **fields):
        return {"id": "77", "name": "It's Christmas!", "status": 1, "entity_type": 2, "channel_id": "5",
                "scheduled_start_time": "2026-12-25T16:00:00+00:00", **fields}

    def test_one_in_a_voice_channel(self):
        content = discordsetup.server_event(
            self.event(scheduled_end_time="2026-12-25T18:30:00+00:00", description=" presents "),
            {"5": self.VOICE_ROOM}, "mxc://example.org/cover")
        self.assertEqual(content["uid"], "discord-77")
        self.assertEqual(content["title"], "It's Christmas!")
        self.assertEqual((content["start"], content["timeZone"]), ("2026-12-25T16:00:00", "Etc/UTC"))
        self.assertEqual(content["duration"], "PT9000S")
        self.assertEqual(content["description"], "presents")
        self.assertEqual(content["virtualLocations"]["voice"]["uri"], "matrix:roomid/voice:example.org?action=join")
        self.assertEqual(content["com.miscord.event"],
                         {"com.miscord.discord_id": "77", "channel": self.VOICE_ROOM, "cover": "mxc://example.org/cover"})

    def test_somewhere_or_a_link(self):
        place = discordsetup.server_event(
            self.event(entity_type=3, channel_id=None, entity_metadata={"location": "The pub"}), {}, None)
        self.assertEqual(place["locations"]["place"]["name"], "The pub")
        link = discordsetup.server_event(
            self.event(entity_type=3, channel_id=None, entity_metadata={"location": "https://twitch.tv/x"}), {}, None)
        self.assertEqual(link["virtualLocations"]["link"]["uri"], "https://twitch.tv/x")
        self.assertNotIn("channel", link["com.miscord.event"])

    def test_over_or_cancelled_ones_stay_behind(self):
        for status in (3, 4):
            self.assertIsNone(discordsetup.server_event(self.event(status=status), {}, None))
        self.assertIsNone(discordsetup.server_event(self.event(scheduled_start_time=None), {}, None))

    def test_repeating(self):
        content = discordsetup.server_event(self.event(recurrence_rule={
            "frequency": 2, "interval": 2, "by_weekday": [4], "end": "2027-06-01T16:00:00+00:00"}), {}, None)
        self.assertEqual(content["recurrenceRules"], [{"@type": "RecurrenceRule", "frequency": "weekly", "interval": 2,
                                                       "byDay": [{"@type": "NDay", "day": "fr"}],
                                                       "until": "2027-06-01T16:00:00"}])
        monthly = discordsetup.jscalendar_rule({"frequency": 1, "by_n_weekday": [{"n": 2, "day": 0}]})
        self.assertEqual(monthly["byDay"], [{"@type": "NDay", "day": "mo", "nthOfPeriod": 2}])
        self.assertIsNone(discordsetup.jscalendar_rule({"frequency": 9}))
