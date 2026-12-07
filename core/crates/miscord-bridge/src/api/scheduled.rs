//! Messages sent later; see [`miscord_core::scheduled`].

use crate::api::client::{on_runtime, MiscordClient};
use crate::api::timeline_types::Draft;

/// A message waiting to be sent.
#[derive(Debug, Clone)]
pub struct ScheduledMessage {
    /// What to cancel, send or change it by.
    pub id: String,
    pub room_id: String,
    /// When it goes out, in milliseconds since the epoch.
    pub send_at_ms: u64,
    /// Its text; `None` when this device can't read it.
    pub body: Option<String>,
    pub reply_to: Option<String>,
    pub thread: Option<String>,
    /// Kept by the homeserver, which sends it with Miscord closed;
    /// otherwise this device sends it, while Miscord is running.
    pub on_server: bool,
}

impl From<miscord_core::scheduled::Scheduled> for ScheduledMessage {
    fn from(s: miscord_core::scheduled::Scheduled) -> Self {
        Self {
            id: s.id,
            room_id: s.room_id,
            send_at_ms: s.send_at_ms,
            body: s.body,
            reply_to: s.reply_to,
            thread: s.thread,
            on_server: s.on_server,
        }
    }
}

impl MiscordClient {
    /// Send `draft` in a room at `send_at_ms`, as a reply to `reply_to` and
    /// in `thread` (event IDs) where given.
    pub async fn schedule_message(
        &self,
        room_id: String,
        draft: Draft,
        reply_to: Option<String>,
        thread: Option<String>,
        send_at_ms: u64,
    ) -> anyhow::Result<ScheduledMessage> {
        let session = self.session();
        let draft = draft.into();
        let s = on_runtime(async move {
            session.schedule_message(&room_id, &draft, reply_to.as_deref(), thread.as_deref(), send_at_ms).await
        })
        .await?;
        Ok(s.into())
    }

    /// Messages waiting to be sent, soonest first: everywhere, or with
    /// `room_id` in one room.
    pub async fn scheduled_messages(&self, room_id: Option<String>) -> anyhow::Result<Vec<ScheduledMessage>> {
        let session = self.session();
        let list = on_runtime(async move { session.scheduled_messages(room_id.as_deref()).await }).await?;
        Ok(list.into_iter().map(Into::into).collect())
    }

    /// Don't send a scheduled message.
    pub async fn cancel_scheduled(&self, id: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.cancel_scheduled(&id).await }).await?)
    }

    /// Send a scheduled message now.
    pub async fn send_scheduled_now(&self, id: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.send_scheduled_now(&id).await }).await?)
    }

    /// Change a scheduled message's text (with `draft`) or when it goes out.
    pub async fn reschedule(
        &self,
        id: String,
        draft: Option<Draft>,
        send_at_ms: u64,
    ) -> anyhow::Result<ScheduledMessage> {
        let session = self.session();
        let draft = draft.map(miscord_core::compose::Draft::from);
        let s = on_runtime(async move { session.reschedule(&id, draft.as_ref(), send_at_ms).await }).await?;
        Ok(s.into())
    }
}
