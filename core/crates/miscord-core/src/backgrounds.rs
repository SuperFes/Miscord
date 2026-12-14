//! Channel backgrounds: a picture behind a channel's messages, set by the
//! server's admins for everyone (a state event in the channel), or by
//! someone for themselves on any channel or DM (the room's account data),
//! which goes over the server's. Neither has a spec event, so both are
//! Miscord's. The picture is stored cropped and turned but not toned: its
//! toning goes beside it, applied as it's shown, so a dim can follow light
//! and dark mode and the toning can change without a new picture.

use matrix_sdk::Room;
use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState;
use matrix_sdk::ruma::events::StateEventType;
use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::session::{Error, Result};

/// The event type, for the state event and the room account data alike.
pub const EVENT: &str = "com.miscord.room.background";

/// A background: its picture and how it's toned.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Background {
    /// `mxc://`.
    pub url: String,
    /// The app's toning: brightness, contrast and the rest, each -1 or 0
    /// to 1; kept as it comes, the app reads what it knows of it.
    #[serde(default, skip_serializing_if = "Value::is_null")]
    pub tone: Value,
}

impl Background {
    /// From an event's content: none when it's empty, as clearing one
    /// leaves it, or its picture isn't an `mxc://`.
    fn from_content(content: Value) -> Option<Background> {
        let background: Background = serde_json::from_value(content).ok()?;
        background.url.starts_with("mxc://").then_some(background)
    }
}

/// `room`'s backgrounds: our own, and the server's; which is shown is the
/// app's to say (our own goes over the server's, unless only ours are
/// shown, or none).
pub async fn of(room: &Room) -> (Option<Background>, Option<Background>) {
    let own = room
        .account_data(EVENT.into())
        .await
        .ok()
        .flatten()
        .and_then(|raw| raw.get_field::<Value>("content").ok().flatten())
        .and_then(Background::from_content);
    let server = async {
        let raw = room.get_state_event(StateEventType::from(EVENT), "").await.ok()??;
        let json = match raw {
            RawAnySyncOrStrippedState::Sync(raw) => raw.json().get().to_owned(),
            RawAnySyncOrStrippedState::Stripped(raw) => raw.json().get().to_owned(),
        };
        let mut json: Value = serde_json::from_str(&json).ok()?;
        Background::from_content(json["content"].take())
    }
    .await;
    (own, server)
}

/// Sets `room`'s background for everyone (a state event, which takes the
/// power to change the room's settings) or for ourselves; `None` clears it.
pub async fn set(room: &Room, everyone: bool, background: Option<Background>) -> Result<()> {
    if let Some(b) = &background
        && !b.url.starts_with("mxc://")
    {
        return Err(Error::Invalid(format!("{} isn't a picture on Matrix", b.url)));
    }
    let content = match background {
        Some(b) => serde_json::to_value(b)?,
        None => serde_json::json!({}),
    };
    if everyone {
        room.send_state_event_raw(EVENT, "", content).await?;
    } else {
        let raw = matrix_sdk::ruma::serde::Raw::new(&content)?.cast_unchecked();
        room.set_account_data_raw(EVENT.into(), raw).await?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_pictures_on_matrix_are_backgrounds() {
        let found =
            Background::from_content(serde_json::json!({ "url": "mxc://a/b", "tone": { "dim": 0.4 } })).unwrap();
        assert_eq!(found.tone["dim"], 0.4);
        assert!(Background::from_content(serde_json::json!({})).is_none(), "cleared");
        assert!(Background::from_content(serde_json::json!({ "url": "https://example.org/x.png" })).is_none());
        let plain = serde_json::to_value(Background {
            url: "mxc://a/b".into(),
            tone: Value::Null,
        })
        .unwrap();
        assert!(plain.get("tone").is_none());
    }
}
