"""Cross-signs the box's bots that can't do it themselves, so clients that
send room keys only to devices their owners verified (Element's default
since April 2026, Miscord's "only verified sessions") still send them keys.

The bridges built on mautrix's bridgev2 verify themselves (`self_sign`);
hookshot, the Discord bridge (mautrix-discord, not yet bridgev2) and
maubot's bots don't. Signing a device takes only its public keys and its
owner's self-signing key, so this does it for them from outside: each bot
gets cross-signing keys of its own, made here and kept in this service's
data alone, and every device it has is signed with them, again as new ones
appear. A bot that has cross-signing keys made elsewhere is left alone.

Bots are reached as their application service (KEYSIGNER_AS_BOTS, `user_id
token` pairs, split by commas, each with the prefix of the users it acts as
when they have devices of their own: hookshot's webhooks post as
`@_webhooks_…`, each with its own device, so `user_id token _webhooks_`
signs those too, found in the rooms the bot is in) or, for maubot's, with the tokens maubot keeps in
its database (MAUBOT_DB, only read).
"""

import asyncio
import base64
import json
import logging
import os
import sqlite3
from urllib.parse import quote

import aiohttp
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

SYNAPSE = os.environ.get("SYNAPSE_URL", "http://synapse:8008")
KEYS = os.environ.get("KEYSIGNER_KEYS", "/data/keys.json")
AS_BOTS = os.environ.get("KEYSIGNER_AS_BOTS", "")
MAUBOT_DB = os.environ.get("MAUBOT_DB", "")
EVERY = int(os.environ.get("KEYSIGNER_SECONDS", "300"))

log = logging.getLogger("keysigner")


def unpadded(raw: bytes) -> str:
    return base64.b64encode(raw).decode().rstrip("=")


def canonical(obj: dict) -> bytes:
    """Matrix's canonical JSON of an object to sign: without its signatures
    or what's unsigned."""
    bare = {k: v for k, v in obj.items() if k not in ("signatures", "unsigned")}
    return json.dumps(bare, ensure_ascii=False, separators=(",", ":"), sort_keys=True).encode()


class Key:
    """An Ed25519 key, from its 32-byte seed."""

    def __init__(self, seed: bytes):
        self.private = Ed25519PrivateKey.from_private_bytes(seed)
        public = self.private.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw)
        self.public = unpadded(public)
        self.id = f"ed25519:{self.public}"

    @staticmethod
    def seed_of(text: str) -> bytes:
        return base64.b64decode(text + "=" * (-len(text) % 4))

    def sign(self, obj: dict, user: str) -> dict:
        """`obj` with this key's signature added for `user`."""
        signature = unpadded(self.private.sign(canonical(obj)))
        signatures = {u: dict(s) for u, s in (obj.get("signatures") or {}).items()}
        signatures.setdefault(user, {})[self.id] = signature
        return {**{k: v for k, v in obj.items() if k != "unsigned"}, "signatures": signatures}


def new_seed() -> str:
    return unpadded(os.urandom(32))


class Store:
    """Each bot's cross-signing seeds, in one file only this service reads."""

    def __init__(self, path: str):
        self.path = path
        try:
            with open(path) as f:
                self.seeds = json.load(f)
        except FileNotFoundError:
            self.seeds = {}

    def keys(self, user: str) -> dict[str, Key] | None:
        seeds = self.seeds.get(user)
        return {usage: Key(Key.seed_of(seed)) for usage, seed in seeds.items()} if seeds else None

    def make(self, user: str) -> dict[str, Key]:
        self.seeds[user] = {usage: new_seed() for usage in ("master", "self_signing", "user_signing")}
        tmp = self.path + ".new"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as f:
            json.dump(self.seeds, f)
        os.replace(tmp, self.path)
        return self.keys(user)


def cross_signing_keys(user: str, keys: dict[str, Key]) -> dict:
    """The upload for /keys/device_signing/upload: the master key, and the
    self-signing and user-signing keys it signs."""
    master = keys["master"]

    def key(usage: str) -> dict:
        k = keys[usage]
        return {"user_id": user, "usage": [usage], "keys": {k.id: k.public}}

    return {
        "master_key": key("master"),
        "self_signing_key": master.sign(key("self_signing"), user),
        "user_signing_key": master.sign(key("user_signing"), user),
    }


def unsigned_devices(user: str, devices: dict, self_signing: Key) -> list[dict]:
    """The devices not yet signed by `self_signing`."""
    return [
        device
        for device in devices.values()
        if isinstance(device, dict) and self_signing.id not in ((device.get("signatures") or {}).get(user) or {})
    ]


