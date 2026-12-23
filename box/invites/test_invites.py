"""Tests of invite links' own logic, without a homeserver or MAS:

    docker run --rm -v ./invites:/t -w /t miscord-invites:local python -m unittest test_invites

Against a homeserver, Miscord's core tests use them (tests/homeserver.rs).
"""

import os
import unittest

os.environ.setdefault("MISCORD_DOMAIN", "example.org")
os.environ.setdefault("INVITES_AS_TOKEN", "x")
os.environ.setdefault("INVITES_PUBLIC_URL", "https://matrix.example.org")

import invites  # noqa: E402
from invites import Refused  # noqa: E402

MIRA, KAI = "@mira:example.org", "@kai:example.org"


def row(**fields):
    return {"code": "AbCdEf2345", "space": "!s:example.org", "creator": MIRA, "created": 0, "max_uses": 0,
            "expires_at": None, "uses": 0, "revoked": 0, "signup_token": None, "signup_token_id": None, **fields}


class Live(unittest.TestCase):
    def test_a_link_runs_out_by_time_uses_or_ending(self):
        self.assertTrue(invites.live(row(), at=100))
        self.assertFalse(invites.live(row(expires_at=100), at=100))
        self.assertTrue(invites.live(row(expires_at=101), at=100))
        self.assertFalse(invites.live(row(max_uses=5, uses=5)))
        self.assertTrue(invites.live(row(max_uses=5, uses=4)))
        self.assertFalse(invites.live(row(revoked=1)))


class Terms(unittest.TestCase):
    def test_discords_choices_only(self):
        self.assertEqual(invites.checked_terms({}), (0, 7 * 86400))
        self.assertEqual(invites.checked_terms({"max_uses": 10, "expires_in": 0}), (10, 0))
        for body in ({"max_uses": 7}, {"max_uses": -1}, {"max_uses": True}, {"expires_in": 60}, {"expires_in": "1"}):
            with self.assertRaises(Refused, msg=body):
                invites.checked_terms(body)

    def test_sign_ups_are_held_to_the_box_s_limits(self):
        self.assertEqual(invites.signup_terms(0, 0), (25, 30 * 86400))
        self.assertEqual(invites.signup_terms(5, 3600), (5, 3600))
        self.assertEqual(invites.signup_terms(100, 7 * 86400), (25, 7 * 86400))

    def test_none_when_the_box_doesnt_sign_up_by_link(self):
        saved = invites.REGISTRATION
        try:
            invites.REGISTRATION = "closed"
            self.assertIsNone(invites.signup_terms(1, 3600))
        finally:
            invites.REGISTRATION = saved
        saved = invites.SIGNUPS_PER_LINK
        try:
            invites.SIGNUPS_PER_LINK = 0
            self.assertIsNone(invites.signup_terms(1, 3600))
        finally:
            invites.SIGNUPS_PER_LINK = saved


class Powers(unittest.TestCase):
    def test_inviting_and_managing_go_by_the_spaces_levels(self):
        levels = {"users": {MIRA: 100}, "users_default": 0, "invite": 0}
        self.assertTrue(invites.may_invite(levels, KAI))
        self.assertFalse(invites.may_manage(levels, KAI))
        self.assertTrue(invites.may_manage(levels, MIRA))
        levels["invite"] = 50
        self.assertFalse(invites.may_invite(levels, KAI))
        self.assertTrue(invites.may_invite(levels, MIRA))
        self.assertTrue(invites.may_invite({}, KAI))

    def test_a_v12_servers_creators_may_do_anything(self):
        create = {"sender": MIRA, "content": {"room_version": "12", "additional_creators": [KAI]}}
        self.assertEqual(invites.creators_of(create), {MIRA, KAI})
        self.assertEqual(invites.creators_of({"sender": MIRA, "content": {"room_version": "11"}}), set())
        levels = {"users": {}, "invite": 100, "state_default": 100, "_creators": {MIRA}}
        self.assertTrue(invites.may_manage(levels, MIRA))
        self.assertFalse(invites.may_invite(levels, KAI))


