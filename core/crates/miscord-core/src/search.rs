//! Message search, newest first, from two sources merged into one list.
//!
//! The device keeps an index of every message it has seen, encrypted ones
//! included, filled as messages arrive and by a background sweep through
//! recent history (see [`crate::Session::sync`]). The server can only
//! search rooms that aren't encrypted, but it goes back further than the
//! device has looked. Results seen in both are shown once.
//!
//! Filters narrow either source as far as it can (the index knows senders
//! and dates, the server senders and whether there's a file), and every
//! result is checked against all of them before it's shown.

use std::collections::{HashSet, VecDeque};

use matrix_sdk::ruma::api::client::filter::RoomEventFilter;
use matrix_sdk::ruma::api::client::search::search_events::v3::{
    Categories, Criteria, EventContext, OrderBy, Request as SearchRequest,
};
use matrix_sdk::ruma::events::relation::RelationType;
use matrix_sdk::ruma::events::AnySyncTimelineEvent;
use matrix_sdk::ruma::serde::Raw;
use matrix_sdk::ruma::{OwnedEventId, OwnedUserId, UInt};
use matrix_sdk::{Client, Room};
use serde_json::Value;
use tokio::sync::Mutex;
use tracing::warn;

use crate::notifications::{MessageNotification, describe_message};
use crate::session::Result;

/// Results asked of each source at a time.
const PAGE: usize = 20;

/// Something a message has, for `has:` filters.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Has {
    Image,
    Video,
    Audio,
    File,
    Link,
}

/// What results must match besides the words.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct SearchFilters {
    /// Sent by one of these (user IDs); anyone when empty.
    pub senders: Vec<String>,
    /// Has all of these.
    pub has: Vec<Has>,
    /// Sent at or after this, in milliseconds since the epoch.
    pub after: Option<u64>,
    /// Sent before this.
    pub before: Option<u64>,
}

impl SearchFilters {
    fn is_empty(&self) -> bool {
        self.senders.is_empty() && self.has.is_empty() && self.after.is_none() && self.before.is_none()
    }

    /// Whether `raw`, described as `m`, passes every filter.
    fn passes(&self, raw: &Raw<AnySyncTimelineEvent>, m: &MessageNotification) -> bool {
        if !self.senders.is_empty() && !self.senders.contains(&m.sender_id) {
            return false;
        }
        if self.after.is_some_and(|t| m.timestamp < t) || self.before.is_some_and(|t| m.timestamp >= t) {
            return false;
        }
        if self.has.is_empty() {
            return true;
        }
        let content: Value = raw.get_field("content").ok().flatten().unwrap_or(Value::Null);
        let msgtype = content.get("msgtype").and_then(Value::as_str).unwrap_or_default();
        // A gallery has what any of its items has.
        let items: Vec<&str> = if msgtype == crate::timeline::GALLERY_MSGTYPE {
            content
                .get("itemtypes")
                .and_then(Value::as_array)
                .into_iter()
                .flatten()
                .filter_map(|i| i.get("itemtype").and_then(Value::as_str))
                .collect()
        } else {
            vec![msgtype]
        };
        let any = |types: &[&str]| items.iter().any(|t| types.contains(t));
        self.has.iter().all(|has| match has {
            Has::Image => any(&["m.image"]),
            Has::Video => any(&["m.video"]),
            Has::Audio => any(&["m.audio"]),
            Has::File => any(&["m.file", "m.image", "m.video", "m.audio"]),
            Has::Link => m.body.contains("https://") || m.body.contains("http://"),
        })
    }
}

/// One room's results from the device's index.
struct LocalRoom {
    room: Room,
    offset: usize,
    /// Loaded, newest first. The index keeps dates to the second, so
    /// results are ordered by their own times once loaded.
    queued: VecDeque<MessageNotification>,
    done: bool,
}

/// Server pages fetched at most per refill when filters leave a page empty.
const MAX_EMPTY_SERVER_PAGES: usize = 5;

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
    /// The words, lowercased, without the index's query syntax.
    terms: Vec<String>,
    filters: SearchFilters,
    state: Mutex<State>,
}

