<p align="center">
  <img src="app/linux/packaging/app.miscord.miscord.png" width="96" alt="">
</p>

<h1 align="center">Miscord</h1>

<p align="center">
  <b>A Matrix client that feels like Discord.</b><br>
  Servers, channels, voice and video, on Linux, Windows and Android.
</p>

<p align="center">
  <a href="https://github.com/SuperFes/Miscord/releases/latest"><img src="https://img.shields.io/github/v/release/SuperFes/Miscord?label=download" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/SuperFes/Miscord" alt="MIT License"></a>
</p>

![Miscord on the desktop](app/test/screenshots/goldens/home_desktop.png)

## What it is

Miscord is a client for [Matrix](https://matrix.org), the open, decentralised
chat network. Sign in with any Matrix account (matrix.org, your own homeserver,
or any other), and talk to anyone on Matrix, whichever app they use.

What's different is how it looks and works. Matrix spaces become **servers**
with categories and channels, roles become power levels, and calls happen in
**voice channels** you drop into. It's the layout you know from Discord, on a
network nobody owns, with end-to-end encryption.

Everything Miscord adds sticks to the Matrix spec and its proposals wherever
they cover it, so people on Element and other apps see the same rooms,
messages, threads, polls and calls. Where Miscord does something no spec
covers yet, other apps still get something sensible.

## A look around

<p align="center">
  <img src="docs/media/super-reaction.gif" width="620" alt="A reaction made super, levelling up and bursting">
</p>

<p align="center"><i>Super reactions burst on everyone's screen. Making a reaction you already added super levels it up first.</i></p>

<table>
  <tr>
    <td width="33%"><img src="app/test/screenshots/goldens/home_phone.png" alt="A channel on a phone"></td>
    <td width="33%"><img src="app/test/screenshots/goldens/home_phone_dms.png" alt="Direct messages on a phone"></td>
    <td width="33%"><img src="app/test/screenshots/goldens/emoji_panel_phone.png" alt="The emoji panel on a phone"></td>
  </tr>
  <tr>
    <td align="center"><sub>Channels on a phone</sub></td>
    <td align="center"><sub>Direct messages</sub></td>
    <td align="center"><sub>Emoji where the keyboard goes</sub></td>
  </tr>
</table>

<p align="center">
  <img src="docs/media/themes.gif" width="720" alt="Miscord in several of its themes">
</p>

<p align="center"><i>Dozens of themes, light and dark, with your own accent colour and corner style.</i></p>

<table>
  <tr>
    <td width="50%"><img src="app/test/screenshots/goldens/call_dm_desktop.png" alt="A video call"></td>
    <td width="50%"><img src="app/test/screenshots/goldens/profile_desktop.png" alt="A profile card"></td>
  </tr>
  <tr>
    <td align="center"><sub>Voice and video calls, screen sharing</sub></td>
    <td align="center"><sub>Profiles with banners, roles and effects</sub></td>
  </tr>
</table>

## What it does

- **Servers and channels** from Matrix spaces: categories, private channels,
  roles and permissions, invites, a server guide, AutoMod and a join gate.
- **Voice and video** in voice channels and DMs, with screen sharing, noise
  suppression, push to talk, a soundboard and call links for friends without
  an account.
- **Messages** with replies, threads, reactions (super ones too), polls,
  voice messages, GIFs and stickers, custom emoji, forwarding, pins, saved
  messages and reminders, and messages sent later.
- **End-to-end encryption** with device verification, recovery keys, and
  signing in on a new device by scanning a code.
- **Notifications** that behave: Do Not Disturb, quiet hours, per-channel
  levels, and on Android, push through UnifiedPush with no Google services.
- **More than one account**, each with its own notifications, and switching
  between them.
- **Made to fit you**: themes, accent colours, corner styles, message density,
  text size and an app icon of your choice.

The whole list, done and to come: [ROADMAP.md](ROADMAP.md). What changed in
each version: [app/assets/notes](app/assets/notes).

## Get it

Downloads are on the [latest release](https://github.com/SuperFes/Miscord/releases/latest).

| | |
|---|---|
| **Linux** | The AppImage, for x86_64 or aarch64. Make it executable and run it. It tells you when there's a newer version. |
| **Windows** | The zip. Unpack it anywhere and run `miscord.exe`. |
| **Android** | The APK. Most phones want `arm64-v8a`; `universal` runs on anything. |
| **iPhone and iPad** | The unsigned `.ipa`, to sideload. See below. |

### Installing on an iPhone or iPad

Miscord isn't on the App Store or TestFlight. The `.ipa` in each release is
unsigned, and iOS only runs signed apps, so install it with
[AltStore](https://altstore.io), [SideStore](https://sidestore.io) or
[Sideloadly](https://sideloadly.io), which sign it with your own Apple ID as
they install it. With a free Apple ID that signature lasts seven days:
AltStore and SideStore renew it in the background, and Sideloadly needs you
to install again. A free Apple ID can sideload three apps at a time.

### Updates on Android

Miscord isn't on Google Play or F-Droid yet. To get updates as they're
released, install [Obtainium](https://github.com/ImranR98/Obtainium) or its
fork [ObtainX](https://f-droid.org/packages/dev.bikram.obtainx/), which install
and update apps straight from their GitHub releases, and add Miscord:

<a href="https://apps.obtainium.imranr.dev/redirect.html?r=obtainium://add/https://github.com/SuperFes/Miscord"><img src="https://raw.githubusercontent.com/ImranR98/Obtainium/main/assets/graphics/badge_obtainium.png" height="56" alt="Get it on Obtainium"></a>

Or add `https://github.com/SuperFes/Miscord` as an app by hand. When it asks
which file to install, pick the APK for your phone, usually `arm64-v8a`.

### Your own server

[box/](box/README.md) is a Matrix server in a box: one Docker Compose stack with
Synapse, sign-in and registration, calls, push for Android, moderation and the
bots Miscord's features use, set up from one settings file.

## Other clients

Miscord sticks to the spec and to Matrix proposals wherever they cover
something, and keeps its own `com.miscord.*` fields for what only it has.
[docs/matrix-fields.md](docs/matrix-fields.md) lists everything it stores,
for anyone building a client that wants to show the same things.

## Development

A Rust core ([matrix-rust-sdk](https://github.com/matrix-org/matrix-rust-sdk))
with a Flutter UI, joined by [flutter_rust_bridge](https://cjycode.com/flutter_rust_bridge/).

```
core/                     Rust workspace
  crates/miscord-model    pure model: spaces → servers/categories/channels, roles → power levels
  crates/miscord-core     matrix-sdk: session, sync, server-list snapshots
  crates/miscord-bridge   flutter_rust_bridge API (crate name miscord_bridge)
app/                      Flutter app
  lib/src/rust/           generated bindings — don't edit
  rust_builder/           cargokit glue that builds miscord_bridge per platform
box/                      the Matrix server in a box
```

You need Flutter, rustup's stable toolchain (with the Android targets for
Android builds) and `cargo install flutter_rust_bridge_codegen --version 2.13.0 --locked`.

```sh
# Rust tests and lints
cd core && cargo test && cargo clippy --all-targets

# Sync tests against a throwaway Synapse in Docker (skipped without it)
scripts/test-homeserver.sh start
cd core && MISCORD_TEST_HOMESERVER=http://localhost:8008 cargo test --test homeserver
scripts/test-homeserver.sh stop

# Turning other apps down in calls, against a throwaway PulseAudio
scripts/test-pulse.sh start
cd core && MISCORD_TEST_PULSE=tcp:127.0.0.1:4713 cargo test -p miscord-core audio_devices
scripts/test-pulse.sh stop

# Regenerate bindings after changing anything under miscord-bridge/src/api
cd app && flutter_rust_bridge_codegen generate

# Flutter tests, then run on the desktop
cd app && flutter analyze && flutter test
cd app && flutter run -d linux

# Re-render the sample-data screenshots in app/test/screenshots/goldens
# after UI changes (uses made-up data, no homeserver needed)
cd app && flutter test --update-goldens test/screenshots

# The README's animations in docs/media, from the same sample data (ffmpeg, Pillow)
scripts/readme-media.sh
```

Pushing a `v*` tag builds the AppImages, the Windows zip and the Android APKs,
and drafts a GitHub release; see [.github/RELEASING.md](.github/RELEASING.md).

## License

Miscord is under the [MIT License](LICENSE). The Inter font is under the
SIL Open Font License (`app/assets/fonts/Inter-LICENSE.txt`), and the
bundled colour themes come from the NED editor, most of them after MIT
licensed upstream themes (Nord, Dracula, Catppuccin, Solarized and others).
