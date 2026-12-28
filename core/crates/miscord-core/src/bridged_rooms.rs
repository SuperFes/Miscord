//! Rooms with a bridge in them, whose messages its bot's device encrypts
//! for the bridge's users (mautrix's, such as Slack's).
//!
//! With "only messages from verified sessions" on, the crypto crate refuses
//! those messages, keyed by one account's device and sent as another, unless
//! told the room's bridge may send for its users, and for people on its
//! server it double-puppets, us among them (our patch in
//! `vendor/matrix-sdk-crypto`). The room says which bot bridges it in its
//! MSC2346 bridge state; the bot itself must have sent that. It's looked at
//! when such a message is first seen in a room, and what's found is kept,
//! so notifications decrypt after a restart too.

use std::collections::{BTreeMap, HashSet};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};

use matrix_sdk::Room;
use matrix_sdk::ruma::events::AnyStateEvent;
use matrix_sdk::ruma::serde::Raw;
use matrix_sdk::ruma::{OwnedRoomId, OwnedUserId, RoomId, UserId};
use matrix_sdk_base::crypto::miscord_bridges;
use serde_json::Value;
use tokio::sync::broadcast;
use tracing::{debug, info, warn};

const SAVED: &str = "bridged-rooms.json";

/// The MSC2346 bridge state, and the older name bridges still send.
const BRIDGE_EVENTS: [&str; 2] = ["m.bridge", "uk.half-shot.bridge"];

pub struct BridgedRooms {
    path: PathBuf,
    /// Each room's bridge bot.
    known: Mutex<BTreeMap<OwnedRoomId, OwnedUserId>>,
    /// Rooms looked at since starting, bridged or not.
    looked: Mutex<HashSet<OwnedRoomId>>,
    /// Rooms whose bridge was just learned, for their locked messages to be
    /// tried again.
    changed: broadcast::Sender<OwnedRoomId>,
}

impl BridgedRooms {
    pub fn new(data_dir: &Path) -> Self {
        let path = data_dir.join(SAVED);
        let known: BTreeMap<OwnedRoomId, OwnedUserId> = std::fs::read(&path)
            .ok()
            .and_then(|data| serde_json::from_slice(&data).map_err(|e| warn!("bridged rooms: {e}")).ok())
            .unwrap_or_default();
        for (room, bot) in &known {
            allow(room, bot);
        }
        Self { path, known: Mutex::new(known), looked: Default::default(), changed: broadcast::Sender::new(16) }
    }

    /// Rooms whose bridge was just learned, as they come.
    pub fn changes(&self) -> broadcast::Receiver<OwnedRoomId> {
        self.changed.subscribe()
    }

    /// Looks for `room`'s bridge, once a run, after a message in it was
    /// refused as not from who sent it.
    pub fn look(self: &Arc<Self>, room: &Room) {
        let id = room.room_id().to_owned();
        if self.known.lock().unwrap().contains_key(&id) || !self.looked.lock().unwrap().insert(id.clone()) {
            return;
        }
        let this = self.clone();
        let room = room.clone();
        tokio::spawn(async move {
            use matrix_sdk::ruma::api::client::state::get_state_events;
            let state = match room.client().send(get_state_events::v3::Request::new(id.clone())).await {
                Ok(response) => response.room_state,
                Err(e) => {
                    debug!(room = %id, "couldn't read the room's state for its bridge: {e}");
                    this.looked.lock().unwrap().remove(&id);
                    return;
                }
            };
            let Some(bot) = bridge_bot(&state) else {
                debug!(room = %id, "no bridge here");
                return;
            };
            if prefix(&bot).is_none() {
                debug!(room = %id, %bot, "a bridge bot not named as mautrix names them");
                return;
            }
            info!(room = %id, %bot, "bridged room: its bridge may send for its users");
            allow(&id, &bot);
            this.known.lock().unwrap().insert(id.clone(), bot);
            this.save();
            let _ = this.changed.send(id);
        });
    }

    fn save(&self) {
        let data = serde_json::to_vec(&*self.known.lock().unwrap());
        let written = data
            .map_err(std::io::Error::other)
            .and_then(|data| crate::history_share::write_atomically(&self.path, &data));
        if let Err(e) = written {
            warn!("couldn't keep the bridged rooms: {e}");
        }
    }
}

fn allow(room: &RoomId, bot: &UserId) {
    if prefix(bot).is_some() {
        miscord_bridges::set_room_bridge(room, bot);
    }
}

/// How a bridge bot's users are named: `slack_…` for `slackbot`, as
/// mautrix's bridges are set up.
fn prefix(bot: &UserId) -> Option<String> {
    let name = bot.localpart().strip_suffix("bot")?.trim_end_matches('_');
    (!name.is_empty()).then(|| format!("{name}_"))
}

/// The bot bridging the room, from bridge state the bot itself sent.
fn bridge_bot(state: &[Raw<AnyStateEvent>]) -> Option<OwnedUserId> {
    state.iter().find_map(|raw| {
        let event: Value = raw.deserialize_as_unchecked().ok()?;
        if !BRIDGE_EVENTS.contains(&event.get("type")?.as_str()?) {
            return None;
        }
        let bot = event.get("content")?.get("bridgebot")?.as_str()?;
        (event.get("sender")?.as_str()? == bot).then(|| UserId::parse(bot).ok()).flatten()
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn raw(value: Value) -> Raw<AnyStateEvent> {
        Raw::from_json(serde_json::value::to_raw_value(&value).unwrap())
    }

    #[test]
    fn a_bridge_bot_names_its_users() {
        assert_eq!(prefix(UserId::parse("@slackbot:example.org").unwrap().as_ref()).as_deref(), Some("slack_"));
        assert_eq!(prefix(UserId::parse("@discord_bot:example.org").unwrap().as_ref()).as_deref(), Some("discord_"));
        assert_eq!(prefix(UserId::parse("@bot:example.org").unwrap().as_ref()), None);
        assert_eq!(prefix(UserId::parse("@hookshot:example.org").unwrap().as_ref()), None);
    }

    #[test]
    fn only_bridge_state_the_bot_sent() {
        let event = |kind: &str, sender: &str| {
            raw(json!({
                "type": kind, "state_key": "fi.mau.slack://slack/T1", "sender": sender,
                "event_id": "$e", "origin_server_ts": 1, "room_id": "!r:example.org",
                "content": {"bridgebot": "@slackbot:example.org", "protocol": {"id": "slack"}},
            }))
        };
        let bot = UserId::parse("@slackbot:example.org").unwrap();
        assert_eq!(bridge_bot(&[event("m.bridge", "@slackbot:example.org")]), Some(bot.clone()));
        assert_eq!(bridge_bot(&[event("uk.half-shot.bridge", "@slackbot:example.org")]), Some(bot));
        assert_eq!(bridge_bot(&[event("m.bridge", "@mallory:example.org")]), None);
        assert_eq!(bridge_bot(&[event("m.room.topic", "@slackbot:example.org")]), None);
    }
}
