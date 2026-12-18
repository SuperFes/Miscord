//! Looking for group: a post with a game, how many players and maybe a
//! time, that people join until it's full.

use miscord_core::lfg as core;

use crate::api::client::{MiscordClient, on_runtime};

/// What a post looks for; who's in is [`MiscordClient::lfg_roster`], and
/// changes come through `watch_checklists_ticked`, as ticks do.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LfgGroup {
    pub game: String,
    /// Players wanted, whoever posted included.
    pub slots: u32,
    /// When it starts, if a time was given.
    pub at_ms: Option<u64>,
    pub note: Option<String>,
}

impl From<core::Group> for LfgGroup {
    fn from(g: core::Group) -> Self {
        Self {
            game: g.game,
            slots: g.slots,
            at_ms: g.at_ms,
            note: g.note,
        }
    }
}

/// Who's in a group, whoever posted first, and who's waiting for a seat,
/// in the order they joined.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LfgRoster {
    pub players: Vec<String>,
    pub waiting: Vec<String>,
}

impl MiscordClient {
    /// Posts looking for a group, in `thread` if given; returns its event ID.
    pub async fn send_lfg(
        &self,
        room_id: String,
        thread: Option<String>,
        game: String,
        slots: u32,
        at_ms: Option<u64>,
        note: Option<String>,
    ) -> anyhow::Result<String> {
        let session = self.session();
        Ok(on_runtime(async move {
            session
                .send_lfg(&room_id, thread.as_deref(), &game, slots, at_ms, note.as_deref())
                .await
        })
        .await?)
    }

    /// Who's in a group and who's waiting.
    pub async fn lfg_roster(&self, room_id: String, event_id: String) -> anyhow::Result<LfgRoster> {
        let session = self.session();
        let roster = on_runtime(async move { session.lfg_roster(&room_id, &event_id).await }).await?;
        Ok(LfgRoster {
            players: roster.players,
            waiting: roster.waiting,
        })
    }

    /// Joins (`join`) or leaves a group.
    pub async fn join_lfg(&self, room_id: String, event_id: String, join: bool) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.join_lfg(&room_id, &event_id, join).await }).await?)
    }
}
