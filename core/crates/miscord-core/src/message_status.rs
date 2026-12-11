//! Our status on our messages, as it was when we wrote them: the emoji and
//! text of our profile's status ([`crate::profiles::Status`]) copied into
//! each message's content as `com.miscord.status`, inside the encryption in
//! encrypted rooms. Other apps ignore it. Off until turned on in the
//! settings, which our devices share (`com.miscord.message_status` in the
//! account data): a status changes, a message keeps the one it had. Edits
//! leave it as it was: readers take it from the message as first sent.

use std::sync::Mutex;
use std::time::{Duration, Instant};

use matrix_sdk::Client;
use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::profiles::Status;

/// The field in a message's content.
pub const FIELD: &str = "com.miscord.status";
/// The account data that turns it on: `{"enabled": true}`.
pub const SETTING: &str = "com.miscord.message_status";

/// Longest text kept, on sending and on reading: a status line, not a post.
const TEXT_MAX: usize = 128;
/// An emoji with its modifiers and joiners, or a shortcode.
const EMOJI_MAX: usize = 64;

/// How long our profile's status is taken as known, before it's asked for
/// again: set on another device, it shows on messages from here soon after.
const FRESH: Duration = Duration::from_secs(60);
/// How long a send waits for our profile; past it, the message goes as we
/// last knew the status.
const ASK_FOR: Duration = Duration::from_secs(2);

/// A status as a message carries it.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct MessageStatus {
    #[serde(default)]
    pub emoji: String,
    #[serde(default)]
    pub text: String,
}

fn cut(text: &str, max: usize) -> String {
    let text = text.trim();
    match text.char_indices().nth(max) {
        Some((end, _)) => text[..end].trim_end().to_owned(),
        None => text.to_owned(),
    }
}

impl MessageStatus {
    fn tidy(emoji: &str, text: &str) -> Option<Self> {
        let status = Self { emoji: cut(emoji, EMOJI_MAX), text: cut(text, TEXT_MAX) };
        (!status.emoji.is_empty() || !status.text.is_empty()).then_some(status)
    }

    /// The status `content` (a message's) carries, if any.
    pub fn of(content: &Value) -> Option<Self> {
        let field = content.get(FIELD)?;
        let text = |key: &str| field.get(key).and_then(Value::as_str).unwrap_or_default();
        Self::tidy(text("emoji"), text("text"))
    }

    /// What goes in a message for `status`, unless its time is up at `now_ms`.
    pub fn stamp(status: &Status, now_ms: u64) -> Option<Value> {
        if status.expires_ts.is_some_and(|t| t <= now_ms) {
            return None;
        }
        serde_json::to_value(Self::tidy(&status.emoji, &status.text)?).ok()
    }
}

/// Whether we put our status on our messages.
pub async fn enabled(client: &Client) -> bool {
    match client.account().account_data_raw(GlobalAccountDataEventType::from(SETTING)).await {
        Ok(Some(raw)) => serde_json::from_str::<Value>(raw.json().get()).is_ok_and(|v| v["enabled"] == true),
        _ => false,
    }
}

fn now_ms() -> u64 {
    matrix_sdk::ruma::MilliSecondsSinceUnixEpoch::now().get().into()
}

/// Our profile as last seen, for stamping messages without asking the
/// homeserver for it on each one: our status, and whether we show our time
/// zone (which puts [`crate::message_time`]'s local time on them).
#[derive(Debug, Default)]
pub struct OwnStatus {
    known: Mutex<Option<(Option<Status>, Instant)>>,
    shares_zone: Mutex<Option<(bool, Instant)>>,
}

fn fresh<T: Clone>(known: &Mutex<Option<(T, Instant)>>) -> Option<T> {
    known.lock().unwrap().as_ref().filter(|(_, at)| at.elapsed() < FRESH).map(|(v, _)| v.clone())
}

fn last<T: Clone>(known: &Mutex<Option<(T, Instant)>>) -> Option<T> {
    known.lock().unwrap().as_ref().map(|(v, _)| v.clone())
}

impl OwnStatus {
    /// We've just set it, here.
    pub fn set(&self, status: Option<Status>) {
        *self.known.lock().unwrap() = Some((status, Instant::now()));
    }

    /// We've just started or stopped showing our time zone, here.
    pub fn set_shares_zone(&self, shares: bool) {
        *self.shares_zone.lock().unwrap() = Some((shares, Instant::now()));
    }

    /// Asks for our profile, briefly; what's known stays if it doesn't come.
    async fn refresh(&self, client: &Client) {
        let Some(me) = client.user_id().map(ToOwned::to_owned) else { return };
        if let Ok(Ok(card)) = tokio::time::timeout(ASK_FOR, crate::profiles::fetch(client, &me)).await {
            self.set(card.status);
            self.set_shares_zone(card.time_zone.is_some());
        }
    }

    /// What our next message carries: our status, if that's turned on and
    /// we have one.
    pub async fn stamp(&self, client: &Client) -> Option<Value> {
        if !enabled(client).await {
            return None;
        }
        let status = match fresh(&self.known) {
            Some(status) => status,
            None => {
                self.refresh(client).await;
                last(&self.known).flatten()
            }
        };
        MessageStatus::stamp(&status?, now_ms())
    }

    /// Our local time for our next message, while we show our time zone.
    pub async fn local_time(&self, client: &Client) -> Option<Value> {
        let shares = match fresh(&self.shares_zone) {
            Some(shares) => shares,
            None => {
                self.refresh(client).await;
                last(&self.shares_zone).unwrap_or(false)
            }
        };
        crate::message_time::LocalTime::here().filter(|_| shares)?.stamp()
    }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    fn status(emoji: &str, text: &str, expires_ts: Option<u64>) -> Status {
        Status { emoji: emoji.into(), text: text.into(), expires_ts }
    }

    #[test]
    fn a_stamp_is_the_status_without_its_expiry() {
        let stamp = MessageStatus::stamp(&status("🎮", " raiding ", Some(2000)), 1000).unwrap();
        assert_eq!(stamp, json!({ "emoji": "🎮", "text": "raiding" }));
        assert_eq!(MessageStatus::of(&json!({ FIELD: stamp })), Some(MessageStatus { emoji: "🎮".into(), text: "raiding".into() }));
    }

    #[test]
    fn a_status_past_its_time_or_empty_goes_on_nothing() {
        assert_eq!(MessageStatus::stamp(&status("🌴", "away", Some(1000)), 1000), None);
        assert_eq!(MessageStatus::stamp(&status(" ", "", None), 1000), None);
    }

    #[test]
    fn what_a_message_carries_is_read_carefully() {
        assert_eq!(MessageStatus::of(&json!({ "body": "hi" })), None);
        assert_eq!(MessageStatus::of(&json!({ FIELD: "busy" })), None);
        assert_eq!(MessageStatus::of(&json!({ FIELD: { "emoji": 5, "text": "" } })), None);
        let long = "a".repeat(500);
        let read = MessageStatus::of(&json!({ FIELD: { "text": long } })).unwrap();
        assert_eq!((read.emoji.as_str(), read.text.chars().count()), ("", TEXT_MAX));
    }
}
