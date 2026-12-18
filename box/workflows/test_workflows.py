"""Tests of workflows, with a homeserver standing in:

    docker run --rm -v ./workflows:/t -w /t miscord-workflows:local python -m unittest test_workflows
"""

import asyncio
import os
import unittest
from datetime import datetime, timezone

os.environ.setdefault("MISCORD_DOMAIN", "example.org")
os.environ.setdefault("WORKFLOWS_AS_TOKEN", "x")
os.environ.setdefault("WORKFLOWS_HS_TOKEN", "y")

import workflows as wf_mod  # noqa: E402
from workflows import (  # noqa: E402
    Homeserver,
    answers_of,
    due,
    fill,
    form_message,
    latest_slot,
    on_event,
    parse,
    repost,
    tick,
)

SERVER = "!server:example.org"

WELCOME = {
    "id": "w1", "name": "Welcome", "enabled": True,
    "when": {"type": "join"},
    "then": {"type": "post", "room": "!lobby:example.org", "text": "Welcome, {user}!"},
}
STANDUP = {
    "id": "w2", "name": "Standup", "enabled": True,
    "when": {"type": "schedule", "every": "week", "weekday": 0, "time": "09:00", "tz": "Europe/Berlin"},
    "then": {"type": "post", "room": "!team:example.org", "text": "What's everyone on this week?"},
}
APPLY = {
    "id": "w3", "name": "Applications", "enabled": True,
    "when": {
        "type": "form", "room": "!apply:example.org", "text": "Want to help?", "button": "Apply",
        "title": "Your application",
        "fields": [
            {"id": "name", "label": "Name"},
            {"id": "why", "label": "Why", "style": "paragraph", "required": False},
        ],
    },
    "then": {"type": "post", "room": "!mods:example.org", "text": "{user} applied:\n{answers}"},
}

FOLLOW = {
    "id": "w4", "name": "Following", "enabled": True,
    "when": {"type": "follow", "room": "!news:other.org", "server": "!gn:other.org", "via": ["other.org"],
             "source": "Game Night #news"},
    "then": {"type": "post", "room": "!updates:example.org", "text": ""},
}


class FakeHomeserver(Homeserver):
    def __init__(self, workflows):
        super().__init__(None)
        self.content = {"workflows": workflows}
        self.sent: list[tuple[str, dict]] = []
        self.saved = 0
        self.calls: list[tuple[str, str]] = []
        self.refused: set[str] = set()

    async def server_workflows(self, room):
        return parse(self.content) if room == SERVER else []

    async def rooms(self):
        return [SERVER, "!lobby:example.org"]

    async def send(self, room, content):
        self.sent.append((room, content))
        return f"$sent{len(self.sent)}"

    async def save_kept(self):
        self.saved += 1

    async def call(self, method, path, body=None, ok_missing=False):
        self.calls.append((method, path))
        if path in self.refused:
            # Refused once: in the server, the bot may join.
            self.refused.discard(path)
            raise RuntimeError(f"{method} {path}: 403")
        return {}


def at(*args) -> datetime:
    return datetime(*args, tzinfo=timezone.utc)


class Parsing(unittest.TestCase):
    def test_only_whole_workflows(self):
        broken = [
            {"id": "x", "when": {"type": "join"}},
            {"id": "y", "when": {"type": "dance"}, "then": {"type": "post", "room": "!r"}},
            {"id": "z", "when": {"type": "schedule", "time": "25:00"}, "then": {"type": "post", "room": "!r"}},
            {"id": "f", "when": {"type": "form", "room": "!r", "fields": []}, "then": {"type": "post", "room": "!r"}},
            {"id": "g", "when": {"type": "follow"}, "then": {"type": "post", "room": "!r"}},
            "nonsense",
        ]
        self.assertEqual([w["id"] for w in parse({"workflows": [WELCOME, STANDUP, APPLY, *broken]})], ["w1", "w2", "w3"])
        self.assertEqual(parse(None), [])


