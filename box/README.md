# Miscord server in a box

A Matrix homeserver with everything Miscord uses, in one Docker Compose stack:

| Service | For |
|---|---|
| Synapse + Postgres | the homeserver |
| MAS (Matrix Authentication Service) | accounts, sign-in (OIDC, QR codes, the older password login), sessions |
| LiveKit + Element's JWT service | voice, video and screen sharing (MatrixRTC) |
| ntfy | UnifiedPush: notifications and ringing on Android, without Google |
| Caddy (with caddy-l4) | certificates, discovery (`.well-known`), routing, and TURN over TLS on 443 |
| Draupnir (optional) | moderation: bans, redactions and ban lists across rooms |
| hookshot + Valkey (optional) | webhooks and RSS/Atom feeds posted into rooms |
| maubot (optional) | bots made of plugins: reminders, polls, dice, karma, and so on |
| LiveKit Ingress + stream keys (optional) | going live: streaming from OBS into a voice channel |
| Poll counter | anonymous polls: votes counted out of the room, only totals shown |
| AutoMod | a server's rules enforced: blocked words, links, invites, mass mentions, a join gate |
| Workflows | a server's automations with no code: a post when someone joins, on a schedule, a form's answers |
| Call links | guests in a voice channel's call from a browser, without an account |
| Invite links | links to a server, as Discord's, that let anyone in and let newcomers sign up |
| mautrix-discord + its guide (optional) | Discord servers brought over, still talking with Discord |
| Key signer | cross-signs hookshot, the Discord bridge and maubot's bots, so apps send them keys in encrypted rooms |

Still to come: recording and streaming out (LiveKit Egress).

## What it needs

- A Linux host with Docker and Docker Compose, about 2 GB of memory to spare.
- A domain whose name and five names under it point at the host: `example.org`,
  `matrix.example.org`, `auth.example.org`, `rtc.example.org`,
  `push.example.org` and `turn.example.org` (a wildcard `*.example.org` covers
  the five; `turn.` only with `TURN=true`). Accounts will be `@you:example.org`.
- Open in the firewall: TCP 80 and 443, UDP 443, and LiveKit's TCP 7881 and
  UDP 7882 (both are settings in `.env`).

## Setting it up

Point the names at the host and open the ports first: certificates are
fetched as Caddy starts, and fail without them.

```sh
git clone https://github.com/SuperFes/Miscord.git
cd Miscord/box
cp .env.example .env     # set MISCORD_DOMAIN, ACME_EMAIL, and look over the rest
./setup.sh               # secrets, keys and every service's config, under data/
docker compose up -d
./smoke.sh               # checks it all from outside, as a client would
./manage.sh register-user you --admin
```

Then sign in to Miscord with `example.org` as the server.

With `REGISTRATION=token` (the default), others need a registration token to
sign up: `./manage.sh issue-user-registration-token` makes a one-use token, and
`--usage-limit 20 --expires-in 604800` makes one for 20 people over a week.

## Email

Optional. Without it, signing up doesn't ask for an address, and an admin
resets forgotten passwords (`./manage.sh set-password you`). With
`SMTP_HOST` and the rest of the `SMTP_` settings in `.env`, signing up
confirms an address and people reset their own passwords by email. Any mail
provider's SMTP relay works; many want `SMTP_FROM` to be an address of
theirs, or a domain you've verified with them.

## Moderation (Draupnir)

Set `DRAUPNIR_MANAGER` in `.env` to your Matrix ID (make the account first),
then run `./setup.sh`: it makes Draupnir's account and starts it, and Draupnir
invites you to its management room. There, `!draupnir help` lists its
commands. To have it look after a room, invite it, give it moderator (or
admin) rights, then `!draupnir rooms add <room>`. Bans go on a ban list:
`!draupnir list create bans bans` makes one, then
`!draupnir ban @someone:example.org bans spam` bans them from every room
Draupnir looks after. Anyone in the management room can command it, so keep
it to people you trust.

Synapse also asks Draupnir about every invite. With
`!draupnir protections enable BlockInvitationsOnServerProtection`, someone
banned for spam (a ban whose reason is `spam` or `advertising`) can't invite
anyone here, not even into a new room of their own. If Draupnir is down,
invites go through as usual.

## Webhooks and feeds (hookshot)

