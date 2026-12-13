//! Room upgrades: a room replaced by a new one on a newer room version,
//! its `m.room.tombstone` pointing there.
//!
//! Following one: the server list shows an upgraded room's new version
//! once we're in it (see [`miscord_model::spaces::follow_upgrades`]), and
//! [`join_new_version`] gets us in. Making one: [`upgrade`] asks the
//! homeserver for the new room, then does what it doesn't: Miscord's own
//! state (roles, channel overrides, emoji packs, the server's look) goes
//! along, the servers a channel is in list the new one in its place, a
//! server's channels name the new server as their parent and let its
//! members in, and the members of an invite-only room are invited.

use matrix_sdk::ruma::api::client::discovery::get_capabilities;
use matrix_sdk::ruma::api::client::room::upgrade_room;
use matrix_sdk::ruma::api::client::state::get_state_events;
use matrix_sdk::ruma::events::room::join_rules::{AllowRule, JoinRule, RoomJoinRulesEventContent};
use matrix_sdk::ruma::events::space::child::SpaceChildEventContent;
use matrix_sdk::ruma::events::space::parent::SpaceParentEventContent;
use matrix_sdk::ruma::events::{StateEventType, StaticEventContent};
use matrix_sdk::ruma::{OwnedRoomId, OwnedServerName, RoomId, RoomVersionId};
use matrix_sdk::{Client, Room, RoomMemberships, RoomState};
use std::sync::Mutex;
use std::time::{Duration, Instant};

use serde_json::Value;
use tracing::{debug, info, warn};

use crate::session::{Error, Result};

/// The most members of an invite-only room invited to its new version.
const MOST_INVITED: usize = 500;

/// What a room's version is, and what can be done about it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct UpgradeInfo {
    pub version: String,
    /// The version to upgrade to: the homeserver's default for new rooms,
    /// when that's newer than this room's.
    pub recommended: Option<String>,
    /// We may upgrade it.
    pub can_upgrade: bool,
    /// The room it was upgraded from, when we're in that one: its history.
    pub predecessor: Option<String>,
    /// The room it was upgraded to.
    pub successor: Option<String>,
    /// We're in that one.
    pub successor_joined: bool,
}

/// How long the homeserver's default room version is kept.
const VERSION_KEPT: Duration = Duration::from_secs(60 * 60);

/// The homeserver's default version for new rooms, asked for at most
/// every [`VERSION_KEPT`].
#[derive(Debug, Default)]
pub struct DefaultVersion(Mutex<Option<(RoomVersionId, Instant)>>);

impl DefaultVersion {
    pub async fn get(&self, client: &Client) -> Option<RoomVersionId> {
        if let Some((version, at)) = &*self.0.lock().unwrap()
            && at.elapsed() < VERSION_KEPT
        {
            return Some(version.clone());
        }
        match client.send(get_capabilities::v3::Request::new()).await {
            Ok(response) => {
                let version = response.capabilities.room_versions.default;
                *self.0.lock().unwrap() = Some((version.clone(), Instant::now()));
                Some(version)
            }
            Err(e) => {
                debug!("no room versions from the homeserver: {e}");
                None
            }
        }
    }
}

/// `room`'s version, and its upgrades either way; `default` is the
/// homeserver's version for new rooms.
pub async fn info(client: &Client, room: &Room, default: Option<RoomVersionId>) -> UpgradeInfo {
    let version = room.version().unwrap_or(RoomVersionId::V1);
    let recommended = default.filter(|d| newer(d, &version)).map(|d| d.to_string());
    let joined = |id: &RoomId| client.get_room(id).is_some_and(|r| r.state() == RoomState::Joined);
    let successor = room.successor_room().map(|s| s.room_id);
    let predecessor = room
        .predecessor_room()
        .map(|p| p.room_id)
        .filter(|id| joined(id))
        .map(|id| id.to_string());
    UpgradeInfo {
        version: version.to_string(),
        recommended,
        can_upgrade: can_send(room, StateEventType::RoomTombstone).await,
        predecessor,
        successor_joined: successor.as_deref().is_some_and(joined),
        successor: successor.map(|id| id.to_string()),
    }
}

