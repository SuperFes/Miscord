//! Music on Linux, from the players on the session bus (MPRIS): Spotify,
//! Elisa, mpv with mpv-mpris, browsers. Asked every few seconds, and only
//! while music is shared at all.

use std::collections::HashMap;
use std::sync::Arc;
use std::time::Duration;

use zbus::Connection;
use zbus::names::InterfaceName;
use zbus::zvariant::{OwnedValue, Value};

use crate::activity::{Activity, ActivityHub, Kind, Seen};

const PREFIX: &str = "org.mpris.MediaPlayer2.";
const PATH: &str = "/org/mpris/MediaPlayer2";
/// How often the players are asked.
const EVERY: Duration = Duration::from_secs(3);
/// A track's start moves by more than this only when it's been sought in.
const SEEK: u64 = 2_000;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Playback {
    Playing,
    Paused,
    Stopped,
}

/// One player as it answered.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Player {
    /// Its bus name, which tells players apart.
    pub bus: String,
    /// What it calls itself: "Elisa", "Mozilla Firefox".
    pub identity: Option<String>,
    pub playback: Playback,
    pub title: Option<String>,
    pub artist: Option<String>,
    pub album: Option<String>,
    /// The track's length and how far in it is, in milliseconds.
    pub length: Option<u64>,
    pub position: Option<u64>,
}

/// When each player's track started, kept steady across asks.
#[derive(Default)]
pub struct Starts(HashMap<String, (String, u64)>);

impl Starts {
    fn since(&mut self, player: &Player, now: u64) -> u64 {
        let title = player.title.clone().unwrap_or_default();
        let here = now.saturating_sub(player.position.unwrap_or(0));
        let entry = self
            .0
            .entry(player.bus.clone())
            .or_insert_with(|| (title.clone(), here));
        // A new track, a seek, or a pause that's moved its start on.
        if entry.0 != title || entry.1.abs_diff(here) > SEEK && player.playback == Playback::Playing {
            *entry = (title, here);
        }
        entry.1
    }
}

/// What's on, from `players`: the one playing that started last, or else
/// one paused (said, so it's known not to be playing).
pub fn pick(players: &[Player], starts: &mut Starts, now: u64) -> Option<Seen> {
    starts.0.retain(|bus, _| players.iter().any(|p| p.bus == *bus));
    let mut best: Option<(bool, u64, Seen)> = None;
    for p in players.iter().filter(|p| p.playback != Playback::Stopped) {
        let Some(name) = p.title.clone().filter(|t| !t.trim().is_empty()) else {
            continue;
        };
        let since = starts.since(p, now);
        let playing = p.playback == Playback::Playing;
        let seen = Seen {
            activity: Activity {
                kind: Kind::Music,
                name,
                artist: p.artist.clone(),
                album: p.album.clone(),
                app: p.identity.clone(),
                details: None,
                since: Some(since),
                ends: p.length.filter(|l| *l > 0).map(|l| since + l),
                picture: None,
            },
            playing,
        };
        if best.as_ref().is_none_or(|(bp, bs, _)| (playing, since) > (*bp, *bs)) {
            best = Some((playing, since, seen));
        }
    }
    best.map(|b| b.2)
}

fn text(v: &Value<'_>) -> Option<String> {
    match v {
        Value::Str(s) => Some(s.to_string()),
        Value::Value(inner) => text(inner),
        Value::Array(a) => {
            let parts: Vec<String> = a.iter().filter_map(text).filter(|s| !s.trim().is_empty()).collect();
            (!parts.is_empty()).then(|| parts.join(", "))
        }
        _ => None,
    }
}

fn micros(v: &Value<'_>) -> Option<u64> {
    let us = match v {
        Value::I64(n) => u64::try_from(*n).ok()?,
        Value::U64(n) => *n,
        Value::I32(n) => u64::try_from(*n).ok()?,
        Value::U32(n) => u64::from(*n),
        Value::F64(n) if *n >= 0.0 => *n as u64,
        Value::Value(inner) => return micros(inner),
        _ => return None,
    };
    Some(us / 1000)
}

