//! Message search for Dart.

use std::sync::Arc;

use flutter_rust_bridge::frb;
use miscord_core::search::Search;

use crate::api::client::{MiscordClient, on_runtime};
use crate::api::types::MessageNotification;

/// A search in progress; ask for pages until `more` is false.
#[frb(opaque)]
pub struct MessageSearch {
    inner: Arc<Search>,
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
    pub fn search_messages(&self, query: String, room_ids: Vec<String>) -> MessageSearch {
        MessageSearch { inner: Arc::new(self.session().search(&query, &room_ids)) }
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