/// Whether `a` is a later room version than `b`: numbered ones by number,
/// and never an unnumbered (experimental) one.
fn newer(a: &RoomVersionId, b: &RoomVersionId) -> bool {
    let number = |v: &RoomVersionId| v.as_str().parse::<u32>().ok();
    matches!((number(a), number(b)), (Some(a), Some(b)) if a > b)
}

/// Joins the room `room` was upgraded to, through the servers `room` is on.
pub async fn join_new_version(client: &Client, room: &Room) -> Result<Room> {
    let successor = room
        .successor_room()
        .ok_or_else(|| Error::Invalid("it wasn't upgraded".into()))?;
    let via = room.route().await.unwrap_or_default();
    let joined = client
        .join_room_by_id_or_alias(
            &matrix_sdk::ruma::OwnedRoomOrAliasId::from(successor.room_id.clone()),
            &via,
        )
        .await?;
    info!(old = %room.room_id(), new = %successor.room_id, "joined a room's new version");
    Ok(joined)
}

/// Upgrades `room` to `version`, carrying over what the homeserver
/// doesn't; returns the new room's ID.
pub async fn upgrade(client: &Client, room: &Room, version: &str) -> Result<OwnedRoomId> {
    let version =
        RoomVersionId::try_from(version).map_err(|_| Error::Invalid(format!("not a room version: {version}")))?;
    if !can_send(room, StateEventType::RoomTombstone).await {
        return Err(Error::Invalid("you can't upgrade it".into()));
    }
    let old = room.room_id().to_owned();
    let response = client
        .send(upgrade_room::v3::Request::new(old.clone(), version.clone()))
        .await?;
    let new_id = response.replacement_room;
    info!(%old, new = %new_id, %version, "upgraded a room");
    // We're its creator, and in it; this waits for sync to bring it.
    let new = client.join_room_by_id(&new_id).await?;

    let state = all_state(client, &old).await?;
    carry_state(&new, &state).await;
    relist_in_parents(client, room, &new, &state).await;
    if room.is_space() {
        adopt_children(client, room, &new, &state).await;
    }
    if !matches!(
        room.join_rule(),
        Some(JoinRule::Public | JoinRule::Restricted(_) | JoinRule::KnockRestricted(_))
    ) {
        invite_members(room, &new).await;
    }
    Ok(new_id)
}

/// Every state event of `room`, as the homeserver has them: (type, state
/// key, content).
async fn all_state(client: &Client, room: &RoomId) -> Result<Vec<(String, String, Value)>> {
    let response = client.send(get_state_events::v3::Request::new(room.to_owned())).await?;
    Ok(response
        .room_state
        .iter()
        .filter_map(|raw| {
            let event: Value = raw.deserialize_as_unchecked().ok()?;
            Some((
                event["type"].as_str()?.to_owned(),
                event["state_key"].as_str()?.to_owned(),
                event.get("content").cloned().unwrap_or(Value::Null),
            ))
        })
        .collect())
}

/// Whether a state event goes along to the new version: Miscord's own,
/// emoji packs, and a space's links, which the homeserver leaves behind.
fn carried(event_type: &str) -> bool {
    event_type.starts_with("com.miscord.")
        || matches!(
            event_type,
            "im.ponies.room_emotes" | "m.room.image_pack" | "m.space.child" | "m.space.parent"
        )
}

fn is_empty(content: &Value) -> bool {
    content.as_object().is_none_or(|o| o.is_empty())
}

async fn carry_state(new: &Room, state: &[(String, String, Value)]) {
    let mut carried_count = 0;
    for (event_type, state_key, content) in state {
        if !carried(event_type) || is_empty(content) {
            continue;
        }
        match new.send_state_event_raw(event_type, state_key, content.clone()).await {
            Ok(_) => carried_count += 1,
            Err(e) => warn!(%event_type, %state_key, "couldn't carry state over to the new version: {e}"),
        }
    }
    debug!(new = %new.room_id(), carried_count, "carried state over");
}

