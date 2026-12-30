//! Forwarding a message to other channels and DMs, as Discord, Telegram,
//! WhatsApp and Signal do: its content sent again (files too, without
//! uploading them again: the same `mxc://`, and the same key where it was
//! encrypted), marked with where it came from.
//!
//! The mark is [MSC2723]'s, under its unstable name: who sent it, where
//! and when. Mentions don't go along, so nobody is pinged twice, nor do
//! its reply or thread, which mean nothing in another room.
//!
//! [MSC2723]: https://github.com/matrix-org/matrix-spec-proposals/pull/2723

use matrix_sdk::ruma::events::relation::RelationType;
use matrix_sdk::ruma::serde::Raw;
use matrix_sdk::ruma::{OwnedEventId, OwnedRoomId};
use matrix_sdk::{Client, Room};
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// Where a forwarded message came from, in its content.
pub const FORWARD_INFO: &str = "org.matrix.msc2723.forward_info";
/// The name the proposal's first draft used, read too.
const FORWARDED_OLD: &str = "m.forwarded";

/// Fields that don't go along with a forward.
const DROPPED: &[&str] = &[
    "m.relates_to",
    "m.new_content",
    "m.mentions",
    crate::compose::SILENT,
    crate::compose::TTS,
    crate::link_preview::BUNDLED,
    FORWARD_INFO,
    FORWARDED_OLD,
];

/// Where a forwarded message first came from.
#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize)]
pub struct Forwarded {
    pub sender: String,
    pub room_id: String,
    pub event_id: Option<String>,
    pub timestamp_ms: Option<u64>,
}

impl Forwarded {
    /// The mark in a message's content, if it's a forward.
    pub fn of(content: &Value) -> Option<Self> {
        let info = [&content[FORWARD_INFO], &content[FORWARDED_OLD]].into_iter().find(|i| i.is_object())?;
        Some(Self {
            sender: info["sender"].as_str()?.to_owned(),
            room_id: info["room_id"].as_str()?.to_owned(),
            event_id: info["event_id"].as_str().map(str::to_owned),
            timestamp_ms: info["origin_server_ts"].as_u64(),
        })
    }
}

/// The content to send as a forward of `event_id` in `room`, with its
/// type: its latest edit's words, without what doesn't go along, marked.
/// A forward of a forward keeps the first one's mark.
pub async fn content(room: &Room, event_id: &str) -> Result<(String, Value)> {
    let id = OwnedEventId::try_from(event_id)?;
    let (event, edits) = room.load_or_fetch_event_with_relations(&id, Some(vec![RelationType::Replacement]), None).await?;
    let json: Value = event.raw().deserialize_as()?;
    let kind = json["type"].as_str().unwrap_or_default().to_owned();
    if !matches!(kind.as_str(), "m.room.message" | "m.sticker") || json["content"]["msgtype"].is_null() && kind != "m.sticker" {
        return Err(Error::Invalid("Only messages can be forwarded.".into()));
    }
    let sender = json["sender"].as_str().unwrap_or_default();
    let mut content = json["content"].clone();
    // The newest edit by its sender is what it says now.
    let latest = edits
        .iter()
        .filter_map(|e| e.raw().deserialize_as::<Value>().ok())
        .filter(|e| e["sender"] == sender && e["content"]["m.new_content"].is_object())
        .max_by_key(|e| e["origin_server_ts"].as_u64().unwrap_or(0));
    if let Some(edit) = latest {
        content = edit["content"]["m.new_content"].clone();
    }
    let first = Forwarded::of(&json["content"]);
    let Some(fields) = content.as_object_mut() else { return Err(Error::Invalid("That message is empty.".into())) };
    for field in DROPPED {
        fields.remove(*field);
    }
    // Nobody pinged again.
    fields.insert("m.mentions".into(), json!({}));
    let mark = match first {
        Some(f) => json!({
            "sender": f.sender,
            "room_id": f.room_id,
            "event_id": f.event_id,
            "origin_server_ts": f.timestamp_ms,
        }),
        None => json!({
            "sender": sender,
            "room_id": room.room_id(),
            "event_id": event_id,
            "origin_server_ts": json["origin_server_ts"],
        }),
    };
    fields.insert(FORWARD_INFO.into(), mark);
    Ok((kind, content))
}

/// Forwards `event_id` from `from` into each of `to`, after `comment` (a
/// message of its own) where there is one. Returns the rooms it couldn't
/// go to, with why.
pub async fn forward(
    client: &Client,
    from: &Room,
    event_id: &str,
    to: &[String],
    comment: Option<&crate::compose::Draft>,
) -> Result<Vec<(String, String)>> {
    let (kind, content) = content(from, event_id).await?;
    let mut failed = Vec::new();
    for room_id in to {
        let room = OwnedRoomId::try_from(room_id.as_str())
            .ok()
            .and_then(|id| client.get_room(&id))
            .filter(|r| r.state() == matrix_sdk::RoomState::Joined);
        let Some(room) = room else {
            failed.push((room_id.clone(), "not a room you're in".to_owned()));
            continue;
        };
        // The send queue shows each where it goes at once, and keeps
        // trying while offline.
        let queue = room.send_queue();
        if let Some(comment) = comment.filter(|c| !c.is_blank()) {
            let raw = Raw::new(&serde_json::to_value(crate::timeline::message(comment).with_relation(None))?)?;
            if let Err(e) = queue.send_raw(raw.cast_unchecked(), "m.room.message".into()).await {
                failed.push((room_id.clone(), e.to_string()));
                continue;
            }
        }
        let raw = Raw::new(&content)?.cast_unchecked();
        if let Err(e) = queue.send_raw(raw, kind.clone()).await {
            failed.push((room_id.clone(), e.to_string()));
        }
    }
    Ok(failed)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_the_mark_by_either_name() {
        let new = json!({FORWARD_INFO: {"sender": "@a:x", "room_id": "!r:x", "event_id": "$e", "origin_server_ts": 5}});
        assert_eq!(
            Forwarded::of(&new),
            Some(Forwarded { sender: "@a:x".into(), room_id: "!r:x".into(), event_id: Some("$e".into()), timestamp_ms: Some(5) })
        );
        let old = json!({"m.forwarded": {"sender": "@a:x", "room_id": "!r:x"}});
        assert_eq!(Forwarded::of(&old).map(|f| f.event_id), Some(None));
        assert_eq!(Forwarded::of(&json!({"body": "hi"})), None);
    }
}
