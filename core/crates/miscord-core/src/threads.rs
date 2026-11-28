//! A channel's threads, newest activity first, as plain data.
//!
//! Wraps matrix-sdk-ui's [`ThreadListService`], which pages through the
//! server's thread list and keeps reply counts and newest replies current
//! from sync.

use futures_util::{Stream, StreamExt};
use matrix_sdk::Room;
use matrix_sdk_ui::timeline::thread_list_service::{
    ThreadListItem, ThreadListItemEvent, ThreadListPaginationState, ThreadListService,
};
use serde::Serialize;

use crate::session::{Error, Result};
use crate::timeline::{ThreadEvent, display_name, profile, summary};

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct ThreadItem {
    pub root: ThreadEvent,
    pub latest: Option<ThreadEvent>,
    pub replies: u32,
}

fn event(e: &ThreadListItemEvent) -> ThreadEvent {
    let (sender_name, sender_avatar) = profile(&e.sender_profile);
    let who = display_name(&e.sender, sender_name.as_deref());
    ThreadEvent {
        event_id: e.event_id.to_string(),
        sender: e.sender.to_string(),
        body: e
            .content
            .as_ref()
            .map_or_else(|| "Message deleted".to_owned(), |c| summary(c, &who)),
        sender_name,
        sender_avatar,
        timestamp_ms: e.timestamp.0.into(),
    }
}

fn item(i: &ThreadListItem) -> ThreadItem {
    ThreadItem {
        root: event(&i.root_event),
        latest: i.latest_event.as_ref().map(event),
        replies: i.num_replies,
    }
}

/// The threads in one room. Keep it while the list is on screen.
pub struct ThreadList {
    service: ThreadListService,
}

impl ThreadList {
    pub fn new(room: Room) -> Self {
        Self {
            service: ThreadListService::new(room),
        }
    }

    /// The loaded threads now and after every change.
    pub fn subscribe(&self) -> impl Stream<Item = Vec<ThreadItem>> + use<> {
        let (items, updates) = self.service.subscribe_to_items_updates();
        let current: Vec<_> = items.iter().map(item).collect();
        futures_util::stream::once(async move { current }).chain(futures_util::stream::unfold(
            (items, updates),
            |(mut items, mut updates)| async move {
                for d in updates.next().await? {
                    d.apply(&mut items);
                }
                Some((items.iter().map(item).collect(), (items, updates)))
            },
        ))
    }

    /// Load the next page. Returns `true` once there are no more.
    pub async fn paginate(&self) -> Result<bool> {
        self.service
            .paginate()
            .await
            .map_err(|e| Error::Timeline(e.to_string()))?;
        Ok(self.service.pagination_state() == ThreadListPaginationState::Idle { end_reached: true })
    }
}
