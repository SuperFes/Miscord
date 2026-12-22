//! What we're playing, found by each of our devices on its own and shown as
//! one answer.
//!
//! Each device says only what it sees, in account data of its own
//! (`com.miscord.activity.<device>`): a game or music, playing or paused,
//! since when, and until when the record counts. It's renewed while
//! something's on, so a laptop put to sleep drops out by itself, and no
//! device writes over another's.
//!
//! Every device works out the same answer from all of them ([`merge`]):
//! paused isn't shown, a game and music can show together, and between two
//! of a kind the one started last wins. The device whose activity wins
//! publishes it as MSC4544's rich presence, a profile field other clients
//! read too, with an expiry so it goes when that device does.
//!
//! Off until it's turned on (`com.miscord.activity_settings`), with music
//! and games each on their own and a list of what's never shown.
//!
//! If chosen, our messages carry what we were playing as we sent them
//! (`com.miscord.playing`, inside the encryption in encrypted rooms): the
//! game and the track by name, nothing more, kept as the message first had
//! it, as its status is.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use matrix_sdk::Client;
use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use tokio::sync::Notify;
use tracing::debug;

/// MSC4544's profile field, under its unstable name, which we write.
pub const RPC_FIELD: &str = "xyz.extera.msc4544.rpc";
/// The field once the proposal is merged, read first.
pub const RPC_STABLE: &str = "m.rpc";
/// Each device's record, followed by its ID.
pub const DEVICE_PREFIX: &str = "com.miscord.activity.";
/// Whether activity is shared, and what of it.
pub const SETTINGS: &str = "com.miscord.activity_settings";
/// The field in a message's content saying what its sender was playing.
pub const MESSAGE_FIELD: &str = "com.miscord.playing";

/// How long a record counts for after it's written.
const LASTS: Duration = Duration::from_secs(3 * 60);
/// How often a record (and what's published) is renewed while it lasts.
pub const RENEW_EVERY: Duration = Duration::from_secs(60);
/// How often the account's devices are listed again.
const DEVICES_EVERY: Duration = Duration::from_secs(10 * 60);
/// The longest name, artist or detail kept.
const TEXT_MAX: usize = 128;

pub(crate) fn now_ms() -> u64 {
    matrix_sdk::ruma::MilliSecondsSinceUnixEpoch::now().get().into()
}

fn ms(d: Duration) -> u64 {
    d.as_millis() as u64
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Kind {
    Game,
    Music,
    /// Streaming, as OBS says ([`crate::activity_obs`]): the Live mark.
    Live,
}

/// Something being played.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Activity {
    pub kind: Kind,
    /// The game, or the track.
    pub name: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub artist: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub album: Option<String>,
    /// The player ("Spotify", "Elisa"), or where a game came from ("Steam").
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub app: Option<String>,
    /// What the game says it's doing: "Singleplayer", "Chapter 3".
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub details: Option<String>,
    /// When it started (ms since the epoch): the game, or the track.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub since: Option<u64>,
    /// When the track ends, if it's known.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub ends: Option<u64>,
    /// An `mxc://` picture: the game's, or the cover.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub picture: Option<String>,
    /// The track on the web, to listen along: only a music site's page
    /// ([`listen_link`]); or where a stream is watched ([`stream_link`]).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub link: Option<String>,
    /// The game's Discord application, when it can be joined; friends ask
    /// to ([`crate::join`]).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub join: Option<String>,
}

impl Activity {
    /// Tidied: text trimmed and cut short, blanks dropped, a picture only
    /// as `mxc://`; `None` without a name.
    pub fn tidy(self) -> Option<Self> {
        let cut = |s: Option<String>| {
            s.map(|s| s.trim().chars().take(TEXT_MAX).collect::<String>())
                .filter(|s| !s.is_empty())
        };
        Some(Self {
            name: cut(Some(self.name))?,
            artist: cut(self.artist),
            album: cut(self.album),
            app: cut(self.app),
            details: cut(self.details),
            ends: self.ends.filter(|e| self.since.is_none_or(|s| *e > s)),
            picture: self.picture.filter(|p| p.starts_with("mxc://")),
            ..self
        })
    }
}

/// What a device sees of one kind.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Seen {
    #[serde(flatten)]
    pub activity: Activity,
    /// Paused counts for nothing, but is said, so a device with a song
    /// paused is known not to be playing it.
    pub playing: bool,
    /// Said by a scrobbling service (what our scrobbler on a phone says),
    /// not seen by a player here.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub heard: bool,
    /// Where its picture is, uploaded as the activity's `picture` before
    /// it's written.
    #[serde(skip)]
    pub art: Option<crate::activity_art::Art>,
}

/// A device's record in the account.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Record {
    /// When it was written (ms).
    pub updated: u64,
    /// When it stops counting, unless renewed (ms).
    pub until: u64,
    #[serde(default)]
    pub seen: Vec<Seen>,
}

/// The one answer from all our devices.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Shown {
    pub game: Option<Activity>,
    pub music: Option<Activity>,
    pub live: Option<Activity>,
    /// The device that publishes it: the game's, or else the music's, or
    /// else the stream's.
    pub publisher: Option<String>,
    /// When it stops counting, unless renewed: the soonest of the records
    /// it came from.
    pub until: u64,
}

impl Shown {
    pub fn is_empty(&self) -> bool {
        self.game.is_none() && self.music.is_none() && self.live.is_none()
    }
}

/// The same answer on every device from `records` (device, record): what's
/// playing in records still counting at `now`, the one of each kind
/// started last, and a tie to the device sorted last.
pub fn merge(records: &[(String, Record)], now: u64) -> Shown {
    let mut best: BTreeMap<Kind, (u64, &str, &Activity, u64)> = BTreeMap::new();
    for (device, record) in records {
        if record.until <= now {
            continue;
        }
        for seen in record.seen.iter().filter(|s| s.playing) {
            let a = &seen.activity;
            let started = a.since.unwrap_or(record.updated);
            let wins = match best.get(&a.kind) {
                Some((s, d, _, _)) => (started, device.as_str()) > (*s, *d),
                None => true,
            };
            if wins {
                best.insert(a.kind, (started, device, a, record.until));
            }
        }
    }
    let game = best.get(&Kind::Game);
    let music = best.get(&Kind::Music);
    let live = best.get(&Kind::Live);
    Shown {
        game: game.map(|g| g.2.clone()),
        music: music.map(|m| m.2.clone()),
        live: live.map(|l| l.2.clone()),
        publisher: game.or(music).or(live).map(|w| w.1.to_owned()),
        until: game.iter().chain(music.iter()).chain(live.iter()).map(|w| w.3).min().unwrap_or(0),
    }
}

