//! Reads the matrix-sdk room store into [`RoomSnapshot`]s for the space model.

use matrix_sdk::deserialized_responses::RawSyncOrStrippedState;
use matrix_sdk::ruma::api::client::space::get_hierarchy;
use matrix_sdk::ruma::events::SyncStateEvent;
use matrix_sdk::ruma::events::space::child::SpaceChildEventContent;
use matrix_sdk::ruma::room::{AllowRule, JoinRule as RumaJoinRule, JoinRuleSummary, RoomType};
use matrix_sdk::ruma::{OwnedRoomId, UInt};
use matrix_sdk::notification_settings::NotificationSettings;
use matrix_sdk::{Client, Room, RoomState};
use miscord_model::spaces::{
    ChildLink, JoinRule, NotifyLevel, RoomKind, RoomSnapshot, Server, UnreadCounts, build_servers, orphan_rooms,
};
use serde::Serialize;

use crate::session::Result;

/// Room types we render as voice channels: MSC3417 call rooms and Element video rooms.
const VOICE_ROOM_TYPES: &[&str] = &["org.matrix.msc3417.call", "io.element.video"];

/// A room shown outside the server tree: a DM or a room in no space.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct RoomSummary {
    pub room_id: String,
    pub name: Option<String>,
    pub avatar_url: Option<String>,
    pub unread: UnreadCounts,
    pub notify: NotifyLevel,
}

impl From<&RoomSnapshot> for RoomSummary {
    fn from(r: &RoomSnapshot) -> Self {
        Self {
            room_id: r.room_id.clone(),
            name: r.name.clone(),
            avatar_url: r.avatar_url.clone(),
            unread: r.unread,
            notify: r.notify,
        }
    }
}

/// Everything the main window's left side needs.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize)]
pub struct ServerList {
    pub servers: Vec<Server>,
    /// Joined rooms outside any space, shown under "Home" alongside DMs.
    pub orphans: Vec<RoomSummary>,
    pub direct_messages: Vec<RoomSummary>,
}

fn kind(room_type: Option<RoomType>) -> RoomKind {
    match room_type {
        Some(RoomType::Space) => RoomKind::Space,
        Some(t) if VOICE_ROOM_TYPES.contains(&t.to_string().as_str()) => RoomKind::Voice,
        _ => RoomKind::Text,
    }
}

fn allowed_rooms(allow: &[AllowRule]) -> Vec<String> {
    allow
        .iter()
        .filter_map(|rule| match rule {
            AllowRule::RoomMembership(m) => Some(m.room_id.to_string()),
            _ => None,
        })
        .collect()
}

fn join_rule(room: &Room) -> JoinRule {
    match room.join_rule() {
        Some(RumaJoinRule::Public) => JoinRule::Public,
        Some(RumaJoinRule::Knock) => JoinRule::Knock,
        Some(RumaJoinRule::Private) => JoinRule::Private,
        Some(RumaJoinRule::Restricted(r)) => JoinRule::Restricted { allow: allowed_rooms(&r.allow) },
        Some(RumaJoinRule::KnockRestricted(r)) => JoinRule::KnockRestricted { allow: allowed_rooms(&r.allow) },
        _ => JoinRule::Invite,
    }
}

async fn children(room: &Room) -> Vec<ChildLink> {
    let Ok(events) = room.get_state_events_static::<SpaceChildEventContent>().await else {
        return Vec::new();
    };
    events
        .into_iter()
        .filter_map(|raw| match raw {
            RawSyncOrStrippedState::Sync(raw) => match raw.deserialize().ok()? {
                // An empty `via` means the child was removed from the space.
                SyncStateEvent::Original(ev) if ev.content.via.is_empty() => None,
                SyncStateEvent::Original(ev) => Some(ChildLink {
                    room_id: ev.state_key.to_string(),
                    via: ev.content.via.iter().map(|s| s.to_string()).collect(),
                    order: ev.content.order.map(|o| o.to_string()),
                    suggested: ev.content.suggested,
                    origin_server_ts: ev.origin_server_ts.0.into(),
                }),
                // A redacted child event has no `via` either.
                SyncStateEvent::Redacted(_) => None,
            },
            RawSyncOrStrippedState::Stripped(_) => None,
        })
        .collect()
}