/// The spaces `old` is in list `new` in its place, where we may change them.
async fn relist_in_parents(client: &Client, old: &Room, new: &Room, state: &[(String, String, Value)]) {
    let mut parents: Vec<OwnedRoomId> = state
        .iter()
        .filter(|(t, _, c)| t == SpaceParentEventContent::TYPE && !is_empty(c))
        .filter_map(|(_, key, _)| key.parse().ok())
        .collect();
    // Spaces that list it without it naming them.
    for space in client.joined_rooms().into_iter().filter(|r| r.is_space()) {
        if !parents.iter().any(|p| p == space.room_id())
            && crate::snapshot::children(&space)
                .await
                .iter()
                .any(|l| l.room_id == old.room_id().as_str())
        {
            parents.push(space.room_id().to_owned());
        }
    }
    for parent_id in parents {
        let Some(parent) = client.get_room(&parent_id) else {
            continue;
        };
        if parent.state() != RoomState::Joined || !can_send(&parent, StateEventType::SpaceChild).await {
            continue;
        }
        let link = parent
            .get_state_event(StateEventType::SpaceChild, old.room_id().as_str())
            .await
            .ok()
            .flatten()
            .and_then(|raw| content_of(&raw))
            .filter(|c| !is_empty(c));
        let Some(mut link) = link else { continue };
        link["via"] = serde_json::json!(via(client, new).await);
        let moved = async {
            parent
                .send_state_event_raw(SpaceChildEventContent::TYPE, new.room_id().as_str(), link)
                .await?;
            parent
                .send_state_event_raw(
                    SpaceChildEventContent::TYPE,
                    old.room_id().as_str(),
                    serde_json::json!({}),
                )
                .await?;
            Ok::<_, Error>(())
        };
        match moved.await {
            Ok(()) => info!(space = %parent_id, "listed the new version in its place"),
            Err(e) => warn!(space = %parent_id, "couldn't list the new version: {e}"),
        }
    }
}

/// A new server's channels name it as their parent, and let its members in
/// as they let the old one's, where we may change them.
async fn adopt_children(client: &Client, old: &Room, new: &Room, state: &[(String, String, Value)]) {
    let children: Vec<OwnedRoomId> = state
        .iter()
        .filter(|(t, _, c)| t == SpaceChildEventContent::TYPE && !is_empty(c))
        .filter_map(|(_, key, _)| key.parse().ok())
        .collect();
    let new_via = via(client, new).await;
    for child_id in children {
        let Some(child) = client.get_room(&child_id) else {
            continue;
        };
        if child.state() != RoomState::Joined {
            continue;
        }
        if can_send(&child, StateEventType::SpaceParent).await {
            let mut parent = SpaceParentEventContent::new(new_via.clone());
            parent.canonical = true;
            if let Err(e) = child.send_state_event_for_key(new.room_id(), parent).await {
                warn!(channel = %child_id, "couldn't name the new server as its parent: {e}");
            }
            // The old server isn't its home any more.
            if let Ok(Some(raw)) = child
                .get_state_event(StateEventType::SpaceParent, old.room_id().as_str())
                .await
                && let Some(mut content) = content_of(&raw).filter(|c| !is_empty(c))
            {
                content["canonical"] = false.into();
                let _ = child
                    .send_state_event_raw(SpaceParentEventContent::TYPE, old.room_id().as_str(), content)
                    .await;
            }
        }
        if can_send(&child, StateEventType::RoomJoinRules).await
            && let Some(rule) = let_in_too(child.join_rule(), old.room_id(), new.room_id())
            && let Err(e) = child.send_state_event(RoomJoinRulesEventContent::new(rule)).await
        {
            warn!(channel = %child_id, "couldn't let the new server's members in: {e}");
        }
    }
}