/// An opaque ID for an entry, the same while the same thing plays.
fn entry_id(a: &Activity) -> String {
    let mut hash = Sha256::new();
    hash.update(format!(
        "{:?}\0{}\0{}\0{}",
        a.kind,
        a.name,
        a.artist.as_deref().unwrap_or(""),
        a.since.unwrap_or(0)
    ));
    let h = hash.finalize();
    let hex: String = h[..16].iter().map(|b| format!("{b:02x}")).collect();
    format!(
        "{}-{}-{}-{}-{}",
        &hex[..8],
        &hex[8..12],
        &hex[12..16],
        &hex[16..20],
        &hex[20..]
    )
}

/// MSC4544's entries for `shown`, the game first. Streaming has no entry
/// of its own in the proposal: ours is [`LIVE_TYPE`], which other apps
/// leave alone.
pub fn to_rpc(shown: &Shown) -> Vec<Value> {
    let kind = |k: &str| format!("{RPC_FIELD}.{k}");
    let put = |entry: &mut serde_json::Map<String, Value>, key: &str, value: &Option<String>| {
        if let Some(v) = value {
            entry.insert(key.to_owned(), Value::String(v.clone()));
        }
    };
    let mut entries = Vec::new();
    if let Some(game) = &shown.game {
        let mut e = serde_json::Map::new();
        e.insert("id".into(), entry_id(game).into());
        e.insert("type".into(), kind("activity").into());
        e.insert("expiry".into(), shown.until.into());
        e.insert("name".into(), game.name.clone().into());
        put(&mut e, "details", &game.details);
        put(&mut e, "state", &game.app.as_ref().map(|app| format!("on {app}")));
        if let Some(since) = game.since {
            e.insert("since".into(), since.into());
        }
        put(&mut e, "large_icon_url", &game.picture);
        put(&mut e, JOIN_FIELD, &game.join);
        entries.push(Value::Object(e));
    }
    if let Some(music) = &shown.music {
        let mut e = serde_json::Map::new();
        e.insert("id".into(), entry_id(music).into());
        e.insert("type".into(), kind("music").into());
        e.insert("expiry".into(), shown.until.into());
        e.insert("track".into(), music.name.clone().into());
        put(&mut e, "artist", &music.artist);
        put(&mut e, "album", &music.album);
        put(&mut e, "player_name", &music.app);
        put(&mut e, "cover_url", &music.picture);
        put(&mut e, LINK_FIELD, &music.link);
        if let (Some(since), Some(until)) = (music.since, music.ends) {
            e.insert("progress".into(), json!({ "since": since, "until": until }));
        }
        entries.push(Value::Object(e));
    }
    if let Some(live) = &shown.live {
        let mut e = serde_json::Map::new();
        e.insert("id".into(), entry_id(live).into());
        e.insert("type".into(), LIVE_TYPE.into());
        e.insert("expiry".into(), shown.until.into());
        e.insert("name".into(), live.name.clone().into());
        put(&mut e, "app", &live.app);
        if let Some(since) = live.since {
            e.insert("since".into(), since.into());
        }
        put(&mut e, LINK_FIELD, &live.link);
        entries.push(Value::Object(e));
    }
    entries
}

/// The entry saying we're streaming.
pub const LIVE_TYPE: &str = "com.miscord.live";

/// `url` as a stream's link, shown to others to watch: https, without a
/// login or a port, at most 300 characters, or None.
pub fn stream_link(url: &str) -> Option<String> {
    let url = url.trim();
    let parsed = matrix_sdk::reqwest::Url::parse(url).ok()?;
    let fine = parsed.scheme() == "https"
        && parsed.username().is_empty()
        && parsed.password().is_none()
        && parsed.port().is_none()
        && parsed.host_str().is_some()
        && url.len() <= 300;
    fine.then(|| parsed.to_string())
}

/// On a game's entry: its Discord application, when it can be joined.
pub const JOIN_FIELD: &str = "com.miscord.join";
/// On a track's entry: its page on a music site.
pub const LINK_FIELD: &str = "com.miscord.link";

/// Music sites whose track pages are shared to listen along, and nothing
/// else: a player's address can be a file, or a stream with a key in it.
const LISTEN_SITES: [&str; 12] = [
    "open.spotify.com",
    "music.youtube.com",
    "www.youtube.com",
    "youtube.com",
    "youtu.be",
    "soundcloud.com",
    "music.apple.com",
    "tidal.com",
    "listen.tidal.com",
    "www.deezer.com",
    "deezer.com",
    "bandcamp.com",
];

/// `url` as shared to listen along: a music site's page over https, its
/// query left off but for YouTube's video, or None.
pub fn listen_link(url: &str) -> Option<String> {
    let parsed = matrix_sdk::reqwest::Url::parse(url.trim()).ok()?;
    if parsed.scheme() != "https" || !parsed.username().is_empty() || parsed.port().is_some() {
        return None;
    }
    let host = parsed.host_str()?.to_ascii_lowercase();
    let known = LISTEN_SITES.contains(&host.as_str()) || host.ends_with(".bandcamp.com");
    if !known {
        return None;
    }
    let mut link = format!("https://{host}{}", parsed.path());
    if let Some(v) = parsed.query_pairs().find(|(k, _)| k == "v").map(|(_, v)| v.into_owned())
        && host.contains("youtube.com")
        && v.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
    {
        link.push_str("?v=");
        link.push_str(&v);
    }
    Some(link)
}

/// What someone's profile says they're playing at `now`: MSC4544's
/// entries, the stable field's first, those past their expiry left out.
pub fn from_profile(get: impl Fn(&str) -> Option<Value>, now: u64) -> Vec<Activity> {
    let Some(entries) = get(RPC_STABLE).or_else(|| get(RPC_FIELD)) else {
        return Vec::new();
    };
    let Some(entries) = entries.as_array() else {
        return Vec::new();
    };
    entries.iter().take(4).filter_map(|e| from_rpc(e, now)).collect()
}

/// When what someone's profile says they're playing stops counting: the
/// soonest expiry among entries still on at `now`, so a card left open
/// can drop it then.
pub fn profile_until(get: impl Fn(&str) -> Option<Value>, now: u64) -> Option<u64> {
    let entries = get(RPC_STABLE).or_else(|| get(RPC_FIELD))?;
    entries
        .as_array()?
        .iter()
        .take(4)
        .filter(|e| from_rpc(e, now).is_some())
        .filter_map(|e| e.get("expiry").and_then(Value::as_u64))
        .min()
}

