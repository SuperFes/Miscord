//! The mentions inbox: every message that mentioned you, newest first.
//!
//! Two sources feed it. The server's notification list goes back further,
//! but the server can't read encrypted messages, so it never sees mentions
//! in them. Those are caught here on the device: push rules run after
//! decryption, and each highlight sync brings in is kept in the store.

use std::collections::{HashSet, VecDeque};

use matrix_sdk::Client;
use matrix_sdk::ruma::api::client::push::get_notifications;
use matrix_sdk::ruma::events::receipt::{ReceiptThread, ReceiptType};
use matrix_sdk::ruma::{OwnedRoomId, UInt};
use serde::{Deserialize, Serialize};
use tokio::sync::Mutex;
use tracing::warn;

use crate::notifications::{MessageNotification, describe_event};
use crate::session::Result;

const STORE_KEY: &[u8] = b"miscord.mentions";
/// Mentions kept; older ones drop off.
const MAX_KEPT: usize = 500;
/// Dismissed event IDs remembered, so the server list doesn't bring them back.
const MAX_DISMISSED: usize = 1000;
/// Notifications asked of the server per page. Most are plain messages
/// filtered out by `only=highlight`, so a page can come back short.
const PAGE: u32 = 50;

/// A message that mentioned you.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Mention {
    pub message: MessageNotification,
    /// You've read the channel (or thread) past it.
    pub read: bool,
}

#[derive(Default, Serialize, Deserialize)]
struct Stored {
    /// Newest first.
    mentions: VecDeque<MessageNotification>,
    dismissed: VecDeque<String>,
}

#[derive(Default)]
struct State {
    /// The stored inbox has been read (or found missing or unreadable), so
    /// saving won't overwrite mentions that are there.
    loaded: bool,
    stored: Stored,
    /// Where the server's list continues; `None` before the first page.
    next: Option<Option<String>>,
}

/// The device's copy of the inbox, shared with the notification handler.
#[derive(Default)]
pub struct MentionStore {
    state: Mutex<State>,
}

impl MentionStore {
    async fn load<'a>(&'a self, client: &Client) -> tokio::sync::MutexGuard<'a, State> {
        let mut state = self.state.lock().await;
        if !state.loaded {
            state.loaded = true;
            match client.state_store().get_custom_value(STORE_KEY).await {
                Ok(Some(bytes)) => match serde_json::from_slice(&bytes) {
                    Ok(stored) => state.stored = stored,
                    // Corrupt: starting over is all there is.
                    Err(e) => warn!("stored mentions unreadable: {e}"),
                },
                Ok(None) => {}
                // Maybe only for now: try again next time rather than
                // saving an empty inbox over the stored one.
                Err(e) => {
                    warn!("stored mentions unavailable: {e}");
                    state.loaded = false;
                }
            }
        }
        state
    }

    async fn save(client: &Client, state: &State) {
        if !state.loaded {
            return;
        }
        let Ok(bytes) = serde_json::to_vec(&state.stored) else {
            return;
        };
        if let Err(e) = client.state_store().set_custom_value(STORE_KEY, bytes).await {
            warn!("couldn't keep mentions: {e}");
        }
    }

    /// Keep a mention sync brought in.
    pub async fn record(&self, client: &Client, mention: MessageNotification) {
        let mut state = self.load(client).await;
        if insert(&mut state.stored, mention) {
            Self::save(client, &state).await;
        }
    }

    /// Everything in the inbox, newest first. The first call also fetches
    /// the server's newest page.
    pub async fn list(&self, client: &Client) -> Result<Vec<Mention>> {
        let fetch = self.load(client).await.next.is_none();
        if fetch {
            self.fetch_page(client).await?;
        }
        let mentions = self.load(client).await.stored.mentions.clone();
        let mut out = Vec::with_capacity(mentions.len());
        for message in mentions {
            let read = is_read(client, &message).await;
            out.push(Mention { message, read });
        }
        Ok(out)
    }

    /// Fetch the server's next page. Returns whether there's more.
    pub async fn fetch_page(&self, client: &Client) -> Result<bool> {
        let from = match &self.load(client).await.next {
            Some(None) => return Ok(false),
            Some(Some(token)) => Some(token.clone()),
            None => None,
        };
        let mut request = get_notifications::v3::Request::new();
        request.from = from;
        request.limit = Some(UInt::from(PAGE));
        request.only = Some("highlight".to_owned());
        let response = match client.send(request).await {
            Ok(response) => response,
            Err(e) => {
                // Not every server has the list; what the device saw still counts.
                warn!("server mentions unavailable: {e}");
                self.load(client).await.next = Some(None);
                return Ok(false);
            }
        };

        let mut found = Vec::new();
        for n in response.notifications {
            // The server only matched these on unencrypted fields; the
            // device's own copy, decrypted, is the one worth keeping.
            if n.event.get_field::<String>("type").ok().flatten().as_deref() == Some("m.room.encrypted") {
                continue;
            }
            let Some(room) = client.get_room(&n.room_id) else {
                continue;
            };
            if let Some(mut m) = describe_event(client, &room, &n.event, true).await {
                m.highlight = true;
                found.push(m);
            }
        }

        let mut state = self.load(client).await;
        let mut changed = false;
        for m in found {
            changed |= insert(&mut state.stored, m);
        }
        state.next = Some(response.next_token.clone());
        if changed {
            Self::save(client, &state).await;
        }
        Ok(response.next_token.is_some())
    }

    /// Take a mention out of the inbox for good.
    pub async fn dismiss(&self, client: &Client, event_id: &str) {
        let mut state = self.load(client).await;
        state
            .stored
            .mentions
            .retain(|m| m.event_id.as_deref() != Some(event_id));
        if !state.stored.dismissed.iter().any(|d| d == event_id) {
            state.stored.dismissed.push_front(event_id.to_owned());
            state.stored.dismissed.truncate(MAX_DISMISSED);
        }
        Self::save(client, &state).await;
    }

    /// Take out everything in `rooms` (all of them when empty).
    pub async fn dismiss_all(&self, client: &Client, rooms: &[String]) {
        let mut state = self.load(client).await;
        let Stored { mentions, dismissed } = &mut state.stored;
        mentions.retain(|m| {
            let gone = rooms.is_empty() || rooms.contains(&m.room_id);
            if gone && let Some(id) = &m.event_id {
                dismissed.push_front(id.clone());
            }
            !gone
        });
        dismissed.truncate(MAX_DISMISSED);
        Self::save(client, &state).await;
    }
}

