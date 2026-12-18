//! Docs channels: pages in Markdown kept in the room, for rules, guides
//! and FAQs, edited by whoever may change the room's state (moderators,
//! by default) and read by everyone in it.
//!
//! Each page is a [`PAGE`] state event keyed by the page's ID:
//! `{"title", "body", "order"}`, emptied when it's deleted. State, so it's
//! one fetch to read them all and the latest is always what's there, but
//! state isn't end-to-end encrypted: like a channel's name and topic, the
//! homeserver can read it. No MSC has pages.
//!
//! The channel is marked a docs channel on the server's link to it
//! ([`crate::servers::DOCS_FIELD`]), as sliding sync brings none of our
//! state.

use matrix_sdk::Room;
use matrix_sdk::ruma::events::StateEventType;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// A page: its state key is its ID.
pub const PAGE: &str = "com.miscord.doc_page";

pub const MAX_TITLE_CHARS: usize = 100;

/// Well under a state event's 64 KiB, with room for its envelope.
pub const MAX_BODY_BYTES: usize = 48 * 1024;

/// The most pages a channel has.
pub const MAX_PAGES: usize = 100;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Page {
    pub id: String,
    pub title: String,
    /// Markdown.
    pub body: String,
    /// Where it's listed, lowest first; ties by title.
    pub order: i64,
    /// Who saved it last, and when (ms since the epoch).
    pub edited_by: String,
    pub edited_at_ms: u64,
}

/// The page in a raw state event, if it is one and isn't deleted.
fn page_of(event: &Value) -> Option<Page> {
    if event["type"] != PAGE {
        return None;
    }
    let content = &event["content"];
    let title: String = content["title"]
        .as_str()?
        .trim()
        .chars()
        .take(MAX_TITLE_CHARS)
        .collect();
    if title.is_empty() {
        return None;
    }
    Some(Page {
        id: event["state_key"].as_str()?.to_owned(),
        title,
        body: content["body"].as_str().unwrap_or_default().to_owned(),
        order: content["order"].as_i64().unwrap_or(0),
        edited_by: event["sender"].as_str().unwrap_or_default().to_owned(),
        edited_at_ms: event["origin_server_ts"].as_u64().unwrap_or(0),
    })
}

/// The pages among a room's state events, in their order.
pub fn pages_of(events: &[Value]) -> Vec<Page> {
    let mut pages: Vec<Page> = events.iter().filter_map(page_of).collect();
    pages.sort_by(|a, b| {
        a.order
            .cmp(&b.order)
            .then_with(|| a.title.to_lowercase().cmp(&b.title.to_lowercase()))
    });
    pages
}

/// A new page's ID: its title as a slug, made unique among `taken`.
pub fn new_id(title: &str, taken: &[&str]) -> String {
    let mut slug = String::new();
    for ch in title.to_lowercase().chars() {
        if ch.is_alphanumeric() {
            slug.push(ch);
        } else if !slug.is_empty() && !slug.ends_with('-') {
            slug.push('-');
        }
    }
    let slug: String = slug.trim_end_matches('-').chars().take(40).collect();
    let base = if slug.is_empty() { "page".to_owned() } else { slug };
    let mut id = base.clone();
    let mut n = 2;
    while taken.contains(&id.as_str()) {
        id = format!("{base}-{n}");
        n += 1;
    }
    id
}

/// A page's content, checked.
pub fn content(title: &str, body: &str, order: i64) -> Result<Value> {
    let title = title.trim();
    if title.is_empty() {
        return Err(Error::Invalid("A page needs a title.".into()));
    }
    if body.len() > MAX_BODY_BYTES {
        return Err(Error::Invalid("That page is too long.".into()));
    }
    let title: String = title.chars().take(MAX_TITLE_CHARS).collect();
    Ok(json!({ "title": title, "body": body, "order": order }))
}

/// `room`'s pages, asked of the homeserver: sliding sync doesn't bring them.
pub async fn pages(room: &Room) -> Result<Vec<Page>> {
    use matrix_sdk::ruma::api::client::state::get_state_events;
    let response = room
        .client()
        .send(get_state_events::v3::Request::new(room.room_id().to_owned()))
        .await?;
    let events: Vec<Value> = response
        .room_state
        .iter()
        .filter_map(|e| serde_json::from_str::<Value>(e.json().get()).ok())
        .collect();
    Ok(pages_of(&events))
}