Set `HOOKSHOT=true` in `.env`, run `./setup.sh`, then
`docker compose up -d --force-recreate`. In Miscord, a channel's settings
have Webhooks and Feeds: making one there adds hookshot to the channel (with
the moderator rights it needs) and shows a webhook's secret URL to whoever
may change it. Miscord uses hookshot's widget API for this, at
`https://matrix.DOMAIN/hookshot/widgetapi`. Elsewhere, invite `@hookshot` to
a room and give it moderator rights. Then:

- `!hookshot webhook builds` makes a webhook; hookshot sends you its secret
  URL privately. Anything POSTed to it (`{"text": "..."}`, or any JSON) is
  posted in the room.
- `!hookshot feed https://example.org/feed.xml Name` posts the feed's new
  entries, checked every ten minutes.

It works in encrypted rooms too: its keys are in `data/hookshot/cryptostore`
and its cache in Valkey (an open-source Redis), which runs alongside it.
Anyone with an account here can add webhooks and feeds to rooms where they
can give hookshot moderator rights.

## Bringing Discord servers over

Set `DISCORD=true` in `.env`, run `./setup.sh`, then
`docker compose up -d --force-recreate`. In Miscord, the rail's "+" then
offers **Bring over a Discord server**, and walks the Discord server's owner
through the one part only they can do:

1. In Discord's [Developer Portal](https://discord.com/developers/applications),
   a New Application; under Bot, Server Members Intent and Message Content
   Intent turned on, and the bot's token copied (Reset Token).
2. The token pasted into Miscord. It goes to this server, which checks it
   with Discord (saying which of those switches are still off) and gives it
   to the bridge, mautrix-discord, which signs in to Discord as the bot.
3. The bot added to the Discord server from the link Miscord shows, and the
   server picked from the ones the bot is in.

The server arrives as a Miscord server: its categories and channels, each
with its last 50 messages, Discord's people as they are on Discord. Whoever
brought it over runs it (the bridge's own power level, 100, in the server
and every channel), and anyone in it can join its channels, as on Discord.
From then on Discord's messages come in as they're sent; if the bridge was
down, it catches up (up to 1000 messages a channel).

The bridge brings only channels, so the guide brings the rest, with the
bot's token from Discord's API, in the background after the server arrives:
the channels in Discord's order, the server's banner and description, its
custom emoji and stickers as the server's packs (Lottie stickers aside), and
its scheduled events still to come as the server's events (in its voice
channel, somewhere or at a link, repeating as on Discord, with their
cover), and its roles with their colours and what they may do, with who has them
(Discord's people's ghosts, as far as fits in one event). Whatever the
server has already, such as an order or roles set here, is kept.

Channels not everyone sees on Discord stay closed here: invite only as they
come over, then open to the roles that see them, through a hidden room per
role (made by the bridge's bot, with the role's people in it), as Miscord's
private channels work. Each channel's permission overwrites for roles come
over too. The owner's Miscord writes the roles into every channel's power
levels by itself, as they arrive and once each time it starts. Overwrites
for single people, and changes to roles made on Discord afterwards, aren't
brought over.

Every ten minutes the guide goes over the servers brought over again, so
channels made on Discord later are suggested (or closed), in Discord's
order, and the owner's.

Messages sent here reach Discord too, each through a webhook in each
channel, called "Miscord", under the sender's own name and picture, whoever
brought the server over included. Upstream mautrix-discord sends that
person's messages as the bot, so the box builds the bridge from its release
with one change (`discord/owner-through-webhook.patch`, on top of
`DISCORD_IMAGE`); a newer `DISCORD_IMAGE` needs `DISCORD_VERSION` in
`discord/Dockerfile` to match. A second change (`discord/custom-emoji.patch`)
sends custom emoji to Discord as Discord's own, in messages and reactions:
upstream drops them from messages (one that's only an emoji is refused as
empty), and knows the server's emoji brought over only by the Discord ID the
guide puts beside each in the server's pack. An emoji Discord hasn't goes as
its name. Reactions still come from the bot, and a
thread can't be started on Discord from here, as webhooks can't do either;
nor can they type, so typing here isn't shown there (it would be the bot's).
The pictures are served from `matrix.<domain>/mautrix-discord/avatar/`.
Miscord makes the webhooks as
the server comes over, by sending the bridge's `set-relay` command for its
owner in a room with the bridge's bot ("Discord bridge setup") that it
leaves again; the bot needs Manage Webhooks, which its invite link asks
for. A channel made on Discord later gets its webhook the next time the
owner starts Miscord, or opens the server from **Bring over a Discord
server** again.