/// The words of a query. The index's query language treats punctuation
/// specially; people type it as text.
fn words(query: &str) -> Vec<String> {
    query
        .split(|c: char| !(c.is_alphanumeric() || c == '\'' || c == '_'))
        .map(|w| w.trim_matches('\'').to_lowercase())
        .filter(|w| !w.is_empty())
        .collect()
}

/// `2026-11-28T19:30:00Z` for a time in milliseconds, as the index's dates
/// are written.
fn rfc3339(ms: u64) -> String {
    let secs = ms / 1000;
    let (days, rem) = (secs / 86_400, secs % 86_400);
    // Howard Hinnant's days-to-civil.
    let z = days as i64 + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let day = doy - (153 * mp + 2) / 5 + 1;
    let month = if mp < 10 { mp + 3 } else { mp - 9 };
    let year = yoe + era * 400 + i64::from(month <= 2);
    format!(
        "{year:04}-{month:02}-{day:02}T{:02}:{:02}:{:02}Z",
        rem / 3600,
        rem / 60 % 60,
        rem % 60
    )
}

/// An edit carries the new text again; the message it edits is the result.
fn is_edit(raw: &Raw<AnySyncTimelineEvent>) -> bool {
    raw.get_field::<Value>("content")
        .ok()
        .flatten()
        .and_then(|c| c.pointer("/m.relates_to/rel_type").and_then(Value::as_str).map(|t| t == "m.replace"))
        .unwrap_or(false)
}

/// The message an edit edits.
fn edited_message(raw: &Raw<AnySyncTimelineEvent>) -> Option<OwnedEventId> {
    let content: Value = raw.get_field("content").ok().flatten()?;
    content.pointer("/m.relates_to/event_id")?.as_str()?.try_into().ok()
}

/// The text an edit replaces the message's with.
fn new_text(edit: &Value) -> Option<String> {
    edit.pointer("/content/m.new_content/body").and_then(Value::as_str).map(|b| b.trim().to_owned())
}

/// The newest edit the server bundled with a message, if any.
fn bundled_edit(raw: &Raw<AnySyncTimelineEvent>) -> Option<String> {
    let unsigned: Value = raw.get_field("unsigned").ok().flatten()?;
    new_text(unsigned.pointer("/m.relations/m.replace")?)
}

