//! Room upgrades; see [`miscord_core::upgrades`].

use crate::api::client::{MiscordClient, on_runtime};

/// A room's version, and its upgrades either way.
#[derive(Debug, Clone)]
pub struct RoomUpgrade {
    pub version: String,
    /// The version to upgrade to, when the homeserver's default is newer.
    pub recommended: Option<String>,
    /// We may upgrade it.
    pub can_upgrade: bool,
    /// The room it was upgraded from, when we're in that one.
    pub predecessor: Option<String>,
    /// The room it was upgraded to.
    pub successor: Option<String>,
    /// We're in that one.
    pub successor_joined: bool,
}

impl MiscordClient {
    /// `room_id`'s version, and its upgrades either way.
    pub async fn room_upgrade(&self, room_id: String) -> anyhow::Result<RoomUpgrade> {
        let session = self.session();
        let info = on_runtime(async move { session.room_upgrade(&room_id).await }).await?;
        Ok(RoomUpgrade {
            version: info.version,
            recommended: info.recommended,
            can_upgrade: info.can_upgrade,
            predecessor: info.predecessor,
            successor: info.successor,
            successor_joined: info.successor_joined,
        })
    }

    /// Upgrades `room_id` to `version`, carrying Miscord's settings, its
    /// place in its servers and, for a server, its channels along; returns
    /// the new room's ID.
    pub async fn upgrade_room(&self, room_id: String, version: String) -> anyhow::Result<String> {
        let session = self.session();
        Ok(on_runtime(async move { session.upgrade_room(&room_id, &version).await }).await?)
    }

    /// Joins the room `room_id` was upgraded to; returns its ID.
    pub async fn join_new_version(&self, room_id: String) -> anyhow::Result<String> {
        let session = self.session();
        Ok(on_runtime(async move { session.join_new_version(&room_id).await }).await?)
    }
}
