//! Moving to another account with the old one still signed in: the old
//! account invites the new one into each server, channel, room and direct
//! message it's in, and, where it has the power, gives it the level it has
//! itself and its roles in each server. The new account then joins (by
//! bringing in an export, or accepting the invites), and finds itself where
//! the old one was, as much as Matrix lets one account stand in for another.

use matrix_sdk::Room;
use matrix_sdk::ruma::api::client::membership::invite_user::v3::{InvitationRecipient, InviteUserId, Request};
use matrix_sdk::ruma::api::error::ErrorKind;
use matrix_sdk::ruma::events::StateEventType;
use matrix_sdk::ruma::events::room::member::MembershipState;
use matrix_sdk::ruma::events::room::power_levels::UserPowerLevel;
use matrix_sdk::ruma::{Int, UserId};
use tracing::warn;

/// The highest level a user can be given; creators (room version 12) are
/// above it, but that can't be handed on.
const TOP: i64 = 100;

/// What became of one room.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Reach {
    /// Asked in.
    Invited,
    /// Already in it, or already asked.
    AlreadyIn,
    /// We may not invite anyone here.
    NoPower,
    Failed(String),
}

/// What handing on one room did.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HandedOn {
    pub reach: Reach,
    /// The level it was given, where it was raised to ours.
    pub level: Option<i64>,
}

/// Our level in `room`, as one we could hand on.
async fn our_level(room: &Room) -> Option<(i64, bool)> {
    let levels = room.power_levels().await.ok()?;
    let me = room.own_user_id();
    let level = match levels.for_user(me) {
        UserPowerLevel::Infinite => TOP,
        UserPowerLevel::Int(l) => i64::from(l).min(TOP),
        _ => return None,
    };
    let can = levels.user_can_send_state(me, StateEventType::RoomPowerLevels);
    Some((level, can))
}

/// Gives `to` our level in `room`, if it's above theirs and above what
/// everyone has, and we may change levels. Returns the level given.
pub async fn raise(room: &Room, to: &UserId) -> Option<i64> {
    let (mine, can) = our_level(room).await?;
    let levels = room.power_levels().await.ok()?;
    let theirs = match levels.for_user(to) {
        UserPowerLevel::Int(l) => i64::from(l),
        _ => return None,
    };
    let everyone = i64::from(levels.users_default);
    if !can || mine <= theirs || mine <= everyone {
        return None;
    }
    match room.update_power_levels(vec![(to, Int::from(mine as i32))]).await {
        Ok(_) => Some(mine),
        Err(e) => {
            warn!(room_id = %room.room_id(), "couldn't give the new account our level: {e}");
            None
        }
    }
}

/// Asks `to` into `room`, saying why (other apps show the reason). Into a
/// direct message, the invite says it's one, so the new account files it
/// with its direct messages on joining; that's a membership event sent as
/// state, which not every server takes, so then a plain invite.
pub async fn invite(room: &Room, to: &UserId, reason: &str) -> Reach {
    if !room.direct_targets().is_empty() {
        let mut content = matrix_sdk::ruma::events::room::member::RoomMemberEventContent::new(MembershipState::Invite);
        content.is_direct = Some(true);
        content.reason = Some(reason.to_owned());
        match room.send_state_event_for_key(to, content).await {
            Ok(_) => return Reach::Invited,
            Err(e) if e.client_api_error_kind() == Some(&ErrorKind::Forbidden) => return Reach::NoPower,
            Err(e) => warn!(room_id = %room.room_id(), "couldn't invite as a direct message, so plainly: {e}"),
        }
    }
    let mut recipient = InviteUserId::new(to.to_owned());
    recipient.reason = Some(reason.to_owned());
    let request = Request::new(room.room_id().to_owned(), InvitationRecipient::UserId(recipient));
    match room.client().send(request).await {
        Ok(_) => Reach::Invited,
        Err(e) => match e.client_api_error_kind() {
            Some(ErrorKind::Forbidden) => Reach::NoPower,
            _ => Reach::Failed(e.to_string()),
        },
    }
}