class Schedules(unittest.TestCase):
    def test_weekly_in_its_own_time_zone(self):
        # Monday 2026-12-14, 09:00 in Berlin is 08:00 UTC.
        slot = latest_slot(STANDUP["when"], at(2026, 12, 16, 12))
        self.assertEqual(slot.astimezone(timezone.utc), at(2026, 12, 14, 8))
        just_before = at(2026, 12, 14, 7, 59)
        self.assertEqual(latest_slot(STANDUP["when"], just_before).astimezone(timezone.utc), at(2026, 12, 7, 8))

    def test_due_once_a_slot_passes_and_not_again(self):
        when = STANDUP["when"]
        last = at(2026, 12, 10).timestamp()
        self.assertFalse(due(when, last, at(2026, 12, 14, 7, 59)))
        self.assertTrue(due(when, last, at(2026, 12, 14, 8, 0, 30)))
        self.assertFalse(due(when, at(2026, 12, 14, 8, 1).timestamp(), at(2026, 12, 14, 9)), "ran already")
        self.assertFalse(due(when, last, at(2026, 12, 15, 9)), "too late: the box was down")

    def test_daily_and_summer_time(self):
        daily = {"type": "schedule", "every": "day", "time": "09:00", "tz": "Europe/Berlin"}
        # In summer Berlin is UTC+2: nine is seven UTC.
        self.assertEqual(latest_slot(daily, at(2026, 7, 1, 12)).astimezone(timezone.utc), at(2026, 7, 1, 7))
        self.assertEqual(latest_slot({"type": "schedule", "time": "09:00", "tz": "Nowhere/Else"}, at(2026, 7, 1, 12)),
                         at(2026, 7, 1, 9), "an unknown zone is UTC")


class Messages(unittest.TestCase):
    def test_user_and_answers_filled_in(self):
        m = fill("{user} applied:\n{answers}", "@sam:example.org", [("Name", "Sam"), ("Why", "<3 it")])
        self.assertEqual(m["body"], "@sam:example.org applied:\nName: Sam\nWhy: <3 it")
        self.assertIn('href="https://matrix.to/#/@sam:example.org"', m["formatted_body"])
        self.assertIn("&lt;3 it", m["formatted_body"], "escaped")
        self.assertEqual(m["m.mentions"], {"user_ids": ["@sam:example.org"]})
        self.assertEqual(fill("Hello")["m.mentions"], {"user_ids": []})

    def test_a_form_is_a_button_that_opens_it(self):
        m = form_message(APPLY)
        prompt = m["org.matrix.msc4139.prompts"]["prompts"][0]
        self.assertEqual(prompt["type"], "com.miscord.form")
        self.assertEqual(prompt["id"], "workflow:w3")
        self.assertEqual(prompt["label"]["m.text"][0]["body"], "Apply")
        self.assertEqual([f["required"] for f in prompt["fields"]], [True, False])
        self.assertEqual(prompt["fields"][1]["style"], "paragraph")

    def test_answers_read_in_the_forms_order(self):
        content = {
            "org.matrix.msc4139.used_prompt": {"id": "workflow:w3", "com.miscord.fields": {"why": "fun", "name": "Sam"}}
        }
        self.assertEqual(answers_of(APPLY, content), [("Name", "Sam"), ("Why", "fun")])
        self.assertIsNone(answers_of(APPLY, {"org.matrix.msc4139.used_prompt": {"id": "other"}}))


