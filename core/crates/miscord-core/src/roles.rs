//! A server's roles: names, colours and permissions in its
//! `com.miscord.roles` event, compiled into each room's power levels, and
//! a hidden room per role that its members are in.
//!
//! The role room is how a role opens a private channel: the channel is
//! restricted to the role room's members, which every Matrix client and
//! server understands. Having the role means being in the room; Miscord
//! accepts the invite by itself and joins the channels the role opens.
//! The server's admins are in every role room too, so they can add people.
//! Miscord keeps them there: whenever an admin's Miscord sees the server's
//! power levels change, it adds new admins to the role rooms (with the
//! power to hand the role out) and takes out those who aren't admins any
//! more and don't hold the role.

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::sync::Mutex;

use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState;
use matrix_sdk::ruma::api::client::room::create_room::v3::{CreationContent, Request as CreateRoom, RoomPreset};
use matrix_sdk::ruma::events::StateEventType;
use matrix_sdk::ruma::events::room::power_levels::UserPowerLevel;
use matrix_sdk::ruma::room::RoomType;
use matrix_sdk::ruma::serde::Raw;
use matrix_sdk::ruma::{OwnedRoomId, OwnedUserId, RoomId};
use matrix_sdk::{Client, Room, RoomMemberships, RoomState};
use miscord_model::roles::{
    ChannelOverrides, OVERRIDES_EVENT_TYPE, PowerLevels, ROLE_ROOM_TYPE, ROLES_EVENT_TYPE, RolesConfig,
};
use serde_json::{Map, Value, json};
use tracing::{debug, warn};

use crate::session::Result;

type Content = Map<String, Value>;

/// On roles a bridge wrote (the Discord bridge's guide), which it can't
/// write into power levels itself: a keyholder's Miscord does.
pub const FROM_BRIDGE: &str = "com.miscord.from_bridge";

/// Whether `room` is a role room, which no room list shows.
pub fn is_role_room(room: &Room) -> bool {
    room.room_type().is_some_and(|t| t.to_string() == ROLE_ROOM_TYPE)
}

/// A state event's content from the store, when it has one.
async fn stored(room: &Room, event_type: &str) -> Option<Content> {
    let raw = room
        .get_state_event(StateEventType::from(event_type), "")
        .await
        .ok()??;
    let json = match raw {
        RawAnySyncOrStrippedState::Sync(raw) => raw.json().get().to_owned(),
        RawAnySyncOrStrippedState::Stripped(raw) => raw.json().get().to_owned(),
    };
    match serde_json::from_str::<Value>(&json).ok()?.get_mut("content")?.take() {
        Value::Object(map) => Some(map),
        _ => None,
    }
}

/// A server's roles straight from the homeserver; none when it has no event.
pub async fn fetch(client: &Client, server: &RoomId) -> Result<RolesConfig> {
    use matrix_sdk::ruma::api::client::state::get_state_event_for_key;
    let request = get_state_event_for_key::v3::Request::new(server.to_owned(), ROLES_EVENT_TYPE.into(), String::new());
    match client.send(request).await {
        Ok(response) => Ok(serde_json::from_str(response.event_or_content.get()).unwrap_or_default()),
        Err(e) if e.client_api_error_kind() == Some(&matrix_sdk::ruma::api::error::ErrorKind::NotFound) => {
            Ok(RolesConfig::default())
        }
        Err(e) => Err(e.into()),
    }
}

/// A channel's permission overrides straight from the homeserver; none
/// when it has no event.
pub async fn fetch_overrides(client: &Client, room: &RoomId) -> Result<ChannelOverrides> {
    use matrix_sdk::ruma::api::client::state::get_state_event_for_key;
    let request = get_state_event_for_key::v3::Request::new(room.to_owned(), OVERRIDES_EVENT_TYPE.into(), String::new());
    match client.send(request).await {
        Ok(response) => Ok(serde_json::from_str(response.event_or_content.get()).unwrap_or_default()),
        Err(e) if e.client_api_error_kind() == Some(&matrix_sdk::ruma::api::error::ErrorKind::NotFound) => {
            Ok(ChannelOverrides::default())
        }
        Err(e) => Err(e.into()),
    }
}

