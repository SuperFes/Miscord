//! Out of office: while we're away, someone who messages us in a DM gets
//! a reply saying so, once, as Outlook and Slack do. Kept in the account
//! (`com.miscord.out_of_office`), so every device shows it and whichever
//! Miscord is running answers; before answering, it looks for an answer
//! another of ours already gave since we went away, so they don't both.
//!
//! The reply is a notice (`m.notice`, as bots send, so other bots and
//! out-of-office replies don't answer it in turn) marked
//! `com.miscord.auto_reply`; notices and other automatic replies get none.

use std::collections::HashSet;
use std::sync::{Arc, Mutex};

use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use matrix_sdk::{Client, Room};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::session::Result;

pub const EVENT_TYPE: &str = "com.miscord.out_of_office";

/// What an automatic reply is marked with.
pub const MARK: &str = "com.miscord.auto_reply";

/// Messages older than this when they come aren't answered: a device
/// that's been off a week doesn't answer a week's messages.
const LATEST_MS: u64 = 24 * 3_600_000;

/// Away, and what's said.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Away {
    /// What people are told.
    pub message: String,
    /// Since then (ms): only what's sent after is answered.
    pub since_ms: u64,
    /// Back then, if it's said; away until turned off otherwise.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub until_ms: Option<u64>,
}

impl Away {
    pub fn on_at(&self, now_ms: u64) -> bool {
        self.until_ms.is_none_or(|until| until > now_ms)
    }
}

#[derive(Default, Serialize, Deserialize)]
struct Content {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    away: Option<Away>,
}

/// Whether we're away, and what's said, as the account has it.
pub async fn get(client: &Client) -> Option<Away> {
    let raw = client
        .account()
        .account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE))
        .await
        .ok()??;
    serde_json::from_str::<Content>(raw.json().get()).ok()?.away
}

/// Goes away (or changes what's said), or comes back with `None`.
pub async fn set(client: &Client, away: Option<Away>) -> Result<()> {
    let raw = matrix_sdk::ruma::serde::Raw::new(&Content { away })?.cast_unchecked();
    client
        .account()
        .set_account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE), raw)
        .await?;
    Ok(())
}

/// A message to answer: its sender, if `event` (an event's JSON) is one
/// someone else sent while we've been away, recently, and not itself
/// automatic.
pub fn to_answer(event: &Value, me: &str, away: &Away, now_ms: u64) -> Option<String> {
    if event["type"].as_str() != Some("m.room.message") {
        return None;
    }
    let sender = event["sender"].as_str()?;
    let ts = event["origin_server_ts"].as_u64()?;
    let content = &event["content"];
    if sender == me
        || !away.on_at(now_ms)
        || ts < away.since_ms
        || ts + LATEST_MS < now_ms
        || content["msgtype"].as_str().is_none_or(|t| t == "m.notice")
        || content.get(MARK).is_some()
        // An edit isn't a new message.
        || content["m.relates_to"]["rel_type"].as_str() == Some("m.replace")
    {
        return None;
    }
    Some(sender.to_owned())
}

/// The reply.
pub fn reply(away: &Away) -> Value {
    json!({ "msgtype": "m.notice", "body": away.message, MARK: { "since": away.since_ms } })
}

/// Whether `room`'s recent messages hold our answer since `since_ms`, from
/// this device or another.
async fn answered(room: &Room, me: &str, since_ms: u64) -> bool {
    use matrix_sdk::room::MessagesOptions;
    let mut options = MessagesOptions::backward();
    options.limit = 50u32.into();
    let Ok(page) = room.messages(options).await else {
        return false;
    };
    page.chunk.iter().any(|e| {
        let Ok(json) = serde_json::from_str::<Value>(e.raw().json().get()) else {
            return false;
        };
        json["sender"].as_str() == Some(me)
            && json["origin_server_ts"].as_u64().is_some_and(|ts| ts >= since_ms)
            && json["content"].get(MARK).is_some()
    })
}

/// DMs answered this time away, by room and the time we went.
#[derive(Clone, Default)]
pub struct Answered(Arc<Mutex<HashSet<(String, u64)>>>);

