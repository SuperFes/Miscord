//! Reads the matrix-sdk room store into [`RoomSnapshot`]s for the space model.

use std::collections::{HashMap, HashSet};

use matrix_sdk::deserialized_responses::{MemberEvent, RawSyncOrStrippedState};
use matrix_sdk::ruma::api::client::space::get_hierarchy;
use matrix_sdk::ruma::events::{StateEventType, SyncStateEvent};
use matrix_sdk::ruma::events::space::child::SpaceChildEventContent;
use matrix_sdk::ruma::room::{AllowRule, JoinRule as RumaJoinRule, JoinRuleSummary, RoomType};
use matrix_sdk::ruma::{OwnedRoomId, UInt};
use matrix_sdk::notification_settings::NotificationSettings;
use matrix_sdk::{Client, Room, RoomState};
use matrix_sdk::latest_events::LatestEventValue;
use matrix_sdk::ruma::events::AnySyncTimelineEvent;
use miscord_model::spaces::{
    ChildLink, JoinRule, LastMessage, NotifyLevel, RoomKind, RoomSnapshot, Server, UnreadCounts, build_servers_hiding,
    direct_messages, orphan_rooms,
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
    /// DMs only.
    pub last_message: Option<LastMessage>,
    pub member_count: u64,
    /// The other person in a one-to-one DM.
    pub dm_partner: Option<String>,
    /// DMs only: pinned to the sidebar (the `m.favourite` tag).
    pub pinned: bool,
    /// Upgraded to this room, which we haven't joined yet.
    pub moved_to: Option<String>,
}

impl From<&RoomSnapshot> for RoomSummary {
    fn from(r: &RoomSnapshot) -> Self {
        Self {
            room_id: r.room_id.clone(),
            name: r.name.clone(),
            avatar_url: r.avatar_url.clone(),
            unread: r.unread,
            notify: r.notify,
            last_message: r.last_message.clone(),
            member_count: r.member_count,
            dm_partner: r.dm_partner.clone(),
            pinned: r.pinned,
            moved_to: r.successor.clone(),
        }
    }
}

/// A room, DM or server someone invited us to.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Invite {
    pub room_id: String,
    pub name: Option<String>,
    pub topic: Option<String>,
    pub avatar_url: Option<String>,
    /// A space is a server invite.
    pub kind: RoomKind,
    pub is_direct: bool,
    pub inviter_id: Option<String>,
    pub inviter_name: Option<String>,
    pub inviter_avatar: Option<String>,
    /// From someone we share no room with: a message request, shown apart
    /// with their picture hidden, as Signal and Discord do, and not
    /// notified of.
    pub request: bool,
    /// Marked as a friend request; see [`crate::friends`].
    pub friend_request: bool,
    /// From someone our invite rules turn away, which the homeserver
    /// didn't: kept with the message requests. See [`crate::invite_rules`].
    pub filtered: bool,
}