async fn ask(conn: &Connection, bus: &str) -> zbus::Result<Player> {
    let props = zbus::fdo::PropertiesProxy::builder(conn)
        .destination(bus.to_owned())?
        .path(PATH)?
        .build()
        .await?;
    let player: HashMap<String, OwnedValue> = props
        .get_all(InterfaceName::from_static_str_unchecked(
            "org.mpris.MediaPlayer2.Player",
        ))
        .await?;
    let identity = props
        .get(
            InterfaceName::from_static_str_unchecked("org.mpris.MediaPlayer2"),
            "Identity",
        )
        .await
        .ok()
        .and_then(|v| text(&v));
    let playback = match player.get("PlaybackStatus").and_then(|v| text(v)).as_deref() {
        Some("Playing") => Playback::Playing,
        Some("Paused") => Playback::Paused,
        _ => Playback::Stopped,
    };
    let meta: HashMap<String, Value<'_>> = match player.get("Metadata") {
        Some(v) => match &**v {
            Value::Dict(d) => d
                .iter()
                .filter_map(|(k, v)| Some((text(k)?, v.try_clone().ok()?)))
                .collect(),
            _ => HashMap::new(),
        },
        None => HashMap::new(),
    };
    Ok(Player {
        bus: bus.to_owned(),
        identity,
        playback,
        title: meta.get("xesam:title").and_then(text),
        artist: meta.get("xesam:artist").and_then(text),
        album: meta.get("xesam:album").and_then(text),
        length: meta.get("mpris:length").and_then(micros),
        position: player.get("Position").and_then(|v| micros(v)),
    })
}

/// Programs on the bus under names of their own, each looked at once for
/// an MPRIS player (Amarok keeps its on `org.kde.amarok`): whether it has
/// one.
#[derive(Default)]
pub struct Others(HashMap<String, bool>);

/// Names that are never players.
fn never_a_player(name: &str) -> bool {
    name.starts_with(':')
        || name.starts_with(PREFIX)
        || [
            "org.freedesktop.",
            "org.gtk.",
            "org.a11y.",
            "ca.desrt.",
            "org.kde.kded",
            "org.kde.KWin",
            "org.kde.plasma",
        ]
        .iter()
        .any(|p| name.starts_with(p))
}

async fn has_player(conn: &Connection, bus: &str) -> bool {
    let ask = async {
        let props = zbus::fdo::PropertiesProxy::builder(conn)
            .destination(bus.to_owned())?
            .path(PATH)?
            .build()
            .await?;
        props
            .get(
                InterfaceName::from_static_str_unchecked("org.mpris.MediaPlayer2.Player"),
                "PlaybackStatus",
            )
            .await?;
        zbus::Result::Ok(())
    };
    matches!(tokio::time::timeout(Duration::from_millis(500), ask).await, Ok(Ok(())))
}

async fn players(conn: &Connection, others: &mut Others) -> zbus::Result<Vec<Player>> {
    let names = zbus::fdo::DBusProxy::new(conn).await?.list_names().await?;
    let names: Vec<&str> = names.iter().map(|n| n.as_str()).collect();
    others.0.retain(|n, _| names.contains(&n.as_str()));
    for name in names.iter().filter(|n| !never_a_player(n)) {
        if !others.0.contains_key(*name) {
            let found = has_player(conn, name).await;
            others.0.insert((*name).to_owned(), found);
        }
    }
    let mut found = Vec::new();
    let named = names.iter().copied().filter(|n| n.starts_with(PREFIX));
    let own = others.0.iter().filter(|(_, p)| **p).map(|(n, _)| n.as_str());
    for name in named.chain(own) {
        match ask(conn, name).await {
            Ok(p) => found.push(p),
            Err(e) => tracing::debug!("mpris: {name}: {e}"),
        }
    }
    Ok(found)
}