/// Saves `channel`'s overrides (dropping empty ones) and writes them, with
/// `server`'s roles, into its power levels. Returns where a role gets a
/// permission it's denied, or lacks one it's allowed, because Matrix gives
/// each person one level.
pub async fn set_overrides(
    server: &Room,
    channel: &Room,
    config: &RolesConfig,
    overrides: &ChannelOverrides,
) -> Result<Vec<miscord_model::roles::Warning>> {
    let overrides = ChannelOverrides {
        overrides: overrides
            .overrides
            .iter()
            .filter(|o| !(o.allow.is_empty() && o.deny.is_empty()))
            .cloned()
            .collect(),
    };
    channel.send_state_event_raw(OVERRIDES_EVENT_TYPE, "", serde_json::to_value(&overrides)?).await?;
    let keyholders = keyholders(server).await;
    apply_to_with(config, &keyholders, channel, Some(&overrides)).await?;
    let touched = overrides.overrides.iter().fold(miscord_model::roles::Permissions::empty(), |acc, o| acc | o.allow | o.deny);
    let old = read_levels(&stored(channel, "m.room.power_levels").await.unwrap_or_default());
    Ok(config
        .compile(&overrides, &old)
        .warnings
        .into_iter()
        .filter(|w| matches!(w, miscord_model::roles::Warning::ImpliedPermission { permission, .. } if touched.intersects(*permission)))
        .collect())
}

pub(crate) async fn save(server: &Room, config: &RolesConfig) -> Result<()> {
    server
        .send_state_event_raw(ROLES_EVENT_TYPE, "", serde_json::to_value(config)?)
        .await?;
    Ok(())
}

/// Servers' roles, fetched once since sliding sync doesn't bring the event,
/// then followed from sync and our own changes.
#[derive(Default)]
pub struct RolesCache {
    roles: Mutex<HashMap<String, RolesConfig>>,
    /// Power level changes already followed: sync can bring one twice.
    levels_seen: Mutex<HashSet<String>>,
}

impl RolesCache {
    pub fn get(&self, server_id: &str) -> Option<RolesConfig> {
        self.roles.lock().unwrap().get(server_id).cloned()
    }

    pub fn set(&self, server_id: &str, config: RolesConfig) {
        self.roles.lock().unwrap().insert(server_id.to_owned(), config);
    }

    /// Fetches the roles of `servers` not asked about yet.
    pub async fn fill(&self, client: &Client, servers: &[String]) {
        let missing: Vec<&String> = {
            let roles = self.roles.lock().unwrap();
            servers.iter().filter(|id| !roles.contains_key(*id)).collect()
        };
        let fetches = missing.into_iter().map(|id| async move {
            let room_id = OwnedRoomId::try_from(id.as_str()).ok()?;
            match fetch(client, &room_id).await {
                Ok(config) => Some((id.clone(), config)),
                Err(e) => {
                    debug!(%id, "couldn't fetch the server's roles: {e}");
                    None
                }
            }
        });
        for (id, config) in futures_util::future::join_all(fetches).await.into_iter().flatten() {
            self.set(&id, config);
        }
    }

    /// Follows a `com.miscord.roles` event that sync brought.
    pub fn handle_event(&self, room_id: &RoomId, json: &str) {
        // Every event in every room comes here: most aren't parsed at all.
        if !json.contains(ROLES_EVENT_TYPE) {
            return;
        }
        let Ok(event) = serde_json::from_str::<Value>(json) else {
            return;
        };
        if event.get("type").and_then(|t| t.as_str()) != Some(ROLES_EVENT_TYPE)
            || event.get("state_key").and_then(|k| k.as_str()) != Some("")
        {
            return;
        }
        let config = event
            .get("content")
            .and_then(|c| serde_json::from_value(c.clone()).ok())
            .unwrap_or_default();
        self.set(room_id.as_str(), config);
    }

    /// The server's roles when `json` is a new change to the power levels
    /// of a server with role rooms, whose keyholders may have changed.
    pub fn power_levels_changed(&self, room_id: &RoomId, json: &str) -> Option<RolesConfig> {
        if !json.contains("m.room.power_levels") {
            return None;
        }
        let event = serde_json::from_str::<Value>(json).ok()?;
        if event.get("type")?.as_str()? != "m.room.power_levels" || !event.get("state_key")?.as_str()?.is_empty() {
            return None;
        }
        let config = self.get(room_id.as_str()).filter(|c| c.roles.iter().any(|r| r.room.is_some()))?;
        let id = event.get("event_id")?.as_str()?.to_owned();
        self.levels_seen.lock().unwrap().insert(id).then_some(config)
    }

