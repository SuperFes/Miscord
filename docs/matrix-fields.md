# What Miscord stores in Matrix

Miscord tries to be a good neighbour to other Matrix clients. Where the spec
has a field, we use it. Where a proposal (MSC) names one, we write its
unstable key and also read the stable `m.*` key, so other clients following
the same proposal see the same thing, and nothing changes for anyone when it
lands. Only what's unique to Miscord uses our own `com.miscord.*` namespace,
as the spec asks of anything it doesn't define.

If you're writing a client and want to read or write any of this, go ahead.
Fields under `com.miscord.*` are described below so you can.

## Profile fields

Extended profile fields ([MSC4133], in the spec since 1.16).

| What | We write | We also read | Format |
|---|---|---|---|
| Time zone | `m.tz` | | IANA name, `"Europe/Berlin"` (spec) |
| Pronouns | `io.fsky.nyx.pronouns` | `m.pronouns` | `[{"language": "en", "summary": "they/them"}]` ([MSC4247]) |
| Bio | `gay.fomx.biography` | `m.biography` | `{"m.text": [{"body": "…"}]}`; an HTML entry is read too ([MSC4440]) |
| Banner | `chat.commet.profile_banner` | `m.banner_url` | `mxc://` URI ([MSC4427]) |
| Status | `org.matrix.msc4426.status` | `m.status` | `{"emoji": "🎮", "text": "raiding"}` ([MSC4426]); Miscord adds `com.miscord.expires_ts` (ms since the epoch) for a status that clears itself, hides it once past, and deletes the field when our own runs out |
| Name colour | `eu.she-a.color` | `m.color_preference` | `{"on_dark": "#ffd866", "on_light": "#8a6100"}`: a light colour for dark themes, a dark one for light; either may be missing, and `#rgb` is read too ([MSC4522]). A role's colour in a server comes first |
| Accent colour | `com.miscord.accent_color` | | `"#rrggbb"`; tints the profile card and wherever the user's flair shows |
| Profile theme | `com.miscord.profile_theme` | | `["#rrggbb", "#rrggbb"]`: the card's gradient, top then bottom; exactly two |
| Avatar decoration | `com.miscord.avatar_decoration` | | The id of a frame from Miscord's set: `aurora`, `neon`, `orbit`, `sparkles`, `bubbles`, `halo`, `crown`. Unknown ids draw nothing |
| Server tag | `com.miscord.server_tag` | | The server tag worn beside the name: `{"server": "!space:example.org", "text": "NERD", "badge": "code", "colors": ["#5865f2", "#eb459e"]}`, a copy of the server's (see Servers) |
| Nameplate | `com.miscord.nameplate` | | The id of a picture from Miscord's set, drawn behind the name in member lists in the profile's colours: `glow`, `tide`, `stars`, `petals`, `lights`, `embers`, `circuit`, `skyline`. Unknown ids draw nothing |
| Profile effect | `com.miscord.profile_effect` | | The id of an effect from Miscord's set, played across the profile card in the profile's colours when it opens and on hover: `snowfall`, `embers`, `hearts`, `confetti`, `starlight`, `petals`, `fireflies`. Unknown ids draw nothing |

A name colour for one server alone goes in the user's `m.room.member`
event in the server's space and each of its channels, under the same key
and in the same format, as MSC4522 describes for per-room colours. It
comes before the profile's colour there. Homeservers drop it from those
events when the user's name or avatar changes, so Miscord also keeps it in
account data (below) and puts it back.

A server profile (a nickname, avatar, bio and banner for one server) goes
in the user's `m.room.member` event in the server's space and each of its
channels. The nickname and avatar are the spec's own per-room
`displayname` and `avatar_url`, so every client shows them. The bio and
banner sit beside them as `com.miscord.server_profile`:
`{"bio": "…", "banner_url": "mxc://…"}`, either optional, read from the
space's member event over the profile's. Homeservers rewrite member events
with the profile's name and avatar when those change, so Miscord keeps
server profiles in account data too (below) and puts them back.

Miscord 0.5 and earlier wrote pronouns, bio and banner as
`com.miscord.pronouns`, `com.miscord.bio` and `com.miscord.banner` (plain
strings). Those are still read, and moved to the keys above the next time
their owner opens Miscord.

## Servers

A Miscord server is a Matrix space; channels are its child rooms and
categories are subspaces, all with the spec's `m.space.child` and
`m.space.parent`.

