//! Scrobbling: what this device plays, told to ListenBrainz (or a server
//! that speaks its API, such as Maloja or Koito) as it's heard. Each device
//! scrobbles only what its own players play, so nothing counts twice, and
//! players that scrobble on their own can be left to it.
//!
//! A track counts as Last.fm's rule has it: longer than 30 seconds, and
//! played for half its length or four minutes, whichever comes first
//! (four minutes when its length isn't known). Listens are kept on disk
//! until the service takes them, so none is lost while offline.
//!
//! Last.fm (or a server speaking its API, such as Libre.fm) takes the same
//! listens, with an API key and secret the user makes there, as every app
//! needs its own; see [`crate::lastfm`].
//!
//! The other way round, what a scrobbler elsewhere (on a phone, say) says
//! we're playing can be shown as what we're playing, while nothing plays
//! here; see [`crate::activity::heard_counts`].
//!
//! What to scrobble to is in our account data, sealed with the key our
//! private tags are ([`crate::user_tags`]), as a token is a password: every
//! device of ours that has the key scrobbles, and the homeserver can't read
//! it.

use std::collections::{HashSet, VecDeque};
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::time::Duration;

use matrix_sdk::Client;
use matrix_sdk::reqwest::{self, StatusCode};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tracing::{debug, info};

use crate::activity::{Activity, ActivityHub, Kind, Seen};
use crate::lastfm::{self, Heard, LastFm};
use crate::session::{Error, Result};
use crate::user_tags::{Private, TagKeys};

/// The account data holding where we scrobble, sealed.
pub const EVENT_TYPE: &str = "com.miscord.scrobbling";
/// ListenBrainz's own API.
pub const LISTENBRAINZ: &str = "https://api.listenbrainz.org";
/// Shorter than this isn't a track (Last.fm's rule).
const SHORTEST_MS: u64 = 30_000;
/// Played this long always counts.
const ENOUGH_MS: u64 = 4 * 60_000;
/// Time between looks counted as played no longer than this, so a
/// computer asleep doesn't count as listening.
const GAP_MS: u64 = 30_000;
/// How often the player is looked at.
const EVERY: Duration = Duration::from_secs(5);
/// How long to wait after the service didn't answer: doubled each time it
/// still doesn't, up to [RETRY_MOST].
const RETRY: Duration = Duration::from_secs(60);
const RETRY_MOST: Duration = Duration::from_secs(15 * 60);

/// When to try again after another failure, and the wait it came from.
fn retry_after(last: Option<(std::time::Instant, Duration)>) -> (std::time::Instant, Duration) {
    let wait = last.map_or(RETRY, |(_, wait)| (wait * 2).min(RETRY_MOST));
    (std::time::Instant::now() + wait, wait)
}
/// The most listens kept waiting.
const QUEUE_MAX: usize = 5000;
/// The most listens sent at once.
const BATCH: usize = 100;
/// How often a scrobbler elsewhere is asked what's playing.
const HEAR_EVERY: Duration = Duration::from_secs(30);

/// Where we scrobble, as sealed in the account.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Settings {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub listenbrainz: Option<ListenBrainz>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub lastfm: Option<LastFm>,
    /// What the services say we're playing, shown as what we're playing
    /// while nothing plays here.
    #[serde(default)]
    pub show_heard: bool,
    /// Players left to scrobble on their own, by name, any case.
    #[serde(default)]
    pub skip_players: Vec<String>,
}

/// A ListenBrainz account, or one on a server speaking its API.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct ListenBrainz {
    pub token: String,
    /// The API's root, when it isn't ListenBrainz's own.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub url: Option<String>,
    /// Who the token is, as the server said.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub user: Option<String>,
}

impl ListenBrainz {
    fn root(&self) -> &str {
        self.url.as_deref().unwrap_or(LISTENBRAINZ)
    }
}

/// An API's root as given: trimmed, without a trailing slash, on the web.
pub fn api_root(url: &str) -> Option<String> {
    let url = url.trim().trim_end_matches('/');
    let lower = url.to_ascii_lowercase();
    let host = lower
        .strip_prefix("https://")
        .or_else(|| lower.strip_prefix("http://"))?;
    (!host.is_empty() && !host.contains(char::is_whitespace)).then(|| url.to_owned())
}

/// One play of a track.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Play {
    pub track: String,
    pub artist: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub album: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub player: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub duration_ms: Option<u64>,
    /// When it began (seconds since the epoch).
    pub listened_at: u64,
}

impl Play {
    fn metadata(&self) -> Value {
        let mut info = json!({
            "submission_client": "Miscord",
            "submission_client_version": env!("CARGO_PKG_VERSION"),
        });
        if let Some(player) = &self.player {
            info["media_player"] = player.clone().into();
        }
        if let Some(d) = self.duration_ms {
            info["duration_ms"] = d.into();
        }
        let mut meta = json!({
            "artist_name": self.artist,
            "track_name": self.track,
            "additional_info": info,
        });
        if let Some(album) = &self.album {
            meta["release_name"] = album.clone().into();
        }
        meta
    }
}

/// What to tell the service.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Said {
    /// Started playing.
    NowPlaying(Play),
    /// Played enough to count.
    Listened(Play),
}