    /// The server's roles when `json` is a new `com.miscord.roles` that a
    /// bridge wrote (marked [`FROM_BRIDGE`]), for its keyholders to write
    /// into power levels.
    pub fn from_bridge(&self, json: &str) -> Option<RolesConfig> {
        if !json.contains(ROLES_EVENT_TYPE) || !json.contains(FROM_BRIDGE) {
            return None;
        }
        let event = serde_json::from_str::<Value>(json).ok()?;
        if event.get("type")?.as_str()? != ROLES_EVENT_TYPE
            || !event.get("state_key")?.as_str()?.is_empty()
            || event.get("content")?.get(FROM_BRIDGE)?.as_bool() != Some(true)
        {
            return None;
        }
        let config = serde_json::from_value(event.get("content")?.clone()).ok()?;
        let id = event.get("event_id")?.as_str()?.to_owned();
        self.levels_seen.lock().unwrap().insert(id).then_some(config)
    }

    /// Role rooms of `servers`: room ID → server ID.
    pub fn role_rooms<'a>(&self, servers: impl Iterator<Item = &'a str>) -> HashMap<String, String> {
        let roles = self.roles.lock().unwrap();
        servers
            .filter_map(|s| roles.get(s).map(|c| (s, c)))
            .flat_map(|(s, c)| {
                c.roles
                    .iter()
                    .filter_map(move |r| Some((r.room.clone()?, s.to_owned())))
            })
            .collect()
    }
}

/// A new, hidden room for a role in `server`, with the server's admins
/// invited so any of them can hand the role out.
pub async fn create_role_room(client: Client, server: Room, name: String) -> Result<Room> {
    let mut request = CreateRoom::new();
    request.preset = Some(RoomPreset::PrivateChat);
    request.name = Some(name.trim().to_owned());
    request.topic = Some(format!(
        "Who has the {} role in {}",
        name.trim(),
        server.name().unwrap_or_default()
    ));
    let mut creation = CreationContent::new();
    creation.room_type = Some(RoomType::from(ROLE_ROOM_TYPE));
    request.creation_content = Some(Raw::new(&creation)?);
    // Nobody talks in it; only admins change who's in it.
    request.power_level_content_override =
        Some(Raw::new(&json!({ "events_default": 100, "invite": 100, "kick": 100 }))?.cast_unchecked());
    let room = client.create_room(request).await?;
    let me = server.own_user_id().as_str();
    for admin in keyholders(&server).await.into_keys().filter(|k| k != me) {
        let Ok(admin) = OwnedUserId::try_from(admin) else { continue };
        if let Err(e) = room.invite_user_by_id(&admin).await {
            warn!(%admin, "couldn't give an admin the role room: {e}");
        }
    }
    Ok(room)
}

/// The creators Matrix keeps above the power levels, who mustn't be listed
/// in them: from room version 12. Before, a creator's power is their entry
/// there like anyone's, and taking it out would leave them with nothing.
fn privileged_creators(room: &Room, levels: &matrix_sdk::ruma::events::room::power_levels::RoomPowerLevels) -> Vec<String> {
    room.creators()
        .unwrap_or_default()
        .into_iter()
        .filter(|c| matches!(levels.for_user(c), UserPowerLevel::Infinite))
        .map(|c| c.to_string())
        .collect()
}

/// Who in `server` may change its roles, with their level there: its
/// creators and everyone who may send `com.miscord.roles`, us included.
pub async fn keyholders(server: &Room) -> BTreeMap<String, i64> {
    let mut keyholders = BTreeMap::new();
    let Ok(levels) = server.power_levels().await else {
        return keyholders;
    };
    for creator in privileged_creators(server, &levels) {
        keyholders.insert(creator, 100);
    }
    for (user, level) in &levels.users {
        if levels.user_can_send_state(user, StateEventType::from(ROLES_EVENT_TYPE)) {
            keyholders.entry(user.to_string()).or_insert(i64::from(*level));
        }
    }
    keyholders
}

