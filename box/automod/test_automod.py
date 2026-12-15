"""Tests of the rules, without a homeserver:

    docker run --rm -v ./automod:/t -w /t miscord-automod:local python -m unittest test_automod
"""

import os
import unittest

os.environ.setdefault("MISCORD_DOMAIN", "example.org")
os.environ.setdefault("AUTOMOD_AS_TOKEN", "x")
os.environ.setdefault("AUTOMOD_HS_TOKEN", "y")

from automod import broken_rule, gate_says, lockdown_says, words_match  # noqa: E402


def msg(body, **extra):
    return {"msgtype": "m.text", "body": body} | extra


class Words(unittest.TestCase):
    def test_whole_words_globs_and_phrases(self):
        self.assertEqual(words_match(["heck"], "Oh HECK no"), "heck")
        self.assertIsNone(words_match(["heck"], "checkmate"), "not inside other words")
        self.assertEqual(words_match(["scam*"], "total scammer"), "scam*")
        self.assertEqual(words_match(["free nitro"], "get FREE Nitro now"), "free nitro")
        self.assertIsNone(words_match(["", "  "], "anything"))


class Rules(unittest.TestCase):
    config = {
        "rules": [
            {"kind": "words", "words": ["heck"], "action": "warn", "name": "Language"},
            {"kind": "invites", "action": "block"},
            {"kind": "links", "allow": ["example.org"], "action": "block"},
            {"kind": "mentions", "max": 2, "action": "alert"},
            {"kind": "patterns", "patterns": [r"\bbuy\s+now\b", "(unclosed"], "action": "block"},
        ]
    }

    def kind(self, content):
        found = broken_rule(self.config, content)
        return found and found[0]["kind"]

    def test_each_kind(self):
        self.assertEqual(self.kind(msg("what the heck")), "words")
        self.assertEqual(self.kind(msg("join https://discord.gg/abc")), "invites")
        self.assertEqual(self.kind(msg("come to matrix.to/#/#spam:evil.org")), "invites")
        self.assertEqual(self.kind(msg("see https://evil.net/x")), "links")
        self.assertIsNone(self.kind(msg("docs at https://docs.example.org/a and www.example.org")), "allowed domains")
        self.assertEqual(self.kind(msg("hi", **{"m.mentions": {"user_ids": ["@a:x", "@b:x", "@c:x"]}})), "mentions")
        self.assertIsNone(self.kind(msg("hi", **{"m.mentions": {"user_ids": ["@a:x", "@a:x"]}})))
        self.assertEqual(self.kind(msg("BUY  now!!")), "patterns", "a bad pattern beside it is skipped")
        self.assertIsNone(self.kind(msg("a perfectly nice message")))

    def test_off(self):
        self.assertIsNone(broken_rule(self.config | {"enabled": False}, msg("heck")))
        off = {"rules": [{"kind": "words", "words": ["heck"], "enabled": False}]}
        self.assertIsNone(broken_rule(off, msg("heck")))


class Gate(unittest.TestCase):
    gate = {"version": 2, "wait_minutes": 10}

    def member(self, agreed=None, joined_ago_min=60, membership="join"):
        content = {"membership": membership}
        if agreed is not None:
            content["com.miscord.agreed"] = agreed
        return {"content": content, "origin_server_ts": 1_000_000_000 - joined_ago_min * 60_000}

    def test_agree_then_wait(self):
        now = 1_000_000_000
        self.assertIn("agree", gate_says(self.gate, self.member(), now))
        self.assertIn("agree", gate_says(self.gate, self.member(agreed=1), now), "an older version of the rules")
        self.assertIn("wait 4 more minutes", gate_says(self.gate, self.member(agreed=2, joined_ago_min=6), now))
        self.assertIsNone(gate_says(self.gate, self.member(agreed=2), now))
        self.assertIn("join", gate_says(self.gate, None, now))
        self.assertIsNone(gate_says(self.gate | {"enabled": False}, None, now))



class Lockdown(unittest.TestCase):
    def test_newcomers_are_held_back_while_it_lasts(self):
        hour = 3_600_000
        lockdown = {"since": 10 * hour, "until": 12 * hour, "newcomers_minutes": 60}
        member = lambda joined: {"origin_server_ts": joined, "content": {"membership": "join"}}  # noqa: E731
        self.assertIsNotNone(lockdown_says(lockdown, member(9 * hour + hour // 2), 10 * hour))
        self.assertIsNotNone(lockdown_says(lockdown, member(11 * hour), 11 * hour), "joined during it")
        self.assertIsNone(lockdown_says(lockdown, member(8 * hour), 10 * hour), "long-standing members")
        self.assertIsNone(lockdown_says(lockdown, member(11 * hour), 12 * hour), "it's over")
        self.assertIsNone(lockdown_says({"since": 10 * hour}, member(10 * hour), 10 * hour), "nobody held back")
        self.assertIsNone(lockdown_says({}, member(10 * hour), 10 * hour), "lifted")
        self.assertIsNotNone(lockdown_says({"since": 10 * hour, "newcomers_minutes": 5}, member(10 * hour), 99 * hour))


if __name__ == "__main__":
    unittest.main()
