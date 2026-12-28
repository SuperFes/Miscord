//! Turns the loose Matrix space graph into Discord-style servers.
//!
//! Mapping:
//! - a top-level space is a [`Server`]
//! - a sub-space directly under a server is a [`Category`]
//! - rooms are [`Channel`]s; rooms in deeper sub-spaces are flattened into
//!   their category, because Discord only has one level of nesting
//!
//! Children are ordered the way the Matrix spec orders `m.space.child`
//! events: by a valid `order` string first, then by the child event's
//! timestamp, then by room ID.

use std::cmp::Ordering;
use std::collections::{BTreeMap, BTreeSet};

use serde::{Deserialize, Serialize};

/// What kind of room this is, as far as the UI cares.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
pub enum RoomKind {
    #[default]
    Text,
    Voice,
    Space,
}

#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub enum JoinRule {
    Public,
    #[default]
    Invite,
    Knock,
    /// Anyone who is a member of one of these rooms (usually the parent space) may join.
    Restricted { allow: Vec<String> },
    KnockRestricted { allow: Vec<String> },
    Private,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct UnreadCounts {
    pub notifications: u64,
    pub highlights: u64,
    /// Unread messages that did not trigger a notification (Discord's bold channel name).
    pub has_unread: bool,
}

impl UnreadCounts {
    fn add(&mut self, other: UnreadCounts) {
        self.notifications += other.notifications;
        self.highlights += other.highlights;
        self.has_unread |= other.has_unread;
    }
}

/// When a room notifies, from the user's push rules.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
pub enum NotifyLevel {
    /// Every message.
    #[default]
    All,
    /// Mentions and keywords only.
    Mentions,
    /// Nothing; the channel doesn't show as unread either.
    Mute,
}

/// The newest message in a room, for the DM list.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct LastMessage {
    pub sender_id: String,
    pub sender_name: String,
    /// One line: the text, or what happened ("Sent an image").
    pub body: String,
    /// Milliseconds since the epoch.
    pub timestamp: u64,
    /// Sent by the signed-in user.
    pub own: bool,
}

/// The symbol announcement channels have unless they're given another.
pub const ANNOUNCEMENT: &str = "announcement";

/// The symbol forum channels have unless they're given another.
pub const FORUM: &str = "forum";

/// The symbol docs channels have unless they're given another.
pub const DOCS: &str = "docs";

/// The symbol stage channels have unless they're given another.
pub const STAGE: &str = "stage";

/// One `m.space.child` link.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct ChildLink {
    pub room_id: String,
    /// Servers to join the child through.
    pub via: Vec<String>,
    pub order: Option<String>,
    pub suggested: bool,
    /// `origin_server_ts` of the `m.space.child` event, used as an ordering tiebreak.
    pub origin_server_ts: u64,
    /// The symbol the channel is shown with (`com.miscord.symbol`), by name.
    #[serde(default)]
    pub symbol: Option<String>,
    /// Marked by the server's admins as for adults (`com.miscord.nsfw`).
    #[serde(default)]
    pub nsfw: bool,
    /// A forum (`com.miscord.forum`), known from the link before joining.
    #[serde(default)]
    pub forum: bool,
    /// A docs channel (`com.miscord.docs`): pages, not messages.
    #[serde(default)]
    pub docs: bool,
    /// A stage channel (`com.miscord.stage`): speakers and an audience.
    #[serde(default)]
    pub stage: bool,
    /// A temporary channel's end (`com.miscord.expires`), in ms since the
    /// epoch: gone from the list then, and removed by whoever may.
    #[serde(default)]
    pub expires: Option<u64>,
}

