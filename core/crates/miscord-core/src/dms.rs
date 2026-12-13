//! Closing DMs, as in Discord: a closed DM leaves the list until someone
//! writes in it again. Which DMs are closed, and up to which message, is
//! kept in the account (`com.miscord.closed_dms`), so every device agrees.

use std::collections::BTreeMap;
use std::sync::Mutex;
use std::time::{Duration, Instant};

use matrix_sdk::Client;
use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use serde::{Deserialize, Serialize};

use crate::session::Result;
use crate::snapshot::ServerList;

const EVENT_TYPE: &str = "com.miscord.closed_dms";

/// How long our own change wins over what the store says, while waiting for
/// sync to bring it back.
const WRITE_WINS_FOR: Duration = Duration::from_secs(30);

/// Closed DMs: each room's newest message timestamp (ms) when it was closed.
pub type Closed = BTreeMap<String, u64>;

#[derive(Default, Serialize, Deserialize)]
struct Content {
    #[serde(default)]
    rooms: Closed,
}

/// The account's closed DMs, plus our latest change until sync confirms it:
/// the SDK's store only learns of account data from sync.
#[derive(Default)]
pub struct ClosedDms {
    written: Mutex<Option<(Closed, Instant)>>,
}

impl ClosedDms {
    /// Closed DMs as they stand, counting a change of ours sync hasn't
    /// brought back yet.
    pub async fn get(&self, client: &Client) -> Closed {
        let stored = stored(client).await;
        let mut written = self.written.lock().unwrap();
        match written.as_ref() {
            Some((ours, at)) if *ours != stored && at.elapsed() < WRITE_WINS_FOR => ours.clone(),
            _ => {
                *written = None;
                stored
            }
        }
    }

    /// Closes `room_id` up to the message sent at `newest` (ms).
    pub async fn close(&self, client: &Client, room_id: &str, newest: u64) -> Result<()> {
        let mut closed = self.get(client).await;
        closed.insert(room_id.to_owned(), newest);
        self.save(client, closed).await
    }

    /// Brings `room_id` back to the list. Does nothing if it isn't closed.
    pub async fn reopen(&self, client: &Client, room_id: &str) -> Result<()> {
        let mut closed = self.get(client).await;
        if closed.remove(room_id).is_none() {
            return Ok(());
        }
        self.save(client, closed).await
    }

    async fn save(&self, client: &Client, rooms: Closed) -> Result<()> {
        let raw = matrix_sdk::ruma::serde::Raw::new(&Content { rooms: rooms.clone() })?.cast_unchecked();
        client
            .account()
            .set_account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE), raw)
            .await?;
        *self.written.lock().unwrap() = Some((rooms, Instant::now()));
        Ok(())
    }
}

async fn stored(client: &Client) -> Closed {
    let Ok(Some(raw)) = client
        .account()
        .account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE))
        .await
    else {
        return Closed::new();
    };
    serde_json::from_str::<Content>(raw.json().get())
        .map(|c| c.rooms)
        .unwrap_or_default()
}

/// Moves closed DMs out of `list.direct_messages` into
/// `list.closed_direct_messages`. One with a newer message than when it was
/// closed, anything to notify about, or a pin stays in the list.
pub fn apply(list: &mut ServerList, closed: &Closed) {
    let (shut, open): (Vec<_>, Vec<_>) = std::mem::take(&mut list.direct_messages).into_iter().partition(|dm| {
        !dm.pinned
            && closed.get(&dm.room_id).is_some_and(|&at| {
                let newer = dm.last_message.as_ref().is_some_and(|m| m.timestamp > at);
                !newer && dm.unread.notifications == 0 && dm.unread.highlights == 0
            })
    });
    list.direct_messages = open;
    list.closed_direct_messages = shut;
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::snapshot::RoomSummary;
    use miscord_model::spaces::{LastMessage, NotifyLevel, UnreadCounts};

    fn dm(id: &str, at: u64, notifications: u64) -> RoomSummary {
        RoomSummary {
            room_id: id.to_owned(),
            name: None,
            avatar_url: None,
            unread: UnreadCounts {
                notifications,
                highlights: 0,
                has_unread: notifications > 0,
            },
            notify: NotifyLevel::All,
            last_message: Some(LastMessage {
                sender_id: "@a:x".into(),
                sender_name: "A".into(),
                body: "hi".into(),
                timestamp: at,
                own: false,
            }),
            member_count: 2,
            dm_partner: None,
            pinned: false,
            moved_to: None,
        }
    }

    #[test]
    fn closed_dms_come_back_with_a_new_message() {
        let mut list = ServerList {
            direct_messages: vec![
                dm("!quiet", 100, 0),
                dm("!newer", 200, 0),
                dm("!pinged", 100, 1),
                dm("!open", 50, 0),
            ],
            ..Default::default()
        };
        let closed = Closed::from([("!quiet".into(), 100), ("!newer".into(), 150), ("!pinged".into(), 100)]);
        apply(&mut list, &closed);
        let ids = |v: &[RoomSummary]| v.iter().map(|r| r.room_id.clone()).collect::<Vec<_>>();
        assert_eq!(ids(&list.direct_messages), ["!newer", "!pinged", "!open"]);
        assert_eq!(ids(&list.closed_direct_messages), ["!quiet"]);
    }
}