fn from_rpc(e: &Value, now: u64) -> Option<Activity> {
    let text = |key: &str| e.get(key).and_then(Value::as_str).map(str::to_owned);
    let number = |v: Option<&Value>| v.and_then(Value::as_u64);
    if number(e.get("expiry")).is_some_and(|t| t <= now) {
        return None;
    }
    let kind = text("type")?;
    if kind == LIVE_TYPE {
        return Activity {
            kind: Kind::Live,
            name: text("name")?,
            artist: None,
            album: None,
            app: text("app"),
            details: None,
            since: number(e.get("since")),
            ends: None,
            picture: None,
            link: text(LINK_FIELD).as_deref().and_then(stream_link),
            join: None,
        }
        .tidy();
    }
    let kind = kind.strip_prefix(RPC_STABLE).or_else(|| kind.strip_prefix(RPC_FIELD))?;
    let activity = match kind {
        ".activity" => Activity {
            kind: Kind::Game,
            name: text("name")?,
            artist: None,
            album: None,
            app: None,
            details: match (text("details"), text("state")) {
                (Some(d), Some(s)) => Some(format!("{d} · {s}")),
                (d, s) => d.or(s),
            },
            since: number(e.get("since")),
            ends: number(e.get("until")),
            picture: text("large_icon_url"),
            link: None,
            join: text(JOIN_FIELD).filter(|a| !a.is_empty() && a.len() <= 24 && a.bytes().all(|b| b.is_ascii_digit())),
        },
        ".music" => Activity {
            kind: Kind::Music,
            name: text("track")?,
            artist: text("artist"),
            album: text("album"),
            app: text("player_name"),
            details: None,
            since: number(e.get("progress").and_then(|p| p.get("since"))),
            ends: number(e.get("progress").and_then(|p| p.get("until"))),
            picture: text("cover_url"),
            link: text(LINK_FIELD).as_deref().and_then(listen_link),
            join: None,
        },
        _ => return None,
    };
    activity.tidy()
}

/// What a message carries for `shown` at `now`: the game and the track,
/// by name, player and artist alone; `None` when nothing's on or it's
/// stopped counting.
pub fn message_stamp(shown: &Shown, now: u64) -> Option<Value> {
    if shown.until <= now {
        return None;
    }
    let plain = |a: &Activity| Activity {
        kind: a.kind,
        name: a.name.clone(),
        artist: a.artist.clone(),
        album: None,
        app: a.app.clone(),
        details: None,
        since: None,
        ends: None,
        picture: None,
        link: None,
        join: None,
    };
    let list: Vec<Activity> = shown.game.iter().chain(shown.music.iter()).map(plain).collect();
    (!list.is_empty()).then(|| serde_json::to_value(list).ok()).flatten()
}

/// What a message's `content` says its sender was playing: a game, then
/// music, read carefully.
pub fn on_message(content: &Value) -> Vec<Activity> {
    let Some(list) = content.get(MESSAGE_FIELD).and_then(Value::as_array) else {
        return Vec::new();
    };
    let mut out: Vec<Activity> = list
        .iter()
        .take(2)
        .filter_map(|v| serde_json::from_value::<Activity>(v.clone()).ok())
        .filter_map(|a| {
            Activity {
                album: None,
                details: None,
                since: None,
                ends: None,
                picture: None,
                link: None,
                join: None,
                ..a
            }
            .tidy()
        })
        .collect();
    out.sort_by_key(|a| a.kind);
    out.dedup_by_key(|a| a.kind);
    out
}

/// What's shared, as chosen.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Settings {
    #[serde(default)]
    pub enabled: bool,
    #[serde(default = "yes")]
    pub music: bool,
    #[serde(default = "yes")]
    pub games: bool,
    /// Games and players never shown, by name, any case.
    #[serde(default)]
    pub hidden: Vec<String>,
    /// Music playing in a web browser, which may be anything from a video
    /// to a call: only if allowed.
    #[serde(default)]
    pub browsers: bool,
    /// What's playing put on our messages too, as they're sent.
    #[serde(default)]
    pub messages: bool,
    /// Games added by hand, known by their programs.
    #[serde(default)]
    pub own: Vec<OwnGame>,
    /// Games that talk to Discord are still heard while it's open, passed
    /// on to it as they are; see [`crate::activity_rpc`].
    #[serde(default)]
    pub with_discord: bool,
    /// Shown only in the servers chosen, each in an event of ours there
    /// that Miscord reads ([`crate::activity_servers`]), rather than on
    /// every server at once through the profile.
    #[serde(default)]
    pub by_server: bool,
    /// While it's server by server: on the profile too, for DMs and anyone
    /// who looks us up, in any app.
    #[serde(default = "yes")]
    pub profile: bool,
    /// Servers chosen, by space ID: shown or not.
    #[serde(default)]
    pub servers: BTreeMap<String, bool>,
    /// Whether servers not chosen either way (joined later) are shown.
    #[serde(default)]
    pub new_servers: bool,
    /// Live while OBS streams on this computer ([`crate::activity_obs`]).
    #[serde(default)]
    pub live: bool,
    /// Where the stream's watched, shown with the Live mark.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub live_link: Option<String>,
}

/// A game added by hand: the program that's it, and what to call it.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct OwnGame {
    /// Its file's name, with or without `.exe`, any case.
    pub program: String,
    pub name: String,
}

fn yes() -> bool {
    true
}

impl Default for Settings {
    fn default() -> Self {
        Self {
            enabled: false,
            music: true,
            games: true,
            hidden: Vec::new(),
            browsers: false,
            messages: false,
            own: Vec::new(),
            with_discord: false,
            by_server: false,
            profile: true,
            servers: BTreeMap::new(),
            new_servers: false,
            live: false,
            live_link: None,
        }
    }
}

impl Settings {
    pub fn from_json(json: &str) -> Self {
        serde_json::from_str(json).unwrap_or_default()
    }

    /// Whether `seen` may be shared.
    pub fn allows(&self, seen: &Seen) -> bool {
        let a = &seen.activity;
        let kind = match a.kind {
            Kind::Game => self.games,
            Kind::Music => self.music,
            Kind::Live => self.live,
        };
        let hidden = |name: &Option<String>| {
            name.as_deref()
                .is_some_and(|n| self.hidden.iter().any(|h| h.trim().eq_ignore_ascii_case(n.trim())))
        };
        let browser = a.app.as_deref().is_some_and(is_browser);
        self.enabled && kind && !hidden(&Some(a.name.clone())) && !hidden(&a.app) && (self.browsers || !browser)
    }

    /// Whether it's shown in the server `space_id`, in an event there of
    /// its own: only server by server.
    pub fn in_server(&self, space_id: &str) -> bool {
        self.enabled && self.by_server && self.servers.get(space_id).copied().unwrap_or(self.new_servers)
    }