Only bots: someone's own Discord account is turned away, as Discord bans
self-bots. Anyone with an account here may bring a server over; each person
gives the bridge one bot at a time. The bridge's data is in `data/discord`
(its database, `mautrix-discord.db`), and its own space for each person
("Discord") is left out of their server list.

### Moving people over

Each Discord person gets a link of their own, which brings their name, roles
and channels along:

- **`/miscord`** in the Discord server answers with their link, which only
  they see. For that, the guide sets itself as the bot's interactions
  endpoint (`matrix.<domain>/discord/interactions/…`), which Discord checks
  it can reach from the internet: on a box Discord can't reach, there's no
  `/miscord`, and links go by DM instead.
- Or the owner sends everyone their link by DM, a second apart, from the
  server's settings in Miscord (**Moving from Discord**), which also posts in
  Discord that the server is moving.

The link's page (`matrix.<domain>/discord/join/…`) says what to do. Pasted
into Miscord's sign-in screen, it fills in this server, and with
`REGISTRATION=token` an invite code of their own (a one-use registration
token the guide gets from MAS's admin API, on MAS's internal port only, as
a client `setup.sh` gives it). Once they're in, or with the link pasted into
**Join a server**, it claims their Discord self: the roles their ghost had
are theirs, they're invited to the server and its role rooms, and the ghost
is linked to them (a `com.miscord.discord.member` state event in the space).
A link is theirs alone: once used, it's refused to anyone else.

