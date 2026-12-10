//! Taking an account's data to another account; see
//! [`miscord_core::account_export`].

use std::path::PathBuf;
use std::sync::Arc;

use flutter_rust_bridge::frb;
use miscord_core::account_export as core;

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
    pub async fn export_account(
        &self,
        path: String,
        passphrase: String,
        keys: bool,
    ) -> anyhow::Result<ExportSummary> {
        let session = self.session();
        let archive = on_runtime(async move {
            session
                .export_account(&PathBuf::from(path), &passphrase, keys)
                .await
        })
        .await?;
        Ok(ExportSummary {
            servers: count(&archive, core::RoomKind::Server),
            rooms: count(&archive, core::RoomKind::Room),
            direct: count(&archive, core::RoomKind::Direct),
            settings: archive.account_data.len() as u32,
            keys: archive.room_keys.is_some(),
        })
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