/// Add `mention` in time order unless it's there or dismissed.
fn insert(stored: &mut Stored, mention: MessageNotification) -> bool {
    let Some(id) = mention.event_id.as_deref() else {
        return false;
    };
    if stored.dismissed.iter().any(|d| d == id) || stored.mentions.iter().any(|m| m.event_id.as_deref() == Some(id)) {
        return false;
    }
    let at = stored
        .mentions
        .iter()
        .position(|m| m.timestamp < mention.timestamp)
        .unwrap_or(stored.mentions.len());
    stored.mentions.insert(at, mention);
    stored.mentions.truncate(MAX_KEPT);
    true
}

/// Whether you've read past `mention`: the room has no unread mentions
/// left, or you sent a receipt after it arrived.
async fn is_read(client: &Client, mention: &MessageNotification) -> bool {
    let (Some(me), Ok(room_id)) = (client.user_id(), OwnedRoomId::try_from(mention.room_id.as_str())) else {
        return true;
    };
    let Some(room) = client.get_room(&room_id) else {
        return true;
    };
    if room.num_unread_mentions() == 0 && room.unread_notification_counts().highlight_count == 0 {
        return true;
    }
    let mut threads = vec![ReceiptThread::Unthreaded, ReceiptThread::Main];
    if let Some(root) = mention.thread_root.as_deref().and_then(|r| r.try_into().ok()) {
        threads.push(ReceiptThread::Thread(root));
    }
    let mut seen: HashSet<u64> = HashSet::new();
    for kind in [ReceiptType::Read, ReceiptType::ReadPrivate] {
        for thread in &threads {
            if let Ok(Some((_, receipt))) = room.load_user_receipt(kind.clone(), thread, me).await
                && let Some(ts) = receipt.ts
            {
                seen.insert(ts.0.into());
            }
        }
    }
    seen.into_iter().any(|ts| ts >= mention.timestamp)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn mention(id: &str, timestamp: u64) -> MessageNotification {
        MessageNotification {
            room_id: "!r:x".into(),
            event_id: Some(id.into()),
            sender_id: "@a:x".into(),
            sender_name: "a".into(),
            sender_avatar: None,
            room_name: None,
            is_direct: false,
            body: "hi".into(),
            highlight: true,
            invite: false,
            timestamp,
            thread_root: None,
            server_name: None,
            conversation_avatar: None,
            silent: false,
            cadence: Default::default(),
            talking: false,
            active_elsewhere_ms: None,
            vip: false,
            join_request: false,
        }
    }

    #[test]
    fn mentions_stay_newest_first_once_each() {
        let mut s = Stored::default();
        assert!(insert(&mut s, mention("$1", 10)));
        assert!(insert(&mut s, mention("$3", 30)));
        assert!(insert(&mut s, mention("$2", 20)));
        assert!(!insert(&mut s, mention("$2", 20)));
        let ids: Vec<_> = s.mentions.iter().map(|m| m.event_id.clone().unwrap()).collect();
        assert_eq!(ids, ["$3", "$2", "$1"]);
    }

    #[test]
    fn dismissed_mentions_dont_come_back() {
        let mut s = Stored::default();
        s.dismissed.push_back("$1".into());
        assert!(!insert(&mut s, mention("$1", 10)));
    }
}
