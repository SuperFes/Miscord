//! Checklists: a message of items that anyone, or only its sender, ticks.

use flutter_rust_bridge::frb;
use miscord_core::checklists as core;

use crate::api::client::{MiscordClient, RUNTIME, on_runtime};
use crate::frb_generated::StreamSink;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ChecklistItem {
    pub id: String,
    pub text: String,
}

/// A checklist message's items; where they stand is
/// [`MiscordClient::checklist_ticks`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Checklist {
    pub title: String,
    pub items: Vec<ChecklistItem>,
    /// Anyone may tick it, not only its sender.
    pub anyone: bool,
}

impl From<core::Checklist> for Checklist {
    fn from(c: core::Checklist) -> Self {
        Self {
            title: c.title,
            items: c
                .items
                .into_iter()
                .map(|i| ChecklistItem { id: i.id, text: i.text })
                .collect(),
            anyone: c.anyone,
        }
    }
}

/// An item ticked or not, by whom when.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ChecklistTick {
    pub item: String,
    pub done: bool,
    pub by: String,
    pub at_ms: u64,
}

/// A checklist ticked somewhere.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ChecklistTicked {
    pub room_id: String,
    pub event_id: String,
}

impl MiscordClient {
    /// Sends a checklist, in `thread` if given; returns its event ID.
    pub async fn send_checklist(
        &self,
        room_id: String,
        thread: Option<String>,
        title: String,
        items: Vec<String>,
        anyone: bool,
    ) -> anyhow::Result<String> {
        let session = self.session();
        Ok(on_runtime(async move {
            session
                .send_checklist(&room_id, thread.as_deref(), &title, &items, anyone)
                .await
        })
        .await?)
    }

    /// Adds `items` to the end of a checklist we sent: an edit of it.
    pub async fn add_to_checklist(&self, room_id: String, event_id: String, items: Vec<String>) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.add_to_checklist(&room_id, &event_id, &items).await }).await?)
    }

    /// Where a checklist's items stand; those never ticked aren't in it.
    pub async fn checklist_ticks(&self, room_id: String, event_id: String) -> anyhow::Result<Vec<ChecklistTick>> {
        let session = self.session();
        let ticks = on_runtime(async move { session.checklist_ticks(&room_id, &event_id).await }).await?;
        Ok(ticks
            .into_iter()
            .map(|t| ChecklistTick {
                item: t.item,
                done: t.done,
                by: t.by,
                at_ms: t.at_ms,
            })
            .collect())
    }

    /// Ticks (`done`) or unticks items of a checklist.
    pub async fn tick_checklist(
        &self,
        room_id: String,
        event_id: String,
        items: Vec<String>,
        done: bool,
    ) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.tick_checklist(&room_id, &event_id, &items, done).await }).await?)
    }

    /// Checklists as they're ticked, to ask [`Self::checklist_ticks`] again.
    #[frb(sync)]
    pub fn watch_checklists_ticked(&self, sink: StreamSink<ChecklistTicked>) {
        let mut rx = self.session().checklists_ticked();
        RUNTIME.spawn(async move {
            loop {
                match rx.recv().await {
                    Ok((room_id, event_id)) => {
                        if sink.add(ChecklistTicked { room_id, event_id }).is_err() {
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
