//! Carrying on where we left off, on another device: what's left in a
//! message box, and where we were reading in each room, follow us from one
//! device to the next, as Slack's and Discord's drafts do.
//!
//! Both live in our account data (`com.miscord.drafts`,
//! `com.miscord.reading`), sealed with the key of our private settings
//! ([`crate::user_tags`]): a draft is a message not yet sent, and the
//! homeserver's admin can read account data. One event holds each kind, by
//! the app's key (a room ID, or `room/thread/root` for a thread's); each
//! with when it was written, so the newest wins, and a sent draft or a room
//! read to the end is kept as such for a while, so an older copy elsewhere
//! doesn't come back.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::session::Result;
use crate::user_tags::{Private, TagKeys};

pub const EVENT_TYPE: &str = "com.miscord.drafts";
/// Where we were reading.
pub const READING_TYPE: &str = "com.miscord.reading";

/// The most drafts kept: the oldest go first.
const MOST: usize = 50;
/// The longest draft kept, in characters.
const LONGEST: usize = 4000;
/// How big they may get together, sealed, so the account data stays small.
const MOST_BYTES: usize = 48_000;
/// How long an emptied draft is remembered as emptied.
const EMPTIED_FOR_MS: u64 = 14 * 24 * 3_600_000;

/// A mention picked in the box: its text there and where it points.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Mention {
    pub text: String,
    pub href: String,
}

/// One box's draft; empty once it's sent or cleared.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Draft {
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub text: String,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub mentions: Vec<Mention>,
    /// When it was written (ms).
    pub ts: u64,
}

pub type Drafts = BTreeMap<String, Draft>;

/// Where we were reading in a room: the message at the bottom of the view,
/// so far above the bottom; none when we were at the newest.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Reading {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub event_id: Option<String>,
    #[serde(default)]
    pub from_bottom: f64,
    /// When we got there (ms).
    pub ts: u64,
}

/// Something kept by key, newest first.
pub trait Stamped: Serialize {
    fn ts(&self) -> u64;
    /// Says it's gone (sent, or read to the end): kept only a while.
    fn gone(&self) -> bool;
    /// Made to fit.
    fn tidy(&mut self) {}
}

impl Stamped for Draft {
    fn ts(&self) -> u64 {
        self.ts
    }

    fn gone(&self) -> bool {
        self.text.is_empty()
    }

    fn tidy(&mut self) {
        if self.text.chars().count() > LONGEST {
            self.text = self.text.chars().take(LONGEST).collect();
            // A mention cut off isn't one.
            let text = &self.text;
            self.mentions.retain(|m| text.contains(&m.text));
        }
        if self.text.trim().is_empty() {
            self.text.clear();
            self.mentions.clear();
        }
    }
}

impl Stamped for Reading {
    fn ts(&self) -> u64 {
        self.ts
    }

    fn gone(&self) -> bool {
        self.event_id.is_none()
    }

    fn tidy(&mut self) {
        if !self.from_bottom.is_finite() {
            self.from_bottom = 0.0;
        }
        if self
            .event_id
            .as_deref()
            .is_some_and(|id| !id.starts_with('$') || id.len() > 255)
        {
            self.event_id = None;
        }
    }
}

/// Puts `item` in as `key`'s unless what's there is newer, and tidies:
/// gone ones forgotten after a while, the oldest gone past [`MOST`] or
/// [`MOST_BYTES`]. Whether anything changed.
pub fn apply<T: Stamped>(all: &mut BTreeMap<String, T>, key: &str, mut item: T, now_ms: u64) -> bool {
    if all.get(key).is_some_and(|there| there.ts() >= item.ts()) {
        return false;
    }
    item.tidy();
    all.insert(key.to_owned(), item);
    all.retain(|_, d| !d.gone() || d.ts() + EMPTIED_FOR_MS > now_ms);
    while all.len() > MOST || serde_json::to_vec(&*all).map_or(0, |v| v.len()) > MOST_BYTES {
        let Some(oldest) = all.iter().min_by_key(|(_, d)| d.ts()).map(|(k, _)| k.clone()) else {
            break;
        };
        all.remove(&oldest);
    }
    true
}

async fn all<T: serde::de::DeserializeOwned>(
    keys: &TagKeys,
    client: &matrix_sdk::Client,
    event_type: &str,
) -> Option<BTreeMap<String, T>> {
    match keys.open_json(client, event_type).await {
        Private::Nothing => Some(BTreeMap::new()),
        // This device hasn't the key yet: it's asked for, and there's
        // nothing to read or to write over meanwhile.
        Private::Locked => None,
        Private::Open(value) => Some(serde_json::from_value(value).unwrap_or_default()),
    }
}

