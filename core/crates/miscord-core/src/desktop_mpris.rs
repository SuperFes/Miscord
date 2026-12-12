//! Miscord as an MPRIS player (Linux), for media keys, Plasma's and
//! GNOME's media controls, and KDE Connect: on the session bus as
//! `org.mpris.MediaPlayer2.miscord` only while there's something to show.
//!
//! - A voice message or video playing here: play and pause it.
//! - Otherwise, the voice call we're in, "playing" while we hear it:
//!   pausing it deafens us, playing it hears again. KDE Connect's "pause
//!   media during calls" pauses it as the phone rings and plays it again
//!   once the phone's call is over, which is how that's known
//!   ([`crate::desktop_watch::phone_over`]).

use std::collections::HashMap;
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Instant;

use zbus::Connection;
use zbus::fdo;
use zbus::zvariant::{ObjectPath, OwnedValue, Value};

use crate::desktop::{Command, Media, State, desktop};

const BUS_NAME: &str = "org.mpris.MediaPlayer2.miscord";
const PATH: &str = "/org/mpris/MediaPlayer2";
const TRACK: &str = "/app/miscord/miscord/track";

/// What's shown.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Shown {
    Media(Media),
    Call { name: String, deafened: bool },
}

/// Media playing here first, else the call.
pub fn shown(state: &State, media: &Option<Media>) -> Option<Shown> {
    match media {
        Some(m) => Some(Shown::Media(m.clone())),
        None if state.in_call => Some(Shown::Call {
            name: state.call_name.clone(),
            deafened: state.deafened,
        }),
        None => None,
    }
}

fn now() -> Option<Shown> {
    shown(&desktop().state(), &desktop().watch_media().borrow())
}

/// We deafened for a pause, so a play hears again; never what the user
/// deafened themselves.
static DEAFENED_BY_PAUSE: AtomicBool = AtomicBool::new(false);

/// When the media's position was last said.
static SAID_AT: Mutex<Option<Instant>> = Mutex::new(None);

fn play(on: Option<bool>) {
    match now() {
        Some(Shown::Media(_)) => desktop().from_desktop(Command::Media { play: on }),
        Some(Shown::Call { deafened, .. }) => {
            if on.unwrap_or(deafened) {
                // Played again: KDE Connect, once the phone's call is over.
                crate::desktop_watch::phone_over();
                if DEAFENED_BY_PAUSE.swap(false, Ordering::Relaxed) && deafened {
                    desktop().from_desktop(Command::Deafen { on: Some(false) });
                }
            } else if !deafened {
                DEAFENED_BY_PAUSE.store(true, Ordering::Relaxed);
                desktop().from_desktop(Command::Deafen { on: Some(true) });
            }
        }
        None => {}
    }
}

struct Root;

#[zbus::interface(name = "org.mpris.MediaPlayer2")]
impl Root {
    fn raise(&self) {
        desktop().from_desktop(Command::Show);
    }
    fn quit(&self) {}
    #[zbus(property)]
    fn can_quit(&self) -> bool {
        false
    }
    #[zbus(property)]
    fn can_raise(&self) -> bool {
        true
    }
    #[zbus(property)]
    fn has_track_list(&self) -> bool {
        false
    }
    #[zbus(property)]
    fn identity(&self) -> &str {
        "Miscord"
    }
    #[zbus(property)]
    fn desktop_entry(&self) -> &str {
        "app.miscord.miscord"
    }
    #[zbus(property)]
    fn supported_uri_schemes(&self) -> Vec<String> {
        Vec::new()
    }
    #[zbus(property)]
    fn supported_mime_types(&self) -> Vec<String> {
        Vec::new()
    }
}

struct Player;

fn value(v: Value<'_>) -> Option<OwnedValue> {
    OwnedValue::try_from(v).ok()
}

/// The MPRIS metadata for what's shown.
pub fn metadata(shown: &Option<Shown>) -> HashMap<String, OwnedValue> {
    let mut out = HashMap::new();
    let mut put = |k: &str, v: Value<'_>| {
        if let Some(v) = value(v) {
            out.insert(k.to_owned(), v);
        }
    };
    if let Ok(path) = ObjectPath::try_from(TRACK) {
        put("mpris:trackid", Value::from(path));
    }
    match shown {
        Some(Shown::Media(m)) => {
            put("xesam:title", Value::from(m.title.clone()));
            put("xesam:artist", Value::from(vec!["Miscord".to_owned()]));
            if m.length_ms > 0 {
                put("mpris:length", Value::from((m.length_ms * 1000) as i64));
            }
        }
        Some(Shown::Call { name, .. }) => {
            let title = if name.is_empty() {
                "Voice call".to_owned()
            } else {
                format!("Voice call: {name}")
            };
            put("xesam:title", Value::from(title));
            put("xesam:artist", Value::from(vec!["Miscord".to_owned()]));
        }
        None => {}
    }
    out
}

/// Playing, Paused or Stopped, for what's shown.
pub fn status(shown: &Option<Shown>) -> &'static str {
    match shown {
        Some(Shown::Media(m)) if m.playing => "Playing",
        Some(Shown::Call { deafened: false, .. }) => "Playing",
        Some(_) => "Paused",
        None => "Stopped",
    }
}