fn now_ms() -> u64 {
    matrix_sdk::ruma::MilliSecondsSinceUnixEpoch::now().get().into()
}

/// Tells `hub` what's playing here, for as long as the session lasts.
pub async fn watch(hub: Arc<ActivityHub>) {
    let mut conn: Option<Connection> = None;
    let mut starts = Starts::default();
    let mut others = Others::default();
    loop {
        if !hub.wants(Kind::Music) {
            hub.set_here(Kind::Music, None);
            conn = None;
            tokio::time::sleep(Duration::from_secs(10)).await;
            continue;
        }
        if conn.is_none() {
            match Connection::session().await {
                Ok(c) => conn = Some(c),
                Err(e) => {
                    tracing::debug!("mpris: no session bus: {e}");
                    tokio::time::sleep(Duration::from_secs(60)).await;
                    continue;
                }
            }
        }
        match players(conn.as_ref().unwrap(), &mut others).await {
            Ok(found) => hub.set_here(Kind::Music, pick(&found, &mut starts, now_ms())),
            Err(e) => {
                tracing::debug!("mpris: {e}");
                conn = None;
            }
        }
        tokio::time::sleep(EVERY).await;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn player(bus: &str, playback: Playback, title: &str, position: u64) -> Player {
        Player {
            bus: bus.into(),
            identity: Some(bus.trim_start_matches(PREFIX).into()),
            playback,
            title: Some(title.into()),
            artist: Some("Artist".into()),
            album: None,
            length: Some(200_000),
            position: Some(position),
        }
    }

    #[test]
    fn playing_beats_paused_and_the_last_started_wins() {
        let mut starts = Starts::default();
        let players = [
            player("org.mpris.MediaPlayer2.elisa", Playback::Paused, "Paused one", 1_000),
            player("org.mpris.MediaPlayer2.spotify", Playback::Playing, "Older", 90_000),
            player("org.mpris.MediaPlayer2.mpv", Playback::Playing, "Newer", 5_000),
            player("org.mpris.MediaPlayer2.vlc", Playback::Stopped, "Stopped", 0),
        ];
        let seen = pick(&players, &mut starts, 100_000).unwrap();
        assert!(seen.playing);
        assert_eq!(seen.activity.name, "Newer");
        assert_eq!(seen.activity.since, Some(95_000));
        assert_eq!(seen.activity.ends, Some(295_000));

        let paused = pick(&players[..1], &mut starts, 100_000).unwrap();
        assert!(!paused.playing, "a paused song is said, not shown");
        assert_eq!(pick(&players[3..], &mut starts, 100_000), None);
    }

    #[test]
    fn a_tracks_start_holds_steady_until_its_sought() {
        let mut starts = Starts::default();
        let p = |position| {
            [player(
                "org.mpris.MediaPlayer2.elisa",
                Playback::Playing,
                "Song",
                position,
            )]
        };
        let first = pick(&p(10_000), &mut starts, 50_000).unwrap().activity.since;
        assert_eq!(first, Some(40_000));
        // Three seconds on, give or take the time asking took.
        let later = pick(&p(13_300), &mut starts, 53_000).unwrap().activity.since;
        assert_eq!(later, first);
        // Sought a minute ahead.
        let sought = pick(&p(80_000), &mut starts, 60_000).unwrap().activity.since;
        assert_eq!(sought, Some(0));
        let sought = pick(&p(30_000), &mut starts, 120_000).unwrap().activity.since;
        assert_eq!(sought, Some(90_000));
    }

    /// A look at this machine's players: `cargo test -p miscord-core
    /// activity_mpris -- --ignored --nocapture`.
    #[tokio::test]
    #[ignore]
    async fn this_machines_players() {
        let conn = Connection::session().await.unwrap();
        let found = players(&conn, &mut Others::default()).await.unwrap();
        for p in &found {
            println!("{p:?}");
        }
        println!("picked: {:?}", pick(&found, &mut Starts::default(), now_ms()));
    }
}