/// Answers `event` in `room` if it's a DM message to answer while away.
pub async fn handle(room: Room, event: Value, done: Answered) {
    let client = room.client();
    let Some(me) = client.user_id().map(|u| u.to_string()) else {
        return;
    };
    let now = crate::calls::now_ms();
    // Cheap checks first: most messages come while we're not away.
    if event["type"].as_str() != Some("m.room.message") || event["sender"].as_str() == Some(me.as_str()) {
        return;
    }
    let Some(away) = get(&client).await else { return };
    if to_answer(&event, &me, &away, now).is_none() {
        return;
    }
    // One-to-one DMs only: a group isn't told we're away by everyone in it.
    if !room.is_direct().await.unwrap_or(false) || room.joined_members_count() > 2 {
        return;
    }
    let key = (room.room_id().to_string(), away.since_ms);
    if !done.0.lock().unwrap().insert(key.clone()) {
        return;
    }
    if answered(&room, &me, away.since_ms).await {
        return;
    }
    let raw = match matrix_sdk::ruma::serde::Raw::new(&reply(&away)) {
        Ok(raw) => raw.cast_unchecked(),
        Err(_) => return,
    };
    if let Err(e) = room.send_raw("m.room.message", raw).await {
        tracing::warn!(room_id = %room.room_id(), "couldn't send the out-of-office reply: {e}");
        done.0.lock().unwrap().remove(&key);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const ME: &str = "@me:example.org";

    fn message(sender: &str, ts: u64, content: Value) -> Value {
        json!({ "type": "m.room.message", "sender": sender, "origin_server_ts": ts, "content": content })
    }

    #[test]
    fn a_message_while_away_is_answered_and_automatic_ones_are_not() {
        let away = Away {
            message: "Back Monday".into(),
            since_ms: 1_000_000,
            until_ms: Some(9_000_000),
        };
        let text = json!({ "msgtype": "m.text", "body": "hi" });
        let now = 2_000_000;
        assert_eq!(
            to_answer(&message("@ann:x", 1_500_000, text.clone()), ME, &away, now),
            Some("@ann:x".into())
        );
        // Ours, before we went, after we're back, or long ago.
        assert_eq!(to_answer(&message(ME, 1_500_000, text.clone()), ME, &away, now), None);
        assert_eq!(
            to_answer(&message("@ann:x", 999_999, text.clone()), ME, &away, now),
            None
        );
        assert_eq!(
            to_answer(&message("@ann:x", 8_999_000, text.clone()), ME, &away, 9_000_000),
            None
        );
        let later = 1_500_000 + LATEST_MS + 1;
        let open = Away {
            until_ms: None,
            ..away.clone()
        };
        assert_eq!(
            to_answer(&message("@ann:x", 1_500_000, text.clone()), ME, &open, later),
            None
        );
        // Bots' notices, others' automatic replies, edits.
        assert_eq!(
            to_answer(
                &message("@bot:x", 1_500_000, json!({ "msgtype": "m.notice", "body": "hi" })),
                ME,
                &away,
                now
            ),
            None
        );
        let theirs = reply(&Away {
            message: "away".into(),
            since_ms: 0,
            until_ms: None,
        });
        assert_eq!(theirs["msgtype"], "m.notice");
        let mut marked = text.clone();
        marked[MARK] = json!({});
        assert_eq!(to_answer(&message("@ann:x", 1_500_000, marked), ME, &away, now), None);
        let edit = json!({ "msgtype": "m.text", "body": "* hi", "m.relates_to": { "rel_type": "m.replace", "event_id": "$e" } });
        assert_eq!(to_answer(&message("@ann:x", 1_500_000, edit), ME, &away, now), None);
        // Not a message at all.
        assert_eq!(
            to_answer(
                &json!({ "type": "m.reaction", "sender": "@ann:x", "origin_server_ts": 1_500_000 }),
                ME,
                &away,
                now
            ),
            None
        );
    }

    #[test]
    fn away_is_kept_as_the_account_has_it() {
        let away = Away {
            message: "Back Monday".into(),
            since_ms: 5,
            until_ms: None,
        };
        let json = serde_json::to_value(Content {
            away: Some(away.clone()),
        })
        .unwrap();
        assert_eq!(json, json!({ "away": { "message": "Back Monday", "since_ms": 5 } }));
        assert!(away.on_at(u64::MAX));
        assert_eq!(serde_json::to_value(Content { away: None }).unwrap(), json!({}));
    }
}
