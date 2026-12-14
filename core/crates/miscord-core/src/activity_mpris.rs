//! Music on Linux, from the players on the session bus (MPRIS): Spotify,
//! Elisa, mpv with mpv-mpris, browsers. Asked every few seconds, and only
//! while music is shared at all.

use std::collections::HashMap;
use std::sync::Arc;
use std::time::Duration;

use zbus::Connection;
use zbus::names::InterfaceName;
use zbus::zvariant::{OwnedValue, Value};

use crate::activity::{ActivityHub, Kind};
use crate::activity_players::{Playback, Player, Starts, now_ms, pick};

const PREFIX: &str = "org.mpris.MediaPlayer2.";
/// Our own, for the desktop's media controls.
const OURS: &str = "org.mpris.MediaPlayer2.miscord";
const PATH: &str = "/org/mpris/MediaPlayer2";
/// How often the players are asked.
const EVERY: Duration = Duration::from_secs(3);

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
        art: meta
            .get("mpris:artUrl")
            .and_then(text)
            .and_then(|u| crate::activity_art::Art::from_url(&u)),
        url: meta.get("xesam:url").and_then(text),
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
    // Not ours (crate::desktop_mpris): a voice call isn't music.
    let named = names.iter().copied().filter(|n| n.starts_with(PREFIX) && *n != OURS);
    let own = others.0.iter().filter(|(_, p)| **p).map(|(n, _)| n.as_str());
    for name in named.chain(own) {
        match ask(conn, name).await {
            Ok(p) => found.push(p),
            Err(e) => tracing::debug!("mpris: {name}: {e}"),
        }
    }
    Ok(found)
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