| What | Event | Format |
|---|---|---|
| Banner | `page.codeberg.everypizza.room.banner` (state, `""`); `m.room.banner` is read first | `{"url": "mxc://…", "info": {"mimetype": "image/png"}}` ([MSC4221]); empty content for none |
| Accent colour | `com.miscord.server` (state, `""`) | `{"accent_color": "#rrggbb"}` |
| Server tag | `com.miscord.server` (state, `""`), beside the accent colour | `{"tag": {"text": "NERD", "badge": "code", "colors": ["#5865f2", "#eb459e"]}}`: one to four letters or digits; a badge from Miscord's set (`star`, `heart`, `flame`, `bolt`, `leaf`, `moon`, `gem`, `paw`, `music`, `game`, `code`, `rocket`), optional; two colours start to end, optional |
| Welcome channel | `com.miscord.server` (state, `""`), beside the accent colour | `{"welcome_channel": "!room:example.org"}`: the channel newcomers land in, joined for them when they join the server even if it isn't `suggested` |
| Default notifications | `com.miscord.server` (state, `""`), beside the accent colour | `{"default_notifications": "all" \| "mentions"}`: what the server's channels notify members for until they choose a level for the server themselves; Miscord gives channels without a push rule of their own that level as they're joined |
| Roles | `com.miscord.roles` (state, `""`, in the space) | See below |
| Channel symbol | `com.miscord.symbol`, beside `via`, `order` and `suggested` in the server's or category's `m.space.child` link to the channel | `"announcement"`: a symbol shown in place of `#` or the speaker, by name (lowercase letters, digits and `_`, at most 32); Miscords that don't know a name show the channel's own glyph. Kept in the link, which sliding sync and `/hierarchy` both bring, so members see it in channels they haven't joined. Without one, a channel @everyone may not post in shows `announcement` |
| Joined by newcomers | The spec's `suggested` in the `m.space.child` link | Miscord joins newcomers to a server's suggested channels, and the welcome channel; a channel's settings turn it off |
| Slow mode | `com.miscord.channel` (state, `""`, in a channel) | `{"slow_mode": 30}`: seconds between each member's messages, at most 21600. Matrix can't enforce it; Miscord holds back its own users' messages, unless they may delete others' messages or change the channel's settings |
| Call quality | `com.miscord.channel` (state, `""`, in a voice channel); `com.miscord.server` (state, `""`, in the server's space) | `{"voice_kbps": 96, "stream_kbps": 10000}` in the channel: what every Miscord in its calls sends the microphone at (absent for WebRTC's own), and the most a shared screen is sent at, whatever its sharer picks in Go Live (absent for no limit). `{"max_voice_kbps": 96, "max_stream_kbps": 6000}` in the server: the most its channels may be set to, and the most a screen is sent at where the channel doesn't say, as it's the server's bandwidth. Whole numbers, as room events can't hold fractions. Element sends at its own |
| Voice channel status | `com.miscord.voice_status` (state, `""`, in a voice channel) | `{"status": "ranked grind"}`: what the channel's for right now, one line, up to 500 characters; `{}` for none. Shown only while someone's in its call, and the first Miscord to start a call after everyone left clears the last one's. Sent at the level of a call membership (`org.matrix.msc3401.call.member`): Miscord's voice channels set both to 0, roles move both with Connect, and one of us who may change an older channel's permissions sets it on joining |
| Channel overrides | `com.miscord.overrides` (state, `""`, in a channel) | `{"overrides": [{"role_id": "…", "allow": "SEND_MESSAGES", "deny": "ADD_REACTIONS \| CONNECT_VOICE"}]}` |
| Role room | Room type `com.miscord.role` | A hidden room whose members hold the role |

A deleted server, category or channel can't be deleted in Matrix, so
Miscord closes it: `m.room.join_rules` becomes `invite`, its address and
directory listing go, everyone the deleter outranks is kicked with a
reason ("Heirloom was deleted"), and the deleter leaves. Handing a server
on sets the new owner to power level 100 in the space and every category,
channel and role room; stepping down drops the old owner to what their
roles give them.

Older Miscords kept the banner in `com.miscord.server` as `"banner"`; it's
still read, and dropped from there when the banner next changes.

A member wears a server's tag with the `com.miscord.server_tag` profile
field (above). It holds a copy of the tag so people outside the server
can see it. People in the server see the tag as the server has it now,
and none on someone who has left or after the server removes its tag.
Miscord copies the tag again, or takes it off, each time its wearer opens
it.

### Roles

