//! A voice channel's status, as Discord's: a line under it saying what it's
//! for right now ("ranked grind", "watching Dune"), set by whoever's in its
//! call. It's `com.miscord.voice_status` state in the channel, `{"status":
//! "…"}`, sendable at the level of a call membership (Miscord's voice
//! channels set both, roles move both with Connect). It's shown only while
//! someone's in the call, and the first of us to start a call again clears
//! the one left from the last, so each call starts without one, as
//! Discord's does once a channel's empty.

use std::collections::BTreeMap;

use matrix_sdk::{Client, Room, ruma::serde::Raw};
use serde_json::{Value, json};
use tokio::sync::watch;
use tracing::{debug, info};

use crate::session::{Error, Result};

pub const EVENT: &str = "com.miscord.voice_status";

/// Longest status, as Discord's.
pub const MAX_CHARS: usize = 500;

/// Each room's status, by room ID, where it has one.
pub type Statuses = BTreeMap<String, String>;

/// The status `content` holds: one line, at most [`MAX_CHARS`], none when
/// it's blank.
pub fn from_content(content: &Value) -> Option<String> {
    let status = content.get("status")?.as_str()?;
    let line = status.split_whitespace().collect::<Vec<_>>().join(" ");
    (!line.is_empty()).then(|| line.chars().take(MAX_CHARS).collect())
}

/// `room`'s status, as sync last brought it.
pub async fn status(room: &Room) -> Option<String> {
    let content = crate::servers::stored_content(room, EVENT).await?;
    from_content(&Value::Object(content))
}

/// Sets `room`'s status, or clears it with `None` or a blank one.
pub async fn set_status(room: &Room, status: Option<&str>) -> Result<()> {
    let line = status.and_then(|s| from_content(&json!({ "status": s })));
    if status.is_some_and(|s| s.trim().chars().count() > MAX_CHARS) {
        return Err(Error::Invalid(format!(
            "a channel's status is at most {MAX_CHARS} characters"
        )));
    }
    let content = match &line {
        Some(line) => json!({ "status": line }),
        None => json!({}),
    };
    let allowed = match room.power_levels().await {
        Ok(levels) => {
            let me = room.client().user_id().ok_or(Error::NotLoggedIn)?.to_owned();
            levels.user_can_send_state(&me, matrix_sdk::ruma::events::StateEventType::from(EVENT))
        }
        Err(_) => true,
    };
    if !allowed {
        return Err(Error::Invalid(
            "You don't have permission to set this channel's status.".to_owned(),
        ));
    }
    room.send_state_event_raw(EVENT, "", content).await?;
    Ok(())
}

/// Clears the status the last call in `room` left, as we start a new one
/// (nobody in it yet, on any device). Called before our membership's sent.
pub(crate) async fn clear_if_left(room: &Room) {
    if !crate::calls::participants(room).is_empty() || status(room).await.is_none() {
        return;
    }
    match room.send_state_event_raw(EVENT, "", json!({})).await {
        Ok(_) => info!(room_id = %room.room_id(), "cleared the last call's status"),
        Err(e) => debug!(room_id = %room.room_id(), "couldn't clear the last call's status: {e}"),
    }
}

/// Puts `room`'s status in `statuses`, or takes it out.
async fn refresh(statuses: &watch::Sender<Statuses>, room: &Room) {
    let id = room.room_id().as_str();
    let status = status(room).await;
    statuses.send_if_modified(|statuses| match status {
        Some(s) if statuses.get(id) != Some(&s) => {
            statuses.insert(id.to_owned(), s);
            true
        }
        Some(_) => false,
        None => statuses.remove(id).is_some(),
    });
}

/// Keeps `statuses` current: every voice channel's at the start, then as
/// sync brings them.
pub async fn follow(client: Client, statuses: watch::Sender<Statuses>) {
    let handler = {
        let statuses = statuses.clone();
        client.add_event_handler(
            move |event: Raw<matrix_sdk::ruma::events::AnySyncStateEvent>, room: Room| {
                let statuses = statuses.clone();
                async move {
                    if event.get_field::<String>("type").ok().flatten().as_deref() == Some(EVENT) {
                        refresh(&statuses, &room).await;
                    }
                }
            },
        )
    };
    struct Remove(Client, Option<matrix_sdk::event_handler::EventHandlerHandle>);
    impl Drop for Remove {
        fn drop(&mut self) {
            if let Some(handle) = self.1.take() {
                self.0.remove_event_handler(handle);
            }
        }
    }
    let _remove = Remove(client.clone(), Some(handler));
    for room in client.joined_rooms() {
        refresh(&statuses, &room).await;
    }
    std::future::pending::<()>().await;
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_status_is_one_line_and_not_too_long() {
        assert_eq!(
            from_content(&json!({ "status": "ranked grind" })).as_deref(),
            Some("ranked grind")
        );
        assert_eq!(
            from_content(&json!({ "status": "  watching\n Dune\t" })).as_deref(),
            Some("watching Dune")
        );
        assert_eq!(from_content(&json!({ "status": "   " })), None);
        assert_eq!(from_content(&json!({})), None);
        assert_eq!(from_content(&json!({ "status": 3 })), None);
        let long = "é".repeat(MAX_CHARS + 20);
        assert_eq!(
            from_content(&json!({ "status": long })).unwrap().chars().count(),
            MAX_CHARS
        );
    }
}