**Moving from Discord** shows the owner how many of Discord's people have
moved, and who. When they're ready, it makes Discord's side read only:
@everyone may no longer send in any text channel (the bot, and so the owner,
still may, as may Miscord's webhooks), with a notice saying how to get your
link. Turned off, every channel's permissions go back as they were. The bot
needs Manage Permissions for that, which its invite link asks for now; a bot
added before has to be added again with the link.

## Other chat apps (WhatsApp, Signal, Telegram, Slack, texts)

`BRIDGES=whatsapp,signal` in `.env` (any of `whatsapp`, `signal`,
`telegram`, `slack` and `gmessages`), then `./setup.sh` again. Each is a mautrix bridge
(`BRIDGES_VERSION`), and each person signs in to their own account from
Miscord: Settings → Other chat apps, with a QR code scanned on their phone,
a phone number and its code, or a token, as the app asks. Their chats come in
as DMs and groups, and what they send from their phone shows as theirs
(double puppeting). Signing out there stops them coming.

- `gmessages` brings texts (SMS and RCS) from an Android phone: the person
  pairs it as Google Messages for web pairs, scanning the code Miscord shows
  with Google Messages on the phone (⋮ → Device pairing), or with their
  Google account. The phone stays the one sending: it has to be on and
  online.
- Telegram needs an API ID and hash of the box's own, from
  <https://my.telegram.org/apps>: `TELEGRAM_API_ID` and `TELEGRAM_API_HASH`.
- Bridged messages pass through the bridge, which can read them: someone
  signing in is trusting this box with that app's chats.
- Miscord finds the bridges in the client well-known
  (`com.miscord.bridges`), and signs in through each bridge's provisioning
  API at `https://matrix.MISCORD_DOMAIN/bridges/NAME/`, with the person's own
  access token, which the bridge checks with Synapse.
- Slack's sign-in by its web page isn't in Miscord yet; its token sign-in is.

## Bots by plugin (maubot)

Set `MAUBOT=true` in `.env`, run `./setup.sh`, then
`docker compose up -d --force-recreate`. maubot's page is at
`https://matrix.<your domain>/_matrix/maubot`: sign in as `admin` with
`MAUBOT_PASSWORD` from `data/secrets.env`. A bot takes three steps:

1. **An account:** `./manage.sh bot remindbot "Reminders"` makes it and prints
   its user ID, access token and device ID.
2. **A client:** on maubot's page, under Clients, add one with those three
   and the homeserver `http://synapse:8008`. With the device ID, the bot works
   in encrypted rooms too: the key signer (below) cross-signs it within five
   minutes of its first start.
3. **A plugin and an instance:** download a plugin's `.mbp` (they're listed
   at [plugins.mau.bot](https://plugins.mau.bot)), upload it under Plugins,
   then under Instances make one of it with your bot as its client.

Then invite the bot to a room (with auto-join on in its client, it accepts by
itself). Running `./manage.sh bot` again for the same bot ends its earlier
sessions and prints a new token, to paste into its client.

To offer a bot to everyone on the server, so Miscord lists it in a server's
settings under Bots, ready to add to channels:

```sh
./manage.sh offer remindbot "Reminders" "Reminds you of things, in the channel or privately" "!remind 1h stand up" 0
./manage.sh unoffer remindbot
```

That's its account name, its name in the list, what it does, how to use it,
and the power level it gets in the channels it's added to: 0 to chat, 50
for a bot that moderates or keeps settings in the room. The list is served
as it changes, from `data/caddy/public/bots.json`; hookshot is on it while
it's on.

## Going live (OBS)

Set `LIVE=true` in `.env`, run `./setup.sh`, then
`docker compose up -d --force-recreate`. In Miscord, a voice channel's menu
gives you a stream key for it. In OBS (30 or newer), under Settings → Stream,
pick the WHIP service and paste the server URL and the key as its bearer
token; then Start Streaming. The stream shows in the channel's call as your
screen, for everyone in it to watch, and stops when you stop streaming.

OBS's video goes through as OBS encoded it (set its encoder to H.264 or VP8,
and the bitrate the people watching can take), so the server does next to no
work, and it takes LiveKit's ports: there are none more to open. A key is
yours, for one channel, for anyone in that channel; getting a new one stops
the old one working. In an encrypted channel the stream isn't end-to-end
encrypted (the server sees it), and Miscord says so on it.

Turning one of these off (`HOOKSHOT=false`, `MAUBOT=false`, `LIVE=false`, `DISCORD=false`, or
an empty `DRAUPNIR_MANAGER`) and running `./setup.sh` stops it; its data stays
for turning it on again.

## Anonymous polls

On unless `POLLS=false` in `.env`. Miscord's polls are Matrix's own, and in
an ordinary one each vote is an event in the room: anyone in it can see who
voted for what. An anonymous poll's votes go to a small service here
instead, which shows the room only the totals, and each person their own
vote. It keeps who voted, in `data/polls/polls.db`, only so people can change
their vote. People on other servers in the room can vote too. Other apps show an
anonymous poll as text, its question and answers and that it's voted on in
Miscord, so nobody votes into the room by mistake.

## AutoMod

On unless `AUTOMOD=false` in `.env`. A server's admins write its rules in
Miscord, under the server's settings, AutoMod and join gate: blocked words
and phrases, links (but to the domains allowed), invites to elsewhere, and
mass mentions, each deleting the message, warning its sender or telling a
moderators' channel; and a join gate, where newcomers agree to the server's
rules (and maybe wait a while) before they can post. The rules are kept in
the server itself. `@automod` enforces them: it's offered under the server's
Bots, and AutoMod's settings add it to the whole server as moderator.

Moderators are left alone. In encrypted channels it can't read messages, so
there only the join gate applies.

## Workflows

On unless `WORKFLOWS=false` in `.env`. A server's admins make them in
Miscord, under the server's settings, Workflows, as Discord's: when someone
joins the server, post a welcome in a channel; every day or every week at a
time, post something; or put a form in a channel (a message with a button
that opens it) and post each answer in another, such as a moderators'
channel. The workflows are kept in the server itself. `@workflows` runs them:
it's offered under the server's Bots, and the Workflows settings add it to
the whole server.

It reads a form's answers as replies, so forms need a channel that isn't
encrypted; posting works in any channel.

Live alerts post when a Twitch or YouTube channel goes live, once a stream.
They need keys of the server admin's own, which neither Miscord nor the box
comes with: a Twitch application's client ID and secret
(dev.twitch.tv/console) and a YouTube Data API key (console.cloud.google.com).
An admin gives them in the Workflows settings, under Live alert keys; Miscord
sends them to the bot alone at `https://matrix.MISCORD_DOMAIN/workflows/keys`
with an OpenID token, the bot checks that person may change the server's
workflows, and keeps them in its own account data, not in the server, where
members could read them. Twitch is asked once a minute; YouTube every five
minutes, at two or three of the key's 10,000 daily units a channel.

## Call links

On unless `CALL_LINKS=false` in `.env`. In Miscord, a voice channel's menu
makes a link anyone can join its call from, in a browser and without an
account: they pick a name and come in as a guest, with their microphone and
camera. A link lasts a day; whoever made it can end it sooner. Guests can't
take part in end-to-end encrypted calls, so links are only for channels that
aren't encrypted.

## Invite links

On unless `INVITE_LINKS=false` in `.env`. In Miscord, **Invite people** makes
a link to a server, as Discord's: `https://matrix.MISCORD_DOMAIN/invite/Ab3dEf9h`,
running out after 30 minutes to 30 days or never, after 1 to 100 uses or none.
Anyone the server lets invite people can make one, and the server's settings
list the links still going, for ending them.

- **Someone with an account**, here or on another Matrix server, pastes the
  link into **+** → **Join a server** and is in.
- **Someone without one** pastes it into Miscord's sign-in screen: it picks
  this server and carries an invite code of its own, so they sign up even
  with `REGISTRATION=token`, without asking you for a code, and land in the
  server. With `SIGNUP=true` the link's page also offers the web sign-up form,
  the code filled in.
- **Opening the link in a browser** shows the server, who invited them, and
  those steps.

A link's code makes at most `INVITE_SIGNUPS_PER_LINK` accounts (25), for at
most a month, whatever the link is set to, so a link posted somewhere public
can't fill the server with accounts; ending the link ends its code. Set it to
0 for links that let people in but sign nobody up. With `REGISTRATION=closed`
links sign nobody up either.

The links are made by a bot, **Invite links** (`@_miscord_invites`). Miscord
lets it into a server when its first link is made, able to invite people, and
it invites whoever uses a link to a server not open to all. Its links are
kept in `data/invites`.

## Signing up with an invite

With `SIGNUP=true` in `.env` (and `REGISTRATION=token`), `https://MISCORD_DOMAIN/`
is a front page in Miscord's look, with downloads for every platform and a
form where people with an invite code make their account. The codes are the
registration tokens you already hand out:

```sh
./manage.sh issue-user-registration-token                  # one account
./manage.sh issue-user-registration-token --usage-limit 20 # twenty
```

Send people `https://MISCORD_DOMAIN/signup?code=THE-CODE` and the code is
filled in for them. With invite links on too, a link opened in a browser
lands on the site's page for it: the server, the download for the visitor's
device, making an account with the link's own code, and how to join.
`/changelog` is every release's notes. Each account made takes a use off its code (by lowering
its usage limit, as MAS counts only sign-ups through its own pages).

