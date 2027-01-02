# Miscord roadmap

The goal: a Matrix client with Discord's features and polish and Armada's
looks, running natively on desktop and mobile. Matrix spaces become
servers; everything else should feel like Discord unless Matrix gives us
something better.

One list, by area, in rough order. `[x]` is done, with the release it
came in where that's known; `[~]` is started or partly done; `[ ]` is
still to do. Each release's own notes (`app/assets/notes`) say what it
brought. What's lined up for the next release comes first, then what's
built but not yet seen working on a real device.

## Next release: 0.54 (begun 2027-01-01)

- [x] Sailfish: an updated Miscord quits rather than starting again in
      place, which left it stuck until killed; it also notices its own file
      replaced
- [x] Our own `/tts` messages read aloud to us too, as in Discord
- [x] **The picture viewer** (asked 2027-01-01: on phones it zoomed but
      wouldn't pan): zoomed in, a drag moves the picture rather than going
      to the next; double-tap zooms in where tapped and back out; swiped
      up or down with a finger, it closes; a tap on the picture hides the
      name, buttons and strip. The same in the channel's gallery, a single
      picture, and a link post's pictures
- [x] **Remix** (asked 2027-01-01, "possibly in the future"; go-ahead
      2027-01-02): the viewer's brush opens someone's picture in our
      picture editor (draw, tone, crop, hide) and puts it in the composer
      as a reply to theirs. The reply is the mark; no field of our own.
      Not for pictures to be viewed once (the viewer never has them)
- [ ] Remix from a picture's own message menu too, not only the viewer
- [x] The viewer, more: + / − / 0 to zoom on a keyboard, R to turn; who
      sent it and when, tapped to go to the message; alt text shown; share
      (phones) and copy the picture (as a picture: our runners on Linux and
      Sailfish, the clipboard package elsewhere); rotate
- [ ] Carried from 0.53: bridged rooms with only verified sessions trusted;
      OpenRepos; Google Messages texts end to end; invite links from
      another server; `/miscord` sign-up; winget (#519161 at schema 1.28.0,
      WINGET_TOKEN needs `workflow`)

## Was next: 0.53 (begun 2026-12-30, tagged at 63e45cdb 2026-12-31)

- [x] **Catching up quietly**: a message that arrives already old (a
      bridge bringing in a service's history, a phone back after hours
      offline) doesn't notify, though it's still unread; while a bridge
      brings in a new service's chats, one notification says so, updated
      in place, rather than one per message; anything new still notifies
      (agreed 2026-12-30)
- [x] **Piper voices** for read aloud, English, with a word list rather than
      espeak-ng: Sailfish's, and better ones on Linux (moved from 0.52)
- [x] **matrix-sdk 0.21** (no security fixes in it; our patched crypto crate
      carried over) and the Dart packages' minor updates
- [ ] **Bridged rooms seen working** with only verified sessions trusted:
      Discord and Google Messages (moved from 0.52)
- [ ] **OpenRepos**, once the site's back (moved from 0.52)
- [x] **Cleaning up after a chat app**: a login the app signed out (Google
      signing Messages for Web out, a phone unpaired) gets **Sign in
      again**, reviving that login rather than adding one; and with nothing
      signed in that works, the chats it brought in (its space, DMs and
      groups, found by its bot and the people it names) can be removed all
      at once. Every app in Other chat apps; Discord's moved servers are
      servers, left as any server is (asked 2026-12-30)
- [x] **Each chat app's own settings** in Other chat apps (asked
      2026-12-30):
      - where its chats go: in Direct Messages, none (the default for
        Google Messages), the ones picked, or all; a chat's menu can move
        one either way
      - on the rail: the app's own icon, holding its chats, pinnable as DMs
        are, or not shown
      - notifications for its chats: all, mentions only (groups), or none
      - read receipts and typing sent to people on it, or kept private
- [x] Files dropped on an open thread or forum post attach to its reply
- [x] **Posters for WebM videos** (VP8 and VP9, as screen recorders save
      them), from the libvpx WebRTC links in
- [ ] Carried over: texts through Google Messages seen working end to end
      (paired 2026-12-30); invite links used by someone from another server;
      someone signing up through a `/miscord` link from a server brought
      over; winget accepting the installer

## Was next: 0.52 (agreed 2026-12-29)

Picked from section 7's agreed list, with what 0.50 and 0.51 left:

- [~] **Webhooks readable with only verified sessions trusted**: each
      hookshot webhook posts as its own user with its own device, now
      signed by the box's key signer (115fd1e), and messages refused for
      a device tried again once it's verified (8798804); the key signer
      running on miscord.me 2026-12-29, the app's half to see
- [ ] **Bridged rooms seen working**: Slack's encrypted rooms readable
      with only verified sessions trusted (3009d88), and the same for the
      Discord and Google Messages bridges
- [x] **Streamer mode** (section 7, 749573e): while sharing a screen, or when OBS
      or another streaming app is running (or by hand), DM and
      notification text, invite and call links, server addresses, Matrix
      IDs, email and the recovery key hidden; a mark on the user panel
- [x] **Data saver** (section 7): on mobile data (found by itself) or
      always, no GIFs or videos playing by themselves, smaller pictures
      until tapped, link cards without pictures, calls' video lower
- [x] **Read aloud** (section 7): `/tts` messages, and a channel or DM
      read to you as it comes in, with the system's voices (Android,
      Windows, Apple, speech-dispatcher); Piper with an English word list
      (no espeak-ng, which is GPL) next, for Sailfish and better Linux
      voices (agreed 2026-12-29)