/// Puts the right people in each role room: the role's holders and the
/// server's keyholders. Invites who's missing and takes out the rest, as
/// far as we may; failures are logged. A pickable role's room is left to
/// who picked it, keyholders aside: being there is how a member picks it.
pub async fn sync_role_rooms(config: &RolesConfig, keyholders: &BTreeMap<String, i64>, role_rooms: &[Room]) {
    for room in role_rooms {
        let Some(role) = config.role_by_room(room.room_id().as_str()) else {
            continue;
        };
        // A pickable role's room is who picked it: only keyholders are
        // brought in, and nobody is taken out.
        let holders = if role.pickable { Vec::new() } else { config.holders(&role.id) };
        let want: BTreeSet<String> = keyholders.keys().cloned().chain(holders).collect();
        let members = match room.members(RoomMemberships::JOIN | RoomMemberships::INVITE).await {
            Ok(members) => members,
            Err(e) => {
                warn!(room = %room.room_id(), "couldn't list the role room's members: {e}");
                continue;
            }
        };
        let have: BTreeSet<String> = members.iter().map(|m| m.user_id().to_string()).collect();
        let me = room.own_user_id().as_str();
        for user in want.difference(&have) {
            let Ok(user) = OwnedUserId::try_from(user.as_str()) else { continue };
            if let Err(e) = room.invite_user_by_id(&user).await {
                warn!(%user, room = %room.room_id(), "couldn't add them to the role room: {e}");
            }
        }
        if role.pickable {
            continue;
        }
        for user in have.difference(&want).filter(|u| *u != me) {
            let Ok(user) = OwnedUserId::try_from(user.as_str()) else { continue };
            if let Err(e) = room.kick_user(&user, None).await {
                warn!(%user, room = %room.room_id(), "couldn't take them out of the role room: {e}");
            }
        }
    }
}

/// Follows a change to `server`'s power levels when we're one of its
/// keyholders: new admins get the role rooms, former ones lose them.
pub async fn follow_power_levels(server: Room, config: RolesConfig) {
    let keyholders = keyholders(&server).await;
    if !keyholders.contains_key(server.own_user_id().as_str()) {
        return;
    }
    let client = server.client();
    let role_rooms: Vec<Room> = config
        .roles
        .iter()
        .filter_map(|r| client.get_room(&OwnedRoomId::try_from(r.room.as_deref()?).ok()?))
        .filter(|r| r.state() == RoomState::Joined)
        .collect();
    apply(&config, &keyholders, &role_rooms).await;
    sync_role_rooms(&config, &keyholders, &role_rooms).await;
}

/// Writes roles a bridge wrote into the power levels of everything of
/// `server` we're in (its categories, their channels, its role rooms), and
/// brings the role rooms' members in line, when we're one of its
/// keyholders. Nothing changes where nothing needs to.
pub async fn apply_brought(server: Room, config: RolesConfig) {
    let keyholders = keyholders(&server).await;
    if !keyholders.contains_key(server.own_user_id().as_str()) {
        return;
    }
    let client = server.client();
    let joined = |id: &str| {
        OwnedRoomId::try_from(id)
            .ok()
            .and_then(|id| client.get_room(&id))
            .filter(|r| r.state() == RoomState::Joined)
    };
    let mut rooms: Vec<Room> = Vec::new();
    let mut parents = vec![server.clone()];
    while let Some(parent) = parents.pop() {
        for child in space_children(&parent).await {
            let Some(room) = joined(&child) else { continue };
            if rooms.iter().any(|r| r.room_id() == room.room_id()) || room.room_id() == server.room_id() {
                continue;
            }
            if room.is_space() {
                parents.push(room.clone());
            }
            rooms.push(room);
        }
    }
    let role_rooms: Vec<Room> = config.roles.iter().filter_map(|r| joined(r.room.as_deref()?)).collect();
    apply(&config, &keyholders, std::slice::from_ref(&server)).await;
    apply(&config, &keyholders, &rooms).await;
    apply(&config, &keyholders, &role_rooms).await;
    sync_role_rooms(&config, &keyholders, &role_rooms).await;
}

/// The rooms a space links to, from the store.
async fn space_children(space: &Room) -> Vec<String> {
    let Ok(events) = space.get_state_events(StateEventType::SpaceChild).await else {
        return Vec::new();
    };
    events
        .into_iter()
        .filter_map(|raw| {
            let json = match raw {
                RawAnySyncOrStrippedState::Sync(raw) => raw.json().get().to_owned(),
                RawAnySyncOrStrippedState::Stripped(raw) => raw.json().get().to_owned(),
            };
            let event: Value = serde_json::from_str(&json).ok()?;
            // A link without `via` is a link taken away.
            event["content"]["via"].as_array().filter(|v| !v.is_empty())?;
            event["state_key"].as_str().map(str::to_owned)
        })
        .collect()
}