```json
{
  "roles": [
    {
      "id": "everyone",
      "name": "@everyone",
      "color": null,
      "position": 0,
      "permissions": "SEND_MESSAGES | ADD_REACTIONS | CONNECT_VOICE | INVITE"
    },
    {
      "id": "mods",
      "name": "Moderators",
      "color": "#3ba55d",
      "position": 2,
      "permissions": "MANAGE_MESSAGES | KICK",
      "room": "!roleroom:example.org",
      "mentionable": true
    }
  ],
  "members": { "@sam:example.org": ["mods"] },
  "timeouts": { "@loud:example.org": { "until": 1764500000000, "reason": "shouting" } }
}
```

`timeouts` (empty when missing) holds who's timed out, until when (ms
since the epoch) and why. While it lasts, their level is -1 in the server
and every channel, below every threshold, so they can read but not post,
react or join a call. Once it's over, any Miscord that may change the roles
removes it and gives their level back.

`mentionable` (false when missing) lets anyone `@mention` the role;
otherwise only those who may mention `@room` can. Matrix has no role
mentions, so a mention of one lists the role's members in `m.mentions`
(below), which every client notifies.

Permissions are any of `SEND_MESSAGES`, `ADD_REACTIONS`, `CONNECT_VOICE`,
`MANAGE_MESSAGES`, `MANAGE_CHANNELS`, `MENTION_EVERYONE`, `INVITE`, `KICK`,
`BAN`, `MANAGE_ROLES`, `ADMINISTRATOR` and `PRIORITY_SPEAKER`, joined with
`|`.

`PRIORITY_SPEAKER` has no power level behind it. Miscord turns everyone
else in a call down while someone with it talks, on each listener's side.
`ADMINISTRATOR` doesn't bring it, and it means nothing on `@everyone`.

Roles are a layer on top of power levels, never a replacement: an admin's
Miscord compiles them into each room's `m.room.power_levels`, so every client
sees ordinary power levels and every server enforces them. A private channel
or category is restricted (`m.room.join_rules`, `restricted`) to the role
rooms of the roles it's open to, which every client and server understands.

### Events

A server's scheduled events follow [MSC4569] (calendars, unstable): each is a
JSCalendar 2.0 event as state in the server's space.

| Type | Where | Format |
|---|---|---|
| `de.connect2x.msc4569.jscalendar.event` | State of the server's space, key the event's `uid` | JSCalendar: `title`, `description`, `start` (local, `2026-12-12T20:00:00`) in `timeZone` (IANA), `duration` (`PT3H`), `status` (`confirmed`, `cancelled`), `sequence`, `updated`; a place as `locations` (`{"place": {"name": "…"}}`) or `virtualLocations` (a voice channel as `matrix:roomid/…?action=join`, or a link). Miscord adds `com.miscord.event`: `{"channel": "!voice:…", "cover": "mxc://…", "announcement": {"room_id", "event_id"}}`. Cancelling sets `status`; whoever may send this state (Manage events) makes and changes them |
| `de.connect2x.msc4569.jscalendar.patch` | A message in the server's space, relating (`rel_type` the same type) to the event's state event | `{"sequence": n, "de.connect2x.msc4569.jscalendar.patch": {"participants/@me:x/participationStatus": "accepted"}}`: `accepted` is going, `tentative` interested, `declined` neither; only a sender's own path counts, their latest wins. Members may send it (power level 0 in the space) |
| `com.miscord.server_event` | In an `m.room.message` in a channel | `{"server": "!space:…", "id": "uid"}`: the message announces that event; its `body` says what, when and where for every app, and Miscord draws it as the event's card |

Roles that may manage events carry `"manage_events": true` beside their
permissions in `com.miscord.roles`, rather than a flag in them, which
Miscords from before it would refuse to read.

### AutoMod and the join gate

| Type | Where | Format |
|---|---|---|
| `com.miscord.automod` | State of the server's space, key `""` | `{"enabled": true, "rules": [{"name", "kind": "words" \| "patterns" \| "links" \| "invites" \| "mentions", "words": [..], "patterns": [..], "allow": [domains], "max": 5, "action": "block" \| "warn" \| "alert", "enabled": true}], "alert_room": "!mods:example.org"}`, read by the box's AutoMod bot |
| `com.miscord.join_gate` | State of the server's space, key `""` | `{"enabled": true, "rules": "Markdown", "wait_minutes": 10, "version": 2}`; `{}` when it's off. The version goes up as the rules change |
| `com.miscord.agreed` | In a member's own `m.room.member` content in the server's space | The join gate version they agreed to |