impl Search {
    /// Searches `rooms` (joined ones; the others are left out) for `query`.
    pub fn new(client: &Client, query: &str, rooms: Vec<Room>, filters: SearchFilters) -> Self {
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
            terms: words(query),
            filters,
            state: Mutex::new(State {
                local,
                server: Server::default(),
                seen: HashSet::new(),
            }),
        }
    }

    /// The query for the device's index: every word, and the filters it
    /// knows.
    fn index_query(&self) -> String {
        let mut must: Vec<String> = self.terms.iter().map(|t| format!("+\"{t}\"")).collect();
        if !self.filters.senders.is_empty() {
            let any: Vec<_> = self.filters.senders.iter().map(|s| format!("sender:\"{s}\"")).collect();
            must.push(format!("+({})", any.join(" ")));
        }
        if self.filters.after.is_some() || self.filters.before.is_some() {
            let from = self.filters.after.map_or("*".to_owned(), rfc3339);
            let to = self.filters.before.map_or("*".to_owned(), rfc3339);
            must.push(format!("+date:[{from} TO {to}}}"));
        }
        if must.is_empty() {
            // Only `has:` filters: everything, checked one by one.
            return "*".to_owned();
        }
        must.join(" ")
    }

    /// The next results, newest first, and whether there are more after them.
    pub async fn next_page(&self) -> Result<(Vec<MessageNotification>, bool)> {
        let mut state = self.state.lock().await;
        let mut out = Vec::new();
        if self.terms.is_empty() && self.filters.is_empty() {
            return Ok((out, false));
        }
        let query = self.index_query();
        while out.len() < PAGE {
            self.refill(&mut state, &query).await;
            // Whichever source has the newest result left goes next.
            let local = state
                .local
                .iter()
                .enumerate()
                .filter_map(|(i, r)| r.queued.front().map(|m| (i, m.timestamp)))
                .max_by_key(|(_, ts)| *ts);
            let server = state.server.queued.front().map(|m| m.timestamp);
            let hit = match (local, server) {
                (None, None) => break,
                (Some((i, ts)), server) if server.is_none_or(|s| ts >= s) => state.local[i].queued.pop_front(),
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

    /// A result from the device's index, with its newest text, if it passes
    /// the filters. The index keeps an edited message as its newest edit;
    /// the result is the message itself.
    async fn load(&self, room: &Room, event_id: &OwnedEventId) -> Option<MessageNotification> {
        let event_id = match room.load_or_fetch_event(event_id, None).await {
            Ok(event) if is_edit(event.raw()) => edited_message(event.raw())?,
            Ok(_) => event_id.clone(),
            Err(e) => {
                warn!("search result {event_id} unavailable: {e}");
                return None;
            }
        };
        let event_id = &event_id;
        let (event, edits) = match room
            .load_or_fetch_event_with_relations(event_id, Some(vec![RelationType::Replacement]), None)
            .await
        {
            Ok(loaded) => loaded,
            Err(e) => {
                warn!("search result {event_id} unavailable: {e}");
                return None;
            }
        };
        if is_edit(event.raw()) {
            return None;
        }
        let mut m = describe_message(room, event.raw()).await?;
        // Only the sender's own edits count.
        let newest = edits
            .iter()
            .filter_map(|e| e.raw().deserialize_as::<Value>().ok())
            .filter(|e| e.get("sender").and_then(Value::as_str) == Some(m.sender_id.as_str()))
            .max_by_key(|e| e.get("origin_server_ts").and_then(Value::as_u64).unwrap_or(0));
        if let Some(text) = newest.as_ref().and_then(new_text).or_else(|| bundled_edit(event.raw())) {
            m.body = text;
        }
        self.filters.passes(event.raw(), &m).then_some(m)
    }

    /// Fetches the next page of every source that has run out.
    async fn refill(&self, state: &mut State, query: &str) {
        let State { local, server, seen } = state;
        for room in local.iter_mut() {
            // Until something passes the filters, or there's nothing left.
            while room.queued.is_empty() && !room.done {
                match room.room.search(query, PAGE, Some(room.offset)).await {
                    Ok(page) => {
                        room.offset += page.events.len();
                        room.done = page.events.is_empty();
                        let mut loaded = Vec::new();
                        for (_, event_id) in page.events {
                            if let Some(m) = self.load(&room.room, &event_id).await
                                && !m.event_id.as_ref().is_some_and(|id| seen.contains(id))
                            {
                                loaded.push(m);
                            }
                        }
                        loaded.sort_by_key(|m| std::cmp::Reverse(m.timestamp));
                        room.queued.extend(loaded);
                    }
                    Err(e) => {
                        warn!("searching {} on this device: {e}", room.room.room_id());
                        room.done = true;
                    }
                }
            }
        }
        for _ in 0..MAX_EMPTY_SERVER_PAGES {
            if !server.queued.is_empty() || server.done() {
                break;
            }
            self.fetch_server(local, server).await;
        }
    }

    async fn fetch_server(&self, local: &[LocalRoom], server: &mut Server) {
        // The server can't read encrypted rooms; the device covers those.
        // It needs words to look for, too.
        let rooms: Vec<_> = local
            .iter()
            .filter(|r| !r.room.encryption_state().is_encrypted())
            .map(|r| r.room.room_id().to_owned())
            .collect();
        if rooms.is_empty() || self.terms.is_empty() {
            server.next = Some(None);
            return;
        }
        let mut filter = RoomEventFilter::empty();
        filter.rooms = Some(rooms);
        filter.limit = Some(UInt::from(PAGE as u32));
        if !self.filters.senders.is_empty() {
            filter.senders = Some(
                self.filters.senders.iter().filter_map(|s| OwnedUserId::try_from(s.as_str()).ok()).collect(),
            );
        }
        if !self.filters.has.is_empty() && !self.filters.has.contains(&Has::Link) {
            filter.url_filter = Some(matrix_sdk::ruma::api::client::filter::UrlFilter::EventsWithUrl);
        }
        let mut context = EventContext::new();
        context.before_limit = UInt::MIN;
        context.after_limit = UInt::MIN;
        let mut criteria = Criteria::new(self.terms.join(" "));
        criteria.filter = filter;
        criteria.order_by = Some(OrderBy::Recent);
        criteria.event_context = context;
        let mut categories = Categories::new();
        categories.room_events = Some(criteria);
        let mut request = SearchRequest::new(categories);
        request.next_batch = server.next.clone().flatten();

        let response = match self.client.send(request).await {
            Ok(response) => response,
            Err(e) => {
                // Not every server searches; what the device found still counts.
                warn!("server search unavailable: {e}");
                server.next = Some(None);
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
            if let Some(mut m) = describe_message(&room, &raw).await {
                if let Some(text) = bundled_edit(&raw) {
                    m.body = text;
                }
                if self.filters.passes(&raw, &m) {
                    server.queued.push_back(m);
                }
            }
        }
        // A page of only edits and other skipped events still moves on.
        server.next = Some(events.next_batch);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn query_syntax_is_taken_as_text() {
        assert_eq!(words("  Release: \"v0.3\" (soon)? "), ["release", "v0", "3", "soon"]);
        assert_eq!(words("don't-panic 'quoted'"), ["don't", "panic", "quoted"]);
        assert!(words("+-*").is_empty());
    }

    #[test]
    fn dates_are_written_as_the_index_reads_them() {
        assert_eq!(rfc3339(0), "1970-01-01T00:00:00Z");
        assert_eq!(rfc3339(951_782_400_000), "2000-02-29T00:00:00Z");
        assert_eq!(rfc3339(1_795_894_245_123), "2026-11-28T19:30:45Z");
    }

    #[test]
    fn filters_check_what_a_message_has() {
        let raw = |content: &str| -> Raw<AnySyncTimelineEvent> {
            Raw::from_json_string(format!(r#"{{"type":"m.room.message","content":{content}}}"#)).unwrap()
        };
        let m = |body: &str| MessageNotification {
            room_id: "!r:x".into(),
            event_id: Some("$e".into()),
            sender_id: "@a:x".into(),
            sender_name: "a".into(),
            sender_avatar: None,
            room_name: None,
            is_direct: false,
            body: body.into(),
            highlight: false,
            invite: false,
            timestamp: 1000,
            thread_root: None,
            server_name: None,
            conversation_avatar: None,
            silent: false,
            cadence: Default::default(),
            talking: false,
            active_elsewhere_ms: None,
            vip: false,
            join_request: false,
        };
        let image = raw(r#"{"msgtype":"m.image","body":"cat.png"}"#);
        let text = raw(r#"{"msgtype":"m.text","body":"see https://example.org"}"#);
        let has = |has: Vec<Has>| SearchFilters { has, ..Default::default() };
        assert!(has(vec![Has::Image]).passes(&image, &m("cat.png")));
        assert!(has(vec![Has::File]).passes(&image, &m("cat.png")));
        assert!(!has(vec![Has::Image]).passes(&text, &m("see https://example.org")));
        assert!(has(vec![Has::Link]).passes(&text, &m("see https://example.org")));
        let from = SearchFilters { senders: vec!["@b:x".into()], ..Default::default() };
        assert!(!from.passes(&text, &m("hi")));
        let window = SearchFilters { after: Some(1000), before: Some(2000), ..Default::default() };
        assert!(window.passes(&text, &m("hi")));
        let later = SearchFilters { after: Some(1001), ..Default::default() };
        assert!(!later.passes(&text, &m("hi")));
    }
}