/// Saves `config` and writes it into the power levels of `rooms`: the
/// server, its categories and channels, and its role rooms, whose members
/// are then brought in line.
pub async fn save_and_apply(server: &Room, config: &RolesConfig, rooms: &[Room]) -> Result<()> {
    save(server, config).await?;
    let keyholders = keyholders(server).await;
    apply(config, &keyholders, std::slice::from_ref(server)).await;
    apply(config, &keyholders, rooms).await;
    let role_rooms: Vec<Room> = rooms.iter().filter(|r| is_role_room(r)).cloned().collect();
    sync_role_rooms(config, &keyholders, &role_rooms).await;
    Ok(())
}

/// Writes the roles into each room's power levels, where we may and
/// they change. Failures are logged and the rest carry on. `keyholders`
/// are the server's, who get the power to hand roles out in role rooms.
pub async fn apply(config: &RolesConfig, keyholders: &BTreeMap<String, i64>, rooms: &[Room]) {
    for room in rooms {
        if let Err(e) = apply_to(config, keyholders, room).await {
            warn!(room = %room.room_id(), "couldn't write roles into power levels: {e}");
        }
    }
}

fn int(v: Option<&Value>) -> Option<i64> {
    match v? {
        Value::Number(n) => n.as_i64(),
        Value::String(s) => s.parse().ok(),
        _ => None,
    }
}

fn int_map(v: Option<&Value>) -> std::collections::BTreeMap<String, i64> {
    v.and_then(Value::as_object)
        .map(|m| m.iter().filter_map(|(k, v)| Some((k.clone(), int(Some(v))?))).collect())
        .unwrap_or_default()
}

/// The fields Miscord manages, from a power levels event's content.
fn read_levels(content: &Content) -> PowerLevels {
    let d = PowerLevels::default();
    let get = |key: &str, default: i64| int(content.get(key)).unwrap_or(default);
    PowerLevels {
        users: int_map(content.get("users")),
        users_default: get("users_default", d.users_default),
        events: int_map(content.get("events")),
        events_default: get("events_default", d.events_default),
        state_default: get("state_default", d.state_default),
        ban: get("ban", d.ban),
        kick: get("kick", d.kick),
        redact: get("redact", d.redact),
        invite: get("invite", d.invite),
        notifications_room: content
            .get("notifications")
            .and_then(|n| int(n.get("room")))
            .unwrap_or(d.notifications_room),
    }
}

/// `new` within what we may do as `mine`: we can't touch anyone at or
/// above our own level, set anyone above it, or move a threshold that's
/// above it. Room creators (room version 12) aren't listed at all.
fn limit(old: &PowerLevels, new: &PowerLevels, me: &str, mine: i64, creators: &[String]) -> PowerLevels {
    let mut out = new.clone();
    let level = |pl: &PowerLevels, user: &str| pl.users.get(user).copied().unwrap_or(pl.users_default);
    let users: BTreeSet<&String> = old.users.keys().chain(new.users.keys()).collect();
    for user in users {
        let keep = user == me || level(old, user) >= mine || level(new, user) > mine;
        if keep || creators.contains(user) {
            match old.users.get(user.as_str()) {
                Some(l) if !creators.contains(user) => out.users.insert(user.clone(), *l),
                _ => out.users.remove(user.as_str()),
            };
        }
    }
    let fix = |o: i64, n: &mut i64| {
        if o > mine || *n > mine {
            *n = o;
        }
    };
    fix(old.events_default, &mut out.events_default);
    fix(old.state_default, &mut out.state_default);
    fix(old.ban, &mut out.ban);
    fix(old.kick, &mut out.kick);
    fix(old.redact, &mut out.redact);
    fix(old.invite, &mut out.invite);
    fix(old.notifications_room, &mut out.notifications_room);
    for (ty, n) in out.events.iter_mut() {
        let o = old.events.get(ty).copied().unwrap_or(old.state_default);
        fix(o, n);
    }
    out
}

