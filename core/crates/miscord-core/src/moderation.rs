//! Kicking and banning people from a server: from the server itself and
//! every one of its categories and channels we're in, as Discord does. The
//! server goes first, so a kick or ban we lack the power for stops before
//! anything changes; a channel that refuses is skipped.

use matrix_sdk::ruma::UserId;
use matrix_sdk::ruma::events::room::member::MembershipState;
use matrix_sdk::{Room, RoomMemberships};
use tracing::warn;

use crate::session::Result;

/// Someone banned from a server.
#[derive(Clone, Debug, PartialEq)]
pub struct Ban {
    pub user_id: String,
    pub name: Option<String>,
    pub avatar_url: Option<String>,
    /// Why, as the one banning them said.
    pub reason: Option<String>,
}

/// `user`'s membership in `room`, fetched if we haven't seen it.
async fn membership(room: &Room, user: &UserId) -> Option<MembershipState> {
    room.get_member(user).await.ok().flatten().map(|m| m.membership().clone())
}

fn reason(reason: Option<&str>) -> Option<&str> {
    reason.map(str::trim).filter(|r| !r.is_empty())
}

/// Takes `user` out of `server` and `rooms` (its categories and channels).
/// They can come back if invited, or by the link of a server anyone can
/// join.
pub async fn kick(server: &Room, rooms: &[Room], user: &UserId, why: Option<&str>) -> Result<()> {
    let why = reason(why);
    let inside = |m: Option<MembershipState>| {
        matches!(m, Some(MembershipState::Join | MembershipState::Invite | MembershipState::Knock))
    };
    if inside(membership(server, user).await) {
        server.kick_user(user, why).await?;
    }
    for room in rooms {
        if inside(membership(room, user).await)
            && let Err(e) = room.kick_user(user, why).await
        {
            warn!(room_id = %room.room_id(), "couldn't kick: {e}");
        }
    }
    Ok(())
}

/// Bans `user` from `server` and `rooms`, members of them or not, so they
/// can't come back to any of them.
pub async fn ban(server: &Room, rooms: &[Room], user: &UserId, why: Option<&str>) -> Result<()> {
    let why = reason(why);
    server.ban_user(user, why).await?;
    for room in rooms {
        if membership(room, user).await != Some(MembershipState::Ban)
            && let Err(e) = room.ban_user(user, why).await
        {
            warn!(room_id = %room.room_id(), "couldn't ban: {e}");
        }
    }
    Ok(())
}

/// Lifts `user`'s ban from `server` and `rooms`. They need inviting, or the
/// server's link, to come back.
pub async fn unban(server: &Room, rooms: &[Room], user: &UserId) -> Result<()> {
    server.unban_user(user, None).await?;
    for room in rooms {
        if membership(room, user).await == Some(MembershipState::Ban)
            && let Err(e) = room.unban_user(user, None).await
        {
            warn!(room_id = %room.room_id(), "couldn't unban: {e}");
        }
    }
    Ok(())
}

/// Who's banned from `server`, fresh from the homeserver.
pub async fn bans(server: &Room) -> Result<Vec<Ban>> {
    server.sync_members().await?;
    Ok(server
        .members(RoomMemberships::BAN)
        .await?
        .into_iter()
        .map(|m| Ban {
            user_id: m.user_id().to_string(),
            name: m.display_name().map(str::to_owned),
            avatar_url: m.avatar_url().map(|u| u.to_string()),
            reason: m.event().reason().map(str::to_owned),
        })
        .collect())
}
