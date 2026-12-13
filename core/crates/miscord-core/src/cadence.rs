//! How often a conversation alerts: every message, once until it's looked
//! at, or as busy as it is. Kept in the account (`com.miscord.notify_cadence`)
//! so every device of ours does the same: a default for channels, one for
//! DMs, and choices per server and per room, the room's first.
//!
//! The choice travels with each notification ([`crate::notifications::MessageNotification::cadence`]);
//! the app decides from it whether a notification alerts or just updates,
//! as it alone knows what it's showing.

use std::collections::BTreeMap;

use matrix_sdk::Client;
use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use matrix_sdk::ruma::serde::Raw;
use serde::{Deserialize, Serialize};

use crate::session::Result;

pub const EVENT_TYPE: &str = "com.miscord.notify_cadence";

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Cadence {
    /// Each message alerts.
    EveryMessage,
    /// The first alerts; then the notification updates quietly until the
    /// conversation is read or the notification goes.
    OnceUntilLook,
    /// Each message while it's quiet; once it's busy, as once until I look,
    /// and no more than one alert every couple of minutes.
    #[default]
    Automatic,
}

/// What's chosen, where.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct CadenceSettings {
    /// Channels and rooms, where nothing else is chosen.
    pub default: Cadence,
    /// Direct messages, where nothing else is chosen.
    pub direct: Cadence,
    /// By server (its space's room ID).
    pub servers: BTreeMap<String, Cadence>,
    /// By room.
    pub rooms: BTreeMap<String, Cadence>,
}

impl Default for CadenceSettings {
    fn default() -> Self {
        Self {
            default: Cadence::Automatic,
            direct: Cadence::EveryMessage,
            servers: BTreeMap::new(),
            rooms: BTreeMap::new(),
        }
    }
}

impl CadenceSettings {
    /// The cadence for `room`: its own, its server's, or the default for
    /// its kind.
    pub fn for_room(&self, room: &str, server: Option<&str>, direct: bool) -> Cadence {
        self.rooms
            .get(room)
            .or_else(|| server.and_then(|s| self.servers.get(s)))
            .copied()
            .unwrap_or(if direct { self.direct } else { self.default })
    }

    /// Chooses `cadence` for `target`: "default", "direct", or a room or
    /// server's ID (`None` there goes back to what's above it).
    pub fn set(&mut self, target: &str, server: bool, cadence: Option<Cadence>) {
        let map = if server { &mut self.servers } else { &mut self.rooms };
        match (target, cadence) {
            ("default", Some(c)) => self.default = c,
            ("direct", Some(c)) => self.direct = c,
            ("default" | "direct", None) => {}
            (id, Some(c)) => {
                map.insert(id.to_owned(), c);
            }
            (id, None) => {
                map.remove(id);
            }
        }
    }
}

/// The account's choices, as stored; the defaults when there are none.
pub async fn load(client: &Client) -> CadenceSettings {
    serde_json::from_value(crate::notes::account_json(client, EVENT_TYPE).await).unwrap_or_default()
}

pub async fn save(client: &Client, settings: &CadenceSettings) -> Result<()> {
    let raw = Raw::new(settings)?.cast_unchecked();
    client
        .account()
        .set_account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE), raw)
        .await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_room_follows_its_own_then_its_server_then_the_default() {
        let mut s = CadenceSettings::default();
        assert_eq!(s.for_room("!c", Some("!s"), false), Cadence::Automatic);
        assert_eq!(s.for_room("!dm", None, true), Cadence::EveryMessage);
        s.set("!s", true, Some(Cadence::OnceUntilLook));
        assert_eq!(s.for_room("!c", Some("!s"), false), Cadence::OnceUntilLook);
        s.set("!c", false, Some(Cadence::EveryMessage));
        assert_eq!(s.for_room("!c", Some("!s"), false), Cadence::EveryMessage);
        s.set("!c", false, None);
        assert_eq!(s.for_room("!c", Some("!s"), false), Cadence::OnceUntilLook);
        s.set("default", false, Some(Cadence::EveryMessage));
        s.set("direct", false, Some(Cadence::OnceUntilLook));
        assert_eq!((s.default, s.direct), (Cadence::EveryMessage, Cadence::OnceUntilLook));
    }

    #[test]
    fn stored_choices_read_back_with_missing_parts_defaulted() {
        let s: CadenceSettings =
            serde_json::from_value(serde_json::json!({ "rooms": { "!c": "once_until_look" } })).unwrap();
        assert_eq!(s.rooms["!c"], Cadence::OnceUntilLook);
        assert_eq!((s.default, s.direct), (Cadence::Automatic, Cadence::EveryMessage));
        assert_eq!(
            serde_json::from_value::<CadenceSettings>(serde_json::json!(null)).ok(),
            None
        );
    }
}