class Bot:
    """How to act as one bot: its token, and `user_id` for an application
    service's."""

    def __init__(self, user: str, token: str, as_user: bool):
        self.user = user
        self.headers = {"Authorization": f"Bearer {token}"}
        self.params = {"user_id": user} if as_user else {}

    async def call(self, http: aiohttp.ClientSession, method: str, path: str, body: dict | None = None) -> dict:
        async with http.request(method, SYNAPSE + path, json=body, headers=self.headers, params=self.params) as r:
            data = await r.json(content_type=None)
            if r.status != 200:
                raise RuntimeError(f"{path}: {r.status} {data}")
            return data


async def sign_bot(http: aiohttp.ClientSession, store: Store, bot: Bot) -> int:
    """Gives `bot` cross-signing keys if it has none and signs its devices;
    how many were signed now."""
    user = bot.user
    found = await bot.call(http, "POST", "/_matrix/client/v3/keys/query", {"device_keys": {user: []}})
    master = (found.get("master_keys") or {}).get(user)
    keys = store.keys(user)
    if master is None:
        keys = keys or store.make(user)
        await bot.call(http, "POST", "/_matrix/client/v3/keys/device_signing/upload", cross_signing_keys(user, keys))
        log.info("%s has cross-signing keys now", user)
    elif keys is None or keys["master"].id not in (master.get("keys") or {}):
        log.warning("%s has cross-signing keys made elsewhere; leaving it be", user)
        return 0
    devices = unsigned_devices(user, (found.get("device_keys") or {}).get(user) or {}, keys["self_signing"])
    if not devices:
        return 0
    signed = {user: {d["device_id"]: keys["self_signing"].sign(d, user) for d in devices}}
    result = await bot.call(http, "POST", "/_matrix/client/v3/keys/signatures/upload", signed)
    if failures := result.get("failures"):
        log.warning("signing %s's devices: %s", user, failures)
    log.info("signed %s's devices: %s", user, ", ".join(d["device_id"] for d in devices))
    return len(devices) - len((failures or {}).get(user) or {})


def as_bots(text: str) -> list[tuple[Bot, str]]:
    """Each bot, and the prefix of its users with devices of their own ("" if
    none)."""
    bots = []
    for pair in text.replace("\n", ",").split(","):
        parts = pair.split()
        if len(parts) in (2, 3):
            bots.append((Bot(parts[0], parts[1], as_user=True), parts[2] if len(parts) == 3 else ""))
    return bots


def server_of(user: str) -> str:
    return user.split(":", 1)[1] if ":" in user else ""


async def users_of(http: aiohttp.ClientSession, bot: Bot, prefix: str) -> list[str]:
    """The bot's users named with `prefix` on its server, in the rooms it's in."""
    server = server_of(bot.user)
    users: set[str] = set()
    rooms = (await bot.call(http, "GET", "/_matrix/client/v3/joined_rooms")).get("joined_rooms") or []
    for room in rooms:
        try:
            joined = await bot.call(http, "GET", f"/_matrix/client/v3/rooms/{quote(room, safe='')}/joined_members")
        except RuntimeError as e:
            log.info("%s's room %s: %s", bot.user, room, e)
            continue
        for user in joined.get("joined") or {}:
            if user.startswith("@" + prefix) and server_of(user) == server:
                users.add(user)
    return sorted(users)


def maubot_bots(path: str) -> list[Bot]:
    """maubot's clients that encrypt (made with a device ID), from its
    database, opened only to read."""
    if not path or not os.path.exists(path):
        return []
    try:
        db = sqlite3.connect(f"file:{quote(path)}?mode=ro", uri=True)
        try:
            rows = db.execute("SELECT id, access_token FROM client WHERE device_id <> '' AND enabled").fetchall()
        finally:
            db.close()
    except sqlite3.Error as e:
        log.info("maubot's clients: %s", e)
        return []
    return [Bot(user, token, as_user=False) for user, token in rows if user and token]


async def once(http: aiohttp.ClientSession, store: Store) -> int:
    signed = 0
    bots = maubot_bots(MAUBOT_DB)
    for bot, prefix in as_bots(AS_BOTS):
        bots.append(bot)
        if prefix:
            try:
                bots += [Bot(user, bot.headers["Authorization"].removeprefix("Bearer "), as_user=True)
                         for user in await users_of(http, bot, prefix)]
            except (aiohttp.ClientError, RuntimeError, ValueError) as e:
                log.warning("%s's users: %s", bot.user, e)
    for bot in bots:
        try:
            signed += await sign_bot(http, store, bot)
        except (aiohttp.ClientError, RuntimeError, ValueError) as e:
            log.warning("%s: %s", bot.user, e)
    return signed


async def run():
    store = Store(KEYS)
    async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=30)) as http:
        while True:
            await once(http, store)
            await asyncio.sleep(EVERY)


def main():
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    asyncio.run(run())


if __name__ == "__main__":
    main()
