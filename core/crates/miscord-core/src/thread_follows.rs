//! Following threads, as Discord's: every reply in a thread we follow
//! notifies, even in a channel set to mentions only, and in one we don't,
//! only mentions do. We follow the threads we reply in or are mentioned
//! in, and the ones we choose to.
//!
//! Where the homeserver has [MSC4306] thread subscriptions they're kept
//! there, and its push rules apply them to its counts and pushes
//! (matrix-sdk subscribes us when we reply or are mentioned). Elsewhere
//! they're kept in our account data ([`FOLLOWS`]), and there too where
//! the server has them, as the list of them to show beside their channels
//! (the server can't be asked for its list). Either way Miscord
//! applies them to its own notifications: matrix-sdk works out what
//! notifies during sync without them.
//!
//! [MSC4306]: https://github.com/matrix-org/matrix-spec-proposals/pull/4306

use std::collections::{BTreeMap, BTreeSet};
use std::sync::atomic::{AtomicBool, Ordering};

use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use matrix_sdk::ruma::serde::Raw;
use matrix_sdk::ruma::{EventId, OwnedEventId};
use matrix_sdk::{Client, Room};
use serde::{Deserialize, Serialize};

use crate::session::Result;

/// Account data listing the threads we follow.
pub const FOLLOWS: &str = "com.miscord.thread_follows";

/// `{"rooms": {"!room": ["$root", ...]}}`.
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
struct Stored {
    #[serde(default)]
    rooms: BTreeMap<String, BTreeSet<String>>,
}

/// Which threads we follow, and where that's kept.
#[derive(Default)]
pub struct ThreadFollows {
    /// Keep them in account data even where the server has MSC4306; for tests.
    local_only: AtomicBool,
    /// One change at a time, so two don't each drop the other's.
    changing: tokio::sync::Mutex<()>,
}

impl ThreadFollows {
    #[doc(hidden)]
    pub fn keep_locally(&self) {
        self.local_only.store(true, Ordering::SeqCst);
    }

    /// Whether the homeserver keeps them, and applies them to notifications.
    pub async fn on_server(&self, client: &Client) -> bool {
        !self.local_only.load(Ordering::SeqCst) && client.enabled_thread_subscriptions().await.unwrap_or(false)
    }

    async fn stored(&self, client: &Client) -> Stored {
        let raw = client
            .account()
            .account_data_raw(GlobalAccountDataEventType::from(FOLLOWS))
            .await;
        raw.ok()
            .flatten()
            .and_then(|raw| serde_json::from_str(raw.json().get()).ok())
            .unwrap_or_default()
    }

    /// Writes `stored` to the server, and to the store, which would
    /// otherwise have the old one until sync brings it back.
    async fn store(&self, client: &Client, stored: &Stored) -> Result<()> {
        use matrix_sdk_base::store::StateChanges;
        let kind = GlobalAccountDataEventType::from(FOLLOWS);
        client
            .account()
            .set_account_data_raw(kind.clone(), Raw::new(stored)?.cast_unchecked())
            .await?;
        let mut changes = StateChanges::default();
        let event = serde_json::json!({ "type": FOLLOWS, "content": stored });
        changes.account_data.insert(kind, Raw::new(&event)?.cast_unchecked());
        client
            .state_store()
            .save_changes(&changes)
            .await
            .map_err(matrix_sdk::Error::from)?;
        Ok(())
    }

    /// Whether we follow `root`'s thread in `room`.
    pub async fn following(&self, room: &Room, root: &EventId) -> Result<bool> {
        if self.on_server(&room.client()).await {
            return Ok(room.load_or_fetch_thread_subscription(root).await?.is_some());
        }
        let stored = self.stored(&room.client()).await;
        Ok(stored
            .rooms
            .get(room.room_id().as_str())
            .is_some_and(|roots| roots.contains(root.as_str())))
    }

    pub async fn set_following(&self, room: &Room, root: &EventId, follow: bool) -> Result<()> {
        let client = room.client();
        if self.on_server(&client).await {
            match follow {
                true => room.subscribe_thread(root.to_owned(), None).await?,
                false => room.unsubscribe_thread(root.to_owned()).await?,
            }
        }
        self.list(&client, room, root, follow).await
    }

    /// Lists `root`'s thread among those we follow, or takes it out.
    async fn list(&self, client: &Client, room: &Room, root: &EventId, follow: bool) -> Result<()> {
        let _one = self.changing.lock().await;
        let mut stored = self.stored(client).await;
        let roots = stored.rooms.entry(room.room_id().to_string()).or_default();
        let changed = match follow {
            true => roots.insert(root.to_string()),
            false => roots.remove(root.as_str()),
        };
        if !changed {
            return Ok(());
        }
        stored.rooms.retain(|_, roots| !roots.is_empty());
        self.store(client, &stored).await
    }

    /// We've replied or been mentioned in `root`'s thread: we follow it
    /// now. The server's subscriptions see to that themselves; it's only
    /// listed.
    pub async fn joined(&self, room: &Room, root: &EventId) -> Result<()> {
        let client = room.client();
        if self.on_server(&client).await {
            return self.list(&client, room, root, true).await;
        }
        if self.following(room, root).await? {
            return Ok(());
        }
        self.set_following(room, root, true).await
    }

    /// Whether a reply in `root`'s thread that the push rules decided on
    /// should go the other way: one that would notify stays quiet if we
    /// don't follow the thread, and one that wouldn't notifies if we do.
    pub(crate) async fn overrules(&self, room: &Room, root: &str, notifies: bool) -> bool {
        let Ok(root) = OwnedEventId::try_from(root) else {
            return false;
        };
        self.following(room, &root).await.unwrap_or(false) == !notifies
    }
}

#[cfg(test)]
mod tests {
    use matrix_sdk::ruma::api::IncomingResponseExt;
    use matrix_sdk::ruma::api::client::threads::get_thread_subscriptions_changes::msc4308::Response;

    fn read(body: &str) -> Result<Response, String> {
        let answer = http::Response::builder().status(200).body(body.as_bytes()).expect("an answer");
        Response::try_from_http_response(answer).map_err(|e| e.to_string())
    }

    /// Synapse leaves an empty list out; the catch-up asked again at once
    /// when the answer wouldn't read (vendor/ruma-client-api/MISCORD.md).
    #[test]
    fn a_catch_up_answer_with_a_list_left_out_reads() {
        let answer = read(
            r#"{"subscribed":{"!room:example.org":{"$root":{"automatic":false,"bump_stamp":4}}},"end":"next"}"#,
        )
        .expect("reads without unsubscribed");
        assert_eq!(answer.subscribed.len(), 1);
        assert!(answer.unsubscribed.is_empty());
        assert_eq!(answer.end.as_deref(), Some("next"));

        let empty = read("{}").expect("reads with neither list");
        assert!(empty.subscribed.is_empty() && empty.unsubscribed.is_empty() && empty.end.is_none());
    }
}