async fn put<T: Stamped + serde::de::DeserializeOwned>(
    keys: &TagKeys,
    client: &matrix_sdk::Client,
    event_type: &str,
    key: &str,
    item: T,
) -> Result<()> {
    let Some(mut items) = all::<T>(keys, client, event_type).await else {
        return Ok(());
    };
    if !apply(&mut items, key, item, crate::calls::now_ms()) {
        return Ok(());
    }
    keys.seal_json(client, event_type, &serde_json::to_value(&items).unwrap_or(Value::Null))
        .await
}

/// `key`'s draft from our other devices (or this one), if there is one.
pub async fn get(keys: &TagKeys, client: &matrix_sdk::Client, key: &str) -> Option<Draft> {
    all::<Draft>(keys, client, EVENT_TYPE).await?.remove(key)
}

/// Keeps `draft` as `key`'s for our other devices; an empty one says it's
/// gone (sent, or cleared).
pub async fn set(keys: &TagKeys, client: &matrix_sdk::Client, key: &str, draft: Draft) -> Result<()> {
    put(keys, client, EVENT_TYPE, key, draft).await
}

/// Where we were reading in `key`'s room, on whichever device was last.
pub async fn reading(keys: &TagKeys, client: &matrix_sdk::Client, key: &str) -> Option<Reading> {
    all::<Reading>(keys, client, READING_TYPE).await?.remove(key)
}

/// Keeps where we were reading in `key`'s room for our other devices.
pub async fn set_reading(keys: &TagKeys, client: &matrix_sdk::Client, key: &str, reading: Reading) -> Result<()> {
    put(keys, client, READING_TYPE, key, reading).await
}

#[cfg(test)]
mod tests {
    use super::*;

    fn draft(text: &str, ts: u64) -> Draft {
        Draft {
            text: text.into(),
            mentions: vec![],
            ts,
        }
    }

    #[test]
    fn the_newest_draft_wins_and_a_sent_one_stays_gone() {
        let mut all = Drafts::new();
        assert!(apply(&mut all, "!a", draft("hello", 10), 10));
        // Older, from a device that was off: it doesn't come back.
        assert!(!apply(&mut all, "!a", draft("hel", 5), 11));
        assert_eq!(all["!a"].text, "hello");
        // Sent on another device: emptied, and remembered as emptied.
        assert!(apply(&mut all, "!a", draft("  ", 20), 20));
        assert_eq!(all["!a"], draft("", 20));
        assert!(!apply(&mut all, "!a", draft("hello", 15), 21));
        // Forgotten after a while.
        apply(&mut all, "!b", draft("x", 30), 30 + EMPTIED_FOR_MS);
        assert!(!all.contains_key("!a"));
        assert_eq!(
            serde_json::to_value(draft("", 3)).unwrap(),
            serde_json::json!({ "ts": 3 })
        );
    }

    #[test]
    fn where_we_were_reading_is_kept_newest_first_and_read_to_the_end_goes() {
        let mut all = BTreeMap::new();
        let at = |id: Option<&str>, ts| Reading {
            event_id: id.map(Into::into),
            from_bottom: 12.5,
            ts,
        };
        assert!(apply(&mut all, "!a", at(Some("$e"), 10), 10));
        assert!(!apply(&mut all, "!a", at(Some("$old"), 9), 11));
        assert!(apply(&mut all, "!a", at(None, 20), 20));
        assert!(all["!a"].gone());
        // Not an event ID: as good as at the newest.
        apply(&mut all, "!b", at(Some("javascript:"), 30), 30);
        assert_eq!(all["!b"].event_id, None);
        apply(
            &mut all,
            "!c",
            Reading {
                event_id: Some("$x".into()),
                from_bottom: f64::NAN,
                ts: 40,
            },
            40,
        );
        assert_eq!(all["!c"].from_bottom, 0.0);
    }

    #[test]
    fn they_stay_small_the_oldest_going_first() {
        let mut all = Drafts::new();
        for i in 0..(MOST as u64 + 5) {
            apply(&mut all, &format!("!r{i}"), draft("hi", i + 1), i + 1);
        }
        assert_eq!(all.len(), MOST);
        assert!(!all.contains_key("!r0"), "the oldest went");
        let long = "é".repeat(LONGEST + 10);
        let mut big = Drafts::new();
        apply(
            &mut big,
            "!long",
            Draft {
                text: long,
                mentions: vec![Mention {
                    text: "é".into(),
                    href: "x".into(),
                }],
                ts: 1,
            },
            1,
        );
        assert_eq!(big["!long"].text.chars().count(), LONGEST);
        assert_eq!(big["!long"].mentions.len(), 1);
        for i in 0..40u64 {
            apply(&mut big, &format!("!b{i}"), draft(&"w".repeat(LONGEST), i + 2), i + 2);
        }
        assert!(serde_json::to_vec(&big).unwrap().len() <= MOST_BYTES);
        assert!(big.contains_key("!b39"), "the newest stay");
    }
}