Bots are kept out by the codes themselves, a moment's proof-of-work in the
browser (ALTCHA, self-hosted: no third party sees your visitors), a form
field people never see, limits per address, and AI crawlers turned away by
name. `SIGNUP_RULES_URL` links your server's rules from the form. The page
itself is in `signup/`.

The site can have a domain of its own while accounts and Matrix stay on
`MISCORD_DOMAIN`: set `SITE_DOMAIN=miscordim.com` (pointed at this host), and
visiting `MISCORD_DOMAIN` goes to the site, its `.well-known` still answering
for Matrix. `REDIRECT_DOMAINS` (comma-separated) lists other domains you own that send visitors
there too, each needing its DNS pointed here for its certificate.

## Calendar feeds

On unless `CALENDAR=false` in `.env`. In Miscord, a server's Events have a
**Subscribe in your calendar** button that gives each person a private link
to that server's events: one tap adds it to Google Calendar, or any calendar
app subscribes to it from the link (Apple Calendar, Outlook, Thunderbird).
New events, changes, repeats and cancellations reach their calendar by
themselves, as their app checks the link again (Google every few hours).

The link stands for one person and one server: it stops working when they
leave the server, and "New link" ends the old one. Upcoming, across every
server, has the same button with two more: **Every server's events** (servers
joined later too) and **Just what I'm going to**, the events they've said
they're going to or interested in, read from their answers. The service reads the
events through Synapse's admin API, with an hour's token MAS issues it for
an account of its own, `miscord-calendar`; it's in `calendar/`.

## Problem reports (GlitchTip)

Off unless `GLITCHTIP=true` in `.env`. Miscord can send a problem report when
something goes wrong, if the person chooses to (Settings → About, Problem reports); a
build sends them to the collector it was built with (`PROBLEMS_DSN`, Sentry's
protocol). With this on, the box runs GlitchTip at `problems.<domain>` (which
needs DNS pointed here) to be that collector: one container, its worker
inside, its database in the box's Postgres, and nobody can sign up to it.

    ./manage.sh glitchtip-admin

