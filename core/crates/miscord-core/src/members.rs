//! Channel member lists, grouped by role.

use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState;
use matrix_sdk::ruma::events::StateEventType;
use matrix_sdk::ruma::events::room::power_levels::UserPowerLevel;
use matrix_sdk::{Client, Room, RoomMemberships};
use miscord_model::members::{Member, MemberGroup, Power, group_members, member_role};
use miscord_model::roles::{ROLES_EVENT_TYPE, RolesConfig};
use serde::Deserialize;

use crate::session::{Error, Result};

#[derive(Deserialize)]
struct StateContent<T> {
    content: T,
}

/// The server's `com.miscord.roles`, if it has one we can read.
async fn roles_config(server: &Room) -> Option<RolesConfig> {
    let raw = server.get_state_event(StateEventType::from(ROLES_EVENT_TYPE), "").await.ok()??;
    let json = match raw {
        RawAnySyncOrStrippedState::Sync(raw) => raw.json().get().to_owned(),
        RawAnySyncOrStrippedState::Stripped(raw) => raw.json().get().to_owned(),
    };
    serde_json::from_str::<StateContent<RolesConfig>>(&json).ok().map(|s| s.content)
}

/// Joined members of `room_id`, grouped by role. `server_id` is the space
/// whose Miscord roles name the groups; without it, groups come from power
/// levels alone. The first call for a room may fetch the member list.
pub async fn member_groups(client: &Client, room_id: &str, server_id: Option<&str>) -> Result<Vec<MemberGroup>> {
    let get = |id: &str| -> Result<Room> {
        let parsed = matrix_sdk::ruma::OwnedRoomId::try_from(id)?;
        client.get_room(&parsed).ok_or_else(|| Error::UnknownRoom(id.to_owned()))
    };
    let room = get(room_id)?;
    let roles = match server_id.map(get).transpose()? {
        Some(server) => roles_config(&server).await,
        None => None,
    };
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
                role: member_role(roles.as_ref(), m.user_id().as_str(), power, creator),
            }
        })
        .collect();
    Ok(group_members(members))
}