/// Everything the tree builder needs to know about one room.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct RoomSnapshot {
    pub room_id: String,
    pub name: Option<String>,
    pub topic: Option<String>,
    pub avatar_url: Option<String>,
    pub kind: RoomKind,
    pub joined: bool,
    pub is_direct: bool,
    pub join_rule: JoinRule,
    /// Only meaningful for spaces.
    pub children: Vec<ChildLink>,
    pub unread: UnreadCounts,
    pub notify: NotifyLevel,
    /// Only filled in for DMs.
    pub last_message: Option<LastMessage>,
    pub member_count: u64,
    /// The other person in a one-to-one DM.
    pub dm_partner: Option<String>,
    /// DMs only: pinned to the sidebar (the `m.favourite` tag).
    pub pinned: bool,
    /// Spaces only: we may add and remove its rooms.
    pub can_manage: bool,
    /// Spaces only: we may invite people.
    pub can_invite: bool,
    /// Spaces only: people asking to join, counted when we may let them in.
    pub join_requests: u32,
    /// Spaces only: Miscord's banner and accent colour (`com.miscord.server`).
    pub banner_url: Option<String>,
    pub accent_color: Option<String>,
    /// Channels: only those with a role may post, as an announcement
    /// channel's @everyone may not.
    #[serde(default)]
    pub announcement: bool,
    /// Channels: a forum (`com.miscord.forum` state), its posts threads.
    #[serde(default)]
    pub forum: bool,
    /// Joined spaces: where the user put it among their servers, from the
    /// space's room account data ([`SPACE_ORDER_EVENT`]).
    #[serde(default)]
    pub space_order: Option<String>,
    /// Upgraded: the room its tombstone (`m.room.tombstone`) points to.
    #[serde(default)]
    pub successor: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Channel {
    pub room_id: String,
    /// `None` when we only know the room through a parent's `m.space.child` link.
    pub name: Option<String>,
    pub topic: Option<String>,
    pub kind: RoomKind,
    pub joined: bool,
    pub suggested: bool,
    pub via: Vec<String>,
    pub unread: UnreadCounts,
    pub notify: NotifyLevel,
    /// Only people added to it can see and join it: not every member of
    /// the server may.
    pub private: bool,
    /// Its own icon, shown in place of `#`.
    pub avatar_url: Option<String>,
    /// The symbol shown in place of `#` when it has no icon, by name, as
    /// `announcement`: its own, or an announcement channel's megaphone.
    pub symbol: Option<String>,
    /// The symbol it was given itself, if any.
    pub own_symbol: Option<String>,
    /// Upgraded to this room, which we haven't joined yet.
    #[serde(default)]
    pub moved_to: Option<String>,
    /// Marked by the server's admins as for adults: behind an "18 or over"
    /// the first time, its pictures blurred till tapped.
    #[serde(default)]
    pub nsfw: bool,
    /// A forum: its posts are threads, shown as a board.
    #[serde(default)]
    pub forum: bool,
    /// A docs channel: its pages are shown, not messages.
    #[serde(default)]
    pub docs: bool,
    /// A stage channel: a few speak, the rest listen.
    #[serde(default)]
    pub stage: bool,
    /// Only those with a role may post: other servers can follow it.
    pub announcement: bool,
    /// A temporary channel's end, in ms since the epoch.
    #[serde(default)]
    pub expires: Option<u64>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Category {
    pub space_id: String,
    pub name: Option<String>,
    pub channels: Vec<Channel>,
    pub unread: UnreadCounts,
    /// We may add channels to it and remove them.
    pub can_manage: bool,
    /// Only people added to it can see and join it.
    pub private: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Server {
    pub space_id: String,
    pub name: Option<String>,
    pub avatar_url: Option<String>,
    /// Rooms directly under the server, shown above the categories.
    pub channels: Vec<Channel>,
    pub categories: Vec<Category>,
    pub unread: UnreadCounts,
    /// Every joined channel is muted.
    pub muted: bool,
    /// We may add channels and categories, and remove them.
    pub can_manage: bool,
    pub can_invite: bool,
    /// Its link lets anyone join, or ask to: worth sharing.
    pub shareable: bool,
    /// People asking to join, counted when we may let them in.
    pub join_requests: u32,
    /// A wide picture above the channels, Armada-style.
    pub banner_url: Option<String>,
    /// `#rrggbb` the server's channel list is tinted with.
    pub accent_color: Option<String>,
    /// The channel newcomers land in, and are joined to.
    pub welcome_channel: Option<String>,
    /// A line under its name, on its guide and invites.
    #[serde(default)]
    pub tagline: Option<String>,
    /// It has a server guide for newcomers.
    #[serde(default)]
    pub has_guide: bool,
    /// People in it.
    #[serde(default)]
    pub member_count: u64,
    /// Where the user put it in their server list; see [`SPACE_ORDER_EVENT`].
    #[serde(default)]
    pub order: Option<String>,
    /// Upgraded to this space, which we haven't joined yet.
    #[serde(default)]
    pub moved_to: Option<String>,
}

impl Server {
    /// Every channel, loose ones first, then each category's.
    pub fn all_channels(&self) -> impl Iterator<Item = &Channel> {
        self.channels.iter().chain(self.categories.iter().flat_map(|c| &c.channels))
    }

    /// Unjoined `suggested` channels, and the welcome channel: what to
    /// auto-join when the user joins this server.
    pub fn suggested_to_join(&self) -> Vec<&Channel> {
        self.all_channels()
            .filter(|c| (c.suggested || self.welcome_channel.as_ref() == Some(&c.room_id)) && !c.joined)
            .collect()
    }
}

/// The spec only honours `order` strings of at most 50 printable ASCII characters.
fn valid_order(order: &Option<String>) -> Option<&str> {
    order
        .as_deref()
        .filter(|o| o.len() <= 50 && o.bytes().all(|b| (0x20..=0x7e).contains(&b)))
}

fn spec_child_order(a: &ChildLink, b: &ChildLink) -> Ordering {
    match (valid_order(&a.order), valid_order(&b.order)) {
        (Some(x), Some(y)) => x.cmp(y),
        (Some(_), None) => Ordering::Less,
        (None, Some(_)) => Ordering::Greater,
        (None, None) => Ordering::Equal,
    }
    .then(a.origin_server_ts.cmp(&b.origin_server_ts))
    .then_with(|| a.room_id.cmp(&b.room_id))
}

/// Sorts links the way the spec orders a space's children.
pub fn sort_children(children: &mut [ChildLink]) {
    children.sort_by(spec_child_order);
}

fn sorted_children(room: &RoomSnapshot) -> Vec<&ChildLink> {
    let mut children: Vec<_> = room.children.iter().collect();
    children.sort_by(|a, b| spec_child_order(a, b));
    children
}

/// Whether a room under `server` is closed to some of its members: anything
/// but public, or restricted to the server's members.
pub fn is_private(rule: &JoinRule, server: &str) -> bool {
    match rule {
        JoinRule::Public => false,
        JoinRule::Restricted { allow } | JoinRule::KnockRestricted { allow } => !allow.iter().any(|a| a == server),
        JoinRule::Invite | JoinRule::Knock | JoinRule::Private => true,
    }
}

struct Index<'a> {
    rooms: BTreeMap<&'a str, &'a RoomSnapshot>,
    /// Servers whose every visible room we know of: rooms they link to that
    /// we know nothing about are hidden from us, not merely unnamed.
    complete: BTreeSet<&'a str>,
}

impl<'a> Index<'a> {
    fn new(rooms: &'a [RoomSnapshot]) -> Self {
        Self { rooms: rooms.iter().map(|r| (r.room_id.as_str(), r)).collect(), complete: BTreeSet::new() }
    }

    /// Whether to list `link` in `server`: not when it's a room hidden from us.
    fn visible(&self, server: &str, link: &ChildLink) -> bool {
        !self.complete.contains(server) || self.get(&link.room_id).is_some()
    }

    fn get(&self, id: &str) -> Option<&'a RoomSnapshot> {
        self.rooms.get(id).copied()
    }

    fn is_space(&self, id: &str) -> bool {
        self.get(id).is_some_and(|r| r.kind == RoomKind::Space)
    }

    fn joined_spaces(&self) -> impl Iterator<Item = &'a RoomSnapshot> + '_ {
        self.rooms.values().copied().filter(|r| r.kind == RoomKind::Space && r.joined)
    }

    fn channel(&self, server: &str, link: &ChildLink) -> Channel {
        match self.get(&link.room_id) {
            Some(room) => Channel {
                room_id: room.room_id.clone(),
                name: room.name.clone(),
                topic: room.topic.clone(),
                kind: room.kind,
                joined: room.joined,
                suggested: link.suggested,
                via: link.via.clone(),
                unread: if room.joined { room.unread } else { UnreadCounts::default() },
                notify: room.notify,
                private: is_private(&room.join_rule, server),
                avatar_url: room.avatar_url.clone(),
                symbol: link
                    .symbol
                    .clone()
                    .or_else(|| link.docs.then(|| DOCS.to_owned()))
                    .or_else(|| link.stage.then(|| STAGE.to_owned()))
                    .or_else(|| room.forum.then(|| FORUM.to_owned()))
                    .or_else(|| room.announcement.then(|| ANNOUNCEMENT.to_owned())),
                own_symbol: link.symbol.clone(),
                moved_to: room.successor.clone(),
                nsfw: link.nsfw,
                forum: room.forum || link.forum,
                docs: link.docs,
                stage: link.stage,
                announcement: room.announcement,
                expires: link.expires,
            },
            None => Channel {
                room_id: link.room_id.clone(),
                name: None,
                topic: None,
                kind: RoomKind::Text,
                joined: false,
                suggested: link.suggested,
                via: link.via.clone(),
                unread: UnreadCounts::default(),
                notify: NotifyLevel::default(),
                private: false,
                avatar_url: None,
                symbol: link.symbol.clone().or_else(|| link.stage.then(|| STAGE.to_owned())),
                own_symbol: link.symbol.clone(),
                moved_to: None,
                nsfw: link.nsfw,
                forum: link.forum,
                docs: link.docs,
                stage: link.stage,
                announcement: false,
                expires: link.expires,
            },
        }
    }

    /// Depth-first flatten of every non-space room under `space`.
    fn flatten_into(&self, server: &str, space: &RoomSnapshot, visited: &mut BTreeSet<String>, out: &mut Vec<Channel>) {
        for link in sorted_children(space) {
            if !self.visible(server, link) || !visited.insert(link.room_id.clone()) {
                continue;
            }
            match self.get(&link.room_id) {
                Some(child) if child.kind == RoomKind::Space => self.flatten_into(server, child, visited, out),
                _ => out.push(self.channel(server, link)),
            }
        }
    }

    fn server(&self, space: &RoomSnapshot) -> Server {
        let mut visited = BTreeSet::from([space.room_id.clone()]);
        let mut channels = Vec::new();
        let mut categories = Vec::new();

        let server = space.room_id.as_str();
        for link in sorted_children(space) {
            if !self.visible(server, link) || !visited.insert(link.room_id.clone()) {
                continue;
            }
            match self.get(&link.room_id) {
                Some(sub) if sub.kind == RoomKind::Space => {
                    let mut cat_channels = Vec::new();
                    self.flatten_into(server, sub, &mut visited, &mut cat_channels);
                    categories.push(Category {
                        space_id: sub.room_id.clone(),
                        name: sub.name.clone(),
                        unread: sum_unread(&cat_channels),
                        channels: cat_channels,
                        can_manage: sub.can_manage,
                        private: is_private(&sub.join_rule, server),
                    });
                }
                _ => channels.push(self.channel(server, link)),
            }
        }

        let mut unread = sum_unread(&channels);
        categories.iter().for_each(|c| unread.add(c.unread));

        let mut joined = channels.iter().chain(categories.iter().flat_map(|c| &c.channels)).filter(|c| c.joined).peekable();
        let muted = joined.peek().is_some() && joined.all(|c| c.notify == NotifyLevel::Mute);

        Server {
            space_id: space.room_id.clone(),
            name: space.name.clone(),
            avatar_url: space.avatar_url.clone(),
            channels,
            categories,
            unread,
            muted,
            can_manage: space.can_manage,
            can_invite: space.can_invite,
            shareable: matches!(space.join_rule, JoinRule::Public | JoinRule::Knock | JoinRule::KnockRestricted { .. }),
            join_requests: space.join_requests,
            banner_url: space.banner_url.clone(),
            accent_color: space.accent_color.clone(),
            welcome_channel: None,
            tagline: None,
            has_guide: false,
            member_count: space.member_count,
            order: space.space_order.clone(),
            moved_to: space.successor.clone(),
        }
    }

    /// Every room reachable from `roots` through space-child links.
    fn reachable(&self, roots: &[&str]) -> BTreeSet<String> {
        let mut seen = BTreeSet::new();
        let mut stack: Vec<String> = roots.iter().map(|s| s.to_string()).collect();
        while let Some(id) = stack.pop() {
            if !seen.insert(id.clone()) {
                continue;
            }
            if let Some(room) = self.get(&id) {
                stack.extend(room.children.iter().map(|c| c.room_id.clone()));
            }
        }
        seen
    }
}

