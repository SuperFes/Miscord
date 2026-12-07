//! Private notes about people, as Discord's "Note (only visible to you)":
//! one per user, in our own account data (`com.miscord.notes`), so every
//! device of ours has them and nobody else does.

use std::collections::BTreeMap;

use matrix_sdk::Client;
use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use serde::{Deserialize, Serialize};

use crate::session::Result;

pub const EVENT_TYPE: &str = "com.miscord.notes";

/// The longest note kept, in characters, as Discord's 256.
pub const NOTE_MAX: usize = 256;

#[derive(Debug, Default, Serialize, Deserialize)]
struct Content {
    #[serde(default)]
    notes: BTreeMap<String, String>,
}

/// Every note, as the homeserver has them, or as last synced when it
/// can't be asked.
async fn all(client: &Client) -> Content {
    let kind = GlobalAccountDataEventType::from(EVENT_TYPE);
    let raw = match client.account().fetch_account_data(kind.clone()).await {
        Ok(raw) => raw,
        Err(_) => client.account().account_data_raw(kind).await.ok().flatten(),
    };
    raw.and_then(|r| serde_json::from_str(r.json().get()).ok()).unwrap_or_default()
}

/// Any account data of ours of type `kind`, as the homeserver has it, or
/// as last synced when it can't be asked; `Null` when there's none.
pub async fn account_json(client: &Client, kind: &str) -> serde_json::Value {
    let kind = GlobalAccountDataEventType::from(kind);
    let raw = match client.account().fetch_account_data(kind.clone()).await {
        Ok(raw) => raw,
        Err(_) => client.account().account_data_raw(kind).await.ok().flatten(),
    };
    raw.and_then(|r| serde_json::from_str(r.json().get()).ok()).unwrap_or_default()
}

/// Our note about `user_id`, if any.
pub async fn note(client: &Client, user_id: &str) -> Option<String> {
    all(client).await.notes.remove(user_id)
}

/// Keeps `text` as our note about `user_id`; blank removes it.
pub async fn set_note(client: &Client, user_id: &str, text: &str) -> Result<()> {
    let mut content = all(client).await;
    let text: String = text.trim().chars().take(NOTE_MAX).collect();
    if text.is_empty() {
        if content.notes.remove(user_id).is_none() {
            return Ok(());
        }
    } else {
        content.notes.insert(user_id.to_owned(), text);
    }
    let raw = matrix_sdk::ruma::serde::Raw::new(&content)?.cast_unchecked();
    client.account().set_account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE), raw).await?;
    Ok(())
}
