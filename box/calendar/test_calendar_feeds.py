"""Tests of the feeds' iCalendar and who may have one, without a homeserver:

    docker run --rm -v ./calendar:/t -w /t miscord-calendar:local python -m unittest test_calendar_feeds
"""

import datetime as dt
import os
import unittest
from unittest import IsolatedAsyncioTestCase

os.environ.setdefault("MISCORD_DOMAIN", "example.org")

import calendar_feeds as cal  # noqa: E402

ROOM = "!haven:example.org"
NOW = dt.datetime(2026, 12, 10, 12, tzinfo=dt.timezone.utc)


def event(key: str, **content) -> dict:
    return {"type": cal.EVENT_TYPE, "state_key": key, "event_id": f"${key}", "content": content}


def answer(user: str, target: str, ts: int, status: str, once: str | None = None) -> dict:
    path = (f"recurrenceOverrides/{once}/participants~1{user}~1participationStatus" if once
            else f"participants/{user}/participationStatus")
    return {"sender": user, "origin_server_ts": ts, "type": cal.PATCH_TYPE,
            "content": {"m.relates_to": {"rel_type": cal.PATCH_TYPE, "event_id": target}, cal.PATCH_TYPE: {path: status}}}


STATE = [
    {"type": "m.room.name", "state_key": "", "content": {"name": "Nerd Haven"}},
    event(
        "board-games",
        title="Board games; bring snacks, please",
        start="2026-12-19T19:00:00",
        timeZone="America/Denver",
        duration="PT3H",
        description="Catan first.\nThen whatever.",
        recurrenceRules=[{"@type": "RecurrenceRule", "frequency": "monthly",
                          "byDay": [{"day": "sa", "nthOfPeriod": 3}], "until": "2027-06-30T23:59:59"}],
        recurrenceOverrides={"2027-01-16T19:00:00": {"excluded": True},
                             "2027-02-20T19:00:00": {"start": "2027-02-21T18:00:00"}},
        sequence=4,
        updated="2026-12-09T22:00:00Z",
        **{cal.MISCORD: {"channel": "!voice:example.org"}},
    ),
    event("old", title="Long gone", start="2026-01-01T19:00:00", timeZone="America/Denver"),
    event("called-off", title="Called off", start="2026-12-20T19:00:00", status="cancelled",
          locations={"1": {"name": "The Lamb"}}),
    event("stream", title="Stream", start="2026-12-21T19:00:00", timeZone="Europe/London",
          virtualLocations={"1": {"uri": "https://twitch.tv/example"}}),
]


def unfold(ics: str) -> list[str]:
    return ics.replace("\r\n ", "").split("\r\n")


class Many(unittest.TestCase):
    def test_going_to_is_by_the_latest_word_on_any_time(self):
        me, them = "@me:example.org", "@them:example.org"
        answers = [
            answer(me, "$a", 2, "declined"), answer(me, "$a", 1, "accepted"),   # no longer
            answer(me, "$b", 1, "tentative"),                                   # interested
            answer(me, "$c", 1, "accepted", once="2027-01-02T19:00:00"),        # one time
            answer(them, "$d", 1, "accepted"),                                  # someone else
            answer(me, "$e", 1, "declined"),
        ]
        self.assertEqual(cal.going_to(me, answers), {"$b", "$c"})

    def test_servers_in_one_calendar_each_by_name_only_what_is_asked(self):
        other = [{"type": "m.room.name", "state_key": "", "content": {"name": "Book Club"}},
                 event("reading", title="Reading", start="2026-12-22T19:00:00")]
        ics = unfold(cal.combined("Miscord events", [(ROOM, STATE, {"$stream"}), ("!books:example.org", other, None)],
                                  {}, NOW))
        self.assertIn("X-WR-CALNAME:Miscord events", ics)
        self.assertIn("SUMMARY:Stream", ics)
        self.assertNotIn(r"SUMMARY:Board games\; bring snacks\, please", ics)
        self.assertIn("SUMMARY:Reading", ics)
        self.assertIn("DESCRIPTION:In Book Club on Miscord", ics)