/// Everything the main window's left side needs.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize)]
pub struct ServerList {
    pub servers: Vec<Server>,
    /// Joined rooms outside any space, shown under "Home" alongside DMs.
    pub orphans: Vec<RoomSummary>,
    /// Most recent conversation first.
    pub direct_messages: Vec<RoomSummary>,
    /// DMs closed from the list until someone writes again; see [`crate::dms`].
    pub closed_direct_messages: Vec<RoomSummary>,
    /// Pinned DMs' room IDs, in the order they're pinned in.
    pub pinned_dms: Vec<String>,
    pub invites: Vec<Invite>,
    /// Friends and friend requests in DMs we're in; see [`crate::friends`].
    pub friends: Vec<crate::friends::Friend>,
    /// Chats a chat app brought in, and which app: (room ID, the bridge's
    /// name for it); see [`crate::chat_apps`].
    pub app_chats: Vec<(String, String)>,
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

/// The symbol a child link gives its channel (`com.miscord.symbol`), from
/// the link's event: a name such as `announcement`.
fn symbol_of(event: &str) -> Option<String> {
    let event: serde_json::Value = serde_json::from_str(event).ok()?;
    crate::servers::valid_symbol(event.get("content")?.get(crate::servers::SYMBOL_FIELD)?.as_str()?)
}

/// Whether a child link marks its channel for adults (`com.miscord.nsfw`).
fn nsfw_of(event: &str) -> bool {
    // Most links aren't: skip parsing them.
    event.contains(crate::servers::NSFW_FIELD)
        && serde_json::from_str::<serde_json::Value>(event)
            .is_ok_and(|e| e["content"][crate::servers::NSFW_FIELD].as_bool() == Some(true))
}

/// When a child link's temporary channel ends (`com.miscord.expires`).
fn expires_of(event: &str) -> Option<u64> {
    if !event.contains(crate::servers::EXPIRES_FIELD) {
        return None;
    }
    let event: serde_json::Value = serde_json::from_str(event).ok()?;
    event.get("content")?.get(crate::servers::EXPIRES_FIELD)?.as_u64()
}

/// Links to temporary channels whose time is up: `(space, channel)`.
pub fn expired(snapshots: &[RoomSnapshot], now_ms: u64) -> Vec<(String, String)> {
    snapshots
        .iter()
        .flat_map(|s| {
            s.children.iter().filter(move |l| l.expires.is_some_and(|t| t <= now_ms)).map(|l| (s.room_id.clone(), l.room_id.clone()))
        })
        .collect()
}

/// The soonest end of a temporary channel still going.
pub fn next_expiry(snapshots: &[RoomSnapshot], now_ms: u64) -> Option<u64> {
    snapshots.iter().flat_map(|s| &s.children).filter_map(|l| l.expires).filter(|&t| t > now_ms).min()
}

/// Whether a child link's content has `field: true`.
fn marked(event: &str, field: &str) -> bool {
    event.contains(field)
        && serde_json::from_str::<serde_json::Value>(event).is_ok_and(|e| e["content"][field].as_bool() == Some(true))
}

/// Whether a child link marks its channel a forum (`com.miscord.forum`).
fn forum_of(event: &str) -> bool {
    event.contains(crate::servers::FORUM_FIELD)
        && serde_json::from_str::<serde_json::Value>(event)
            .is_ok_and(|e| e["content"][crate::servers::FORUM_FIELD].as_bool() == Some(true))
}

/// Whether only those with a role may post in `room`, as in an
/// announcement channel, whose @everyone may not.
async fn announcement(room: &Room) -> bool {
    use matrix_sdk::ruma::events::TimelineEventType;
    let Ok(levels) = room.power_levels().await else { return false };
    let needed = levels.events.get(&TimelineEventType::RoomMessage).copied().unwrap_or(levels.events_default);
    levels.users_default < needed
}

pub(crate) async fn children(room: &Room) -> Vec<ChildLink> {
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
                    symbol: symbol_of(raw.json().get()),
                    nsfw: nsfw_of(raw.json().get()),
                    forum: forum_of(raw.json().get()),
                    docs: marked(raw.json().get(), crate::servers::DOCS_FIELD),
                    stage: marked(raw.json().get(), crate::servers::STAGE_FIELD),
                    expires: expires_of(raw.json().get()),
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
    let joined = room.state() == RoomState::Joined;
    let is_direct = room.is_direct().await.unwrap_or(false);
    let dm = joined && is_direct;
    let partner = if dm { partner(room) } else { None };
    let space_powers = if kind == RoomKind::Space && joined { space_powers(room).await } else { (false, false) };
    let look = if kind == RoomKind::Space { crate::servers::look(room).await } else { Default::default() };
    let mut snapshot = RoomSnapshot {
        room_id: room.room_id().to_string(),
        // DMs and small rooms often have no explicit name; use the computed one.
        name: match room.display_name().await {
            Ok(name) => Some(name.to_string()),
            Err(_) => room.name(),
        },
        topic: None,
        avatar_url: match room.avatar_url() {
            Some(url) => Some(url.to_string()),
            None => match &partner {
                Some(id) => partner_avatar(room, id).await,
                None => None,
            },
        },
        kind,
        joined,
        is_direct,
        join_rule: JoinRule::Invite,
        children: if kind == RoomKind::Space { children(room).await } else { Vec::new() },
        unread: UnreadCounts::default(),
        notify: crate::notifications::room_level(settings, room).await,
        last_message: if dm { last_message(room).await } else { None },
        member_count: 0,
        dm_partner: partner.map(|id| id.to_string()),
        pinned: false,
        can_manage: space_powers.0,
        can_invite: space_powers.1,
        join_requests: if space_powers.1 && kind == RoomKind::Space { join_requests(room).await } else { 0 },
        banner_url: look.banner_url,
        accent_color: look.accent_color,
        announcement: joined && kind != RoomKind::Space && !is_direct && announcement(room).await,
        forum: joined && kind == RoomKind::Text && !is_direct && crate::forum::stored(room).await,
        space_order: if kind == RoomKind::Space && joined { space_order(room).await } else { None },
        successor: None,
    };
    refresh_live(&mut snapshot, room);
    snapshot
}

/// The parts of [snapshot] that are in memory, so cheap to read again: the
/// unread counts above all, which change with nearly every sync. The rest
/// read the store, and are kept from one build of the list to the next
/// until something in the room changes ([`local_snapshots_kept`]).
pub fn refresh_live(snapshot: &mut RoomSnapshot, room: &Room) {
    let joined = room.state() == RoomState::Joined;
    // The server can't see mentions in encrypted rooms and counts every
    // message there; matrix-sdk counts those from the decrypted events.
    // Elsewhere the server's counts win, except that Synapse's sliding sync
    // always sends zero, so matrix-sdk's own count stands in.
    let (notifications, highlights) = if room.encryption_state().is_encrypted() {
        (room.num_unread_notifications(), room.num_unread_mentions())
    } else {
        let counts = room.unread_notification_counts();
        (
            counts.notification_count.max(room.num_unread_notifications()),
            counts.highlight_count.max(room.num_unread_mentions()),
        )
    };
    let notifications = message_notifications(notifications, room.num_unread_messages(), room.is_marked_unread());
    // Read here a moment ago, before sync's caught up with it.
    let read_here = crate::read_here::is_read(room);
    let (notifications, highlights) = if read_here { (0, 0) } else { (notifications, highlights) };
    snapshot.joined = joined;
    snapshot.topic = room.topic();
    snapshot.join_rule = join_rule(room);
    snapshot.unread = UnreadCounts {
        notifications,
        highlights,
        has_unread: !read_here && (room.num_unread_messages() > 0 || room.is_marked_unread()),
    };
    snapshot.member_count = room.joined_members_count();
    snapshot.pinned = joined && snapshot.is_direct && room.is_favourite();
    snapshot.successor = room.successor_room().map(|s| s.room_id.to_string());
}

/// A pinned DM's place among the others: its favourite tag's order, 0 to 1,
/// a missing one counted as 1.
pub(crate) async fn pin_order(room: &Room) -> f64 {
    use matrix_sdk::ruma::events::tag::TagName;
    let tags = room.tags().await.ok().flatten().unwrap_or_default();
    tags.get(&TagName::Favorite).and_then(|t| t.order).filter(|o| o.is_finite()).unwrap_or(1.0)
}

/// Where the user put a space among their servers (MSC3230), from its
/// room account data.
async fn space_order(room: &Room) -> Option<String> {
    use matrix_sdk::ruma::events::RoomAccountDataEventType;
    let raw = room.account_data(RoomAccountDataEventType::from(crate::model::spaces::SPACE_ORDER_EVENT)).await.ok()??;
    let content: serde_json::Value = raw.get_field("content").ok()??;
    content.get("order")?.as_str().map(str::to_owned)
}

/// How many people are asking to join, as far as we've synced.
async fn join_requests(room: &Room) -> u32 {
    if !matches!(room.join_rule(), Some(RumaJoinRule::Knock | RumaJoinRule::KnockRestricted(_))) {
        return 0;
    }
    room.members_no_sync(matrix_sdk::RoomMemberships::KNOCK)
        .await
        .map_or(0, |m| u32::try_from(m.len()).unwrap_or(u32::MAX))
}

/// Whether we may (manage the space's rooms, invite people to it).
async fn space_powers(room: &Room) -> (bool, bool) {
    let Ok(levels) = room.power_levels().await else { return (false, false) };
    let me = room.own_user_id();
    (levels.user_can_send_state(me, StateEventType::SpaceChild), levels.user_can_invite(me))
}

/// The other person in a one-to-one DM.
fn partner(room: &Room) -> Option<matrix_sdk::ruma::OwnedUserId> {
    let targets = room.direct_targets();
    let [target] = targets.iter().collect::<Vec<_>>()[..] else {
        return None;
    };
    target.as_user_id().map(|u| u.to_owned())
}

/// A one-to-one DM usually has no avatar of its own; Discord shows the
/// other person's.
async fn partner_avatar(room: &Room, partner: &matrix_sdk::ruma::UserId) -> Option<String> {
    let member = room.get_member_no_sync(partner).await.ok()??;
    member.avatar_url().map(|u| u.to_string())
}

/// The newest message, from matrix-sdk's latest-event tracking: once a
/// room is listened to it follows new and outgoing messages, and the value
/// is kept in the store across restarts.
async fn last_message(room: &Room) -> Option<LastMessage> {
    if let Some(latest) = room.client().latest_events().await {
        let _ = latest.listen_to_room(room.room_id()).await;
    }
    let me = room.own_user_id().to_owned();
    let (sender, body, timestamp) = match room.latest_event() {
        LatestEventValue::Remote(remote) => {
            let event: AnySyncTimelineEvent = remote.raw().deserialize().ok()?;
            let body = crate::notifications::raw_body(remote.raw(), &event)?;
            (event.sender().to_owned(), body, event.origin_server_ts().0.into())
        }
        LatestEventValue::LocalIsSending(local)
        | LatestEventValue::LocalCannotBeSent(local)
        | LatestEventValue::LocalHasBeenSent { value: local, .. } => {
            let raw = local.content.raw().0;
            let body = crate::notifications::gif_body(raw.deserialize_as().ok())
                .or_else(|| crate::notifications::content_body(&local.content.deserialize().ok()?))?;
            (me.clone(), body, local.timestamp.0.into())
        }
        _ => return None,
    };
    let sender_name = match room.get_member_no_sync(&sender).await.ok().flatten() {
        Some(member) => member.name().to_owned(),
        None => sender.localpart().to_owned(),
    };
    Some(LastMessage {
        body: crate::notifications::truncate(&body.render(&sender_name)),
        own: sender == me,
        sender_id: sender.to_string(),
        sender_name,
        timestamp,
    })
}

/// Whether our invite is marked as a DM, as the inviter's client sets it.
pub(crate) fn invited_to_dm(event: &MemberEvent) -> bool {
    match event {
        MemberEvent::Sync(e) => e.as_original().and_then(|e| e.content.is_direct),
        MemberEvent::Stripped(e) => e.content.is_direct,
    }
    .unwrap_or(false)
}

/// Whether we're in a room with `user`: someone we know, not a stranger.
pub async fn shares_a_room(client: &Client, user: &matrix_sdk::ruma::UserId) -> bool {
    for room in client.joined_rooms() {
        if let Ok(Some(member)) = room.get_member_no_sync(user).await
            && *member.membership() == matrix_sdk::ruma::events::room::member::MembershipState::Join
        {
            return true;
        }
    }
    false
}

/// Whether our invite to `room` is marked as a friend request: a field
/// of the invite's own event, which typed events leave out.
async fn marked_friend_request(room: &Room, client: &Client) -> bool {
    use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState;
    use matrix_sdk::ruma::events::StateEventType;
    let Some(me) = client.user_id() else { return false };
    let json = match room.get_state_event(StateEventType::RoomMember, me.as_str()).await {
        Ok(Some(RawAnySyncOrStrippedState::Sync(raw))) => raw.json().get().to_owned(),
        Ok(Some(RawAnySyncOrStrippedState::Stripped(raw))) => raw.json().get().to_owned(),
        _ => return false,
    };
    serde_json::from_str(&json).is_ok_and(|e| crate::friends::invite_is_request(&e))
}

/// Rooms we're invited to, newest first as far as the server's order goes.
pub async fn invites(client: &Client) -> Vec<Invite> {
    let mut invites = Vec::new();
    let rules = crate::invite_rules::stored(client).await;
    for room in client.invited_rooms() {
        let details = room.invite_details().await.ok();
        let invitee_says_direct = details.as_ref().is_some_and(|d| invited_to_dm(d.invitee.event()));
        let inviter = details.as_ref().and_then(|d| d.inviter.as_ref());
        let inviter_name = inviter.map(|m| m.name().to_owned());
        let is_direct = invitee_says_direct || room.is_direct().await.unwrap_or(false);
        let filtered = details
            .as_ref()
            .is_some_and(|d| Some(d.inviter_id.as_ref()) != client.user_id() && !rules.allows(&d.inviter_id));
        invites.push(Invite {
            room_id: room.room_id().to_string(),
            // A DM invite's room is usually unnamed; name it after the inviter.
            name: match room.name() {
                Some(name) => Some(name),
                None if is_direct && inviter_name.is_some() => inviter_name.clone(),
                None => room.display_name().await.ok().map(|n| n.to_string()),
            },
            topic: room.topic(),
            avatar_url: room
                .avatar_url()
                .map(|u| u.to_string())
                .or_else(|| if is_direct { inviter.and_then(|m| m.avatar_url()).map(|u| u.to_string()) } else { None }),
            kind: kind(room.room_type()),
            is_direct,
            inviter_id: details.as_ref().map(|d| d.inviter_id.to_string()),
            inviter_name,
            inviter_avatar: inviter.and_then(|m| m.avatar_url()).map(|u| u.to_string()),
            request: filtered
                || match details.as_ref().map(|d| &d.inviter_id) {
                    Some(id) => Some(id.as_ref()) != client.user_id() && !shares_a_room(client, id).await,
                    None => false,
                },
            filtered,
            friend_request: is_direct && marked_friend_request(&room, client).await,
        });
    }
    invites.reverse();
    invites
}

/// Snapshots of every room the client has state for.
pub async fn local_snapshots(client: &Client, settings: &NotificationSettings) -> Vec<RoomSnapshot> {
    local_snapshots_kept(client, settings, &mut HashMap::new(), None).await
}

/// [local_snapshots], taking from `kept` (and leaving there) each room's
/// snapshot as last read, only its in-memory parts read again, except for
/// the rooms in `changed` (all of them when it's `None`), which are read
/// whole. Rooms gone since are dropped from `kept`.
pub async fn local_snapshots_kept(
    client: &Client,
    settings: &NotificationSettings,
    kept: &mut HashMap<String, RoomSnapshot>,
    changed: Option<&HashSet<String>>,
) -> Vec<RoomSnapshot> {
    let mut snapshots = Vec::new();
    let mut now = HashMap::new();
    // Role rooms only say who has a role; nobody opens them.
    for room in client.rooms().into_iter().filter(|r| !crate::roles::is_role_room(r)) {
        let id = room.room_id().to_string();
        let reuse = changed.is_some_and(|c| !c.contains(&id));
        let snapshot = match kept.remove(&id).filter(|_| reuse) {
            Some(mut kept) => {
                refresh_live(&mut kept, &room);
                kept
            }
            None => snapshot(&room, settings).await,
        };
        now.insert(id, snapshot.clone());
        snapshots.push(snapshot);
    }
    *kept = now;
    snapshots
}

/// Build the server list. `extra` describes rooms the client has no state
/// for, from [`hierarchy`]; rooms the client does know take precedence.
/// Servers in `complete` were listed in full, so rooms they link to that we
/// know nothing of are private ones we're not in, and are left out.
pub fn build_list(
    mut snapshots: Vec<RoomSnapshot>,
    extra: &[RoomSnapshot],
    complete: &std::collections::BTreeSet<String>,
) -> ServerList {
    let known: std::collections::BTreeSet<String> = snapshots.iter().map(|r| r.room_id.clone()).collect();
    snapshots.extend(extra.iter().filter(|r| !known.contains(&r.room_id)).cloned());
    // Temporary channels whose time is up are gone, for everyone, on time.
    let now = crate::tokens::now_ms();
    for snapshot in &mut snapshots {
        snapshot.children.retain(|l| l.expires.is_none_or(|t| t > now));
    }
    let snapshots = miscord_model::spaces::follow_upgrades(snapshots);
    ServerList {
        servers: build_servers_hiding(&snapshots, complete),
        orphans: orphan_rooms(&snapshots).into_iter().map(Into::into).collect(),
        direct_messages: direct_messages(&snapshots).into_iter().map(Into::into).collect(),
        closed_direct_messages: Vec::new(),
        pinned_dms: Vec::new(),
        invites: Vec::new(),
        friends: Vec::new(),
        app_chats: Vec::new(),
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
/// see or join are left out by the server. Also says whether that's all
/// of them, rather than as many as we asked for.
///
/// A space on another server takes its homeserver a while to describe, as
/// it asks the others about each room: so pages are small and may take
/// their time, and a page that fails after the first keeps what came.
pub async fn hierarchy(client: &Client, space_id: &str) -> Result<(Vec<RoomSnapshot>, bool)> {
    const MAX_PAGES: usize = 25;
    let space = OwnedRoomId::try_from(space_id)?;
    let mut rooms = Vec::new();
    let mut from = None;
    for _ in 0..MAX_PAGES {
        let mut request = get_hierarchy::v1::Request::new(space.clone());
        request.from = from.take();
        // Server → category → channel, plus one level that gets flattened.
        request.max_depth = Some(UInt::from(3u32));
        request.limit = Some(UInt::from(20u32));
        let config = matrix_sdk::config::RequestConfig::new().timeout(std::time::Duration::from_secs(120));
        let response = match client.send(request).with_request_config(config).await {
            Ok(response) => response,
            Err(e) if !rooms.is_empty() => {
                tracing::warn!(space_id, got = rooms.len(), "the rest of the space hierarchy is unavailable: {e}");
                return Ok((rooms, false));
            }
            Err(e) => return Err(e.into()),
        };
        for chunk in response.rooms {
            let s = chunk.summary;
            let kind = kind(s.room_type.clone());
            let children = chunk
                .children_state
                .iter()
                .filter_map(|raw| {
                    let json = raw.json().get();
                    let marks = (
                        forum_of(json),
                        marked(json, crate::servers::DOCS_FIELD),
                        marked(json, crate::servers::STAGE_FIELD),
                    );
                    Some((raw.deserialize().ok()?, symbol_of(json), nsfw_of(json), marks, expires_of(json)))
                })
                .filter(|(ev, _, _, _, _)| !ev.content.via.is_empty())
                .map(|(ev, symbol, nsfw, (forum, docs, stage), expires)| ChildLink {
                    room_id: ev.state_key.to_string(),
                    via: ev.content.via.iter().map(|v| v.to_string()).collect(),
                    order: ev.content.order.map(|o| o.to_string()),
                    suggested: ev.content.suggested,
                    origin_server_ts: ev.origin_server_ts.0.into(),
                    symbol,
                    nsfw,
                    forum,
                    docs,
                    stage,
                    expires,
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
                last_message: None,
                member_count: s.num_joined_members.into(),
                dm_partner: None,
                pinned: false,
                can_manage: false,
                can_invite: false,
                join_requests: 0,
                banner_url: None,
                accent_color: None,
                announcement: false,
                forum: false,
                space_order: None,
                successor: None,
            });
        }
        match response.next_batch {
            Some(next) => from = Some(next),
            None => return Ok((rooms, true)),
        }
    }
    Ok((rooms, false))
}

/// Notifications count only beside an unread message. A room's own push rule
/// ("every message", which a server's level gives each of its channels)
/// matches every event in the room, state too, so a change to the server's
/// permissions, written to each channel, would otherwise leave each one
/// unread with nothing new to read. `messages` is matrix-sdk's count, which
/// takes messages only. Mentions stand on their own.
fn message_notifications(notifications: u64, messages: u64, marked: bool) -> u64 {
    if messages > 0 || marked { notifications } else { 0 }
}

#[cfg(test)]
mod tests {
    use super::message_notifications;
    use miscord_model::spaces::{ChildLink, RoomKind, RoomSnapshot};

    #[test]
    fn temporary_channels_go_when_their_time_is_up() {
        let now = crate::tokens::now_ms();
        let link = |id: &str, expires| ChildLink { room_id: id.into(), via: vec!["x".into()], expires, ..Default::default() };
        let room = |id: &str| RoomSnapshot { room_id: id.into(), joined: true, ..Default::default() };
        let space = RoomSnapshot {
            room_id: "!space".into(),
            kind: RoomKind::Space,
            joined: true,
            children: vec![link("!lasting", None), link("!ended", Some(now - 1)), link("!going", Some(now + 60_000))],
            ..Default::default()
        };
        let rooms = vec![space, room("!lasting"), room("!ended"), room("!going")];
        assert_eq!(super::expired(&rooms, now), [("!space".to_owned(), "!ended".to_owned())]);
        assert_eq!(super::next_expiry(&rooms, now), Some(now + 60_000));
        let list = super::build_list(rooms, &[], &Default::default());
        let channels: Vec<_> = list.servers[0].all_channels().map(|c| (c.room_id.clone(), c.expires)).collect();
        assert_eq!(channels, [("!going".to_owned(), Some(now + 60_000)), ("!lasting".to_owned(), None)]);
    }

    #[test]
    fn notifications_without_a_message_are_state_and_dont_count() {
        // A permissions change in a channel set to every message.
        assert_eq!(message_notifications(1, 0, false), 0);
        assert_eq!(message_notifications(3, 2, false), 3);
        assert_eq!(message_notifications(1, 0, true), 1);
    }
}