    /// Whether it's on the profile, which every server sees unless it's
    /// server by server.
    pub fn on_profile(&self) -> bool {
        self.enabled && (!self.by_server || self.profile)
    }

    /// Whether a message in the server `server` (None for a DM or a room
    /// outside servers) may say what we were playing.
    pub fn on_messages_in(&self, server: Option<&str>) -> bool {
        self.enabled
            && self.messages
            && match server {
                _ if !self.by_server => true,
                Some(space) => self.in_server(space),
                None => self.profile,
            }
    }

    /// Whether anything of `kind` is shared, so its source should look.
    pub fn wants(&self, kind: Kind) -> bool {
        self.enabled
            && match kind {
                Kind::Game => self.games,
                Kind::Music => self.music,
                Kind::Live => self.live,
            }
    }

    /// The stream's link as set, if it's one.
    pub fn live_link(&self) -> Option<String> {
        self.live_link.as_deref().and_then(stream_link)
    }
}

/// Whether what a scrobbling service says, `heard`, is shown: not while
/// music plays here or is what's paused here (as it's what we told it),
/// nor when it's what `others` (our other devices) see for themselves.
pub fn heard_counts(heard: &Seen, here: Option<&Seen>, others: &[Activity]) -> bool {
    let same = |a: &Activity| {
        a.name.trim().eq_ignore_ascii_case(heard.activity.name.trim())
            && a.artist.as_deref().map(str::trim).map(str::to_lowercase)
                == heard.activity.artist.as_deref().map(str::trim).map(str::to_lowercase)
    };
    !here.is_some_and(|h| h.playing || same(&h.activity)) && !others.iter().any(same)
}

/// Whether a player is a web browser, by what it calls itself.
pub fn is_browser(app: &str) -> bool {
    const BROWSERS: [&str; 12] = [
        "firefox",
        "chromium",
        "chrome",
        "brave",
        "vivaldi",
        "edge",
        "opera",
        "librewolf",
        "floorp",
        "zen",
        "epiphany",
        "falkon",
    ];
    let app = app.to_ascii_lowercase();
    BROWSERS.iter().any(|b| app.contains(b))
}

async fn account_json(client: &Client, event_type: &str) -> Option<Value> {
    let raw = client
        .account()
        .account_data_raw(GlobalAccountDataEventType::from(event_type))
        .await
        .ok()??;
    serde_json::from_str(raw.json().get()).ok()
}

async fn set_account_json(client: &Client, event_type: &str, value: &Value) -> crate::session::Result<()> {
    let raw = matrix_sdk::ruma::serde::Raw::new(value)?.cast_unchecked();
    client
        .account()
        .set_account_data_raw(GlobalAccountDataEventType::from(event_type), raw)
        .await?;
    Ok(())
}

#[derive(Default)]
struct Run {
    /// What this device last wrote, and when.
    written: Option<(Vec<Seen>, u64)>,
    /// What we last published, and when; `None` while it's another's.
    published: Option<(Shown, u64)>,
    /// Whether a leftover from before has been looked for.
    checked_leftover: bool,
    devices: Vec<String>,
    devices_at: Option<Instant>,
    /// The music our other devices see for themselves, as last read.
    others_music: Vec<Activity>,
    /// What we last wrote in each server, server by server.
    servers: crate::activity_servers::Written,
    /// Whether the profile says it's server by server, as last written.
    where_written: Option<bool>,
}

/// This device's side: what its sources see, written to its record, and
/// published when it's the winner.
#[derive(Default)]
pub struct ActivityHub {
    here: Mutex<BTreeMap<Kind, Seen>>,
    /// The settings as last read, for sources to know whether to look.
    settings: Mutex<Settings>,
    wake: Notify,
    run: tokio::sync::Mutex<Run>,
    art: crate::activity_art::ArtCache,
    /// Servers' events of ours, which sliding sync doesn't bring.
    room_state: std::sync::OnceLock<Arc<crate::room_state::RoomState>>,
    /// What games that talk to Discord say, and joins handed to them.
    rpc: Arc<crate::activity_rpc::Reports>,
    /// The answer as last worked out, for our messages, while they carry it.
    for_messages: Mutex<Option<Shown>>,
    /// Whether this device scrobbles, so music is looked for even when it
    /// isn't shared.
    scrobbling: std::sync::atomic::AtomicBool,
    /// What a scrobbling service says we're playing.
    heard: Mutex<Option<Seen>>,
    /// What a program here said we're playing, through our API.
    told: Mutex<Option<Seen>>,
    /// Where this device keeps its files: OBS's password among them.
    data_dir: std::path::PathBuf,
    /// How talking to OBS goes, for the settings.
    obs: Mutex<crate::activity_obs::ObsState>,
    /// Told when the settings or OBS's password change.
    changed: Notify,
    /// What all our devices together say we're playing, as last worked
    /// out, for our own panel.
    shown: tokio::sync::watch::Sender<Shown>,
}

impl ActivityHub {
    /// A hub keeping its pictures' uploads in `data_dir`.
    /// What games that talk to Discord say; see [`crate::join`].
    pub fn rpc(&self) -> Arc<crate::activity_rpc::Reports> {
        self.rpc.clone()
    }

    pub fn new(data_dir: &std::path::Path) -> Self {
        Self {
            art: crate::activity_art::ArtCache::new(data_dir),
            data_dir: data_dir.to_owned(),
            ..Self::default()
        }
    }

    /// What a source on this device sees of `kind`; `None` when nothing.
    pub fn set_here(&self, kind: Kind, seen: Option<Seen>) {
        let seen = seen.and_then(|s| {
            Some(Seen {
                activity: s.activity.tidy()?,
                ..s
            })
        });
        let changed = {
            let mut here = self.here.lock().unwrap();
            let before = here.get(&kind).cloned();
            match seen.clone() {
                Some(s) => here.insert(kind, s),
                None => here.remove(&kind),
            };
            before != seen
        };
        if changed {
            self.wake.notify_one();
        }
    }

    /// What this device's own sources see of `kind`.
    #[cfg(test)]
    pub(crate) fn here_of(&self, kind: Kind) -> Option<Seen> {
        self.here.lock().unwrap().get(&kind).cloned()
    }

    /// Where this device keeps its files.
    pub fn data_dir(&self) -> std::path::PathBuf {
        self.data_dir.clone()
    }

    /// The stream's link, as the settings have it.
    pub fn live_link(&self) -> Option<String> {
        self.settings.lock().unwrap().live_link()
    }

    /// How talking to OBS goes.
    pub fn obs_state(&self) -> crate::activity_obs::ObsState {
        *self.obs.lock().unwrap()
    }

