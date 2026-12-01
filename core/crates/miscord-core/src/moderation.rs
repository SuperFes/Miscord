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

/// Messages to look through per page while deleting someone's.
const PURGE_PAGE: u32 = 100;

/// Deletes what `user` sent to `rooms` since `since_ms` (ms since the
/// epoch), as Discord's "delete message history" on a ban does: messages,
/// reactions and the rest, but not state like their membership. Returns how
/// many went; rooms we can't delete in are skipped.
pub async fn purge(rooms: &[Room], user: &UserId, since_ms: u64, why: Option<&str>) -> u32 {
    let why = reason(why);
    let mut deleted = 0;
    for room in rooms {
        let me = room.own_user_id();
        if !room.power_levels().await.is_ok_and(|l| me == user || l.user_can_redact_event_of_other(me)) {
            continue;
        }
        let mut from: Option<String> = None;
        'pages: loop {
            let mut options = matrix_sdk::room::MessagesOptions::backward().from(from.as_deref());
            options.limit = PURGE_PAGE.into();
            options.filter.senders = Some(vec![user.to_owned()]);
            let page = match room.messages(options).await {
                Ok(page) => page,
                Err(e) => {
                    warn!(room_id = %room.room_id(), "couldn't page back for their messages: {e}");
                    break;
                }
            };
            for event in &page.chunk {
                let Ok(json) = serde_json::from_str::<serde_json::Value>(event.raw().json().get()) else { continue };
                if json["origin_server_ts"].as_u64().is_some_and(|ts| ts < since_ms) {
                    break 'pages;
                }
                // Already deleted ones have empty content.
                let deletable = json.get("state_key").is_none()
                    && json["type"] != "m.room.redaction"
                    && json["content"].as_object().is_some_and(|c| !c.is_empty());
                let id = json["event_id"].as_str().and_then(|id| matrix_sdk::ruma::OwnedEventId::try_from(id).ok());
                let Some(id) = id.filter(|_| deletable) else { continue };
                match room.redact(&id, why, None).await {
                    Ok(_) => deleted += 1,
                    Err(e) => warn!(room_id = %room.room_id(), event_id = %id, "couldn't delete it: {e}"),
                }
            }
            match page.end {
                Some(end) if !page.chunk.is_empty() => from = Some(end),
                _ => break,
            }
        }
    }
    deleted
}