/// A muted channel adds nothing, as on Discord: no dot, no badge.
fn sum_unread(channels: &[Channel]) -> UnreadCounts {
    let mut total = UnreadCounts::default();
    channels.iter().filter(|c| c.notify != NotifyLevel::Mute).for_each(|c| total.add(c.unread));
    total
}

/// Build the server list from every room the client knows about.
///
/// A joined space is a server when no other joined space lists it as a
/// child. Spaces only reachable through a cycle are promoted to servers so
/// they never silently disappear. Servers come in the order the user put
/// them in (see [`SPACE_ORDER_EVENT`]), the rest after, by room ID.
pub fn build_servers(rooms: &[RoomSnapshot]) -> Vec<Server> {
    build_servers_hiding(rooms, &BTreeSet::new())
}

/// [`build_servers`], knowing which servers' rooms are `complete`: the
/// homeserver listed every room in them we may see, so rooms they link to
/// that aren't in `rooms` are private ones we're not in, and are left out.
pub fn build_servers_hiding(rooms: &[RoomSnapshot], complete: &BTreeSet<String>) -> Vec<Server> {
    let mut index = Index::new(rooms);
    index.complete = complete.iter().map(String::as_str).collect();

    let child_of_joined_space: BTreeSet<&str> = index
        .joined_spaces()
        .flat_map(|s| s.children.iter().map(|c| c.room_id.as_str()))
        .collect();

    let mut roots: Vec<&str> = index
        .joined_spaces()
        .map(|s| s.room_id.as_str())
        .filter(|id| !child_of_joined_space.contains(id))
        .collect();

    let reachable = index.reachable(&roots);
    roots.extend(
        index
            .joined_spaces()
            .map(|s| s.room_id.as_str())
            .filter(|id| !reachable.contains(*id)),
    );

    // Promoting one member of a cycle makes the rest of it reachable, so
    // only keep promoted roots that aren't already inside another root.
    let mut servers = Vec::new();
    let mut covered = BTreeSet::new();
    for id in roots {
        if covered.contains(id) {
            continue;
        }
        let space = index.get(id).expect("root comes from the index");
        covered.extend(index.reachable(&[id]));
        servers.push(index.server(space));
    }
    servers.sort_by(server_order);
    servers
}

