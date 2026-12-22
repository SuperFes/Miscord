//! Super reactions: an ordinary `m.reaction` with `com.miscord.super: true`
//! beside its `m.relates_to`. Every client counts it as the reaction it
//! is; Miscord also greets it with a burst of the emoji as it arrives.

use matrix_sdk::Room;
use matrix_sdk::ruma::OwnedEventId;
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// Marks a reaction as a super one.
pub const SUPER: &str = "com.miscord.super";

/// Marks a super reaction that took the place of the sender's plain one
/// with the same emoji, which Miscord greets with its own animation.
pub const UPGRADED: &str = "com.miscord.upgraded";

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
    /// It took the place of the sender's plain reaction.
    pub upgraded: bool,
}

/// The super reaction in a raw timeline event, if it is one and is fresh
/// at `now_ms`.
pub fn parse(room_id: &str, json: &str, now_ms: u64) -> Option<SuperReaction> {
    // Every event in every room comes here: most aren't parsed at all.
    if !json.contains(SUPER) {
        return None;
    }
    let event: Value = serde_json::from_str(json).ok()?;
    let sent = event["origin_server_ts"].as_u64()?;
    if now_ms.saturating_sub(sent) > FRESH_MS {
        return None;
    }
    from_event(room_id, &event)
}

/// The super reaction a reaction event is, however old.
pub fn from_event(room_id: &str, event: &Value) -> Option<SuperReaction> {
    if event["type"] != "m.reaction" || event["content"][SUPER] != true {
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
        upgraded: event["content"][UPGRADED] == true,
    })
}

/// The super reactions to `message` among the reactions the event cache
/// has kept for it: the timeline drops what reactions say beyond their key,
/// so after a restart this is how we know which were super.
pub async fn kept_for(room: &Room, message: &matrix_sdk::ruma::EventId) -> Vec<SuperReaction> {
    use matrix_sdk::ruma::events::relation::RelationType;
    let client = room.client();
    let Some(cache) = client.event_cache() else { return Vec::new() };
    let Ok((cache, _handles)) = cache.room(room.room_id()).await else { return Vec::new() };
    let related = cache.find_event_relations(message, Some(vec![RelationType::Annotation])).await.unwrap_or_default();
    related
        .iter()
        .filter_map(|e| serde_json::from_str::<Value>(e.raw().json().get()).ok())
        .filter_map(|e| from_event(room.room_id().as_str(), &e))
        .collect()
}

/// A super reaction's content; `upgraded` when it replaces a plain one.
pub fn content(event_id: &str, key: &str, upgraded: bool) -> Value {
    let mut content = json!({
        "m.relates_to": { "rel_type": "m.annotation", "event_id": event_id, "key": key },
        SUPER: true,
    });
    if upgraded {
        content[UPGRADED] = true.into();
    }
    content
}

/// Reacts to `event_id` with `key` as a super reaction. Where we've
/// reacted with `key` already, that one goes first, as a homeserver takes
/// one reaction per emoji from each person: the plain one is upgraded.
/// Already super, nothing changes.
pub async fn send(room: &Room, event_id: &str, key: &str) -> Result<()> {
    let event_id = OwnedEventId::try_from(event_id)?;
    let upgraded = match crate::timeline::own_reaction(room, &event_id, key).await? {
        Some((_, true)) => return Ok(()),
        Some((plain, false)) => {
            room.redact(&plain, None, None).await?;
            true
        }
        None => false,
    };
    room.send_raw("m.reaction", content(event_id.as_str(), key, upgraded))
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
        let reaction = event(content("$msg", "🎉", false), now - 5_000);
        assert_eq!(
            parse("!room:example.org", &reaction, now),
            Some(SuperReaction {
                room_id: "!room:example.org".into(),
                event_id: "$msg".into(),
                key: "🎉".into(),
                sender: "@ash:example.org".into(),
                upgraded: false,
            })
        );
        assert_eq!(
            parse("!r", &event(content("$msg", "🎉", false), now - FRESH_MS - 1), now),
            None
        );
        let mut plain = content("$msg", "🎉", false);
        plain.as_object_mut().unwrap().remove(SUPER);
        assert_eq!(parse("!r", &event(plain, now), now), None);
        let mut message = serde_json::from_str::<Value>(&reaction).unwrap();
        message["type"] = "m.room.message".into();
        assert_eq!(parse("!r", &message.to_string(), now), None);
    }
}
