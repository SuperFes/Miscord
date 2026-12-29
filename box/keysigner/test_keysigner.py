"""Tests of the key signer. The signing rules alone:

    docker run --rm -v ./keysigner:/t -w /t miscord-keysigner:local python -m unittest test_keysigner

and against a homeserver too, with KEYSIGNER_TEST_HOMESERVER set to one that
lets anyone register (scripts/test-homeserver.sh's), reached from the
container (`--network host`).
"""

import os
import sqlite3
import tempfile
import unittest
import unittest.mock
import uuid

import aiohttp
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

import keysigner
from keysigner import Bot, Key, Store

USER = "@bot:example.org"


def verify(public: str, obj: dict, signature: str):
    Ed25519PublicKey.from_public_bytes(Key.seed_of(public)).verify(Key.seed_of(signature), keysigner.canonical(obj))


class Signing(unittest.TestCase):
    def test_canonical_json_is_sorted_compact_and_leaves_signatures_out(self):
        obj = {"b": 1, "a": {"y": "é", "x": [1, 2]}, "signatures": {"u": {}}, "unsigned": {"z": 1}}
        self.assertEqual(keysigner.canonical(obj), '{"a":{"x":[1,2],"y":"é"},"b":1}'.encode())

    def test_a_signature_checks_and_keeps_the_ones_there(self):
        key = Key(os.urandom(32))
        device = {"user_id": USER, "device_id": "D", "keys": {"ed25519:D": "abc"},
                  "signatures": {USER: {"ed25519:D": "selfsig"}}, "unsigned": {"device_display_name": "x"}}
        signed = key.sign(device, USER)
        self.assertEqual(signed["signatures"][USER]["ed25519:D"], "selfsig")
        self.assertNotIn("unsigned", signed)
        verify(key.public, device, signed["signatures"][USER][key.id])
        self.assertNotIn(key.id, device["signatures"][USER], "the device given is left as it was")

    def test_the_self_and_user_signing_keys_are_signed_by_the_master(self):
        keys = {u: Key(os.urandom(32)) for u in ("master", "self_signing", "user_signing")}
        upload = keysigner.cross_signing_keys(USER, keys)
        master = keys["master"]
        self.assertEqual(upload["master_key"]["keys"], {master.id: master.public})
        for usage in ("self_signing", "user_signing"):
            key = upload[f"{usage}_key"]
            self.assertEqual(key["usage"], [usage])
            verify(master.public, key, key["signatures"][USER][master.id])

    def test_only_devices_not_yet_signed_are_signed(self):
        ssk = Key(os.urandom(32))
        devices = {"A": {"device_id": "A", "signatures": {USER: {ssk.id: "x"}}}, "B": {"device_id": "B"}}
        self.assertEqual([d["device_id"] for d in keysigner.unsigned_devices(USER, devices, ssk)], ["B"])

    def test_seeds_are_kept_where_only_we_read_them(self):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "keys.json")
            made = Store(path).make(USER)
            self.assertEqual(os.stat(path).st_mode & 0o777, 0o600)
            again = Store(path).keys(USER)
            self.assertEqual({u: k.id for u, k in made.items()}, {u: k.id for u, k in again.items()})
            self.assertIsNone(Store(path).keys("@other:example.org"))

    def test_bots_are_read_from_the_settings_and_maubots_database(self):
        bots = keysigner.as_bots("@hookshot:x tok1 _webhooks_, ,@discordbot:x tok2,junk")
        self.assertEqual([(b.user, b.params, prefix) for b, prefix in bots],
                         [("@hookshot:x", {"user_id": "@hookshot:x"}, "_webhooks_"),
                          ("@discordbot:x", {"user_id": "@discordbot:x"}, "")])
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "maubot.db")
            db = sqlite3.connect(path)
            db.execute("CREATE TABLE client (id TEXT, homeserver TEXT, access_token TEXT, device_id TEXT, enabled BOOLEAN)")
            db.executemany("INSERT INTO client VALUES (?, '', ?, ?, ?)", [
                ("@echo:x", "t1", "DEV", True), ("@plain:x", "t2", "", True), ("@off:x", "t3", "DEV", False)])
            db.commit()
            db.close()
            bots = keysigner.maubot_bots(path)
            self.assertEqual([(b.user, b.headers["Authorization"], b.params) for b in bots], [("@echo:x", "Bearer t1", {})])
        self.assertEqual(keysigner.maubot_bots(os.path.join(folder, "gone.db")), [])