class ICalendar(unittest.TestCase):
    def setUp(self):
        self.ics = cal.calendar(ROOM, STATE, {"!voice:example.org": "Hacking Hangout"}, NOW)
        self.lines = unfold(self.ics)

    def test_a_calendar_named_for_the_server(self):
        self.assertEqual(self.lines[0], "BEGIN:VCALENDAR")
        self.assertIn("X-WR-CALNAME:Nerd Haven events", self.lines)
        self.assertEqual(self.lines[-2], "END:VCALENDAR")
        self.assertTrue(all(len(line.encode()) <= 75 for line in self.ics.split("\r\n")), "folded")

    def test_a_repeating_event_in_its_zone_with_its_rule_and_skipped_time(self):
        self.assertIn("UID:board-games@haven.example.org", self.lines)
        self.assertIn("DTSTART;TZID=America/Denver:20261219T190000", self.lines)
        self.assertIn("DURATION:PT3H", self.lines)
        # Until the end of 30 June in Denver is 1 July, 05:59:59 UTC.
        self.assertIn("RRULE:FREQ=MONTHLY;BYDAY=3SA;UNTIL=20270701T055959Z", self.lines)
        self.assertIn("EXDATE;TZID=America/Denver:20270116T190000", self.lines)
        self.assertIn(r"SUMMARY:Board games\; bring snacks\, please", self.lines)
        self.assertIn(r"DESCRIPTION:Catan first.\nThen whatever.\n\nIn Nerd Haven on Miscord", self.lines)
        self.assertIn("LOCATION:🔊 Hacking Hangout", self.lines)
        self.assertIn("SEQUENCE:4", self.lines)
        self.assertIn("LAST-MODIFIED:20261209T220000Z", self.lines)

    def test_a_moved_time_is_its_own_event_at_its_new_time(self):
        i = self.lines.index("RECURRENCE-ID;TZID=America/Denver:20270220T190000")
        begin = max(j for j in range(i) if self.lines[j] == "BEGIN:VEVENT")
        moved = self.lines[begin:self.lines.index("END:VEVENT", i)]
        self.assertIn("UID:board-games@haven.example.org", moved)
        self.assertIn("DTSTART;TZID=America/Denver:20270221T180000", moved)
        self.assertIn("DURATION:PT3H", moved)
        self.assertNotIn("EXDATE;TZID=America/Denver:20270220T190000", self.lines)

    def test_past_events_drop_off_and_cancelled_ones_say_so(self):
        self.assertNotIn("SUMMARY:Long gone", self.lines)
        i = self.lines.index("SUMMARY:Called off")
        begin = max(j for j in range(i) if self.lines[j] == "BEGIN:VEVENT")
        rest = self.lines[begin:self.lines.index("END:VEVENT", i)]
        self.assertIn("STATUS:CANCELLED", rest)
        self.assertIn("LOCATION:The Lamb", rest)
        # No zone: floating, on the wall clock wherever you are.
        self.assertIn("DTSTART:20261220T190000", self.lines)
        self.assertIn("DURATION:PT1H", rest)

    def test_a_link_is_its_location_and_url(self):
        self.assertIn("URL:https://twitch.tv/example", self.lines)
        self.assertIn("LOCATION:https://twitch.tv/example", self.lines)

    def test_rules_beyond_miscords_still_go_to_calendars(self):
        rule = {"frequency": "monthly", "byDay": [{"day": "mo"}, {"day": "fr"}], "bySetPosition": [-1], "count": 5,
                "firstDayOfWeek": "su"}
        self.assertEqual(cal.rrule(rule, None), "RRULE:FREQ=MONTHLY;BYDAY=MO,FR;BYSETPOS=-1;WKST=SU;COUNT=5")
        self.assertIsNone(cal.rrule({"frequency": "monthly", "rscale": "hebrew"}, None))
        self.assertIsNone(cal.rrule({"frequency": "fortnightly"}, None))
        self.assertIsNone(cal.rrule({"frequency": "weekly", "byDay": [{"day": "xx"}]}, None))