### Workflows

| Type | Where | Format |
|---|---|---|
| `com.miscord.workflows` | State of the server's space, key `""` | `{"workflows": [{"id", "name", "enabled": true, "when": {...}, "then": {"type": "post", "room": "!channel", "text": "Welcome, {user}!"}}]}`, at most 50, read and run by the box's Workflows bot. `when` is `{"type": "join"}` (someone joins the server); `{"type": "schedule", "every": "day" \| "week", "weekday": 0, "time": "09:00", "tz": "Europe/Berlin"}` (`weekday` 0 for Monday); or `{"type": "form", "room": "!channel", "text", "button", "title", "fields": [{"id", "label", "style": "short" \| "paragraph", "required": true}]}`, posted as a bot prompt (below) whose answers set it off. In the text, `{user}` is who joined or answered and `{answers}` a form's answers |
| `com.miscord.workflows.kept` | The Workflows bot's own account data | When each schedule last ran, and which message is each form's, so a restart neither repeats nor misses them |

## Account data

Per-user settings that only Miscord uses, kept in the account so every
Miscord device agrees.

| Type | Format |
|---|---|
| `com.miscord.presence` | `{"status": "online" \| "idle" \| "busy" \| "invisible"}`: the status chosen in the user menu; `busy` (Do Not Disturb) silences notifications on every device and is sent as MSC3026's `org.matrix.msc3026.busy` presence where the homeserver accepts it |
| `com.miscord.server_notify` | `{"levels": {"!space:example.org": "all" \| "mentions" \| "mute"}}`: the level chosen for a whole server; push rules are per room, so channels joined later without a rule of their own are given it |
| `com.miscord.server_name_colors` | `{"servers": {"!space:example.org": {"on_dark": "#ffd866", "on_light": "#8a6100"}}}`: the name colour picked for each server, to put back in the user's memberships when the homeserver drops it |
| `com.miscord.server_profiles` | `{"servers": {"!space:example.org": {"name": "Captain", "avatar_url": "mxc://…", "bio": "…", "banner_url": "mxc://…"}}}`: the profile set for each server, any part optional, to put back in the user's memberships when the homeserver rewrites them |
| `com.miscord.soundboard` | `{"clips": [{"id": "k3v9…", "name": "Bonk", "emoji": "🔨", "url": "mxc://…", "duration_ms": 1200}], "entrance": "k3v9…"}`: soundboard sounds of our own, each uploaded as a mono 16-bit WAV at 48 kHz, 5.2 seconds at most, 30 at most; and the entrance sound played as we join a call, one of those `id`s or the name of one of Miscord's (`air-horn`) |
| `com.miscord.closed_dms` | `{"rooms": {"!room:example.org": 1764400000000}}`: closed DMs, each with the newest message's timestamp (ms) when it was closed; a newer message reopens it |
| `com.miscord.agreements` | `{"!space:example.org": 2}`: the join gate versions we agreed to, per server, to put `com.miscord.agreed` back in our membership when the homeserver rewrites it |
| `com.miscord.saved` | `{"saved": [{"room_id": "!room:example.org", "event_id": "$event", "saved_at": 1764400000000, "remind_at": 1764403600000}]}`: messages saved for later, `remind_at` (ms) while a reminder is set; only where each message is, never what it says. MSC2437's per-room `m.tagged_events` was passed over: per-room data can't be listed across rooms the device hasn't synced |

## Messages