pub async fn snapshot(room: &Room, settings: &NotificationSettings) -> RoomSnapshot {
    let kind = kind(room.room_type());
    // The server can't see mentions in encrypted rooms and counts every
    // message there; matrix-sdk counts those from the decrypted events.
    let (notifications, highlights) = if room.encryption_state().is_encrypted() {
        (room.num_unread_notifications(), room.num_unread_mentions())
    } else {
        let counts = room.unread_notification_counts();
        (counts.notification_count, counts.highlight_count)
    };
    RoomSnapshot {
        room_id: room.room_id().to_string(),
        // DMs and small rooms often have no explicit name; use the computed one.
        name: match room.display_name().await {
            Ok(name) => Some(name.to_string()),
            Err(_) => room.name(),
        },
        topic: room.topic(),
        avatar_url: room.avatar_url().map(|u| u.to_string()),
        kind,
        joined: room.state() == RoomState::Joined,
        is_direct: room.is_direct().await.unwrap_or(false),
        join_rule: join_rule(room),
        children: if kind == RoomKind::Space { children(room).await } else { Vec::new() },
        unread: UnreadCounts {
            notifications,
            highlights,
            has_unread: room.num_unread_messages() > 0 || room.is_marked_unread(),
        },
        notify: crate::notifications::room_level(settings, room).await,
    }
}

/// Snapshots of every room the client has state for.
pub async fn local_snapshots(client: &Client, settings: &NotificationSettings) -> Vec<RoomSnapshot> {
    let mut snapshots = Vec::new();
    for room in client.rooms() {
        snapshots.push(snapshot(&room, settings).await);
    }
    snapshots
}

/// Build the server list. `extra` describes rooms the client has no state
/// for, from [`hierarchy`]; rooms the client does know take precedence.
pub fn build_list(mut snapshots: Vec<RoomSnapshot>, extra: &[RoomSnapshot]) -> ServerList {
    let known: std::collections::BTreeSet<String> = snapshots.iter().map(|r| r.room_id.clone()).collect();
    snapshots.extend(extra.iter().filter(|r| !known.contains(&r.room_id)).cloned());
    ServerList {
        servers: build_servers(&snapshots),
        orphans: orphan_rooms(&snapshots).into_iter().map(Into::into).collect(),
        direct_messages: snapshots.iter().filter(|r| r.joined && r.is_direct).map(Into::into).collect(),
    }
}

fn summary_join_rule(rule: &JoinRuleSummary) -> JoinRule {
    let ids = |r: &matrix_sdk::ruma::room::RestrictedSummary| r.allowed_room_ids.iter().map(|id| id.to_string()).collect();
    match rule {
        JoinRuleSummary::Public => JoinRule::Public,
        JoinRuleSummary::Knock => JoinRule::Knock,
        JoinRuleSummary::Private => JoinRule::Private,
        JoinRuleSummary::Restricted(r) => JoinRule::Restricted { allow: ids(r) },
        JoinRuleSummary::KnockRestricted(r) => JoinRule::KnockRestricted { allow: ids(r) },
        _ => JoinRule::Invite,
    }
}

/// The rooms of a space as the server describes them, including ones we
/// haven't joined, so the channel list can name them. Rooms the user can't
/// see or join are left out by the server.
pub async fn hierarchy(client: &Client, space_id: &str) -> Result<Vec<RoomSnapshot>> {
    const MAX_PAGES: usize = 10;
    let space = OwnedRoomId::try_from(space_id)?;
    let mut rooms = Vec::new();
    let mut from = None;
    for _ in 0..MAX_PAGES {
        let mut request = get_hierarchy::v1::Request::new(space.clone());
        request.from = from.take();
        // Server → category → channel, plus one level that gets flattened.
        request.max_depth = Some(UInt::from(3u32));
        let response = client.send(request).await?;
        for chunk in response.rooms {
            let s = chunk.summary;
            let kind = kind(s.room_type.clone());
            let children = chunk
                .children_state
                .iter()
                .filter_map(|raw| raw.deserialize().ok())
                .filter(|ev| !ev.content.via.is_empty())
                .map(|ev| ChildLink {
                    room_id: ev.state_key.to_string(),
                    via: ev.content.via.iter().map(|v| v.to_string()).collect(),
                    order: ev.content.order.map(|o| o.to_string()),
                    suggested: ev.content.suggested,
                    origin_server_ts: ev.origin_server_ts.0.into(),
                })
                .collect();
            rooms.push(RoomSnapshot {
                room_id: s.room_id.to_string(),
                name: s.name.or_else(|| s.canonical_alias.map(|a| a.alias().to_owned())),
                topic: s.topic,
                avatar_url: s.avatar_url.map(|u| u.to_string()),
                kind,
                joined: false,
                is_direct: false,
                join_rule: summary_join_rule(&s.join_rule),
                children,
                unread: UnreadCounts::default(),
                notify: NotifyLevel::default(),
            });
        }
        match response.next_batch {
            Some(next) => from = Some(next),
            None => break,
        }
    }
    Ok(rooms)
}