/// `rule`, letting members of `new` in wherever it lets `old`'s; none if
/// it doesn't, or already does.
fn let_in_too(rule: Option<JoinRule>, old: &RoomId, new: &RoomId) -> Option<JoinRule> {
    let add = |allow: &mut Vec<AllowRule>| {
        let names = |id: &RoomId| {
            allow
                .iter()
                .any(|a| matches!(a, AllowRule::RoomMembership(m) if m.room_id == id))
        };
        if names(old) && !names(new) {
            allow.push(AllowRule::room_membership(new.to_owned()));
            true
        } else {
            false
        }
    };
    match rule? {
        JoinRule::Restricted(mut r) => add(&mut r.allow).then_some(JoinRule::Restricted(r)),
        JoinRule::KnockRestricted(mut r) => add(&mut r.allow).then_some(JoinRule::KnockRestricted(r)),
        _ => None,
    }
}

/// Members of an invite-only room are asked into its new version.
async fn invite_members(old: &Room, new: &Room) {
    let members = match old.members(RoomMemberships::JOIN | RoomMemberships::INVITE).await {
        Ok(members) => members,
        Err(e) => return warn!("couldn't list who to invite to the new version: {e}"),
    };
    let me = old.own_user_id();
    for member in members.iter().filter(|m| m.user_id() != me).take(MOST_INVITED) {
        if let Err(e) = new.invite_user_by_id(member.user_id()).await {
            debug!(user = %member.user_id(), "couldn't invite to the new version: {e}");
        }
    }
}

async fn via(client: &Client, room: &Room) -> Vec<OwnedServerName> {
    let mut via = room.route().await.unwrap_or_default();
    if via.is_empty()
        && let Some(me) = client.user_id()
    {
        via.push(me.server_name().to_owned());
    }
    via
}

fn content_of(raw: &matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState) -> Option<Value> {
    use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState as S;
    let json = match raw {
        S::Sync(raw) => raw.json().get(),
        S::Stripped(raw) => raw.json().get(),
    };
    serde_json::from_str::<Value>(json)
        .ok()?
        .get_mut("content")
        .map(Value::take)
}

async fn can_send(room: &Room, event: StateEventType) -> bool {
    room.power_levels()
        .await
        .is_ok_and(|l| l.user_can_send_state(room.own_user_id(), event))
}

#[cfg(test)]
mod tests {
    use matrix_sdk::ruma::events::room::join_rules::Restricted;
    use matrix_sdk::ruma::room_id;

    use super::*;

    #[test]
    fn versions_compare_by_number() {
        assert!(newer(&RoomVersionId::V12, &RoomVersionId::V10));
        assert!(!newer(&RoomVersionId::V10, &RoomVersionId::V10));
        assert!(!newer(&RoomVersionId::V9, &RoomVersionId::V11));
        let experimental = RoomVersionId::try_from("org.example.12x").unwrap();
        assert!(!newer(&experimental, &RoomVersionId::V10));
    }

    #[test]
    fn channels_let_the_new_server_in_where_they_let_the_old() {
        let (old, new) = (room_id!("!old:x"), room_id!("!new:x"));
        let rule = JoinRule::Restricted(Restricted::new(vec![AllowRule::room_membership(old.to_owned())]));
        let Some(JoinRule::Restricted(r)) = let_in_too(Some(rule.clone()), old, new) else {
            panic!()
        };
        assert_eq!(r.allow.len(), 2);
        // Already, or not at all: nothing to change.
        assert!(let_in_too(Some(JoinRule::Restricted(r)), old, new).is_none());
        assert!(let_in_too(Some(JoinRule::Public), old, new).is_none());
        let elsewhere = JoinRule::Restricted(Restricted::new(vec![AllowRule::room_membership(
            room_id!("!role:x").to_owned(),
        )]));
        assert!(let_in_too(Some(elsewhere), old, new).is_none());
    }

    #[test]
    fn what_goes_along_to_the_new_version() {
        for t in [
            "com.miscord.roles",
            "com.miscord.overrides",
            "im.ponies.room_emotes",
            "m.space.child",
        ] {
            assert!(carried(t), "{t}");
        }
        for t in ["m.room.name", "m.room.power_levels", "m.room.member", "m.room.create"] {
            assert!(!carried(t), "{t}");
        }
    }
}
