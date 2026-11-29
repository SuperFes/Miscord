//! Super reactions: an ordinary `m.reaction` with `com.miscord.super: true`
//! beside its `m.relates_to`. Every client counts it as the reaction it
//! is; Miscord also greets it with a burst of the emoji as it arrives.

use matrix_sdk::Room;
use matrix_sdk::ruma::OwnedEventId;
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// Marks a reaction as a super one.
pub const SUPER: &str = "com.miscord.super";

/// How old a super reaction can be and still burst: catching up after
/// startup shouldn't set off what was sent hours ago.
const FRESH_MS: u64 = 60_000;

/// A super reaction as it arrives.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SuperReaction {
    pub room_id: String,
    /// The message reacted to.
    pub event_id: String,
    pub key: String,
    pub sender: String,
}

/// The super reaction in a raw timeline event, if it is one and is fresh
/// at `now_ms`.
pub fn parse(room_id: &str, json: &str, now_ms: u64) -> Option<SuperReaction> {
    let event: Value = serde_json::from_str(json).ok()?;
    if event["type"] != "m.reaction" || event["content"][SUPER] != true {
        return None;
    }
    let sent = event["origin_server_ts"].as_u64()?;
    if now_ms.saturating_sub(sent) > FRESH_MS {
        return None;
    }
    let relates = &event["content"]["m.relates_to"];
    if relates["rel_type"] != "m.annotation" {
        return None;
    }
    Some(SuperReaction {
        room_id: room_id.to_owned(),
        event_id: relates["event_id"].as_str()?.to_owned(),
        key: relates["key"].as_str()?.to_owned(),
        sender: event["sender"].as_str()?.to_owned(),
    })
}

/// A super reaction's content.
pub fn content(event_id: &str, key: &str) -> Value {
    json!({
        "m.relates_to": { "rel_type": "m.annotation", "event_id": event_id, "key": key },
        SUPER: true,
    })
}

/// Reacts to `event_id` with `key` as a super reaction.
pub async fn send(room: &Room, event_id: &str, key: &str) -> Result<()> {
    let event_id = OwnedEventId::try_from(event_id)?;
    room.send_raw("m.reaction", content(event_id.as_str(), key))
        .await
        .map(|_| ())
        .map_err(|e| Error::Timeline(e.to_string()))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn event(content: Value, ts: u64) -> String {
        json!({"type": "m.reaction", "sender": "@ash:example.org", "origin_server_ts": ts, "content": content})
            .to_string()
    }

    #[test]
    fn only_fresh_super_reactions_are_picked_out() {
        let now = 1_000_000;
        let reaction = event(content("$msg", "🎉"), now - 5_000);
        assert_eq!(
            parse("!room:example.org", &reaction, now),
            Some(SuperReaction {
                room_id: "!room:example.org".into(),
                event_id: "$msg".into(),
                key: "🎉".into(),
                sender: "@ash:example.org".into(),
            })
        );
        assert_eq!(
            parse("!r", &event(content("$msg", "🎉"), now - FRESH_MS - 1), now),
            None
        );
        let mut plain = content("$msg", "🎉");
        plain.as_object_mut().unwrap().remove(SUPER);
        assert_eq!(parse("!r", &event(plain, now), now), None);
        let mut message = serde_json::from_str::<Value>(&reaction).unwrap();
        message["type"] = "m.room.message".into();
        assert_eq!(parse("!r", &message.to_string(), now), None);
    }
}
