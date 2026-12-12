//! Music on Windows, from the media controls every player hands its sessions
//! to (the System Media Transport Controls): Spotify, the Media Player,
//! browsers. Asked every few seconds, and only while music is shared at all.

use std::sync::Arc;
use std::time::Duration;

use windows::Media::Control::{
    GlobalSystemMediaTransportControlsSession as Session, GlobalSystemMediaTransportControlsSessionManager as Manager,
    GlobalSystemMediaTransportControlsSessionPlaybackStatus as Status,
};

use crate::activity::{ActivityHub, Kind};
use crate::activity_players::{Playback, Player, Starts, now_ms, pick};

/// How often the sessions are asked.
const EVERY: Duration = Duration::from_secs(3);
/// Windows counts time in 100 ns ticks; its dates from 1601.
const TICKS_PER_MS: i64 = 10_000;
const UNIX_FROM_1601_MS: i64 = 11_644_473_600_000;

/// A name for the app behind a session, from its id: "Spotify.exe",
/// "SpotifyAB.SpotifyMusic_zpdnekdrzrea0!Spotify", "MSEdge", or the hash of
/// its folder Firefox goes by.
pub fn app_name(id: &str) -> String {
    const KNOWN: [(&str, &str); 16] = [
        ("spotify", "Spotify"),
        ("zunemusic", "Media Player"),
        ("msedge", "Microsoft Edge"),
        ("chrome", "Google Chrome"),
        ("firefox", "Firefox"),
        ("brave", "Brave"),
        ("vivaldi", "Vivaldi"),
        ("opera", "Opera"),
        ("vlc", "VLC"),
        ("foobar2000", "foobar2000"),
        ("musicbee", "MusicBee"),
        ("aimp", "AIMP"),
        ("applemusic", "Apple Music"),
        ("itunes", "iTunes"),
        ("tidal", "TIDAL"),
        ("deezer", "Deezer"),
    ];
    let lower = id.to_lowercase();
    if let Some((_, name)) = KNOWN.iter().find(|(key, _)| lower.contains(key)) {
        return (*name).to_owned();
    }
    // Firefox (and the browsers built from it) is known by a hash of where
    // it's installed.
    if id.len() == 16 && id.bytes().all(|b| b.is_ascii_hexdigit()) {
        return "Firefox".to_owned();
    }
    let short = id.rsplit('!').next().unwrap_or(id);
    let short = short.rsplit(['\\', '/']).next().unwrap_or(short);
    let short = short
        .strip_suffix(".exe")
        .or_else(|| short.strip_suffix(".EXE"))
        .unwrap_or(short);
    short.to_owned()
}

/// How far into a track a session is now (ms): where it last said it was,
/// moved on by the time since, while it plays.
pub fn position_now(position: i64, updated: i64, playing: bool, now: u64) -> u64 {
    let at = (position / TICKS_PER_MS).max(0) as u64;
    let updated = updated / TICKS_PER_MS - UNIX_FROM_1601_MS;
    if !playing || updated <= 0 {
        return at;
    }
    at + now.saturating_sub(updated as u64)
}

fn text(s: windows::core::Result<windows::core::HSTRING>) -> Option<String> {
    s.ok().map(|s| s.to_string_lossy()).filter(|s| !s.trim().is_empty())
}

fn ask(session: &Session, now: u64) -> windows::core::Result<Player> {
    let id = session.SourceAppUserModelId()?.to_string_lossy();
    let playback = match session.GetPlaybackInfo()?.PlaybackStatus()? {
        Status::Playing => Playback::Playing,
        Status::Paused => Playback::Paused,
        _ => Playback::Stopped,
    };
    let props = session.TryGetMediaPropertiesAsync()?.join()?;
    let timeline = session.GetTimelineProperties()?;
    let start = timeline.StartTime()?.Duration;
    let end = timeline.EndTime()?.Duration;
    let length = (end > start).then(|| ((end - start) / TICKS_PER_MS) as u64);
    let position = if length.is_some() {
        Some(position_now(
            timeline.Position()?.Duration - start,
            timeline.LastUpdatedTime()?.UniversalTime,
            playback == Playback::Playing,
            now,
        ))
    } else {
        None
    };
    Ok(Player {
        identity: Some(app_name(&id)),
        bus: id,
        playback,
        title: text(props.Title()),
        artist: text(props.Artist()).or_else(|| text(props.AlbumArtist())),
        album: text(props.AlbumTitle()),
        length,
        position,
    })
}

/// Every session there is, as each answered.
fn players(manager: &Manager) -> windows::core::Result<Vec<Player>> {
    let now = now_ms();
    let mut found = Vec::new();
    for session in &manager.GetSessions()? {
        match ask(&session, now) {
            Ok(p) => found.push(p),
            Err(e) => tracing::debug!("smtc: a session didn't answer: {e}"),
        }
    }
    Ok(found)
}

/// Tells `hub` what's playing here, for as long as the session lasts.
pub async fn watch(hub: Arc<ActivityHub>) {
    let mut starts = Starts::default();
    loop {
        if !hub.wants(Kind::Music) {
            hub.set_here(Kind::Music, None);
            tokio::time::sleep(Duration::from_secs(10)).await;
            continue;
        }
        // WinRT's calls block, so they're made off the runtime's threads; the
        // manager is asked for afresh each time, which is cheap and outlives
        // Explorer restarting.
        let looked = tokio::task::spawn_blocking(move || {
            let found = Manager::RequestAsync()
                .and_then(|op| op.join())
                .and_then(|m| players(&m));
            let seen = found.as_ref().ok().map(|f| pick(f, &mut starts, now_ms()));
            (found.err(), seen, starts)
        })
        .await;
        match looked {
            Ok((err, seen, kept)) => {
                starts = kept;
                if let Some(e) = err {
                    tracing::debug!("smtc: {e}");
                }
                hub.set_here(Kind::Music, seen.flatten());
            }
            Err(e) => {
                tracing::debug!("smtc: {e}");
                starts = Starts::default();
            }
        }
        tokio::time::sleep(EVERY).await;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names_apps_from_their_ids() {
        assert_eq!(app_name("Spotify.exe"), "Spotify");
        assert_eq!(app_name("SpotifyAB.SpotifyMusic_zpdnekdrzrea0!Spotify"), "Spotify");
        assert_eq!(
            app_name("Microsoft.ZuneMusic_8wekyb3d8bbwe!Microsoft.ZuneMusic"),
            "Media Player"
        );
        assert_eq!(app_name("MSEdge"), "Microsoft Edge");
        assert_eq!(app_name("308046B0AF4A39CB"), "Firefox");
        assert_eq!(app_name("Strawberry.exe"), "Strawberry");
        assert_eq!(app_name("C:\\Apps\\Plexamp\\Plexamp.exe"), "Plexamp");
        assert_eq!(app_name("SomeCo.Player_abc!App"), "App");
    }

    #[test]
    fn a_playing_sessions_position_moves_on_from_when_it_said() {
        // 1 January 2026, in Windows' ticks.
        let then_ms: i64 = 1_767_225_600_000;
        let updated = (then_ms + UNIX_FROM_1601_MS) * TICKS_PER_MS;
        let thirty_s = 30_000 * TICKS_PER_MS;
        let now = then_ms as u64 + 5_000;
        assert_eq!(position_now(thirty_s, updated, true, now), 35_000);
        assert_eq!(position_now(thirty_s, updated, false, now), 30_000);
        assert_eq!(position_now(thirty_s, 0, true, now), 30_000);
    }
}
