//! What's on in the media players a device has, however it asks them (MPRIS
//! on Linux, the media controls on Windows): the one playing that started
//! last, with when its track started kept steady while it plays on.

use std::collections::HashMap;

use crate::activity::{Activity, Kind, Seen};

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
    /// What tells players apart: a bus name, an app id.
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
    /// Where the track's cover is.
    pub art: Option<crate::activity_art::Art>,
    /// The track's address, as the player gives it.
    pub url: Option<String>,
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
                link: p.url.as_deref().and_then(crate::activity::listen_link),
                join: None,
            },
            playing,
            heard: false,
            art: p.art.clone(),
        };
        if best.as_ref().is_none_or(|(bp, bs, _)| (playing, since) > (*bp, *bs)) {
            best = Some((playing, since, seen));
        }
    }
    best.map(|b| b.2)
}

pub fn now_ms() -> u64 {
    matrix_sdk::ruma::MilliSecondsSinceUnixEpoch::now().get().into()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn player(bus: &str, playback: Playback, title: &str, position: u64) -> Player {
        Player {
            bus: bus.into(),
            identity: Some(bus.rsplit('.').next().unwrap_or(bus).into()),
            playback,
            title: Some(title.into()),
            artist: Some("Artist".into()),
            album: None,
            length: Some(200_000),
            position: Some(position),
            art: None,
            url: None,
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
}
