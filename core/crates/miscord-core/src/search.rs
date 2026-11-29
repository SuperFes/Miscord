//! Message search, newest first, from two sources merged into one list.
//!
//! The device keeps an index of every message it has seen, encrypted ones
//! included, filled as messages arrive and by a background sweep through
//! recent history (see [`crate::Session::sync`]). The server can only
//! search rooms that aren't encrypted, but it goes back further than the
//! device has looked. Results seen in both are shown once.

use std::collections::{HashSet, VecDeque};

use matrix_sdk::ruma::api::client::filter::RoomEventFilter;
use matrix_sdk::ruma::api::client::search::search_events::v3::{
    Categories, Criteria, EventContext, OrderBy, Request as SearchRequest,
};
use matrix_sdk::ruma::events::AnySyncTimelineEvent;
use matrix_sdk::ruma::serde::Raw;
use matrix_sdk::ruma::{OwnedEventId, UInt};
use matrix_sdk::{Client, Room};
use tokio::sync::Mutex;
use tracing::warn;

use crate::notifications::{MessageNotification, describe_message};
use crate::session::Result;

/// Results asked of each source at a time.
const PAGE: usize = 20;

/// One room's results from the device's index.
struct LocalRoom {
    room: Room,
    offset: usize,
    /// Newest first: timestamp and event.
    queued: VecDeque<(u64, OwnedEventId)>,
    done: bool,
}

#[derive(Default)]
struct Server {
    /// Where its results continue; `None` before the first page.
    next: Option<Option<String>>,
    queued: VecDeque<MessageNotification>,
}

impl Server {
    fn done(&self) -> bool {
        matches!(self.next, Some(None))
    }
}

struct State {
    local: Vec<LocalRoom>,
    server: Server,
    /// Event IDs already returned.
    seen: HashSet<String>,
}

/// A search in progress: [`Search::next_page`] returns more until it's done.
pub struct Search {
    client: Client,
    query: String,
    state: Mutex<State>,
}

/// The index's query language treats these specially; people type them
/// as text.
fn plain_terms(query: &str) -> String {
    query
        .chars()
        .map(|c| {
            if c.is_alphanumeric() || c == '\'' || c == '_' {
                c
            } else {
                ' '
            }
        })
        .collect::<String>()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
}

/// An edit carries the new text again; the message it edits is the result.
fn is_edit(raw: &Raw<AnySyncTimelineEvent>) -> bool {
    #[derive(serde::Deserialize)]
    struct Relates {
        rel_type: Option<String>,
    }
    #[derive(serde::Deserialize)]
    struct Content {
        #[serde(rename = "m.relates_to")]
        relates_to: Option<Relates>,
    }
    raw.get_field::<Content>("content")
        .ok()
        .flatten()
        .and_then(|c| c.relates_to)
        .and_then(|r| r.rel_type)
        .is_some_and(|t| t == "m.replace")
}

impl Search {
    /// Searches `rooms` (joined ones; the others are left out) for `query`.
    pub fn new(client: &Client, query: &str, rooms: Vec<Room>) -> Self {
        let local = rooms
            .into_iter()
            .map(|room| LocalRoom {
                room,
                offset: 0,
                queued: VecDeque::new(),
                done: false,
            })
            .collect();
        Self {
            client: client.clone(),
            query: plain_terms(query),
            state: Mutex::new(State {
                local,
                server: Server::default(),
                seen: HashSet::new(),
            }),
        }
    }

