# Miscord's desktop API

Miscord running on your computer can be controlled by your own programs
there: desktop shortcuts, a Stream Deck, scripts, home automation. They can
mute and deafen, push to talk, leave the call, set your status and what
you're playing, and open rooms or start calls. They can also read unread
counts and whether you're in a call, and hear events as they happen.

They never get messages. Messages, rooms and bots already have Matrix's own
API on your homeserver; this API is only for what's on this computer.

It's on by default, on Linux and Windows. You can turn it off in Settings →
Desktop. It only answers programs running as you on this computer: on Linux
that's the session bus, and on Windows a pipe only you (and the system) can
open, never from another computer.

Anyone may build on it. The names below are stable. Anything new is added
beside them, and a change that breaks something would get a new interface
(`Api2`).

## miscord-ctl

The easiest way in. `miscord-ctl` comes with Miscord:

- **AppImage:** run it through the AppImage, `Miscord-x86_64.AppImage ctl mute`.
- **Windows:** `miscord-ctl.exe` sits beside `miscord.exe`.

```
miscord-ctl mute [on|off|toggle]     mute (on if not said); also unmute
miscord-ctl deafen [on|off|toggle]   deafen (on if not said); also undeafen
miscord-ctl talk on|off              push-to-talk: on while held, off when let go
miscord-ctl leave                    leave the call
miscord-ctl status [STATUS]          say, or set: online, idle, dnd, invisible
miscord-ctl playing NAME [DETAILS]   show NAME as what you're playing
miscord-ctl playing --stop
miscord-ctl open ROOM                a room ID, #address:server, or matrix.to link
miscord-ctl call ROOM                join a room's call, and open it
miscord-ctl show                     bring the window forward
miscord-ctl state [--json]           unread, mentions, the call, mute, status
miscord-ctl watch                    events, one JSON object a line
```

Exit codes:

- **0:** done.
- **1:** Miscord said no. Why is printed: say, a status it doesn't know.
- **2:** a mistake on the command line.
- **3:** Miscord isn't running, or its API is off.

What you set as playing is shown the way a game is. It shows while no game
is seen here, and only if you share games (Settings → Activity).

### Push-to-talk on Wayland

Where the desktop has no global shortcuts portal, bind a key that runs
`miscord-ctl talk on` when pressed and `miscord-ctl talk off` when released
(sway's `bindsym --release`, Hyprland's `bindr`, sxhkd's `@`). Where it only
runs something on press, `miscord-ctl mute toggle` works instead.

### Examples

An "on air" light while you're in a call, for a light named
`light.on_air` in Home Assistant:

```sh
miscord-ctl watch | while read -r line; do
  case $(jq -r .event <<<"$line") in
    call-joined) curl -s -X POST -H "Authorization: Bearer $HA_TOKEN" \
        -d '{"entity_id":"light.on_air"}' "$HA/api/services/light/turn_on" ;;
    call-left) curl -s -X POST -H "Authorization: Bearer $HA_TOKEN" \
        -d '{"entity_id":"light.on_air"}' "$HA/api/services/light/turn_off" ;;
  esac
done
```

Music paused as a call starts:

```sh
miscord-ctl watch | jq --unbuffered -r .event | while read -r event; do
  [ "$event" = call-joined ] && playerctl --all-players pause
done
```

## Events

Each event has a name and some details, all of them text:

| Event | Details | When |
|---|---|---|
| `ready` / `gone` | | Miscord is signed in and saying how things stand, or has stopped |
| `call-joined` | `room`, `name` | joined a call (or moved to another) |
| `call-left` | `room`, `name` | left it |
| `muted` / `unmuted` | | |
| `deafened` / `undeafened` | | |
| `talking` / `not-talking` | | push-to-talk's key went down, or up |
| `status` | `status` | the status changed: online, idle, dnd, invisible |
| `counts` | `unread`, `mentions` | either count changed |
| `mention` | `room`, `name`, `from`, `from_name` | someone mentioned you |
| `dm` | `room`, `name`, `from`, `from_name` | a direct message came |
| `ringing` | `room`, `name`, `from` | a call is ringing you |

`unread` counts what wants you, as the badge does: mentions, messages in
DMs, and invites. `mentions` counts mentions alone. A `mention` or `dm` says
who and where, never what was written. These events come only for messages
Miscord would tell you of, and they come even in Do Not Disturb.

## D-Bus (Linux)

Bus name `app.miscord.miscord.Api` on the session bus, object
`/app/miscord/miscord/Api`, interface `app.miscord.miscord.Api1`.

Methods, each failing with `org.freedesktop.DBus.Error.Failed` and a reason
when it can't be done:

```
Mute()  Unmute()  ToggleMute()
Deafen()  Undeafen()  ToggleDeafen()
Talk(b on)
LeaveCall()
SetStatus(s status)          online, idle, dnd, invisible
SetPlaying(s name, s details)
StopPlaying()
Open(s room)
StartCall(s room)
Show()
```

Properties, read-only, with `PropertiesChanged`:

```
Ready b   Unread u   Mentions u   InCall b   CallRoom s   CallName s
Muted b   Deafened b   Talking b   Status s
```

Signal: `Event(s kind, a{ss} details)`, with the events above.

```sh
busctl --user call app.miscord.miscord.Api /app/miscord/miscord/Api app.miscord.miscord.Api1 ToggleMute
busctl --user get-property app.miscord.miscord.Api /app/miscord/miscord/Api app.miscord.miscord.Api1 Unread
```

## The pipe (Windows)

`\\.\pipe\miscord-api`. Write one JSON object per line, and read one per
line back.

```
{"call":"mute"}                         toggles; "on": true or false sets it
{"call":"deafen","on":true}
{"call":"talk","on":true}
{"call":"leave"}
{"call":"status","status":"dnd"}
{"call":"playing","name":"Celeste","details":"Chapter 3"}
{"call":"stop_playing"}
{"call":"open","room":"#general:example.org"}
{"call":"call","room":"!abc:example.org"}
{"call":"show"}
{"call":"state"}                        → {"ok":true,"state":{"unread":2,…}}
{"call":"watch"}                        → {"ok":true}, then each event
```

Every call is answered `{"ok":true}` or `{"ok":false,"error":"…"}`. After
`watch`, each event arrives as a line, `{"event":"muted"}` or
`{"event":"counts","unread":"3","mentions":"1"}`, until you close the pipe.
