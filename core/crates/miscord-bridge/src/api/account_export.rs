//! Taking an account's data to another account; see
//! [`miscord_core::account_export`].

use std::path::PathBuf;
use std::sync::atomic::Ordering;
use std::sync::Arc;

use flutter_rust_bridge::frb;
use miscord_core::account_export as core;
use miscord_core::account_history as history;

use super::client::{on_runtime, MiscordClient};

/// An export, unlocked: what it holds, for choosing what to bring in.
#[frb(opaque)]
pub struct AccountExport {
    archive: Arc<core::AccountArchive>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ExportedRoomKind {
    Server,
    Direct,
    Room,
}

/// A room or server in an export.
#[derive(Debug, Clone)]
pub struct ExportedRoom {
    pub id: String,
    pub name: Option<String>,
    pub kind: ExportedRoomKind,
    /// Who a direct message is with.
    pub dm_with: Vec<String>,
}

/// What became of joining a room again.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum RoomComeback {
    Joined,
    AlreadyIn,
    /// It takes an invite from someone in it.
    NeedsInvite,
    Failed(String),
}

impl From<core::JoinOutcome> for RoomComeback {
    fn from(o: core::JoinOutcome) -> Self {
        match o {
            core::JoinOutcome::Joined => Self::Joined,
            core::JoinOutcome::AlreadyIn => Self::AlreadyIn,
            core::JoinOutcome::NeedsInvite => Self::NeedsInvite,
            core::JoinOutcome::Failed(e) => Self::Failed(e),
        }
    }
}

/// What an export took.
#[derive(Debug, Clone)]
pub struct ExportSummary {
    pub servers: u32,
    pub rooms: u32,
    pub direct: u32,
    pub settings: u32,
    pub keys: bool,
    /// Conversations whose messages it took, and how many messages.
    pub conversations: u32,
    pub messages: u32,
}

/// How far an export has got saving history, read while it runs.
#[frb(opaque)]
pub struct ExportProgress {
    inner: Arc<history::Progress>,
}

impl ExportProgress {
    #[frb(sync)]
    pub fn new() -> Self {
        Self { inner: Arc::default() }
    }

    /// The conversation being saved, from 1; 0 before history starts.
    #[frb(sync, getter)]
    pub fn conversation(&self) -> u32 {
        self.inner.conversation.load(Ordering::Relaxed)
    }

    #[frb(sync, getter)]
    pub fn conversations(&self) -> u32 {
        self.inner.conversations.load(Ordering::Relaxed)
    }

    #[frb(sync, getter)]
    pub fn messages(&self) -> u64 {
        self.inner.messages.load(Ordering::Relaxed)
    }
}

/// A conversation whose history can go in an export.
#[derive(Debug, Clone)]
pub struct HistoryChoice {
    pub room_id: String,
    pub name: String,
    pub direct: bool,
    /// The server it's a channel of, by name.
    pub server: Option<String>,
}

/// A conversation's history in an export.
#[derive(Debug, Clone)]
pub struct ExportedHistory {
    pub room_id: String,
    pub name: String,
    pub direct: bool,
    pub messages: u32,
    /// Whether it goes back to the start.
    pub complete: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ExportedMessageKind {
    Text,
    Emote,
    Notice,
    Image,
    Video,
    Audio,
    File,
    Sticker,
    Location,
    Unreadable,
}

/// A message kept in an export.
#[derive(Debug, Clone)]
pub struct ExportedMessage {
    pub id: String,
    pub sender: String,
    pub sender_name: String,
    pub timestamp_ms: i64,
    pub kind: ExportedMessageKind,
    pub body: String,
    /// What stands in for a file or an unreadable message.
    pub note: Option<String>,
    /// The message it replies to, if it's in the export.
    pub reply_to: Option<String>,
    pub edited: bool,
}

/// How many message keys came in, and how many the export had.
#[derive(Debug, Clone)]
pub struct ImportedKeys {
    pub new: u64,
    pub total: u64,
}

fn count(archive: &core::AccountArchive, kind: core::RoomKind) -> u32 {
    archive.rooms.iter().filter(|r| r.kind == kind).count() as u32
}

impl AccountExport {
    /// The account it came from.
    #[frb(sync, getter)]
    pub fn user_id(&self) -> String {
        self.archive.user_id.clone()
    }

    #[frb(sync, getter)]
    pub fn exported_at_ms(&self) -> u64 {
        self.archive.exported_at_ms
    }

    #[frb(sync, getter)]
    pub fn display_name(&self) -> Option<String> {
        match self.archive.profile.get("displayname") {
            Some(core::ProfileValue::Value(v)) => v.as_str().map(str::to_owned),
            _ => None,
        }
    }

    #[frb(sync, getter)]
    pub fn settings(&self) -> u32 {
        self.archive.account_data.len() as u32
    }

    #[frb(sync, getter)]
    pub fn has_keys(&self) -> bool {
        self.archive.room_keys.is_some()
    }

    /// Its rooms: servers first, then rooms, then direct messages.
    #[frb(sync, getter)]
    pub fn rooms(&self) -> Vec<ExportedRoom> {
        let mut rooms: Vec<ExportedRoom> = self
            .archive
            .rooms
            .iter()
            .map(|r| ExportedRoom {
                id: r.id.clone(),
                name: r.name.clone(),
                kind: match r.kind {
                    core::RoomKind::Server => ExportedRoomKind::Server,
                    core::RoomKind::Direct => ExportedRoomKind::Direct,
                    core::RoomKind::Room => ExportedRoomKind::Room,
                },
                dm_with: r.dm_with.clone(),
            })
            .collect();
        rooms.sort_by_key(|r| r.kind as u8);
        rooms
    }

