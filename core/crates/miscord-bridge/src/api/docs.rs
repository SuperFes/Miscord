//! Docs channels: pages in Markdown, kept in the room.

use flutter_rust_bridge::frb;
use miscord_core::docs as core;

use crate::api::client::{MiscordClient, RUNTIME, on_runtime};
use crate::frb_generated::StreamSink;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DocPage {
    pub id: String,
    pub title: String,
    /// Markdown.
    pub body: String,
    pub edited_by: String,
    pub edited_at_ms: u64,
}

impl From<core::Page> for DocPage {
    fn from(p: core::Page) -> Self {
        Self {
            id: p.id,
            title: p.title,
            body: p.body,
            edited_by: p.edited_by,
            edited_at_ms: p.edited_at_ms,
        }
    }
}

impl MiscordClient {
    /// A docs channel's pages, in their order.
    pub async fn doc_pages(&self, room_id: String) -> anyhow::Result<Vec<DocPage>> {
        let session = self.session();
        let pages = on_runtime(async move { session.doc_pages(&room_id).await }).await?;
        Ok(pages.into_iter().map(Into::into).collect())
    }

    /// Whether we may write a docs channel's pages.
    pub async fn may_edit_docs(&self, room_id: String) -> anyhow::Result<bool> {
        let session = self.session();
        Ok(on_runtime(async move { session.may_edit_docs(&room_id).await }).await?)
    }

    /// Saves a page, `id` `None` for a new one; returns its ID.
    pub async fn save_doc_page(
        &self,
        room_id: String,
        id: Option<String>,
        title: String,
        body: String,
    ) -> anyhow::Result<String> {
        let session = self.session();
        Ok(on_runtime(async move { session.save_doc_page(&room_id, id.as_deref(), &title, &body).await }).await?)
    }

    pub async fn delete_doc_page(&self, room_id: String, id: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.delete_doc_page(&room_id, &id).await }).await?)
    }

    /// Puts a docs channel's pages in this order.
    pub async fn reorder_doc_pages(&self, room_id: String, ids: Vec<String>) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.reorder_doc_pages(&room_id, &ids).await }).await?)
    }

    /// Docs channels as their pages change, by room ID, to ask
    /// [`Self::doc_pages`] again.
    #[frb(sync)]
    pub fn watch_docs_changed(&self, sink: StreamSink<String>) {
        let mut rx = self.session().docs_changed();
        RUNTIME.spawn(async move {
            loop {
                match rx.recv().await {
                    Ok(room_id) => {
                        if sink.add(room_id).is_err() {
                            break;
                        }
                    }
                    Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => continue,
                    Err(tokio::sync::broadcast::error::RecvError::Closed) => break,
                }
            }
        });
    }
}