    pub(crate) fn set_obs_state(&self, state: crate::activity_obs::ObsState) {
        *self.obs.lock().unwrap() = state;
    }

    /// Keeps OBS's password on this device (None forgets it), and tries
    /// OBS again with it.
    pub fn set_obs_password(&self, password: Option<&str>) -> std::io::Result<()> {
        crate::activity_obs::set_password(&self.data_dir, password)?;
        self.changed.notify_waiters();
        Ok(())
    }

    /// Waits until the settings or OBS's password change, or `most`.
    pub(crate) async fn wait_for_change(&self, most: Duration) {
        let _ = tokio::time::timeout(most, self.changed.notified()).await;
    }

    /// Whether anything of `kind` is shared or scrobbled, so a source
    /// should look.
    pub fn wants(&self, kind: Kind) -> bool {
        self.settings.lock().unwrap().wants(kind)
            || (kind == Kind::Music && self.scrobbling.load(std::sync::atomic::Ordering::Relaxed))
    }

    /// Whether this device scrobbles what it plays.
    pub fn set_scrobbling(&self, on: bool) {
        self.scrobbling.store(on, std::sync::atomic::Ordering::Relaxed);
    }

    /// The music this device's players say is on, shared or not.
    pub fn music_here(&self) -> Option<Seen> {
        self.here.lock().unwrap().get(&Kind::Music).cloned()
    }

    /// Whether anything of `kind` is shared, as chosen.
    pub fn shares(&self, kind: Kind) -> bool {
        self.settings.lock().unwrap().wants(kind)
    }

    /// What a scrobbling service says we're playing; `None` when nothing.
    /// It's shown only while nothing plays here, and isn't when it's what
    /// another device of ours sees for itself.
    pub fn set_heard(&self, seen: Option<Seen>) {
        let seen = seen.and_then(|s| {
            Some(Seen {
                activity: s.activity.tidy()?,
                heard: true,
                ..s
            })
        });
        let changed = {
            let mut heard = self.heard.lock().unwrap();
            let changed = *heard != seen;
            *heard = seen;
            changed
        };
        if changed {
            self.wake.notify_one();
        }
    }

    /// What a program on this computer says we're playing, through our
    /// API ([`crate::desktop`]): shown as a game while no game's seen here;
    /// `None` takes it off.
    pub fn set_told(&self, activity: Option<Activity>) {
        let seen = activity.and_then(|a| {
            Some(Seen {
                activity: Activity { kind: Kind::Game, since: a.since.or_else(|| Some(now_ms())), ..a }.tidy()?,
                playing: true,
                heard: false,
                art: None,
            })
        });
        let changed = {
            let mut told = self.told.lock().unwrap();
            let changed = told.as_ref().map(|t| &t.activity.name) != seen.as_ref().map(|s| &s.activity.name)
                || told.as_ref().map(|t| &t.activity.details) != seen.as_ref().map(|s| &s.activity.details);
            if changed {
                *told = seen;
            }
            changed
        };
        if changed {
            self.wake.notify_one();
        }
    }

    /// Whether music in web browsers counts, as chosen for sharing.
    pub fn browsers_allowed(&self) -> bool {
        self.settings.lock().unwrap().browsers
    }

    /// Whether games are heard while Discord's open, and passed on to it.
    pub fn with_discord(&self) -> bool {
        self.settings.lock().unwrap().with_discord
    }

    /// The games added by hand, as the settings last said.
    pub fn own_games(&self) -> Vec<OwnGame> {
        self.settings.lock().unwrap().own.clone()
    }

    /// What our next message carries of what we're playing, if that's
    /// chosen and anything's on.
    pub fn message_stamp(&self) -> Option<Value> {
        let shown = self.for_messages.lock().unwrap().clone()?;
        message_stamp(&shown, now_ms())
    }

    /// Whether what's playing may go on our messages only in some places:
    /// then [`Self::stamps_in`] says where.
    pub fn stamps_by_server(&self) -> bool {
        self.settings.lock().unwrap().by_server
    }

    /// Whether our message in the server `server` (None outside servers)
    /// may say what we're playing.
    pub fn stamps_in(&self, server: Option<&str>) -> bool {
        self.settings.lock().unwrap().on_messages_in(server)
    }

    /// What all our devices together say we're playing: now, then each
    /// change.
    pub fn watch_shown(&self) -> tokio::sync::watch::Receiver<Shown> {
        self.shown.subscribe()
    }

    /// Looks again now: the settings changed, or another device's record.
    pub fn wake(&self) {
        self.wake.notify_one();
    }

    /// Keeps this device's record and what's published up to date, for as
    /// long as the session lasts.
    pub async fn run(
        &self,
        client: &Client,
        servers: tokio::sync::watch::Receiver<crate::snapshot::ServerList>,
        room_state: Arc<crate::room_state::RoomState>,
    ) {
        let _ = self.room_state.set(room_state);
        loop {
            let spaces: Vec<String> = servers.borrow().servers.iter().map(|s| s.space_id.clone()).collect();
            if let Err(e) = self.tick(client, &spaces).await {
                debug!("activity: {e}");
            }
            // Changes in a burst (a track skipped twice) are written once.
            let _ = tokio::time::timeout(RENEW_EVERY, self.wake.notified()).await;
            tokio::time::sleep(Duration::from_secs(2)).await;
        }
    }