/// Invites `to` into `room` and, with `give`, raises it to our level.
pub async fn hand_on(room: &Room, to: &UserId, give: bool, reason: &str) -> HandedOn {
    let membership = match room.get_member_no_sync(to).await {
        Ok(Some(member)) => Some(member.membership().clone()),
        _ => None,
    };
    let reach = match membership {
        Some(MembershipState::Join | MembershipState::Invite) => Reach::AlreadyIn,
        Some(MembershipState::Ban) => Reach::Failed("the new account is banned here".into()),
        _ => {
            let may = match room.power_levels().await {
                Ok(levels) => levels.user_can_invite(room.own_user_id()),
                Err(_) => true,
            };
            if may { invite(room, to, reason).await } else { Reach::NoPower }
        }
    };
    let level = match (&reach, give) {
        (Reach::Invited | Reach::AlreadyIn, true) => raise(room, to).await,
        _ => None,
    };
    HandedOn { reach, level }
}

/// One step of moving: a server (with its categories), or a channel, room
/// or direct message.
#[derive(Debug, Clone)]
pub struct Step {
    pub room_id: String,
    pub name: String,
    pub kind: crate::account_export::RoomKind,
    /// The server a channel is in, by name.
    pub server: Option<String>,
}

/// The rooms the new account is invited to by any of `from` (the old
/// account): servers first, so their channels can be joined through them.
pub async fn invited_by(client: &matrix_sdk::Client, from: &[String]) -> Vec<Room> {
    let mut rooms = Vec::new();
    for room in client.invited_rooms() {
        let inviter = match room.invite_details().await {
            Ok(details) => details.inviter.map(|m| m.user_id().to_string()),
            Err(_) => None,
        };
        if inviter.is_some_and(|i| from.contains(&i)) {
            rooms.push(room);
        }
    }
    rooms.sort_by_key(|r| !r.is_space());
    rooms
}

/// Accepts every invite from `from`. Returns how many were joined, and
/// how many couldn't be.
pub async fn accept_from(client: &matrix_sdk::Client, from: &[String]) -> (u32, u32) {
    let (mut joined, mut failed) = (0, 0);
    for room in invited_by(client, from).await {
        // Joining an invite that says it's a direct message files it with
        // the direct messages.
        match room.join().await {
            Ok(()) => {
                joined += 1;
                if let Err(e) = not_with(client, &room, from).await {
                    warn!(room_id = %room.room_id(), "couldn't file the direct message with the right person: {e}");
                }
            }
            Err(e) => {
                warn!(room_id = %room.room_id(), "couldn't accept the old account's invite: {e}");
                failed += 1;
            }
        }
    }
    (joined, failed)
}

/// Joining a direct message's invite files it with everyone in it, the old
/// account too; it's a conversation with the others.
async fn not_with(client: &matrix_sdk::Client, room: &Room, from: &[String]) -> matrix_sdk::Result<()> {
    use matrix_sdk::ruma::events::direct::DirectEventContent;
    use matrix_sdk::ruma::events::GlobalAccountDataEventType;
    // From the server: what joining just wrote isn't synced yet.
    let Some(raw) = client.account().fetch_account_data(GlobalAccountDataEventType::Direct).await? else {
        return Ok(());
    };
    let mut content: DirectEventContent = raw.deserialize_as_unchecked()?;
    let mut changed = false;
    for (user, rooms) in content.iter_mut() {
        if from.iter().any(|f| f == user.as_str()) && rooms.iter().any(|r| r == room.room_id()) {
            rooms.retain(|r| r != room.room_id());
            changed = true;
        }
    }
    content.retain(|_, rooms| !rooms.is_empty());
    if changed {
        client.account().set_account_data(content).await?;
    }
    Ok(())
}
