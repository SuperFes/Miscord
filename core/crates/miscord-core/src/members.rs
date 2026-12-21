//! Channel member lists, grouped by role.

use std::collections::HashMap;

use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState;
use matrix_sdk::ruma::events::StateEventType;
use matrix_sdk::ruma::events::room::power_levels::UserPowerLevel;
use matrix_sdk::{Client, RoomMemberships};
use miscord_model::members::{Member, MemberGroup, NameColor, Power, group_members, member_role};
use miscord_model::roles::RolesConfig;

use crate::session::{Error, Result};

/// Joined members of `room_id`, grouped by role. `roles` are those of the
/// room's server, which name the groups; without them, groups come from
/// power levels alone. The first call for a room may fetch the member list.
pub async fn member_groups(
    client: &Client,
    room_id: &str,
    server_id: Option<&str>,
    roles: Option<&RolesConfig>,
) -> Result<Vec<MemberGroup>> {
    let parsed = matrix_sdk::ruma::OwnedRoomId::try_from(room_id)?;
    let room = client.get_room(&parsed).ok_or_else(|| Error::UnknownRoom(room_id.to_owned()))?;
    let creators = room.creators().unwrap_or_default();

    let joined = room.members(RoomMemberships::JOIN).await?;
    // A colour in the channel, else the one in the server, which is there
    // before a newly joined channel has caught up.
    let mut looks = match server_id
        .and_then(|id| matrix_sdk::ruma::OwnedRoomId::try_from(id).ok())
        .and_then(|id| client.get_room(&id))
    {
        Some(space) if space.room_id() != room.room_id() => member_looks(&space).await,
        _ => HashMap::new(),
    };
    looks.extend(member_looks(&room).await);
    // Kicks and bans go through the server, by its power levels.
    let me = room.own_user_id().to_owned();
    let levels = match server_id
        .and_then(|id| matrix_sdk::ruma::OwnedRoomId::try_from(id).ok())
        .and_then(|id| client.get_room(&id))
    {
        Some(space) => space.power_levels().await.ok(),
        None => None,
    };
    // Timeouts are written into power levels, which needs the power to
    // change roles.
    let may_time_out = levels.as_ref().is_some_and(|l| {
        l.user_can_send_state(&me, StateEventType::from(miscord_model::roles::ROLES_EVENT_TYPE))
    });
    let now = miscord_model::roles::now_ms();
    // Discord people brought over, and who of them have moved here since.
    let moved = match server_id.and_then(|id| matrix_sdk::ruma::OwnedRoomId::try_from(id).ok()) {
        Some(space) if joined.iter().any(|m| crate::discord_bridge::is_ghost(m.user_id().as_str())) => {
            crate::discord_bridge::moved_people(client, &space).await
        }
        _ => Default::default(),
    };
    let members = joined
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
                name_color: looks.get(m.user_id().as_str()).and_then(|l| l.0.clone()),
                label: looks.get(m.user_id().as_str()).and_then(|l| l.1.clone()),
                can_kick: levels.as_ref().is_some_and(|l| m.user_id() != me && l.user_can_kick_user(&me, m.user_id())),
                can_ban: levels.as_ref().is_some_and(|l| m.user_id() != me && l.user_can_ban_user(&me, m.user_id())),
                can_timeout: may_time_out
                    && levels.as_ref().is_some_and(|l| m.user_id() != me && l.user_can_kick_user(&me, m.user_id())),
                timed_out_until: roles.and_then(|r| r.timed_out(m.user_id().as_str(), now)),
                now_known_as: moved.get(m.user_id().as_str()).cloned(),
            }
        })
        .collect();
    Ok(group_members(members))
}

/// The name colours members picked for this room (MSC4522) and the labels
/// they put on themselves, from their member events, by user ID; only
/// those with either.
async fn member_looks(room: &matrix_sdk::Room) -> HashMap<String, (Option<NameColor>, Option<String>)> {
    let Ok(events) = room.get_state_events(StateEventType::RoomMember).await else {
        return HashMap::new();
    };
    events
        .into_iter()
        .filter_map(|raw| {
            let json = match raw {
                RawAnySyncOrStrippedState::Sync(raw) => raw.json().get().to_owned(),
                RawAnySyncOrStrippedState::Stripped(raw) => raw.json().get().to_owned(),
            };
            let event: serde_json::Value = serde_json::from_str(&json).ok()?;
            let user = event.get("state_key")?.as_str()?.to_owned();
            let content = event.get("content")?;
            let color = crate::profiles::member_name_color(content);
            let label = crate::profiles::ServerProfile::extras_of(content).label;
            (color.is_some() || label.is_some()).then_some((user, (color, label)))
        })
        .collect()
}

/// The name colour we picked for this room alone.
pub async fn own_name_color(room: &matrix_sdk::Room) -> Option<NameColor> {
    let raw = room.get_state_event(StateEventType::RoomMember, room.own_user_id().as_str()).await.ok()??;
    let RawAnySyncOrStrippedState::Sync(raw) = raw else { return None };
    let event: serde_json::Value = serde_json::from_str(raw.json().get()).ok()?;
    crate::profiles::member_name_color(event.get("content")?)
}
