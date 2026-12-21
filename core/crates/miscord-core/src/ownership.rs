//! What only a server's owners may do: delete it, and hand it on.
//!
//! Matrix rooms can't be deleted, so a deleted server or channel is closed
//! instead: nobody new can join, everyone we outrank is taken out, its
//! address and directory listing go, and we leave. Its members lose it, as
//! they would on Discord. An owner is anyone at power level 100, or a
//! creator in room version 12 and later, which keeps creators above
//! everyone.

use matrix_sdk::ruma::events::StateEventType;
use matrix_sdk::ruma::events::room::join_rules::{JoinRule, RoomJoinRulesEventContent};
use matrix_sdk::ruma::events::room::power_levels::UserPowerLevel;
use matrix_sdk::ruma::{Int, UserId};
use matrix_sdk::{Room, RoomMemberships};
use miscord_model::roles::{ChannelOverrides, PowerLevels, RolesConfig};
use tracing::warn;

use crate::session::{Error, Result};

const OWNER_LEVEL: i64 = 100;

/// Whether we own `room`: level 100 or more, or one of its creators.
pub async fn is_owner(room: &Room) -> bool {
    room.power_levels().await.is_ok_and(|l| match l.for_user(room.own_user_id()) {
        UserPowerLevel::Infinite => true,
        UserPowerLevel::Int(level) => i64::from(level) >= OWNER_LEVEL,
        _ => false,
    })
}

/// Closes `room` for good, telling those taken out `why`, and leaves it.
/// What we lack the power for is skipped: people at or above our level
/// stay, and keep it.
pub async fn close(room: &Room, why: &str) -> Result<()> {
    let me = room.own_user_id().to_owned();
    if let Ok(levels) = room.power_levels().await {
        let can = |event: StateEventType| levels.user_can_send_state(&me, event);
        if can(StateEventType::RoomJoinRules)
            && !matches!(room.join_rule(), Some(JoinRule::Invite))
            && let Err(e) = room.send_state_event(RoomJoinRulesEventContent::new(JoinRule::Invite)).await
        {
            warn!(room_id = %room.room_id(), "couldn't make it invite-only: {e}");
        }
        if room.canonical_alias().is_some()
            && can(StateEventType::RoomCanonicalAlias)
            && let Err(e) = crate::servers::set_address(room, None).await
        {
            warn!(room_id = %room.room_id(), "couldn't take its address away: {e}");
        }
        if crate::servers::listed(room).await
            && let Err(e) = crate::servers::set_listed(room, false).await
        {
            warn!(room_id = %room.room_id(), "couldn't take it out of the directory: {e}");
        }
        if let Err(e) = room.sync_members().await {
            warn!(room_id = %room.room_id(), "couldn't fetch its members: {e}");
        }
        let members = room.members(RoomMemberships::JOIN | RoomMemberships::INVITE | RoomMemberships::KNOCK).await?;
        for member in members.iter().filter(|m| m.user_id() != me && levels.user_can_kick_user(&me, m.user_id())) {
            if let Err(e) = room.kick_user(member.user_id(), Some(why)).await {
                warn!(room_id = %room.room_id(), user = %member.user_id(), "couldn't take them out: {e}");
            }
        }
    }
    room.leave().await?;
    Ok(())
}

/// Makes `to` an owner of `server` and `rooms` (its categories, channels
/// and role rooms), the server first: if that's refused, nothing changes.
/// With `step_down`, we then drop to the level our roles in `config` give
/// us, the server last, so we keep the power to finish.
pub async fn hand_over(
    server: &Room,
    rooms: &[Room],
    to: &UserId,
    step_down: bool,
    config: &RolesConfig,
) -> Result<()> {
    let me = server.own_user_id().to_owned();
    if to == me {
        return Err(Error::Invalid("it's already yours".into()));
    }
    if !is_owner(server).await {
        return Err(Error::Invalid("only the server's owners can hand it on".into()));
    }
    let levels = server.power_levels().await.map_err(matrix_sdk::Error::from)?;
    if step_down && levels.for_user(&me) == UserPowerLevel::Infinite {
        return Err(Error::Invalid(
            "you created this server, and Matrix keeps its creators above everyone, so you can't step down".into(),
        ));
    }
    let member = server.get_member(to).await?;
    if !member.is_some_and(|m| *m.membership() == matrix_sdk::ruma::events::room::member::MembershipState::Join) {
        return Err(Error::Invalid(format!("{to} isn't in the server")));
    }

    let owner = Int::from(OWNER_LEVEL as i32);
    server.update_power_levels(vec![(to, owner)]).await?;
    for room in rooms {
        if let Err(e) = raise(room, to, owner).await {
            warn!(room_id = %room.room_id(), "couldn't make them an owner here: {e}");
        }
    }
    if !step_down {
        return Ok(());
    }
    let level = Int::from(role_level(config, me.as_str()) as i32);
    for room in rooms {
        if is_owner(room).await
            && let Err(e) = room.update_power_levels(vec![(&me, level)]).await
        {
            warn!(room_id = %room.room_id(), "couldn't step down here: {e}");
        }
    }
    server.update_power_levels(vec![(&me, level)]).await?;
    Ok(())
}

/// Gives `user` `level` in `room` if they're below it and we may.
async fn raise(room: &Room, user: &UserId, level: Int) -> Result<()> {
    let levels = room.power_levels().await.map_err(matrix_sdk::Error::from)?;
    let below = match levels.for_user(user) {
        UserPowerLevel::Int(l) => l < level,
        _ => false,
    };
    if below && is_owner(room).await {
        room.update_power_levels(vec![(user, level)]).await?;
    }
    Ok(())
}

/// The level `user`'s roles alone give them; 0 with none.
fn role_level(config: &RolesConfig, user: &str) -> i64 {
    let compiled = config.compile(&ChannelOverrides::default(), &PowerLevels::default());
    compiled.power_levels.users.get(user).copied().unwrap_or(0)
}

#[cfg(test)]
mod tests {
    use super::*;
    use miscord_model::roles::{Permissions, Role};

    #[test]
    fn stepping_down_keeps_the_level_of_ones_roles() {
        let mut config = RolesConfig::default();
        config.roles.push(Role {
            id: "mods".into(),
            name: "Moderators".into(),
            color: None,
            position: 1,
            permissions: Permissions::KICK,
            room: None,
            mentionable: false,
            manage_events: false,
            linked: None,
            pickable: false,
        });
        config.members.insert("@old:x".into(), vec!["mods".into()]);
        assert_eq!(role_level(&config, "@old:x"), 10);
        assert_eq!(role_level(&config, "@nobody:x"), 0);
    }
}