| What | Where | Format |
|---|---|---|
| Role mention | The HTML body, and `m.mentions` | `<span data-miscord-role="!roleroom:example.org" data-mx-color="#3ba55d">@Moderators</span>`: the role's ID and colour; other clients show coloured `@Moderators`, Miscord a pill. The plain body has `@Moderators`, and `m.mentions.user_ids` the role's members |
| Forwarded message | `org.matrix.msc2723.forward_info` in the content ([MSC2723]); `m.forwarded`, its first draft's name, read too | `{"sender": "@mira:example.org", "room_id": "!room:example.org", "event_id": "$event", "origin_server_ts": 1764400000000}`: where it first came from, kept when a forward is forwarded. The content is the message's latest edit, without `m.relates_to`, its mentions (`m.mentions` is `{}`) or bundled previews |
| Poll's end time | `com.miscord.poll_ends` in an `org.matrix.msc3381.poll.start`'s content ([MSC3381]) | Milliseconds since the epoch. Its maker schedules the poll's `org.matrix.msc3381.poll.end` for then as a delayed event ([MSC4140]); other clients see it end when that arrives |
| Favourite GIFs | `com.miscord.favourite_gifs` account data | `{"gifs": [{url, link, width, height, title, sticker, added_at}]}`, newest first, at most 100: the same links a GIF message carries in `com.miscord.gif`, only ones whose file is a GIF host's |
| Anonymous poll | `com.miscord.anonymous` in an `m.room.message` | `{"counter": "https://matrix.example.org/polls"}`: where its votes go instead of the room (Miscord's server in a box has a counter, found in the client well-known as `com.miscord.polls`). The message is `m.text` with the question, the answers and "Vote in Miscord" as its body, and carries a poll start's content (`org.matrix.msc3381.poll.start`) beside it for Miscord to draw. Not a poll event, as other clients would let people vote into the room, for all to see and nobody to count |
| Silent message | `com.miscord.silent` in an `m.room.message`'s content | `true`: sent with `@silent` first (taken off) or "Send silently". Miscord doesn't notify of it, though a mention in it still goes to the inbox; other clients notify as usual |
| Super reaction | `com.miscord.super` in an `m.reaction`'s content, beside `m.relates_to` | `true`. Every client counts it as the ordinary reaction it is; Miscord bursts the emoji on screen as it arrives and gives the reaction a sparkle |
| Bot buttons, menus and forms | `org.matrix.msc4139.prompts` in a bot's message ([MSC4139]); `m.prompts` read too | MSC4139's prompts, with Miscord's additions on each prompt for what Discord's components have: `com.miscord.style` on a `preset` (`primary`, `secondary`, `success`, `danger`), `com.miscord.url` making it a link that opens instead of answering, `com.miscord.placeholder` on an `input`, and two kinds, `com.miscord.select` (a menu) and `com.miscord.form` (a form, as Discord's modals). Answers are as MSC4139's, in an `m.room.message`. See [bot-prompts.md](bot-prompts.md) |

## Also from the spec and proposals

- Custom emoji and stickers: `m.room.image_pack`, `m.image_pack` and
  `m.image_pack.rooms` ([MSC2545]), and their older `im.ponies.*` names,
  read and written.
- Calls in voice channels: `org.matrix.msc3401.call.member` ([MSC3401]),
  as Element Call uses, with a delayed leave ([MSC4140]) where the
  homeserver has them. Where it doesn't (matrix.org), `expires` is 15
  minutes from a fixed `created_ts`, stretched every 5 while in the call,
  so a crashed client's membership runs out soon after. In encrypted rooms
  each member's media key goes to the others as an encrypted to-device
  `io.element.call.encryption_keys` (`keys` and the newer `media_key`, both
  `{index, key}`), and a new one, at the next index of 256, whenever
  someone leaves, used 5 seconds after it's sent, as Element Call does.
- Soundboards: Miscord's call memberships carry
  `"com.miscord.soundboard_track": true`, saying it plays soundboard clips
  sent on an audio track of their own (LiveKit source `unknown`, named
  `soundboard`), which each listener can turn off. Clips go that way only
  when every other membership in the call says so; otherwise (Element Call
  plays only microphones and screens' sound) they're mixed into the
  microphone, as before.
- Raised hands and reactions in calls, as Element Call sends them, so
  they show in both: a hand is an `m.reaction` annotating the sender's
  current `call.member` event with `🖐`, lowered by redacting it, and
  counted only while that membership is still theirs (a hand raised
  before we joined is found through `/relations`). A reaction is an
  `io.element.call.reaction` referencing the same, with `emoji` and Element
  Call's `name` for it (`clapping`), shown for 3 seconds, one at a time
  from each. Both are ordinary timeline events, encrypted where the room
  is. A client without `delayed_events` sends its membership again every
  5 minutes, so Miscord raises its hand again on the new one.
- Messages sent later: ordinary `m.room.message` events (encrypted where
  the room is) scheduled as delayed events ([MSC4140]), listed back from
  the homeserver's `delayed_events`, so every device sees the same list.
  A homeserver without them keeps nothing: the device holds them in
  `scheduled.json` in its data folder and sends them when due.
- Voice messages: `m.audio` with `org.matrix.msc3245.voice` and
  `org.matrix.msc1767.audio` (`duration` in milliseconds and a `waveform`
  of 0 to 1024 values) ([MSC3245]), Ogg Opus, as Element sends them.
- The note to self: an encrypted room named "Note to self" with only us
  in it, listed in `m.direct` under our own user ID, so other clients show
  it among DMs. Miscord finds it by that entry and makes it the first time.
- Who's speaking in calls we're not in, as Discord's sidebar shows, comes
  from LiveKit. Miscord connects to the call's LiveKit room as
  `@user:server:DEVICE~listening`, with a token from the JWT service and
  no `call.member` membership. It publishes nothing, and it subscribes to
  each microphone with the track turned off, since LiveKit only gauges
  loudness for subscribers; so no media reaches it, and it holds no keys
  for an encrypted call. Miscord leaves `~listening` participants out of
  a call's list, and Element Call only lists participants that have a
  membership.
- Ringing in DMs: starting a call where nobody's in it sends
  `org.matrix.msc4075.rtc.notification` ([MSC4075]) with
  `notification_type: "ring"`, a reference to our membership event,
  `sender_ts` and a 30-second `lifetime`, and the older
  `org.matrix.msc4075.call.notify` (`notify_type: "ring"`), as Element
  Call sends both; both ring us. Declining sends
  `org.matrix.msc4310.rtc.decline` ([MSC4310]) referencing the ring.
- Room creators' power ([MSC4289]) is honoured when working out who's an
  owner.
- Blurhashes of pictures and video posters we send:
  `xyz.amorgan.blurhash` in `info` ([MSC2448]), as matrix-sdk writes it.
- Link previews in messages: `com.beeper.linkpreviews` ([MSC4095]), read
  from the message or its latest edit; `[]` means the sender took them off,
  which Miscord's "Remove embeds" writes in an edit. Miscord bundles its own
  (`matched_url` and the `og:` fields) where link previews are allowed.
- Message formatting: the `org.matrix.custom.html` body is what's drawn
  whenever a message has one, the plain body only when it doesn't. The
  spec's tags are all shown, with `data-mx-color` / `data-mx-bg-color`
  (and `<font color>`) as colours and `data-mx-spoiler` as a spoiler
  hidden until tapped; messages we send are Markdown turned into that HTML.
  As on Discord, `||text||` is sent as a `data-mx-spoiler` span, its plain
  body saying `[Spoiler]` (the spec's fallback, without uploading the text
  for the link), and `__text__` as `<u>`.
- Link previews per room: `org.matrix.room.preview_urls` as Element uses
  it, `{"disable": true}`. As room state (`""`) it's the admins' choice for
  everyone; as room account data it's one person's, which comes first.
  Going back to the default writes `{}`, since account data can't be
  removed.

[MSC2448]: https://github.com/matrix-org/matrix-spec-proposals/pull/2448
[MSC2545]: https://github.com/matrix-org/matrix-spec-proposals/pull/2545
[MSC3401]: https://github.com/matrix-org/matrix-spec-proposals/pull/3401
[MSC4140]: https://github.com/matrix-org/matrix-spec-proposals/pull/4140
[MSC3245]: https://github.com/matrix-org/matrix-spec-proposals/pull/3245
[MSC4075]: https://github.com/matrix-org/matrix-spec-proposals/pull/4075
[MSC4310]: https://github.com/matrix-org/matrix-spec-proposals/pull/4310
[MSC4095]: https://github.com/matrix-org/matrix-spec-proposals/pull/4095
[MSC4133]: https://github.com/matrix-org/matrix-spec-proposals/pull/4133
[MSC4221]: https://github.com/matrix-org/matrix-spec-proposals/pull/4221
[MSC4569]: https://github.com/matrix-org/matrix-spec-proposals/pull/4569
[MSC4247]: https://github.com/matrix-org/matrix-spec-proposals/pull/4247
[MSC4289]: https://github.com/matrix-org/matrix-spec-proposals/pull/4289
[MSC4426]: https://github.com/matrix-org/matrix-spec-proposals/pull/4426
[MSC4427]: https://github.com/matrix-org/matrix-spec-proposals/pull/4427
[MSC4440]: https://github.com/matrix-org/matrix-spec-proposals/pull/4440
[MSC4522]: https://github.com/matrix-org/matrix-spec-proposals/pull/4522
[MSC2723]: https://github.com/matrix-org/matrix-spec-proposals/pull/2723
[MSC3381]: https://github.com/matrix-org/matrix-spec-proposals/pull/3381
[MSC4139]: https://github.com/matrix-org/matrix-spec-proposals/pull/4139