/// The power levels content with Miscord's fields replaced, the rest kept.
fn write_levels(mut content: Content, pl: &PowerLevels) -> Content {
    content.insert("users".into(), json!(pl.users));
    content.insert("users_default".into(), json!(pl.users_default));
    let mut events = content
        .get("events")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    for (ty, level) in &pl.events {
        events.insert(ty.clone(), json!(level));
    }
    content.insert("events".into(), Value::Object(events));
    for (key, value) in [
        ("events_default", pl.events_default),
        ("state_default", pl.state_default),
        ("ban", pl.ban),
        ("kick", pl.kick),
        ("redact", pl.redact),
        ("invite", pl.invite),
    ] {
        content.insert(key.into(), json!(value));
    }
    let mut notifications = content
        .get("notifications")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    notifications.insert("room".into(), json!(pl.notifications_room));
    content.insert("notifications".into(), Value::Object(notifications));
    content
}

async fn apply_to(config: &RolesConfig, keyholders: &BTreeMap<String, i64>, room: &Room) -> Result<()> {
    apply_to_with(config, keyholders, room, None).await
}

/// [`apply_to`], with the channel's overrides as given rather than as the
/// store has them (which lags behind a change we just made).
async fn apply_to_with(
    config: &RolesConfig,
    keyholders: &BTreeMap<String, i64>,
    room: &Room,
    overrides: Option<&ChannelOverrides>,
) -> Result<()> {
    let Ok(levels) = room.power_levels().await else {
        return Ok(());
    };
    let me = room.own_user_id();
    if !levels.user_can_send_state(me, StateEventType::RoomPowerLevels) {
        return Ok(());
    }
    let mine = match levels.for_user(me) {
        UserPowerLevel::Int(l) => i64::from(l),
        _ => i64::MAX,
    };
    let creators = privileged_creators(room, &levels);
    let content = stored(room, "m.room.power_levels").await.unwrap_or_default();
    let old = read_levels(&content);
    let overrides: ChannelOverrides = match (overrides, stored(room, OVERRIDES_EVENT_TYPE).await) {
        (Some(given), _) => given.clone(),
        (None, Some(c)) => serde_json::from_value(Value::Object(c)).unwrap_or_default(),
        (None, None) => ChannelOverrides::default(),
    };
    let mut new = config.compile(&overrides, &old).power_levels;
    if room.is_space() || is_role_room(room) {
        // Only admins post in a server, a category or a role room.
        new.events_default = old.events_default;
    }
    if is_role_room(room) {
        // Whoever may change roles adds and removes the role's members.
        let manage = new
            .events
            .get("m.room.power_levels")
            .copied()
            .unwrap_or(old.state_default);
        new.invite = manage;
        new.kick = manage;
        role_room_users(&mut new, config, keyholders, manage);
    }
    let new = limit(&old, &new, me.as_str(), mine, &creators);
    if new == old {
        return Ok(());
    }
    room.send_state_event_raw("m.room.power_levels", "", Value::Object(write_levels(content, &new)))
        .await?;
    Ok(())
}

/// A role room's power: its holders at their roles' levels, the server's
/// keyholders at least at `manage` so they can add and remove people, and
/// nobody else.
fn role_room_users(pl: &mut PowerLevels, config: &RolesConfig, keyholders: &BTreeMap<String, i64>, manage: i64) {
    pl.users.retain(|user, _| config.members.get(user).is_some_and(|roles| !roles.is_empty()));
    for (user, level) in keyholders {
        let entry = pl.users.entry(user.clone()).or_insert(0);
        *entry = (*entry).max(*level).max(manage);
    }
}

/// Rooms `user` can no longer get into once they only hold `kept` roles:
/// private rooms open only through role rooms they're not in, and rooms
/// open only through those, like a role-only category's channels.
pub fn lost_rooms(config: &RolesConfig, user: &str, rooms: &[(String, Vec<String>)]) -> Vec<String> {
    let mut lost: BTreeSet<String> = config
        .roles
        .iter()
        .filter(|r| !config.has_role(user, &r.id))
        .filter_map(|r| r.room.clone())
        .collect();
    let role_rooms = lost.clone();
    loop {
        let more: Vec<String> = rooms
            .iter()
            .filter(|(id, allow)| !lost.contains(id) && !allow.is_empty() && allow.iter().all(|a| lost.contains(a)))
            .map(|(id, _)| id.clone())
            .collect();
        if more.is_empty() {
            break;
        }
        lost.extend(more);
    }
    lost.into_iter().filter(|id| !role_rooms.contains(id)).collect()
}

