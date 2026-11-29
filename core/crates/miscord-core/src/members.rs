//! Channel member lists, grouped by role.

use matrix_sdk::ruma::events::room::power_levels::UserPowerLevel;
use matrix_sdk::{Client, RoomMemberships};
use miscord_model::members::{Member, MemberGroup, Power, group_members, member_role};
use miscord_model::roles::RolesConfig;

use crate::session::{Error, Result};

/// Joined members of `room_id`, grouped by role. `roles` are those of the
/// room's server, which name the groups; without them, groups come from
/// power levels alone. The first call for a room may fetch the member list.
pub async fn member_groups(client: &Client, room_id: &str, roles: Option<&RolesConfig>) -> Result<Vec<MemberGroup>> {
    let parsed = matrix_sdk::ruma::OwnedRoomId::try_from(room_id)?;
    let room = client.get_room(&parsed).ok_or_else(|| Error::UnknownRoom(room_id.to_owned()))?;
    let creators = room.creators().unwrap_or_default();

    let members = room
        .members(RoomMemberships::JOIN)
        .await?
        .into_iter()
        .map(|m| {
            let power = match m.power_level() {
                UserPowerLevel::Infinite => Power::Infinite,
                UserPowerLevel::Int(level) => Power::Level(level.into()),
                _ => Power::Level(0),
            };
            // Before room version 12 the creator can be demoted; only count
            // them as the owner while they still hold admin power.
            let creator = creators.iter().any(|c| c == m.user_id())
                && matches!(power, Power::Infinite | Power::Level(100..));
            Member {
                user_id: m.user_id().to_string(),
                name: m.name().to_owned(),
                avatar_url: m.avatar_url().map(|u| u.to_string()),
                role: member_role(roles, m.user_id().as_str(), power, creator),
            }
        })
        .collect();
    Ok(group_members(members))
}