/// The play under way.
#[derive(Debug)]
struct Current {
    key: (String, String, Option<String>, Option<String>),
    play: Play,
    /// How long it's been heard, in ms.
    played: u64,
    /// When it was last looked at.
    last: u64,
    playing: bool,
    /// How far in it was, last look.
    position: Option<u64>,
    announced: bool,
    counted: bool,
}

impl Current {
    fn enough(&self) -> bool {
        let long_enough = self.play.duration_ms.is_none_or(|d| d > SHORTEST_MS);
        let needed = self.play.duration_ms.map_or(ENOUGH_MS, |d| (d / 2).min(ENOUGH_MS));
        long_enough && self.played >= needed
    }
}

/// Follows what's playing and says when a track starts and when it's
/// counted.
#[derive(Debug, Default)]
pub struct Scrobbler {
    current: Option<Current>,
}

impl Scrobbler {
    /// What's playing at `now` (ms), and what to say of it. Music only,
    /// with an artist, as the services want one.
    pub fn feed(&mut self, seen: Option<&Seen>, now: u64) -> Vec<Said> {
        let mut said = Vec::new();
        if let Some(c) = &mut self.current {
            if c.playing {
                c.played += now.saturating_sub(c.last).min(GAP_MS);
            }
            c.last = now;
            if !c.counted && c.enough() {
                c.counted = true;
                said.push(Said::Listened(c.play.clone()));
            }
        }
        let Some((seen, artist)) = seen
            .filter(|s| s.activity.kind == Kind::Music)
            .and_then(|s| Some((s, s.activity.artist.clone()?)))
        else {
            self.current = None;
            return said;
        };
        let a = &seen.activity;
        let key = (a.name.clone(), artist.clone(), a.album.clone(), a.app.clone());
        let position = a.since.map(|s| now.saturating_sub(s));
        let again = self.current.as_ref().is_some_and(|c| {
            c.key == key
                // Started over, after counting: played again.
                && !(c.counted
                    && matches!((position, c.position), (Some(p), Some(was)) if p + 10_000 < was))
        });
        if again {
            let c = self.current.as_mut().unwrap();
            c.playing = seen.playing;
            c.position = position;
        } else {
            let started = a.since.filter(|_| seen.playing).unwrap_or(now);
            self.current = Some(Current {
                key,
                play: Play {
                    track: a.name.clone(),
                    artist,
                    album: a.album.clone(),
                    player: a.app.clone(),
                    duration_ms: a.since.zip(a.ends).map(|(s, e)| e.saturating_sub(s)).filter(|d| *d > 0),
                    listened_at: started / 1000,
                },
                played: 0,
                last: now,
                playing: seen.playing,
                position,
                announced: false,
                counted: false,
            });
        }
        let c = self.current.as_mut().unwrap();
        if c.playing && !c.announced {
            c.announced = true;
            said.push(Said::NowPlaying(c.play.clone()));
        }
        said
    }
}

/// Whether `seen` may be scrobbled: not from a player left to itself, nor
/// a browser unless they're allowed.
pub fn scrobbled(seen: &Seen, settings: &Settings, browsers: bool) -> bool {
    let app = seen.activity.app.as_deref().unwrap_or_default();
    let skipped = settings
        .skip_players
        .iter()
        .any(|p| !p.trim().is_empty() && p.trim().eq_ignore_ascii_case(app.trim()));
    !skipped && (browsers || !crate::activity::is_browser(app))
}

/// Where we scrobble, as this device sees it, without the token.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct View {
    /// There are settings, but this device has no key for them yet.
    pub locked: bool,
    /// ListenBrainz's account name, when connected.
    pub listenbrainz_user: Option<String>,
    /// The server, when it isn't ListenBrainz's own.
    pub listenbrainz_url: Option<String>,
    pub listenbrainz_connected: bool,
    /// The service turned the token away: it needs connecting again.
    pub listenbrainz_rejected: bool,
    /// Listens heard but not yet taken by ListenBrainz.
    pub waiting: u32,
    pub lastfm_connected: bool,
    pub lastfm_user: Option<String>,
    /// The server, when it isn't Last.fm's own.
    pub lastfm_url: Option<String>,
    /// Last.fm turned the key or session away: it needs connecting again.
    pub lastfm_rejected: bool,
    pub lastfm_waiting: u32,
    pub show_heard: bool,
    pub skip_players: Vec<String>,
}

/// Where a listen goes.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum To {
    ListenBrainz,
    LastFm,
}

/// Listens waiting to be sent, kept on disk.
#[derive(Debug, Default, Serialize, Deserialize)]
struct Queue {
    /// ListenBrainz's.
    listens: VecDeque<Play>,
    #[serde(default)]
    lastfm: VecDeque<Play>,
}

impl Queue {
    fn of(&mut self, to: To) -> &mut VecDeque<Play> {
        match to {
            To::ListenBrainz => &mut self.listens,
            To::LastFm => &mut self.lastfm,
        }
    }
}

/// Last.fm being let in: the key, secret and server, and the token the
/// user is approving.
#[derive(Clone, Debug)]
struct Approving {
    lastfm: LastFm,
    token: String,
}