/// Who's in a role room, joined or invited, as its homeserver has it now:
/// role rooms are hidden, so the store's list may be behind.
pub async fn role_room_members(client: &Client, room: &RoomId) -> Result<BTreeSet<String>> {
    use matrix_sdk::ruma::api::client::membership::get_member_events::v3::Request;
    use matrix_sdk::ruma::events::room::member::MembershipState;
    let response = client.send(Request::new(room.to_owned())).await?;
    Ok(response
        .chunk
        .iter()
        .filter_map(|event| event.deserialize().ok())
        .filter(|event| matches!(event.membership(), MembershipState::Join | MembershipState::Invite))
        .map(|event| event.state_key().to_string())
        .collect())
}

/// Opens a pickable role's room to everyone in `server`, or closes it to
/// invites again.
pub async fn open_role_room(room: &Room, server: &RoomId, open: bool) -> Result<()> {
    use matrix_sdk::ruma::events::room::join_rules::{AllowRule, JoinRule, RoomJoinRulesEventContent};
    let rule = if open {
        JoinRule::Restricted(matrix_sdk::ruma::events::room::join_rules::Restricted::new(vec![
            AllowRule::room_membership(server.to_owned()),
        ]))
    } else {
        JoinRule::Invite
    };
    room.send_state_event(RoomJoinRulesEventContent::new(rule)).await?;
    Ok(())
}

/// Joins what a role we were given opens: rooms in `server` restricted to
/// `role_room`, a category's suggested channels with it. Only when we hold
/// the role, not when we're in its room as an admin.
pub async fn take_role(client: &Client, server: &str, role_room: &str) -> Result<()> {
    let role_room_id = OwnedRoomId::try_from(role_room)?;
    client.join_room_by_id(&role_room_id).await?;
    let server_id = OwnedRoomId::try_from(server)?;
    let config = fetch(client, &server_id).await?;
    let me = client.user_id().ok_or(crate::session::Error::NotLoggedIn)?;
    if !config
        .role_by_room(role_room)
        .is_some_and(|r| config.has_role(me.as_str(), &r.id))
    {
        return Ok(());
    }
    join_opened(client, server, role_room).await
}

