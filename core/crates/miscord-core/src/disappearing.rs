//! Disappearing messages and view-once media.
//!
//! A channel's timer is its state ([`TIMER`]); each message sent there
//! carries when it goes, in MSC2228's field as Synapse reads it
//! ([`AFTER`]). Synapse with `enable_ephemeral_messages` takes it off the
//! server then by itself, where it can read the field: not in encrypted
//! rooms. So the sender's own devices delete it for everyone when it's due
//! (they keep a list of what they sent, from sync), and every device of
//! Miscord's hides it from that moment, whether the sender is around or not.
//!
//! A view-once picture or video ([`VIEW_ONCE`]) opens once for each
//! person: opening it says so to the room ([`VIEWED`], a reference), and
//! the sender's devices delete it once everyone else there has, or after
//! [`VIEW_ONCE_KEEP_MS`] at most. Which ones we've opened is kept in the
//! account ([`OPENED`]), so our other devices won't open them again.
//!
//! All of it is good faith: another app, or a screenshot, can keep a copy,
//! and a deleted message's files stay on the homeserver until its admin
//! clears them. The app says so.

use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use matrix_sdk::ruma::{OwnedEventId, OwnedRoomId};
use matrix_sdk::{Client, Room};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tracing::debug;

use crate::room_state::RoomState;
use crate::session::{Error, Result};

/// A channel's timer, state: `{"after_ms": n}`, none or 0 for off.
pub const TIMER: &str = "com.miscord.disappearing";
/// When a message goes, milliseconds since the epoch: MSC2228's field, as
/// Synapse reads it.
pub const AFTER: &str = "org.matrix.self_destruct_after";
/// On a picture or video that opens once.
pub const VIEW_ONCE: &str = "com.miscord.view_once";
/// Someone opened a view-once message: a reference to it.
pub const VIEWED: &str = "com.miscord.viewed";
/// The view-once messages we've opened, in the account: `{"events": [...]}`.
pub const OPENED: &str = "com.miscord.opened_once";
/// A view-once message nobody opens goes after two weeks, as WhatsApp's.
pub const VIEW_ONCE_KEEP_MS: u64 = 14 * 24 * 60 * 60 * 1000;
/// How many opened ones the account remembers.
const OPENED_KEPT: usize = 500;
/// Where this device keeps what it sent that's still to go.
const PENDING: &str = "com.miscord.disappearing.pending";

/// The timers a channel can have, in milliseconds.
pub const CHOICES: [u64; 5] = [
    5 * 60 * 1000,
    60 * 60 * 1000,
    24 * 60 * 60 * 1000,
    7 * 24 * 60 * 60 * 1000,
    28 * 24 * 60 * 60 * 1000,
];

/// `room`'s timer, if it has one: from `state`, which asks the homeserver
/// once (sliding sync doesn't bring our state) and follows sync after.
pub async fn timer(state: &RoomState, room: &Room) -> Option<u64> {
    let event = state
        .get_now(&room.client(), room.room_id().as_str(), TIMER, "")
        .await?;
    event["content"]["after_ms"].as_u64().filter(|&ms| ms > 0)
}

/// Sets `room`'s timer, or turns it off with `None`.
pub async fn set_timer(state: &RoomState, room: &Room, after_ms: Option<u64>) -> Result<()> {
    if let Some(ms) = after_ms
        && !CHOICES.contains(&ms)
    {
        return Err(Error::Invalid("That isn't one of the timers.".into()));
    }
    let content = json!({ "after_ms": after_ms.unwrap_or(0) });
    room.send_state_event_raw(TIMER, "", content.clone()).await?;
    state.wrote(room.room_id().as_str(), TIMER, "", room.own_user_id().as_str(), content);
    Ok(())
}

/// The fields for a message sent at `now_ms` into a room with `timer`, a
/// view-once one when `view_once`.
pub fn fields(timer: Option<u64>, view_once: bool, now_ms: u64) -> serde_json::Map<String, Value> {
    let mut out = serde_json::Map::new();
    let after = [timer, view_once.then_some(VIEW_ONCE_KEEP_MS)]
        .into_iter()
        .flatten()
        .min();
    if let Some(after) = after {
        out.insert(AFTER.to_owned(), (now_ms + after).into());
    }
    if view_once {
        out.insert(VIEW_ONCE.to_owned(), true.into());
    }
    out
}

/// When a message's `content` goes, if it does.
pub fn expires(content: &Value) -> Option<u64> {
    content[AFTER].as_u64()
}

pub fn is_view_once(content: &Value) -> bool {
    content[VIEW_ONCE] == true
}

/// Something of ours to delete: where, which, and when.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
struct Due {
    room: OwnedRoomId,
    event: OwnedEventId,
    at_ms: u64,
}

async fn pending(client: &Client) -> Vec<Due> {
    let store = client.state_store();
    match store.get_custom_value(PENDING.as_bytes()).await {
        Ok(Some(bytes)) => serde_json::from_slice(&bytes).unwrap_or_default(),
        _ => Vec::new(),
    }
}

async fn keep(client: &Client, list: &[Due]) {
    let bytes = serde_json::to_vec(list).unwrap_or_default();
    if let Err(e) = client.state_store().set_custom_value(PENDING.as_bytes(), bytes).await {
        debug!("couldn't keep what's to disappear: {e}");
    }
}

/// From sync: one of ours (`event`, raw and decrypted) that's to go is
/// remembered, to delete when it's due.
pub async fn noted(client: &Client, room: &Room, event: &Value) {
    if event["sender"].as_str() != client.user_id().map(|u| u.as_str()) {
        return;
    }
    let (Some(at_ms), Some(id)) = (expires(&event["content"]), event["event_id"].as_str()) else {
        return;
    };
    let Ok(id) = OwnedEventId::try_from(id) else { return };
    let mut list = pending(client).await;
    if list.iter().any(|d| d.event == id) {
        return;
    }
    list.push(Due {
        room: room.room_id().to_owned(),
        event: id,
        at_ms,
    });
    keep(client, &list).await;
}