    /// The identity key that links the person's accounts, if it came along.
    #[frb(sync, getter)]
    pub fn identity_key(&self) -> Option<String> {
        self.archive.identity_key.clone()
    }

    /// The conversations whose messages it holds.
    #[frb(sync, getter)]
    pub fn histories(&self) -> Vec<ExportedHistory> {
        self.archive
            .history
            .iter()
            .map(|h| ExportedHistory {
                room_id: h.room_id.clone(),
                name: h.name.clone().unwrap_or_else(|| h.room_id.clone()),
                direct: h.direct,
                messages: h.messages.len() as u32,
                complete: h.complete,
            })
            .collect()
    }

    /// One conversation's messages, oldest first.
    pub fn history(&self, room_id: String) -> Vec<ExportedMessage> {
        let Some(h) = self.archive.history.iter().find(|h| h.room_id == room_id) else {
            return Vec::new();
        };
        let ids: std::collections::HashSet<&str> = h.messages.iter().map(|m| m.id.as_str()).collect();
        h.messages
            .iter()
            .map(|m| ExportedMessage {
                id: m.id.clone(),
                sender: m.sender.clone(),
                sender_name: h.people.get(&m.sender).cloned().unwrap_or_else(|| m.sender.clone()),
                timestamp_ms: m.ts as i64,
                kind: match m.kind {
                    history::MessageKind::Text => ExportedMessageKind::Text,
                    history::MessageKind::Emote => ExportedMessageKind::Emote,
                    history::MessageKind::Notice => ExportedMessageKind::Notice,
                    history::MessageKind::Image => ExportedMessageKind::Image,
                    history::MessageKind::Video => ExportedMessageKind::Video,
                    history::MessageKind::Audio => ExportedMessageKind::Audio,
                    history::MessageKind::File => ExportedMessageKind::File,
                    history::MessageKind::Sticker => ExportedMessageKind::Sticker,
                    history::MessageKind::Location => ExportedMessageKind::Location,
                    history::MessageKind::Unreadable => ExportedMessageKind::Unreadable,
                },
                note: history::placeholder(m),
                body: m.body.clone(),
                reply_to: m.reply_to.clone().filter(|r| ids.contains(r.as_str())),
                edited: m.edited,
            })
            .collect()
    }

    /// Writes its messages to `path` as one web page, to keep.
    pub fn save_web_page(&self, path: String) -> anyhow::Result<()> {
        std::fs::write(path, history::web_page(&self.archive))?;
        Ok(())
    }
}

/// Unlocks the export at `path` with `passphrase`.
pub async fn open_account_export(
    path: String,
    passphrase: String,
) -> anyhow::Result<AccountExport> {
    let archive =
        on_runtime(async move { core::open_file(&PathBuf::from(path), &passphrase).await }).await?;
    Ok(AccountExport {
        archive: Arc::new(archive),
    })
}

impl MiscordClient {
    /// Writes this account's data to `path`, locked with `passphrase`; with
    /// `keys`, the keys to its encrypted messages too.
    /// The messages of the rooms in `history` go in too, as `progress` shows.
    pub async fn export_account(
        &self,
        path: String,
        passphrase: String,
        keys: bool,
        history: Vec<String>,
        progress: &ExportProgress,
        identity_key: Option<String>,
    ) -> anyhow::Result<ExportSummary> {
        let (session, progress) = (self.session(), progress.inner.clone());
        let archive = on_runtime(async move {
            session.export_account(&PathBuf::from(path), &passphrase, keys, &history, &progress, identity_key).await
        })
        .await?;
        Ok(ExportSummary {
            servers: count(&archive, core::RoomKind::Server),
            rooms: count(&archive, core::RoomKind::Room),
            direct: count(&archive, core::RoomKind::Direct),
            settings: archive.account_data.len() as u32,
            keys: archive.room_keys.is_some(),
            conversations: archive.history.len() as u32,
            messages: archive.history.iter().map(|h| h.messages.len() as u32).sum(),
        })
    }

    /// The conversations whose messages can go in an export.
    #[frb(sync)]
    pub fn history_choices(&self) -> Vec<HistoryChoice> {
        self.session()
            .history_choices()
            .into_iter()
            .map(|c| HistoryChoice { room_id: c.room_id, name: c.name, direct: c.direct, server: c.server })
            .collect()
    }

    /// Brings in an export's profile. Returns how many fields were set.
    pub async fn import_account_profile(&self, from: &AccountExport) -> anyhow::Result<u32> {
        let (session, archive) = (self.session(), from.archive.clone());
        Ok(on_runtime(async move { session.import_account_profile(&archive).await }).await?)
    }

    /// Brings in an export's settings. Returns how many were set.
    pub async fn import_account_settings(&self, from: &AccountExport) -> anyhow::Result<u32> {
        let (session, archive) = (self.session(), from.archive.clone());
        Ok(on_runtime(async move { session.import_account_settings(&archive).await }).await?)
    }

    /// Joins one of an export's rooms again.
    pub async fn import_account_room(&self, from: &AccountExport, room_id: String) -> RoomComeback {
        let (session, archive) = (self.session(), from.archive.clone());
        on_runtime(async move { session.import_account_room(&archive, &room_id).await })
            .await
            .into()
    }

    /// Brings in an export's message keys.
    pub async fn import_account_keys(
        &self,
        from: &AccountExport,
        passphrase: String,
    ) -> anyhow::Result<ImportedKeys> {
        let (session, archive) = (self.session(), from.archive.clone());
        let (new, total) =
            on_runtime(async move { session.import_account_keys(&archive, &passphrase).await })
                .await?;
        Ok(ImportedKeys { new, total })
    }
}
