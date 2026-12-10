//! Moving to another account with the old one still signed in; see
//! [`miscord_core::account_handover`].

use miscord_core::account_export::RoomKind;
use miscord_core::account_handover as core;

use super::account_export::ExportedRoomKind;
use super::client::{on_runtime, MiscordClient};

/// One step of moving: a server, or a channel, room or direct message.
#[derive(Debug, Clone)]
pub struct HandoverStep {
    pub room_id: String,
    pub name: String,
    pub kind: ExportedRoomKind,
    /// The server a channel is in, by name.
    pub server: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum HandoverReach {
    Invited,
    AlreadyIn,
    /// This account may not invite anyone there.
    NoPower,
    Failed(String),
}

/// What one step did.
#[derive(Debug, Clone)]
pub struct HandedOn {
    pub reach: HandoverReach,
    /// The level the new account was given, where raised to ours.
    pub level: Option<i64>,
    /// Roles it was given, in a server.
    pub roles: u32,
}

/// Invites from the old account accepted, and those that couldn't be.
#[derive(Debug, Clone)]
pub struct AcceptedHandover {
    pub joined: u32,
    pub failed: u32,
}

impl MiscordClient {
    /// What moving to another account goes through, in order.
    #[flutter_rust_bridge::frb(sync)]
    pub fn handover_steps(&self) -> Vec<HandoverStep> {
        self.session()
            .handover_steps()
            .into_iter()
            .map(|s| HandoverStep {
                room_id: s.room_id,
                name: s.name,
                kind: match s.kind {
                    RoomKind::Server => ExportedRoomKind::Server,
                    RoomKind::Direct => ExportedRoomKind::Direct,
                    RoomKind::Room => ExportedRoomKind::Room,
                },
                server: s.server,
            })
            .collect()
    }

    /// One step of moving to `to`: invites it, and with `give` gives it our
    /// level and, in a server, our roles.
    pub async fn hand_on_room(&self, room_id: String, to: String, give: bool) -> anyhow::Result<HandedOn> {
        let session = self.session();
        let (handed, roles) = on_runtime(async move { session.hand_on_room(&room_id, &to, give).await }).await?;
        Ok(HandedOn {
            reach: match handed.reach {
                core::Reach::Invited => HandoverReach::Invited,
                core::Reach::AlreadyIn => HandoverReach::AlreadyIn,
                core::Reach::NoPower => HandoverReach::NoPower,
                core::Reach::Failed(e) => HandoverReach::Failed(e),
            },
            level: handed.level,
            roles,
        })
    }

    /// How many invites from `from` (our other accounts) are waiting.
    pub async fn handover_invites(&self, from: Vec<String>) -> u32 {
        let session = self.session();
        on_runtime(async move { session.handover_invites(&from).await }).await
    }

    /// Accepts every invite from `from`.
    pub async fn accept_handover(&self, from: Vec<String>) -> AcceptedHandover {
        let session = self.session();
        let (joined, failed) = on_runtime(async move { session.accept_handover(&from).await }).await;
        AcceptedHandover { joined, failed }
    }
}