/// Deletes for everyone what of ours is due by `now_ms`; returns how many.
/// What can't be deleted now (offline) is tried again next time; what's
/// gone already, or in a room we've left, is forgotten.
pub async fn sweep(client: &Client, now_ms: u64) -> usize {
    let list = pending(client).await;
    let (due, later): (Vec<Due>, Vec<Due>) = list.into_iter().partition(|d| d.at_ms <= now_ms);
    if due.is_empty() {
        return 0;
    }
    let mut kept = later;
    let mut deleted = 0;
    for d in due {
        let Some(room) = client.get_room(&d.room) else { continue };
        if room.state() != matrix_sdk::RoomState::Joined {
            continue;
        }
        match room.redact(&d.event, Some("Disappeared"), None).await {
            Ok(_) => deleted += 1,
            Err(e) if e.client_api_error_kind().is_some() => {
                debug!(event = %d.event, "won't delete what disappeared: {e}");
            }
            Err(e) => {
                debug!(event = %d.event, "couldn't delete what disappeared yet: {e}");
                kept.push(d);
            }
        }
    }
    keep(client, &kept).await;
    deleted
}

/// The view-once messages we've opened.
pub async fn opened(client: &Client) -> Vec<String> {
    let json = crate::notes::account_json(client, OPENED).await;
    json["events"]
        .as_array()
        .map(|a| a.iter().filter_map(|e| e.as_str().map(str::to_owned)).collect())
        .unwrap_or_default()
}

/// We've opened `event` in `room`: no more, here or on our other devices,
/// and the sender is told.
pub async fn open(room: &Room, event: &str) -> Result<()> {
    let client = room.client();
    let mut list = opened(&client).await;
    if !list.iter().any(|e| e == event) {
        list.push(event.to_owned());
        let start = list.len().saturating_sub(OPENED_KEPT);
        let raw = matrix_sdk::ruma::serde::Raw::new(&json!({ "events": &list[start..] }))?.cast_unchecked();
        client
            .account()
            .set_account_data_raw(GlobalAccountDataEventType::from(OPENED), raw)
            .await?;
    }
    let reference = json!({ "m.relates_to": { "rel_type": "m.reference", "event_id": event } });
    room.send_raw(VIEWED, reference)
        .await
        .map_err(|e| Error::Timeline(e.to_string()))?;
    Ok(())
}

/// From sync: someone opened `event`'s target, a view-once message. If
/// it's ours and everyone else here has now opened it, it goes.
pub async fn viewed(room: &Room, event: &Value) {
    let client = room.client();
    let Some(me) = client.user_id() else { return };
    let Some(target) = event["content"]["m.relates_to"]["event_id"].as_str() else {
        return;
    };
    let Ok(target) = OwnedEventId::try_from(target) else {
        return;
    };
    let Ok(original) = room.load_or_fetch_event(&target, None).await else {
        return;
    };
    let Ok(json) = serde_json::from_str::<Value>(original.raw().json().get()) else {
        return;
    };
    if json["sender"] != me.as_str() || !is_view_once(&json["content"]) {
        return;
    }
    let Ok(refs) = crate::checklists::references(room, &target).await else {
        return;
    };
    let Ok(members) = room.members(matrix_sdk::RoomMemberships::JOIN).await else {
        return;
    };
    let others: Vec<String> = members
        .iter()
        .map(|m| m.user_id().to_string())
        .filter(|u| u != me.as_str())
        .collect();
    if everyone_opened(&others, &refs)
        && let Err(e) = room.redact(&target, Some("Opened"), None).await
    {
        debug!(%target, "couldn't delete a view-once message everyone opened: {e}");
    }
}

/// Whether each of `others` has said they opened it, among `refs`.
fn everyone_opened(others: &[String], refs: &[Value]) -> bool {
    let said: Vec<&str> = refs
        .iter()
        .filter(|r| r["type"] == VIEWED)
        .filter_map(|r| r["sender"].as_str())
        .collect();
    !others.is_empty() && others.iter().all(|o| said.contains(&o.as_str()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_message_goes_at_the_sooner_of_its_rooms_timer_and_view_once() {
        let hour = 60 * 60 * 1000;
        assert!(fields(None, false, 1000).is_empty());
        assert_eq!(fields(Some(hour), false, 1000)[AFTER], 1000 + hour);
        let once = fields(None, true, 1000);
        assert_eq!(once[AFTER], 1000 + VIEW_ONCE_KEEP_MS);
        assert_eq!(once[VIEW_ONCE], true);
        assert_eq!(fields(Some(hour), true, 1000)[AFTER], 1000 + hour);
        assert_eq!(expires(&json!({ AFTER: 5 })), Some(5));
        assert!(is_view_once(&json!({ VIEW_ONCE: true })));
        assert!(!is_view_once(&json!({})));
    }

    #[test]
    fn it_goes_once_everyone_else_opened_it() {
        let opened = |who: &str| json!({ "type": VIEWED, "sender": who });
        let others = ["@a:x".to_owned(), "@b:x".to_owned()];
        assert!(!everyone_opened(&others, &[opened("@a:x")]));
        assert!(everyone_opened(
            &others,
            &[
                opened("@a:x"),
                opened("@b:x"),
                json!({"type": "other", "sender": "@c:x"})
            ]
        ));
        assert!(!everyone_opened(&[], &[]), "alone, it waits for its time");
    }
}