makes its admin. Signed in there, make an organization and a project; the
project's DSN is what a build of Miscord is given as `PROBLEMS_DSN`. Reports
are kept `GLITCHTIP_KEEP_DAYS` (90). Mail (its alerts) goes out as MAS's does,
through the SMTP settings, or to its log without them.

## Limits

`MAX_UPLOAD` is the biggest file people can send; Miscord reads it from the
server and says it as the server's. `STREAM_MAX` (empty: none) is the sharpest
stream Miscord offers people here, as `1080p60` or `720p30`: sharper choices
show greyed, beside "This server streams up to…". It isn't enforced by LiveKit,
only offered.

## Calls from strict networks (TURN)

Calls go straight to LiveKit's media ports, UDP 7882 or else TCP 7881. Some
networks (hotels, offices, some mobile carriers) let nothing out but HTTPS,
and there calls never connect. With `TURN=true` (the
default) LiveKit's TURN server takes over for those callers, over TLS on port
443: Caddy (built with caddy-l4) hands connections for `turn.example.org` to
it and everything else to the sites as before, so there's no port more to
open, and it looks like any other HTTPS to the network. Callers whose own
ports work never touch it. Relays only reach LiveKit itself, so it's no open
relay for anyone else.

It needs `HTTPS_PORT=443`, as LiveKit always tells clients port 443,
`turn.example.org` in DNS, and `ACME_EMAIL`. The certificate for
`turn.example.org` comes from ZeroSSL, not Let's Encrypt (the other names
stay with Let's Encrypt). Apps check TURN's certificate inside WebRTC, which
on Linux and Android trusts only a list of roots built into it, and that
list has no Let's Encrypt root. It does have Sectigo's, which ZeroSSL's
certificates chain to. ZeroSSL is free and works over ACME too, and Caddy
sets up its account with your email.

## Bots in encrypted rooms

Element, and Miscord with "only verified sessions" on, send a room's keys only
to sessions their owners have verified. A bot whose session isn't verified
can't read what they send, even though it's in the room. The WhatsApp,
Signal, Telegram and Slack bridges verify themselves (`self_sign`). For the
bots that can't, hookshot, the Discord bridge and maubot's, the key signer
(`keysigner/`) does it for them: every five minutes it gives each one
cross-signing keys if it has none and signs any session it hasn't yet. It
starts with any of them on. The keys it makes stay in
`data/keysigner/keys.json`; keep that file with your backups. A bot whose
cross-signing keys were made somewhere else is left alone (the log says so).

## Running it

- **Changing settings:** edit `.env`, run `./setup.sh` again, then
  `docker compose up -d --force-recreate` (the services read their
  configuration only when they start).
- **Updating the box:** `git pull`, then `./setup.sh` and
  `docker compose up -d --build --force-recreate`. Your `.env` and `data/`
  are yours and stay as they are; new settings take their defaults until you
  add them (`.env.example` has them all).
- **Updating the services:** change the image versions in `.env`, then
  `docker compose pull --ignore-buildable` and `docker compose up -d --build`
  (Synapse's image is built here, from `SYNAPSE_IMAGE` with Draupnir's module
  added).
- **Backups:** `data/` holds the configuration, secrets, signing keys and
  uploaded media. The database is in Docker's `miscord_postgres` volume:
  `docker compose exec postgres pg_dumpall -U postgres > backup.sql`. Losing
  `data/synapse/signing.key` or `data/mas/secrets.yaml` signs everyone out and
  confuses other servers, so keep them with the backups.
- **Admin commands:** `./manage.sh --help` lists them all (passwords, locking
  accounts, admin rights). `./manage.sh bot NAME` makes an account for a bot
  of your own and prints its access token, its rate limit lifted.

## Trying it on one machine

Set `MISCORD_DOMAIN=miscord.test`, `TLS=internal`, and ports that are free (for
example `HTTP_PORT=8080`, `HTTPS_PORT=8443`, and `LIVEKIT_NODE_IP=127.0.0.1`).
`./smoke.sh` reaches it without DNS. A phone or the app needs the six names in
its hosts file and Caddy's root certificate trusted (`./smoke.sh` saves it to
`data/caddy-root.crt`). Pushes go out only to servers whose certificates
Synapse trusts, so test push on a real domain. TURN too: apps won't trust
Caddy's own certificate for it (`./smoke.sh` still checks it answers).
