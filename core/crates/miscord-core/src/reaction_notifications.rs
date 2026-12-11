//! Notifications for reactions to our messages, for those who turn them on.
//!
//! Push rules can't ask whose message a reaction is to (MSC3664's
//! `related_event_match` would, but it isn't in the spec, and the default
//! `.m.rule.reaction` keeps reactions quiet), so the homeserver can't be
//! told. Instead each reaction that comes in by sync is looked at here: one
//! from someone else on a message of ours notifies, in the conversations
//! the setting covers and not in a muted one. It works while Miscord
//! syncs: open, in the background on desktop, and in Android's checks.

use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use matrix_sdk::ruma::{OwnedEventId, UserId};
use matrix_sdk::{Client, Room};
use miscord_model::spaces::NotifyLevel;
use serde::Deserialize;

use crate::notifications::MessageNotification;

/// `{"where": "off" | "direct" | "everywhere"}`, written by the app.
pub const SETTING: &str = "com.miscord.reaction_notifications";

#[derive(Debug, Default, Clone, Copy, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Where {
    #[default]
    Off,
    /// In direct messages only.
    Direct,
    Everywhere,
}

#[derive(Deserialize)]
struct Setting {
    #[serde(rename = "where", default)]
    place: Where,
}

/// Where reactions to our messages notify; off unless chosen.
pub async fn wanted(client: &Client) -> Where {
    let raw = client
        .account()
        .account_data_raw(GlobalAccountDataEventType::from(SETTING))
        .await
        .ok()
        .flatten();
    raw.and_then(|r| serde_json::from_str::<Setting>(r.json().get()).ok())
        .map(|s| s.place)
        .unwrap_or_default()
}

/// What a reaction is called in its notification: the emoji itself, or a
/// custom one's shortcode.
fn shown_key(key: &str, shortcode: Option<&str>) -> String {
    if !key.starts_with("mxc://") {
        return key.to_owned();
    }
    match shortcode.map(|s| s.trim_matches(':')).filter(|s| !s.is_empty()) {
        Some(code) => format!(":{code}:"),
        None => "a custom emoji".to_owned(),
    }
}

/// The notification's line: "Reacted 🔥 to: the message".
fn body(key: &str, shortcode: Option<&str>, message: Option<&str>) -> String {
    let what = shown_key(key, shortcode);
    match message.filter(|m| !m.is_empty()) {
        Some(message) => format!("Reacted {what} to: {message}"),
        None => format!("Reacted {what} to your message"),
    }
}

/// A notification for `reactor`'s reaction (`key`) to `target`, when
/// `target` is our message and the setting covers `room`.
pub async fn describe(
    client: &Client,
    room: &Room,
    reactor: &UserId,
    key: &str,
    shortcode: Option<&str>,
    target: OwnedEventId,
    timestamp: u64,
) -> Option<MessageNotification> {
    let me = client.user_id()?;
    if reactor == me {
        return None;
    }
    let place = wanted(client).await;
    let direct = room.is_direct().await.unwrap_or(false);
    match place {
        Where::Off => return None,
        Where::Direct if !direct => return None,
        _ => {}
    }
    let settings = client.notification_settings().await;
    if crate::notifications::room_level(&settings, room).await == NotifyLevel::Mute {
        return None;
    }
    let original = room.load_or_fetch_event(&target, None).await.ok()?;
    let raw = original.raw().clone();
    if raw.get_field::<String>("sender").ok().flatten().as_deref() != Some(me.as_str()) {
        return None;
    }
    let event = raw.deserialize().ok();
    let message = event
        .as_ref()
        .and_then(|e| crate::notifications::raw_body(&raw, e))
        .map(|b| crate::notifications::truncate(&b.render("You")));
    let mut n = crate::notifications::notification_for(room, reactor, Some(target.to_string()), timestamp, String::new())
        .await;
    n.body = body(key, shortcode, message.as_deref());
    Some(n)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn says_what_they_reacted_and_to_what() {
        assert_eq!(body("🔥", None, Some("ship it")), "Reacted 🔥 to: ship it");
        assert_eq!(body("mxc://x/y", Some(":party_parrot:"), None), "Reacted :party_parrot: to your message");
        assert_eq!(body("mxc://x/y", None, Some("")), "Reacted a custom emoji to your message");
    }

    #[test]
    fn the_setting_is_off_unless_chosen() {
        let read = |json: &str| serde_json::from_str::<Setting>(json).map(|s| s.place).unwrap_or_default();
        assert_eq!(read("{}"), Where::Off);
        assert_eq!(read(r#"{"where":"direct"}"#), Where::Direct);
        assert_eq!(read(r#"{"where":"everywhere"}"#), Where::Everywhere);
        assert_eq!(read(r#"{"where":"sometimes"}"#), Where::Off);
    }
}