    /// The next results, newest first, and whether there are more after them.
    pub async fn next_page(&self) -> Result<(Vec<MessageNotification>, bool)> {
        let mut state = self.state.lock().await;
        let mut out = Vec::new();
        if self.query.is_empty() {
            return Ok((out, false));
        }
        while out.len() < PAGE {
            self.refill(&mut state).await;
            // Whichever source has the newest result left goes next.
            let local = state
                .local
                .iter()
                .enumerate()
                .filter_map(|(i, r)| r.queued.front().map(|(ts, _)| (i, *ts)))
                .max_by_key(|(_, ts)| *ts);
            let server = state.server.queued.front().map(|m| m.timestamp);
            let hit = match (local, server) {
                (None, None) => break,
                (Some((i, ts)), server) if server.is_none_or(|s| ts >= s) => {
                    let (_, event_id) = state.local[i].queued.pop_front().expect("peeked");
                    let room = state.local[i].room.clone();
                    if state.seen.contains(event_id.as_str()) {
                        continue;
                    }
                    match room.load_or_fetch_event(&event_id, None).await {
                        Ok(event) if !is_edit(event.raw()) => describe_message(&room, event.raw()).await,
                        Ok(_) => None,
                        Err(e) => {
                            warn!("search result {event_id} unavailable: {e}");
                            None
                        }
                    }
                }
                _ => state.server.queued.pop_front(),
            };
            if let Some(hit) = hit
                && let Some(id) = hit.event_id.clone()
                && state.seen.insert(id)
            {
                out.push(hit);
            }
        }
        let more = state.local.iter().any(|r| !r.done || !r.queued.is_empty())
            || !state.server.done()
            || !state.server.queued.is_empty();
        Ok((out, more))
    }

    /// Fetches the next page of every source that has run out.
    async fn refill(&self, state: &mut State) {
        for room in state.local.iter_mut().filter(|r| r.queued.is_empty() && !r.done) {
            match room.room.search(&self.query, PAGE, Some(room.offset)).await {
                Ok(page) => {
                    room.offset += page.events.len();
                    room.done = page.events.is_empty();
                    room.queued
                        .extend(page.events.into_iter().map(|(ts, id)| (u64::from(ts.0), id)));
                }
                Err(e) => {
                    warn!("searching {} on this device: {e}", room.room.room_id());
                    room.done = true;
                }
            }
        }
        if state.server.queued.is_empty() && !state.server.done() {
            self.fetch_server(state).await;
        }
    }

    async fn fetch_server(&self, state: &mut State) {
        // The server can't read encrypted rooms; the device covers those.
        let rooms: Vec<_> = state
            .local
            .iter()
            .filter(|r| !r.room.encryption_state().is_encrypted())
            .map(|r| r.room.room_id().to_owned())
            .collect();
        if rooms.is_empty() {
            state.server.next = Some(None);
            return;
        }
        let mut filter = RoomEventFilter::empty();
        filter.rooms = Some(rooms);
        filter.limit = Some(UInt::from(PAGE as u32));
        let mut context = EventContext::new();
        context.before_limit = UInt::MIN;
        context.after_limit = UInt::MIN;
        let mut criteria = Criteria::new(self.query.clone());
        criteria.filter = filter;
        criteria.order_by = Some(OrderBy::Recent);
        criteria.event_context = context;
        let mut categories = Categories::new();
        categories.room_events = Some(criteria);
        let mut request = SearchRequest::new(categories);
        request.next_batch = state.server.next.clone().flatten();

        let response = match self.client.send(request).await {
            Ok(response) => response,
            Err(e) => {
                // Not every server searches; what the device found still counts.
                warn!("server search unavailable: {e}");
                state.server.next = Some(None);
                return;
            }
        };
        let events = response.search_categories.room_events;
        for result in events.results {
            let Some(raw) = result.result else { continue };
            let raw: Raw<AnySyncTimelineEvent> = raw.cast_unchecked();
            let room_id = raw.get_field::<String>("room_id").ok().flatten();
            let Some(room) = room_id
                .and_then(|id| id.try_into().ok())
                .and_then(|id: matrix_sdk::ruma::OwnedRoomId| self.client.get_room(&id))
            else {
                continue;
            };
            if is_edit(&raw) {
                continue;
            }
            if let Some(m) = describe_message(&room, &raw).await {
                state.server.queued.push_back(m);
            }
        }
        // A page of only edits and other skipped events still moves on.
        state.server.next = Some(events.next_batch);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn query_syntax_is_taken_as_text() {
        assert_eq!(plain_terms("  release: \"v0.3\" (soon)? "), "release v0 3 soon");
        assert_eq!(plain_terms("don't-panic"), "don't panic");
        assert_eq!(plain_terms("+-*"), "");
    }
}