/// Scrobbling for a session.
pub struct Scrobbling {
    http: reqwest::Client,
    path: PathBuf,
    queue: Mutex<Queue>,
    /// The tokens and sessions the services turned away.
    rejected: Mutex<HashSet<String>>,
    approving: Mutex<Option<Approving>>,
}

impl Scrobbling {
    /// Keeping its waiting listens in `data_dir`.
    pub fn new(data_dir: &Path) -> Self {
        let path = data_dir.join("scrobble_queue.json");
        let queue = std::fs::read(&path)
            .ok()
            .and_then(|b| serde_json::from_slice(&b).ok())
            .unwrap_or_default();
        Self {
            http: crate::net::builder()
                .user_agent(concat!("Miscord/", env!("CARGO_PKG_VERSION")))
                .timeout(Duration::from_secs(20))
                .build()
                .unwrap_or_default(),
            path,
            queue: Mutex::new(queue),
            rejected: Mutex::default(),
            approving: Mutex::default(),
        }
    }

    fn save(&self, queue: &Queue) {
        match serde_json::to_vec(queue) {
            Ok(bytes) => {
                if let Err(e) = std::fs::write(&self.path, bytes) {
                    debug!("scrobble: couldn't keep the waiting listens: {e}");
                }
            }
            Err(e) => debug!("scrobble: {e}"),
        }
    }

    fn push(&self, play: &Play, to: &[To]) {
        let mut q = self.queue.lock().unwrap();
        for to in to {
            let list = q.of(*to);
            list.push_back(play.clone());
            while list.len() > QUEUE_MAX {
                list.pop_front();
            }
        }
        self.save(&q);
    }

    fn clear(&self, to: To) {
        let mut q = self.queue.lock().unwrap();
        if !q.of(to).is_empty() {
            q.of(to).clear();
            self.save(&q);
        }
    }

    fn waiting(&self, to: To) -> u32 {
        self.queue.lock().unwrap().of(to).len() as u32
    }

    fn is_rejected(&self, secret: &str) -> bool {
        self.rejected.lock().unwrap().contains(secret)
    }

    async fn settings(keys: &TagKeys, client: &Client) -> (Settings, bool) {
        Self::settings_from(keys.open_json(client, EVENT_TYPE).await)
    }

    fn settings_from(private: Private) -> (Settings, bool) {
        match private {
            Private::Nothing => (Settings::default(), false),
            Private::Locked => (Settings::default(), true),
            Private::Open(v) => (serde_json::from_value(v).unwrap_or_default(), false),
        }
    }

    /// Where we scrobble, for the settings.
    pub async fn view(&self, keys: &TagKeys, client: &Client) -> View {
        let (settings, locked) = Self::settings(keys, client).await;
        let lb = settings.listenbrainz.as_ref();
        let lf = settings.lastfm.as_ref();
        View {
            locked,
            listenbrainz_user: lb.and_then(|l| l.user.clone()),
            listenbrainz_url: lb.and_then(|l| l.url.clone()),
            listenbrainz_connected: lb.is_some(),
            listenbrainz_rejected: lb.is_some_and(|l| self.is_rejected(&l.token)),
            waiting: self.waiting(To::ListenBrainz),
            lastfm_connected: lf.is_some(),
            lastfm_user: lf.and_then(|l| l.user.clone()),
            lastfm_url: lf.and_then(|l| l.url.clone()),
            lastfm_rejected: lf.is_some_and(|l| self.is_rejected(&l.session)),
            lastfm_waiting: self.waiting(To::LastFm),
            show_heard: settings.show_heard,
            skip_players: settings.skip_players,
        }
    }

    async fn change(&self, keys: &TagKeys, client: &Client, f: impl FnOnce(&mut Settings)) -> Result<()> {
        let (mut settings, locked) = Self::settings(keys, client).await;
        if locked {
            return Err(Error::Invalid(
                "This device doesn't have the key to your scrobbling yet: open Miscord on another of your devices, \
                 or enter your recovery key, and it gets it."
                    .into(),
            ));
        }
        f(&mut settings);
        keys.seal_json(client, EVENT_TYPE, &serde_json::to_value(&settings)?)
            .await
    }

    /// Connects ListenBrainz (or a server at `url` speaking its API) with
    /// `token`, once the server says it's good; who it is, as the server
    /// says.
    pub async fn connect_listenbrainz(
        &self,
        keys: &TagKeys,
        client: &Client,
        token: &str,
        url: Option<&str>,
    ) -> Result<String> {
        let token = token.trim();
        if token.is_empty() {
            return Err(Error::Invalid("Paste the token from your ListenBrainz settings".into()));
        }
        let url = match url.map(str::trim).filter(|u| !u.is_empty()) {
            Some(u) => Some(api_root(u).ok_or_else(|| Error::Invalid(format!("{u} isn't a web address")))?),
            None => None,
        };
        let lb = ListenBrainz {
            token: token.to_owned(),
            url: url.filter(|u| u != LISTENBRAINZ),
            user: None,
        };
        let user = self.validate(&lb).await?;
        let lb = ListenBrainz {
            user: Some(user.clone()),
            ..lb
        };
        self.change(keys, client, |s| s.listenbrainz = Some(lb)).await?;
        self.rejected.lock().unwrap().remove(token);
        info!("scrobble: connected ListenBrainz");
        Ok(user)
    }

