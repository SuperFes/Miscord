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
//! What to scrobble to is in our account data, sealed with the key our
//! private tags are ([`crate::user_tags`]), as a token is a password: every
//! device of ours that has the key scrobbles, and the homeserver can't read
//! it.

use std::collections::VecDeque;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::time::Duration;

use matrix_sdk::Client;
use matrix_sdk::reqwest::{self, StatusCode};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tracing::{debug, info};

use crate::activity::{ActivityHub, Kind, Seen};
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
/// How long to wait after the service didn't answer.
const RETRY: Duration = Duration::from_secs(60);
/// The most listens kept waiting.
const QUEUE_MAX: usize = 5000;
/// The most listens sent at once.
const BATCH: usize = 100;

/// Where we scrobble, as sealed in the account.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Settings {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub listenbrainz: Option<ListenBrainz>,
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
    pub skip_players: Vec<String>,
    /// Listens heard but not yet taken.
    pub waiting: u32,
}

/// Listens waiting to be sent, kept on disk.
#[derive(Debug, Default, Serialize, Deserialize)]
struct Queue {
    listens: VecDeque<Play>,
}

/// Scrobbling for a session.
pub struct Scrobbling {
    http: reqwest::Client,
    path: PathBuf,
    queue: Mutex<Queue>,
    /// The token the service last turned away.
    rejected: Mutex<Option<String>>,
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
            http: reqwest::Client::builder()
                .user_agent(concat!("Miscord/", env!("CARGO_PKG_VERSION")))
                .timeout(Duration::from_secs(20))
                .build()
                .unwrap_or_default(),
            path,
            queue: Mutex::new(queue),
            rejected: Mutex::default(),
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

    fn push(&self, play: Play) {
        let mut q = self.queue.lock().unwrap();
        q.listens.push_back(play);
        while q.listens.len() > QUEUE_MAX {
            q.listens.pop_front();
        }
        self.save(&q);
    }

    fn clear(&self) {
        let mut q = self.queue.lock().unwrap();
        if !q.listens.is_empty() {
            q.listens.clear();
            self.save(&q);
        }
    }

    async fn settings(keys: &TagKeys, client: &Client) -> (Settings, bool) {
        match keys.open_json(client, EVENT_TYPE).await {
            Private::Nothing => (Settings::default(), false),
            Private::Locked => (Settings::default(), true),
            Private::Open(v) => (serde_json::from_value(v).unwrap_or_default(), false),
        }
    }

    /// Where we scrobble, for the settings.
    pub async fn view(&self, keys: &TagKeys, client: &Client) -> View {
        let (settings, locked) = Self::settings(keys, client).await;
        let lb = settings.listenbrainz.as_ref();
        View {
            locked,
            listenbrainz_user: lb.and_then(|l| l.user.clone()),
            listenbrainz_url: lb.and_then(|l| l.url.clone()),
            listenbrainz_connected: lb.is_some(),
            listenbrainz_rejected: lb.is_some_and(|l| self.rejected.lock().unwrap().as_deref() == Some(&l.token)),
            skip_players: settings.skip_players,
            waiting: self.queue.lock().unwrap().listens.len() as u32,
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
        *self.rejected.lock().unwrap() = None;
        info!("scrobble: connected ListenBrainz");
        Ok(user)
    }

    /// Stops scrobbling to ListenBrainz, forgetting the token and what was
    /// waiting.
    pub async fn disconnect_listenbrainz(&self, keys: &TagKeys, client: &Client) -> Result<()> {
        self.change(keys, client, |s| s.listenbrainz = None).await?;
        self.clear();
        Ok(())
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

    /// Sends what's waiting, as much as the service takes.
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
                Ok(()) => self.drop_front(batch.len()),
                // One the server won't have isn't sent again.
                Err(Sent::Bad) if batch.len() == 1 => self.drop_front(1),
                // Sent alone, the one that won't go is found.
                Err(Sent::Bad) => {
                    for play in &batch {
                        let one = json!({ "listened_at": play.listened_at, "track_metadata": play.metadata() });
                        match self.submit(lb, "single", vec![one]).await {
                            Ok(()) | Err(Sent::Bad) => self.drop_front(1),
                            Err(e) => return Err(e),
                        }
                    }
                }
                Err(e) => return Err(e),
            }
        }
    }

    fn drop_front(&self, n: usize) {
        let mut q = self.queue.lock().unwrap();
        for _ in 0..n.min(q.listens.len()) {
            q.listens.pop_front();
        }
        self.save(&q);
    }

    /// Scrobbles what this device plays, for as long as the session lasts.
    pub async fn run(&self, client: &Client, hub: &ActivityHub, keys: &TagKeys) {
        let mut scrobbler = Scrobbler::default();
        let mut settings = Settings::default();
        let mut read_at: Option<std::time::Instant> = None;
        let mut retry_at: Option<std::time::Instant> = None;
        loop {
            if read_at.is_none_or(|at| at.elapsed() >= Duration::from_secs(30)) {
                settings = Self::settings(keys, client).await.0;
                read_at = Some(std::time::Instant::now());
            }
            let lb = settings
                .listenbrainz
                .clone()
                .filter(|l| self.rejected.lock().unwrap().as_deref() != Some(&l.token));
            hub.set_scrobbling(lb.is_some());
            if let Some(lb) = &lb {
                let seen = hub
                    .music_here()
                    .filter(|s| scrobbled(s, &settings, hub.browsers_allowed()));
                for said in scrobbler.feed(seen.as_ref(), crate::activity_players::now_ms()) {
                    match said {
                        Said::NowPlaying(play) => {
                            let payload = vec![json!({ "track_metadata": play.metadata() })];
                            if let Err(Sent::Rejected) = self.submit(lb, "playing_now", payload).await {
                                self.turned_away(lb);
                            }
                        }
                        Said::Listened(play) => {
                            self.push(play);
                            retry_at = None;
                        }
                    }
                }
                if retry_at.is_none_or(|at| std::time::Instant::now() >= at) {
                    match self.flush(lb).await {
                        Ok(()) => retry_at = None,
                        Err(Sent::Rejected) => self.turned_away(lb),
                        Err(_) => retry_at = Some(std::time::Instant::now() + RETRY),
                    }
                }
            } else {
                scrobbler = Scrobbler::default();
            }
            tokio::time::sleep(EVERY).await;
        }
    }

    fn turned_away(&self, lb: &ListenBrainz) {
        info!("scrobble: ListenBrainz turned the token away");
        *self.rejected.lock().unwrap() = Some(lb.token.clone());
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
            },
            playing,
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