class UsersOfABot(unittest.IsolatedAsyncioTestCase):
    async def test_its_users_on_its_server_are_found_in_its_rooms(self):
        answers = {
            "/_matrix/client/v3/joined_rooms": {"joined_rooms": ["!a:x", "!b:x", "!gone:x"]},
            "/_matrix/client/v3/rooms/%21a%3Ax/joined_members": {"joined": {
                "@hookshot:x": {}, "@_webhooks_github:x": {}, "@aaron:x": {}, "@_webhooks_evil:y": {}}},
            "/_matrix/client/v3/rooms/%21b%3Ax/joined_members": {"joined": {
                "@_webhooks_github:x": {}, "@_webhooks_feed:x": {}}},
        }

        async def call(bot, http, method, path, body=None):
            self.assertEqual(method, "GET")
            if path not in answers:
                raise RuntimeError(f"{path}: 403")
            return answers[path]

        bot = Bot("@hookshot:x", "tok", as_user=True)
        with unittest.mock.patch.object(Bot, "call", call):
            users = await keysigner.users_of(None, bot, "_webhooks_")
        self.assertEqual(users, ["@_webhooks_feed:x", "@_webhooks_github:x"])


HS = os.environ.get("KEYSIGNER_TEST_HOMESERVER")


@unittest.skipUnless(HS, "KEYSIGNER_TEST_HOMESERVER isn't set")
class AgainstAHomeserver(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        keysigner.SYNAPSE = HS.rstrip("/")
        self.http = aiohttp.ClientSession()
        self.folder = tempfile.TemporaryDirectory()

    async def asyncTearDown(self):
        await self.http.close()
        self.folder.cleanup()

    async def register(self) -> tuple[str, str, str]:
        body = {"username": f"keysigner_{uuid.uuid4().hex[:10]}", "password": uuid.uuid4().hex,
                "auth": {"type": "m.login.dummy"}}
        async with self.http.post(f"{HS}/_matrix/client/v3/register", json=body) as r:
            data = await r.json()
            self.assertEqual(r.status, 200, data)
        return data["user_id"], data["access_token"], data["device_id"]

    async def upload_device(self, bot: Bot, device_id: str) -> Key:
        """Device keys for the device, as a bot's own would upload them."""
        key = Key(os.urandom(32))
        curve = keysigner.unpadded(os.urandom(32))
        device = {"user_id": bot.user, "device_id": device_id,
                  "algorithms": ["m.olm.v1.curve25519-aes-sha2", "m.megolm.v1.aes-sha2"],
                  "keys": {f"ed25519:{device_id}": key.public, f"curve25519:{device_id}": curve}}
        signed = Key.sign(key, device, bot.user)
        signed["signatures"][bot.user] = {f"ed25519:{device_id}": signed["signatures"][bot.user][key.id]}
        await bot.call(self.http, "POST", "/_matrix/client/v3/keys/upload", {"device_keys": signed})
        return key

    async def test_a_bot_gets_cross_signing_keys_and_its_device_is_signed(self):
        user, token, device_id = await self.register()
        bot = Bot(user, token, as_user=False)
        await self.upload_device(bot, device_id)
        store = Store(os.path.join(self.folder.name, "keys.json"))

        self.assertEqual(await keysigner.sign_bot(self.http, store, bot), 1)
        keys = store.keys(user)
        found = await bot.call(self.http, "POST", "/_matrix/client/v3/keys/query", {"device_keys": {user: []}})
        self.assertIn(keys["master"].id, found["master_keys"][user]["keys"])
        ssk = found["self_signing_keys"][user]
        self.assertIn(keys["self_signing"].id, ssk["keys"])
        verify(keys["master"].public, ssk, ssk["signatures"][user][keys["master"].id])
        device = found["device_keys"][user][device_id]
        verify(keys["self_signing"].public, device, device["signatures"][user][keys["self_signing"].id])

        # Nothing more to do, until another device comes.
        self.assertEqual(await keysigner.sign_bot(self.http, store, bot), 0)

    async def test_keys_made_elsewhere_are_left_alone(self):
        user, token, device_id = await self.register()
        bot = Bot(user, token, as_user=False)
        await self.upload_device(bot, device_id)
        theirs = {u: Key(os.urandom(32)) for u in ("master", "self_signing", "user_signing")}
        await bot.call(self.http, "POST", "/_matrix/client/v3/keys/device_signing/upload",
                       keysigner.cross_signing_keys(user, theirs))
        store = Store(os.path.join(self.folder.name, "keys.json"))

        self.assertEqual(await keysigner.sign_bot(self.http, store, bot), 0)
        self.assertIsNone(store.keys(user), "no keys of ours made for it")
        found = await bot.call(self.http, "POST", "/_matrix/client/v3/keys/query", {"device_keys": {user: []}})
        self.assertIn(theirs["master"].id, found["master_keys"][user]["keys"])


if __name__ == "__main__":
    unittest.main()