/// Room account data on a space, as Element keeps it (MSC3230): `order`, a
/// string compared as the spec's `m.space.child` orders are, places it
/// among the user's top-level spaces, the ones without one after.
pub const SPACE_ORDER_EVENT: &str = "org.matrix.msc3230.space_order";

fn server_order(a: &Server, b: &Server) -> Ordering {
    match (valid_order(&a.order), valid_order(&b.order)) {
        (Some(x), Some(y)) => x.cmp(y),
        (Some(_), None) => Ordering::Less,
        (None, Some(_)) => Ordering::Greater,
        (None, None) => Ordering::Equal,
    }
    .then_with(|| a.space_id.cmp(&b.space_id))
}

/// The lowest and highest characters an order may use, and one past.
const ORDER_MIN: u8 = 0x20;
const ORDER_END: u8 = 0x7f;

/// An order string after `lo` (or the very first, without one) and before
/// `hi` (or anything after); none when there's no room between them in
/// the 50 characters the spec allows.
pub fn order_between(lo: Option<&str>, hi: Option<&str>) -> Option<String> {
    let lo = lo.unwrap_or("").as_bytes();
    let mut hi = hi.map(str::as_bytes);
    if let Some(h) = hi
        && h <= lo
    {
        return None;
    }
    let mut out = Vec::new();
    for i in 0..50 {
        let l = lo.get(i).copied().unwrap_or(ORDER_MIN);
        let h = match hi {
            // Equal to `hi` so far and it's run out: nothing fits before it.
            Some(h) => *h.get(i)?,
            None => ORDER_END,
        };
        if h > l + 1 {
            out.push(l + (h - l) / 2);
            return String::from_utf8(out).ok();
        }
        out.push(l);
        if h > l {
            // Below `hi` from here on; only `lo` is left to stay above.
            hi = None;
        }
    }
    None
}

/// `n` orders, evenly spread and increasing, for starting afresh.
fn spread_orders(n: usize) -> Vec<String> {
    let span = 95usize * 95;
    (1..=n)
        .map(|k| {
            let v = k * span / (n + 1);
            let chars = [ORDER_MIN + (v / 95) as u8, ORDER_MIN + (v % 95) as u8];
            let used = if chars[1] == ORDER_MIN { 1 } else { 2 };
            String::from_utf8(chars[..used].to_vec()).expect("printable ASCII")
        })
        .collect()
}

/// The orders to write so `moved` lands just before `before` (last, when
/// `None`) among `servers`, as listed: one when it fits between its new
/// neighbours, otherwise every server's that changes, afresh.
pub fn server_order_changes(servers: &[Server], moved: &str, before: Option<&str>) -> Vec<(String, String)> {
    let mut list: Vec<(&str, Option<&str>)> = servers
        .iter()
        .filter(|s| s.space_id != moved)
        .map(|s| (s.space_id.as_str(), valid_order(&s.order)))
        .collect();
    let at = before.and_then(|b| list.iter().position(|(id, _)| *id == b)).unwrap_or(list.len());
    let prev = at.checked_sub(1).map(|i| list[i].1);
    let next = list.get(at).map(|(_, order)| *order);
    // The ones without an order go last anyway, so they bound nothing.
    if prev.is_none_or(|p| p.is_some())
        && let Some(order) = order_between(prev.flatten(), next.flatten())
    {
        return vec![(moved.to_owned(), order)];
    }
    let old: Option<&str> = servers.iter().find(|s| s.space_id == moved).and_then(|s| valid_order(&s.order));
    list.insert(at, (moved, old));
    list.iter()
        .zip(spread_orders(list.len()))
        .filter(|((_, current), fresh)| *current != Some(fresh.as_str()))
        .map(|((id, _), fresh)| ((*id).to_owned(), fresh))
        .collect()
}

