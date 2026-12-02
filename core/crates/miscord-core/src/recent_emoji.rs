//! The emoji we use most, for the picker's "Frequently Used" and the quick
//! reactions on a message, as Discord's. Kept in Element's own account data
//! (`io.element.recent_emoji`), which Cinny reads too, so the same emoji
//! come first in every client we sign in to.
//!
//! The content is `{"recent_emoji": [[emoji, uses], …]}`, the last used
//! first. Custom emoji are kept by their `mxc://` URI; clients that only
//! know Unicode's skip what they can't look up.

use matrix_sdk::Client;
use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use serde::{Deserialize, Serialize};
use tokio::sync::Mutex;

use crate::session::Result;

pub const EVENT_TYPE: &str = "io.element.recent_emoji";

/// How many are kept, as Element's: more than are shown, so a favourite not
/// used for a while still ranks by its count.
pub const KEPT: usize = 100;

#[derive(Debug, Default, Serialize, Deserialize)]
struct Content {
    #[serde(default)]
    recent_emoji: Vec<(String, u64)>,
}

/// Picks are written one at a time, so two in a row both count.
static WRITING: Mutex<()> = Mutex::const_new(());

async fn stored(client: &Client, fresh: bool) -> Content {
    let kind = GlobalAccountDataEventType::from(EVENT_TYPE);
    let raw = match fresh {
        true => match client.account().fetch_account_data(kind.clone()).await {
            Ok(raw) => raw,
            Err(_) => client.account().account_data_raw(kind).await.ok().flatten(),
        },
        false => client.account().account_data_raw(kind).await.ok().flatten(),
    };
    // Entries another client wrote oddly are dropped, not the whole list.
    let Some(value) = raw.and_then(|r| serde_json::from_str::<serde_json::Value>(r.json().get()).ok()) else {
        return Content::default();
    };
    let entries = value
        .get("recent_emoji")
        .and_then(|v| v.as_array())
        .cloned()
        .unwrap_or_default();
    Content {
        recent_emoji: entries
            .into_iter()
            .filter_map(|e| serde_json::from_value(e).ok())
            .collect(),
    }
}

/// Our emoji with how often each has been used, the last used first.
pub async fn recent(client: &Client) -> Vec<(String, u64)> {
    stored(client, false).await.recent_emoji
}

/// Counts a use of `emoji` (or a custom emoji's `mxc://` URI), putting it
/// first, and returns the list as it now stands.
pub async fn add(client: &Client, emoji: &str) -> Result<Vec<(String, u64)>> {
    let _writing = WRITING.lock().await;
    let mut content = stored(client, true).await;
    // `👍` and `👍️` are one emoji, with and without a variation selector.
    let key = |e: &str| e.replace('\u{fe0f}', "");
    let uses = match content.recent_emoji.iter().position(|(e, _)| key(e) == key(emoji)) {
        Some(i) => content.recent_emoji.remove(i).1 + 1,
        None => 1,
    };
    content.recent_emoji.insert(0, (emoji.to_owned(), uses));
    content.recent_emoji.truncate(KEPT);
    let raw = matrix_sdk::ruma::serde::Raw::new(&content)?.cast_unchecked();
    client
        .account()
        .set_account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE), raw)
        .await?;
    Ok(content.recent_emoji)
}