#[zbus::interface(name = "org.mpris.MediaPlayer2.Player")]
impl Player {
    fn play(&self) {
        play(Some(true));
    }
    fn pause(&self) {
        play(Some(false));
    }
    fn play_pause(&self) {
        play(None);
    }
    fn stop(&self) {
        play(Some(false));
    }
    fn next(&self) {}
    fn previous(&self) {}
    fn seek(&self, _offset: i64) {}
    fn set_position(&self, _track: ObjectPath<'_>, _position: i64) {}
    fn open_uri(&self, _uri: &str) -> fdo::Result<()> {
        Err(fdo::Error::NotSupported("Miscord opens nothing from here".into()))
    }

    #[zbus(property)]
    fn playback_status(&self) -> &str {
        status(&now())
    }
    #[zbus(property)]
    fn metadata(&self) -> HashMap<String, OwnedValue> {
        metadata(&now())
    }
    #[zbus(property)]
    fn position(&self) -> i64 {
        match now() {
            Some(Shown::Media(m)) => {
                let since = match *SAID_AT.lock().unwrap() {
                    Some(at) if m.playing => at.elapsed().as_millis() as u64,
                    _ => 0,
                };
                let at = m.position_ms + since;
                let at = if m.length_ms > 0 { at.min(m.length_ms) } else { at };
                (at * 1000) as i64
            }
            _ => 0,
        }
    }
    #[zbus(property)]
    fn rate(&self) -> f64 {
        1.0
    }
    #[zbus(property)]
    fn set_rate(&self, _rate: f64) {}
    #[zbus(property)]
    fn minimum_rate(&self) -> f64 {
        1.0
    }
    #[zbus(property)]
    fn maximum_rate(&self) -> f64 {
        1.0
    }
    #[zbus(property)]
    fn volume(&self) -> f64 {
        1.0
    }
    #[zbus(property)]
    fn set_volume(&self, _volume: f64) {}
    #[zbus(property)]
    fn can_go_next(&self) -> bool {
        false
    }
    #[zbus(property)]
    fn can_go_previous(&self) -> bool {
        false
    }
    #[zbus(property)]
    fn can_play(&self) -> bool {
        now().is_some()
    }
    #[zbus(property)]
    fn can_pause(&self) -> bool {
        now().is_some()
    }
    #[zbus(property)]
    fn can_seek(&self) -> bool {
        false
    }
    #[zbus(property)]
    fn can_control(&self) -> bool {
        true
    }
}

async fn serve() -> zbus::Result<Connection> {
    zbus::connection::Builder::session()?
        .name(BUS_NAME)?
        .serve_at(PATH, Root)?
        .serve_at(PATH, Player)?
        .build()
        .await
}

async fn tell_changed(conn: &Connection) -> zbus::Result<()> {
    let player = conn.object_server().interface::<_, Player>(PATH).await?;
    let p = player.get().await;
    let to = player.signal_emitter();
    p.playback_status_changed(to).await?;
    p.metadata_changed(to).await?;
    p.can_play_changed(to).await?;
    p.can_pause_changed(to).await
}

/// On the bus while there's something to show, until dropped.
pub async fn run() {
    let mut states = desktop().watch_state();
    let mut media = desktop().watch_media();
    let mut conn: Option<Connection> = None;
    let mut last: Option<Shown> = None;
    loop {
        let now = shown(&states.borrow_and_update(), &media.borrow_and_update());
        if now != last {
            if let Some(Shown::Media(_)) = now {
                *SAID_AT.lock().unwrap() = Some(Instant::now());
            }
            if !matches!(now, Some(Shown::Call { .. })) {
                DEAFENED_BY_PAUSE.store(false, Ordering::Relaxed);
            }
            match (&now, &conn) {
                // Off the bus: gone from the media controls.
                (None, _) => conn = None,
                (Some(_), None) => match serve().await {
                    Ok(c) => conn = Some(c),
                    Err(e) => tracing::info!("media controls: {e}"),
                },
                (Some(_), Some(c)) => {
                    if let Err(e) = tell_changed(c).await {
                        tracing::debug!("media controls: {e}");
                    }
                }
            }
            last = now;
        }
        tokio::select! {
            changed = states.changed() => if changed.is_err() { break },
            changed = media.changed() => if changed.is_err() { break },
        }
    }
    std::future::pending::<()>().await
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn media_first_then_the_call() {
        let call = State {
            in_call: true,
            call_name: "General / Games".into(),
            ..State::default()
        };
        let clip = Media {
            title: "voice-message.ogg".into(),
            playing: true,
            length_ms: 4000,
            position_ms: 0,
        };
        assert_eq!(shown(&State::default(), &None), None);
        assert_eq!(status(&shown(&State::default(), &None)), "Stopped");
        assert!(matches!(shown(&call, &Some(clip.clone())), Some(Shown::Media(_))));
        let on_call = shown(&call, &None);
        assert_eq!(status(&on_call), "Playing");
        let meta = metadata(&on_call);
        assert_eq!(
            <&str>::try_from(&meta["xesam:title"]),
            Ok("Voice call: General / Games")
        );
        let deaf = shown(&State { deafened: true, ..call }, &None);
        assert_eq!(status(&deaf), "Paused");
        let meta = metadata(&Some(Shown::Media(clip)));
        assert_eq!(i64::try_from(&meta["mpris:length"]), Ok(4_000_000));
    }
}