/// Upgraded rooms stand for each other: of the versions a room has been
/// through, the newest we're in takes the place of all the others. Links
/// to any version lead to it, the others leave the list, a space's children
/// carry over to it (its new version starts without), and so does being a
/// DM. One upgraded to a version we haven't joined yet keeps its place,
/// even where a space now links the new version, to be shown as moved.
pub fn follow_upgrades(mut rooms: Vec<RoomSnapshot>) -> Vec<RoomSnapshot> {
    const LONGEST_CHAIN: usize = 16;
    let joined: BTreeSet<String> = rooms.iter().filter(|r| r.joined).map(|r| r.room_id.clone()).collect();
    let next: BTreeMap<String, String> =
        rooms.iter().filter_map(|r| Some((r.room_id.clone(), r.successor.clone()?))).collect();
    if next.is_empty() {
        return rooms;
    }
    let previous: BTreeMap<&str, &str> = next.iter().map(|(old, new)| (new.as_str(), old.as_str())).collect();
    // Each version, to the newest joined one of its chain.
    let mut shown: BTreeMap<String, String> = BTreeMap::new();
    for start in next.keys().chain(next.values()) {
        if shown.contains_key(start) {
            continue;
        }
        let mut first = start.as_str();
        for _ in 0..LONGEST_CHAIN {
            match previous.get(first) {
                Some(p) if *p != start => first = p,
                _ => break,
            }
        }
        let mut chain = vec![first.to_owned()];
        while let Some(n) = next.get(chain.last().unwrap()) {
            if chain.len() > LONGEST_CHAIN || chain.contains(n) {
                break;
            }
            chain.push(n.clone());
        }
        let Some(newest) = chain.iter().rev().find(|id| joined.contains(*id)).cloned() else { continue };
        for id in chain {
            shown.insert(id, newest.clone());
        }
    }
    shown.retain(|id, newest| id != newest);
    if shown.is_empty() {
        return rooms;
    }
    let carried: Vec<(String, RoomSnapshot)> =
        rooms.iter().filter_map(|r| Some((shown.get(&r.room_id)?.clone(), r.clone()))).collect();
    for (to, other) in carried {
        let Some(kept) = rooms.iter_mut().find(|r| r.room_id == to) else { continue };
        for link in other.children {
            if !kept.children.iter().any(|c| c.room_id == link.room_id) {
                kept.children.push(link);
            }
        }
        if other.is_direct && !kept.is_direct {
            kept.is_direct = true;
            kept.dm_partner = kept.dm_partner.take().or(other.dm_partner);
        }
        kept.pinned |= other.pinned;
    }
    rooms.retain(|r| !shown.contains_key(&r.room_id));
    for room in &mut rooms {
        let mut seen = BTreeSet::new();
        let own = room.room_id.clone();
        room.children = std::mem::take(&mut room.children)
            .into_iter()
            .map(|mut link| {
                if let Some(newest) = shown.get(&link.room_id) {
                    link.room_id = newest.clone();
                }
                link
            })
            .filter(|link| link.room_id != own && seen.insert(link.room_id.clone()))
            .collect();
    }
    rooms
}

/// Joined, non-DM, non-space rooms that no joined space contains.
pub fn orphan_rooms(rooms: &[RoomSnapshot]) -> Vec<&RoomSnapshot> {
    let index = Index::new(rooms);
    let roots: Vec<&str> = index.joined_spaces().map(|s| s.room_id.as_str()).collect();
    let in_space = index.reachable(&roots);
    rooms
        .iter()
        .filter(|r| r.joined && !r.is_direct && !index.is_space(&r.room_id) && !in_space.contains(&r.room_id))
        .collect()
}

/// Joined DMs, most recent conversation first; ones with no known
/// messages go last, by name.
pub fn direct_messages(rooms: &[RoomSnapshot]) -> Vec<&RoomSnapshot> {
    let mut dms: Vec<_> = rooms.iter().filter(|r| r.joined && r.is_direct).collect();
    dms.sort_by(|a, b| {
        let time = |r: &RoomSnapshot| r.last_message.as_ref().map(|m| m.timestamp);
        time(b).cmp(&time(a)).then_with(|| a.name.cmp(&b.name)).then_with(|| a.room_id.cmp(&b.room_id))
    });
    dms
}

#[cfg(test)]
mod tests {
    use super::*;

    fn link(id: &str) -> ChildLink {
        ChildLink { room_id: id.into(), via: vec!["x".into()], ..Default::default() }
    }

    #[test]
    fn an_upgraded_channel_gives_way_to_its_new_version() {
        let mut space = room("!s", RoomKind::Space);
        space.children = vec![link("!old"), link("!other")];
        let mut old = room("!old", RoomKind::Text);
        old.successor = Some("!new".into());
        let rooms = follow_upgrades(vec![space, old, room("!new", RoomKind::Text), room("!other", RoomKind::Text)]);
        let servers = build_servers(&rooms);
        let ids: Vec<_> = servers[0].all_channels().map(|c| c.room_id.as_str()).collect();
        assert_eq!(ids, ["!new", "!other"]);
        assert!(servers[0].all_channels().all(|c| c.moved_to.is_none()));
    }

    #[test]
    fn a_space_linking_both_versions_lists_the_new_one_once() {
        let mut space = room("!s", RoomKind::Space);
        space.children = vec![link("!old"), link("!new")];
        let mut old = room("!old", RoomKind::Text);
        old.successor = Some("!new".into());
        let rooms = follow_upgrades(vec![space, old, room("!new", RoomKind::Text)]);
        let ids: Vec<_> = build_servers(&rooms)[0].all_channels().map(|c| c.room_id.clone()).collect();
        assert_eq!(ids, ["!new"]);
    }

    #[test]
    fn until_the_new_version_is_joined_the_old_one_shows_as_moved() {
        let mut space = room("!s", RoomKind::Space);
        space.children = vec![link("!old")];
        let mut old = room("!old", RoomKind::Text);
        old.successor = Some("!new".into());
        let rooms = follow_upgrades(vec![space, old]);
        let servers = build_servers(&rooms);
        let channel = servers[0].all_channels().next().unwrap();
        assert_eq!((channel.room_id.as_str(), channel.moved_to.as_deref()), ("!old", Some("!new")));
    }