class Running(unittest.TestCase):
    def test_someone_joining_is_welcomed_but_not_a_name_change(self):
        hs = FakeHomeserver([WELCOME])
        joined = {"type": "m.room.member", "room_id": SERVER, "sender": "@sam:example.org",
                  "state_key": "@sam:example.org", "content": {"membership": "join"}}
        asyncio.run(on_event(hs, joined))
        self.assertEqual(hs.sent[0][0], "!lobby:example.org")
        self.assertEqual(hs.sent[0][1]["body"], "Welcome, @sam:example.org!")
        renamed = joined | {"unsigned": {"prev_content": {"membership": "join"}}}
        asyncio.run(on_event(hs, renamed))
        self.assertEqual(len(hs.sent), 1)

    def test_a_schedule_waits_for_its_first_slot_then_runs_once(self):
        hs = FakeHomeserver([STANDUP])
        asyncio.run(tick(hs, at(2026, 12, 13, 12)))
        self.assertEqual(hs.sent, [], "made just now")
        asyncio.run(tick(hs, at(2026, 12, 14, 8, 0, 20)))
        self.assertEqual([r for r, _ in hs.sent], ["!team:example.org"])
        asyncio.run(tick(hs, at(2026, 12, 14, 8, 0, 50)))
        self.assertEqual(len(hs.sent), 1)

    def test_a_form_is_posted_once_and_its_answers_go_where_asked(self):
        hs = FakeHomeserver([APPLY])
        asyncio.run(tick(hs, at(2026, 12, 14)))
        asyncio.run(tick(hs, at(2026, 12, 14, 0, 1)))
        self.assertEqual(len(hs.sent), 1, "posted once")
        room, posted = hs.sent[0]
        self.assertEqual(room, "!apply:example.org")
        self.assertIn("org.matrix.msc4139.prompts", posted)

        answer = {
            "type": "m.room.message", "room_id": "!apply:example.org", "sender": "@sam:example.org",
            "content": {
                "msgtype": "m.text", "body": "Apply\nName: Sam",
                "org.matrix.msc4139.used_prompt": {"id": "workflow:w3", "com.miscord.fields": {"name": "Sam"}},
                "m.relates_to": {"rel_type": "m.thread", "event_id": "$sent1", "m.in_reply_to": {"event_id": "$sent1"}},
            },
        }
        asyncio.run(on_event(hs, answer))
        self.assertEqual(hs.sent[1][0], "!mods:example.org")
        self.assertEqual(hs.sent[1][1]["body"], "@sam:example.org applied:\nName: Sam")
        # An answer to some other message isn't this form's.
        stray = answer | {"content": answer["content"] | {"m.relates_to": {"m.in_reply_to": {"event_id": "$other"}}}}
        asyncio.run(on_event(hs, stray))
        self.assertEqual(len(hs.sent), 2)

        # Changed: posted again.
        hs.content["workflows"][0] = APPLY | {"when": APPLY["when"] | {"text": "Still want to help?"}}
        asyncio.run(tick(hs, at(2026, 12, 14, 0, 2)))
        self.assertEqual(len(hs.sent), 3)

    def test_a_turned_off_workflow_does_nothing(self):
        hs = FakeHomeserver([WELCOME | {"enabled": False}, APPLY | {"enabled": False}])
        asyncio.run(on_event(hs, {"type": "m.room.member", "room_id": SERVER, "sender": "@s:x", "state_key": "@s:x",
                                  "content": {"membership": "join"}}))
        asyncio.run(tick(hs, at(2026, 12, 14)))
        self.assertEqual(hs.sent, [])

    def test_a_followed_channel_is_joined_and_its_messages_reposted(self):
        hs = FakeHomeserver([FOLLOW])
        # Only the server's members may join the channel: through the server.
        hs.refused.add("/join/%21news%3Aother.org?server_name=other.org")
        asyncio.run(tick(hs, at(2026, 12, 14)))
        self.assertEqual(
            [p for _, p in hs.calls],
            [
                "/join/%21news%3Aother.org?server_name=other.org",
                "/join/%21gn%3Aother.org?server_name=other.org",
                "/join/%21news%3Aother.org?server_name=other.org",
            ],
        )
        news = {
            "type": "m.room.message", "room_id": "!news:other.org", "sender": "@host:other.org",
            "event_id": "$n1", "origin_server_ts": 5,
            "content": {"msgtype": "m.text", "body": "Tournament on Friday!",
                        "m.mentions": {"user_ids": ["@all:other.org"]}},
        }
        asyncio.run(on_event(hs, news))
        room, posted = hs.sent[0]
        self.assertEqual(room, "!updates:example.org")
        self.assertEqual(posted["body"], "📣 Game Night #news\nTournament on Friday!")
        self.assertIn("<b>📣 Game Night #news</b>", posted["formatted_body"])
        self.assertEqual(posted["org.matrix.msc2723.forward_info"]["event_id"], "$n1")
        self.assertEqual(posted["m.mentions"], {}, "nobody here is pinged by it")
        # Edits and what isn't a message aren't reposted.
        edit = news | {"content": news["content"] | {"m.relates_to": {"rel_type": "m.replace", "event_id": "$n1"}}}
        asyncio.run(on_event(hs, edit))
        asyncio.run(on_event(hs, news | {"type": "m.reaction", "content": {}}))
        self.assertEqual(len(hs.sent), 1)

    def test_a_picture_goes_as_it_is(self):
        picture = {"type": "m.room.message", "room_id": "!n", "sender": "@h", "event_id": "$p",
                   "content": {"msgtype": "m.image", "body": "poster.png", "url": "mxc://other.org/p"}}
        out = repost(picture, "Game Night #news")
        self.assertEqual((out["body"], out["url"]), ("poster.png", "mxc://other.org/p"))


if __name__ == "__main__":
    unittest.main()