    async fn tick(&self, client: &Client, spaces: &[String]) -> crate::session::Result<()> {
        let Some(me) = client.device_id().map(|d| d.to_string()) else {
            return Ok(());
        };
        let now = now_ms();
        let settings = account_json(client, SETTINGS)
            .await
            .and_then(|v| serde_json::from_value::<Settings>(v).ok())
            .unwrap_or_default();
        let was = std::mem::replace(&mut *self.settings.lock().unwrap(), settings.clone());
        if was != settings {
            self.changed.notify_waiters();
        }
        let mut run = self.run.lock().await;
        let mut seen: Vec<Seen> = {
            let here = self.here.lock().unwrap();
            let heard = self
                .heard
                .lock()
                .unwrap()
                .clone()
                .filter(|h| heard_counts(h, here.get(&Kind::Music), &run.others_music));
            let told = self.told.lock().unwrap().clone().filter(|_| !here.contains_key(&Kind::Game));
            here.values()
                .cloned()
                .chain(told)
                .chain(heard)
                .filter(|s| settings.allows(s))
                .collect()
        };
        for s in &mut seen {
            if let Some(art) = s.art.take() {
                s.activity.picture = self.art.picture(client, &art, now).await;
            }
        }

        // Our record: written when it changes, renewed while it lasts, and
        // emptied once, so others needn't wait for it to run out.
        let own_key = format!("{DEVICE_PREFIX}{me}");
        let due = match &run.written {
            Some((was, at)) => *was != seen || (!seen.is_empty() && now.saturating_sub(*at) >= ms(RENEW_EVERY)),
            None => {
                !seen.is_empty()
                    || account_json(client, &own_key)
                        .await
                        .is_some_and(|v| v["until"].as_u64() > Some(now))
            }
        };
        let own = Record {
            updated: now,
            until: if seen.is_empty() { now } else { now + ms(LASTS) },
            seen: seen.clone(),
        };
        if due {
            set_account_json(client, &own_key, &serde_json::to_value(&own)?).await?;
            run.written = Some((seen, now));
        } else if run.written.is_none() {
            run.written = Some((seen, now));
        }

        // Everyone's records, ours as just written.
        if run.devices_at.is_none_or(|at| at.elapsed() >= DEVICES_EVERY) {
            match client.devices().await {
                Ok(list) => {
                    run.devices = list.devices.into_iter().map(|d| d.device_id.to_string()).collect();
                    run.devices_at = Some(Instant::now());
                }
                Err(e) => debug!("activity: couldn't list devices: {e}"),
            }
        }
        let mut records = vec![(me.clone(), own)];
        for device in run.devices.iter().filter(|d| **d != me) {
            if let Some(record) = account_json(client, &format!("{DEVICE_PREFIX}{device}"))
                .await
                .and_then(|v| serde_json::from_value::<Record>(v).ok())
            {
                records.push((device.clone(), record));
            }
        }
        run.others_music = records[1..]
            .iter()
            .filter(|(_, r)| r.until > now)
            .flat_map(|(_, r)| &r.seen)
            .filter(|s| !s.heard && s.activity.kind == Kind::Music)
            .map(|s| s.activity.clone())
            .collect();
        let shown = merge(&records, now);
        self.shown.send_if_modified(|was| {
            // Renewals move only `until`, which nobody here shows.
            let same = was.game == shown.game && was.music == shown.music && was.live == shown.live;
            if !same {
                *was = shown.clone();
            }
            !same
        });
        let nothing = shown.is_empty();
        *self.for_messages.lock().unwrap() = (settings.enabled && settings.messages).then(|| shown.clone());

        let on_profile = settings.on_profile();
        if on_profile && shown.publisher.as_deref() == Some(me.as_str()) {
            let renew = match &run.published {
                Some((was, at)) => {
                    let same = was.game == shown.game && was.music == shown.music;
                    !same || now.saturating_sub(*at) >= ms(RENEW_EVERY)
                }
                None => true,
            };
            if renew {
                crate::profiles::set_raw(client, RPC_FIELD, Some(Value::Array(to_rpc(&shown)))).await?;
                run.published = Some((shown.clone(), now));
            }
        } else if (shown.is_empty() || !on_profile) && run.published.is_some() {
            crate::profiles::set_raw(client, RPC_FIELD, None).await?;
            run.published = None;
        } else if shown.publisher.is_some() {
            // Another device's to publish now.
            run.published = None;
        }

        // What a device put to sleep while it won left behind: gone at its
        // expiry for those who read it, and taken off here.
        if !run.checked_leftover && (nothing || !on_profile) {
            run.checked_leftover = true;
            if let Some(user) = client.user_id().map(|u| u.to_owned())
                && let Ok(profile) = client.account().fetch_user_profile_of(&user).await
                && profile.get(RPC_FIELD).is_some()
            {
                crate::profiles::set_raw(client, RPC_FIELD, None).await?;
            }
        }

        self.servers(client, &mut run, &settings, &shown, &me, spaces, now).await;
        Ok(())
    }

    /// Server by server: our event in each server, and the profile saying
    /// so; see [`crate::activity_servers`].
    #[allow(clippy::too_many_arguments)]
    async fn servers(
        &self,
        client: &Client,
        run: &mut Run,
        settings: &Settings,
        shown: &Shown,
        me: &str,
        spaces: &[String],
        now: u64,
    ) {
        use crate::activity_servers as servers;
        let by_server = settings.enabled && settings.by_server;
        if run.where_written != Some(by_server) {
            let said = match run.where_written {
                Some(was) => Some(was),
                None => match client.user_id() {
                    Some(user) => client
                        .account()
                        .fetch_user_profile_of(user)
                        .await
                        .ok()
                        .map(|p| p.get(servers::WHERE_FIELD).is_some_and(|v| v["by_server"].as_bool() == Some(true))),
                    None => None,
                },
            };
            let value = by_server.then(|| json!({ "by_server": true }));
            if said == Some(by_server) {
                run.where_written = Some(by_server);
            } else if let Err(e) = crate::profiles::set_raw(client, servers::WHERE_FIELD, value).await {
                debug!("activity: couldn't say where it's shown: {e}");
            } else {
                run.where_written = Some(by_server);
            }
        }
        let Some(user) = client.user_id().map(|u| u.to_owned()) else { return };
        let ours = shown.publisher.as_deref() == Some(me);
        let others_publish = shown.publisher.is_some() && !ours;
        if others_publish {
            // What another device writes is read from the room from now on.
            run.servers = Default::default();
        }
        for space_id in spaces {
            let Some(space) = matrix_sdk::ruma::RoomId::parse(space_id).ok().and_then(|id| client.get_room(&id)) else {
                continue;
            };
            let want = (ours && settings.in_server(space_id)).then(|| servers::content(shown, me, now));
            let current = match run.servers.get(space_id) {
                Some(c) => Some(c.clone()),
                None => match self.room_state.get() {
                    Some(state) => servers::event_in(state, client, &space, user.as_str()).await.map(|e| e["content"].clone()),
                    None => None,
                },
            };
            let step = servers::step(want, current.as_ref(), others_publish, now);
            let content = match step {
                servers::Step::Leave => continue,
                servers::Step::Write(content) => content,
                servers::Step::Empty => json!({}),
            };
            if !servers::may_set(&space, &user).await {
                continue;
            }
            match space.send_state_event_raw(servers::EVENT, user.as_str(), content.clone()).await {
                Ok(_) => {
                    if let Some(state) = self.room_state.get() {
                        state.wrote(space_id, servers::EVENT, user.as_str(), user.as_str(), content.clone());
                    }
                    run.servers.put(space_id, content)
                }
                Err(e) => debug!(space_id, "activity: couldn't say it in the server: {e}"),
            }
        }
    }
}