    #[test]
    fn an_upgraded_server_keeps_its_channels_in_its_new_version() {
        let mut old = room("!s1", RoomKind::Space);
        old.children = vec![link("!a"), link("!b")];
        old.successor = Some("!s2".into());
        let mut new = room("!s2", RoomKind::Space);
        new.children = vec![link("!b")];
        let rooms = follow_upgrades(vec![old, new, room("!a", RoomKind::Text), room("!b", RoomKind::Text)]);
        let servers = build_servers(&rooms);
        assert_eq!(servers.len(), 1);
        assert_eq!(servers[0].space_id, "!s2");
        let mut ids: Vec<_> = servers[0].all_channels().map(|c| c.room_id.as_str()).collect();
        ids.sort();
        assert_eq!(ids, ["!a", "!b"]);
        assert!(orphan_rooms(&rooms).is_empty());
    }

    #[test]
    fn a_member_keeps_the_old_channel_where_the_server_links_the_new() {
        let mut space = room("!s", RoomKind::Space);
        space.children = vec![link("!new")];
        let mut old = room("!old", RoomKind::Text);
        old.successor = Some("!new".into());
        let mut new = room("!new", RoomKind::Text);
        new.joined = false;
        let rooms = follow_upgrades(vec![space, old, new]);
        let servers = build_servers(&rooms);
        let channels: Vec<_> = servers[0].all_channels().collect();
        assert_eq!(channels.len(), 1);
        assert_eq!((channels[0].room_id.as_str(), channels[0].moved_to.as_deref()), ("!old", Some("!new")));
        assert!(orphan_rooms(&rooms).is_empty());
    }

    #[test]
    fn upgrades_are_followed_to_the_newest_joined_version() {
        let mut v1 = room("!v1", RoomKind::Text);
        v1.successor = Some("!v2".into());
        v1.is_direct = true;
        v1.dm_partner = Some("@sam:x".into());
        let mut v2 = room("!v2", RoomKind::Text);
        v2.successor = Some("!v3".into());
        let v3 = room("!v3", RoomKind::Text);
        let rooms = follow_upgrades(vec![v1, v2, v3]);
        let dms = direct_messages(&rooms);
        assert_eq!(dms.len(), 1);
        assert_eq!((dms[0].room_id.as_str(), dms[0].dm_partner.as_deref()), ("!v3", Some("@sam:x")));
    }

    fn room(id: &str, kind: RoomKind) -> RoomSnapshot {
        RoomSnapshot {
            room_id: id.into(),
            name: Some(id.trim_start_matches('!').into()),
            kind,
            joined: true,
            ..Default::default()
        }
    }

    fn space(id: &str, children: &[&str]) -> RoomSnapshot {
        RoomSnapshot {
            children: children
                .iter()
                .enumerate()
                .map(|(i, c)| ChildLink { room_id: c.to_string(), origin_server_ts: i as u64, ..Default::default() })
                .collect(),
            ..room(id, RoomKind::Space)
        }
    }

    fn ids(channels: &[Channel]) -> Vec<&str> {
        channels.iter().map(|c| c.room_id.as_str()).collect()
    }

    fn ordered(id: &str, order: Option<&str>) -> RoomSnapshot {
        RoomSnapshot { space_order: order.map(Into::into), ..space(id, &[]) }
    }

    fn server_ids(servers: &[Server]) -> Vec<&str> {
        servers.iter().map(|s| s.space_id.as_str()).collect()
    }

    /// Applies `changes` to `servers` and lists them again.
    fn after(servers: &[Server], changes: &[(String, String)]) -> Vec<String> {
        let rooms: Vec<RoomSnapshot> = servers
            .iter()
            .map(|s| {
                let order = changes.iter().find(|(id, _)| *id == s.space_id).map(|(_, o)| o.as_str());
                ordered(&s.space_id, order.or(s.order.as_deref()))
            })
            .collect();
        server_ids(&build_servers(&rooms)).into_iter().map(Into::into).collect()
    }

    #[test]
    fn servers_go_in_the_users_order_then_the_rest_by_id() {
        let servers = build_servers(&[
            ordered("!a", None),
            ordered("!b", Some("m")),
            ordered("!c", Some("c")),
            ordered("!d", Some("bad\u{7f}")),
            ordered("!e", None),
        ]);
        assert_eq!(server_ids(&servers), ["!c", "!b", "!a", "!d", "!e"]);
    }

    #[test]
    fn an_order_fits_between_its_neighbours() {
        assert_eq!(order_between(None, None).as_deref(), Some("O"));
        assert_eq!(order_between(Some("a"), Some("c")).as_deref(), Some("b"));
        let tight = order_between(Some("a"), Some("b")).unwrap();
        assert!("a" < tight.as_str() && tight.as_str() < "b", "{tight}");
        let first = order_between(None, Some("!")).unwrap();
        assert!(first.as_str() < "!" && !first.ends_with(' '), "{first:?}");
        assert_eq!(order_between(None, Some(" ")), None, "nothing goes before the lowest");
        assert_eq!(order_between(Some("b"), Some("a")), None);
        let last = order_between(Some("~~"), None).unwrap();
        assert!(last.as_str() > "~~");
    }