    /// Stops scrobbling to ListenBrainz, forgetting the token and what was
    /// waiting.
    pub async fn disconnect_listenbrainz(&self, keys: &TagKeys, client: &Client) -> Result<()> {
        self.change(keys, client, |s| s.listenbrainz = None).await?;
        self.clear(To::ListenBrainz);
        Ok(())
    }

    /// Begins letting Miscord into Last.fm (or a server at `url` speaking
    /// its API) with the app's `key` and `secret`: the page where the user
    /// approves it, for [`Self::finish_lastfm`] to see when they have.
    pub async fn begin_lastfm(&self, key: &str, secret: &str, url: Option<&str>) -> Result<String> {
        let (key, secret) = (key.trim(), secret.trim());
        if key.is_empty() || secret.is_empty() {
            return Err(Error::Invalid(
                "Both the API key and the shared secret are needed".into(),
            ));
        }
        let url = match url.map(str::trim).filter(|u| !u.is_empty()) {
            Some(u) => Some(api_root(u).ok_or_else(|| Error::Invalid(format!("{u} isn't a web address")))?),
            None => None,
        };
        let lf = LastFm {
            key: key.to_owned(),
            secret: secret.to_owned(),
            session: String::new(),
            user: None,
            url: url.filter(|u| u != lastfm::API),
        };
        let token = lastfm::token(&self.http, lf.root(), key, secret)
            .await
            .map_err(|e| lastfm_trouble(&lf, &e))?;
        let page = lastfm::auth_page(lf.root(), key, &token);
        *self.approving.lock().unwrap() = Some(Approving { lastfm: lf, token });
        Ok(page)
    }

    /// Whether the user has approved Miscord since
    /// [`Self::begin_lastfm`]: who they are once they have, kept sealed
    /// with the session, or `None` while they haven't yet.
    pub async fn finish_lastfm(&self, keys: &TagKeys, client: &Client) -> Result<Option<String>> {
        let Some(Approving { lastfm: lf, token }) = self.approving.lock().unwrap().clone() else {
            return Err(Error::Invalid("Start connecting Last.fm again".into()));
        };
        let found = lastfm::session(&self.http, lf.root(), &lf.key, &lf.secret, &token).await;
        let (session, user) = match found {
            Ok(Some(s)) => s,
            Ok(None) => return Ok(None),
            Err(e) => {
                if !e.later() {
                    *self.approving.lock().unwrap() = None;
                }
                return Err(lastfm_trouble(&lf, &e));
            }
        };
        let lf = LastFm {
            session,
            user: Some(user.clone()),
            ..lf
        };
        self.change(keys, client, |s| s.lastfm = Some(lf)).await?;
        *self.approving.lock().unwrap() = None;
        info!("scrobble: connected Last.fm");
        Ok(Some(user))
    }

    /// Stops scrobbling to Last.fm, forgetting its session and what was
    /// waiting.
    pub async fn disconnect_lastfm(&self, keys: &TagKeys, client: &Client) -> Result<()> {
        *self.approving.lock().unwrap() = None;
        self.change(keys, client, |s| s.lastfm = None).await?;
        self.clear(To::LastFm);
        Ok(())
    }

    /// Whether what the services say we're playing is shown, while nothing
    /// plays here.
    pub async fn set_show_heard(&self, keys: &TagKeys, client: &Client, on: bool) -> Result<()> {
        self.change(keys, client, |s| s.show_heard = on).await
    }

    /// Leaves `players` to scrobble on their own.
    pub async fn set_skip_players(&self, keys: &TagKeys, client: &Client, players: Vec<String>) -> Result<()> {
        let mut players: Vec<String> = players
            .into_iter()
            .map(|p| p.trim().to_owned())
            .filter(|p| !p.is_empty())
            .collect();
        players.dedup_by(|a, b| a.eq_ignore_ascii_case(b));
        self.change(keys, client, |s| s.skip_players = players).await
    }

    async fn validate(&self, lb: &ListenBrainz) -> Result<String> {
        let failed = |e: reqwest::Error| Error::Invalid(format!("Couldn't reach {}: {e}", lb.root()));
        let response = self
            .http
            .get(format!("{}/1/validate-token", lb.root()))
            .header("Authorization", format!("Token {}", lb.token))
            .send()
            .await
            .map_err(failed)?;
        let body = response.bytes().await.map_err(failed)?;
        let body: Value = serde_json::from_slice(&body).unwrap_or_default();
        if body["valid"].as_bool() != Some(true) {
            return Err(Error::Invalid("That token isn't one the server knows".into()));
        }
        Ok(body["user_name"].as_str().unwrap_or_default().to_owned())
    }

