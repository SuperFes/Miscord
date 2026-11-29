//! Message search for Dart.

use std::sync::Arc;

use flutter_rust_bridge::frb;
use miscord_core::search::{Has as CoreHas, Search, SearchFilters as CoreFilters};

use crate::api::client::{MiscordClient, on_runtime};
use crate::api::types::MessageNotification;

/// A search in progress; ask for pages until `more` is false.
#[frb(opaque)]
pub struct MessageSearch {
    inner: Arc<Search>,
}

/// Something a message has, for `has:` filters.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SearchHas {
    Image,
    Video,
    Audio,
    File,
    Link,
}

/// What results must match besides the words.
#[derive(Debug, Clone, Default)]
pub struct SearchFilters {
    /// Sent by one of these (user IDs); anyone when empty.
    pub senders: Vec<String>,
    /// Has all of these.
    pub has: Vec<SearchHas>,
    /// Sent at or after this, in milliseconds since the epoch.
    pub after: Option<u64>,
    /// Sent before this.
    pub before: Option<u64>,
}

impl From<SearchFilters> for CoreFilters {
    fn from(f: SearchFilters) -> Self {
        Self {
            senders: f.senders,
            has: f
                .has
                .into_iter()
                .map(|h| match h {
                    SearchHas::Image => CoreHas::Image,
                    SearchHas::Video => CoreHas::Video,
                    SearchHas::Audio => CoreHas::Audio,
                    SearchHas::File => CoreHas::File,
                    SearchHas::Link => CoreHas::Link,
                })
                .collect(),
            after: f.after,
            before: f.before,
        }
    }
}

/// Some results, newest first, and whether there are more.
#[derive(Debug, Clone)]
pub struct SearchPage {
    pub results: Vec<MessageNotification>,
    pub more: bool,
}

impl MiscordClient {
    /// Search messages in `room_ids`, or in every joined room when it's
    /// empty: encrypted rooms from what this device has seen, the others
    /// from the server too.
    #[frb(sync)]
    pub fn search_messages(&self, query: String, room_ids: Vec<String>, filters: SearchFilters) -> MessageSearch {
        MessageSearch { inner: Arc::new(self.session().search(&query, &room_ids, filters.into())) }
    }
}

impl MessageSearch {
    /// The next results.
    pub async fn next_page(&self) -> anyhow::Result<SearchPage> {
        let inner = self.inner.clone();
        let (results, more) = on_runtime(async move { inner.next_page().await }).await?;
        Ok(SearchPage { results: results.into_iter().map(Into::into).collect(), more })
    }
}