    #[test]
    fn moving_a_server_writes_one_order_when_it_fits() {
        let servers = build_servers(&[ordered("!a", Some("a")), ordered("!b", Some("c")), ordered("!c", Some("e"))]);
        let changes = server_order_changes(&servers, "!c", Some("!b"));
        assert_eq!(changes.len(), 1);
        assert_eq!(after(&servers, &changes), ["!a", "!c", "!b"]);
        let changes = server_order_changes(&servers, "!a", None);
        assert_eq!(changes.len(), 1);
        assert_eq!(after(&servers, &changes), ["!b", "!c", "!a"]);
        let changes = server_order_changes(&servers, "!c", Some("!a"));
        assert_eq!(after(&servers, &changes), ["!c", "!a", "!b"]);
    }

    #[test]
    fn moving_among_unordered_servers_orders_them_all() {
        let servers = build_servers(&[ordered("!a", None), ordered("!b", None), ordered("!c", None)]);
        let changes = server_order_changes(&servers, "!c", Some("!b"));
        assert_eq!(after(&servers, &changes), ["!a", "!c", "!b"]);
        // First among unordered ones needs only its own.
        let changes = server_order_changes(&servers, "!c", Some("!a"));
        assert_eq!(changes.len(), 1);
        assert_eq!(after(&servers, &changes), ["!c", "!a", "!b"]);
    }

    #[test]
    fn subspaces_become_categories_and_deeper_rooms_flatten() {
        let rooms = vec![
            space("!server", &["!rules", "!text", "!voice"]),
            room("!rules", RoomKind::Text),
            space("!text", &["!general", "!deep"]),
            room("!general", RoomKind::Text),
            space("!deep", &["!memes"]),
            room("!memes", RoomKind::Text),
            space("!voice", &["!lounge"]),
            room("!lounge", RoomKind::Voice),
        ];

        let servers = build_servers(&rooms);
        assert_eq!(servers.len(), 1);
        let s = &servers[0];
        assert_eq!(ids(&s.channels), ["!rules"]);
        assert_eq!(s.categories.len(), 2);
        assert_eq!(s.categories[0].space_id, "!text");
        assert_eq!(ids(&s.categories[0].channels), ["!general", "!memes"]);
        assert_eq!(s.categories[1].channels[0].kind, RoomKind::Voice);
    }

    #[test]
    fn rooms_closed_to_the_servers_members_are_private() {
        let restricted = |allow: &[&str]| JoinRule::Restricted { allow: allow.iter().map(|a| a.to_string()).collect() };
        let rooms = vec![
            space("!server", &["!open", "!secret", "!staff"]),
            RoomSnapshot { join_rule: restricted(&["!server"]), ..room("!open", RoomKind::Text) },
            RoomSnapshot { join_rule: JoinRule::Invite, ..room("!secret", RoomKind::Text) },
            RoomSnapshot { join_rule: JoinRule::Invite, ..space("!staff", &["!plans"]) },
            // A private category's channels are for its members.
            RoomSnapshot { join_rule: restricted(&["!staff"]), ..room("!plans", RoomKind::Text) },
        ];
        let s = &build_servers(&rooms)[0];
        let private: Vec<_> = s.channels.iter().map(|c| (c.room_id.as_str(), c.private)).collect();
        assert_eq!(private, [("!open", false), ("!secret", true)]);
        assert!(s.categories[0].private && s.categories[0].channels[0].private);
        assert!(!is_private(&JoinRule::Public, "!server"));
    }

    #[test]
    fn rooms_hidden_from_us_are_left_out_once_the_server_is_fully_listed() {
        let rooms = vec![space("!server", &["!general", "!hidden"]), room("!general", RoomKind::Text)];
        // Before the homeserver has listed the server's rooms, an unknown one is just unnamed.
        assert_eq!(ids(&build_servers(&rooms)[0].channels), ["!general", "!hidden"]);
        let complete = BTreeSet::from(["!server".to_owned()]);
        assert_eq!(ids(&build_servers_hiding(&rooms, &complete)[0].channels), ["!general"]);
    }

    #[test]
    fn spec_ordering_order_field_then_timestamp_then_id() {
        let mut s = space("!s", &[]);
        s.children = vec![
            ChildLink { room_id: "!late".into(), origin_server_ts: 9, ..Default::default() },
            ChildLink { room_id: "!b".into(), order: Some("b".into()), origin_server_ts: 5, ..Default::default() },
            ChildLink { room_id: "!a".into(), order: Some("a".into()), origin_server_ts: 6, ..Default::default() },
            ChildLink { room_id: "!early".into(), origin_server_ts: 1, ..Default::default() },
            // Non-printable order strings are ignored, falling back to the timestamp.
            ChildLink { room_id: "!bad".into(), order: Some("\u{7f}".into()), origin_server_ts: 2, ..Default::default() },
        ];
        let servers = build_servers(&[s]);
        assert_eq!(ids(&servers[0].channels), ["!a", "!b", "!early", "!bad", "!late"]);
    }

    #[test]
    fn nested_joined_space_is_not_its_own_server() {
        let rooms = vec![space("!top", &["!sub"]), space("!sub", &[])];
        let servers = build_servers(&rooms);
        assert_eq!(servers.len(), 1);
        assert_eq!(servers[0].space_id, "!top");
    }

    #[test]
    fn subspace_of_unjoined_parent_is_a_server() {
        let mut parent = space("!parent", &["!sub"]);
        parent.joined = false;
        let servers = build_servers(&[parent, space("!sub", &[])]);
        assert_eq!(servers.len(), 1);
        assert_eq!(servers[0].space_id, "!sub");
    }

    #[test]
    fn cycles_still_produce_one_server() {
        let rooms = vec![space("!a", &["!b"]), space("!b", &["!a", "!room"]), room("!room", RoomKind::Text)];
        let servers = build_servers(&rooms);
        assert_eq!(servers.len(), 1);
        let all: Vec<_> = servers[0].categories.iter().flat_map(|c| ids(&c.channels)).collect();
        assert_eq!(all, ["!room"]);
    }