    async fn submit(&self, lb: &ListenBrainz, kind: &str, payload: Vec<Value>) -> std::result::Result<(), Sent> {
        let response = self
            .http
            .post(format!("{}/1/submit-listens", lb.root()))
            .header("Authorization", format!("Token {}", lb.token))
            .header("Content-Type", "application/json")
            .body(json!({ "listen_type": kind, "payload": payload }).to_string())
            .send()
            .await
            .map_err(|e| {
                debug!("scrobble: {e}");
                Sent::Later
            })?;
        match response.status() {
            s if s.is_success() => Ok(()),
            StatusCode::UNAUTHORIZED => Err(Sent::Rejected),
            // A listen the server won't have isn't sent again.
            StatusCode::BAD_REQUEST => {
                debug!("scrobble: turned away: {}", response.text().await.unwrap_or_default());
                Err(Sent::Bad)
            }
            s => {
                debug!("scrobble: {s}");
                Err(Sent::Later)
            }
        }
    }

    async fn send_lastfm(&self, lf: &LastFm, plays: &[Play]) -> std::result::Result<(), Sent> {
        lastfm::scrobble(&self.http, lf, plays)
            .await
            .map_err(|e| lastfm_sent(&e))
    }

    /// Sends what's waiting for Last.fm, as much as it takes.
    async fn flush_lastfm(&self, lf: &LastFm) -> std::result::Result<(), Sent> {
        loop {
            let batch: Vec<Play> = self
                .queue
                .lock()
                .unwrap()
                .lastfm
                .iter()
                .take(lastfm::BATCH)
                .cloned()
                .collect();
            if batch.is_empty() {
                return Ok(());
            }
            match self.send_lastfm(lf, &batch).await {
                Ok(()) => self.drop_front(To::LastFm, batch.len()),
                Err(Sent::Bad) if batch.len() == 1 => self.drop_front(To::LastFm, 1),
                Err(Sent::Bad) => {
                    for play in &batch {
                        match self.send_lastfm(lf, std::slice::from_ref(play)).await {
                            Ok(()) | Err(Sent::Bad) => self.drop_front(To::LastFm, 1),
                            Err(e) => return Err(e),
                        }
                    }
                }
                Err(e) => return Err(e),
            }
        }
    }

    /// Sends what's waiting for ListenBrainz, as much as it takes.
    async fn flush(&self, lb: &ListenBrainz) -> std::result::Result<(), Sent> {
        loop {
            let batch: Vec<Play> = self.queue.lock().unwrap().listens.iter().take(BATCH).cloned().collect();
            if batch.is_empty() {
                return Ok(());
            }
            let kind = if batch.len() == 1 { "single" } else { "import" };
            let payload = batch
                .iter()
                .map(|p| json!({ "listened_at": p.listened_at, "track_metadata": p.metadata() }))
                .collect();
            match self.submit(lb, kind, payload).await {
                Ok(()) => self.drop_front(To::ListenBrainz, batch.len()),
                // One the server won't have isn't sent again.
                Err(Sent::Bad) if batch.len() == 1 => self.drop_front(To::ListenBrainz, 1),
                // Sent alone, the one that won't go is found.
                Err(Sent::Bad) => {
                    for play in &batch {
                        let one = json!({ "listened_at": play.listened_at, "track_metadata": play.metadata() });
                        match self.submit(lb, "single", vec![one]).await {
                            Ok(()) | Err(Sent::Bad) => self.drop_front(To::ListenBrainz, 1),
                            Err(e) => return Err(e),
                        }
                    }
                }
                Err(e) => return Err(e),
            }
        }
    }

    fn drop_front(&self, to: To, n: usize) {
        let mut q = self.queue.lock().unwrap();
        let list = q.of(to);
        for _ in 0..n.min(list.len()) {
            list.pop_front();
        }
        self.save(&q);
    }

    /// What ListenBrainz's playing-now says `lb`'s user is playing.
    async fn heard_listenbrainz(&self, lb: &ListenBrainz) -> Option<Heard> {
        let user = lb.user.as_deref()?;
        let mut url = reqwest::Url::parse(lb.root()).ok()?;
        url.path_segments_mut().ok()?.extend(["1", "user", user, "playing-now"]);
        let response = self
            .http
            .get(url)
            .header("Authorization", format!("Token {}", lb.token))
            .send()
            .await
            .map_err(|e| debug!("scrobble: playing now: {e}"))
            .ok()?;
        if !response.status().is_success() {
            debug!("scrobble: playing now: {}", response.status());
            return None;
        }
        let body = response.bytes().await.ok()?;
        listenbrainz_playing_now(&serde_json::from_slice(&body).ok()?)
    }

    /// What the services say we're playing: ListenBrainz's word first.
    async fn heard(&self, lb: Option<&ListenBrainz>, lf: Option<&LastFm>) -> Option<Heard> {
        if let Some(lb) = lb
            && let Some(heard) = self.heard_listenbrainz(lb).await
        {
            return Some(heard);
        }
        match lastfm::playing_now(&self.http, lf?).await {
            Ok(heard) => heard,
            Err(e) => {
                debug!("scrobble: Last.fm's playing now: {}", e.message());
                None
            }
        }
    }