/// Whether we may write `room`'s pages.
pub async fn may_edit(room: &Room) -> bool {
    let Ok(levels) = room.power_levels().await else {
        return false;
    };
    levels.user_can_send_state(room.own_user_id(), StateEventType::from(PAGE))
}

/// Saves a page: `id` is a page's to change it, or `None` for a new one,
/// put last. Returns its ID.
pub async fn save(room: &Room, id: Option<&str>, title: &str, body: &str) -> Result<String> {
    if !may_edit(room).await {
        return Err(Error::Invalid("You can't edit this channel's pages.".into()));
    }
    let existing = pages(room).await?;
    let (id, order) = match id {
        Some(id) => {
            let page = existing.iter().find(|p| p.id == id);
            (id.to_owned(), page.map_or(0, |p| p.order))
        }
        None => {
            if existing.len() >= MAX_PAGES {
                return Err(Error::Invalid(format!("A channel has at most {MAX_PAGES} pages.")));
            }
            let taken: Vec<&str> = existing.iter().map(|p| p.id.as_str()).collect();
            (
                new_id(title, &taken),
                existing.iter().map(|p| p.order).max().map_or(0, |o| o + 1),
            )
        }
    };
    let content = content(title, body, order)?;
    room.send_state_event_raw(PAGE, &id, content).await?;
    Ok(id)
}

/// Deletes a page: its state emptied, as state can't be taken away.
pub async fn delete(room: &Room, id: &str) -> Result<()> {
    room.send_state_event_raw(PAGE, id, json!({})).await?;
    Ok(())
}

/// Puts the pages in the order of `ids`; others keep theirs after them.
pub async fn reorder(room: &Room, ids: &[String]) -> Result<()> {
    let existing = pages(room).await?;
    for (n, id) in ids.iter().enumerate() {
        let Some(page) = existing.iter().find(|p| &p.id == id) else {
            continue;
        };
        if page.order != n as i64 {
            room.send_state_event_raw(PAGE, id, content(&page.title, &page.body, n as i64)?)
                .await?;
        }
    }
    Ok(())
}

/// The room a raw sync event changes the pages of, if it does.
pub fn changed(room_id: &str, json: &str) -> Option<String> {
    if !json.contains(PAGE) {
        return None;
    }
    let event: Value = serde_json::from_str(json).ok()?;
    (event["type"] == PAGE && event.get("state_key").is_some()).then(|| room_id.to_owned())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn event(key: &str, content: Value) -> Value {
        json!({"type": PAGE, "state_key": key, "sender": "@mod:x", "origin_server_ts": 5, "content": content})
    }

    #[test]
    fn pages_come_in_order_and_deleted_ones_go() {
        let events = [
            event("faq", json!({"title": "FAQ", "body": "Ask away", "order": 1})),
            event("rules", json!({"title": " Rules ", "body": "Be kind", "order": 0})),
            event("old", json!({})),
            event("about", json!({"title": "About", "body": "", "order": 1})),
            json!({"type": "m.room.name", "state_key": "", "content": {"name": "docs"}}),
        ];
        let pages = pages_of(&events);
        assert_eq!(
            pages.iter().map(|p| p.id.as_str()).collect::<Vec<_>>(),
            ["rules", "about", "faq"]
        );
        assert_eq!(pages[0].title, "Rules");
        assert_eq!(pages[0].edited_by, "@mod:x");
    }

    #[test]
    fn new_pages_get_slugs_of_their_titles() {
        assert_eq!(new_id("Server Rules!", &[]), "server-rules");
        assert_eq!(new_id("Server rules", &["server-rules"]), "server-rules-2");
        assert_eq!(new_id("???", &[]), "page");
        assert_eq!(new_id("Café FAQ", &[]), "café-faq");
    }

    #[test]
    fn a_page_needs_a_title_and_fits_in_state() {
        assert!(content(" ", "x", 0).is_err());
        assert!(content("t", &"x".repeat(MAX_BODY_BYTES + 1), 0).is_err());
        assert_eq!(
            content(" Rules ", "Be kind", 2).unwrap(),
            json!({"title": "Rules", "body": "Be kind", "order": 2})
        );
        assert_eq!(
            changed("!r", &event("faq", json!({})).to_string()).as_deref(),
            Some("!r")
        );
        assert_eq!(changed("!r", r#"{"type":"m.room.message"}"#), None);
    }
}
