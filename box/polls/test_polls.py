"""Tests of the vote counting, without a homeserver:

    docker run --rm -v ./polls:/t -w /t miscord-polls:local python -m unittest test_polls
"""

import os
import unittest

os.environ.setdefault("MISCORD_DOMAIN", "example.org")
os.environ.setdefault("POLLS_AS_TOKEN", "x")

import polls  # noqa: E402
from polls import Refused  # noqa: E402

ROOM, POLL = "!room:example.org", "$poll"
MAKER, ANA, BO = "@maker:example.org", "@ana:example.org", "@bo:elsewhere.net"


def poll(db, **settings):
    body = {"answers": ["a1", "a2", "a3"], "max_selections": 1, "disclosed": True} | settings
    polls.register(db, MAKER, ROOM, POLL, body)


class Counting(unittest.TestCase):
    def setUp(self):
        self.db = polls.open_db(":memory:")

    def test_totals_only_and_your_own_vote(self):
        poll(self.db)
        polls.vote(self.db, ANA, ROOM, POLL, {"answers": ["a1"]})
        t = polls.vote(self.db, BO, ROOM, POLL, {"answers": ["a1"]})
        self.assertEqual(t["answers"], {"a1": 2, "a2": 0, "a3": 0})
        self.assertEqual((t["voters"], t["mine"], t["ended"]), (2, ["a1"], False))
        self.assertNotIn(ANA, str(t), "nobody's name in a tally")
        self.assertEqual(polls.show(self.db, MAKER, ROOM, POLL, {})["mine"], [])

    def test_votes_change_and_are_taken_back(self):
        poll(self.db)
        polls.vote(self.db, ANA, ROOM, POLL, {"answers": ["a1"]})
        t = polls.vote(self.db, ANA, ROOM, POLL, {"answers": ["a2"]})
        self.assertEqual((t["answers"]["a1"], t["answers"]["a2"], t["voters"]), (0, 1, 1))
        t = polls.vote(self.db, ANA, ROOM, POLL, {"answers": []})
        self.assertEqual(t["voters"], 0)

    def test_hidden_until_it_ends_and_only_the_maker_ends_it(self):
        poll(self.db, disclosed=False)
        t = polls.vote(self.db, ANA, ROOM, POLL, {"answers": ["a3"]})
        self.assertIsNone(t["answers"])
        self.assertEqual((t["voters"], t["mine"]), (1, ["a3"]))
        with self.assertRaises(Refused):
            polls.end(self.db, ANA, ROOM, POLL, {})
        t = polls.end(self.db, MAKER, ROOM, POLL, {})
        self.assertEqual((t["ended"], t["answers"]["a3"]), (True, 1))
        with self.assertRaises(Refused):
            polls.vote(self.db, BO, ROOM, POLL, {"answers": ["a1"]})

    def test_ends_by_itself(self):
        poll(self.db, ends_at=polls.now_ms() - 1)
        self.assertTrue(polls.show(self.db, ANA, ROOM, POLL, {})["ended"])

    def test_answers_are_checked(self):
        poll(self.db, max_selections=2)
        for bad in (["a1", "a2", "a3"], ["zz"], ["a1", "a1"], "a1", [1]):
            with self.assertRaises(Refused, msg=bad):
                polls.vote(self.db, ANA, ROOM, POLL, {"answers": bad})
        self.assertEqual(polls.vote(self.db, ANA, ROOM, POLL, {"answers": ["a1", "a2"]})["voters"], 1)

    def test_registered_once(self):
        poll(self.db)
        with self.assertRaises(Refused):
            poll(self.db)
        with self.assertRaises(Refused):
            polls.vote(self.db, ANA, ROOM, "$other", {"answers": ["a1"]})
        with self.assertRaises(Refused):
            polls.register(self.db, MAKER, ROOM, "$bad", {"answers": ["a1"], "max_selections": 1})


if __name__ == "__main__":
    unittest.main()