/// Joins the rooms in `server` that being in `role_room` opens, which we
/// aren't in yet.
pub async fn join_opened(client: &Client, server: &str, role_room: &str) -> Result<()> {
    let (rooms, _) = crate::snapshot::hierarchy(client, server).await?;
    let via = |id: &str| -> Vec<String> {
        rooms
            .iter()
            .flat_map(|r| &r.children)
            .filter(|l| l.room_id == id)
            .flat_map(|l| l.via.clone())
            .collect()
    };
    use miscord_model::spaces::{JoinRule, RoomKind};
    for room in rooms.iter().filter(|r| !r.joined) {
        let opened = matches!(&room.join_rule,
            JoinRule::Restricted { allow } | JoinRule::KnockRestricted { allow } if allow.iter().any(|a| a == role_room));
        let known = OwnedRoomId::try_from(room.room_id.as_str())
            .ok()
            .and_then(|id| client.get_room(&id))
            .is_some_and(|r| r.state() == matrix_sdk::RoomState::Joined);
        if !opened || known {
            continue;
        }
        let result = if room.kind == RoomKind::Space {
            crate::session::let_in(client, &room.room_id, true).await
        } else {
            let id = matrix_sdk::ruma::OwnedRoomOrAliasId::try_from(room.room_id.as_str())?;
            let servers = crate::session::parse_via(&via(&room.room_id))?;
            client
                .join_room_by_id_or_alias(&id, &servers)
                .await
                .map(|_| ())
                .map_err(Into::into)
        };
        if let Err(e) = result {
            warn!(room = %room.room_id, "couldn't join with a role: {e}");
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeMap;

    use miscord_model::roles::{Permissions, Role};

    use super::*;

    fn role(id: &str, room: &str) -> Role {
        Role {
            id: id.into(),
            name: id.into(),
            color: None,
            position: 1,
            permissions: Permissions::empty(),
            room: Some(room.into()),
            mentionable: false,
            manage_events: false,
            linked: None,
            pickable: false,
        }
    }

    #[test]
    fn losing_a_role_loses_what_only_it_opened() {
        let config = RolesConfig {
            roles: vec![role("mod", "!mods"), role("vip", "!vips"), role("dev", "!devs")],
            members: BTreeMap::from([("@u:x".to_string(), vec!["vip".to_string()])]),
            timeouts: Default::default(),
        };
        let rooms = vec![
            ("!modchat".to_string(), vec!["!mods".to_string()]),
            ("!lounge".to_string(), vec!["!mods".to_string(), "!vips".to_string()]),
            ("!staff".to_string(), vec!["!mods".to_string(), "!devs".to_string()]),
            ("!staff-chat".to_string(), vec!["!staff".to_string()]),
            ("!general".to_string(), vec!["!server".to_string()]),
            ("!secret".to_string(), vec![]),
        ];
        assert_eq!(
            lost_rooms(&config, "@u:x", &rooms),
            ["!modchat", "!staff", "!staff-chat"]
        );
    }

    #[test]
    fn we_never_change_those_at_or_above_us() {
        let old = PowerLevels {
            users: BTreeMap::from([("@me:x".into(), 50), ("@boss:x".into(), 100), ("@u:x".into(), 10)]),
            ..Default::default()
        };
        let mut new = old.clone();
        new.users = BTreeMap::from([("@me:x".into(), 10), ("@u:x".into(), 100), ("@v:x".into(), 20)]);
        new.ban = 100;
        new.kick = 20;
        let out = limit(&old, &new, "@me:x", 50, &["@creator:x".into()]);
        assert_eq!(
            out.users,
            BTreeMap::from([
                ("@me:x".into(), 50),
                ("@boss:x".into(), 100),
                ("@u:x".into(), 10),
                ("@v:x".into(), 20)
            ])
        );
        assert_eq!((out.ban, out.kick), (50, 20));
    }

    #[test]
    fn roles_from_a_bridge_are_followed_once() {
        let cache = RolesCache::default();
        let event = |id: &str, marked: bool| {
            json!({
                "type": ROLES_EVENT_TYPE, "state_key": "", "event_id": id,
                "content": {"roles": [], "members": {"@a:x": ["1"]}, FROM_BRIDGE: marked},
            })
            .to_string()
        };
        let config = cache.from_bridge(&event("$1", true)).expect("marked");
        assert_eq!(config.members["@a:x"], ["1"]);
        assert!(cache.from_bridge(&event("$1", true)).is_none(), "sync brought it twice");
        assert!(cache.from_bridge(&event("$2", false)).is_none(), "an admin's own");
    }

    #[test]
    fn role_rooms_give_power_to_holders_and_keyholders_only() {
        let config = RolesConfig {
            roles: vec![role("mods", "!mods")],
            members: BTreeMap::from([("@holder:x".into(), vec!["mods".into()]), ("@none:x".into(), vec![])]),
            timeouts: Default::default(),
        };
        let mut pl = PowerLevels {
            users: BTreeMap::from([("@demoted:x".into(), 100), ("@holder:x".into(), 50), ("@none:x".into(), 50)]),
            ..Default::default()
        };
        let keyholders = BTreeMap::from([("@admin:x".into(), 100), ("@roles-only:x".into(), 50)]);
        role_room_users(&mut pl, &config, &keyholders, 80);
        assert_eq!(
            pl.users,
            BTreeMap::from([("@admin:x".into(), 100), ("@holder:x".into(), 50), ("@roles-only:x".into(), 80)])
        );
    }

    #[test]
    fn power_levels_keep_what_miscord_doesnt_manage() {
        let content: Content = serde_json::from_value(json!({
            "users": { "@a:x": "100" },
            "events": { "m.room.tombstone": 100 },
            "notifications": { "room": 50, "other": 3 },
            "historical": 100,
        }))
        .unwrap();
        let mut pl = read_levels(&content);
        assert_eq!(pl.users["@a:x"], 100);
        pl.kick = 20;
        let out = write_levels(content, &pl);
        assert_eq!(out["historical"], 100);
        assert_eq!(out["events"]["m.room.tombstone"], 100);
        assert_eq!(out["notifications"]["other"], 3);
        assert_eq!(out["kick"], 20);
    }
}