/// What this device can see for itself, told to `hub` while the session
/// lasts: music from MPRIS on Linux or the media controls on Windows, and
/// games from their launchers, those added by hand, and those that talk to
/// Discord.
pub async fn watch_sources(hub: std::sync::Arc<ActivityHub>) {
    #[cfg(any(target_os = "linux", windows))]
    let reports = hub.rpc.clone();
    #[cfg(target_os = "linux")]
    tokio::join!(
        crate::activity_obs::watch(hub.clone()),
        crate::activity_mpris::watch(hub.clone()),
        crate::activity_rpc::listen(hub.clone(), reports.clone()),
        crate::activity_games::watch(hub, reports)
    );
    #[cfg(windows)]
    tokio::join!(
        crate::activity_obs::watch(hub.clone()),
        crate::activity_smtc::watch(hub.clone()),
        crate::activity_rpc::listen(hub.clone(), reports.clone()),
        crate::activity_games::watch(hub, reports)
    );
    #[cfg(not(any(target_os = "linux", windows)))]
    {
        let _ = hub;
        std::future::pending::<()>().await
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_music_sites_pages_are_shared_to_listen_along() {
        let link = |u: &str| listen_link(u);
        assert_eq!(
            link("https://open.spotify.com/track/abc?si=tracking").as_deref(),
            Some("https://open.spotify.com/track/abc")
        );
        assert_eq!(
            link("https://music.youtube.com/watch?v=dQw4w9WgXcQ&list=x").as_deref(),
            Some("https://music.youtube.com/watch?v=dQw4w9WgXcQ")
        );
        assert_eq!(link("https://artist.bandcamp.com/track/song").as_deref(), Some("https://artist.bandcamp.com/track/song"));
        // A file, a stream with a key, or plain http: never.
        assert_eq!(link("file:///home/me/Music/song.flac"), None);
        assert_eq!(link("https://jellyfin.local/Audio/1/stream?api_key=secret"), None);
        assert_eq!(link("http://open.spotify.com/track/abc"), None);
        assert_eq!(link("https://user:pw@open.spotify.com/track/abc"), None);
    }

    fn music(name: &str, since: u64) -> Activity {
        Activity {
            kind: Kind::Music,
            name: name.into(),
            artist: Some("Artist".into()),
            album: None,
            app: Some("Elisa".into()),
            details: None,
            since: Some(since),
            ends: Some(since + 200_000),
            picture: None,
            link: None,
            join: None,
        }
    }

    fn game(name: &str, since: u64) -> Activity {
        Activity {
            kind: Kind::Game,
            name: name.into(),
            artist: None,
            album: None,
            app: Some("Steam".into()),
            details: None,
            since: Some(since),
            ends: None,
            picture: None,
            link: None,
            join: None,
        }
    }

    fn record(until: u64, seen: Vec<(Activity, bool)>) -> Record {
        Record {
            updated: 0,
            until,
            seen: seen
                .into_iter()
                .map(|(activity, playing)| Seen {
                    activity,
                    playing,
                    heard: false,
                    art: None,
                })
                .collect(),
        }
    }

    #[test]
    fn paused_on_a_phone_doesnt_hide_the_music_on_a_computer() {
        let records = vec![
            ("DESK".into(), record(10_000, vec![(music("Playing here", 100), true)])),
            (
                "PHONE".into(),
                record(10_000, vec![(music("Paused there", 500), false)]),
            ),
            ("LAPTOP".into(), record(10_000, vec![])),
        ];
        let shown = merge(&records, 1_000);
        assert_eq!(shown.music.map(|m| m.name), Some("Playing here".into()));
        assert_eq!(shown.publisher.as_deref(), Some("DESK"));
    }

    #[test]
    fn a_game_and_music_show_together_and_the_game_publishes() {
        let records = vec![
            ("DESK".into(), record(9_000, vec![(music("Song", 100), true)])),
            ("TOWER".into(), record(8_000, vec![(game("HOG", 50), true)])),
        ];
        let shown = merge(&records, 1_000);
        assert_eq!(shown.game.map(|g| g.name), Some("HOG".into()));
        assert_eq!(shown.music.map(|m| m.name), Some("Song".into()));
        assert_eq!(shown.publisher.as_deref(), Some("TOWER"));
        assert_eq!(shown.until, 8_000, "the soonest to run out");
    }

    #[test]
    fn the_newest_wins_and_an_old_record_doesnt_count() {
        let records = vec![
            ("A".into(), record(10_000, vec![(music("Older", 100), true)])),
            ("B".into(), record(10_000, vec![(music("Newer", 200), true)])),
            ("C".into(), record(900, vec![(music("Asleep", 300), true)])),
        ];
        let shown = merge(&records, 1_000);
        assert_eq!(shown.music.map(|m| m.name), Some("Newer".into()));
        assert_eq!(
            merge(&records, 20_000),
            Shown::default(),
            "nothing once they've all run out"
        );
    }

    #[test]
    fn every_device_works_out_the_same() {
        let a = vec![
            ("A".into(), record(10_000, vec![(music("One", 100), true)])),
            ("B".into(), record(10_000, vec![(music("Two", 100), true)])),
        ];
        let b: Vec<_> = a.iter().rev().cloned().collect();
        assert_eq!(merge(&a, 1_000), merge(&b, 1_000));
        assert_eq!(
            merge(&a, 1_000).publisher.as_deref(),
            Some("B"),
            "a tie goes to the device sorted last"
        );
    }

    #[test]
    fn what_we_publish_reads_back() {
        let shown = Shown {
            live: None,
            game: Some(game("HOG", 50)),
            music: Some(music("Song", 100)),
            publisher: Some("A".into()),
            until: 9_000,
        };
        let entries = to_rpc(&shown);
        assert_eq!(entries[0]["type"], "xyz.extera.msc4544.rpc.activity");
        assert_eq!(entries[1]["type"], "xyz.extera.msc4544.rpc.music");
        assert_eq!(entries[1]["progress"]["until"], 200_100);
        let field = Value::Array(entries);
        assert_eq!(
            profile_until(|k| (k == RPC_FIELD).then(|| field.clone()), 1_000),
            Some(9_000)
        );
        assert_eq!(profile_until(|k| (k == RPC_FIELD).then(|| field.clone()), 9_000), None);
        let back = from_profile(|k| (k == RPC_FIELD).then(|| field.clone()), 1_000);
        assert_eq!(back[0].name, "HOG");
        assert_eq!(back[0].details.as_deref(), Some("on Steam"));
        assert_eq!(back[1], music("Song", 100));
        assert!(
            from_profile(|k| (k == RPC_FIELD).then(|| field.clone()), 9_000).is_empty(),
            "expired"
        );
    }

    #[test]
    fn live_publishes_and_reads_back_with_its_link_checked() {
        let live = crate::activity_obs::seen(1_000, stream_link("https://twitch.tv/someone")).activity;
        let seen = Seen {
            activity: live,
            playing: true,
            heard: false,
            art: None,
        };
        let record = Record {
            updated: 1_000,
            until: 9_000,
            seen: vec![seen],
        };
        let shown = merge(&[("DESK".into(), record)], 2_000);
        assert_eq!(shown.publisher.as_deref(), Some("DESK"));
        let entries = to_rpc(&shown);
        assert_eq!(entries[0]["type"], LIVE_TYPE);
        let back = from_profile(|k| (k == RPC_FIELD).then(|| Value::Array(entries.clone())), 2_000);
        assert_eq!(back.len(), 1);
        assert_eq!((back[0].kind, back[0].name.as_str()), (Kind::Live, "Live"));
        assert_eq!(back[0].link.as_deref(), Some("https://twitch.tv/someone"));
        assert_eq!(back[0].since, Some(1_000));
        // Past its expiry, gone.
        assert!(from_profile(|k| (k == RPC_FIELD).then(|| Value::Array(entries.clone())), 9_000).is_empty());

        assert_eq!(stream_link("http://twitch.tv/x"), None);
        assert_eq!(stream_link("https://me:pw@twitch.tv/x"), None);
        assert_eq!(stream_link("https://twitch.tv:8443/x"), None);
        assert_eq!(stream_link("javascript:alert(1)"), None);
        let other = json!([{"type": LIVE_TYPE, "name": "Live", "com.miscord.link": "http://evil.example"}]);
        assert_eq!(from_profile(|k| (k == RPC_FIELD).then(|| other.clone()), 0)[0].link, None);
    }

    #[test]
    fn what_others_publish_is_read_carefully() {
        let field = json!([
            { "type": "m.rpc.music", "track": "  ", "expiry": 5000 },
            { "type": "m.rpc.activity", "name": "Voxel Sandbox Game", "state": "Playing on a server",
              "details": "Overworld", "large_icon_url": "data:image/png;base64,AAAA", "expiry": 5000 },
            { "type": "m.rpc.other", "name": "?", "expiry": 5000 },
            "not an entry",
        ]);
        let back = from_profile(|k| (k == RPC_STABLE).then(|| field.clone()), 1_000);
        assert_eq!(back.len(), 1);
        assert_eq!(back[0].name, "Voxel Sandbox Game");
        assert_eq!(back[0].details.as_deref(), Some("Overworld · Playing on a server"));
        assert_eq!(back[0].picture, None, "only mxc:// pictures");
    }

    #[test]
    fn a_message_carries_names_alone_and_reads_back() {
        let mut g = game("HOG", 1000);
        g.picture = Some("mxc://s/art".into());
        g.details = Some("Chapter 3".into());
        let shown = Shown {
            live: None,
            game: Some(g),
            music: Some(music("Song", 2000)),
            publisher: Some("A".into()),
            until: 10_000,
        };
        assert_eq!(message_stamp(&shown, 10_000), None, "not once it's stopped counting");
        let stamp = message_stamp(&shown, 5000).unwrap();
        let text = stamp.to_string();
        assert!(
            !text.contains("mxc") && !text.contains("since") && !text.contains("Chapter"),
            "{text}"
        );
        let back = on_message(&json!({ MESSAGE_FIELD: stamp }));
        assert_eq!(back.len(), 2);
        assert_eq!((back[0].kind, back[0].name.as_str()), (Kind::Game, "HOG"));
        assert_eq!(
            (back[1].name.as_str(), back[1].artist.as_deref()),
            ("Song", Some("Artist"))
        );
        assert_eq!(message_stamp(&Shown::default(), 0), None);
    }

    #[test]
    fn what_a_message_says_is_read_carefully() {
        assert!(on_message(&json!({ "body": "hi" })).is_empty());
        assert!(on_message(&json!({ MESSAGE_FIELD: "HOG" })).is_empty());
        let read = on_message(&json!({ MESSAGE_FIELD: [
            { "kind": "music", "name": "B", "picture": "mxc://s/x", "since": 5 },
            { "kind": "music", "name": "A" },
            { "kind": "game", "name": "  " },
        ] }));
        assert_eq!(read.len(), 1, "one of a kind, none without a name");
        assert_eq!(
            (read[0].name.as_str(), read[0].picture.as_ref(), read[0].since),
            ("B", None, None)
        );
    }

    #[test]
    fn what_a_scrobbler_says_is_shown_only_when_its_not_ours() {
        let seen = |a: Activity, playing: bool| Seen {
            activity: a,
            playing,
            heard: false,
            art: None,
        };
        let mut song = music("Song", 0);
        song.artist = Some("Artist".into());
        let heard = Seen {
            heard: true,
            ..seen(song.clone(), true)
        };
        assert!(heard_counts(&heard, None, &[]));
        let mut other = music("Other", 0);
        other.artist = Some("Artist".into());
        assert!(
            !heard_counts(&heard, Some(&seen(other.clone(), true)), &[]),
            "music plays here"
        );
        assert!(
            heard_counts(&heard, Some(&seen(other.clone(), false)), &[]),
            "paused here: another's"
        );
        let mut shouted = song.clone();
        shouted.name = " SONG ".into();
        assert!(
            !heard_counts(&heard, Some(&seen(shouted.clone(), false)), &[]),
            "what we told it, paused"
        );
        assert!(!heard_counts(&heard, None, &[shouted]), "what another device plays");
        assert!(heard_counts(&heard, None, &[other]));
        // Kept in records, and only when it's so.
        let json = serde_json::to_value(&heard).unwrap();
        assert_eq!(json["heard"], true);
        assert!(serde_json::to_value(seen(song, true)).unwrap().get("heard").is_none());
    }

    #[test]
    fn the_settings_say_what_goes() {
        let seen = |a: Activity| Seen {
            activity: a,
            playing: true,
            heard: false,
            art: None,
        };
        let off = Settings::default();
        assert!(!off.allows(&seen(music("Song", 0))), "off until turned on");
        let on = Settings::from_json(r#"{"enabled": true, "games": false, "hidden": ["elisa"]}"#);
        assert!(!on.allows(&seen(game("HOG", 0))));
        assert!(!on.allows(&seen(music("Song", 0))), "Elisa's hidden");
        let mut spotify = music("Song", 0);
        spotify.app = Some("Spotify".into());
        assert!(on.allows(&seen(spotify)));
        let mut firefox = music("A video", 0);
        firefox.app = Some("Mozilla Firefox".into());
        assert!(!on.allows(&seen(firefox.clone())), "browsers only if allowed");
        let browsers = Settings::from_json(r#"{"enabled": true, "browsers": true}"#);
        assert!(browsers.allows(&seen(firefox)));
    }
}