    /// Scrobbles what this device plays, for as long as the session lasts.
    pub async fn run(&self, client: &Client, hub: &ActivityHub, keys: &TagKeys) {
        let mut scrobbler = Scrobbler::default();
        let mut settings = Settings::default();
        let mut read_at: Option<std::time::Instant> = None;
        let mut retry_lb: Option<(std::time::Instant, Duration)> = None;
        let mut retry_lf: Option<(std::time::Instant, Duration)> = None;
        let mut heard_at: Option<std::time::Instant> = None;
        let mut hearing = Hearing::default();
        loop {
            if read_at.is_none_or(|at| at.elapsed() >= Duration::from_secs(30)) {
                // As sync last brought them: asking the homeserver every
                // 30 seconds was a request each time, "not found" for
                // everyone who doesn't scrobble.
                settings = Self::settings_from(keys.open_json_synced(client, EVENT_TYPE).await).0;
                read_at = Some(std::time::Instant::now());
            }
            let lb = settings.listenbrainz.clone().filter(|l| !self.is_rejected(&l.token));
            let lf = settings.lastfm.clone().filter(|l| !self.is_rejected(&l.session));
            hub.set_scrobbling(lb.is_some() || lf.is_some());
            let here = hub.music_here();
            if lb.is_some() || lf.is_some() {
                let seen = here.clone().filter(|s| scrobbled(s, &settings, hub.browsers_allowed()));
                let to: Vec<To> = [lb.as_ref().map(|_| To::ListenBrainz), lf.as_ref().map(|_| To::LastFm)]
                    .into_iter()
                    .flatten()
                    .collect();
                for said in scrobbler.feed(seen.as_ref(), crate::activity_players::now_ms()) {
                    match said {
                        Said::NowPlaying(play) => {
                            if let Some(lb) = &lb {
                                let payload = vec![json!({ "track_metadata": play.metadata() })];
                                if let Err(Sent::Rejected) = self.submit(lb, "playing_now", payload).await {
                                    self.turned_away("ListenBrainz", &lb.token);
                                }
                            }
                            if let Some(lf) = &lf
                                && let Err(e) = lastfm::now_playing(&self.http, lf, &play).await
                                && e.rejected()
                            {
                                self.turned_away("Last.fm", &lf.session);
                            }
                        }
                        Said::Listened(play) => {
                            // Sent when the service is next tried.
                            self.push(&play, &to);
                        }
                    }
                }
                let due = |at: Option<(std::time::Instant, Duration)>| {
                    at.is_none_or(|(at, _)| std::time::Instant::now() >= at)
                };
                if let Some(lb) = &lb
                    && due(retry_lb)
                {
                    match self.flush(lb).await {
                        Ok(()) => retry_lb = None,
                        Err(Sent::Rejected) => self.turned_away("ListenBrainz", &lb.token),
                        Err(_) => retry_lb = Some(retry_after(retry_lb)),
                    }
                }
                if let Some(lf) = &lf
                    && due(retry_lf)
                {
                    match self.flush_lastfm(lf).await {
                        Ok(()) => retry_lf = None,
                        Err(Sent::Rejected) => self.turned_away("Last.fm", &lf.session),
                        Err(_) => retry_lf = Some(retry_after(retry_lf)),
                    }
                }
            } else {
                scrobbler = Scrobbler::default();
            }

            // What a scrobbler elsewhere says, while nothing plays here.
            let listening = settings.show_heard
                && (lb.is_some() || lf.is_some())
                && hub.shares(Kind::Music)
                && !here.as_ref().is_some_and(|h| h.playing);
            if !listening {
                heard_at = None;
                hearing = Hearing::default();
                hub.set_heard(None);
            } else if heard_at.is_none_or(|at| at.elapsed() >= HEAR_EVERY) {
                heard_at = Some(std::time::Instant::now());
                let heard = self.heard(lb.as_ref(), lf.as_ref()).await;
                hub.set_heard(hearing.seen(heard, crate::activity_players::now_ms()));
            }
            // Nothing to scrobble to: nothing to do until the settings are
            // next read, which is when one being set up would be noticed.
            let idle = lb.is_none() && lf.is_none();
            tokio::time::sleep(if idle { Duration::from_secs(30) } else { EVERY }).await;
        }
    }

    fn turned_away(&self, service: &str, secret: &str) {
        info!("scrobble: {service} turned us away");
        self.rejected.lock().unwrap().insert(secret.to_owned());
    }
}

/// What's heard, as it goes on: when each track was first heard, as the
/// services don't say when it began.
#[derive(Debug, Default)]
struct Hearing {
    current: Option<(String, String, u64)>,
}

impl Hearing {
    fn seen(&mut self, heard: Option<Heard>, now: u64) -> Option<Seen> {
        let Some(h) = heard else {
            self.current = None;
            return None;
        };
        let since = match &self.current {
            Some((track, artist, since)) if *track == h.track && *artist == h.artist => *since,
            _ => now,
        };
        self.current = Some((h.track.clone(), h.artist.clone(), since));
        Some(Seen {
            activity: Activity {
                kind: Kind::Music,
                name: h.track,
                artist: Some(h.artist),
                album: h.album,
                app: h.player,
                details: None,
                since: Some(since),
                ends: None,
                picture: None,
                link: None,
                join: None,
            },
            playing: true,
            heard: true,
            art: h.picture.map(crate::activity_art::Art::Web),
        })
    }
}

