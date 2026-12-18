//! Room state of ours that sliding sync doesn't bring: its lists ask only
//! for the spec's events, so ours arrive only when they change while we're
//! syncing. Each is asked of the homeserver the first time it's wanted, in
//! the background, then kept up to date by sync's events and our own
//! writes.

use std::collections::{HashMap, HashSet};
use std::sync::{Arc, Mutex};

use matrix_sdk::Client;
use matrix_sdk::ruma::OwnedRoomId;
use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::{Request, StateEventFormat};
use serde_json::Value;
use tokio::sync::Notify;

/// The event types followed.
const TYPES: [&str; 7] = [
    crate::friends::EVENT,
    crate::activity_servers::EVENT,
    crate::lockdown::LOCKDOWN,
    crate::automod::AUTOMOD,
    crate::automod::JOIN_GATE,
    crate::workflows::WORKFLOWS,
    crate::disappearing::TIMER,
];

/// How many are asked for at once.
const AT_ONCE: usize = 8;

type Key = (String, String, String);

/// One state event as known: the whole event (`sender`, `state_key`,
/// `content`), or None when the room has none.
#[derive(Default)]
pub struct RoomState {
    known: Mutex<HashMap<Key, Option<Value>>>,
    asking: Mutex<HashSet<Key>>,
    /// Some were learned in the background.
    filled: Arc<Notify>,
}

fn key(room: &str, event_type: &str, state_key: &str) -> Key {
    (room.to_owned(), event_type.to_owned(), state_key.to_owned())
}

impl RoomState {
    /// The event if known; if not, it's asked for and [`Self::filled`] says
    /// when it's in.
    pub fn get(self: &Arc<Self>, client: &Client, room: &str, event_type: &str, state_key: &str) -> Option<Value> {
        self.wanted(client, [(room, state_key)], event_type).pop().flatten()
    }

    /// Several at once, each as [`Self::get`].
    pub fn wanted<'a>(
        self: &Arc<Self>,
        client: &Client,
        which: impl IntoIterator<Item = (&'a str, &'a str)>,
        event_type: &str,
    ) -> Vec<Option<Value>> {
        let mut missing = Vec::new();
        let found = {
            let known = self.known.lock().unwrap();
            which
                .into_iter()
                .map(|(room, state_key)| {
                    let k = key(room, event_type, state_key);
                    match known.get(&k) {
                        Some(v) => v.clone(),
                        None => {
                            missing.push(k);
                            None
                        }
                    }
                })
                .collect()
        };
        missing.retain(|k| self.asking.lock().unwrap().insert(k.clone()));
        if !missing.is_empty() {
            let (this, client) = (self.clone(), client.clone());
            tokio::spawn(async move { this.ask(&client, missing).await });
        }
        found
    }

    async fn ask(&self, client: &Client, keys: Vec<Key>) {
        use futures_util::StreamExt;
        let answers: Vec<_> = futures_util::stream::iter(keys)
            .map(|k| async move {
                let answer = fetch(client, &k).await;
                (k, answer)
            })
            .buffer_unordered(AT_ONCE)
            .collect()
            .await;
        let mut learned = false;
        for (k, answer) in answers {
            self.asking.lock().unwrap().remove(&k);
            match answer {
                Ok(event) => {
                    // What sync brought meanwhile is newer.
                    self.known.lock().unwrap().entry(k).or_insert(event);
                    learned = true;
                }
                Err(e) => tracing::debug!(room = %k.0, "couldn't ask for {}: {e}", k.1),
            }
        }
        if learned {
            self.filled.notify_one();
        }
    }

    /// The event now: as known, else as the store has it, else asked for
    /// and waited on.
    pub async fn get_now(&self, client: &Client, room: &str, event_type: &str, state_key: &str) -> Option<Value> {
        use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState;
        let k = key(room, event_type, state_key);
        if let Some(v) = self.known.lock().unwrap().get(&k) {
            return v.clone();
        }
        let stored = match OwnedRoomId::try_from(room).ok().and_then(|id| client.get_room(&id)) {
            Some(r) => match r.get_state_event(event_type.into(), state_key).await {
                Ok(Some(RawAnySyncOrStrippedState::Sync(raw))) => serde_json::from_str(raw.json().get()).ok(),
                _ => None,
            },
            None => None,
        };
        let event = match stored {
            Some(event) => Some(event),
            None => match fetch(client, &k).await {
                Ok(event) => event,
                Err(e) => {
                    tracing::debug!(room, "couldn't ask for {event_type}: {e}");
                    return None;
                }
            },
        };
        self.known.lock().unwrap().entry(k).or_insert(event).clone()
    }

    /// Resolves when something was learned in the background.
    pub async fn filled(&self) {
        self.filled.notified().await
    }

    /// Follows an event sync brought, in a room's state or timeline.
    pub fn handle_event(&self, room: &str, json: &str) {
        if !TYPES.iter().any(|t| json.contains(t)) {
            return;
        }
        let Ok(event) = serde_json::from_str::<Value>(json) else {
            return;
        };
        let (Some(event_type), Some(state_key)) = (event["type"].as_str(), event["state_key"].as_str()) else {
            return;
        };
        if !TYPES.contains(&event_type) {
            return;
        }
        let k = key(room, event_type, state_key);
        self.known.lock().unwrap().insert(k, Some(event));
    }

    /// Notes an event we wrote, before sync brings it back.
    pub fn wrote(&self, room: &str, event_type: &str, state_key: &str, sender: &str, content: Value) {
        let event = serde_json::json!({
            "type": event_type,
            "state_key": state_key,
            "sender": sender,
            "content": content,
            "origin_server_ts": crate::activity::now_ms(),
        });
        self.known
            .lock()
            .unwrap()
            .insert(key(room, event_type, state_key), Some(event));
    }
}

/// The event from the homeserver: None when there's none.
async fn fetch(client: &Client, (room, event_type, state_key): &Key) -> crate::session::Result<Option<Value>> {
    let room_id = OwnedRoomId::try_from(room.as_str())?;
    let mut request = Request::new(room_id, event_type.as_str().into(), state_key.clone());
    request.format = StateEventFormat::Event;
    match client.send(request).await {
        Ok(response) => {
            let value: Value = serde_json::from_str(response.event_or_content.get())?;
            // A homeserver that doesn't know the format sends the content
            // alone: who sent it isn't known then.
            Ok(Some(if value.get("content").is_some() && value.get("type").is_some() {
                value
            } else {
                serde_json::json!({ "type": event_type, "state_key": state_key, "content": value })
            }))
        }
        Err(e) if e.client_api_error_kind() == Some(&matrix_sdk::ruma::api::error::ErrorKind::NotFound) => Ok(None),
        Err(e) => Err(e.into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn follows_only_ours_from_sync() {
        let state = RoomState::default();
        let ours = serde_json::json!({
            "type": crate::friends::EVENT, "state_key": "@a:x", "sender": "@a:x", "content": { "want": true },
        });
        state.handle_event("!r", &ours.to_string());
        state.handle_event("!r", r#"{"type":"m.room.name","state_key":"","content":{"name":"x"}}"#);
        let known = state.known.lock().unwrap();
        assert_eq!(known.len(), 1);
        assert_eq!(known[&key("!r", crate::friends::EVENT, "@a:x")], Some(ours));
    }
}