    #[test]
    fn unknown_children_are_placeholder_channels_and_suggested_ones_auto_join() {
        let mut s = space("!s", &[]);
        s.children = vec![
            ChildLink { room_id: "!welcome".into(), suggested: true, ..Default::default() },
            ChildLink { room_id: "!offtopic".into(), ..Default::default() },
        ];
        let servers = build_servers(&[s]);
        let ch = &servers[0].channels[0];
        assert_eq!((ch.name.as_deref(), ch.joined), (None, false));
        assert_eq!(ids(&servers[0].suggested_to_join().into_iter().cloned().collect::<Vec<_>>()), ["!welcome"]);
    }

    #[test]
    fn channels_show_their_symbol_and_announcement_ones_a_megaphone() {
        let mut s = space("!s", &[]);
        s.children = vec![
            ChildLink { room_id: "!rules".into(), symbol: Some("rules".into()), ..Default::default() },
            ChildLink { room_id: "!news".into(), ..Default::default() },
            ChildLink { room_id: "!shouty".into(), symbol: Some("music".into()), ..Default::default() },
            ChildLink { room_id: "!chat".into(), ..Default::default() },
            ChildLink { room_id: "!unknown".into(), symbol: Some("rules".into()), ..Default::default() },
        ];
        let mut news = room("!news", RoomKind::Text);
        news.announcement = true;
        let mut shouty = room("!shouty", RoomKind::Text);
        shouty.announcement = true;
        let rooms = vec![s, room("!rules", RoomKind::Text), news, shouty, room("!chat", RoomKind::Text)];
        let servers = build_servers(&rooms);
        let symbol = |id: &str| servers[0].all_channels().find(|c| c.room_id == id).unwrap().symbol.clone();
        assert_eq!(symbol("!rules").as_deref(), Some("rules"));
        assert_eq!(symbol("!news").as_deref(), Some(ANNOUNCEMENT));
        let news = servers[0].all_channels().find(|c| c.room_id == "!news").unwrap();
        assert_eq!(news.own_symbol, None, "the megaphone is its role's, not its own");
        assert!(news.announcement, "others may follow it");
        let shouty = servers[0].all_channels().find(|c| c.room_id == "!shouty").unwrap();
        assert!(shouty.announcement, "whatever its symbol");
        assert!(!servers[0].all_channels().find(|c| c.room_id == "!chat").unwrap().announcement);
        assert_eq!(symbol("!shouty").as_deref(), Some("music"), "its own wins");
        assert_eq!(symbol("!chat"), None);
        assert_eq!(symbol("!unknown").as_deref(), Some("rules"), "known only by its link");
    }

    #[test]
    fn unread_rolls_up_from_joined_channels_only() {
        let mut a = room("!a", RoomKind::Text);
        a.unread = UnreadCounts { notifications: 3, highlights: 1, has_unread: true };
        let mut b = room("!b", RoomKind::Text);
        b.unread.notifications = 2;
        let mut gone = room("!gone", RoomKind::Text);
        gone.joined = false;
        gone.unread.notifications = 50;

        let rooms = vec![space("!s", &["!a", "!cat"]), space("!cat", &["!b", "!gone"]), a, b, gone];
        let s = &build_servers(&rooms)[0];
        assert_eq!(s.categories[0].unread.notifications, 2);
        assert_eq!(s.unread, UnreadCounts { notifications: 5, highlights: 1, has_unread: true });
    }

    #[test]
    fn muted_channels_add_nothing_and_a_fully_muted_server_is_muted() {
        let mut a = room("!a", RoomKind::Text);
        a.unread = UnreadCounts { notifications: 0, highlights: 0, has_unread: true };
        a.notify = NotifyLevel::Mute;
        let mut b = room("!b", RoomKind::Text);
        b.unread.has_unread = true;
        b.notify = NotifyLevel::Mentions;
        let mut gone = room("!gone", RoomKind::Text);
        gone.joined = false;

        let rooms = vec![space("!s", &["!a", "!b", "!gone"]), a.clone(), b.clone(), gone.clone()];
        let s = &build_servers(&rooms)[0];
        assert!(s.unread.has_unread, "the mentions-only channel still counts");
        assert!(!s.muted);

        b.notify = NotifyLevel::Mute;
        let rooms = vec![space("!s", &["!a", "!b", "!gone"]), a, b, gone];
        let s = &build_servers(&rooms)[0];
        assert_eq!(s.unread, UnreadCounts::default());
        assert!(s.muted, "unjoined channels don't stop a server counting as muted");
    }

    #[test]
    fn orphans_exclude_dms_spaces_and_space_rooms() {
        let mut dm = room("!dm", RoomKind::Text);
        dm.is_direct = true;
        let rooms = vec![space("!s", &["!in"]), room("!in", RoomKind::Text), room("!loose", RoomKind::Text), dm];
        let orphans: Vec<_> = orphan_rooms(&rooms).iter().map(|r| r.room_id.as_str()).collect();
        assert_eq!(orphans, ["!loose"]);
    }

    #[test]
    fn direct_messages_newest_first_then_by_name() {
        let dm = |id: &str, name: &str, at: Option<u64>| RoomSnapshot {
            is_direct: true,
            name: Some(name.into()),
            last_message: at.map(|timestamp| LastMessage { timestamp, ..Default::default() }),
            ..room(id, RoomKind::Text)
        };
        let mut left = dm("!left", "Zed", Some(9));
        left.joined = false;
        let rooms = vec![
            dm("!quiet-b", "Bea", None),
            dm("!old", "Old", Some(1)),
            room("!channel", RoomKind::Text),
            dm("!new", "New", Some(5)),
            dm("!quiet-a", "Al", None),
            left,
        ];
        let order: Vec<_> = direct_messages(&rooms).iter().map(|r| r.room_id.as_str()).collect();
        assert_eq!(order, ["!new", "!old", "!quiet-a", "!quiet-b"]);
    }
}