/// What ListenBrainz's playing-now says is playing, unless Miscord said it
/// (a device of ours, which shows it itself).
pub fn listenbrainz_playing_now(body: &Value) -> Option<Heard> {
    let listen = body["payload"]["listens"].as_array()?.first()?;
    let m = &listen["track_metadata"];
    let info = &m["additional_info"];
    if info["submission_client"].as_str() == Some("Miscord") {
        return None;
    }
    let text = |v: &Value| v.as_str().map(str::trim).filter(|s| !s.is_empty()).map(str::to_owned);
    Some(Heard {
        track: text(&m["track_name"])?,
        artist: text(&m["artist_name"])?,
        album: text(&m["release_name"]),
        player: text(&info["media_player"]).or_else(|| text(&info["music_service_name"])),
        duration_ms: info["duration_ms"]
            .as_u64()
            .or_else(|| info["duration"].as_u64().map(|s| s * 1000)),
        picture: None,
    })
}

/// Last.fm's trouble, as the user's told it.
fn lastfm_trouble(lf: &LastFm, e: &lastfm::Failed) -> Error {
    let message = e.message();
    Error::Invalid(match e {
        lastfm::Failed::Said(10 | 26, _) => "Last.fm doesn't know that API key".into(),
        lastfm::Failed::Said(13, _) => "That shared secret isn't the key's".into(),
        lastfm::Failed::Said(15 | 4, _) => "That took too long: start connecting again".into(),
        lastfm::Failed::Later(_) => format!("Couldn't reach {}: {message}", lf.root()),
        lastfm::Failed::Said(_, _) => format!("Last.fm said: {message}"),
    })
}

fn lastfm_sent(e: &lastfm::Failed) -> Sent {
    if e.rejected() {
        Sent::Rejected
    } else if e.later() {
        Sent::Later
    } else {
        Sent::Bad
    }
}

/// Why a submission didn't go.
#[derive(Debug)]
enum Sent {
    /// Try again later.
    Later,
    /// The token's no good.
    Rejected,
    /// The server won't have what was sent.
    Bad,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_service_that_stays_down_is_tried_less_often() {
        let mut last = None;
        let mut waits = Vec::new();
        for _ in 0..7 {
            let next = retry_after(last);
            waits.push(next.1.as_secs());
            last = Some(next);
        }
        assert_eq!(waits, [60, 120, 240, 480, 900, 900, 900]);
    }
    use crate::activity::Activity;

    fn track(name: &str, since: u64, ends: Option<u64>, playing: bool) -> Seen {
        Seen {
            activity: Activity {
                kind: Kind::Music,
                name: name.into(),
                artist: Some("Artist".into()),
                album: Some("Album".into()),
                app: Some("Elisa".into()),
                details: None,
                since: Some(since),
                ends,
                picture: None,
                link: None,
                join: None,
            },
            playing,
            heard: false,
            art: None,
        }
    }

    fn listened(said: &[Said]) -> Vec<&str> {
        said.iter()
            .filter_map(|s| match s {
                Said::Listened(p) => Some(p.track.as_str()),
                _ => None,
            })
            .collect()
    }

    #[test]
    fn counts_a_track_at_half_its_length() {
        let mut s = Scrobbler::default();
        // Three minutes long, begun at 1000 s.
        let t = track("A", 1_000_000, Some(1_180_000), true);
        let said = s.feed(Some(&t), 1_000_000);
        assert!(matches!(&said[..], [Said::NowPlaying(p)] if p.listened_at == 1000 && p.duration_ms == Some(180_000)));
        let mut at = 1_000_000;
        let mut all = Vec::new();
        while at < 1_100_000 {
            at += 5_000;
            all.extend(s.feed(Some(&t), at));
        }
        assert_eq!(listened(&all), ["A"]);
        // Once.
        assert!(listened(&s.feed(Some(&t), at + 5_000)).is_empty());
    }

    #[test]
    fn paused_time_and_sleep_dont_count() {
        let mut s = Scrobbler::default();
        let playing = track("A", 0, Some(600_000), true);
        let paused = track("A", 0, Some(600_000), false);
        s.feed(Some(&playing), 0);
        s.feed(Some(&playing), 60_000); // a long gap counts as 30 s
        s.feed(Some(&paused), 65_000);
        let said = s.feed(Some(&paused), 1_000_000);
        assert!(listened(&said).is_empty());
        let mut at = 1_000_000;
        let mut all = Vec::new();
        for _ in 0..42 {
            at += 5_000;
            all.extend(s.feed(Some(&playing), at));
        }
        // 35 s, then (the first look still paused) 205 s more: four minutes.
        assert_eq!(listened(&all), ["A"]);
    }

    #[test]
    fn short_tracks_and_ones_without_an_artist_arent_counted() {
        let mut s = Scrobbler::default();
        let short = track("Jingle", 0, Some(20_000), true);
        let mut all = Vec::new();
        for at in (0..=60_000).step_by(5_000) {
            all.extend(s.feed(Some(&short), at));
        }
        assert!(listened(&all).is_empty());
        let mut nameless = track("B", 0, None, true);
        nameless.activity.artist = None;
        assert!(s.feed(Some(&nameless), 0).is_empty());
    }