class FakeHomeserver:
    def __init__(self, members):
        self._members = members

    async def members(self, room_id):
        return self._members

    async def state(self, room_id):
        return STATE

    async def room_name(self, room_id):
        return "Hacking Hangout"

    async def joined(self, user):
        return [ROOM, "!dm:example.org"] if user in self._members else []

    async def is_space(self, room_id):
        return room_id == ROOM

    async def answers(self, room_id, user):
        return [answer(user, "$stream", 1, "accepted")]


class FakeRequest:
    def __init__(self, app, secret=None, body=None):
        self.app, self.match_info, self._body = app, {"secret": secret}, body

    async def json(self):
        return self._body


class Feeds(IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.app = {"db": cal.open_db(":memory:"), "homeserver": FakeHomeserver({"@ana:example.org"}), "http": None}

        async def ana(http, token):
            if token != "ana":
                raise cal.Refused(401, "M_UNKNOWN_TOKEN", "no")
            return "@ana:example.org"

        self._user_of, cal.user_of = cal.user_of, ana

    async def asyncTearDown(self):
        cal.user_of = self._user_of

    async def ask(self, **body):
        response = await cal.respond(cal.make_feed, FakeRequest(self.app, body={"server_id": ROOM} | body))
        return response.status, response.text

    async def test_a_member_gets_the_same_link_until_they_reset_it(self):
        status, first = await self.ask(openid_token="ana")
        self.assertEqual(status, 200)
        self.assertIn('"webcal": "webcal://matrix.example.org/calendar/f/', first)
        self.assertEqual((await self.ask(openid_token="ana"))[1], first)
        self.assertNotEqual((await self.ask(openid_token="ana", reset=True))[1], first)
        self.assertEqual(self.app["db"].execute("SELECT count(*) FROM feeds").fetchone()[0], 1)

    async def test_someone_not_in_the_server_gets_none(self):
        self.app["homeserver"] = FakeHomeserver(set())
        status, body = await self.ask(openid_token="ana")
        self.assertEqual(status, 403)

    async def test_a_feed_serves_until_they_leave(self):
        await self.ask(openid_token="ana")
        secret = self.app["db"].execute("SELECT secret FROM feeds").fetchone()[0]
        served = await cal.feed(FakeRequest(self.app, secret=secret))
        self.assertEqual(served.status, 200)
        self.assertEqual(served.content_type, "text/calendar")
        self.assertIn(b"SUMMARY:Board games", served.body)
        self.app["homeserver"] = FakeHomeserver(set())
        self.assertEqual((await cal.feed(FakeRequest(self.app, secret=secret))).status, 404)
        self.assertIsNone(self.app["db"].execute("SELECT secret FROM feeds").fetchone(), "ended with them leaving")
        self.assertEqual((await cal.feed(FakeRequest(self.app, secret="nope" * 5))).status, 404)


    async def test_every_server_or_only_what_they_are_going_to(self):
        for scope, board_games in ((cal.EVERY, True), (cal.GOING, False)):
            status, _ = await self.ask(openid_token="ana", server_id=scope)
            self.assertEqual(status, 200)
            secret = self.app["db"].execute("SELECT secret FROM feeds WHERE room_id=?", (scope,)).fetchone()[0]
            served = await cal.feed(FakeRequest(self.app, secret=secret))
            self.assertEqual(served.status, 200)
            self.assertIn(b"SUMMARY:Stream", served.body)
            self.assertEqual(b"SUMMARY:Board games" in served.body, board_games, scope)
            self.assertIn(b"In Nerd Haven on Miscord", served.body)


if __name__ == "__main__":
    unittest.main()