- [x] **Sailfish updating itself** (in place of Chum, which builds only
      from source on Sailfish's build service, offline: the Flutter engine
      and WebRTC aren't buildable there): Miscord checks GitHub's releases,
      downloads the RPM, checks it against the signed SHA256SUMS and hands
      it to Sailfish's installer (untrusted software allowed)
- [ ] **OpenRepos**, for Storeman: the user's account and upload, once the
      site's back up (down 2026-12-30)
- [~] Carried over: texts (SMS and RCS) seen with a real phone, then the
      rail's own Messages list and a switch per bridge; invite links used
      by someone from another server; someone signing up through a
      `/miscord` link from a server brought over; winget accepting the
      installer
- [ ] Whatever "To try on real devices" below turns up

## Was next: 0.51 (set 2026-12-27, tagged at 5bd6407 2026-12-28)

Fixes from people using 0.50, out a day later for the iOS build's sake:
forums folded in the channel list and marked read as their board is
seen (3ac925e, 68569a3), your own messages in Slack's channels (c6576f1),
QR sign-in only where the server keeps its rendezvous (b1a5130), and
files dropped into the Flatpak (51c9166). What's left of 0.50 below
carries on. Then, asked for 2026-12-28 ("do it all in 0.51"), the tag
slipping a day or two for them:

- [x] **Signing in and up made shorter**: miscord.me and matrix.org a tap
      away on the sign-in screen (1f705f2); an invite with an account
      makes the account first, on the website, its code filled in, and
      ends on joining the server (6ba05cb), seen working 2026-12-28
- [x] **Join here too** beside Move here for a second device in a call,
      muted, and a call that stays lost rejoining by itself (ff3df6a)
- [x] **Other chat apps' sign-in**: a cURL pasted for all of a cookie
      sign-in, QR first on computers, a refusal going back to the ways
      (27fdca8)
- [x] **Galleries from other apps** (MSC4274's `dm.filament.gallery`) in
      the mosaic, with their caption (3cb00ff)
- [x] **Event reminders when you pick, or none**, for all events and per
      event, kept current by the background check (8207863)
- [x] **Sharing where you are, once or live** (MSC3489) from Android and
      Sailfish (b30c5f4)
- [x] **Temporary channels**: Lasts in Create channel, gone on time
- [x] **Sailfish's camera** (gst-droid) for calls and scanning codes, and
      its positions for sharing where you are: calls' video seen on the
      phone (45acaf2)
- [x] **Sailfish's call sound**: the earpiece or loudspeaker picked as
      Android's is, rather than PulseAudio's empty "Null" devices (bf0399a,
      71890bb), seen on the phone
- Also in: channel groups of your own for bridged workspaces (136d7ab),
  scanning the other device's code to sign in and to verify, and the
  Matrix SDK's 0.20.1 security fixes

## To try on real devices

Built and tested in CI, against the test homeserver or in an emulator,
but not yet seen working on the real thing. What these turn up goes into
the next release.

**An Android phone**

- [ ] Video and screen sharing in a real call, and the phone's sound
      shared with its screen (Android 10 on)
- [ ] Ringing with Miscord closed: the full-screen call over the lock
      screen, from a push
- [ ] The call as the phone's own (the chip, the lock screen, a watch),
      picture-in-picture, the camera kept going in the background, and
      background blur
- [ ] Moving a call from the desktop to the phone
- [ ] Notifications read on the desktop going from the phone with
      UnifiedPush; a quieted channel set to high importance not peeking;
      event reminders reaching a closed phone
- [ ] App lock: the fingerprint prompt, and locking on leaving
- [ ] Scanning a verification QR code with the back camera, from Element
      on a computer and from another Miscord
- [ ] Voice message transcripts on a phone (time and memory)
- [ ] Recent photos and the camera in the "+" panel
- [ ] More than one account on a phone

**An iPhone or iPad** (the unsigned .ipa)

- [ ] HEIC and AVIF pictures, and picking the app icon

**A real Windows**

- [ ] The tray and starting at login, `matrix:` links, the installer
      updating itself
- [ ] Music from the system's media controls and Steam's games in
      activity; quiet notification updates without a new popup
- [ ] Push to talk from any app, and Windows 11's title bar in Miscord's
      colours
- [ ] HEIC with Microsoft's HEIF extension
- [ ] Channels in their own windows (`MISCORD_MORE_WINDOWS=1`,
      docs/windows.md) and the call's pop-out

**Linux desktops**

- [ ] The tray on Plasma, GNOME's AppIndicator extension and waybar,
      with Mute and Deafen in its menu during a call
- [ ] KDE's title bar in Miscord's colours on a real Plasma
- [ ] An X11 session: the call's pop-out, channels in their own windows,
      sharing the screen; GNOME's screen-sharing portal
- [ ] Quiet while idle, seen on the real desktop (or the profile AppImage
      showing what's left)
- [ ] The Flatpak on a real Bazzite: signing in (the keychain through
      KWallet), the tray, a call, starting at login

**Calls with friends**

- [ ] Stage channels, clips and watching a Jellyfin film together in a
      real evening's call
- [ ] VP9 screens and simulcast cameras over real connections, and the
      call's pop-out with a real call

**Outside services**

- [ ] Twitch and YouTube live alerts with real keys, and the Live mark
      from a real OBS
- [ ] GIPHY's beta key, and Gifbox's media host and formats
- [ ] Signing in by QR code, both ways, against an OAuth server with the
      rendezvous API
- [x] Bringing over a real Discord test server (2026-12-27: everything
      came over, and `/miscord` gave a link that loaded)

**The box**

- [ ] On a real host and domain, with Miscord on a phone: calls, ringing,
      push

## 1.0

What Miscord needs before it's called 1.0 (drawn up 2026-12-11, after
0.24). Most of the numbered milestones below go on past it: 1.0 is the
everyday chat everyone expects working, tried on real devices, and easy
to install. Everything not listed here comes after.

**Missing basics**

- [x] **Block someone** (0.28) from their profile card, the member list
      and a message's menu, with Unblock in the same places and a list in
      Settings → Privacy. Matrix's ignore list (`m.ignored_user_list`), so
      the homeserver stops sending their messages and invites, nothing of
      theirs notifies, and other clients block them too. Since their
      messages never arrive, there's no "Blocked message" to unfold, as
      Discord has; a DM with them says they're blocked
- [x] **Room upgrades** (0.28): follow `m.room.tombstone` to the new room, with
      the old room's history above it, for channels, DMs and servers
      (a server's space upgraded keeps its channels), and an Upgrade in
      channel and server settings for admins. matrix.org is moving rooms
      to version 12, so users will meet this soon. Version 12's creators
      are handled already (ownership.rs, members.rs)
- [x] **Accessibility and translations** (from section 6, 0.33): every button
      and icon labelled for screen readers (TalkBack, Orca, Narrator),
      the keyboard reaching everything on desktop, high contrast, and
      large text checked on every screen. Every string moved into ARB
      files with Flutter's localization, so translations can follow; the
      translations themselves can come after 1.0
- [~] **Video everywhere calls are** (from section 4): DM calls that
      start with the camera on, ringing as video calls, and Android's
      camera kept going in the background are done (0.35). Windows has
      video drawn in the window and the camera through Media Foundation
      (f3d3d9b), seen in a real call 2026-12-25; screen sharing there
      still to try
- [x] **Shared locations** (0.32): a location message from Element or
      another app (`m.location`, `geo:`, MSC3488's name and pin) shown as
      a card with the place and a link to open it in a maps app or
      OpenStreetMap, rather than as text; others' live locations (MSC3672)
      too, with the newest place and how long it's shared. No map drawn,
      so no tile server learns where anyone is. Sharing our own, and live
      location, come later (section 7)
- [x] **Approve a new device by scanning its code** (0.50): "Link a new
      device" (Settings → Sessions) showed only a code for the new device
      to scan, so a device that signs in by showing one ("Sign in with a
      QR code", as Miscord's own login, Element X's and a Sailfish phone
      without a camera do) couldn't be approved from Miscord. Now, where
      there's a camera, "Scan the new device's code instead" reads it with
      the verification scanner, and this device shows the two digits the
      new one asks for (matrix-sdk's `GrantLoginWithScannedQrCode`). Found
      2026-12-23 signing the Sailfish build in from Android; widget tests,
      not yet on real devices

**Matrix's newer pieces**

- [x] Dehydrated devices (MSC3814, 0.32): Miscord makes one, so keys
      keep arriving while every session is offline and a new login can
      read what was sent meanwhile. Started whenever the recovery key
      opens secret storage (setting it up, entering it on a new sign-in,
      making a new one), which takes in what the old one was sent; a
      fresh one each week after. Synapse needs `msc3814_enabled` (the box
      has it). Already left out of the sessions list
- [x] Invisible crypto (MSC4153), as Element does it (0.32): someone's
      identity changing is said above the composer in every room with
      them until acknowledged (OK trusts the new one; for someone we'd
      verified, Withdraw verification), and Settings → Privacy →
      Encryption sends keys only to sessions their owners verified and
      opens nothing from the rest (off by default for now, as Element's
      "exclude insecure devices": bots and bridges without cross-signing
      would stop reading; taken as Miscord starts)
  - [x] Made the default once the box's bridges and bots cross-sign
        (0.47): bridgev2's `self_sign`, and the key signer (`box/keysigner`)
        for hookshot, the Discord bridge and maubot's bots
- [x] MSC4155's invite filtering (from section 7, 0.32): invites only
      from people or servers you allow, where the homeserver has it.
      Settings → Privacy → Who can invite you: anyone, people and servers
      chosen (MSC4155's lists; Synapse needs `msc4155_enabled`) or nobody
      (MSC4380's `m.invite_permission_config`, which Synapse always
      honours). Neither is advertised, so invites that arrive against
      them wait with the message requests, unnotified

**Tried for real**

- [ ] Everything under "To try on real devices" above seen working at
      least once
- [x] Crash and error reporting, opt-in (from section 6, 0.33)

**Installing**

- [x] Debian packages and an apt repo (from section 6, 0.33)
- [x] Flatpak, the usual way onto Bazzite and other atomic desktops: a
      bundle with each release (linux/flatpak), the AppImage's build on
      the GNOME runtime, which installing it fetches from Flathub. The
      update check says when there's a newer one, as for the AppImage;
      the sites' own players don't play in place there (no WPE WebKit in
      the runtime), and games aren't seen (the sandbox hides the system's
      processes); music is
  - [ ] Tried on a real Bazzite: signing in (the keychain through KWallet),
        the tray, a call, starting at login
  - [x] A Flatpak repository of our own (0.46), so `flatpak update`
        and the software stores update it
- [x] A Windows installer, so Windows can update itself the way the
      AppImage does (0.33)
- [~] miscord.me live, with bringing a Discord server over working (the
      box's go-live blocker, in "After that"): a test server brought over
      and its `/miscord` link seen loading (2026-12-27); someone signing up
      through one is left

iOS isn't held to 1.0: the unsigned .ipa keeps building with every
release, for anyone who signs it themselves (AltStore, SideStore). An
Apple developer account (signing, push through APNs, TestFlight) comes
only if enough people want it; until then iOS notifies only while
Miscord is open.

## 0. Foundation (done)

- [x] Rust core on matrix-rust-sdk, Flutter UI over flutter_rust_bridge
- [x] Password login, session in the platform keychain, encrypted local store
- [x] Spaces → servers / categories / channels, spec ordering, cycle safety
- [x] Unjoined channels named from the space hierarchy; invisible ones hidden
- [x] Timeline: send, reply, edit, delete, reactions, date dividers, NEW marker
- [x] Per-server Activity feed instead of join/leave noise in every channel
- [x] E2EE: key backup download, recovery key / passphrase verification
- [x] Avatars, server icons, inline images with full-size viewer
- [x] Member list grouped by role, role badges, role-coloured names
- [x] Emoji picker, add-reaction chip
- [x] Desktop and phone layouts; Linux and Android builds
- [x] Sample-data screenshot tests (`app/test/screenshots`)

## 1. Daily driver

What's missing before Miscord can replace another client for everyday chat.

- [x] **Uploads**: files and images from a picker, paste and drag-and-drop,
      progress, captions, encrypted upload in encrypted rooms
  - [x] Client-side thumbnails (over 800×600) and blurhashes for pictures,
        the right way up; a sender's thumbnail shows encrypted pictures
        without downloading them whole; video size and length from MP4 and
        QuickTime headers (portrait phone videos turned upright)
  - [x] The size and length of WebM and Matroska videos too
  - [x] Poster frames for videos, the first picture that isn't nearly black, from OpenH264 in the core (377a437) (libmpv's Lua thread crashed decoding
        without a video output)
  - [x] Optional image compression before sending (Settings → Uploads: at
        most 2048 pixels, metadata such as location left behind)
  - [x] **Every format, recognised by its bytes**: AVIF (rav1d), JPEG XL
        (jxl-oxide), TIFF, TGA, QOI, PNM, OpenEXR, HDR, DDS, ICO and BMP,
        in messages, emoji, stickers, avatars, icons, pickers and keyboard
        inserts; sent as they are, with a thumbnail and blurhash; what
        Flutter can't draw turned into PNG by the core, kept in memory (0.30)
  - [x] **HEIC through the system**: libheif on Linux when installed, WIC
        on Windows with Microsoft's HEIF extension, ImageIO on iOS;
        Android's Flutter decodes it already (0.30)
    - [ ] Tried on a real Windows with the extension, and on an iPhone
    - [ ] Later: a thumbnail for a HEIC sent from a phone, and moving AVIFs
          that move
  - [x] **AVIF on iPhone and iPad** (asked for 2026-12-14, after 0.30's
        iOS build had to leave rav1d out): the core decodes it, and HEIC,
        through ImageIO there (iOS 16 on), so they're shown, sent with a
        thumbnail and blurhash, and edited like any other picture (0.31)
  - [x] **Emoji and stickers in formats some apps don't show** can go up as
        a lossless WebP copy instead, asked once for all of them (0.30)
  - [x] **Crop, rotate and flip wherever a picture is picked**, fitted to
        the shape it's shown in (round avatar, a banner's width, square
        emoji), drag and pinch to place; done on the device, so the
        original never leaves it; moving pictures go up as they are (0.30)
  - [x] **Edit a picture before sending**, from the upload's card: the
        same, and drawing on it, and blurring or blacking out a part (0.30)
  - [x] **Toning**: lighten, darken, blur, vignette, saturation,
        contrast, a tint in the theme's colour, and a dim that follows
        light and dark mode; the original kept to tone again (0.30)
  - [x] **Alt text on pictures you send**: a description from the "ALT"
        button on a picture waiting to send, sent as MSC3552's alt text
        (`org.matrix.msc1767.alt_text`; the spec has none of its own for
        `m.image`, whose body is the caption); read by screen readers, shown
        on hover and behind an "ALT" badge on the picture (0.29)
- [x] **Media playback**: inline video and audio players (media_kit/libmpv),
      open files in the system app, save any attachment, animated GIFs,
      stickers, image viewer with save/open
  - [x] Stream unencrypted videos and audio from the homeserver instead of
        downloading them first
  - [x] Download progress for attachments being opened, saved or played
        (encrypted ones are downloaded whole, then decrypted)
  - [x] Keep playing while scrolled away (a mini player in the corner,
        with the video), playback speed on videos and audio
- [x] **Typing indicators** ("Mira is typing…") under the message box, and
      sending our own while there's text in it
- [x] **Read receipts**: small avatars at each member's last-read message,
      names on hover, full list on tap
  - [x] Settings to stop sending typing notices and read receipts (private
        receipts, `m.read.private`, still clear unreads on your devices)
- [x] **Autocomplete** in the composer: `@user`, `#channel`, `:emoji:`;
      mentions go out as `m.mentions` with matrix.to links and show as pills
  - [x] `@room` (found by typing `@everyone` or `@here` too) for those
        whose power level may notify the room, sent as `m.mentions.room`
        and drawn as a pill
  - [x] Keeping mentions when editing a message
  - [x] Mention pills (and custom emoji) in captions
- [x] **Link previews** via the homeserver's URL preview API: Discord-style
      cards (big image for wide pictures, thumbnail otherwise), up to three
      per message, `<url>` for none. Off in encrypted rooms (the homeserver
      would see the URL) and where `org.matrix.room.preview_urls` disables them
  - [x] Linkify every kind of URL, not just http: any `scheme://`, `mailto:`,
        `tel:`, `geo:`, `magnet:`, `matrix:`…, `www.`, emails, and bare
        `@user:server` / `#alias:server`; masked links warn before opening;
        `javascript:`/`file:`/`data:` are never opened
  - [x] Settings: previews off, in unencrypted rooms (default) or everywhere
  - [x] Link previews per room: your own choice from a channel's or DM's
        menu, and the admins' for everyone in channel settings
        (`org.matrix.room.preview_urls`, as Element uses it)
  - [x] Matrix links to people and aliases open in Miscord: a person's
        card, a room or server we're in (at the linked message), or a
        preview to join (or knock); mention pills open the same way
  - [x] Show previews senders bundle (MSC4095's `com.beeper.linkpreviews`,
        encrypted images too, without asking the homeserver about the link);
        senders remove the previews from their message (Discord's ✕ on an
        embed, "Remove embeds" on phones) with an edit carrying an empty list
  - [x] Bundle our own previews when sending, where previews are allowed
        (up to two seconds' wait for the homeserver; not on replies or in
        threads yet)
- [x] **Media that plays in place**, as Discord's embeds: a link's video,
      song or pictures play in the message rather than sending you to the
      site or its app. Asked of the site by the device (as code cards are),
      so behind a Settings → Privacy switch, per site; the official embed
      or open API wherever there is one, nothing that breaks a site's terms
  - [x] Direct links to videos and songs (`.mp4`, `.webm`, `.mov`, `.mp3`,
        `.ogg`, `.flac`…) get the attachment players in the message instead
        of a preview, fetched only once play is pressed (Settings → Privacy
        → Play linked videos and songs)
  - [x] Bluesky and Mastodon posts as cards: the author, the text, a
        quoted post, the counts, pictures in a grid (opened full size) and
        video played in place (Bluesky's HLS too). Content warnings hide the
        text and sensitive media stay covered, nothing fetched, until shown.
        Bluesky through its public AppView, the fediverse through the post's
        own server (Mastodon's API, which Pleroma, Akkoma and GoToSocial
        speak too), never an address or this machine; a post that can't be
        had falls back to the link's preview (Settings → Privacy → Bluesky
        posts, Mastodon and fediverse posts)
  - [x] PeerTube and Streamable videos as cards, played in place
        (PeerTube's HLS stream or its largest file up to 1080p); Imgur's
        `.gifv` links play as their `.mp4`
  - [x] Reddit (video with sound over HLS, galleries, pictures, spoilers
        and NSFW covered) and Imgur (pictures, albums, GIFs as video) with a
        key the user brings, kept in the keychain: Settings → Privacy →
        Reddit app ID, Imgur Client ID. Without one, their links get the
        ordinary preview
  - [x] Reddit's share links (`/r/…/s/…`) and bare `v.redd.it` links,
        followed through Reddit's redirects to the post first
  - [x] Cards for the sites that only allow their own players, from their
        oEmbed: YouTube (Shorts and YouTube Music too), Vimeo, TikTok,
        Spotify, SoundCloud: the picture, title, who made it, Vimeo's
        length, and a play button that opens it on the site (Settings →
        Privacy → YouTube, Vimeo, TikTok, Spotify and SoundCloud)
  - [x] Official embed players where a site only allows those, in a web
        view on every platform, a poster frame and play button until tapped
        (Settings → Privacy → Play them in Miscord)
    - [x] Linux, with WPE WebKit on the system: YouTube
          (`youtube-nocookie.com`, Shorts too), Vimeo, TikTok, Spotify and
          SoundCloud, each in a page from `https://miscord.me/` (the
          referrer YouTube wants), drawn off screen into a texture, a
          session that keeps nothing, links and the player's title opened
          in the browser, its fullscreen filling the screen
    - [x] In the AppImage, with the system's WPE WebKit (2.54 or so, with
          its platform API: Debian unstable, Arch, Gentoo…): the library is
          built in Debian unstable, and the AppImage leaves GLib and what's
          under it (PulseAudio, D-Bus, libmount, libgcrypt…) to the system,
          so the system's WPE can load into it
    - [x] Qt WebEngine where there's no WPE WebKit (Fedora, Bazzite's KDE
          image): `miscord-web-qt`, a process of its own drawing the page
          off screen in software, its frames shared through memory; built
          against Debian trixie's Qt 6.8, so any later Qt 6 runs it
    - [ ] WPE WebKit bundled in the AppImage itself, with its helper
          processes and GStreamer's free codecs (built in CI, cached, the
          helpers found beside the library rather than at a fixed path)
    - [x] Android's WebView and iOS's WKWebView (webview_flutter), the
          page loaded as from `https://miscord.me/`, Android's fullscreen
          over everything with the system bars hidden; Windows' WebView2
          (webview_windows), the page served to it as `https://miscord.me/`
          from a folder of ours, so it has an address and YouTube a
          referrer; cookies cleared before each play
    - [x] Bandcamp, Twitch clips and VODs (its player wants a parent
          domain: miscord.me, as the page's base, may do)
  - [x] Twitter/X: a card with the post's text, author and time, from
        X's own oEmbed (publish.x.com); its API costs money
  - [x] X pictures, video, quotes and counts through FxTwitter's API (a
        third party, open source), with a switch to ask only X
  - [x] Lemmy and PieFed posts and comments, Misskey notes (Sharkey,
        Firefish), and anything else on the fediverse (Pixelfed) as
        ActivityPub, which is also the fallback when a server's own API
        won't answer (GoToSocial). Links through the open-source sites that
        show another's posts get the post's card: Nitter and xcancel,
        FxTwitter's and vxTwitter's fix-ups, Invidious and Piped, Redlib,
        ProxiTok, Bluesky's other apps
  - [x] **Instagram posts and reels**, from the page Instagram makes for
        other sites to show a post on: who posted, the caption, pictures,
        albums and reels playing in place, likes and comments (0.30)
  - [x] A post's text, author and counts in the card (Discord's tweet
        embeds); its pictures swiped through full size (arrows and the
        keyboard on desktop, with the count and alt text); its videos and
        GIFs play by themselves without sound while on screen, a tap for
        sound and controls from where it got to (Settings → Privacy → Play
        videos in posts by themselves, on by default; off, nothing is
        fetched until play is pressed)
  - [x] **Pinterest, DeviantArt and pixiv** (pixiv's pictures through
        pixiv.re, a third party, with its own switch), **Tumblr** posts,
        **Medal** clips playing in place, **Twitch** clips and videos and
        **Bandcamp** albums in their own players (0.30)
  - [x] **Game stores**: Steam (its trailer, reviews and Deck rating, and
        Workshop items), Epic, GOG, Xbox and the Microsoft Store,
        PlayStation, Nintendo, Humble (and its bundles), itch.io and
        GamersGate, each with the price where you are, a sale and when it
        ends (0.30)
    - [ ] Later: Fanatical and Green Man Gaming turn plain apps away; the
          Ubisoft and EA stores have no sale's end to show
  - [x] **Apps from the Microsoft Store**, on the game stores' card: apps
        and desktop apps (XP…) through the API the Store's app and winget
        ask, as an app's card, with `winget install` to copy (0.31)
  - [x] **App stores' cards**: the App Store, Flathub, Snap Store, F-Droid
        and IzzyOnDroid, Homebrew, the AUR, Open VSX and JetBrains
        Marketplace: the app's icon, who makes it, its version, rating,
        price and screenshots, where the store gives them; one switch,
        "App stores", in Settings → Privacy. Installs, votes, licence and
        the command to install it (flatpak, snap, brew, yay, codium) too (0.31)
    - [ ] Maybe: Google Play (no API, so its page, and kept up with)
  - [x] Cards for links to repositories and releases (GitHub, GitLab,
        Codeberg), and release announcements that are just the link
        (dc68d60) (0.35)
  - [x] **Full screen for the sites' players, with a button of ours**
        under each (beside "Open on …"), on phones too, where the site's
        own may not show: the same view moved over everything, turned
        sideways for a wide video, and back with the button, Back or
        Escape. Videos and players on a phone fit its width, keeping
        their shape, so their controls aren't squeezed (0.25)
  - [x] **A switch per site** for media that plays in place: YouTube, Twitch clips,
        Spotify, SoundCloud and Vimeo links play in the message through
        each site's official embed, a Settings → Privacy switch per site
        (the device asks the site). The players were already there (0.22 on);
        0.42 adds the switch per site
- [x] **Notifications** while Miscord is running: system notifications on
      desktop and Android ("Mira (#general, Nerd Haven)"), conversation-style
      on Android with separate channels for DMs, mentions, messages and
      invites; tapping opens the room; cleared once read anywhere
  - [x] Unread and mention counts that are right in encrypted rooms
        (counted on the device; the server can't see mentions there)
  - [x] Per-channel and per-server levels (all messages, @mentions only,
        nothing) and mute, kept in the account's push rules so other clients
        agree; muted channels fade and don't count as unread; mark channel
        or server read from the right-click / long-press menu
  - [x] Android with Miscord closed, chosen in Settings → Notifications:
        instant via UnifiedPush (ntfy or another distributor; pushes carry
        only IDs, the phone fetches and decrypts), periodic checks (every
        15 min, the default / hourly / a few times a day), or only while
        open. A background check shares the app's session if it's running
  - [x] Show server and channel names in background notifications, found
        from the stored spaces (through categories)
  - [x] Settings: quiet hours (per device), keywords, default levels for
        DMs and group rooms (push rules, so other Matrix apps follow them);
        keywords highlight, so they reach the mentions inbox
  - [x] Unread count in the window title, "(3) Miscord", and on the
        taskbar/dock icon where it shows one (Unity's launcher API: Plasma,
        Dash to Dock, Plank): mentions, DM messages and invites
  - [x] Server mute that also covers channels joined later (the server's
        level is kept in `com.miscord.server_notify`, and given to new
        channels without a rule of their own)
  - [x] Avatars in Linux notifications, Reply (opens the room) and Mark as
        read actions
  - [x] Reply (typed in the notification) and Mark as read on Android,
        with the app open or closed (a closed app answers in the background)
  - [x] Inline replies in Linux notifications (KDE's `inline-reply`, 0.27)
  - [x] Move to flutter_local_notifications 23 (needs Android SDK 37)
  - [x] **Fewer and better** (0.28): a busy channel shouldn't send twelve
        in twenty seconds when opening it goes to where you left off
        anyway. UnifiedPush only wakes the phone; what's shown is all ours,
        so none of this needs the server
    - [x] **Cadence**, a global default in Settings → Notifications and an
          override per channel (and per server, between the two, as
          notification levels already are), kept in the account so every
          device does the same (`com.miscord.notify_cadence`; room account
          data for a channel's): (0.28)
      - **Every message**, as today
      - **Once until I look**: the first message alerts; after that the
        channel's notification updates silently (count, latest lines) until
        it's opened, read anywhere or dismissed, then the next alerts again
      - **Automatic** (the default): a quiet channel alerts for each message;
        one that gets busy (several messages in a few minutes) goes to once
        until I look, with at most one alert every couple of minutes even
        when dismissed, and back as it calms down
    - [x] Silent updates per platform: Android's `silent` and
          `onlyAlertOnce`, iOS without banner or sound, Linux without sound at
          low urgency, Windows silent audio (0.28)
    - [x] Windows without the popup again: its text is bound, so a quiet
          update changes the words of the notification showing (the toast's
          data), which doesn't pop up; a new one only once it's gone (not yet
          tried on a real Windows) (0.28)
    - [x] Android's background check knows what's showing (its active
          notifications), and remembers how busy a conversation's been, so a
          quiet update there stays quiet too (0.28)
    - [x] **Mentions still get through**: a new mention in a quieted channel
          alerts once more; DMs follow their own cadence (every message by
          default) (0.28)
    - [x] **Already talking there**: replies in a channel you posted in the
          last few minutes don't pop up (0.28)
    - [x] **Paced**: nothing pings within three seconds of the last ping
          from any conversation, and a conversation's quiet updates go out
          at most every two seconds (0.48; Plasma turned the rush away)
    - [x] **Phone quiet while at the computer**, if chosen: a push that
          arrives while you were active elsewhere in the last N minutes
          (chosen, or Always notify) is shown silently, from our own presence
          (`currently_active`, `last_active_ago`); locking the screen is away
          at once (0.27). Servers with presence off notify as today
    - [x] Tapping a quieted notification opens the channel at the first
          unread, not the newest (0.28)
    - [x] **VIPs**: people and conversations that always notify, even muted,
          in quiet hours, paused or on Do Not Disturb, every message. Each is
          a push rule at the top of the account's (`event_property_is` on the
          sender, `event_match` on the room), so the homeserver pushes them
          to the phone and other apps follow; the list is kept in the account
          (`com.miscord.vip`). From a profile, the member list, or a channel
          or DM's menu; listed in Settings → Notifications. Android gives them
          their own category, which can be let through Do Not Disturb; iOS
          marks them time sensitive (0.28)
    - [x] VIPs' calls ring through quiet hours, and their silent messages
          still notify. Found on the way: a VIP's message never got past Do
          Not Disturb or a pause (the core held it before the app's check),
          and setting a VIP room's level to all messages took its VIP rule
          away; both fixed, tried on Synapse (0.29)
  - [x] **Notifications for reactions to your messages**, if you choose:
        never, in direct messages, or everywhere, kept in the account
        (`com.miscord.reaction_notifications`). Push rules can't tell whose
        message a reaction is to (MSC3664 isn't in the spec), so Miscord
        picks them out as they sync, while open or checking in the
        background; UnifiedPush can't bring them (0.25)
  - [x] **Hide message text in notifications**, if chosen (Settings →
        Notifications, kept on the device): who and where with "New
        message", or only "New message" from Miscord, without faces or
        pictures; on Android, message notifications can be kept off the
        lock screen altogether (Android has no "redacted only when locked"
        for apps without a public version, which the plugin can't send;
        iOS has its own Show Previews setting) (0.29)
  - [x] **What notifies, picked on purpose** (with the user, 2026-12-18):
        push rules Miscord sets on each account, so no box admin is needed,
        and notifications made on the device as reaction ones are (0.42)
    - [x] Polls starting (the box's `POLL_NOTIFICATIONS`, on by default)
    - [x] Stickers notify as messages do, encrypted or not
    - [x] Bot notices (feeds, webhooks, live alerts, followed
          announcements) follow the channel's level instead of never
    - [x] An edit that newly mentions you notifies
    - [x] A poll ending, to those who voted in it
    - [x] Someone joining your looking-for-group or checklist, to whoever
          posted it
    - Kept as they are: messages and what's sent as one (checklists, LFG,
      forum posts), mentions and keywords always, calls ring, reminders,
      followed threads; edits, reactions (opt-in), joins and renames don't
  - [x] **Read on one device, gone from the others** (asked for
        2026-12-14, 0.32): a phone's notifications for rooms read on the desktop
        go too. The open app did this already; now the phone does it with
        Miscord closed, when the homeserver's push says the unread count
        changed (Synapse sends one on every read receipt) or the periodic
        check comes round (0.31)
    - [ ] Seen on a real phone with UnifiedPush
  - [x] **Mark as unread** from a channel's or DM's menu (MSC2867's flag,
        which Miscord already reads from Element and clears) (0.29)
- [x] **Invites**: listed under Home with accept / decline, opened as a
      preview (who invited you, topic); accepting a server joins its
      suggested channels, accepting a DM files it under DMs; decline and
      block (ignore) the sender; invite count on the Home icon
- [x] **Direct messages**: DM list with avatar, newest message ("You: …",
      "Name: …" in groups) and time, most recent first, updated as messages
      are sent; unread DMs as avatars on the rail with their counts; start
      a DM or group DM by searching the user directory or a full Matrix ID
      (reuses an existing DM); "Message" from the member list
  - [x] Profile panel beside one-to-one DMs (Discord's), with mutual servers
  - [x] DM call buttons (see section 4)
  - [x] Close a DM (it comes back with a new message or when opened, kept
        in the account as `com.miscord.closed_dms`), leave a group DM, rename
        a group DM
  - [x] Pin a DM to the sidebar (its menu, in the list or on the rail): it
        stays under Home with its unread count, in the order pinned, and
        doesn't close. Kept as the room's `m.favourite` tag, so other
        devices and clients agree
  - [x] Invite people to a room or server (rooms and group DMs from their
        menu, with the room's link when anyone can join); room previews by
        link; servers anyone can ask to join (knock), with requests counted
        on the server header for those who can invite, let in or turned
        away, and the answering invite accepted for the asker
  - [x] **Folders for DMs and rooms**, as server folders are and as
        Telegram's: filters of your own (Work, Family, Bots) on Home
        (`com.miscord.chat_folders` in account data: conversations put in
        by hand, whole kinds (one-to-one, groups, rooms in no server), less
        muted or read; chips with unread counts, the open one per device)
- [x] **Message formatting**: Markdown in the message box (bold, italics,
      strikethrough, code, quotes, lists, tables, `[text](link)`), sent as
      HTML and drawn as it was sent
  - [x] Messages drawn from their HTML whenever they have it, not from the
        plain body, so what other clients and bridges formatted shows as
        they meant it: headings, colours (`data-mx-color`, `<font>`),
        underline, superscript and subscript, nested lists, tables; their
        spoilers hidden until tapped
  - [x] Sending spoilers: `||like this||` as `data-mx-spoiler`, with
        "[Spoiler]" in the plain body (as the spec asks: it's what
        notifications show); editing brings them back as typed
  - [x] Syntax highlighting in code blocks (```` ```rust ````), plain
        without a language, as on Discord
  - [x] `__underline__` as on Discord, not bold
  - [x] Ctrl+B / Ctrl+I / Ctrl+U / Ctrl+E (code) / Ctrl+Shift+X
        (strikethrough) / Ctrl+Shift+S (spoiler), each again to take it off;
        the same in the menu over selected text, on phones and desktop
  - [x] Commands, as on IRC and Discord: `/me` sends an emote
        (`m.emote`, "* Sam waves", and edits as one), `/shrug`,
        `/tableflip`, `/unflip`, `/spoiler`; `//` for a leading slash.
        Typing `/` lists them
  - [x] **Edit history**: "(edited)" opens the message's earlier versions,
        oldest first, for everyone who could see it (0.29)
  - [x] **Math**: formulas Element sends (`data-mx-maths`) drawn as math
        (flutter_math_fork; TeX it can't read shows as code), and `$…$` /
        `$$…$$` in the message box sending them, prices ("$5/$6") left as
        text; edits give the formula back as typed (0.29)
- [x] **The message box on phones**: round buttons beside it (files, and
      Send), the text the box's whole width, its last line moving the emoji
      button a line down only when it would run under it; emoji, GIFs and
      stickers in a panel where the keyboard goes, at its height, so the box
      doesn't jump between them; who's typing just above it, over the
      messages; swiping it up (or the handle on a long message) writes full
      screen, as on Slack
  - [x] Recent photos and the camera in the "+" panel (0.43, Android), as on Discord and
        Signal (needs a photo library plugin and its permission)
  - [x] Long-press Send: send without pinging, send later (MSC4140 delayed
        events)
  - [x] Voice messages (MSC3245): a mic in Send's place while the box is
        empty, hold to record, slide to cancel or lock (Linux, Android and
        Windows; macOS when calls have sound there)
  - [x] Suggestions (`@`, `#`, `:`) while writing full screen (0.43)
- [x] **Spelling and grammar** in the message box: on desktop, misspellings
      underlined from the Hunspell dictionaries installed (language picked in
      Settings, the system's by default), grammar from Harper (`harper-ls`)
      when it's installed, suggestions and "Add to dictionary" on right-click;
      phones use the keyboard's spell checker
  - [x] Keep added words in account data (`com.miscord.dictionary`), so
        every device knows them; devices merge theirs, since words are only
        ever added
  - [ ] Grammar on Android (Harper's core built in, or a LanguageTool server
        the user runs)
- [x] **Jump to present / jump to reply** and keeping scroll position per channel,
      across restarts too; the app opens on the server and channel (or inbox)
      it was left on
- [x] **Sliding sync** (matrix-sdk-ui `SyncService`) for fast startup on
      big accounts, where the server offers it (matrix.org, recent Synapse);
      plain `/sync` otherwise
- [x] **OIDC login** for servers on Matrix Authentication Service
      (matrix.org and others): the login screen asks the server what it
      offers and signs in through the browser (localhost redirect on
      desktop, `com.github.superfes.miscord:` on Android), with a password
      option where the server still allows one. Short-lived tokens are
      refreshed and re-saved to the keychain, also by background checks;
      a server-side sign-out returns to the login screen
  - [x] Account management link (MAS's account page) in Settings, and
        sign-outs there for accounts on it
  - [x] Re-authenticating as the same device after a soft logout (password
        sessions: messages, keys and verification stay; browser sign-ins
        refresh their own tokens)
  - [x] Legacy single sign-on (`m.login.sso`) for servers without OAuth,
        with a button per identity provider ("Continue with GitHub")
  - [x] Registration: on the OAuth provider's page where it makes accounts
        (`prompt=create`), or here on servers without OAuth, agreeing to their
        terms; ones that want a captcha or email say to use their website
  - [x] Login by QR code from another device (MSC4108): Miscord shows the
        code, a signed-in device (Element X) scans it and hands over its keys.
        Needs an OAuth server with the rendezvous API; not yet tried against
        one
  - [x] And the other way, Element's "Link new device": Settings → Sessions
        shows a code the new device scans, the account page approves it, and
        this device hands over its keys. Not yet tried against a server either
  - [x] **Expired sign-ins on our own requests**: chat bridges, the devices
        list, scheduled messages and media renew the token and try again,
        as calls' delayed events now do (0.45)
- [x] **Nothing lost on leaving a screen** (0.28), and one of a thing
      rather than two (0.35): what a screen held is kept when it's left,
      and what's already going is brought back rather than started again
  - [x] About's update check and download, kept while About's closed (0.28)
  - [x] Account export kept to save when Settings was left; import and
        moving to another account ask before stopping on Back (0.28)
  - [x] Message drafts per channel, DM and thread (text after a restart too) (0.28)
  - [x] Unsaved settings ask before they're thrown away (0.28)
  - [x] Files still sending finish after the room's left; upgrades, new
        servers and Discord's bring-over can't be lost or started twice (0.28)
  - [x] Collapsed categories, Discover, GIF categories, packs and sessions
        come back as they were (0.28)
  - [x] The timeline's scroll position per room, and search's scope and
        results while its panel's closed (moved from 0.28). The scroll
        position turned out to be there already (cce919f, kept across
        restarts too); search now keeps the last five searches, by server
        or room and account, their scope, results and paging, shown as
        they were for five minutes and searched again after (0.29)
  - [x] Every count and badge (Catch up, Welcome back, the rail, Mentions,
        the app's icon) changes as soon as something's read, here or on
        another device, checked by tests (d45bfcd) (0.35)
  - [x] The rest of "one of a thing, not two": everywhere something is
        started, the one already going brought back instead (09b48be;
        joining a call we're in on another device goes with moving calls) (0.35)

## 2. Discord feel

The features that make it Miscord rather than a Matrix client with a Discord skin.

- [x] **Panel sizes**: drag the edges of the channel list, the member list,
      threads, pins and search (and a DM's profile) to resize them, and the
      line between a call and its chat; remembered per device, double-click
      for the default
- [x] **Shapes** in Settings → Appearance: Round (Element), Rounded
      (Discord), Squircle, Clipped (Armada's rounded shapes with a corner
      cut) or Sharp, for icons, avatars, buttons, fields, rows and panels;
      saved per device
  - [x] **Themes**: Miscord Dark and Light plus the NED editor's 28 palettes
        (Nord, Dracula, Catppuccin, Gruvbox, Solarized, Tokyo Night...), in a
        gallery of little previews. Sync with desktop goes dark or light with
        the system, with a theme picked for each; the accent can be the
        theme's, the desktop's (XDG portal, GNOME, Plasma, Android 12) or
        your own. Your own themes are JSON files in the config folder
        (docs/themes.md). Role and name colours are adjusted to stay readable
  - [x] Server colours meet yours: a server's accent is pulled towards the
        theme, its channel list fades from the server's colour into your
        profile's, and the user panel's edge runs from one to the other
  - [x] Sync appearance across devices in `com.miscord.appearance`
        account data: theme, accent, shapes, chat font, saturation and
        reduce motion follow the account; text size, density and spacing
        stay with each device, which suit its screen
  - [x] **The message header, your way**: Settings → Appearance → Chat →
        Message header lays out the line above each message with a live
        preview, each piece on or off and dragged into order: name,
        pronouns, server tag, role badge, the time (12 or 24 hours,
        seconds, relative, or with the date), their status when they wrote
        it, your tags on them. Compact mode has its own. Beside it, other
        people's flair (name colours, decorations, nameplates, server tags,
        profile effects) can each be turned off (0.25)
  - [x] **Their local time when they wrote it** ("9:40 PM their time"),
        where they show their local time on their profile (`m.tz`), sent
        with the message (`com.miscord.local_time`: the zone and its offset
        then) for readers who want it in the header, as one more piece of
        it, off to begin with and left out when it matched the reader's (0.25)
  - [x] **Channel backgrounds**: set by admins for everyone (a state event
        in the channel, with its toning), or by you on any channel or DM
        (account data, over the server's); Settings → Appearance turns all
        off, or only the servers'; text stays readable in either theme (0.30)
- [x] **Profile cards**: click a name, avatar or member for a popover (a
      sheet on phones) with banner, accent-tinted card, pronouns, status,
      about me, role, local time and a "Message" button. Extended profile
      fields (Matrix 1.16): pronouns, bio, banner and status in the fields
      their proposals name (MSC4247, MSC4440, MSC4427, MSC4426), shared
      with other clients that follow them; accent colour under
      `com.miscord.*`; local time from `m.tz`. See docs/matrix-fields.md
  - [x] Profile editor with a live preview, from Settings, the user panel and
        your own card; your status shows in the user panel
  - [x] Per-server nicknames and avatars (room member events), set from the
        server menu (see Extras below)
  - [x] Set `m.tz` from the device ("Show my local time" in the profile
        editor, off unless chosen, following the device as it travels), and
        a private note about each person on their card (Discord's "Note",
        in `com.miscord.notes` account data, so only our devices have it);
        mutual servers were already on DM profiles
  - [x] "Member since" for the server: a membership event's time is its
        latest change (a nickname, say), not the join, so the chain of
        changes (`replaces_state`) is followed back to the join
  - [x] **Private tags on people**, as Lemmy's: labels only you see
        ("Argumentative", "Knows Rust") beside their name in messages, the
        member list and their card, added from the card or a message's
        menu. Everywhere, or in one server only. In account data
        (`com.miscord.user_tags`), so every device has them; encrypted with
        a key from secret storage, as the homeserver's admin can read
        account data otherwise. Styled apart from the label a member puts
        on themselves (section 7's "A label of your own in a server") (0.25)
  - [x] **People's profiles kept on disk**: their flair, pronouns, name
        colour and server tag show at once after a restart, refreshed in
        the background and as their profile changes, rather than asked
        for again each time Miscord starts (0.25)
- [x] **Mentions inbox** per server and globally (Armada's Mentions view):
      a Mentions shortcut with the unread count, mentions grouped by channel,
      unread ones marked, "unread only", dismiss one or clear all; the
      server's list plus mentions in encrypted rooms caught on the device
  - [x] Jump to the message itself, in the channel or its thread; one too
        old to scroll back to opens the history around it (an event-focused
        timeline) with "Jump to present" back to live. Reply quotes too.
- [x] **Threads** (Matrix threads) shown Discord-style: replies stay out of
      the channel and show as a chip under the message (count, newest reply),
      "Create thread" on any message, the thread beside the channel (its own
      page on a phone), and a thread list per channel from the header
  - [x] Notifications for thread replies open the thread, not just the
        channel
  - [x] Unread and mention dots on threads and in the thread list: NEW,
        or a red mention count, on a thread's chip and its row in the list
        (read ones greyed there), from our read receipts. Reading a channel
        reads its threads from the next time it opens, so replies that come
        in while it's on screen stay new until their thread is opened
  - [x] Follow / unfollow threads, as Discord's: a bell in the thread's
        header. Every reply in a followed thread notifies, even in a channel
        set to mentions only; in others only mentions do. Replying or being
        mentioned follows a thread. MSC4306 thread subscriptions where the
        server has them, else account data (`com.miscord.thread_follows`)
  - [x] Followed threads listed under their channel in the channel list,
        as Discord's: on a line branching from the channel, bold with
        replies we haven't read, with mentions counted; those without a
        reply in a week drop out. Clicking one opens it beside the channel
  - [x] Highlight the open thread among them
- [x] **Pinned messages** (`m.room.pinned_events`) with a header button: a
      panel of pins, newest first, with Jump and Unpin; pin from the message
      menu (with Undo) when the room's permissions allow
- [x] **Search** from the channel header (Ctrl+F): a server's channels or
      just this one, newest first, with Jump into channels and threads.
      Encrypted rooms are searched on the device, whose index a background
      sweep fills with the last ~3 months; plain rooms on the server too
  - [x] Filters typed Discord-style with suggestions: `from:`, `in:`,
        `has:` link/image/video/sound/file, `before:`/`after:`/`during:` a day
  - [x] An "Everywhere" scope covering DMs and every server
  - [x] Edited messages found by, and shown with, their newest text
  - [x] On phones, Search in the channel and Home lists, no channel needed
  - [x] Up, Down and Enter through results on desktop
- [x] **Presence and status**: online, idle and Do Not Disturb dots on
      members, DMs and profile cards; offline members in their own group;
      "Last seen" on the card. Choose Online, Idle or Invisible from the user
      menu, kept in the account (`com.miscord.presence`) for every device;
      online shows as idle while the app is out of sight. Sliding sync
      carries no presence, so the people on screen are asked about every
      minute; on servers with presence off (matrix.org) nothing is shown
  - [x] **Pause notifications for a while**: from the profile box's
        menu, for 30 minutes, 1 hour, 8 hours or until tomorrow morning,
        or a time you pick. Kept beside the status in `com.miscord.presence`
        (`paused_until`), so every device goes quiet together and comes
        back on its own; while it lasts our status dot carries a pause
        sign, and the menu says when it ends, with Resume now
  - [x] Do Not Disturb as a status of our own, silencing notifications on
        every device (kept in `com.miscord.presence`); shown to others as
        MSC3026 busy where the homeserver accepts it, online elsewhere
  - [x] Idle after ten minutes without input, not just when hidden
  - [x] Online count in the server header and on its guide, of the members
        presence is followed for (150 at most), beside how many it has;
        invites and links show the member count only, as Matrix tells
        nobody outside a room who in it is online
  - [x] Clear the custom status after a chosen time, as Discord does
        (`com.miscord.expires_ts` beside MSC4426's fields; hidden once past,
        and deleted from the profile by our own client)
  - [x] **Status on your messages**, as it was when you sent them: your
        emoji and text in `com.miscord.status` in the message's content
        (inside the encryption in encrypted rooms; other apps ignore it),
        kept as it was through edits. Shown after the time, muted, cut short
        with "…", in full on hover. *Put my status on my messages* in
        Settings, off until you turn it on: a status changes, a message
        keeps it (0.25)
  - [x] **Set a custom status** from the user panel's menu, and by clicking
        the status under your name: emoji, text and "Clear after" in a
        small box, rather than down in Edit profile (0.25)
  - [x] **Online stays online**: our presence said again every 15–20
        seconds, as sliding sync doesn't count as being there (1987a15) (0.43)
  - [x] **"Your server doesn't share status"** in the status menu, where
        the account's server has presence off (0.43)
  - [x] **Out of office**: status from your calendar ("In a meeting" until
        it ends), and an automatic reply to DMs while away. The reply's an
        `m.notice` marked `com.miscord.auto_reply`, once per DM each time
        away (`com.miscord.out_of_office` in account data); the calendar's
        private iCal link stays on the device (0.36)
- [x] **What you're playing** (0.26), as Discord's automatic activity,
      careful about which device is talking: the music on one computer
      mustn't be overwritten by the one where nothing's on, nor by a phone
      with a song paused
  - [x] **Each device says only what it sees**, in account data of its own
        (`com.miscord.activity.<device>`): what's on, playing or paused,
        since when, and until when it counts (renewed while it lasts, so a
        laptop put to sleep drops out by itself). No device writes over
        another's (0.26)
  - [x] **One answer from all of them**, the same on every device: playing
        beats paused (paused isn't shown), a game beats music (music on a
        second line, "Playing HOG · Listening to …"), and the newest wins
        between two. Only the device whose activity wins publishes it, as
        MSC4544 rich presence, so Element and others show it too. A status
        set by hand stays first; activity sits beside it (0.26)
  - [x] **Music**: MPRIS on Linux (Spotify, Elisa, mpv, browsers), the
        system's media controls on Windows (SMTC: each session's app named
        from its id, Firefox from the hash it goes by; built, not yet tried
        on a real Windows). Browsers' players only if you allow them (0.26)
    - [ ] Tried on a real Windows
    - [x] Players MPRIS tools miss: one with the MPRIS object under a name
          of its own (Amarok 3.3.3 here keeps `/org/mpris/MediaPlayer2` on
          `org.kde.amarok`, not `org.mpris.MediaPlayer2.amarok`), found by
          looking at each program as it joins the session bus, once
    - [ ] Later, maybe (put off 2026-12-12): players with none, from
          PipeWire's streams (which program is playing sound, and whether
          it's paused), "Listening in …" without the song
    - [ ] Where someone asks: MPD's protocol (ncmpcpp and the like),
          `cmus-remote`, mpv's IPC socket without mpv-mpris
  - [x] **Games**: Steam's running game (`RunningAppID`, in its registry on
        Linux and Windows), named and pictured from Steam's store; Lutris
        and Heroic; games you add yourself; and the Discord-RPC-compatible
        listener (section "After that", as arRPC does) for games that only
        talk to Discord. Not Discord's own list of games. Steam on Linux
        done: any process Steam started carries `SteamAppId`, named from the
        library's manifest (Steam's own tools passed over); Lutris
        (`GAME_NAME` beside `LUTRIS_GAME_UUID`) and Heroic (`HEROIC_APP_NAME`,
        titled from its store caches) done too; Steam on Windows from
        `RunningAppID` (seen from when it's first noticed, as the registry
        doesn't say when it started; not yet tried on a real Windows);
        games you add yourself done: Settings → Activity → Add a game, a
        program picked from what's running (or typed) and named, known by
        its file's name without `.exe` on either system (a Windows game
        under Wine by the program Wine runs), kept in the account so every
        computer knows it; the listener done: Discord's socket
        (`discord-ipc-N` in the runtime directory) or named pipe on
        Windows, taken only while games are shared and no Discord (or
        Vesktop and the like) is open, given back within 15 seconds of one
        starting; what a game says (details, state, its times, a picture on
        the web) is shown under the name its launcher or your list gives
        the process that said it, else its own, else its program's; nothing
        asked of Discord. Music players that say "Listening" are left to
        MPRIS and the media controls. If chosen (Settings → Activity → Hear
        games while Discord is open too), the socket is kept while Discord
        is open and each game is passed on to Discord's (beside ours, or in
        its Flatpak or Snap folder) byte for byte, heard on the way; it
        needs Miscord to start first, as Discord takes the next socket (0.26)
  - [x] **Pictures**: a track's cover (MPRIS's `artUrl`, a file or the
        web; the media controls' thumbnail on Windows) and a game's art
        (Steam's copy of its store art, Lutris's cover or icon, Heroic's
        store art), made small (320 px, nothing kept but the pixels),
        uploaded once and kept beside where it came from, so an album's
        songs share one upload; trusted for a month, then sent again (0.26)
  - [x] **Yours to limit**: off until turned on, music and games each on
        their own, a list of games and players never shown. Presence is the
        same everywhere in Matrix, so it can't differ from server to server (0.26)
  - [x] **What they were playing on their messages**, beside their status,
        and in the header's layout (0.25): if chosen (Settings → Activity →
        On your messages too, off to begin with), each message carries the
        game and track by name as all our devices' answer had them
        (`com.miscord.playing`, inside the encryption; no pictures or
        times), kept as first sent; "What they were playing then" is a
        piece of the header, on in cozy and off in compact
  - [x] **Scrobbling** to ListenBrainz and Last.fm (Settings → Activity →
        Scrobbling): each device scrobbles what it plays itself, so nothing
        counts twice, and a player that scrobbles on its own (Amarok,
        Spotify) can be left to it by name; Last.fm's rule (over 30 seconds,
        half played or four minutes); "now playing" when a track starts,
        listens kept on disk until taken. ListenBrainz with its token, or a
        server speaking its API (Maloja, Koito), checked before it's kept.
        Last.fm (or Libre.fm and the like) with an API key and secret of the
        user's own, as every app needs one, approved in the browser. All of
        it sealed in the account with the private tags' key, so every
        device of ours has it and the homeserver can't read it (0.26)
  - [x] **What your scrobbler says**, if chosen: while nothing plays on a
        device, what ListenBrainz's playing-now or Last.fm's recent tracks
        say is shared as what we're playing (with Last.fm's picture), so a
        phone's scrobbler (Pano Scrobbler and the like) shows; what Miscord
        itself told the service, or another of our devices plays, isn't
        heard back (0.26)
  - [ ] Later, maybe (put off 2026-12-12): phones, what you set by hand.
        Other apps' music on Android needs
        notification access, a big ask; not unless someone wants it (a
        scrobbler on the phone, heard as above, does it instead). iOS
        doesn't let apps see it at all (0.26)
- [x] **Activity, server by server** (0.31): shown only where you choose.
      Until then it went out only as MSC4544 rich presence, a profile
      field, so everyone who could look up your profile saw it
  - [x] **Where it's shown**, in Settings → Activity (everywhere, or
        servers you choose: each server on or off, and whether servers
        joined later are) and in each server's menu (Privacy, as on
        Discord). Games and music each on their own, as before (0.31)
  - [x] **Per server**, a state event of each member's own in the server's
        space room (`com.miscord.activity`, the state key their user ID,
        read only when they sent it themselves), written by the device
        that publishes, when what's shown changes and every ten minutes
        while it lasts (it counts for fifteen, so a computer put to sleep
        drops out), and emptied when it ends or that server's turned off.
        Members may set it in servers made in Miscord from now on; in
        others an admin turns it on in server settings. Seen in Miscord
        only, which is fine (agreed 2026-12-13) (0.31)
  - [x] **Your profile too** (the MSC4544 field, as before, which Element
        and others show), on unless turned off; it's what DMs show. While
        server by server is in use, the profile says so
        (`com.miscord.activity_where`), and Miscord then shows in each
        server only what its own event says; Settings says other apps see
        only the profile (0.31)
  - [x] What you were playing on your messages follows the same choice:
        left off messages in servers it isn't shown in, and in DMs while
        the profile's off (0.31)
  - [x] Scrobbling to ListenBrainz and Last.fm isn't shown in any server
        and stays as it is; what your scrobbler says, shared as playing,
        follows the choice above (0.31)
- [x] **Friends**, as Discord's: friend requests (a DM invite marked as
      one), a friends list in account data, online friends first on
      Home; Matrix has no friends of its own, so it's ours
      (`com.miscord.friends`) (0.31)
  - Each side says yes or no in their one-to-one DM
    (`com.miscord.friend`, the state key their user ID); both yes are
    friends, a later no from either ends it for both. A request to
    someone without a DM starts one, its invite marked
    (`com.miscord.friend_request`). Friends on Home opens Online, All,
    Pending and Add friend; DMs' menus add, accept or remove
  - Sliding sync doesn't bring room state of ours, so it's asked for
    once and then followed (`room_state.rs`); activity server by server
    reads the same way
- [x] **Active now**: a panel on Home of what friends are playing and
      listening to, from their activity (0.26), with the voice
      channels they're in
  - Beside Friends on wide screens, over who's online on narrow ones;
    friends' profiles are asked again every minute while it shows
- [x] **Join their game, listen along**: a button on someone's activity
      where the game's rich presence offers joining (Discord RPC's join
      secret) or the track can be opened in your own player (0.31)
  - The profile says only which game can be joined
    (`com.miscord.join`); a friend asks in the DM and the host's
    Miscord answers there with the secret, only to friends and only
    while the game's on; ours starts the game (`discord-<app>://`) and
    hands it over as Discord would. Needs Miscord answering games (games
    shown, Discord closed) on both sides
  - Tracks carry their page on a music site (`com.miscord.link`, from
    MPRIS's `xesam:url`, music sites only) for Listen along; others get
    Find it on Spotify or YouTube Music
- [x] **Custom emoji and stickers** from image packs, in both the spec's
      `m.room.image_pack` and MSC2545's `im.ponies.*` (what Cinny, FluffyChat
      and Nheko packs use): a channel gets your personal pack, packs you
      enabled everywhere, its own and its server's. Server emoji come first in
      the picker and `:` autocomplete, show inline (big when alone), work as
      reactions; a sticker picker sends `m.sticker`
  - [x] Manage packs: upload emoji and stickers to a server (for those
        allowed to change its state) or your personal pack, and remove them,
        from the server menu and Settings → Your emoji
  - [x] Rename emoji, edit a pack's name and icon, use a server's pack in
        all your rooms (`m.image_pack.rooms`, as Element and Cinny keep
        it), and upload many pictures at once, saved as one change
  - [x] Animated custom emoji, moving while their message or picker cell
        is hovered (see Extras)
  - [~] Bring in packs from elsewhere: a pack browser (Your emoji or a
        server's emoji → Find packs) with every pack in the rooms and servers
        you're in, searchable, and any room's from its link or address when
        anyone can read it (Element's, Cinny's, FluffyChat's packs on any
        homeserver). A pack up close: use it in all your rooms, copy it to
        your own emoji or into a server you run as a pack of its own, the
        pictures re-used by their mxc: links rather than uploaded again.
        From a file too (Upload takes it): a zip of pictures, each named
        from its file (a Discord download, any folder zipped), Misskey's
        and Sharkey's emoji export (`meta.json`), a Pleroma or Akkoma pack
        (`pack.json`), as a new pack in a server (named as it came) or
        into your own; and a pack's JSON from Matrix (MSC2545's, or a
        maunium stickerpicker pack), copied with its pictures re-used.
        Zips are read with limits (2000 pictures, 16 MB each, 512 MB in
        all). Still to come: Telegram's animated stickers (`.tgs`, Lottie)
- [x] **GIF picker**, like Discord's: a GIF button beside stickers and emoji
      with GIFs and stickers from KLIPY (Tenor's API closed on 30 June 2026;
      GIPHY's production keys need approval and payment), browsed by
      category or trending, searched as you type, more as you scroll. The
      search sends only the words: no user ID or locale. KLIPY's terms don't
      allow keeping copies, so a GIF goes as its link (a GIF any client can
      show) with `com.miscord.gif` beside it (the WebP Miscord shows, its
      size, title, sticker or not) and an empty preview bundle; Miscord shows
      KLIPY's own links inline and nothing else. Settings → Privacy can turn
      it all off, and GIFs then show as links. The key comes from the build
      (`--dart-define=KLIPY_KEY`, the `KLIPY_KEY` secret in releases);
      without one there's no GIF button
  - [x] Favourites, as Discord's star on a GIF, kept in account data (only
        the links and size, as a message carrying it has): a star on a
        result (long press on a phone), on a GIF message's menu, and a
        Favourites tile first in the picker
  - [x] Other providers behind the same `GifSearch`, in case KLIPY goes the
        way of Tenor: GIPHY (stickers too; "Powered By GIPHY", rating
        pg-13, offsets for pages) and Gifbox (gifbox.me, Stoat's, through
        its Tenor-v2-shaped API: no stickers, cursors for pages). Each
        comes with its own build key (`GIPHY_KEY`, `GIFBOX_KEY` secrets);
        with more than one, Settings → Privacy picks the search. GIPHY's
        files (`*.giphy.com`) and Gifbox's (`*.gifbox.me`) show inline
        beside KLIPY's, whoever sent them
    - [ ] Tried with real keys: GIPHY's beta key, and Gifbox's media host
          and formats (its docs don't name them; `media.gifbox.me` exists)
  - [x] A GIF is its title in notifications, search and the DM list
        ("Wave (GIF)", or "Sent a GIF"), not the link
- [x] **Searchable emoji picker** with names, skin tones and recently used
  - [x] Every emoji in one scrolling list, Unicode's groups after the
        server's own, with a rail jumping to each and showing where you are
  - [x] Search by name, shortcode or tag; Enter picks the first
  - [x] Skin tones: a hand beside the search picks one of Unicode's five
        (kept on the device, as Element keeps it), and emoji that take one
        are shown, picked and autocompleted in it
  - [x] Frequently Used first, ranked by use, in Element's account data
        (`io.element.recent_emoji`) so Element and Cinny share it; the
        quick reactions on a message are your most used too
- [x] **Swipe gestures on phones**, Discord-style: swipe right in a
      conversation for the server and channel list (it follows the finger),
      left from the list to go back, left in a conversation for the member
      list, which slides in from the right; Android's back goes to the list
  - [x] Swipe a message left to reply, as Discord's phone app: it follows
        the finger, a reply arrow fills once it's far enough (with a tick);
        touch only; a long swipe (past 45% of the width), or one off a
        message, still opens the members
- [x] **Quick switcher** (Ctrl+K, and the Find box on Home): channels, DMs and
      servers by name, initials, `#`/`@`/`*` to narrow, recent places first
- [x] **Keyboard shortcuts**, Discord's: Alt+↑/↓ through channels (Shift
      for unread, Ctrl+Shift for mentions), Ctrl+Alt+↑/↓ through servers,
      Escape marks a channel read (Shift+Escape its server), Ctrl+P pins,
      Ctrl+Shift+U upload, Ctrl+Shift+M/D mute and deafen, typing anywhere
      starts a message, and Ctrl+/ lists them all
- [x] **Server banner** above the channel list, Armada-style
- [~] **Server look**
  - [x] Banner (in MSC4221's room banner event) and accent colour (which
        tints the channel list, in a `com.miscord.server` state event), set
        from server settings. Sliding sync doesn't bring custom state, so
        they're fetched once per server and then followed from sync and our
        own changes
  - [x] Splash for invites and a tagline, in `com.miscord.server`: shown
        on server invites and matrix.to links when the homeserver lets us
        read the server's state (members, or anyone if it's world-readable;
        invite previews only carry standard state)
  - [x] Server Guide, Discord's welcome page: a welcome, rules and starter
        channels with a line each, kept in `com.miscord.server` so any
        Miscord sees it; a row atop the channel list, where newcomers land,
        set up from the server menu
  - [x] Roles to pick in the guide (0.47): a pickable role's room anyone
        in the server may join, and a keyholder's Miscord giving the role
        to whoever's in it and taking it from whoever left
- [ ] **Apps in servers, Root-style**: Root ships built-in apps (Raid
      Planner, Task Tracker, a sticker wall) and lets communities write their
      own in JavaScript. Matrix widgets (MSC2762/MSC2764, what Element Call
      runs on) are the same idea: a web app pinned to a room that knows who's
      there and can send and read the events it's allowed to, so they work
      in any widget-capable client too
  - [ ] Raid / session planner: schedule a group session in a channel (a
        `com.miscord.session` event: game, time, slots by role such as
        tank/healer/DPS), sign up or bench from the card, reminders, its
        own thread and a who's-in list; archives itself afterwards
  - [ ] Task tracker per server: a board of tasks with owners and status,
        kept in room state so everyone sees the same board
  - [ ] Add any widget to a channel as a tab beside chat and pins, with a
        permission prompt for what it may see and send
  - [x] "Playing …" rich presence beside your status, set by hand or by a
        game/launcher integration (a profile field, like status): in 0.26
  - [x] Scheduled events for a server (Discord's Events), as MSC4569
        JSCalendar state in the space: an Events row and page (cards with a
        calendar tile, who's going, Interested and Going), made and changed
        by roles with Manage events, in a voice channel, somewhere or at a
        link; announced in a channel as a card (text for other apps);
        reminders fifteen minutes before; Upcoming on Home across servers;
        a month calendar
    - [x] Repeating events (weekly, every other week, monthly): a
          JSCalendar recurrence rule, each shown at its next time (or the
          one on now) in its own time zone, through clock changes, a
          month without its day skipped; other apps' daily, yearly and
          every-so-many rules read too. Going or interested holds for all
          of them
    - [x] Repeats of any shape (`miscord_core::recurrence`): picked
          weekdays (Tuesdays and Thursdays), the nth or last weekday of
          the month (the 3rd Saturday, the 1st and 3rd Monday, the last
          Friday), days of the month (the last day), yearly ones in a
          month, every so many of any, ending on a date or after so many
          times. The editor offers the usual ones for the start and a
          Custom sheet showing the next dates; the core works out every
          time, for the calendar too, and `.ics` files carry the rule
    - [x] Skipping one time of a repeating event (`recurrenceOverrides`,
          `excluded`)
    - [x] Moving one time of a repeating event, and answering for one
          time only (0.44)
    - [x] A calendar feed to subscribe to from the box (`CALENDAR=true`,
          `box/calendar/`): a private link per person and server that
          Google Calendar, Apple Calendar, Outlook and Thunderbird follow,
          repeats, skipped times and cancellations included; ends when they
          leave the server, and can be renewed or stopped
    - [x] One feed of every server's events you're in, or only those
          you're going to
    - [x] Adding an event to the device's calendar (an `.ics` file its
          calendar app opens)
    - [x] A cover image (0.44)
    - [x] Reminders that reach a closed phone: on Android those of the
          coming week are scheduled with the system (inexact, while idle;
          kept across restarts), less any due in Do Not Disturb, a pause
          or quiet hours, and scheduled again as those change
    - [ ] Keeping them current with Miscord closed (an event moved or
          called off since): the periodic checks could schedule again
  - [x] Bots with commands: `/` suggests the commands bots in the room
        offer (MSC4332, 0.43)
  - [x] **A bot command's arguments as chips**, each in its own labelled box:
        picking a bot's command from `/` opens a box per argument above the
        message box (a number box, yes or no, a menu of choices, its
        default), sent whole, spaces and all, with the arguments typed out (0.44)
    - [ ] Later: MSC4391's command descriptions
          (`org.matrix.msc4391.command_description`) offered by `/` too, as
          MSC4604's buttons use its commands
  - [x] Bots' replies with buttons (MSC4139 in 0.35, MSC4604 in 0.44)
  - [x] Workflows, run by a service in the box and set up from server
        settings with no code: when someone joins, send this; every Monday,
        post that; a form whose answers go to a channel
        (box/workflows; forms are bot prompts, so they need a channel that
        isn't encrypted for the bot to read the answers) (0.35)
  - [ ] Custom actions, to be designed. Client side: your own `/`
        commands and quick actions (a message template, a snippet, a
        status change, opening a link with the message filled in),
        kept in account data so they follow you, and in the message
        menu ("Translate", "Copy as quote", "Open on GitHub"). Server
        side: actions a server's admins add for everyone, shown in the
        channel's menu or `/` list, that post a message, call a webhook
        or ask a bot (MSC4332's commands), with a permission saying
        who may use them

- [~] **Extras, free for everyone.** What Discord sells as Nitro and Armada
      hands out as Ultra (behind a joke $0 checkout), Miscord just has: no
      tiers, no upsell, nothing to unlock. Flair goes in a proposal's field
      where there is one, so other clients can show it too, and in
      `com.miscord.*` profile fields where it's Miscord's alone
  - [x] Themes, light mode, accent colours and following the desktop (above)
  - [x] Gradient themes, like Nitro's client themes: two or three colours
        washed across the app's surfaces, built in (Aurora, Ember, Deep
        Sea, Nightshade, Evergreen, Cotton Candy, Peach, Mint) and in theme
        files (`gradient`)
  - [x] Profile themes: two profile colours for a gradient card and banner
        edge, beside the existing accent
  - [ ] Avatar decorations and profile effects: frames around an avatar and
        animated effects on a profile card, from a built-in set (and theme
        files), shown wherever Miscord draws the avatar
    - [x] Seven animated frames (aurora, neon, orbit, sparkles, bubbles,
          halo, crown) in the profile's colours, on profile cards; they
          play when a card opens and on hover, and stay still for reduced
          motion
    - [x] In the member list, beside messages and on the user panel, playing
          on hover
    - [x] Now and then on their own, at a random moment every 20–60 s,
          fading into motion and back, so they come alive on phones too
    - [x] Profile effects across the whole card: snowfall, embers, hearts,
          confetti, starlight, petals and fireflies in the profile's
          colours (`com.miscord.profile_effect`), playing as a card opens
          and on hover, never for reduced motion
  - [x] Nameplates: a picture or gradient behind your name in member lists
        (eight built-in ones in the profile's colours, moving on hover)
  - [x] Name colours of your own, as [MSC4522] proposes
        (`eu.she-a.color`, a colour for dark themes and one for light),
        below role colours
    - [x] Per account: picked in the profile editor, shown on names in
          messages, the member list and mention suggestions
    - [x] Per server, from the server menu's "Server profile", in your
          member events across the server (kept there when the homeserver
          rewrites them on a name change)
  - [x] Server tags: wear a server's short tag and badge next to your name
        everywhere, in the server's colours (set in server settings, worn
        from "Server profile", shown in messages, the member list and
        profile cards)
    - [ ] Where your flair and the server's meet (your card in its member
          list, its tag on your name) they're drawn together, as the
          channel list and user panel do now
    - [x] Pick which server's tag to wear in the profile editor too
  - [x] Per-server profiles: a nickname, avatar, banner and bio per server,
        from "Server profile" with a preview of the card (the spec's
        per-room name and avatar in member events, the bio and banner
        beside them in `com.miscord.server_profile`; put back when the
        homeserver rewrites them)
  - [x] Animated avatars, banners and emoji play on hover (Matrix already
        allows them; Nitro charges for it): animated thumbnails (Matrix
        1.11) rest on their first frame, move while their message, row,
        rail icon or picker cell is hovered and on an open profile card,
        and stay still for reduced motion
  - [x] Super reactions: a burst of the emoji when you react, shown to
        everyone using Miscord (`com.miscord.super` in the reaction, from
        the hover bar's sparkle or the phone menu; joining in on one makes
        yours super too; no burst with reduced motion)
    - [x] Remember which reactions were super after a restart (the
          SDK's timeline drops reaction content, so each message's
          reactions are looked up in the event cache, quietly)
  - [x] App icons: pick Miscord's icon on the launcher and the window, on
        every system (Android and Linux first, then iOS, macOS and Windows)
  - [x] Chat font, text size, message density (cozy/compact), saturation and
        reduced motion
    - [x] Chat text size, cozy or compact messages and the space between
          message groups, in Appearance with a live preview
    - [x] Reduced motion (above, with the system's setting)
    - [x] Chat font (Inter, the system's sans-serif, serif or monospace)
          and saturation for the whole app, in Appearance
  - [ ] Translucent, frosted sidebars with the desktop showing through, as
        the NED editor does
  - [x] Sound schemes (0.43): a few built-in sets of Miscord's sounds (message,
        mention, join, leave, mute, deafen, call ringing), e.g. a soft
        one, a crisp one, a retro one and none at all, picked in
        Notifications with a preview of each, and any one sound swapped
        for a file of your own
  - [x] A soundboard for voice channels, and an entrance sound: a short
        clip of your own (from the soundboard) everyone hears as you join
        a voice channel, as Discord's; each listener can turn others' off
    - [x] The soundboard: thirteen clips made for Miscord
          (scripts/soundboard.py, CC0), played to everyone from the call's
          controls or Call settings, mixed in after the microphone's
          filters; not while muted or deafened
    - [x] Clips of your own, an entrance sound, and turning others' off
          (0.37)
    - [ ] Recorded clips in place of the synthesized ones, which sound a
          little robotic: CC0 recordings (Kenney's packs, Freesound's CC0
          uploads) fetched by hand, since kenney.nl turns scripts away
    - [x] The entrance sound played when joining muted or deafened too, as
          Discord's is: on the soundboard's own track, so the microphone stays
          shut; with someone on Element Call in the call (where clips go out
          in the voice) it isn't, rather than opening the microphone for it (0.38)
  - [x] Upload size, message length and stream quality are the
        homeserver's limits, shown as such, never a paywall (0.48)

## 3. Full server management

Everything Discord lets a server owner do, done the Matrix way. The two
model servers differently but end up in much the same place: a server is
a space, a category is a space inside it, a channel is a room listed in
one, and roles and permissions become power levels (with Miscord's
`com.miscord.roles` from `miscord-model/src/roles.rs` for names, colours
and order). Where Matrix can't express a Discord feature exactly, Miscord
gets as close as it can and says what's different.

- [x] **Create**
  - [x] A new server (space) from the rail's "+", with a name, icon and
        Discord's starter channels; invite-only servers get encrypted
        channels, ones anyone with the link can join don't. Channels and
        categories are restricted to the server's members, so an invite
        to the server is all anyone needs
  - [x] Categories (sub-spaces) and text or voice channels, from the
        server menu and each category's "+"
  - [x] Templates beyond the starter layout, as Discord offers: gaming,
        friends, study group, club, artists and creators, local community
        and developers. Their #welcome becomes the welcome channel, and
        #announcements is for admins to post in
- [x] **Organize**
  - [x] Drag and drop channels and categories into order (`order` on
        `m.space.child`, one new key between neighbours when it can), and
        channels from one category to another; shown moved at once
  - [x] Moving a channel to another category from its settings, a
        picker that works on phones too
  - [x] Reordering on phones: "Arrange channels" in the server menu turns
        on an arrange mode, where a short press picks a channel or category
        up (long press opens the menu otherwise), until Done
  - [x] Channels outside any category, at the top like Discord's
  - [x] Sorting the server list: drag servers into order, an arrange mode
        on phones as for channels ("Arrange servers" in a server's menu),
        kept per account so every device agrees (MSC3230's
        `org.matrix.msc3230.space_order`, as Element keeps it)
  - [x] Discord's server folders on the rail: drop a server on another to
        make one, drag servers in, out and within, and folders as a whole.
        Closed, a folder shows its first four servers on its colour, with
        their unread dot and mentions together; open, a column behind its
        servers. Named and coloured in Folder settings, ungrouped from its
        menu, "Remove from folder" in a server's; one server left is no
        folder. Kept in account data (`com.miscord.server_folders`), placed
        where its first server is in MSC3230's order, so Element agrees on
        the order; which are open is each device's own
  - [x] Private channels and categories (invite-only join rules), shown
        with a lock; who can see them follows who can join. A private
        category's channels are for its members, and follow it when it
        changes. Adding people invites them, and Miscord accepts invites
        to its own servers' rooms by itself
  - [x] Roles: let a role (rather than people one by one) into a private
        channel or category. Each role has a hidden room of its own that
        its members are in, and the channel is restricted to that room, so
        every Matrix client and server honours it. Miscord accepts the role
        room's invite by itself and joins what the role opens; taking the
        role away takes people out of what only it opened
  - [x] Delete a channel (out of the server for everyone, and left), or a
        category (its channels move to the top, as on Discord)
  - [x] Close a deleted channel or category, so its members lose it too:
        invite-only, its address gone, everyone we outrank taken out with a
        reason, then left (no tombstone: that needs a room to point to)
- [x] Leave a server, its channels with it, from the server menu
- [x] **Server settings**
  - [x] Name, icon, description and who can join (invite-only or anyone
        with the link), with Discord's unsaved-changes bar; fields we
        lack the power level for are greyed out
  - [x] Banner, accent colour and tag
  - [x] Address (`#name:server`, the canonical alias) on our homeserver:
        set, renamed (freeing the old name) or taken away; the server's
        link uses it
  - [x] Welcome channel: where newcomers land, joined for them even when
        it isn't suggested
  - [x] Default notifications (all messages or mentions only) for members
        who haven't picked a level for the server
  - [x] Delete the server, for its owners, after typing its name: every
        channel, category and role room closed, then the server
  - [x] Transfer ownership to a member (power level 100 everywhere), and
        step down to what your roles give you; creators in room version 12
        stay owners, as Matrix keeps them above everyone
  - [x] Join messages in the welcome channel, as Discord's system channel
        posts them: a greeting for each newcomer (their join, since the
        welcome channel is joined for them) with "Wave to say hi", which
        sends a 👋 mentioning them. The Activity feed greets joins the same
        way
- [x] **Channel settings**
  - [x] Name and topic, from the channel's menu or the gear on hover;
        category names too
  - [x] Symbols in place of `#` (megaphone, rules, music…, drawn in the
        theme's colours; `com.miscord.symbol` in the server's link, so
        everyone sees them), announcement channels a megaphone by
        themselves; and whether newcomers join a channel (`suggested`)
  - [x] Icon (shown in place of `#` in the channel list), slow mode
        (`com.miscord.channel`, held by Miscord, moderators exempt, with a
        countdown in the message box), announcement channels (a switch for
        @everyone's posting override) and role permissions; privacy was
        already there. Where someone may not post, the message box says so
  - [x] Leave a channel from its menu (and a room under Other rooms): one
        anyone can join stays listed to join again and goes at once;
        a private one, or a room that would vanish, asks first; its call
        is left too
  - [x] **NSFW channels**: marked by the server's admins, behind a "you're
        18 or over" the first time, media blurred until tapped; and a
        setting to blur pictures in DMs from people you share no server
        with, as Discord's sensitive media filter. The mark is
        `com.miscord.nsfw` on the channel's `m.space.child` link (the spec
        has none), so it's known before joining; "18 or over" is kept per
        account on the device (0.29)
- [x] **Roles and permissions**
  - [x] Create, rename, colour, reorder (drag) and delete roles from server
        settings; @everyone's permissions; give and take roles. Roles live
        in `com.miscord.roles`, and Miscord writes them into
        `m.room.power_levels` on the server, its categories and channels.
        It never touches anyone at or above its own level, and where only
        admins have a power, the room keeps what it had (raised above
        every role), so moderators made in other clients keep their powers
  - [x] Member lists grouped by role and names in role colours, from the
        same event
  - [x] Give roles from the member list (right-click → Roles) and the
        profile card (its ROLES section: "+" to add, click a role to take
        it away), for those who may manage roles
  - [x] Mentionable roles (`@Moderator`): suggested after `@` and sent
        to the role's members through `m.mentions`, so every client
        notifies them, in the role's colour; a switch on each role, and
        anyone who may mention @room may mention any role
  - [x] Per-channel permission overrides, from a channel's settings: for
        each role, allow, deny or leave each of posting, reacting,
        connecting, mentioning @room and managing messages and the channel
        (`com.miscord.overrides`, compiled into the channel's power levels).
        An announcement channel is @everyone denied posting. The page says
        where one power level per person lets a role do something anyway
  - [x] Role rooms follow who the server's admins are: when an admin's
        Miscord sees the server's power levels change (in any client), new
        admins are added with the power to hand roles out, and former ones
        who don't hold the role are taken out
  - [x] **Linked roles**: a server gives a role to whoever has a ✓
        Connection of a kind (a Twitch that links back → Streamer) (0.42)
- [x] **Members**: per-server nicknames and avatars, kick, ban and unban
      (across the server's channels), timeouts, a member search
  - [x] Kick and ban from the member list (right-click or long press), with
        an optional reason, for those we outrank; out of the server and
        every category and channel we're in. Bans listed in server settings,
        to lift
  - [x] Member search at the top of the member list, once there are 15 or
        more: by name or Matrix ID
  - [x] Timeouts, as Discord's: from a member's menu, for a minute to a
        week with a reason; they can read but not post, react or join
        voice (level -1 everywhere), with a clock by their name, the
        message box saying until when, and the audit log listing it. Any
        Miscord that may change the roles lifts it once it runs out
- [x] **Invites**
  - [x] Invite people directly from the server menu; a matrix.to link to
        copy for servers anyone can join; join by a link or an address
        from the rail's "+"
  - [x] A preview-and-join screen for links, knock requests to accept or
        refuse, and switching a server between invite-only and open
  - [x] Invite someone to a channel, from its menu, for anyone who can
        invite (not only "Add members" on private ones by managers): a
        member of the server is invited to the channel, and who isn't yet
        to the server too, joining both on accepting either; Discord's
        channel invite links land in the channel (the server's link with
        `com.miscord.channel`, since a channel only its server's members
        may join can't be previewed or joined from its own link; other
        clients open the server)
  - [x] Invite links, as Discord's (0.47), that also sign people up: a
        link carries a registration token of its own (`box/invites`, at
        most 25 accounts for at most a month); Invite people makes and
        reuses one, server settings list and end them, the sign-in screen
        reads one and lands the newcomer in the server
- [x] **Moderation**: delete others' messages (and in bulk), pins by
      moderators, reports; every action listed in the Activity feed as an
      audit log
  - [x] Delete others' messages, for those with the room's power to
        (Discord's Manage Messages role permission), after asking, with a
        reason to give
  - [x] Pins by moderators (the room's pinned-events power)
  - [x] Report a message to the homeserver's admins, with a reason, from
        the message menu (now also behind "More" on the hover bar)
  - [x] Delete in bulk, as Discord's ban does: kicking or banning someone
        can delete their messages from the last hour, day or week, in
        every channel of the server
  - [x] Audit log, from server settings or the Activity feed's header:
        kicks, bans, moderators' deletions, pins, roles, channels and
        settings across the server and its channels, with who and why,
        newest first and filtered by kind. The Activity feed's own notices
        now say who kicked or banned whom, and why
  - [x] **Lockdown during a raid**: one switch in server settings pausing
        invites and joins (and knocking), and what newcomers can send,
        until turned off or a chosen time (`com.miscord.lockdown`: the join
        rule goes invite only and inviting to moderators, both put back
        after; Miscord and AutoMod hold back recent joiners; one that runs
        out is lifted by the first moderator's Miscord to see it)
- [x] **Discover**: the rail's compass browses public servers (spaces)
      in our homeserver's directory, or another's; search, join, or ask to
      join servers that take knocks. "Show in Discover" in server settings
      lists a server, where the homeserver allows it
  - [ ] Categories and featured servers, as Discord's Discover has (needs
        a directory we curate, so it waits for our own homeserver)
- [x] Emoji and stickers per server (done, see Discord feel)

## 4. Voice and video

Native, not an embedded Element Call: LiveKit's Rust SDK in the core owns
the audio path (capture, processing, our own mixer), so every person has a
volume and every filter is ours to add. Calls are MatrixRTC, so they meet
Element Call's in the same rooms, encryption included.

- [x] **Spike**: join an encrypted call from the Rust core through
      LiveKit's Rust SDK (Element Call's membership, token and key formats),
      play it through a chosen output device, send the mic through RNNoise;
      Synapse + LiveKit + lk-jwt-service in Docker for the tests;
      `examples/voice.rs` to try it from a terminal
  - [x] Tried against a real Element: Miscord joins Element's call and
        Element joins Miscord's (2026-12-02)
  - [x] Microphone and speakers on Android
- [x] **Voice channels** on MatrixRTC: joining (`m.call.member`, the
      server's LiveKit focus, a token from its JWT service, a delayed leave
      for crashes), Element Call's per-member encryption keys. Clicking a
      voice channel connects and opens its chat; one call at a time
  - [x] Who's in each voice channel under it in the sidebar (from sync, so
        calls you're not in show too); in yours, speaking rings and muted
        mics
  - [x] Mute and deafen in the user panel, remembered; "Voice connected"
        above it with the channel, encryption and hanging up
  - [x] Join, leave, mute and deafen chimes (made in the mixer, so they
        play on whatever plays the call, deafened too); off in Voice & Video
  - [x] A voice channel's chat starts with its call: who's in it (speaking
        ones ringed) and Join, Switch here or Leave; on a phone, a call bar
        over every conversation with mute, deafen and hanging up
  - [x] Sound on Android (AAudio, from Android 9) opened for voice, so the
        phone's echo cancellation works; a headset when one's connected,
        otherwise the speaker; asks for the microphone and listens without
        it; a notification while in a call keeps it going with the screen
        off, with Disconnect
  - [x] Settings → Voice & Video: input and output device (PipeWire /
        PulseAudio; Default follows plugged-in headsets), input and output
        volume, mic test with a meter and hearing yourself
  - [x] Input sensitivity: automatic (voice detection) or a threshold over
        the live meter
  - [x] Push-to-talk: a global shortcut through the desktop portal (KDE,
        GNOME 48+), a key while Miscord is focused, and a hold-to-talk
        button in the phone's call bar; a 200 ms release so last words
        aren't cut
  - [x] Noise suppression (RNNoise), a high-pass filter against rumble and
        pops, a soft limiter and fades on the gate against crackle
  - [x] Echo cancellation and automatic gain (WebRTC's audio processing,
        hearing what the mixer plays); phones use their own echo cancelling
  - [x] Per-person volume (0–200%) and mute just for you, remembered
  - [x] Priority speaker, a role permission as Discord's: everyone else
        in the call is turned down while they talk, and comes back up
        gently after
  - [x] Lowering other apps while someone speaks, as Discord's
        attenuation: when others speak, when we do, or both, by as much as
        set; each app put back as it was, unless its volume was changed
        meanwhile (PulseAudio / PipeWire)
  - [x] Speaking rings in calls you're not in, as Discord shows them:
        a listener on the call's LiveKit room, with no membership, no
        media and no keys, while the call is on screen and Miscord is in
        sight
  - [x] A new key when someone leaves, as Element Call makes one, so they
        can't follow the call after
  - [x] Calls between homeservers: everyone joins the LiveKit of whoever's
        been in the call longest (MSC4143's oldest membership), where each
        went to their own homeserver's and heard nothing (0.34)
  - [x] A call keeps going through a dropped connection: when LiveKit gives
        up, Miscord joins again by itself for up to five minutes, showing
        Reconnecting…, unless you were taken out or the call was closed; the
        camera and screen you were sharing go back in with you (0.34)
  - [x] Starting Miscord within five minutes of being in a call (a restart,
        an update, a crash) joins it again once someone's there, unless
        you're in it on another device now (0.34)
  - [x] The call's connection, and its quality, are logged (0.34)
  - [x] Joining a voice channel is a click on its Join button, or on
        opening it, as a setting in Voice & Video (0.34)
  - [x] A call's members come back after their delayed leave went out, and
        the leave's restart renews an expired sign-in (f107d51, 04226a1) (0.45)
  - [x] Audio devices stay picked: a microphone or speakers that aren't
        there when a call starts (unplugged, or renamed as a headset
        switches between music and calls) give way to the same device
        under its new name, or the default for now, on Linux as on Windows (0.36)
  - [x] A call on Android shows as the phone's own: the call chip and its
        timer, on the lock screen and a watch, with Mute, Disconnect, and
        the speaker (or Deafen, with a headset in); the speaker off plays
        from the earpiece, the screen dark against the ear (0.36)
  - [x] Move a call to another device: answer on the phone what the desktop
        is in, and the desktop leaves quietly, nobody seeing you drop (0.35)
  - [x] A green speaker on a server in the list while someone's in its
        calls (a tester's ask) (1468b33) (0.40)
- [x] **The call on screen**: in its channel, a tile for everyone in it
      (their camera, or their avatar ringed while they speak, a mark when
      muted), screens as tiles of their own, one tapped to fill the space,
      and the controls beneath (microphone, deafen, camera, screen,
      disconnect) with what went wrong said there; elsewhere on desktop,
      a pop-out in a corner (dragged aside) shows the call's screen or
      camera, or who's in it, with its controls and the way back
  - [x] Everything at hand in the call: one Call settings button (in the
        call's controls and the voice panel; a panel on desktop, a sheet on
        phones) with the input and output devices and their volumes, the
        camera, noise suppression and the other filters, and everyone's
        volume and muting; hovering a tile shows a speaker icon that opens
        that person's volume, a screen tile's its sound's. Right-click and
        long-press keep working, and Settings → Voice & Video keeps the full
        set
  - [x] Pop the call out into a window of its own, as Discord's: Pop out
        in the call's controls and the corner pop-out, the call filling a
        window (its size remembered) while its channel says so with Show
        it / Bring it back and the controls; closing the window, Back into
        Miscord or leaving the call brings it back. Flutter's experimental
        windowing, turned on at startup on Linux under Wayland (tried on a
        headless Weston); Miscord's own shortcuts leave the window's keys
        alone, but for mute and deafen
    - [ ] X11: on Xvfb the second window's GL context wouldn't start (it
          stayed black), so the button isn't offered there; try a real
          X11 session
    - [ ] Windows and macOS (Flutter's windowing has them; their engines
          and runners to check)
    - [ ] Seen on a real desktop with a real call
- [ ] **Video and screen sharing**
  - [x] Remote video drawn from Rust into Flutter textures: on Linux a
        pixel-buffer texture that takes the newest frame, on Android
        straight into the texture's Surface; tiles in the call's chat,
        one tapped to fill the space; a video is only sent while shown
    - [x] Seen on a real screen, Linux and Android (2026-12-02)
  - [x] Camera, with a device picker: on Linux V4L2 read directly (the
        biggest mode up to 720p at a smooth rate, JPEG unpacked when
        that's what's fast), on Android Camera2 handing each frame to
        Rust; the camera button in the voice panel and the phone's call
        bar, ourselves mirrored among the tiles, and Test Video in
        Voice & Video
    - [x] Filmed on a real camera, Linux and Android (2026-12-02)
    - [x] Android's camera kept going in the background (a camera-type
          foreground service), as the microphone is (0.35)
  - [x] Screen sharing, as Discord's Share Your Screen, up to 1080p at
        30 fps: on Linux WebRTC's own capturer (on Wayland the desktop's
        portal picks a screen or window and PipeWire hands it over; on
        X11 the first screen), on Android MediaProjection through the
        call's foreground service (whole screen or one app from Android
        14), turned with the phone; our own screen among the call's tiles
    - [x] Shared for real on Linux and a phone (2026-12-02); GNOME's
          portal and an X11 session still to see
    - [~] Windows and macOS: video drawn in the window (a pixel-buffer
          texture behind "miscord/video" in the runner), screen sharing
          (WebRTC's capturer, ungated from Linux) and the camera (Media
          Foundation). On Windows the video and camera are in (f3d3d9b)
          and were seen in a real call 2026-12-25; its screen sharing
          and all of macOS still to do
  - [x] An app's sound along with its screen, on Linux: the screen
        button asks whose first (none, everything but Miscord's, or one
        of the apps playing), each of its streams recorded on its own
        through PulseAudio / PipeWire, so the call is never sent back;
        sent as the screen's own sound, played apart from the voice
    - [~] Android (AudioPlaybackCapture, with MediaProjection): the screen
          button asks without or with the phone's sound (Android 10 on);
          media, games and other apps that allow it, never the call; built,
          not yet tried on a phone
    - [x] Its own volume, and only heard while watching, as Discord's:
          Stream volume from the screen's tile (right-click or long-press)
          and in the person's volume menu while they share, remembered
          per person; the sound plays only while their screen is shown
  - [x] Background blur and virtual backgrounds, done on the device (a
        person-segmentation model), with a few pictures and your own (0.35)
  - [x] **Draw on a shared screen**: everyone in the call can point and
        draw over it, gone after a few seconds; and a board to draw on with
        no screen shared, its background blank or a picture someone sets
        (drawing together, not games). LiveKit data messages on
        `com.miscord.ink` and the picture as a byte stream, encrypted with
        the call's keys; a board's owner shows latecomers what's on it (0.36)
- [x] **Calls in DMs**: 1:1 and group calls, ringing (MatrixRTC call
      notifications), call buttons in the DM header
  - [x] Ringing: MSC4075 out and in, an incoming-call card over every
        screen with Accept and Decline (MSC4310), a ringtone (the phone's
        own on Android, ringing or vibrating as it's set)
  - [x] Ringing while Miscord is closed: a full-screen call notification
        on Android, from a push (UnifiedPush): the phone's ringtone until
        the ring's over, over the lock screen, Accept joining the call and
        Decline telling the caller; tapped, or with Miscord opened, it
        rings on in the app
    - [ ] Tried on a real phone with a real call
    - [x] Unencrypted DMs push too: a ring mentions the room, which the
          default `.m.rule.is_room_mention` notifies for (tested against
          Synapse); no rule of ours needed
    - [x] Android 14+ may hold back full-screen notifications: then it's a
          heads-up notification that still rings, and Settings →
          Notifications says so (`canUseFullScreenIntent`), with a button
          to Android's setting for it
    - [x] Stops at once when the caller hangs up, or we answer or decline
          on another device: the push's process syncs on while it rings
          (Android may freeze it first; the ring's timeout is the backstop)
    - [x] A ring that arrives before its key is decrypted once the key comes,
          rather than lost; a new call rings even right after the last one
          was declined
  - [x] DM calls that start with the camera on, ringing as video calls,
        with the camera's preview before answering (0.35)
- [x] **Game-night quality**, for servers that have the bandwidth (today
      the microphone is mono at Opus's speech default with silence
      suppression, a screen 1080p30 at 3 Mbps, all fixed in code)
  - [x] Quality per voice channel, as Discord's bitrate: voice quality and
        stream quality in channel settings, kept in the channel's state so
        every client follows it; the server's admins set the ceiling (in
        `com.miscord.server`), since it's their bandwidth. Element still
        joins, sending at its own quality
  - [x] Voice up to 64–128 kbps, with redundant packets (Opus RED) so
        loss doesn't break it up
  - [x] Stereo for a screen's sound, so a game's audio arrives as it plays
  - [x] Music / high-fidelity mode: no noise suppression, automatic gain
        or silence suppression (they mangle music and game audio), stereo
        and a high bitrate, for streaming a game or playing an instrument
  - [x] A Go Live picker on the screen button: 720p30, 1080p60, 1440p60 or
        the source, the bitrate scaled to match (up to what the channel
        allows, 10–15 Mbps on a home server)
  - [x] **VP9 for shared screens, in layers** (scalable video coding):
        sharper than VP8 at the same bitrate, three frame rates in one
        stream (L1T3), so a slow connection gets fewer frames, not a blur.
        Not three sizes, which libvpx makes of a screen only in a mode
        WebRTC doesn't use (0.38)
  - [x] **Screens on the graphics card**, as H.264 through VA-API where the
        card encodes it (AMD and Intel), VP9 elsewhere (0.48). LiveKit's
        VA-API encoder had aborted the app on AMD (seen 2026-12-17): its
        bit writer shifted a 32-bit word by 32, so clang left the start
        code `00 00 00 00`, and radeonsi overflowed a copy looking for it;
        fixed in vendor/webrtc-sys. `MISCORD_SCREEN_CODEC=vp9|h264` to compare
  - [ ] NVIDIA's encoder and decoder (NVENC/NVDEC): LiveKit builds them
        only with CUDA's headers where the app is built
  - [ ] Decoding on the graphics card on Linux and Windows: LiveKit's
        WebRTC decodes in software there (phones use theirs already)
  - [x] **Cameras at several sizes at once** (simulcast), each tile asking
        for the size it's shown at: a small tile gets about 180 lines, a
        middling one 360, a big one the camera's own, the tallest showing
        deciding where one's on show twice (0.38)
  - [x] Shorter playback buffering on streams (1cc7a5a), so watching someone play
        feels live
- [ ] **Going live**, with LiveKit's ingress and egress services on the
      server (shipped in the box)
  - [x] Stream from OBS into a voice channel (43e8e45): a channel's stream key
        (WHIP, which OBS 30+ sends natively, or RTMP), the stream shown as
        a screen tile everyone can watch. Streamers keep their scenes,
        overlays and alerts, and can send the same to Twitch at once
  - [ ] Send a voice channel's call to Twitch or YouTube (RTMP out), for
        game nights, tournaments and community events
  - [ ] Recording a session to a file on the server, said plainly to
        everyone in the call while it records
  - [x] **Clips**: the last 30 seconds of a stream someone's watching, kept
        on their own device and posted to the channel's chat (H.264 through
        OpenH264 and Opus in an MP4 of our own making; off until turned on,
        as it costs processor time) (0.45)
  - [x] **Stage channels**: speakers and an
        audience, hands raised to speak, moderators bringing people up and
        sending them back (0.45)
  - [x] **Watch together**: a video played in step for everyone in the
        call, play, pause, skipping and stopping anyone's and everyone's,
        shared over the call's data channel (encrypted with it), each viewer
        streaming it themselves (never re-encoded, nor sent through
        someone's upload): a link to a video file, a PeerTube video (its
        best file up to 1080p, or its HLS), or a video in a chat, put on
        from its own buttons. Whoever changed it last says where it's got
        to every five seconds; those who drift more than 1.5 s are moved
        back. (Streaming in from OBS, first planned here,
        was done already, 43e8e45.) (0.38)
    - [x] **Watch together from Jellyfin**: links, PeerTube and
          videos in a chat were done already; signing in to a Jellyfin server,
          picking from its library in the call, subtitles and audio tracks
          each viewer's own (0.45)
    - [x] Other open sources: PeerTube, a plain video link, a file
          uploaded to the room
    - [ ] Plex, if someone asks for it
  - [ ] Live captions from a speech-to-text model run on the server, so no
        audio leaves it; opt-in per server, off by default
- [ ] **For gamers**
  - [ ] An overlay over full-screen games: a small always-on-top strip of
        who's speaking, from the pop-out window
  - [ ] Positional voice for games that support it, as Mumble's
  - [x] **Push to talk from any app on Windows**: the key picked in
        Settings heard whichever app's focused, as Discord's is, through a
        low-level keyboard hook that never keeps the key from that app.
        Keyboard keys only, not a mouse's side buttons yet (0.38)

## 5. Accounts and security

- [x] Interactive verification with emoji (SAS): this session from
      another of ours (the verify banner, even without a backup), another
      from this one (the sessions list), and requests that come in
  - [x] Verifying other people, from their profile card, through the DM
        (theirs come in the same way)
  - [x] To one side, not a dialog: a card in the corner you can put aside
        into a pill (lit when it waits on you), so the chat or call stays
        usable while you compare; above every screen
  - [x] A request in a chat is a card, not "your client does not support
        in-chat key verification": who asked whom, Verify to pick it up
        while it's going (or anew after), or that they're verified
  - [x] QR codes: shown beside the emoji when the other side can scan
        (0.47); scanning theirs with the camera (0.48)
  - [x] Verifying is one request at a time with someone; Message and Add
        friend take up the DM already there; someone asking to join a server
        can't be missed; marking read reaches rooms not opened since starting (0.34)
  - [x] The homeserver's own bots aren't flagged as from an unverified device (0.34)
- [x] Set up recovery for accounts that don't have it (the banner and
      Settings → Secure backup), with an optional passphrase; a new
      recovery key when the old is lost
  - [x] Reset identity, for when every session and the key are lost
        ("Lost your recovery key and every other session?" under Verify:
        the password or the account page's approval, then a new key)
  - [x] **Secure backup always within reach** (9541cb4): Settings → Account security
        shows it while Miscord's still finding out whether there's a
        backup (or offline), rather than hiding it, so making a new
        recovery key is never out of sight (0.37)
  - [x] The recovery key's offered by itself after signing up (or in to an
        account without one), to copy or save as a file, and its dialog
        only closes once it's been kept somewhere (0.36)
- [x] Sessions in Settings: this one and the others with name, last seen,
      IP and verified / not verified / no encryption, inactive after 90
      days; rename, sign out (password when the server asks, the account
      page on MAS), sign out of all others. New sign-ins are named "Miscord
      on Linux" / "on Android"
  - [x] Verify another session from the list (needs interactive
        verification, below)
  - [x] Alert when a new session signs in to your account, from the
        device-list updates sync brings
  - [x] Show which app and OS each session is (Element's per-session
        client info in account data, which we write too; Synapse dropped
        MSC3852's user agents) and whether it notifies, with a switch to
        turn that off: MSC3890's silencing, heeded by the session itself,
        and its pusher switched off where the homeserver has MSC3881
  - [x] Sign out of every inactive session in one go
- [x] Message shields: unverified device, decryption failures explained
- [~] Multiple accounts, one on screen at a time as on Discord, the others
      still syncing and notifying. Nothing of one may reach another. Built;
      not yet tried on a phone
  - [x] Each account its own store, search index, cache folder and keychain
        entries, in a list of accounts; the first keeps the folder and
        entries it has, so nothing moves on updating
  - [x] Settings sorted into the account's and the device's; the account's
        carry its ID. The account's: rooms knocked on (another account
        invited there didn't ask), words added to the dictionary (synced to
        the account, so one's never go to another's), last place and reading
        positions (already by ID). The look follows whichever account is
        open, as it syncs; the rest is the device's (voice, downloads, link
        cards, quiet hours, open folders, whose IDs are the account's own).
        Kept before there could be more accounts, they go to the first
  - [x] Switching: swipe up on the profile box, or long-press its avatar
        (desktop: its menu), for the accounts with their badges and Add
        account; and at the top of Settings, beside your profile there, so
        it's where you'd look. The home screen is built afresh for the one
        picked, so no state carries over, and a share waiting for a room is
        dropped. The one left keeps syncing (its refreshed tokens saved) for
        switching straight back. Each account's name and picture for the
        switcher are kept from its own server, never fetched through
        another's. Signing in to an account already here goes back to it;
        signing out of one opens the next
  - [x] On the server rail, with more than one: the open account's picture
        above Home, a tap from the others (their mentions on it), as
        Slack's workspaces; picked from a list, not swiped through. The
        accounts dragged into the order you like, kept on the device
  - [x] Alerts: notifications from every account, each grouped and named by
        its account, a tap switching to it; the others' mentions (a count)
        and unreads (a dot) on your avatar in the profile box. While the app
        is up every account syncs; Mark as read and Reply on another's
        notification answer as that account without switching, and its calls
        ring (a plain notification on desktops). The app's badge counts them
        all
  - [x] Background checks and UnifiedPush for each account (a registration
        and pusher each; the first's the default one it had). Signing one out
        takes down its own; the periodic check stops with the last
  - [x] One call at a time across accounts: only the open one's screen is up,
        and its call goes with it, so switching asks first
  - [x] Tested against the test homeserver: two accounts in one process,
        neither seeing the other's rooms or notifications, each store's
        caches in its own folder; settings, the switcher and the alerts'
        routing in the app's tests
- [x] Settings screen: profile, emoji, sessions, account, notifications and
      privacy
  - [x] Search in Settings: pages and the settings on them by name, a
        found one scrolled to and pointed out (0.36)
- [x] Taking your data to another account (Settings → Account & security →
      Your data), on any homeserver; the IDs don't move, the data does
  - [x] Download it: one file locked with a passphrase, with the profile
        (pictures carried whole), every piece of account data (global and per
        room, from one filtered sync), the rooms, servers and DMs with what it
        takes to join them again, and optionally the message keys
  - [x] Bring it in: profile, settings (the old ID swapped for the new, the
        old account's secrets and per-device settings left behind), the push
        rules made by hand in their order, the message keys, then each room
        joined again (by ID through its servers, then its address, waiting
        out rate limits) with its tags and the like; what takes an invite is
        listed, and a DM's person can be messaged from the new account
  - [x] A readable archive: every DM's messages (and channels picked, by
        server) kept in the export, decrypted where the keys are at hand,
        edits in place and reply quotes gone; read in the app with a search,
        or saved as one web page that shows times in the reader's own zone
  - [x] With the old account still signed in: it invites the new one into
        each server (its categories too), channel, room and DM picked, with
        a note saying it's moving (a DM's invite says it's one), and where
        it may, gives it its own level and its roles in each server (their
        role rooms invite it); the new account accepts them all at once from
        Your data, a DM filed with the friend, not the old account
  - [x] Signed links between accounts: one identity key kept on the device
        (Ed25519) signs a claim for each account chosen (Your data → Linked
        accounts), published in its profile (`com.miscord.identity`); two
        accounts are linked when both carry a sound claim by the same key,
        shown on profile cards (Also them); one left off publishes nothing
  - [x] The DM handoff: from a brought-in export, a DM that takes an invite
        offers Ask back in when the accounts are linked; the other person's
        Miscord gets an encrypted to-device request, checks the old account
        was in the room and the two are linked, and offers to let the new
        one in (an invite marked as a DM); requests that don't check out
        never show
  - [x] The identity key carried in the export (locked with it), so the
        new account is linked to the old wherever it's brought in, and its
        DMs can be asked back into right away
  - [x] A merged view of your own accounts, off by default (Settings →
        Accounts): every signed-in account's DMs in one list by time, each
        marked with its account, opening one switches to it
- [x] **History for newcomers, asked for and sent on its own** (0.28; all
      of it in 0.30): joining a channel through its server left what was
      said before locked, as the SDK takes history passed on with an
      invite (MSC4268) only from whoever invited you to that room. Miscord
      asks the members who were there, and their Miscord answers, without
      anyone doing anything
  - [x] **Asking**: on joining a channel, or opening one with messages
        locked like this, Miscord asks for their keys in an encrypted
        to-device message (`com.miscord.history_request`: the room, and
        which sessions are missing) to the members most likely to have
        them: who sent the locked messages, then the server's admins.
        If nobody answers, it asks again for what is still locked, ten
        minutes on, as the channel is looked at again (0.28)
  - [x] **Answering**, by itself: a member's Miscord checks that whoever
        asks is in the channel now, that the channel lets newcomers see
        history (`shared` or `world_readable`), and that the asking device
        is signed by its owner. It then sends what it holds for that room
        and nothing else: only keys marked as shared history (MSC3061),
        in an encrypted file, with the file's key in an encrypted
        to-device message (`com.miscord.history_keys`). A short random
        wait, and a "got it" from whoever asked, so the whole channel
        doesn't answer at once (0.28)
  - [x] **Receiving**: keys are taken only for the channel asked about,
        only from a member of it whose identity checks out, and the locked
        messages open where they are. Like Element's shared history,
        they're marked as passed on ("can't confirm who sent this") (0.28)
  - [x] **Settings → Privacy**: send history to newcomers automatically
        (on by default), ask me first (a toast: "Nieminen asked for
        #general's history. Send it?"), or never. One setting for servers,
        DMs and group DMs alike; someone added to a group DM is invited,
        so they get its history through MSC4268 anyway (0.28)
  - [x] **Also with an invite**: inviting someone still uses MSC4268, so
        Element users get history from us as well. Asking and answering
        is Miscord to Miscord; with nobody on Miscord who was there, the
        messages stay locked, and say so ("Nobody who was here could send
        the history yet") (0.28)
  - [x] What can't be sent: an answer names what its sender holds that
        wasn't marked as history for newcomers, and what it doesn't have;
        the locked messages say which ("not marked as history for
        newcomers", "those who were here no longer have the keys"), and
        that history here isn't shared, or that nobody who was here is
        around. Tried on Synapse: the sender gone, the admin asked never
        had it (0.28)
  - [x] The first ask in a channel, and one a week while anything's
        locked, asks for every key members hold for it, not only what's on
        screen, and each member's answer is taken; requests kept on disk
        and answers taken for two weeks, so members who were away answer
        when their Miscord next starts; a request waiting for its owner's
        yes outlasts a restart. Tried on Synapse with nobody online at
        once (0.30)
- [x] **App lock**: a PIN, fingerprint or face to open Miscord, after a
      chosen time away; notifications say nothing while locked (Settings →
      Privacy; the PIN a salted PBKDF2 hash in the keychain, waits after
      five wrong; forgetting it signs everyone out). Android's activity is
      a fragment activity now, for the biometric prompt (0.29)
  - [ ] Tried on a real phone: the fingerprint prompt, and locking on
        leaving
- [x] **Screen security** on Android: no screenshots and a blank preview
      in the app switcher (`FLAG_SECURE`), if chosen; an incognito
      keyboard (no learning from what's typed) in the message box and
      search, on Android and iOS (0.29)
- [x] **Proxy and Tor**: a SOCKS or HTTP proxy for everything Miscord
      sends, for networks that block Matrix. Settings → Proxy, and on the
      sign-in screen before any account: off, Tor on this device (9050,
      or Tor Browser's 9150) or a SOCKS5 or HTTP proxy with a login, tried
      against the homeserver before it's saved, put in place as the app
      starts. The SDK and every other client in the core go through it,
      names resolved by the proxy; the app's own requests and the media
      player through a local relay in the core that carries them on.
      Calls can't (WebRTC), so they don't connect unless allowed, and the
      sites' own players don't play in place while it's on (0.31)
- [x] **Delete your account** from Settings, through MAS's account page
      where it allows that, said plainly first (what goes, what stays
      on others' screens). Settings → Delete account says what goes and
      what stays and asks for the username typed; a password account
      confirms with its password (and can ask the homeserver to hide its
      messages from those who hadn't seen them), an account on an
      authentication service finishes on its deactivate page (its
      account page if it doesn't list one), and Miscord signs out when
      the service ends the session (0.31)

## 6. Platforms and release

- [~] Mobile push: UnifiedPush on Android (done); APNs on iOS only with an
      Apple developer account, if enough people want it (see 1.0). No
      Firebase/Google Play Services: Android stays free of Google
- [x] Background sync and notification handling on Android
- [~] System tray, start minimised, deep links (`matrix:` and matrix.to)
  - [x] System tray on Linux, as a StatusNotifierItem over D-Bus (Plasma,
        most panels, GNOME with the AppIndicator extension; no libraries):
        a red dot while something wants us, the count in its tooltip, and a
        menu to open Miscord, set Do Not Disturb or quit. Closing the window
        leaves it in the tray (Settings → Startup & tray), and quits where
        there's no tray
  - [x] Open at login (an XDG autostart entry; the AppImage itself for
        AppImages), in the tray if chosen (`--hidden`; shown anyway when
        there's no tray to come back from)
  - [ ] Tried on a real panel: Plasma, GNOME's extension, waybar
  - [x] Mute and deafen in the tray's menu during a call, as Discord's
        (not yet tried on a real panel)
  - [x] Tray and startup on Windows: the notification area's icon (a dot
        when something wants you, redrawn after Explorer restarts), its
        menu (Open, Do Not Disturb, Mute and Deafen in a call, Quit),
        closing to it, and starting at login, hidden if asked (the Run
        key, as Discord's)
    - [ ] Tried on a real Windows
  - [ ] Tray and startup on macOS
  - [x] Tray and startup in the Flatpak: the tray knows it by its
        connection's name, and starting at login writes `flatpak run` into
        the desktop's autostart folder, which it may write to
  - [x] Deep links: `matrix:` links open in Miscord on Linux (the desktop
        file's scheme handler; a second launch hands its link to the
        running one) and Android, matrix.to too on Android (once allowed
        under "Open by default"); a room we're not in shows its preview to
        join or knock
  - [x] Deep links on Windows: `matrix:` registered for the user at
        start (unless another app has it), one Miscord at a time (another
        launch hands its link over and brings the window forward), and a
        link it was opened with
    - [ ] Tried on a real Windows
  - [ ] Deep links on macOS
- [x] Share to Miscord from other apps on Android: text, links and files
      go to a "Share to" picker (recent conversations first, then a search)
      and wait in that conversation's message box to add to and send; the
      latest conversations show in the share sheet itself (Direct Share)
  - [ ] iOS: a share extension handing its items to the same picker
- [ ] Hovering on a phone (a Samsung's S Pen, or Air view's finger above
      the glass), for looking only, never buttons that could be pressed by
      accident: who reacted over a reaction, where a link goes, someone's
      status and custom status over their avatar, the whole of a reply's
      quoted message over its quote. A mouse plugged into a phone keeps the
      desktop's hover bar
- [x] Themes: light themes, accent colour choice, following the desktop
- [x] Files where each system expects them: on Linux, accounts and message
      stores in `$XDG_DATA_HOME`, settings and themes in `$XDG_CONFIG_HOME`,
      the message and media caches in `$XDG_CACHE_HOME`, and decrypted
      attachments opened in other apps in `$XDG_RUNTIME_DIR`; the
      equivalents on Android, Windows and macOS
- [x] **Miscord on your desktop** (0.27): talking with the rest of the
      computer, both ways. Messages, rooms and bots have Matrix's own API
      on the homeserver; this is for what's on this computer only
  - [x] **Our own API**: D-Bus on the session bus on Linux, a named pipe on
        Windows, only for the user's own account; controls and counts, never
        messages. Mute, deafen, push-to-talk, leave the call; set status and
        what's playing; unread and mention counts, whether in a call and
        muted; open a room or server, start a call. Documented as Miscord's
        own, for anyone to build on (0.27)
  - [x] **`miscord-ctl`**: the API from the command line, for desktop
        shortcuts (push-to-talk on Wayland without the portal), Stream Deck
        and scripts; `miscord-ctl watch` prints events one to a line (0.27)
  - [x] **Events out**: a mention or DM, a call joined or left, muted or
        unmuted, someone ringing; for scripts and the like (an "on air"
        light through Home Assistant, music paused as a call starts) (0.27)
  - [x] **Phone calls through KDE Connect**: its telephony signals on
        D-Bus; while the phone rings or is answered, mute (or mute and
        deafen) in a voice call, or say "On the phone", as chosen, and put
        it back after (0.27)
  - [x] **Miscord as an MPRIS player**: voice messages and videos playing
        here answer media keys, Plasma's media widget, and KDE Connect's
        pausing during calls (0.27)
  - [x] **Awake during calls**: the screen saver and sleep held off
        (the portal's Inhibit, else org.freedesktop.ScreenSaver; on
        Windows, SetThreadExecutionState) (0.27)
  - [x] **The desktop's Do Not Disturb** (KDE, GNOME; on Windows,
        presenting and quiet hours, as Focus isn't told to apps) followed by
        ours, and Plasma's following ours if chosen; locking the screen
        idles at once (0.27)
  - [x] KRunner (rooms and people from Plasma's launcher), Windows'
        taskbar preview buttons (mute, deafen, leave) and jump list, the
        launcher's right-click actions on Linux (0.27)
- [x] **KDE's title bar in Miscord's colours** (asked for 2026-12-17), as
      Windows' is: a KDE colour scheme written from the theme, which KWin
      is asked to draw it in (Wayland: `org_kde_kwin_server_decoration_palette`;
      X11: `_KDE_NET_WM_COLOR_SCHEME`). Still KDE's own decoration. Not yet
      seen on a real Plasma desktop (0.38)
- [x] **Windows 11's title bar in Miscord's colours**: the caption the
      rail's colour, its text the theme's and the window's border its
      hairline (DWM's caption, text and border colours), light or dark
      as Miscord is rather than as Windows is; the native caption kept,
      so snap layouts still show on the maximise button. Windows 10 gets
      the dark or light caption. Not Mica, as no theme of Miscord's is
      see-through; and the main window only, not room windows yet (0.38)
- [x] **Useful words in the title bar, your choice of them** (asked for
      2026-12-17): unreads, channel, server, call, account, in Settings →
      Appearance → Window title, on Linux and Windows (0.38)
- [x] **More than one window** on desktop (0.35)
  - [x] A channel or DM opened in a window of its own (its menu, or
        Shift+click), with its own composer, threads and members; closing
        it puts nothing away (0.35)
  - [x] Which windows were open, and their sizes, kept for the next start
        (where is the desktop's to say on Wayland) (0.35)
  - [ ] Windows and X11 too, as the call's pop-out has only Wayland now;
        where a second window can't open, the button isn't offered
        (where one fails to open, the button goes; left off on Windows,
        where Flutter's windowing starts with the app and a missing piece
        would stop it starting, and X11, black under Xvfb, until each is
        tried on a real machine) (0.35)
  - [ ] **Channels in their own windows on Windows and X11**: tried with
        `MISCORD_MORE_WINDOWS=1` (docs/windows.md) on a real Windows, then
        on for everyone there (0.36)
- [x] **Accessibility** (0.33)
  - [x] Every button, icon and picture labelled for screen readers
        (TalkBack, Orca, Narrator), with what it does rather than what it
        looks like; messages read as one item (who, when, what, reactions)
        and new ones announced in the open channel (0.33)
  - [x] The keyboard reaching everything on desktop: a visible focus ring,
        Tab order that follows the screen, Escape out of every dialog and
        panel, and shortcuts listed (Ctrl+/) (0.33)
  - [x] Large text (the system's scale up to 200%) checked on every screen
        and in the screenshot tests, nothing cut off or overlapping (0.33)
  - [x] A high contrast theme, and every theme's text checked against its
        background (WCAG AA) (0.33)
  - [x] Reduced motion followed: effects, animated emoji and GIFs still
        when the system asks (0.33)
  - [x] Tested by a semantics check over every screenshot screen, so new
        screens can't come in unlabelled (0.33)
- [x] **Ready to translate** (0.33)
  - [x] Flutter's localization with ARB files, and every string the app
        shows moved into them (plurals and dates by locale); the core's
        messages that reach the screen given codes the app words
        (repeating events' descriptions stay English for now) (0.33)
  - [x] The language chosen in Settings, following the system by default (0.33)
  - [x] A page on how to translate (docs/translating.md) (0.33)
  - [ ] Translations given by anyone, through Weblate (free for open
        source projects): the project made there; the translations
        themselves come as people give them (0.33)
- [x] Release builds: AppImage (x86_64, aarch64) and signed Android APKs,
      drafted as a GitHub release from a `v*` tag
  - [x] A profile-mode AppImage beside each release for x86_64 Linux, for
        DevTools (docs/problem-reports.md) while Miscord's young (b5bcb35) (0.37)
  - [x] Releases announced in a Matrix room through a hookshot webhook (0.34)
  - [x] Checked before they go out: every native library in the APKs
        needs only what's in them or in Android (0.45.1), each release's
        APK opened on an emulator and the release stopped if Miscord
        closes itself or never draws (0.46), and every DLL Miscord loads
        on Windows in its folder or Windows (0.46)
  - [x] SHA256SUMS signed with Miscord's own Ed25519 key (the
        UPDATE_SIGNING_KEY secret) as SHA256SUMS.sig (0.46)
- [x] Settings → About: the version (also at the foot of Settings, with
      the system, to copy into a report), links to the release notes, the
      source and issues, and every open-source licence: Flutter's and the
      Dart packages', the Rust crates' and the C libraries in LiveKit's
      WebRTC (`scripts/rust-licenses.py`), the Inter font and emoji data
- [x] What's new: a card on the first launch after an update, and the
      notes for this version in Settings → About. Bundled with the app (no
      fetch), written once and used for the GitHub release too
      (`app/assets/notes/<version>.md`); never on a new install
- [x] Update check for the AppImage (and the Windows zip): at most once a
      day, can be turned off (Settings → About, with "Check now"), a banner
      with the notes and a link to the release
- [~] Self-updating everywhere, or as close as each OS lets us: the banner's
      Download becomes "Update and restart", with progress, asking first in
      a call; each download's SHA-256 (GitHub gives it) and our signature
      checked before anything's swapped; the release page as the fallback
  - [x] AppImage in place: the new file downloaded next to `$APPIMAGE`
        (through any link to it), checked against the release's
        SHA256SUMS, renamed over it (atomic, fine while running); Restart
        starts a detached shell that waits for us to quit (one Miscord at a
        time) and opens it with the old mount's paths taken out of the
        environment. Asks first in a call; the release page when the folder
        isn't ours to write (`/opt` and the like) or anything fails
  - [x] Update info and `.zsync` files from appimagetool, so Gear Lever
        and AppImageUpdate fetch only what changed, and so does Miscord's
        own updater (zsync.rs, whole if that fails): 0.44 to 0.45 would
        have been 62 MB of 154 (0.46)
  - [x] Our own signature over the release's checksums, checked before
        any update's put in place, AppImage or Windows (0.46)
  - [x] Windows (0.33, by the installer, with winget; the zip still
        downloads by hand): rename the running `Miscord.exe` aside (Windows allows
        that, not overwriting), unpack the new files, restart, delete the
        old on the next start; later an installer (MSIX or Inno Setup) that
        updates itself the same way, and winget
  - [ ] macOS, once there's a build: Sparkle, the usual way Mac apps update
        themselves (signed, notarised)
  - [ ] Android: Obtainium for now; IzzyOnDroid or our own F-Droid repo so
        the store app updates it (below); an in-app "Update" that hands the
        new signed APK to the system installer, for side-loaded installs
  - [~] Linux packages (AUR, .deb repo): left to their package
        managers, the check saying where to update rather than downloading
  - [x] The Flatpak bundle: the check tells of a newer release, and its
        page has the new bundle; it never puts one in place itself
- [ ] Android through IzzyOnDroid (takes our signed APKs from the GitHub
      releases, so installs keep updating); F-Droid's main repository later
      (they build and sign it themselves, so it's a separate install).
      Obtainium works now. No Play Store
- [~] System packages for Linux, next after 0.24: Debian first (a .deb
      and an apt repo; the user's preference), then Fedora/Bazzite (.rpm or
      a COPR), Arch (AUR) and Gentoo (an overlay), each using the system's
      libraries and its WPE WebKit; the AppImage stays for everywhere else
  - [x] A .deb for amd64 and arm64 with each release, built on Debian
        stable against the system's libraries (GTK, WPE WebKit, libmpv) (0.33)
  - [x] An apt repository on GitHub Pages, signed with a key of its own,
        so `apt upgrade` brings new releases; the update check says to use
        it rather than downloading (0.33)
  - [x] Installed and run in a Debian container, by CI (0.33)
- [ ] More packaging: macOS dmg, TestFlight (the Flatpak, the Debian
      package and the Windows installer are done)
- [x] **A Windows installer** (0.33)
  - [x] An installer (Inno Setup) per user, no admin needed: Start menu,
        `matrix:` links, starting at login, and uninstalling cleanly (0.33)
  - [x] Updating itself as the AppImage does: the new installer downloaded,
        its checksum checked, run quietly, and Miscord restarted (0.33)
  - [x] winget's manifest, submitted with each release (0.33)
  - [ ] Accepted by winget: Microsoft's validation couldn't start the
        0.37 installer, as Miscord needed the C++ runtime a clean Windows
        lacks; it ships beside miscord.exe since 0.46. Done when a
        submission passes
- [ ] macOS, later (audited 2026-12-09; about a day for a first build, a
      day more for cameras): voice through cpal (CoreAudio, as iOS and
      Windows), screen sharing through WebRTC's capturer, call video through
      the iOS texture (`ios/Runner/VideoTextures.swift`, built for both),
      cameras through AVFoundation; the runner unsandboxed for direct
      download, with a menu bar item for the tray, the Dock badge, `matrix:`
      links and a LaunchAgent to start at login; notifications' macOS
      settings. Unsigned without a paid Apple account: "Open Anyway" in
      Privacy & Security the first time, and the legacy keychain asking
      again after each update. No self-update; push-to-talk, turning other
      apps down and the call pop-out stay Linux's. Built on a macOS 26
      runner, Apple Silicon only
- [x] The app icon, with eight to pick from in Settings → Appearance: on
      Linux a `.desktop` file in `~/.local/share/applications` overrides the
      installed one (a file of the person's own keeps everything but its
      icon, which comes back); on Android one launcher alias per icon
- [x] The taskbar shows the picked app icon too: xdg-toplevel-icon-v1 on
      Wayland (KDE Plasma), the window icon on X11. The black and white
      icons (`assets/desktop/task-*`) are the system tray's
- [x] App icons elsewhere: iOS alternate icons (`setAlternateIconName`, the
      system says it changed); macOS the Dock icon while running; Windows
      the window icon and the Start menu's, desktop's and pinned taskbar
      shortcuts' (an .ico of the picture under %LOCALAPPDATA%\Miscord)
- [ ] macOS: a Dock tile plug-in, so the picked icon shows while Miscord
      isn't running too
- [x] CI: Rust tests and clippy, Flutter analyze and tests with screenshot
      diffs
- [~] **Quiet while idle**: Miscord redraws in bursts every few seconds
      with nothing changing, even minimised (seen 2026-12-16 on 0.35,
      26% of a core on average). Found: each decorated avatar played on
      its own clock; now they play only on hover and as a message lands
      (b7a8cbf). Left: seen quiet on the real desktop,
      or the profile AppImage showing what else (0.37)
  - [x] **Lighter on the processor** (0.48, measured with
        `tools/anim_bench`): decorative animations at 30 frames a second on
        shared frames, paused out of focus, each in its own layer; the
        server list built once for a burst of changes and reading only the
        rooms sync brought something for; pictures decoded at the size
        they're shown; the member list built as it scrolls; presence,
        hierarchies and call leftovers asked about far less often
  - [x] Active Now asking only about friends who are online, where the
        server keeps presence, and one coming online at once (0.50). What
        someone plays is in their profile, which sync doesn't say has
        changed, so online friends are still asked each minute. The DM
        and channel lists already lay out only the rows in sight
- [x] **Crash and error reporting, if you choose** (0.33)
  - [x] Crashes and errors kept on the device (the Rust panic, the Dart
        error, the last lines of the log), with nothing sent (0.33)
  - [x] On the next start, or in Settings → About: see exactly what would
        be sent, take out anything, and send it, as a report to our own
        collector (Sentry's protocol, the PROBLEMS_DSN secret) or a
        prefilled GitHub issue; never automatic unless you turn that on (0.33)
  - [x] Message text, names, room and user IDs and homeservers taken out
        before anything is kept (0.33)
  - [x] GlitchTip in the box (`GLITCHTIP=true`, at `problems.<domain>`),
        to be that collector (0.48)
- [ ] **A website for Miscord**: what it is, screenshots, downloads (from
      the GitHub release, with the right file picked for the visitor's
      system), the changelog from `app/assets/notes`, and signing up for an
      account on a Miscord homeserver. All but the email sign-up below are
      done (0.48, in `box/signup`)
  - [ ] Signing up starts with an email address and nothing else: a
        confirmation code goes to it, and only once the code is entered
        does the visitor pick a username and set their own password. No
        account, and nothing held for one, until the address is confirmed
  - [ ] Against bots: codes that expire and are single use, rate limits by
        address and IP, refusing throwaway email domains, and a honeypot
        field; a captcha only if those aren't enough (MAS can take a
        self-hostable one)
  - [ ] Built on MAS rather than beside it: the confirmed address gets a
        single-use registration token for MAS (`REGISTRATION=token`), or
        MAS's own sign-up page is themed to the site's look if its email
        code step can come first. Either way the accounts live in MAS,
        with password reset and email change as now
  - [ ] Part of the server in a box (`WEBSITE=true`), served by Caddy on
        the bare domain, so anyone running a box gets the same sign-up page
  - [ ] Open sign-up without an invite code (`SIGNUP=open`): the box's
        sign-up page takes anyone, behind its proof-of-work, honeypot and
        per-address limits plus the email confirmation above, and makes each
        account with a token of its own; MAS's own registration page stays
        closed, so there's no way in without those. Today
        `REGISTRATION=open` opens MAS's page with none of them. Waits on
        mail hosting for the box (asked 2026-12-18)

- [~] **Sailfish OS, natively** (`app/sailfish`; started 2026-12-23, an
      RPM with every release since 0.49): Miscord on its own Qt 5.6
      Flutter runner, Flutter's release engine built from source in CI
      (`sailfish-engine.yml`), the Rust core and libmpv cross-built
      against the SDK's sysroot. Seen working on a Jolla phone: drawing,
      touch, the keyboard, the notch, the cover (unreads, the call),
      notifications that open their conversation, files picked, copy and
      paste, sharing both ways (Miscord in other apps' share menus),
      checks for messages while closed (keepalive), and video (libmpv on
      the phone's own ffmpeg, drawn by the runner as media_kit's video
      half). An update restarts a running Miscord as the new version
  - [ ] The camera (Qt Multimedia or droidcamsrc; Sailfish has no V4L2):
        scanning QR codes, video in calls
  - [ ] Calls tried on the phone: sound in and out, the earpiece and
        Bluetooth
  - [ ] OpenRepos and Chum, then Jolla's store (no Flutter app is known
        to have been accepted there yet)

## 7. What other apps have

From a survey in December 2026 of Discord, Slack, Telegram, WhatsApp,
Signal, Element, Zulip, iMessage and Guilded's leftovers, against this
roadmap. Only what isn't planned above yet. **[C]** works in the client
alone; **[B]** needs the server in a box (a bot, a module or its config);
spec proposals named where Matrix already has one, so other clients see
the same thing. Within each group, the most wanted first.

**Messages**
- [~] **Media posted together, shown together** [C] (asked 2026-12-26):
      thirty pictures in a row are one post, not thirty
  - [x] A mosaic (0.50): a person's pictures and videos sent one after
        another, with nothing else between, are one tile in the first's
        place, laid out by how many (two side by side, one large beside
        two, rows of two and three, "+N" on the eighth). Works for
        anything that arrives that way: other Matrix apps' batches, and
        Discord's several-attachment messages over the bridge. One with a
        caption, reactions, a reply or a thread stands on its own, so
        those stay on it; GIFs too, so they play. Not where media is
        blurred, nor in threads
  - [x] A picture's own menu inside a mosaic (0.50): long-press or
        right-click a tile for that one's menu (reply, delete, react…);
        the mosaic's own is its first message's
  - [x] A viewer that goes through them (0.50): swipe, or arrow keys, from
        one to the next, "3 of 30", a strip of little previews, opening or
        saving the one shown, and on past the group through the channel's
        other media loaded
  - [x] Each channel's media (0.50): every picture and video in it as a
        grid, newest first, from the header's pictures button, loading
        older messages as it's scrolled (a long stretch of talk a little
        at a time, "Look further back"), opening into the same viewer
  - [ ] Galleries from other apps (MSC4274, `dm.filament.gallery`, which
        matrix-sdk reads and sends behind `unstable-msc4274`) shown the
        same way. Miscord keeps sending one message each, which every app
        shows, until the main apps show galleries
- [x] **Polls** [C]: Matrix's own (`m.poll`, MSC3381, which Element and
      others already show), made from the + by the message box. Single or
      multiple choice, results hidden until it ends if asked, and an end
      time (`com.miscord.poll_ends`), as WhatsApp's timed votes, ended on
      time by a delayed end event its maker schedules. Every app surveyed
      has polls
  - [x] Anonymous votes [B]: counted by a service in the box
        (`box/polls`, `POLLS=true` by default) instead of in the room's
        history; the room sees only totals, each voter their own vote.
        Found in the client well-known (`com.miscord.polls`); voters prove
        who they are with OpenID tokens, membership checked by Synapse
        (MSC4502), so people from other servers vote too
- [x] **Send later** [C/B]: pick a time from a long press (or right-click)
      on Send (as Telegram, Slack and iMessage do). Sent by the homeserver
      with MSC4140's delayed events, so it goes out with Miscord closed; the
      box holds them up to 30 days. A line above the box per channel or
      thread lists what's waiting, to change, send now or cancel; encrypted
      ones are read back on the device. Without them (or past the server's
      longest delay), held on the device with a warning. Files can't wait yet
- [x] **Forward a message** [C]: from its menu to up to five channels or
      DMs at once, with a comment, marked "Forwarded from Mira in #general"
      (MSC2723's `forward_info`, kept through forwards of forwards). As
      edited, without its mentions; files re-sent without uploading again
      (Discord, Telegram, WhatsApp, Signal)
- [x] **Silent messages** [C]: `@silent` first, or "Send silently" from a
      long press on Send, as on Discord and Telegram: no notification for
      anyone using Miscord, though a mention still reaches their inbox. A
      `com.miscord.silent` flag, read on the device after decryption (every
      Miscord notification passes through it, pushes included); other apps
      notify as usual
- [x] **Save for later and reminders** [C]: bookmark a message (Slack's
      Later, Telegram's Saved Messages) from its menu into Saved, beside
      Mentions, kept in account data (`com.miscord.saved`) so it's on every
      device; "Remind me…" brings it back as a notification on every device
      running Miscord, or as it next starts. Later: a delayed event to
      yourself, so a closed phone hears it too
- [x] **Unreads view** [C]: under Mentions on Home, every unread
      message across channels and DMs in one scroll, grouped by where it
      is (the newest first, muted ones left out as in the sidebar), with
      "Mark read" per room and "Mark all read" (Slack's Unreads, Discord's
      inbox). Worked out on the device from the event cache, so encrypted
      rooms count; a room with more than the device holds says the rest
      are in the channel
  - [x] **Catch up** (0.30): Unreads grown into a place to catch up
    - [x] **Messages as they look in the channel**: pictures, embeds,
          replies, reactions and formatting; react, reply or open the thread
          in place; tapping one jumps to it in context (0.30)
    - [x] **Most important first**: DMs and mentions, VIPs, followed threads
          with new replies, then channels by server; chips for one server,
          DMs only or mentions only (0.30)
    - [x] **A channel at a time**: "Done" marks it read and moves on, with
          Undo; swipe on phones, J / K / E on desktop; marking read as you
          scroll past, if chosen (0.30)
    - [x] **Welcome back**: after a long time away, Home says how much is new
          and where, with a way in; Catch up is on Home in place of Unreads,
          and in the title bar (0.30)
    - [x] Catch up in reach on a phone: the Home icon marked while it has
          something, as a server with something unread is; its icon no longer
          draws a dot of its own (0.34)
- [ ] **Translate a message** [C/B]: from the message menu, into your
      language; on the device with Firefox's Bergamot models (nothing
      leaves it), or the box's LibreTranslate if its admin turns it on.
      Optionally, translate a whole channel as it comes in.
      Shelved 2026-12-18 to think over the approach (the user). Found:
      Opus-MT runs in candle but is ~300 MB a direction (not ultralight);
      Firefox's tiny models are ~17 MB a direction (MPL, 84 directions,
      X↔English, pivoting through English) but need Bergamot's engine in
      Rust (Marian's binary format with intgemm 8-bit weights, a 6-layer
      encoder, a 2-layer SSRU decoder, sentencepiece); the box's
      LibreTranslate is quickest but sends the text to the box
  - [x] **The language a message is in**, found on sending and sent with
        it unseen (`com.miscord.lang`), so Translate can be
        offered only when it's not yours; left off when the text is too
        short or mixed to say for sure (0.25)
- [x] **Voice message transcripts** [C], on the device in the
      Rust core first (the user, 2026-12-18: Rust is fine if the models
      are ultralight and never on the main thread). Done: Whisper tiny,
      8-bit, for candle (42 MB model, 44 MB with its vocabulary), fetched
      on first use from Hugging Face at a pinned revision, checked against
      its checksums; libopus decodes the Ogg Opus straight to 16 kHz; two
      threads of its own, one at a time; each 30-second window encoded at
      its own length (a third of the time, about 170 MB at most instead of
      300). Kept in the store by the file. Not yet tried on a phone. The
      box's Whisper isn't needed for now (0.41)
- [x] **Steal an emoji** [C]: tap a custom emoji or sticker in a message
      to see it big, its name and its pack, and add it to yours or a server's
      you run (the most used Discord bot feature there is); from there, the
      whole pack. Encrypted stickers stay where they are: a pack can only
      point at a picture anyone may fetch
- [x] **Checklists** [C]: a message whose items anyone (or only the
      sender) can tick, as Telegram's, with relations like poll answers;
      the task tracker (section 2) can collect them (0.39: the message's
      `com.miscord.checklist`, its body a Markdown task list for other
      apps; ticks are `com.miscord.checklist.tick` references)
  - [x] **Checklists, finished**: its sender adds items to its end (an
        edit, new IDs so ticks stay with their items); who ticked each, by
        name, where anyone may tick (0.44)
- [x] **Message effects** [C]: `/confetti`, `/fireworks`, `/hearts`,
      `/snowfall`, `/rainfall` and `/spaceinvaders` over the chat as the
      message comes in, sent in Element's message types and set off by the
      same emoji (🎉), so they cross between the two; off with Reduce
      motion or its own switch in Appearance
- [x] **Disappearing and view-once media** [C]: a timer per room, or a
      picture that opens once (Signal, WhatsApp, Telegram), in MSC2228's
      and MSC4425's fields. Said plainly that another app may keep it
- [x] **Carry on where you left off**: drafts and where you were reading,
      from one device to the next (calls moved in 0.35). Sealed in account
      data (`com.miscord.drafts`, `com.miscord.reading`) with the private
      settings' key, newest first, a sent draft or a room read to the end
      kept as such so an older copy doesn't come back (0.36)
- [ ] Live location for a while, MSC3489 as Element shares it (a map card
      that moves), for meet-ups
- [x] **Read aloud** [C] (agreed 2026-12-28, in 0.52): `/tts` messages, read to
      those who've let them be, and a channel or DM read to you as it
      comes in (for gaming with a headset on, or for anyone who'd rather
      listen). The system's voices on the device first, so no text
      leaves it; Piper (English word list, no GPL espeak-ng) next
- [x] **Data saver** [C] (agreed 2026-12-28, in 0.52): on mobile data (or always),
      no GIFs or videos playing by themselves, smaller previews and
      pictures until tapped, link cards without pictures, and calls'
      video at a lower quality; a phone's metered network found by itself

**Servers**
- [x] **Forum channels** (from "Later" below, since people use them): a
      channel of posts, each a thread with a title, tags from the channel
      (in its state), sorted by activity, a gallery look for media
      channels. Shown as plain threads in other apps
- [x] **AutoMod** [B]: rules per server in its settings: blocked words and
      patterns, links (but to allowed domains), invites to elsewhere, mass
      mentions. Each deletes, warns or tells a moderators' channel. Kept in
      `com.miscord.automod` on the server; enforced by the box's own bot
      (`box/automod`), offered under Bots and added to the whole server from
      AutoMod's settings. It can't read encrypted channels
  - [ ] Later: a timeout as an action (through the roles' timeouts), new
        accounts posting links
- [x] **Join gate** [B]: Discord's membership screening. Newcomers read the
      rules and agree before they can post, optionally waiting some minutes
      too. The rules in `com.miscord.join_gate` on the server; agreeing puts
      `com.miscord.agreed` in their own membership there (put back by
      Miscord when the homeserver drops it); Miscord keeps the box away till
      then, and AutoMod's bot deletes anything posted before, encrypted
      channels included
  - [ ] Later: an account older than N days (needs the homeserver's admin API)
- [x] **Message requests** [C]: DMs and invites from people you share no
      room with go to Message requests, pictures and topics hidden, with
      Accept, Delete and Report as spam (a room report, then declined and
      the sender blocked), not notified nor counted in the badge (Signal,
      Discord, Instagram); invite spam is Matrix's worst
  - [x] MSC4155's invite filtering where the homeserver has it, which the
        box can turn on (its fields are still moving)
- [x] **Follow an announcement channel** into a channel of your own
      server, as on Discord [B]: a bot reposts each announcement, with
      where it's from (0.39, the Workflows bot)
- [x] **Voice channel status** [C] (0.37): a line under a voice channel saying
      what it's for right now ("ranked grind", "watching Dune"), set by
      whoever's in it; in its state
- [x] **A label of your own in a server** [C]: free text beside your name
      there ("DM for builds", "EU"), not a role; Telegram, WhatsApp and
      Signal all added member tags in 2026. In your member event (0.39:
      `label` in the server profile's `com.miscord.server_profile`, 24
      characters, in the server's and each channel's membership; shown
      in the member list and as a message header piece)
- [x] **Docs channel** [C]: pages in Markdown, kept in the room, editable
      by a role, for rules, guides and FAQs (Slack canvases, Guilded's
      docs); others see links. Live co-editing later (0.39: each page a
      `com.miscord.doc_page` state event keyed by its ID, written by whoever
      may send state, moderators by default; the channel marked on the
      server's link with `com.miscord.docs`)
  - [ ] Later: pages end-to-end encrypted (as messages, or encrypted
        state once there's an MSC); a page's history; links to a page
- [x] **Server insights** [B]: for admins, joins and leaves, who's
      active, busy channels and hours (Discord's Server Insights), from
      Synapse's admin API; counts only (0.39: counted on the device over
      30 days from the server's membership and its channels' history,
      who and when only, up to 3,000 events a room)
- [ ] Small games in voice channels, as widgets everyone in the call
      plays together (Discord's Activities): our own, chess and a drawing
      game first

**Calls**
- [x] **Picture-in-picture on Android** [C]: a call, a stream or a video
      keeps playing in a small window over other apps
- [x] **Raise a hand and react in a call** [C] (0.37): MatrixRTC's reactions and
      raised hands as Element Call sends them, so they show in both
  - [x] Element Call's sounds for raised hands and reactions: played as
        it plays them (someone else's hand going up, every reaction), our
        own sounds rather than its (some are Pixabay's, the rest AGPL), the
        soundboard's where a reaction has one, with the chimes (0.38)
- [x] **Call links** [B]: a link anyone can join a voice channel's call from
      in a browser, without an account, for an evening with friends not on
      Matrix (Signal, Element Call), from the channel's menu. The box's own
      service (`box/calllinks`) serves a small page on LiveKit's browser SDK
      and gives guests a token for that one call; members see them by the
      name they chose, marked a guest. Links last an hour to a week and can
      be ended. Not for encrypted channels, whose keys guests can't get
  - [ ] Later: guests in the sidebar's list of who's in a call
- [ ] **Streamer mode** [C] (agreed 2026-12-28, in 0.52): while sharing a screen,
      or when OBS or another streaming app is running (or by hand), hide
      what a stream shouldn't show: DM and notification text, invite and
      call links, server addresses, Matrix IDs, email and the recovery key.
      A mark on the user panel while it's on; on by itself or asked first
- [ ] **A jukebox for voice channels** [C] (agreed 2026-12-28): a shared
      queue of music everyone in the call hears in step, from Jellyfin or
      Navidrome, or links; anyone adds, the channel's managers can skip
      and clear. Watch together's syncing underneath, sent as the call's
      own sound apart from voices, each person's volume their own. Fills
      the gap Discord's music bots left when YouTube shut them down
- [ ] **Games and a whiteboard in calls** [C] (agreed 2026-12-28): played
      inside a voice channel, beside the tiles: a shared drawing board, a
      draw-and-guess game, trivia, chess. Matrix widgets, so Element's
      people can join in; close to "Apps in servers" in section 2. After
      1.0: the biggest of these

**The box, for everything else**
- [x] **Bigger uploads, the box admin's**: `MAX_UPLOAD` in `.env` (100 MB
      now), with how long media is kept (0.42)
- [ ] Virus scanning of uploads, optional: matrix-content-scanner in front
      of the media repository, as Element's paying customers get
- [ ] A catch-up summary, optional and off by default: "what did I miss"
      over a channel, by a local model on the box (Ollama), only in
      unencrypted channels, nothing sent anywhere else (Telegram, Slack
      and Discord do this with someone else's AI)
- [x] **One inbox**: Signal, WhatsApp, Telegram and Slack bridges in the
      box (`BRIDGES=` in its .env, mautrix's bridgev2 bridges with double
      puppeting), each person signing in to their own from Settings →
      Other chat apps through the bridge's provisioning API with their own
      access token (`com.miscord.bridges` in the well-known); QR codes,
      codes to type and fields to fill in. Slack's web-page sign-in (the
      cookies step) is still to come (0.36)
- [~] **Texts (SMS and RCS) from an Android phone**, asked for by the
      brothers (2026-12-26). Done (0.50, not yet tried with a phone): the
      bridge in the box, paired from Settings → Other chat apps by its QR
      code, with its own space (`personal_filtering_spaces`), which Miscord
      shows as a server. Left: the rail's own Messages list below, the
      switch per bridge, and the Google account sign-in (a web page's
      cookies, as Slack's). Planned: mautrix-gmessages in the box
      (`BRIDGES=gmessages`, bridgev2 like the others), each person pairing
      their own phone's Google Messages from Settings → Other chat apps
      (its QR code, or Google account sign-in with the emoji match). Texts
      then reach every Miscord, desktop included, as any room does; the
      phone needs Google Messages as its texting app and has to stay
      online. Group texts too. Their own place on the rail: a Messages
      icon, there once someone has paired, listing their text
      conversations like the DM list (newest first, unread counts,
      search, a new text to a number or a contact); any of them can be
      pinned to the rail like a DM. Known by the bridge's `m.bridge` state
      (MSC2346, protocol `gmessages`), not by name. Settings → Other chat
      apps becomes the one place for every bridge: signing in and out, a
      "Its own place on the rail" switch for each (on for texts; off for
      the others, whose chats stay with the DMs), and each one's
      notifications. Why not a bridge on the phone itself: Android lets no
      other app at RCS, so one could only carry plain SMS

**Ahead of its time**
- [ ] **AI on the device, private by default and off until chosen**:
      alt text written for pictures (you check it before sending),
      search by meaning over the local index, notifications ranked by
      what you open (with the cadence above), and the summaries,
      translations and transcripts from section 7; on the device or
      the box, never a third party's cloud
- [ ] **Plugins, supported**: a sandboxed way to add to Miscord (WASM),
      reviewed and listed in Settings, so nobody needs a modified client
- [ ] **Offline and on the local network**: chat in the same house or at
      a LAN party with no internet, synced to the server when it's back
      (long term)

## Maybe later

Ideas worth keeping that wait until the list above is shorter. None
just now: the Sailfish port moved up to section 6 once it began.

## After that: linked channels, for developers as much as gamers

For once the sections above are done.

Channels that bring in what's happening elsewhere: repos, feeds, game
servers. Ideas from looking at Discord, Guilded (shut down Dec 2025, its
planning tools now up for grabs), Root, Zulip, Stoat (ex-Revolt) and the
Matrix ecosystem. **[C]** works in the client alone; **[B]** needs a bot or
bridge (matrix-hookshot does GitHub/GitLab/Jira/RSS/webhooks, with its
config in room state), which a Miscord homeserver would ship.

- [x] **Link cards for code** [C]: GitHub/GitLab/Codeberg issues, PRs and
      commits as cards (state colour, author, labels, comments, +/− for
      commits), and `#L10-L20` file links as highlighted snippets from the
      raw file; asked from the device, kept 10 minutes, backing off when
      GitHub's 60 an hour run out; a switch in Settings → Privacy
  - [ ] CI checks on pull requests (another request per card), and
        self-hosted GitLab and Forgejo (which hosts to trust?)
- [x] **Linked accounts on profiles** [C] (0.41, as Connections): GitHub, Steam, Mastodon, Twitch,
      a website, in MSC4133 profile fields (Matrix 1.16); a ✓ when the
      other side links back (the MXID in a gist, bio or `rel=me`)
- [x] **Rich presence, "Playing…"** [C]: MSC4544 (other clients already
      speak it), and on desktop a Discord-RPC-compatible listener (as
      arRPC does) so games that only talk to Discord show up too. In 0.26
- [x] **Feed channels** [B] (0.40): RSS/Atom, a repo's releases, a status page,
      through hookshot; "Add feed" when making a channel, articles as cards
- [ ] **Repo channels** [B]: a channel linked to a repo
      (`com.miscord.channel.link` + a hookshot connection): Feed, Issues,
      PRs, Releases tabs and a CI status pill in the header; actions
      (re-run, close) later. An issue per thread, as Zulip's topics
- [x] **Webhooks** [B] (0.40): "Create webhook" in channel settings, as on
      Discord, through hookshot's webhooks, so any CI, monitor or game
      server that can POST can post
- [x] **Game server status** [B] (0.40): a bot asks Minecraft / Valve (A2S)
      servers and keeps players, map and up/down in room state; a
      "🟢 12/20" pill and a copy-connect button
- [x] **Looking for group** posts (0.41): a game, slots and a time on a thread's
      root, "Join (2/5)", expiring by themselves; with the raid planner
- [x] **Twitch/YouTube live** notifications [B] (0.41, with an admin's own
      keys; and the OBS Live mark), and live members to the top of the
      list (0.42)
  - [x] **Live members to the top of the member list** while they stream
        (0.42)
  - [x] **Twitch/YouTube live alerts with the admin's own keys**: a "Live
        alert" workflow where a server admin pastes their own Twitch client
        ID and secret and/or YouTube key once (none ship with Miscord or the
        box, and nobody else's are used). The bot keeps the keys privately,
        not in the workflow settings every member can read, and shows them
        only as "set". A post when a chosen channel goes live. The user won't
        use it themselves but wants it there for others. Done: keys through
        `/workflows/keys` (OpenID, the workflows' level), kept in the bot's
        account data; Twitch's Helix streams a minute, YouTube's uploads
        every five. Not yet tried with real keys (stand-ins in the tests) (0.41)
  - [x] **A keyless "Live" mark** by a member's name, from OBS streaming
        on their own computer, as games already show (agreed 2026-12-18):
        obs-websocket 5 on 127.0.0.1:4455, its password kept on the device
        alone; published as a `com.miscord.live` entry beside MSC4544's.
        Not yet tried against a real OBS (a stand-in server in the tests) (0.41)
- [~] **Miscord server in a box**: one compose stack with a homeserver,
      MAS, LiveKit, hookshot, Draupnir and maubot, so "needs a bot" means
      "already there"; and an "Add to server" flow for bots (invite, raise
      to the level it needs, open its settings widget), with bots
      publishing their `/` commands for the composer to suggest
  - [x] The core, in `box/`: Synapse + Postgres, MAS (registration by
        token, open or closed), LiveKit with Element's JWT service as an
        application service (membership-checked call tokens, leaves sent
        for dropped phones), ntfy for UnifiedPush and Caddy for
        certificates and `.well-known`; `setup.sh` writes the secrets and
        configs from one `.env`, `smoke.sh` checks it from outside (sign-in,
        a call token, refusal outside the room, push), `manage.sh` for
        accounts and registration tokens. Tested on one machine
    - [ ] On a real host and domain, with Miscord on a phone (calls,
          ringing, push)
    - [x] Email through SMTP, optional: with it, signing up confirms an
          address and forgotten passwords are reset by email. Tested
          against a local mail server, with and without a login
    - [x] Draupnir, optional (`DRAUPNIR_MANAGER`): setup makes its account
          (rate limit lifted with a one-off admin token) and Draupnir its
          management room. Tested: a protected room, a ban list, a ban
    - [x] Draupnir's Synapse module (synapse-http-antispam), in a Synapse
          image built from `SYNAPSE_IMAGE`; failing open. Tested: with
          BlockInvitationsOnServerProtection, an invite from a user banned
          for spam refused and others let through, invites going through
          while Draupnir is down, the block kept over its restart
    - [x] hookshot, optional (`HOOKSHOT=true`): webhooks under the
          homeserver's own name and RSS/Atom feeds, for this server's users.
          Tested: a webhook POSTed to through Caddy, a feed, connections
          kept over a restart, turned off and on
    - [x] hookshot in encrypted rooms: Valkey (Redis) for its cache, its
          device made by Synapse (MSC4190, as MAS has no appservice login).
          Tested: a command, its reply, the admin DM and a webhook's post all
          encrypted, the same device after a restart and after off and on
    - [ ] hookshot's GitHub and GitLab (an app each, set up by the admin)
    - [x] maubot, optional (`MAUBOT=true`): its page under the homeserver's
          name, `./manage.sh bot NAME` for bot accounts (rate limit lifted;
          Draupnir's goes through it too). Tested: a plugin uploaded, a bot
          answering in a plain room and an encrypted one, kept over a restart
    - [x] Going live, optional (`LIVE=true`): LiveKit's ingress taking
          WHIP from OBS, passed through untranscoded to LiveKit's own WHIP
          (so no ports more), and a stream-key service checking who's in the
          room as the JWT service does (OpenID, MSC4502); the stream joins
          the call as `@user:server:obs`. Tested with a WHIP sender standing
          in for OBS: published into the call's room, with or without anyone
          in it; keys refused to outsiders and other servers, reset, removed
    - [ ] Egress: recording a call, and sending it out to Twitch or YouTube
    - [x] "Add to server": the box offers bots in its client well-known
          (`com.miscord.bots`, a list served as `./manage.sh offer` changes
          it; hookshot when it's on), and a server's settings list them
          under Bots, to add to channels (invited, raised to the level
          each needs) or take out again, with how to use it shown once
          added. Its settings widget waits for widgets
    - [ ] **Bringing a Discord server over, before going live**: as
          automatic as it can be, so a community moves in an evening.
          mautrix-discord in bot mode (a Discord server's admin adds it);
          puppeting your own account off, as Discord bans self-bots
      - [~] In the box (`DISCORD=true`): mautrix-discord as an application
            service, encrypted as hookshot is (MSC4190), and a guide service
            in front of its provisioning API (OpenID, as polls; bot tokens
            checked with Discord, a person's turned away). Built and started
            on the test box; not yet tried with a real Discord test server
      - [~] "Bring over a Discord server" under the rail's "+": a guide
            through the one step only the Discord owner can do (make the bot
            in the Developer Portal, turn on the Message Content and Server
            Members intents, copy its token), the intents checked before the
            bridge takes it, the invite link, then the guild picked from the
            ones the bot is in and bridged whole. The owner gets power 100 in
            the server and its channels, every channel is suggested, and the
            bridge's own "Discord" space is left out
      - [~] It arrives as a Miscord server: categories, channels, topics
            and the icon from the bridge, recent history backfilled; the
            rest from the guide, with the bot's token: channels in Discord's
            order, the banner and description, custom emoji and stickers as
            the server's packs, roles with their colours, permissions and
            who has them (the ghosts). Channels not everyone sees on Discord
            stay closed (invite only, not suggested) and open to the roles
            that see them through role rooms the guide makes (with their
            ghosts in), and each channel's overwrites for roles come over as
            Miscord's overrides. The guide marks roles it writes, and the
            owner's Miscord writes them into every channel's power levels (as
            they come in, and once a session). Kept up every ten minutes for
            new channels (suggested or closed, ordered, the owner's). Left
            out: overwrites for single people, and changes to roles made on
            Discord afterwards
      - [~] Both sides talk while people move: Discord's messages from
            each person's ghost, ours into Discord through webhooks with our
            names and pictures. Each channel's webhook is made as the server
            is brought over (Miscord sends the bridge's set-relay command for
            the owner, in a room with its bot that it then leaves) and caught
            up on each time the owner starts Miscord (or opens it from there
            again), for channels made on Discord later
      - [~] Inviting people over: the bot answers `/miscord` in Discord
            (the guide sets itself as the bot's interactions endpoint) with
            a link of each person's own that only they see, or DMs everyone
            theirs, and posts that the server is moving. The link's page says
            what to do; pasted into Miscord's sign-in it fills in the server
            and a single-use registration token from MAS's admin API, and
            once signed in (or pasted into "Join a server") it claims their
            ghost: its roles are theirs, they're invited to the server and
            its role rooms, and the ghost is linked to them
            (`com.miscord.discord.member`). Tested on the test box against a
            fake Discord. Their old messages say who they are now (0.47)
      - [x] Counting who's moved, for the owner (the server's settings,
            "Moving from Discord"): how many of Discord's people have, who,
            and turning Discord's side read only (@everyone may not send in
            any text channel, the bot and our webhooks still post, a notice
            saying how to get your link), and open again as it was
    - [x] TURN over TLS on 443 (Caddy with caddy-l4), for networks that block everything else
    - [~] Call tokens through the homeserver (MSC4195; Synapse 1.167 has
          it) rather than the JWT service's `/sfu/get`, which it calls
          deprecated. Done (0.46): the JWT service found through MSC4143's
          transports endpoint first, then the well-known. Waiting: the
          homeserver's `get_token` and `delegate_delayed_leave` belong to
          the new membership (`m.rtc.member` in slots, a LiveKit room hashed
          from them), a different room from today's calls; Miscord moves
          when Element Call's default does (the delegated leave would end
          the dropouts from a stalled keep-alive too)
  - [ ] First, a parity survey: go through Discord (and Revolt, Guilded,
        Slack, TeamSpeak) feature by feature and list where Matrix acts
        oddly or falls short (history for newcomers below; also the
        likes of key loss and "unable to decrypt", slow joins of big
        rooms, no server-side read-only or slow mode, invites per room
        rather than per server, no per-channel permission overrides, no
        message search on the server in encrypted rooms, bans not
        reaching every room of a space, presence cost). For each: fix it
        in the box's configuration, a module or bot, Miscord itself, or
        by extending the protocol ourselves (an MSC of our own, with a
        `com.miscord.*` field meanwhile), so a Miscord server feels as
        complete as Discord's
  - [x] Channel history for newcomers: whoever joins a server, whenever,
        reads back through what's been said. Channels say so in their
        history visibility (`shared`, or `world_readable` to read before
        joining, as a preview), set for every channel a server creates
        and switchable in channel settings; encrypted channels hand the
        history's keys to who joins (MSC4268, the SDK's share-history-on-
        invite), or a server's own bot holds them to pass on, so it isn't
        "unable to decrypt" before the day someone arrived
- [ ] Later: tournaments and brackets (forum channels moved to section 7), a
      self-hosted unfurl proxy (saves rate limits and everyone's IP)

[MSC4522]: https://github.com/matrix-org/matrix-spec-proposals/pull/4522