    #[test]
    fn a_track_skipped_to_the_next_ends_its_play() {
        let mut s = Scrobbler::default();
        let a = track("A", 0, Some(200_000), true);
        let mut all = Vec::new();
        for at in (0..=95_000).step_by(5_000) {
            all.extend(s.feed(Some(&a), at));
        }
        let b = track("B", 100_000, Some(300_000), true);
        // A had 95 s; heard 5 s more before B's look: 100 s, counted.
        all.extend(s.feed(Some(&b), 100_000));
        assert_eq!(listened(&all), ["A"]);
        assert!(all.iter().any(|x| matches!(x, Said::NowPlaying(p) if p.track == "B")));
    }

    #[test]
    fn a_track_played_again_counts_again() {
        let mut s = Scrobbler::default();
        let first = track("A", 0, Some(100_000), true);
        let mut all = Vec::new();
        for at in (0..=60_000).step_by(5_000) {
            all.extend(s.feed(Some(&first), at));
        }
        let again = track("A", 100_000, Some(200_000), true);
        for at in (100_000..=160_000).step_by(5_000) {
            all.extend(s.feed(Some(&again), at));
        }
        assert_eq!(listened(&all), ["A", "A"]);
    }

    #[test]
    fn players_left_to_themselves_and_browsers_are_passed_over() {
        let settings = Settings {
            skip_players: vec![" elisa ".into()],
            ..Settings::default()
        };
        let t = track("A", 0, None, true);
        assert!(!scrobbled(&t, &settings, false));
        let mut f = t.clone();
        f.activity.app = Some("Firefox".into());
        assert!(!scrobbled(&f, &Settings::default(), false));
        assert!(scrobbled(&f, &Settings::default(), true));
        assert!(scrobbled(&t, &Settings::default(), false));
    }

    #[test]
    fn says_what_listenbrainz_wants() {
        let p = Play {
            track: "T".into(),
            artist: "A".into(),
            album: None,
            player: Some("Elisa".into()),
            duration_ms: Some(1000),
            listened_at: 5,
        };
        let m = p.metadata();
        assert_eq!(m["artist_name"], "A");
        assert_eq!(m["track_name"], "T");
        assert!(m.get("release_name").is_none());
        assert_eq!(m["additional_info"]["media_player"], "Elisa");
        assert_eq!(m["additional_info"]["submission_client"], "Miscord");
    }

    #[test]
    fn hears_listenbrainz_but_not_ourselves() {
        let body = json!({"payload": {"count": 1, "playing_now": true, "listens": [{
            "playing_now": true,
            "track_metadata": {
                "artist_name": "Artist", "track_name": "Song", "release_name": "",
                "additional_info": {"media_player": "Poweramp", "submission_client": "Pano Scrobbler", "duration": 200}
            }
        }]}});
        let heard = listenbrainz_playing_now(&body).unwrap();
        assert_eq!((heard.track.as_str(), heard.artist.as_str()), ("Song", "Artist"));
        assert_eq!(heard.album, None);
        assert_eq!(heard.player.as_deref(), Some("Poweramp"));
        assert_eq!(heard.duration_ms, Some(200_000));
        let mut ours = body.clone();
        ours["payload"]["listens"][0]["track_metadata"]["additional_info"]["submission_client"] = "Miscord".into();
        assert_eq!(
            listenbrainz_playing_now(&ours),
            None,
            "a device of ours shows it itself"
        );
        assert_eq!(
            listenbrainz_playing_now(&json!({"payload": {"count": 0, "listens": []}})),
            None
        );
    }

    #[test]
    fn a_heard_track_keeps_when_it_was_first_heard() {
        let heard = |track: &str| Heard {
            track: track.into(),
            artist: "A".into(),
            album: None,
            player: None,
            duration_ms: None,
            picture: Some("https://x/y.png".into()),
        };
        let mut h = Hearing::default();
        let first = h.seen(Some(heard("One")), 1000).unwrap();
        assert!(first.heard && first.playing);
        assert!(matches!(first.art, Some(crate::activity_art::Art::Web(_))));
        assert_eq!(h.seen(Some(heard("One")), 31_000).unwrap().activity.since, Some(1000));
        assert_eq!(h.seen(Some(heard("Two")), 61_000).unwrap().activity.since, Some(61_000));
        assert_eq!(h.seen(None, 91_000), None);
        assert_eq!(
            h.seen(Some(heard("Two")), 121_000).unwrap().activity.since,
            Some(121_000)
        );
    }

    #[test]
    fn old_queues_are_listenbrainzs() {
        let q: Queue =
            serde_json::from_str(r#"{"listens": [{"track": "T", "artist": "A", "listened_at": 1}]}"#).unwrap();
        assert_eq!((q.listens.len(), q.lastfm.len()), (1, 0));
    }

    #[test]
    fn api_roots_are_web_addresses() {
        assert_eq!(
            api_root(" https://lb.example/api/ ").as_deref(),
            Some("https://lb.example/api")
        );
        assert_eq!(
            api_root("http://maloja.lan:42010/apis/listenbrainz").as_deref(),
            Some("http://maloja.lan:42010/apis/listenbrainz")
        );
        assert_eq!(api_root("lb.example"), None);
        assert_eq!(api_root("https://"), None);
    }
}