class Codes(unittest.TestCase):
    def setUp(self):
        self.db = invites.open_db(":memory:")

    def test_codes_are_short_and_unambiguous(self):
        code = invites.new_code()
        self.assertEqual(len(code), 10)
        self.assertFalse(set(code) & set("0O1lI"))

    def test_odd_codes_are_never_looked_up(self):
        for code in (None, 5, "", "a/b", "x" * 40, "../x", "ab"):
            self.assertIsNone(invites.link_of(self.db, code), code)

    def test_what_people_see_of_a_link(self):
        with self.db:
            self.db.execute("INSERT INTO links (code, space, creator, created, max_uses, expires_at, signup_token)"
                            " VALUES ('AbCdEf2345', '!s:example.org', ?, 1, 5, 99, 'secret')", (MIRA,))
        shown = invites.shown(invites.link_of(self.db, "AbCdEf2345"))
        self.assertEqual(shown["url"], "https://matrix.example.org/invite/AbCdEf2345")
        self.assertEqual((shown["max_uses"], shown["expires_at"], shown["signs_up"]), (5, 99, True))
        self.assertNotIn("secret", str(shown))


class Federation(unittest.TestCase):
    def test_only_real_looking_server_names_are_asked(self):
        for good in ("matrix.org", "example.org:8448", "a-b.example.co.uk"):
            self.assertEqual(invites.federation_host(good), good)
        for bad in ("localhost", "synapse", "127.0.0.1", "10.0.0.1:8448", "[::1]", "x.local", "a/b.org",
                    "box.internal", "", "evil.org/../x"):
            self.assertIsNone(invites.federation_host(bad), bad)


class Page(unittest.TestCase):
    def details(self, **fields):
        return {"code": "AbCdEf2345", "server": "example.org", "space": "!s:example.org", "name": "Den",
                "topic": "", "members": 3, "inviter": MIRA, "inviter_name": "Mira", "icon_url": None,
                "registration": "token", "registration_token": "tok", "expires_at": None,
                "download_url": "https://example.org/get", **fields}

    def test_it_says_who_invited_you_and_how_to_join(self):
        html = invites.page(self.details())
        self.assertIn("Mira invited you", html)
        self.assertIn("<h1>Den</h1>", html)
        self.assertIn("3 members", html)
        self.assertIn("<code>tok</code>", html)
        self.assertIn("https://matrix.example.org/invite/AbCdEf2345", html)

    def test_names_are_escaped(self):
        html = invites.page(self.details(name="<script>x</script>", inviter_name="\"><b>"))
        self.assertNotIn("<script>x", html)
        self.assertNotIn('"><b>', html)

    def test_without_a_code_it_says_to_ask(self):
        html = invites.page(self.details(registration_token=None))
        self.assertIn("Ask the server's admin", html)

    def test_the_web_sign_up_is_offered_with_the_code_filled_in(self):
        self.assertNotIn("on the web", invites.page(self.details()))
        try:
            invites.SIGNUP_URL = "https://example.org/signup"
            html = invites.page(self.details(registration_token="a b&c"))
            self.assertIn('href="https://example.org/signup?code=a+b%26c"', html)
            self.assertNotIn("on the web", invites.page(self.details(registration_token=None)))
        finally:
            invites.SIGNUP_URL = ""



class ToTheSite(unittest.IsolatedAsyncioTestCase):
    async def test_a_browser_goes_to_the_sites_page_and_the_app_still_gets_json(self):
        from aiohttp import web
        from aiohttp.test_utils import make_mocked_request

        invites.SITE_URL = "https://example.org"
        try:
            request = make_mocked_request("GET", "/invite/AbCdEf2345", match_info={"code": "AbCdEf2345"})
            with self.assertRaises(web.HTTPFound) as sent:
                await invites.invite_page(request)
            self.assertEqual(sent.exception.location, "https://example.org/invite/AbCdEf2345")

            async def gone(app, code):
                raise Refused(404, "M_NOT_FOUND", "gone")
            real, invites.info = invites.info, gone
            try:
                as_json = make_mocked_request("GET", "/invite/AbCdEf2345.json", match_info={"code": "AbCdEf2345.json"})
                self.assertEqual((await invites.invite_page(as_json)).status, 404)
            finally:
                invites.info = real
        finally:
            invites.SITE_URL = ""

if __name__ == "__main__":
    unittest.main()
