//! Dart-facing mirrors of the model types.
//!
//! Kept separate from `miscord-model` so the model stays free of bridge
//! concerns and the Dart API only changes when we mean it to.

use flutter_rust_bridge::frb;
use miscord_core::model::{members, roles, spaces};
use miscord_core::snapshot;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ChannelKind {
    Text,
    Voice,
    /// A channel of posts, each a thread.
    Forum,
    /// A channel of pages.
    Docs,
}

#[derive(Debug, Clone, Copy, Default)]
pub struct Unread {
    pub notifications: u64,
    pub highlights: u64,
    pub has_unread: bool,
}

/// An emoji we've used (or a custom emoji's `mxc://` URI), and how often.
#[derive(Debug, Clone)]
pub struct RecentEmoji {
    pub emoji: String,
    pub uses: u64,
}

impl From<(String, u64)> for RecentEmoji {
    fn from((emoji, uses): (String, u64)) -> Self {
        Self { emoji, uses }
    }
}

/// When a channel notifies.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum NotifyLevel {
    /// Every message.
    #[default]
    All,
    /// Mentions and keywords only.
    Mentions,
    /// Never; muted channels don't show as unread either.
    Mute,
}

/// What DMs and group rooms (channels too) notify for when they have no
/// level of their own, and the words that count as mentions.
#[derive(Debug, Clone)]
pub struct NotifyDefaults {
    pub direct: NotifyLevel,
    pub group: NotifyLevel,
    pub keywords: Vec<String>,
}

/// The homeserver's limits; see [`miscord_core::limits`]. Unknown ones are
/// none.
#[derive(Debug, Clone)]
pub struct ServerLimits {
    /// The biggest upload, in bytes.
    pub upload: Option<u64>,
    /// The biggest message, in bytes.
    pub message: u64,
    /// The sharpest stream: lines high and frames a second.
    pub stream_height: Option<u32>,
    pub stream_fps: Option<u32>,
}

impl From<miscord_core::limits::Limits> for ServerLimits {
    fn from(l: miscord_core::limits::Limits) -> Self {
        Self {
            upload: l.upload,
            message: l.message,
            stream_height: l.stream.map(|s| s.height),
            stream_fps: l.stream.map(|s| s.fps),
        }
    }
}

impl From<miscord_core::notifications::NotifyDefaults> for NotifyDefaults {
    fn from(d: miscord_core::notifications::NotifyDefaults) -> Self {
        Self { direct: d.direct.into(), group: d.group.into(), keywords: d.keywords }
    }
}

impl From<spaces::NotifyLevel> for NotifyLevel {
    fn from(l: spaces::NotifyLevel) -> Self {
        match l {
            spaces::NotifyLevel::All => Self::All,
            spaces::NotifyLevel::Mentions => Self::Mentions,
            spaces::NotifyLevel::Mute => Self::Mute,
        }
    }
}

impl From<NotifyLevel> for spaces::NotifyLevel {
    fn from(l: NotifyLevel) -> Self {
        match l {
            NotifyLevel::All => Self::All,
            NotifyLevel::Mentions => Self::Mentions,
            NotifyLevel::Mute => Self::Mute,
        }
    }
}

/// A super reaction as it arrives; see
/// [`crate::api::client::MiscordClient::watch_super_reactions`].
#[derive(Debug, Clone)]
pub struct SuperReaction {
    pub room_id: String,
    /// The message reacted to.
    pub event_id: String,
    pub key: String,
    pub sender: String,
    /// It took the place of the sender's plain reaction with that emoji.
    pub upgraded: bool,
}

impl From<miscord_core::super_reactions::SuperReaction> for SuperReaction {
    fn from(r: miscord_core::super_reactions::SuperReaction) -> Self {
        Self { room_id: r.room_id, event_id: r.event_id, key: r.key, sender: r.sender, upgraded: r.upgraded }
    }
}

/// A message by where it is.
#[derive(Debug, Clone)]
pub struct MessageRef {
    pub room_id: String,
    pub event_id: String,
}

/// A message (or invite) that should notify; see [`crate::api::client::MiscordClient::watch_notifications`].
#[derive(Debug, Clone)]
pub struct MessageNotification {
    pub room_id: String,
    pub event_id: Option<String>,
    pub sender_id: String,
    pub sender_name: String,
    pub sender_avatar: Option<String>,
    pub room_name: Option<String>,
    pub is_direct: bool,
    /// Plain text: the message, or what happened ("Sent an image").
    pub body: String,
    /// A mention or keyword.
    pub highlight: bool,
    pub invite: bool,
    /// Milliseconds since the epoch.
    pub timestamp: u64,
    /// The thread's root, for a reply in a thread.
    pub thread_root: Option<String>,
    /// The server (top-level space) the room is a channel of, if any.
    pub server_name: Option<String>,
    /// The conversation's picture: the server's icon for a channel, the
    /// room's outside a server, none for a DM.
    pub conversation_avatar: Option<String>,
    /// How often its conversation alerts; always there from the core.
    pub cadence: Option<NotifyCadence>,
    /// We posted there just before: it needn't pop up.
    pub talking: Option<bool>,
    /// From a background check: how long ago (ms) our account was active
    /// on another device, 0 for now.
    pub active_elsewhere_ms: Option<u64>,
    /// From a VIP or in a VIP conversation: it always gets through.
    pub vip: Option<bool>,
    /// Someone asking to join a room or server we can let them into.
    pub join_request: Option<bool>,
}

/// People and conversations that always get through; see
/// `miscord_core::vip`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct VipSettings {
    pub people: Vec<String>,
    pub rooms: Vec<String>,
}

/// How often a conversation alerts; see `miscord_core::cadence`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum NotifyCadence {
    EveryMessage,
    OnceUntilLook,
    Automatic,
}

impl From<miscord_core::cadence::Cadence> for NotifyCadence {
    fn from(c: miscord_core::cadence::Cadence) -> Self {
        use miscord_core::cadence::Cadence as C;
        match c {
            C::EveryMessage => Self::EveryMessage,
            C::OnceUntilLook => Self::OnceUntilLook,
            C::Automatic => Self::Automatic,
        }
    }
}

impl From<NotifyCadence> for miscord_core::cadence::Cadence {
    fn from(c: NotifyCadence) -> Self {
        match c {
            NotifyCadence::EveryMessage => Self::EveryMessage,
            NotifyCadence::OnceUntilLook => Self::OnceUntilLook,
            NotifyCadence::Automatic => Self::Automatic,
        }
    }
}

/// Every cadence chosen; see `miscord_core::cadence::CadenceSettings`.
#[derive(Debug, Clone)]
pub struct CadenceSettings {
    pub default: NotifyCadence,
    pub direct: NotifyCadence,
    /// By server (space ID).
    pub servers: Vec<(String, NotifyCadence)>,
    /// By room.
    pub rooms: Vec<(String, NotifyCadence)>,
}

impl From<miscord_core::cadence::CadenceSettings> for CadenceSettings {
    fn from(s: miscord_core::cadence::CadenceSettings) -> Self {
        Self {
            default: s.default.into(),
            direct: s.direct.into(),
            servers: s.servers.into_iter().map(|(k, v)| (k, v.into())).collect(),
            rooms: s.rooms.into_iter().map(|(k, v)| (k, v.into())).collect(),
        }
    }
}

impl From<miscord_core::notifications::MessageNotification> for MessageNotification {
    fn from(n: miscord_core::notifications::MessageNotification) -> Self {
        Self {
            room_id: n.room_id,
            event_id: n.event_id,
            sender_id: n.sender_id,
            sender_name: n.sender_name,
            sender_avatar: n.sender_avatar,
            room_name: n.room_name,
            is_direct: n.is_direct,
            body: n.body,
            highlight: n.highlight,
            invite: n.invite,
            timestamp: n.timestamp,
            thread_root: n.thread_root,
            server_name: n.server_name,
            conversation_avatar: n.conversation_avatar,
            cadence: Some(n.cadence.into()),
            talking: Some(n.talking),
            active_elsewhere_ms: n.active_elsewhere_ms,
            vip: Some(n.vip),
            join_request: Some(n.join_request),
        }
    }
}

/// A message in the mentions inbox.
#[derive(Debug, Clone)]
pub struct Mention {
    pub message: MessageNotification,
    /// You've read the channel (or thread) past it.
    pub read: bool,
}

impl From<miscord_core::mentions::Mention> for Mention {
    fn from(m: miscord_core::mentions::Mention) -> Self {
        Self { message: m.message.into(), read: m.read }
    }
}

/// A room in the unreads view, and its unread messages.
#[derive(Debug, Clone)]
pub struct UnreadRoom {
    pub room_id: String,
    /// Oldest first.
    pub messages: Vec<MessageNotification>,
    /// There are older unread messages than these.
    pub more: bool,
    /// Marked unread by hand, with nothing new in it.
    pub marked: bool,
    /// With no messages to show, how many unread ones there are all the
    /// same: ones Miscord can't decrypt yet, or doesn't have.
    pub unseen: u32,
    pub reason: UnreadReason,
}

/// Why a room comes where it does in Catch up, most important first.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum UnreadReason {
    /// A DM.
    Direct,
    /// A message that mentions us.
    Mention,
    /// From a VIP, or a VIP conversation.
    Vip,
    /// New replies in a thread we follow.
    Thread,
    /// Anything else, grouped by server.
    Channel,
    /// Unread, with nothing Miscord can show in Catch up.
    Unseen,
    /// Marked unread by hand, with nothing new in it.
    Marked,
}

impl From<miscord_core::unreads::UnreadReason> for UnreadReason {
    fn from(r: miscord_core::unreads::UnreadReason) -> Self {
        use miscord_core::unreads::UnreadReason as R;
        match r {
            R::Direct => Self::Direct,
            R::Mention => Self::Mention,
            R::Vip => Self::Vip,
            R::Thread => Self::Thread,
            R::Channel => Self::Channel,
            R::Unseen => Self::Unseen,
            R::Marked => Self::Marked,
        }
    }
}

impl From<miscord_core::unreads::UnreadRoom> for UnreadRoom {
    fn from(r: miscord_core::unreads::UnreadRoom) -> Self {
        Self {
            room_id: r.room_id,
            messages: r.messages.into_iter().map(Into::into).collect(),
            more: r.more,
            marked: r.marked,
            unseen: r.unseen,
            reason: r.reason.into(),
        }
    }
}

#[derive(Debug, Clone)]
pub struct Channel {
    pub room_id: String,
    pub name: Option<String>,
    pub topic: Option<String>,
    pub kind: ChannelKind,
    pub joined: bool,
    pub suggested: bool,
    pub via: Vec<String>,
    pub unread: Unread,
    pub notify: NotifyLevel,
    /// Only people added to it can see and join it.
    pub private: bool,
    /// Its own icon, shown in place of `#`.
    pub avatar_url: Option<String>,
    /// The symbol shown in place of `#` when it has no icon, by name, as
    /// `announcement`.
    pub symbol: Option<String>,
    /// The symbol it was given itself, if any; [Self::symbol] can be an
    /// announcement channel's megaphone.
    pub own_symbol: Option<String>,
    /// Only those with a role may post: other servers can follow it.
    pub announcement: bool,
    /// For adults: behind an "18 or over" the first time, pictures blurred.
    pub nsfw: bool,
    /// Voice channels: a stage, where a few speak and the rest listen.
    pub stage: bool,
    /// A temporary channel's end, in ms since the epoch.
    pub expires: Option<u64>,
    /// Upgraded to this room, which we haven't joined yet.
    pub moved_to: Option<String>,
}

#[derive(Debug, Clone)]
pub struct Category {
    pub space_id: String,
    pub name: Option<String>,
    pub channels: Vec<Channel>,
    pub unread: Unread,
    /// We may add channels to it and remove them.
    pub can_manage: bool,
    /// Only people added to it can see and join it.
    pub private: bool,
}

#[derive(Debug, Clone)]
#[frb(non_opaque)]
pub struct Server {
    pub space_id: String,
    pub name: Option<String>,
    pub avatar_url: Option<String>,
    pub channels: Vec<Channel>,
    pub categories: Vec<Category>,
    pub unread: Unread,
    /// Every joined channel is muted.
    pub muted: bool,
    /// We may add channels and categories, and remove them.
    pub can_manage: bool,
    /// We may invite people.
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
    pub tagline: Option<String>,
    /// It has a server guide for newcomers.
    #[frb(default = false)]
    pub has_guide: bool,
    /// People in it.
    #[frb(default = 0)]
    pub member_count: u32,
    /// Upgraded to this space, which we haven't joined yet.
    pub moved_to: Option<String>,
}

/// The newest message in a DM.
#[derive(Debug, Clone)]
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

#[derive(Debug, Clone)]
pub struct RoomSummary {
    pub room_id: String,
    pub name: Option<String>,
    pub avatar_url: Option<String>,
    pub unread: Unread,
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

/// Where OBS sends a stream (WHIP), and the key it sends as its bearer token.
#[derive(Debug, Clone)]
pub struct StreamKey {
    pub url: String,
    pub key: String,
}

/// A room, DM or server someone invited us to.
#[derive(Debug, Clone)]
pub struct Invite {
    pub room_id: String,
    pub name: Option<String>,
    pub topic: Option<String>,
    pub avatar_url: Option<String>,
    /// A Matrix space: joining it joins a server.
    pub is_server: bool,
    pub is_direct: bool,
    pub inviter_id: Option<String>,
    pub inviter_name: Option<String>,
    pub inviter_avatar: Option<String>,
    /// From someone we share no room with: a message request.
    pub request: bool,
    /// Marked as a friend request.
    pub friend_request: bool,
    /// From someone our invite rules turn away, which the homeserver
    /// didn't: kept with the message requests.
    pub filtered: bool,
}

/// Where we stand with someone.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FriendStanding {
    Friends,
    /// We asked; they haven't answered.
    Sent,
    /// They asked; we haven't answered.
    Received,
}

/// A friend, or a request either way, in a one-to-one DM.
#[derive(Debug, Clone)]
pub struct Friend {
    pub user_id: String,
    pub room_id: String,
    pub standing: FriendStanding,
    /// Since when (ms).
    pub since: u64,
}

#[derive(Debug, Clone, Default)]
pub struct ServerList {
    pub servers: Vec<Server>,
    pub orphans: Vec<RoomSummary>,
    /// Most recent conversation first.
    pub direct_messages: Vec<RoomSummary>,
    /// Closed until someone writes again; for the quick switcher.
    pub closed_direct_messages: Vec<RoomSummary>,
    /// Pinned DMs' room IDs, in the order they're pinned in.
    pub pinned_dms: Vec<String>,
    pub invites: Vec<Invite>,
    /// Friends and requests either way in DMs we're in; a request that
    /// came as an invite is among [`Self::invites`].
    pub friends: Vec<Friend>,
    /// Chats chat apps brought in, and whose.
    pub app_chats: Vec<AppChat>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Recovery {
    Unknown,
    Enabled,
    Disabled,
    Incomplete,
}

/// How the server wants to know it's you before an identity reset.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum IdentityResetAuth {
    /// It didn't ask: the reset is done.
    None,
    /// The account's password.
    Password,
    /// Approval on the account's page, at `url`.
    Browser { url: String },
    /// A way Miscord can't offer; the account's own page can do it.
    Unsupported,
}

impl From<miscord_core::session::IdentityResetAuth> for IdentityResetAuth {
    fn from(auth: miscord_core::session::IdentityResetAuth) -> Self {
        use miscord_core::session::IdentityResetAuth as Core;
        match auth {
            Core::None => Self::None,
            Core::Password => Self::Password,
            Core::Browser { url } => Self::Browser { url },
            Core::Unsupported => Self::Unsupported,
        }
    }
}

/// Whether this session can read encrypted messages.
#[derive(Debug, Clone, Copy)]
pub struct Security {
    pub verified: bool,
    pub recovery: Recovery,
}

impl From<miscord_core::Security> for Security {
    fn from(s: miscord_core::Security) -> Self {
        Self {
            verified: s.verified,
            recovery: match s.recovery {
                miscord_core::Recovery::Unknown => Recovery::Unknown,
                miscord_core::Recovery::Enabled => Recovery::Enabled,
                miscord_core::Recovery::Disabled => Recovery::Disabled,
                miscord_core::Recovery::Incomplete => Recovery::Incomplete,
            },
        }
    }
}

/// Something that happened to the session's tokens.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SessionEvent {
    /// New tokens: save the session again.
    TokensRefreshed,
    /// The server no longer accepts this session; sign in again.
    SignedOut { soft_logout: bool },
}

impl From<miscord_core::SessionEvent> for SessionEvent {
    fn from(e: miscord_core::SessionEvent) -> Self {
        match e {
            miscord_core::SessionEvent::TokensRefreshed => Self::TokensRefreshed,
            miscord_core::SessionEvent::SignedOut { soft_logout } => Self::SignedOut { soft_logout },
        }
    }
}

#[derive(Debug, Clone)]
pub enum SyncStatus {
    Running,
    /// The connection dropped; sync tries again by itself.
    Reconnecting { message: String },
    Stopped,
    Failed { message: String },
}

impl From<spaces::UnreadCounts> for Unread {
    fn from(u: spaces::UnreadCounts) -> Self {
        Self { notifications: u.notifications, highlights: u.highlights, has_unread: u.has_unread }
    }
}

impl From<spaces::Channel> for Channel {
    fn from(c: spaces::Channel) -> Self {
        Self {
            room_id: c.room_id,
            name: c.name,
            topic: c.topic,
            // A space can only reach the channel list as an unknown placeholder.
            kind: match (c.kind, c.forum, c.docs) {
                (spaces::RoomKind::Voice, _, _) => ChannelKind::Voice,
                (_, _, true) => ChannelKind::Docs,
                (_, true, _) => ChannelKind::Forum,
                _ => ChannelKind::Text,
            },
            joined: c.joined,
            suggested: c.suggested,
            via: c.via,
            unread: c.unread.into(),
            notify: c.notify.into(),
            private: c.private,
            avatar_url: c.avatar_url,
            symbol: c.symbol,
            own_symbol: c.own_symbol,
            announcement: c.announcement,
            nsfw: c.nsfw,
            stage: c.stage,
            expires: c.expires,
            moved_to: c.moved_to,
        }
    }
}

/// Drops channels we know nothing about: not joined, and the space
/// hierarchy didn't describe them, so the user can't see or join them.
fn visible(channels: Vec<spaces::Channel>) -> Vec<Channel> {
    channels.into_iter().filter(|c| c.joined || c.name.is_some()).map(Into::into).collect()
}

impl From<spaces::Category> for Category {
    fn from(c: spaces::Category) -> Self {
        Self {
            space_id: c.space_id,
            name: c.name,
            channels: visible(c.channels),
            unread: c.unread.into(),
            can_manage: c.can_manage,
            private: c.private,
        }
    }
}

impl From<spaces::Server> for Server {
    fn from(s: spaces::Server) -> Self {
        Self {
            space_id: s.space_id,
            name: s.name,
            avatar_url: s.avatar_url,
            channels: visible(s.channels),
            categories: s.categories.into_iter().map(Into::into).collect(),
            unread: s.unread.into(),
            muted: s.muted,
            can_manage: s.can_manage,
            can_invite: s.can_invite,
            shareable: s.shareable,
            join_requests: s.join_requests,
            banner_url: s.banner_url,
            accent_color: s.accent_color,
            welcome_channel: s.welcome_channel,
            tagline: s.tagline,
            has_guide: s.has_guide,
            member_count: s.member_count.try_into().unwrap_or(u32::MAX),
            moved_to: s.moved_to,
        }
    }
}

impl From<snapshot::RoomSummary> for RoomSummary {
    fn from(r: snapshot::RoomSummary) -> Self {
        Self {
            room_id: r.room_id,
            name: r.name,
            avatar_url: r.avatar_url,
            unread: r.unread.into(),
            notify: r.notify.into(),
            last_message: r.last_message.map(|m| LastMessage {
                sender_id: m.sender_id,
                sender_name: m.sender_name,
                body: m.body,
                timestamp: m.timestamp,
                own: m.own,
            }),
            member_count: r.member_count,
            dm_partner: r.dm_partner,
            pinned: r.pinned,
            moved_to: r.moved_to,
        }
    }
}

impl From<snapshot::Invite> for Invite {
    fn from(i: snapshot::Invite) -> Self {
        Self {
            room_id: i.room_id,
            name: i.name,
            topic: i.topic,
            avatar_url: i.avatar_url,
            is_server: i.kind == spaces::RoomKind::Space,
            is_direct: i.is_direct,
            inviter_id: i.inviter_id,
            inviter_name: i.inviter_name,
            inviter_avatar: i.inviter_avatar,
            request: i.request,
            friend_request: i.friend_request,
            filtered: i.filtered,
        }
    }
}

impl From<snapshot::ServerList> for ServerList {
    fn from(l: snapshot::ServerList) -> Self {
        Self {
            servers: l.servers.into_iter().map(Into::into).collect(),
            orphans: l.orphans.into_iter().map(Into::into).collect(),
            direct_messages: l.direct_messages.into_iter().map(Into::into).collect(),
            closed_direct_messages: l.closed_direct_messages.into_iter().map(Into::into).collect(),
            pinned_dms: l.pinned_dms,
            invites: l.invites.into_iter().map(Into::into).collect(),
            friends: l
                .friends
                .into_iter()
                .map(|f| Friend {
                    user_id: f.user_id,
                    room_id: f.room_id,
                    standing: match f.standing {
                        miscord_core::friends::Standing::Friends => FriendStanding::Friends,
                        miscord_core::friends::Standing::Sent => FriendStanding::Sent,
                        miscord_core::friends::Standing::Received => FriendStanding::Received,
                    },
                    since: f.since,
                })
                .collect(),
            app_chats: l.app_chats.into_iter().map(|(room_id, app)| AppChat { room_id, app }).collect(),
        }
    }
}

/// The signed-in user.
#[derive(Debug, Clone)]
pub struct Profile {
    pub user_id: String,
    pub display_name: Option<String>,
    pub avatar_url: Option<String>,
}

impl From<miscord_core::Profile> for Profile {
    fn from(p: miscord_core::Profile) -> Self {
        Self { user_id: p.user_id, display_name: p.display_name, avatar_url: p.avatar_url }
    }
}

/// An emoji and a few words, like Discord's custom status.
#[derive(Debug, Clone)]
pub struct UserStatus {
    pub emoji: String,
    pub text: String,
    /// When it clears itself, in ms since the epoch.
    pub expires_ts: Option<u64>,
}

/// The colour someone wants their name in (MSC4522), `#rrggbb`: light for
/// dark themes, dark for light themes. At least one is set.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NameColor {
    pub on_dark: Option<String>,
    pub on_light: Option<String>,
}

impl From<miscord_core::profiles::NameColor> for NameColor {
    fn from(n: miscord_core::profiles::NameColor) -> Self {
        Self { on_dark: n.on_dark, on_light: n.on_light }
    }
}

impl From<NameColor> for miscord_core::profiles::NameColor {
    fn from(n: NameColor) -> Self {
        Self { on_dark: n.on_dark, on_light: n.on_light }
    }
}

/// A server's short tag and badge, which its members may wear.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ServerTag {
    /// One to four letters or digits.
    pub text: String,
    /// A built-in badge's id.
    pub badge: Option<String>,
    /// Two `#rrggbb`, start then end; empty for the app's accent.
    pub colors: Vec<String>,
}

impl From<miscord_core::servers::ServerTag> for ServerTag {
    fn from(t: miscord_core::servers::ServerTag) -> Self {
        Self { text: t.text, badge: t.badge, colors: t.colors }
    }
}

impl From<ServerTag> for miscord_core::servers::ServerTag {
    fn from(t: ServerTag) -> Self {
        Self { text: t.text, badge: t.badge, colors: t.colors }
    }
}

/// A server's welcome page, Discord's "Server Guide": a welcome, its rules
/// and the channels to start in.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ServerGuide {
    /// A few lines of welcome, in Markdown.
    pub welcome: Option<String>,
    pub rules: Vec<String>,
    pub channels: Vec<GuideChannel>,
}

/// A channel to start in, with a line saying what it's for.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct GuideChannel {
    pub room_id: String,
    pub note: Option<String>,
}

impl From<miscord_core::servers::ServerGuide> for ServerGuide {
    fn from(g: miscord_core::servers::ServerGuide) -> Self {
        Self {
            welcome: g.welcome,
            rules: g.rules,
            channels: g.channels.into_iter().map(|c| GuideChannel { room_id: c.room_id, note: c.note }).collect(),
        }
    }
}

impl From<ServerGuide> for miscord_core::servers::ServerGuide {
    fn from(g: ServerGuide) -> Self {
        Self {
            welcome: g.welcome,
            rules: g.rules,
            channels: g
                .channels
                .into_iter()
                .map(|c| miscord_core::servers::GuideChannel { room_id: c.room_id, note: c.note })
                .collect(),
        }
    }
}

/// How a server looks to newcomers: on its invites and its guide.
#[derive(Debug, Clone)]
pub struct ServerLook {
    pub banner_url: Option<String>,
    pub splash_url: Option<String>,
    pub accent_color: Option<String>,
    pub tagline: Option<String>,
    pub guide: Option<ServerGuide>,
}

impl From<miscord_core::servers::Look> for ServerLook {
    fn from(l: miscord_core::servers::Look) -> Self {
        Self {
            banner_url: l.banner_url,
            splash_url: l.splash_url,
            accent_color: l.accent_color,
            tagline: l.tagline,
            guide: l.guide.map(Into::into),
        }
    }
}

/// A server's tag worn beside someone's name.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WornTag {
    pub server_id: String,
    pub tag: ServerTag,
}

/// A server's tag and whether we wear it.
#[derive(Debug, Clone)]
pub struct ServerTagState {
    pub tag: Option<ServerTag>,
    pub wearing: bool,
}

impl From<miscord_core::servers::TagState> for ServerTagState {
    fn from(s: miscord_core::servers::TagState) -> Self {
        Self { tag: s.tag.map(Into::into), wearing: s.wearing }
    }
}

/// Everything a profile card shows; see `miscord_core::profiles`.
#[derive(Debug, Clone)]
pub struct UserCard {
    pub user_id: String,
    pub display_name: Option<String>,
    pub avatar_url: Option<String>,
    pub pronouns: Option<String>,
    pub bio: Option<String>,
    /// Their own few words beside their name in this server ("GM").
    pub label: Option<String>,
    pub banner_url: Option<String>,
    /// `#rrggbb`.
    pub accent_color: Option<String>,
    /// A profile theme's two colours, top then bottom; empty for none.
    pub theme_colors: Vec<String>,
    /// A built-in avatar decoration's id.
    pub avatar_decoration: Option<String>,
    /// A built-in nameplate's id.
    pub nameplate: Option<String>,
    /// A built-in profile effect's id.
    pub profile_effect: Option<String>,
    /// The server tag they wear, checked against the server's when we're in it.
    pub server_tag: Option<WornTag>,
    pub name_color: Option<NameColor>,
    pub status: Option<UserStatus>,
    pub time_zone: Option<String>,
    /// Their time zone's offset from UTC now, for their local time.
    pub utc_offset_minutes: Option<i32>,
    /// What they're playing, a game first, up to when it's known to count.
    pub playing: Vec<PlayingNow>,
    /// Their accounts elsewhere, in their order.
    pub links: Vec<LinkedAccount>,
}

/// An account elsewhere on a profile.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LinkedAccount {
    pub kind: LinkedAccountKind,
    /// The account's page, `https://`.
    pub url: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LinkedAccountKind {
    Steam,
    Twitch,
    Youtube,
    Github,
    Mastodon,
    Bluesky,
    Website,
}

/// Whether a linked account says it's theirs.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LinkCheck {
    LinksBack,
    DoesNot,
    /// The site can't be asked (Twitch, YouTube), or didn't answer.
    CantTell,
}

impl From<miscord_core::linked_accounts::Check> for LinkCheck {
    fn from(c: miscord_core::linked_accounts::Check) -> Self {
        use miscord_core::linked_accounts::Check;
        match c {
            Check::LinksBack => Self::LinksBack,
            Check::DoesNot => Self::DoesNot,
            Check::CantTell => Self::CantTell,
        }
    }
}

impl From<miscord_core::linked_accounts::Kind> for LinkedAccountKind {
    fn from(k: miscord_core::linked_accounts::Kind) -> Self {
        use miscord_core::linked_accounts::Kind;
        match k {
            Kind::Steam => Self::Steam,
            Kind::Twitch => Self::Twitch,
            Kind::Youtube => Self::Youtube,
            Kind::Github => Self::Github,
            Kind::Mastodon => Self::Mastodon,
            Kind::Bluesky => Self::Bluesky,
            Kind::Website => Self::Website,
        }
    }
}

impl From<LinkedAccountKind> for miscord_core::linked_accounts::Kind {
    fn from(k: LinkedAccountKind) -> Self {
        match k {
            LinkedAccountKind::Steam => Self::Steam,
            LinkedAccountKind::Twitch => Self::Twitch,
            LinkedAccountKind::Youtube => Self::Youtube,
            LinkedAccountKind::Github => Self::Github,
            LinkedAccountKind::Mastodon => Self::Mastodon,
            LinkedAccountKind::Bluesky => Self::Bluesky,
            LinkedAccountKind::Website => Self::Website,
        }
    }
}

impl From<miscord_core::linked_accounts::Link> for LinkedAccount {
    fn from(l: miscord_core::linked_accounts::Link) -> Self {
        Self { kind: l.kind.into(), url: l.url }
    }
}

impl From<LinkedAccount> for miscord_core::linked_accounts::Link {
    fn from(l: LinkedAccount) -> Self {
        Self { kind: l.kind.into(), url: l.url }
    }
}

/// Something someone's playing, as their rich presence says (MSC4544).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PlayingNow {
    pub game: bool,
    /// Streaming: the Live mark. Neither this nor [`Self::game`] is music.
    pub live: bool,
    /// The game, or the track.
    pub name: String,
    pub artist: Option<String>,
    pub album: Option<String>,
    /// The player, or where a game came from.
    pub app: Option<String>,
    pub details: Option<String>,
    /// When it started, and when the track ends (ms since the epoch).
    pub since: Option<u64>,
    pub ends: Option<u64>,
    /// An `mxc://` picture.
    pub picture: Option<String>,
    /// When it stops counting, unless it's said again (ms since the epoch).
    pub until: Option<u64>,
    /// The track's page on a music site, to listen along.
    pub link: Option<String>,
    /// The game's Discord application, when friends can ask to join.
    pub join: Option<String>,
}

impl From<miscord_core::activity::Activity> for PlayingNow {
    fn from(a: miscord_core::activity::Activity) -> Self {
        Self {
            game: a.kind == miscord_core::activity::Kind::Game,
            live: a.kind == miscord_core::activity::Kind::Live,
            name: a.name,
            artist: a.artist,
            album: a.album,
            app: a.app,
            details: a.details,
            since: a.since,
            ends: a.ends,
            picture: a.picture,
            until: None,
            link: a.link,
            join: a.join,
        }
    }
}

/// A profile card kept on disk, and when it was fetched (ms since the
/// epoch; 0 when sync has shown it changed since).
#[derive(Debug, Clone)]
pub struct KeptCard {
    pub card: UserCard,
    pub fetched_ms: u64,
}

impl From<miscord_core::profiles::UserCard> for UserCard {
    fn from(c: miscord_core::profiles::UserCard) -> Self {
        Self {
            user_id: c.user_id,
            display_name: c.display_name,
            avatar_url: c.avatar_url,
            pronouns: c.pronouns,
            bio: c.bio,
            label: c.label,
            banner_url: c.banner_url,
            accent_color: c.accent_color,
            theme_colors: c.theme_colors,
            avatar_decoration: c.avatar_decoration,
            nameplate: c.nameplate,
            profile_effect: c.profile_effect,
            server_tag: c.server_tag.map(|w| WornTag { server_id: w.server_id, tag: w.tag.into() }),
            name_color: c.name_color.map(Into::into),
            status: c.status.map(|s| UserStatus { emoji: s.emoji, text: s.text, expires_ts: s.expires_ts }),
            time_zone: c.time_zone,
            utc_offset_minutes: c.utc_offset_minutes,
            playing: c
                .activity
                .into_iter()
                .map(|a| PlayingNow { until: c.activity_until, ..a.into() })
                .collect(),
            links: c.links.into_iter().map(Into::into).collect(),
        }
    }
}

/// How we look in one server, over our profile; anything unset comes from
/// the profile.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct ServerProfile {
    pub name: Option<String>,
    /// `mxc://`.
    pub avatar_url: Option<String>,
    pub bio: Option<String>,
    /// `mxc://`.
    pub banner_url: Option<String>,
    /// A few words beside our name there ("GM"), not a role.
    pub label: Option<String>,
}

impl From<miscord_core::profiles::ServerProfile> for ServerProfile {
    fn from(p: miscord_core::profiles::ServerProfile) -> Self {
        Self { name: p.name, avatar_url: p.avatar_url, bio: p.bio, banner_url: p.banner_url, label: p.label }
    }
}

impl From<ServerProfile> for miscord_core::profiles::ServerProfile {
    fn from(p: ServerProfile) -> Self {
        Self { name: p.name, avatar_url: p.avatar_url, bio: p.bio, banner_url: p.banner_url, label: p.label }
    }
}

/// A server's tag we could wear, with the server's name.
#[derive(Debug, Clone)]
pub struct WearableTag {
    pub server_id: String,
    pub server_name: Option<String>,
    pub tag: ServerTag,
}

/// One change to our own profile. `None` clears the field.
#[derive(Debug, Clone)]
pub enum ProfileEdit {
    DisplayName(Option<String>),
    Pronouns(Option<String>),
    Bio(Option<String>),
    AccentColor(Option<String>),
    /// Two `#rrggbb` colours, top then bottom; empty clears it.
    ThemeColors(Vec<String>),
    AvatarDecoration(Option<String>),
    Nameplate(Option<String>),
    ProfileEffect(Option<String>),
    /// `None` clears it.
    NameColor(Option<NameColor>),
    Status(Option<UserStatus>),
    /// Shows this device's time zone on our profile, kept up to date, or not.
    ShareTimeZone(bool),
    /// Our accounts elsewhere, in order; each tidied as it's kept.
    Links(Vec<LinkedAccount>),
}

impl From<ProfileEdit> for miscord_core::profiles::ProfileEdit {
    fn from(e: ProfileEdit) -> Self {
        use miscord_core::profiles::Status;
        match e {
            ProfileEdit::DisplayName(v) => Self::DisplayName(v),
            ProfileEdit::Pronouns(v) => Self::Pronouns(v),
            ProfileEdit::Bio(v) => Self::Bio(v),
            ProfileEdit::AccentColor(v) => Self::AccentColor(v),
            ProfileEdit::ThemeColors(v) => Self::ThemeColors(v),
            ProfileEdit::AvatarDecoration(v) => Self::AvatarDecoration(v),
            ProfileEdit::Nameplate(v) => Self::Nameplate(v),
            ProfileEdit::ProfileEffect(v) => Self::ProfileEffect(v),
            ProfileEdit::NameColor(v) => Self::NameColor(v.map(Into::into)),
            ProfileEdit::Status(v) => {
                Self::Status(v.map(|s| Status { emoji: s.emoji, text: s.text, expires_ts: s.expires_ts }))
            }
            ProfileEdit::ShareTimeZone(on) => Self::ShareTimeZone(on),
            ProfileEdit::Links(links) => Self::Links(links.into_iter().map(Into::into).collect()),
        }
    }
}

/// What a server's or channel's settings page shows, and what we may change.
// Lets its fields take defaults in Dart.
#[frb(non_opaque)]
#[derive(Debug, Clone)]
pub struct RoomSettings {
    /// The name it was given; none when it has none of its own.
    pub name: Option<String>,
    pub topic: Option<String>,
    pub avatar_url: Option<String>,
    /// Anyone may join, not just people invited (or a server's members).
    pub open: bool,
    /// Anyone may ask to join it.
    pub knock: bool,
    pub encrypted: bool,
    /// Listed in the homeserver's directory, so Discover shows it.
    pub listed: bool,
    pub can_rename: bool,
    pub can_change_topic: bool,
    pub can_change_avatar: bool,
    pub can_change_access: bool,
    /// Channels and categories: only people added can see and join it.
    pub private: bool,
    /// We may add people to it.
    pub can_invite: bool,
    /// We may ban people (from a server, its bans to lift).
    #[frb(default = false)]
    pub can_ban: bool,
    /// Private channels and categories: the roles whose members may join.
    pub roles: Vec<String>,
    /// Servers only: Miscord's banner, accent colour and tag.
    pub banner_url: Option<String>,
    pub accent_color: Option<String>,
    pub tag: Option<ServerTag>,
    pub can_change_look: bool,
    /// Links are previewed here unless people choose otherwise.
    pub link_previews: bool,
    pub can_change_link_previews: bool,
    /// Whether we can set the channel's background for everyone.
    pub can_change_background: bool,
    /// Its address, like `#haven:example.org`.
    pub address: Option<String>,
    pub can_change_address: bool,
    /// Channels: seconds between each person's messages, 0 for none.
    pub slow_mode: u32,
    pub can_change_slow_mode: bool,
    /// Voice channels: their calls' voice and stream quality in kbps, 0
    /// for the default; servers: the most their voice channels may be set
    /// to, 0 for no limit.
    pub voice_kbps: u32,
    pub stream_kbps: u32,
    /// Servers only: the channel newcomers land in, and are joined to.
    pub welcome_channel: Option<String>,
    /// Servers only: what its channels notify members for until they
    /// choose (all or mentions); `None` for their account's default.
    pub default_notify: Option<NotifyLevel>,
    /// Servers only: the line under its name on its invites and guide, the
    /// picture behind them, and its guide.
    pub tagline: Option<String>,
    pub splash_url: Option<String>,
    pub guide: Option<ServerGuide>,
    /// We're an owner, who may delete it and hand it on.
    pub owner: bool,
    /// We created it in a room version that keeps creators above everyone,
    /// so we can't step down.
    pub creator: bool,
}

impl From<miscord_core::servers::RoomSettings> for RoomSettings {
    fn from(s: miscord_core::servers::RoomSettings) -> Self {
        Self {
            name: s.name,
            topic: s.topic,
            avatar_url: s.avatar_url,
            open: s.open,
            knock: s.knock,
            encrypted: s.encrypted,
            listed: s.listed,
            can_rename: s.can_rename,
            can_change_topic: s.can_change_topic,
            can_change_avatar: s.can_change_avatar,
            can_change_access: s.can_change_access,
            private: s.private,
            can_invite: s.can_invite,
            can_ban: s.can_ban,
            roles: s.roles,
            banner_url: s.banner_url,
            accent_color: s.accent_color,
            tag: s.tag.map(Into::into),
            can_change_look: s.can_change_look,
            link_previews: s.link_previews,
            can_change_link_previews: s.can_change_link_previews,
            can_change_background: s.can_change_background,
            address: s.address,
            can_change_address: s.can_change_address,
            slow_mode: s.slow_mode,
            can_change_slow_mode: s.can_change_slow_mode,
            voice_kbps: s.quality.voice_kbps,
            stream_kbps: s.quality.stream_kbps,
            welcome_channel: s.welcome_channel,
            default_notify: s.default_notify.map(Into::into),
            tagline: s.tagline,
            splash_url: s.splash_url,
            guide: s.guide.map(Into::into),
            owner: s.owner,
            creator: s.creator,
        }
    }
}

/// Something a role lets its members do.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Permission {
    SendMessages,
    AddReactions,
    ConnectVoice,
    ManageMessages,
    ManageChannels,
    MentionEveryone,
    Invite,
    Kick,
    Ban,
    ManageRoles,
    /// Everything, including what Miscord doesn't list.
    Administrator,
    /// Lowers everyone else in a call while they talk; Administrator
    /// doesn't bring it.
    PrioritySpeaker,
    /// Creates, changes and cancels the server's events. Server-wide, so
    /// channel overrides leave it out.
    ManageEvents,
}

const PERMISSIONS: [(Permission, roles::Permissions); 12] = [
    (Permission::SendMessages, roles::Permissions::SEND_MESSAGES),
    (Permission::AddReactions, roles::Permissions::ADD_REACTIONS),
    (Permission::ConnectVoice, roles::Permissions::CONNECT_VOICE),
    (Permission::ManageMessages, roles::Permissions::MANAGE_MESSAGES),
    (Permission::ManageChannels, roles::Permissions::MANAGE_CHANNELS),
    (Permission::MentionEveryone, roles::Permissions::MENTION_EVERYONE),
    (Permission::Invite, roles::Permissions::INVITE),
    (Permission::Kick, roles::Permissions::KICK),
    (Permission::Ban, roles::Permissions::BAN),
    (Permission::ManageRoles, roles::Permissions::MANAGE_ROLES),
    (Permission::Administrator, roles::Permissions::ADMINISTRATOR),
    (Permission::PrioritySpeaker, roles::Permissions::PRIORITY_SPEAKER),
];

pub(crate) fn to_flags(permissions: &[Permission]) -> roles::Permissions {
    PERMISSIONS.iter().filter(|(p, _)| permissions.contains(p)).fold(roles::Permissions::empty(), |acc, (_, f)| acc | *f)
}

fn from_flags(flags: roles::Permissions) -> Vec<Permission> {
    PERMISSIONS.iter().filter(|(_, f)| flags.contains(*f)).map(|(p, _)| *p).collect()
}

/// What a new server starts with, as Discord's templates.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ServerTemplate {
    /// No channels at all.
    Empty,
    /// `#general` and a voice channel.
    Starter,
    Gaming,
    Friends,
    Study,
    Club,
    Creators,
    Community,
    Developers,
}

impl From<ServerTemplate> for miscord_core::servers::Template {
    fn from(t: ServerTemplate) -> Self {
        match t {
            ServerTemplate::Empty => Self::Empty,
            ServerTemplate::Starter => Self::Starter,
            ServerTemplate::Gaming => Self::Gaming,
            ServerTemplate::Friends => Self::Friends,
            ServerTemplate::Study => Self::Study,
            ServerTemplate::Club => Self::Club,
            ServerTemplate::Creators => Self::Creators,
            ServerTemplate::Community => Self::Community,
            ServerTemplate::Developers => Self::Developers,
        }
    }
}

/// What we may post in a room: whether at all, and how long to wait
/// between messages.
#[derive(Debug, Clone)]
pub struct Posting {
    pub can_post: bool,
    /// Seconds between messages; 0 for none.
    pub slow_mode: u32,
    /// Moderators aren't slowed down.
    pub exempt: bool,
    /// Timed out until then (ms since the epoch), so we can't post.
    pub timed_out_until: Option<u64>,
    /// We may join its call: a role with Connect, as Discord's.
    pub can_connect: bool,
    /// The server's join gate, which keeps us from posting until we've
    /// agreed to its rules (and waited).
    pub join_gate: Option<GateStatus>,
    /// Held back as a newcomer while the server's locked down: until then
    /// (ms since the epoch), or `u64::MAX` until it's lifted.
    pub held_until: Option<u64>,
}

/// A server's lockdown during a raid, for its settings.
#[derive(Debug, Clone)]
pub struct ServerLockdown {
    pub active: bool,
    /// When it began and ends (ms since the epoch); no end until lifted.
    pub since: Option<u64>,
    pub until: Option<u64>,
    /// Members who joined less than this many minutes before it (or during
    /// it) can't post; 0 holds nobody back.
    pub newcomers_minutes: u32,
    /// Who turned it on.
    pub by: Option<String>,
    /// We may turn it on and off.
    pub can_change: bool,
}

impl ServerLockdown {
    pub(crate) fn from_core(lockdown: Option<miscord_core::lockdown::Lockdown>, can_change: bool) -> Self {
        match lockdown {
            Some(l) => Self {
                active: true,
                since: Some(l.since),
                until: l.until,
                newcomers_minutes: l.newcomers_minutes,
                by: Some(l.by).filter(|b| !b.is_empty()),
                can_change,
            },
            None => {
                Self { active: false, since: None, until: None, newcomers_minutes: 0, by: None, can_change }
            }
        }
    }
}

/// Where we stand with a server's join gate.
#[derive(Debug, Clone)]
pub struct GateStatus {
    /// The rules to agree to, in Markdown.
    pub rules: String,
    pub agreed: bool,
    /// Until when we wait, having agreed (ms since the epoch).
    pub wait_until: Option<u64>,
}

/// What an AutoMod rule looks for.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AutoModKind {
    Words,
    Patterns,
    Links,
    Invites,
    Mentions,
}

/// What an AutoMod rule does with a message that breaks it.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AutoModAction {
    /// Deletes it, telling the alert channel.
    Block,
    /// Replies to it.
    Warn,
    /// Only tells the alert channel.
    Alert,
}

#[derive(Debug, Clone)]
pub struct AutoModRule {
    pub name: String,
    pub kind: AutoModKind,
    pub words: Vec<String>,
    pub patterns: Vec<String>,
    /// Domains links may go to.
    pub allow: Vec<String>,
    /// Mentions allowed.
    pub max: Option<u32>,
    pub action: AutoModAction,
    pub enabled: bool,
}

/// A server's AutoMod and join gate.
#[derive(Debug, Clone)]
pub struct ServerAutoMod {
    pub enabled: bool,
    pub rules: Vec<AutoModRule>,
    pub alert_room: Option<String>,
    /// The join gate's rules and newcomers' wait; none without one.
    pub gate_rules: Option<String>,
    pub gate_wait_minutes: u32,
}

impl From<AutoModRule> for miscord_core::automod::Rule {
    fn from(r: AutoModRule) -> Self {
        use miscord_core::automod::{RuleAction as A, RuleKind as K};
        Self {
            name: r.name,
            kind: match r.kind {
                AutoModKind::Words => K::Words,
                AutoModKind::Patterns => K::Patterns,
                AutoModKind::Links => K::Links,
                AutoModKind::Invites => K::Invites,
                AutoModKind::Mentions => K::Mentions,
            },
            words: r.words,
            patterns: r.patterns,
            allow: r.allow,
            max: r.max,
            action: match r.action {
                AutoModAction::Block => A::Block,
                AutoModAction::Warn => A::Warn,
                AutoModAction::Alert => A::Alert,
            },
            enabled: r.enabled,
        }
    }
}

impl From<miscord_core::automod::Rule> for AutoModRule {
    fn from(r: miscord_core::automod::Rule) -> Self {
        use miscord_core::automod::{RuleAction as A, RuleKind as K};
        Self {
            name: r.name,
            kind: match r.kind {
                K::Words => AutoModKind::Words,
                K::Patterns => AutoModKind::Patterns,
                K::Links => AutoModKind::Links,
                K::Invites => AutoModKind::Invites,
                K::Mentions => AutoModKind::Mentions,
            },
            words: r.words,
            patterns: r.patterns,
            allow: r.allow,
            max: r.max,
            action: match r.action {
                A::Block => AutoModAction::Block,
                A::Warn => AutoModAction::Warn,
                A::Alert => AutoModAction::Alert,
            },
            enabled: r.enabled,
        }
    }
}

impl From<miscord_core::servers::Posting> for Posting {
    fn from(p: miscord_core::servers::Posting) -> Self {
        Self {
            can_post: p.can_post,
            slow_mode: p.slow_mode,
            exempt: p.exempt,
            timed_out_until: p.timed_out_until,
            can_connect: p.can_connect,
            join_gate: p.join_gate.map(|g| GateStatus { rules: g.rules, agreed: g.agreed, wait_until: g.wait_until }),
            held_until: p.held_until,
        }
    }
}

/// What a channel changes about a role: permissions it allows and denies
/// there, over the role's own.
#[derive(Debug, Clone)]
pub struct ChannelOverride {
    pub role_id: String,
    pub allow: Vec<Permission>,
    pub deny: Vec<Permission>,
}

/// A channel's overrides, and whether we may change them.
#[derive(Debug, Clone)]
pub struct ChannelOverrides {
    pub overrides: Vec<ChannelOverride>,
    pub can_edit: bool,
}

impl From<(roles::ChannelOverrides, bool)> for ChannelOverrides {
    fn from((o, can_edit): (roles::ChannelOverrides, bool)) -> Self {
        Self {
            overrides: o
                .overrides
                .into_iter()
                .map(|o| ChannelOverride { role_id: o.role_id, allow: from_flags(o.allow), deny: from_flags(o.deny) })
                .collect(),
            can_edit,
        }
    }
}

impl From<ChannelOverride> for roles::Override {
    fn from(o: ChannelOverride) -> Self {
        Self { role_id: o.role_id, allow: to_flags(&o.allow), deny: to_flags(&o.deny) }
    }
}

/// A role that gets a permission in a channel though it's denied it, or
/// lacks one it's allowed: Matrix gives each person one power level, so a
/// role can do what the roles below it can.
#[derive(Debug, Clone)]
pub struct OverrideWarning {
    pub role_id: String,
    pub permission: Permission,
}

impl OverrideWarning {
    pub(crate) fn from_warnings(warnings: Vec<roles::Warning>) -> Vec<Self> {
        warnings
            .into_iter()
            .filter_map(|w| match w {
                roles::Warning::ImpliedPermission { role_id, permission } => {
                    from_flags(permission).into_iter().next().map(|permission| Self { role_id, permission })
                }
                _ => None,
            })
            .collect()
    }
}

/// One of a server's roles.
#[derive(Debug, Clone)]
pub struct ServerRole {
    pub id: String,
    pub name: String,
    /// `#rrggbb`
    pub color: Option<String>,
    pub permissions: Vec<Permission>,
    /// User IDs, sorted.
    pub members: Vec<String>,
    /// `@everyone`: every member has it, and it has only permissions.
    pub everyone: bool,
    /// Anyone may `@mention` it.
    pub mentionable: bool,
    /// The kind of Connection it's given for (`github`, `steam`…), when it's
    /// a linked role.
    pub linked: Option<String>,
    /// Members may pick it for themselves.
    pub pickable: bool,
}

/// A role members of a server may pick for themselves.
#[derive(Debug, Clone)]
pub struct PickableRole {
    pub id: String,
    pub name: String,
    /// `#rrggbb`
    pub color: Option<String>,
    /// We picked it, or were given it.
    pub picked: bool,
}

/// A server's roles, most senior first and `@everyone` last.
#[derive(Debug, Clone)]
pub struct ServerRoles {
    pub roles: Vec<ServerRole>,
    /// We may create, change and hand out roles.
    pub can_manage: bool,
}

impl From<(roles::RolesConfig, bool)> for ServerRoles {
    fn from((config, can_manage): (roles::RolesConfig, bool)) -> Self {
        let role = |r: &roles::Role| ServerRole {
            id: r.id.clone(),
            name: r.name.clone(),
            color: r.color.clone(),
            permissions: from_flags(r.permissions),
            members: config.holders(&r.id),
            everyone: false,
            mentionable: r.mentionable,
            linked: r.linked.clone(),
            pickable: r.pickable,
        };
        let role = |r: &roles::Role| {
            let mut out = role(r);
            if r.manage_events {
                out.permissions.push(Permission::ManageEvents);
            }
            out
        };
        let mut list: Vec<ServerRole> = config.senior_first().into_iter().map(role).collect();
        let everyone = config.role(roles::EVERYONE).map_or_else(roles::Permissions::everyone_default, |r| r.permissions);
        list.push(ServerRole {
            id: roles::EVERYONE.into(),
            name: "@everyone".into(),
            color: None,
            permissions: from_flags(everyone),
            members: Vec::new(),
            everyone: true,
            mentionable: false,
            linked: None,
            pickable: false,
        });
        Self { roles: list, can_manage }
    }
}

/// A public server from a homeserver's directory.
#[derive(Debug, Clone)]
pub struct PublicServer {
    pub room_id: String,
    pub name: Option<String>,
    pub topic: Option<String>,
    pub avatar_url: Option<String>,
    /// Its address, like `#community:example.org`.
    pub alias: Option<String>,
    pub members: u64,
    /// Joining takes a knock its admins accept.
    pub knock: bool,
    /// The homeserver to join through.
    pub via: Option<String>,
}

/// A room a link leads to, as its homeserver describes it.
#[derive(Debug, Clone)]
pub struct LinkedRoom {
    pub room_id: String,
    pub name: Option<String>,
    pub topic: Option<String>,
    pub avatar_url: Option<String>,
    pub members: u64,
    /// A server rather than a single room.
    pub space: bool,
    pub joined: bool,
    /// Joining takes a knock its admins accept.
    pub knock: bool,
    /// We've asked to join already, and they haven't answered.
    pub knocked: bool,
}

impl From<miscord_core::session::LinkedRoom> for LinkedRoom {
    fn from(r: miscord_core::session::LinkedRoom) -> Self {
        Self {
            room_id: r.room_id,
            name: r.name,
            topic: r.topic,
            avatar_url: r.avatar_url,
            members: r.members,
            space: r.space,
            joined: r.joined,
            knock: r.knock,
            knocked: r.knocked,
        }
    }
}

/// A page of Discover, and where the next starts.
#[derive(Debug, Clone)]
pub struct DiscoverPage {
    pub servers: Vec<PublicServer>,
    pub next: Option<String>,
    pub total: Option<u64>,
}

impl From<miscord_core::discover::DiscoverPage> for DiscoverPage {
    fn from(p: miscord_core::discover::DiscoverPage) -> Self {
        Self {
            servers: p
                .servers
                .into_iter()
                .map(|s| PublicServer {
                    room_id: s.room_id,
                    name: s.name,
                    topic: s.topic,
                    avatar_url: s.avatar_url,
                    alias: s.alias,
                    members: s.members,
                    knock: s.knock,
                    via: s.via,
                })
                .collect(),
            next: p.next,
            total: p.total,
        }
    }
}

/// Who can join a new server.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ServerAccess {
    /// Only people invited; its channels are encrypted.
    Invite,
    /// Anyone with its link.
    Link,
    /// Anyone may ask to join, and those who may invite let them in.
    Knock,
}

impl From<ServerAccess> for miscord_core::servers::Access {
    fn from(a: ServerAccess) -> Self {
        match a {
            ServerAccess::Invite => Self::Invite,
            ServerAccess::Link => Self::Link,
            ServerAccess::Knock => Self::Knock,
        }
    }
}

impl From<ChannelKind> for miscord_core::servers::ChannelKind {
    fn from(k: ChannelKind) -> Self {
        match k {
            ChannelKind::Text => Self::Text,
            ChannelKind::Voice => Self::Voice,
            ChannelKind::Forum => Self::Forum,
            ChannelKind::Docs => Self::Docs,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ProfileImage {
    Avatar,
    Banner,
}

impl From<ProfileImage> for miscord_core::profiles::ProfileImage {
    fn from(i: ProfileImage) -> Self {
        match i {
            ProfileImage::Avatar => Self::Avatar,
            ProfileImage::Banner => Self::Banner,
        }
    }
}

/// What a linked page says about itself, from the homeserver.
#[derive(Debug, Clone)]
pub struct LinkPreview {
    pub url: String,
    pub title: Option<String>,
    pub description: Option<String>,
    pub site_name: Option<String>,
    /// `mxc://` copy of the page's image.
    pub image: Option<String>,
    pub image_width: Option<u32>,
    pub image_height: Option<u32>,
    /// An encrypted image the sender bundled, as a media source.
    pub image_source: Option<String>,
}

impl From<miscord_core::link_preview::LinkPreview> for LinkPreview {
    fn from(p: miscord_core::link_preview::LinkPreview) -> Self {
        Self {
            url: p.url,
            title: p.title,
            description: p.description,
            site_name: p.site_name,
            image: p.image,
            image_width: p.image_width,
            image_height: p.image_height,
            image_source: p.image_source,
        }
    }
}

/// A role badge: Owner, Admin, Moderator, or one of the server's own roles.
#[derive(Debug, Clone)]
pub struct MemberRole {
    pub name: String,
    /// `#rrggbb`
    pub color: Option<String>,
    /// Higher is more senior.
    pub rank: i64,
}

// Lets its fields take defaults in Dart.
#[frb(non_opaque)]
#[derive(Debug, Clone)]
pub struct Member {
    pub user_id: String,
    pub name: String,
    pub avatar_url: Option<String>,
    pub role: Option<MemberRole>,
    /// The name colour they picked for this server.
    pub name_color: Option<NameColor>,
    /// The label they put on themselves in this server ("GM").
    pub label: Option<String>,
    /// We may kick them from the server, or ban them.
    #[frb(default = false)]
    pub can_kick: bool,
    #[frb(default = false)]
    pub can_ban: bool,
    /// We may time them out, or lift their timeout.
    #[frb(default = false)]
    pub can_timeout: bool,
    /// Timed out until then (ms since the epoch).
    pub timed_out_until: Option<u64>,
    /// Someone on Discord who has since moved over: who they are here now.
    pub now_known_as: Option<String>,
}

#[derive(Debug, Clone)]
pub struct MemberGroup {
    pub name: String,
    pub color: Option<String>,
    pub members: Vec<Member>,
}

impl From<members::MemberGroup> for MemberGroup {
    fn from(g: members::MemberGroup) -> Self {
        Self {
            name: g.name,
            color: g.color,
            members: g
                .members
                .into_iter()
                .map(|m| Member {
                    user_id: m.user_id,
                    name: m.name,
                    avatar_url: m.avatar_url,
                    role: m.role.map(|r| MemberRole { name: r.name, color: r.color, rank: r.rank }),
                    name_color: m.name_color.map(Into::into),
                    label: m.label,
                    can_kick: m.can_kick,
                    can_ban: m.can_ban,
                    can_timeout: m.can_timeout,
                    timed_out_until: m.timed_out_until,
                    now_known_as: m.now_known_as,
                })
                .collect(),
        }
    }
}

/// Where link previews are asked for; the homeserver sees each previewed URL.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PreviewLinks {
    Off,
    /// Not in encrypted rooms.
    Unencrypted,
    Everywhere,
}

/// Whether newcomers to a room get what was said before they joined, when
/// their Miscord asks; see `miscord_core::history_share`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SendHistory {
    Automatically,
    AskFirst,
    Never,
}

/// What reading, typing and links tell others; see `miscord_core::privacy`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PrivacySettings {
    /// Off, read receipts are private: unread counts still clear on our
    /// other devices, but nobody else sees how far we've read.
    pub read_receipts: bool,
    pub typing: bool,
    pub link_previews: PreviewLinks,
    pub send_history: SendHistory,
}

impl From<miscord_core::privacy::PrivacySettings> for PrivacySettings {
    fn from(s: miscord_core::privacy::PrivacySettings) -> Self {
        use miscord_core::privacy::LinkPreviews as L;
        Self {
            read_receipts: s.read_receipts,
            typing: s.typing,
            link_previews: match s.link_previews {
                L::Off => PreviewLinks::Off,
                L::Unencrypted => PreviewLinks::Unencrypted,
                L::Everywhere => PreviewLinks::Everywhere,
            },
            send_history: match s.send_history {
                miscord_core::privacy::SendHistory::Automatically => SendHistory::Automatically,
                miscord_core::privacy::SendHistory::AskFirst => SendHistory::AskFirst,
                miscord_core::privacy::SendHistory::Never => SendHistory::Never,
            },
        }
    }
}

impl From<PrivacySettings> for miscord_core::privacy::PrivacySettings {
    fn from(s: PrivacySettings) -> Self {
        use miscord_core::privacy::LinkPreviews as L;
        Self {
            read_receipts: s.read_receipts,
            typing: s.typing,
            link_previews: match s.link_previews {
                PreviewLinks::Off => L::Off,
                PreviewLinks::Unencrypted => L::Unencrypted,
                PreviewLinks::Everywhere => L::Everywhere,
            },
            send_history: match s.send_history {
                SendHistory::Automatically => miscord_core::privacy::SendHistory::Automatically,
                SendHistory::AskFirst => miscord_core::privacy::SendHistory::AskFirst,
                SendHistory::Never => miscord_core::privacy::SendHistory::Never,
            },
        }
    }
}

/// A server both you and someone else are in.
#[derive(Debug, Clone)]
pub struct MutualServer {
    pub space_id: String,
    pub name: String,
    pub avatar_url: Option<String>,
}

/// One signed-in session of the account.
#[derive(Debug, Clone)]
#[frb(non_opaque)]
pub struct DeviceInfo {
    pub device_id: String,
    pub display_name: Option<String>,
    /// When it last talked to the homeserver (ms since the epoch).
    pub last_seen_ts: Option<u64>,
    pub last_seen_ip: Option<String>,
    /// This session.
    pub current: bool,
    /// Verified by the account; `None` if it has no encryption keys.
    pub verified: Option<bool>,
    /// The app, as it says ("Miscord", "Element"), its version and, where
    /// Miscord says, the system it runs on.
    pub app_name: Option<String>,
    pub app_version: Option<String>,
    pub os: Option<String>,
    /// It notifies: neither silenced nor its pusher switched off.
    #[frb(default = true)]
    pub notifications: bool,
    /// It's woken by push (a phone), not only notifying while it syncs.
    #[frb(default = false)]
    pub pushed: bool,
}

impl From<miscord_core::devices::DeviceInfo> for DeviceInfo {
    fn from(d: miscord_core::devices::DeviceInfo) -> Self {
        Self {
            device_id: d.device_id,
            display_name: d.display_name,
            last_seen_ts: d.last_seen_ts,
            last_seen_ip: d.last_seen_ip,
            current: d.current,
            verified: d.verified,
            app_name: d.app_name,
            app_version: d.app_version,
            os: d.os,
            notifications: d.notifications,
            pushed: d.pushed,
        }
    }
}

/// How signing sessions out went.
#[derive(Debug, Clone)]
pub enum SignOut {
    Done,
    /// Ask for the account's password and try again with it.
    NeedsPassword,
    WrongPassword,
    /// Open this page of the account's website to finish there.
    AccountPage(String),
}

impl From<miscord_core::devices::SignOut> for SignOut {
    fn from(s: miscord_core::devices::SignOut) -> Self {
        use miscord_core::devices::SignOut as S;
        match s {
            S::Done => Self::Done,
            S::NeedsPassword => Self::NeedsPassword,
            S::WrongPassword => Self::WrongPassword,
            S::AccountPage(url) => Self::AccountPage(url),
        }
    }
}

/// A page of the account's website.
#[derive(Debug, Clone, Copy)]
pub enum AccountPage {
    Account,
    Sessions,
}

/// Our own status, as chosen.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PresenceStatus {
    Online,
    Idle,
    /// Do not disturb: no notifications, on any device.
    Busy,
    /// Shown as offline to everyone.
    Invisible,
}

impl From<miscord_core::presence::Status> for PresenceStatus {
    fn from(s: miscord_core::presence::Status) -> Self {
        use miscord_core::presence::Status as S;
        match s {
            S::Online => Self::Online,
            S::Idle => Self::Idle,
            S::Busy => Self::Busy,
            S::Invisible => Self::Invisible,
        }
    }
}

impl From<PresenceStatus> for miscord_core::presence::Status {
    fn from(s: PresenceStatus) -> Self {
        match s {
            PresenceStatus::Online => Self::Online,
            PresenceStatus::Idle => Self::Idle,
            PresenceStatus::Busy => Self::Busy,
            PresenceStatus::Invisible => Self::Invisible,
        }
    }
}

/// What someone's presence says.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Activity {
    Online,
    Idle,
    /// Do not disturb.
    Busy,
    Offline,
}

/// Someone's presence, as last heard.
#[derive(Debug, Clone)]
pub struct UserPresence {
    pub user_id: String,
    pub activity: Activity,
    /// When they last did something (ms since the epoch).
    pub last_active_ts: Option<u64>,
    pub currently_active: bool,
    pub status_msg: Option<String>,
}

impl From<miscord_core::presence::UserPresence> for UserPresence {
    fn from(p: miscord_core::presence::UserPresence) -> Self {
        use miscord_core::presence::Activity as A;
        Self {
            user_id: p.user_id,
            activity: match p.activity {
                A::Online => Activity::Online,
                A::Idle => Activity::Idle,
                A::Busy => Activity::Busy,
                A::Offline => Activity::Offline,
            },
            last_active_ts: p.last_active_ts,
            currently_active: p.currently_active,
            status_msg: p.status_msg,
        }
    }
}

/// Someone's own choice of link previews in a room.
#[derive(Debug, Clone)]
pub struct OwnLinkPreviews {
    /// On or off, or none to go by their settings and the room's.
    pub choice: Option<bool>,
    /// Whether they're shown without a choice.
    pub default_on: bool,
}

/// Someone asking to join a server.
#[derive(Debug, Clone)]
pub struct JoinRequest {
    pub user_id: String,
    pub name: Option<String>,
    pub avatar_url: Option<String>,
    /// What they said when asking.
    pub reason: Option<String>,
}

impl From<miscord_core::servers::JoinRequest> for JoinRequest {
    fn from(r: miscord_core::servers::JoinRequest) -> Self {
        Self { user_id: r.user_id, name: r.name, avatar_url: r.avatar_url, reason: r.reason }
    }
}

/// Someone banned from a server.
#[derive(Debug, Clone)]
pub struct Ban {
    pub user_id: String,
    pub name: Option<String>,
    pub avatar_url: Option<String>,
    /// Why, as the one banning them said.
    pub reason: Option<String>,
}

impl From<miscord_core::moderation::Ban> for Ban {
    fn from(b: miscord_core::moderation::Ban) -> Self {
        Self { user_id: b.user_id, name: b.name, avatar_url: b.avatar_url, reason: b.reason }
    }
}


/// What a channel's hook is: a webhook (anything that POSTs posts in the
/// channel) or a feed it follows.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum HookKind {
    Webhook,
    Feed,
}

/// A channel's webhook or feed, kept by the homeserver's hookshot.
#[derive(Debug, Clone)]
pub struct Hook {
    pub id: String,
    pub kind: HookKind,
    /// A webhook's name, or a feed's label (its URL when it has none).
    pub name: String,
    /// A webhook's secret URL, for those who may change it; a feed's URL.
    pub url: Option<String>,
    /// Whether we may rename or remove it.
    pub can_edit: bool,
}

impl From<miscord_core::hookshot::Hook> for Hook {
    fn from(h: miscord_core::hookshot::Hook) -> Self {
        Hook {
            id: h.id,
            kind: match h.kind {
                miscord_core::hookshot::HookKind::Webhook => HookKind::Webhook,
                miscord_core::hookshot::HookKind::Feed => HookKind::Feed,
            },
            name: h.name,
            url: h.url,
            can_edit: h.can_edit,
        }
    }
}

impl From<Hook> for miscord_core::hookshot::Hook {
    fn from(h: Hook) -> Self {
        miscord_core::hookshot::Hook {
            id: h.id,
            kind: match h.kind {
                HookKind::Webhook => miscord_core::hookshot::HookKind::Webhook,
                HookKind::Feed => miscord_core::hookshot::HookKind::Feed,
            },
            name: h.name,
            url: h.url,
            can_edit: h.can_edit,
        }
    }
}

/// A bot the homeserver offers for adding to a server, and the server's
/// channels it's in or invited to.
#[derive(Debug, Clone)]
pub struct ServerBot {
    pub user_id: String,
    pub name: String,
    /// What it does.
    pub description: String,
    /// How to use it once it's in: its commands, say.
    pub usage: String,
    /// The power level it gets in the channels it's added to.
    pub level: i64,
    pub avatar_url: Option<String>,
    pub channels: Vec<String>,
}

impl From<miscord_core::bots::ServerBot> for ServerBot {
    fn from(b: miscord_core::bots::ServerBot) -> Self {
        let bot = b.bot;
        Self {
            user_id: bot.user_id,
            name: bot.name,
            description: bot.description,
            usage: bot.usage,
            level: bot.level,
            avatar_url: bot.avatar_url,
            channels: b.channels,
        }
    }
}

/// What kind of thing an audit log entry is, for its icon.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AuditAction {
    Kick,
    Ban,
    Unban,
    Timeout,
    DeleteMessage,
    Pin,
    Roles,
    Channels,
    Settings,
}

impl From<miscord_core::audit::AuditAction> for AuditAction {
    fn from(a: miscord_core::audit::AuditAction) -> Self {
        use miscord_core::audit::AuditAction as A;
        match a {
            A::Kick => Self::Kick,
            A::Ban => Self::Ban,
            A::Unban => Self::Unban,
            A::Timeout => Self::Timeout,
            A::DeleteMessage => Self::DeleteMessage,
            A::Pin => Self::Pin,
            A::Roles => Self::Roles,
            A::Channels => Self::Channels,
            A::Settings => Self::Settings,
        }
    }
}

/// One thing done in a server, for its audit log.
#[derive(Debug, Clone)]
pub struct AuditEntry {
    pub timestamp_ms: u64,
    /// Who did it.
    pub actor: String,
    pub actor_name: Option<String>,
    pub action: AuditAction,
    /// What they did, after their name: "kicked Alex".
    pub text: String,
    /// The server, category or channel it happened in.
    pub room_id: String,
    pub reason: Option<String>,
}

impl From<miscord_core::audit::AuditEntry> for AuditEntry {
    fn from(e: miscord_core::audit::AuditEntry) -> Self {
        Self {
            timestamp_ms: e.timestamp_ms,
            actor: e.actor,
            actor_name: e.actor_name,
            action: e.action.into(),
            text: e.text,
            room_id: e.room_id,
            reason: e.reason,
        }
    }
}

/// An attachment a player can stream: its address, and the
/// `Authorization` header to send for it.
#[derive(Debug, Clone)]
pub struct StreamSource {
    pub url: String,
    pub authorization: Option<String>,
}

/// How far a download has got.
#[derive(Debug, Clone)]
pub struct DownloadProgress {
    pub received: u64,
    /// The whole size, when the server says.
    pub total: Option<u64>,
    /// Written to its file: the last report.
    pub done: bool,
}

/// A card for a link to code; see `miscord_core::code_links`.
#[derive(Debug, Clone)]
pub struct CodeCard {
    pub url: String,
    /// "GitHub", "GitLab", "Codeberg".
    pub forge: String,
    pub repo: String,
    pub kind: CodeCardKind,
    pub number: Option<u32>,
    /// A repository's whole name, a release's name, an issue's or pull
    /// request's title, a commit's first line, a file's path.
    pub title: String,
    /// What a repository is, or what a release brings.
    pub description: Option<String>,
    pub stars: Option<u32>,
    pub forks: Option<u32>,
    pub language: Option<String>,
    pub archived: bool,
    /// Releases: its tag, and whether it's a pre-release.
    pub tag: Option<String>,
    pub prerelease: bool,
    pub state: Option<CodeCardState>,
    pub author: Option<String>,
    pub labels: Vec<CodeLabel>,
    pub comments: Option<u32>,
    pub created_ms: Option<u64>,
    pub additions: Option<u32>,
    pub deletions: Option<u32>,
    pub short_sha: Option<String>,
    /// File links: the first line's number, and the lines.
    pub first_line: Option<u32>,
    pub lines: Vec<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CodeCardKind {
    Repository,
    Release,
    Issue,
    PullRequest,
    Commit,
    Lines,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CodeCardState {
    Open,
    Draft,
    Merged,
    Closed,
    /// Closed without being done.
    NotPlanned,
}

#[derive(Debug, Clone)]
pub struct CodeLabel {
    pub name: String,
    /// `#rrggbb`, when the forge gives one.
    pub color: Option<String>,
}

impl From<miscord_core::code_links::CodeCard> for CodeCard {
    fn from(c: miscord_core::code_links::CodeCard) -> Self {
        use miscord_core::code_links::{CardKind as K, CardState as S};
        Self {
            url: c.url,
            forge: c.forge,
            repo: c.repo,
            kind: match c.kind {
                K::Repository => CodeCardKind::Repository,
                K::Release => CodeCardKind::Release,
                K::Issue => CodeCardKind::Issue,
                K::PullRequest => CodeCardKind::PullRequest,
                K::Commit => CodeCardKind::Commit,
                K::Lines => CodeCardKind::Lines,
            },
            number: c.number.and_then(|n| u32::try_from(n).ok()),
            title: c.title,
            description: c.description,
            stars: c.stars,
            forks: c.forks,
            language: c.language,
            archived: c.archived,
            tag: c.tag,
            prerelease: c.prerelease,
            state: c.state.map(|s| match s {
                S::Open => CodeCardState::Open,
                S::Draft => CodeCardState::Draft,
                S::Merged => CodeCardState::Merged,
                S::Closed => CodeCardState::Closed,
                S::NotPlanned => CodeCardState::NotPlanned,
            }),
            author: c.author,
            labels: c.labels.into_iter().map(|l| CodeLabel { name: l.name, color: l.color }).collect(),
            comments: c.comments,
            created_ms: c.created_ms,
            additions: c.additions,
            deletions: c.deletions,
            short_sha: c.short_sha,
            first_line: c.first_line,
            lines: c.lines,
        }
    }
}

/// A card for a link to a Bluesky or fediverse post; see
/// `miscord_core::social_posts`.
#[derive(Debug, Clone)]
pub struct PostCard {
    pub url: String,
    pub network: PostNetwork,
    /// "Bluesky", or the fediverse server's name.
    pub site: String,
    pub author_name: String,
    /// `@handle`, or `@user@server` on the fediverse.
    pub author_handle: String,
    pub author_avatar: Option<String>,
    pub text: String,
    /// A content warning the text sits behind.
    pub warning: Option<String>,
    /// The pictures and videos are shown blurred until asked for.
    pub sensitive: bool,
    pub created_ms: Option<u64>,
    pub media: Vec<PostMedia>,
    pub quote: Option<QuotedPost>,
    pub replies: Option<u32>,
    pub reposts: Option<u32>,
    pub likes: Option<u32>,
    /// A video's title, over its description in `text`.
    pub title: Option<String>,
    pub views: Option<u32>,
    /// A game's store details: its price, sale and reviews (Steam).
    pub game: Option<GameInfo>,
    /// An app's store details: who makes it, its version, rating and installs.
    pub app: Option<AppInfo>,
}

/// An app's store details; see `miscord_core::social_posts::AppInfo`.
#[derive(Debug, Clone)]
pub struct AppInfo {
    pub icon: Option<String>,
    pub developer: Option<String>,
    /// The store vouches for who `developer` is.
    pub verified: bool,
    pub version: Option<String>,
    /// When the version came out: "Dec 10, 2026".
    pub updated: Option<String>,
    pub price: Option<String>,
    /// Out of five, in tenths: 47 is 4.7.
    pub rating_tenths: Option<u32>,
    pub rating_count: Option<u32>,
    pub installs: Option<u64>,
    /// The AUR's votes.
    pub votes: Option<u32>,
    pub license: Option<String>,
    pub categories: Vec<String>,
    pub platforms: Vec<String>,
    /// How to install it from a terminal.
    pub install: Option<String>,
    pub age_rating: Option<String>,
}

/// A game's store details; see `miscord_core::social_posts::GameInfo`.
#[derive(Debug, Clone)]
pub struct GameInfo {
    /// What it costs now, in the store's words ("$19.99", "Free to Play").
    pub price: Option<String>,
    /// What it cost before the sale.
    pub original_price: Option<String>,
    pub discount_percent: Option<u32>,
    /// When the sale ends.
    pub sale_ends_ms: Option<u64>,
    pub release: Option<String>,
    pub coming_soon: bool,
    pub early_access: bool,
    /// "Overwhelmingly Positive".
    pub reviews: Option<String>,
    pub review_count: Option<u32>,
    pub review_percent: Option<u32>,
    pub platforms: Vec<String>,
    /// "Verified", "Playable" or "Unsupported" on the Steam Deck.
    pub deck: Option<String>,
    pub genres: Vec<String>,
    pub developers: Vec<String>,
    pub metacritic: Option<u32>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PostNetwork {
    Bluesky,
    Fediverse,
    PeerTube,
    Streamable,
    Reddit,
    Imgur,
    YouTube,
    Vimeo,
    TikTok,
    Spotify,
    SoundCloud,
    X,
    /// Lemmy and PieFed.
    Lemmy,
    /// Misskey and its forks.
    Misskey,
    Instagram,
    /// Steam's store and Workshop.
    Steam,
    Pinterest,
    DeviantArt,
    Medal,
    Twitch,
    Bandcamp,
    Pixiv,
    Tumblr,
    /// A game on a store besides Steam: `site` says which.
    GameStore,
    /// An app on an app store: `site` says which.
    AppStore,
}

/// The keys people bring for the sites that ask every app for one; see
/// `miscord_core::social_posts::SiteKeys`.
#[derive(Debug, Clone, Default)]
pub struct SiteKeys {
    pub imgur_client_id: Option<String>,
    pub reddit_client_id: Option<String>,
    /// Ask FxTwitter, a third party, about X posts before X itself.
    pub fx_twitter: bool,
    /// Show pixiv's pictures through pixiv.re, a third party.
    pub pixiv_proxy: bool,
    /// Where the user is ("US"), for the stores that price by country.
    pub country: Option<String>,
}

impl From<SiteKeys> for miscord_core::social_posts::SiteKeys {
    fn from(k: SiteKeys) -> Self {
        Self {
            imgur_client_id: k.imgur_client_id,
            reddit_client_id: k.reddit_client_id,
            fx_twitter: k.fx_twitter,
            pixiv_proxy: k.pixiv_proxy,
            country: k.country,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PostMediaKind {
    Image,
    Video,
    /// A short silent loop: Mastodon's GIFs, which are videos.
    Gif,
    Audio,
    /// A picture of a video or song that plays on its site: `url` is the link.
    Embed,
}

#[derive(Debug, Clone)]
pub struct PostMedia {
    pub kind: PostMediaKind,
    /// The whole thing: a picture, a video file or an HLS playlist.
    pub url: String,
    /// A smaller picture of it, to show before it's opened or played.
    pub preview: Option<String>,
    pub alt: Option<String>,
    pub width: Option<u32>,
    pub height: Option<u32>,
    /// A video's length, when the site says.
    pub duration_secs: Option<u32>,
}

#[derive(Debug, Clone)]
pub struct QuotedPost {
    pub author_name: String,
    pub author_handle: String,
    pub text: String,
}

impl From<miscord_core::social_posts::PostCard> for PostCard {
    fn from(c: miscord_core::social_posts::PostCard) -> Self {
        use miscord_core::social_posts::{PostMediaKind as K, PostNetwork as N};
        Self {
            url: c.url,
            network: match c.network {
                N::Bluesky => PostNetwork::Bluesky,
                N::Fediverse => PostNetwork::Fediverse,
                N::PeerTube => PostNetwork::PeerTube,
                N::Streamable => PostNetwork::Streamable,
                N::Reddit => PostNetwork::Reddit,
                N::Imgur => PostNetwork::Imgur,
                N::YouTube => PostNetwork::YouTube,
                N::Vimeo => PostNetwork::Vimeo,
                N::TikTok => PostNetwork::TikTok,
                N::Spotify => PostNetwork::Spotify,
                N::SoundCloud => PostNetwork::SoundCloud,
                N::X => PostNetwork::X,
                N::Lemmy => PostNetwork::Lemmy,
                N::Misskey => PostNetwork::Misskey,
                N::Instagram => PostNetwork::Instagram,
                N::Steam => PostNetwork::Steam,
                N::Pinterest => PostNetwork::Pinterest,
                N::DeviantArt => PostNetwork::DeviantArt,
                N::Medal => PostNetwork::Medal,
                N::Twitch => PostNetwork::Twitch,
                N::Bandcamp => PostNetwork::Bandcamp,
                N::Pixiv => PostNetwork::Pixiv,
                N::Tumblr => PostNetwork::Tumblr,
                N::GameStore => PostNetwork::GameStore,
                N::AppStore => PostNetwork::AppStore,
            },
            site: c.site,
            author_name: c.author_name,
            author_handle: c.author_handle,
            author_avatar: c.author_avatar,
            text: c.text,
            warning: c.warning,
            sensitive: c.sensitive,
            created_ms: c.created_ms,
            media: c
                .media
                .into_iter()
                .map(|m| PostMedia {
                    kind: match m.kind {
                        K::Image => PostMediaKind::Image,
                        K::Video => PostMediaKind::Video,
                        K::Gif => PostMediaKind::Gif,
                        K::Audio => PostMediaKind::Audio,
                        K::Embed => PostMediaKind::Embed,
                    },
                    url: m.url,
                    preview: m.preview,
                    alt: m.alt,
                    width: m.width,
                    height: m.height,
                    duration_secs: m.duration_secs,
                })
                .collect(),
            quote: c.quote.map(|q| QuotedPost {
                author_name: q.author_name,
                author_handle: q.author_handle,
                text: q.text,
            }),
            replies: c.replies,
            reposts: c.reposts,
            likes: c.likes,
            title: c.title,
            views: c.views,
            game: c.game.map(|g| GameInfo {
                price: g.price,
                original_price: g.original_price,
                discount_percent: g.discount_percent,
                sale_ends_ms: g.sale_ends_ms,
                release: g.release,
                coming_soon: g.coming_soon,
                early_access: g.early_access,
                reviews: g.reviews,
                review_count: g.review_count,
                review_percent: g.review_percent,
                platforms: g.platforms,
                deck: g.deck,
                genres: g.genres,
                developers: g.developers,
                metacritic: g.metacritic,
            }),
            app: c.app.map(|a| AppInfo {
                icon: a.icon,
                developer: a.developer,
                verified: a.verified,
                version: a.version,
                updated: a.updated,
                price: a.price,
                rating_tenths: a.rating_tenths,
                rating_count: a.rating_count,
                installs: a.installs,
                votes: a.votes,
                license: a.license,
                categories: a.categories,
                platforms: a.platforms,
                install: a.install,
                age_rating: a.age_rating,
            }),
        }
    }
}

/// Where we scrobble, as this device sees it; see [`miscord_core::scrobble`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ScrobbleView {
    /// There are settings, but this device has no key for them yet.
    pub locked: bool,
    pub listenbrainz_connected: bool,
    /// The account's name, as the server said.
    pub listenbrainz_user: Option<String>,
    /// The server, when it isn't ListenBrainz's own.
    pub listenbrainz_url: Option<String>,
    /// The server turned the token away: connect again.
    pub listenbrainz_rejected: bool,
    /// Players left to scrobble on their own.
    pub skip_players: Vec<String>,
    /// Listens heard but not yet taken by ListenBrainz.
    pub waiting: u32,
    pub lastfm_connected: bool,
    /// Who approved it.
    pub lastfm_user: Option<String>,
    /// The server, when it isn't Last.fm's own.
    pub lastfm_url: Option<String>,
    /// Last.fm turned the key or session away: connect again.
    pub lastfm_rejected: bool,
    /// Listens heard but not yet taken by Last.fm.
    pub lastfm_waiting: u32,
    /// What the services say we're playing is shown while nothing plays
    /// here.
    pub show_heard: bool,
}

impl From<miscord_core::scrobble::View> for ScrobbleView {
    fn from(v: miscord_core::scrobble::View) -> Self {
        Self {
            locked: v.locked,
            listenbrainz_connected: v.listenbrainz_connected,
            listenbrainz_user: v.listenbrainz_user,
            listenbrainz_url: v.listenbrainz_url,
            listenbrainz_rejected: v.listenbrainz_rejected,
            skip_players: v.skip_players,
            waiting: v.waiting,
            lastfm_connected: v.lastfm_connected,
            lastfm_user: v.lastfm_user,
            lastfm_url: v.lastfm_url,
            lastfm_rejected: v.lastfm_rejected,
            lastfm_waiting: v.lastfm_waiting,
            show_heard: v.show_heard,
        }
    }
}

/// A label we put on someone, only for us; see [`miscord_core::user_tags`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct UserTag {
    pub label: String,
    /// `#rrggbb`, or none for the plain look.
    pub color: Option<String>,
    /// The server (its space's room ID) it shows in; none for everywhere.
    pub server: Option<String>,
}

/// Someone's tags.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PersonTags {
    pub user_id: String,
    pub tags: Vec<UserTag>,
}

/// Our tags as this device sees them.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct UserTagsView {
    pub people: Vec<PersonTags>,
    /// There are tags, but this device has no key for them yet.
    pub locked: bool,
}

impl From<miscord_core::user_tags::UserTag> for UserTag {
    fn from(t: miscord_core::user_tags::UserTag) -> Self {
        Self { label: t.label, color: t.color, server: t.server }
    }
}

impl From<UserTag> for miscord_core::user_tags::UserTag {
    fn from(t: UserTag) -> Self {
        Self { label: t.label, color: t.color, server: t.server }
    }
}

impl From<miscord_core::user_tags::TagsView> for UserTagsView {
    fn from(v: miscord_core::user_tags::TagsView) -> Self {
        Self {
            people: v
                .tags
                .into_iter()
                .map(|(user_id, tags)| PersonTags { user_id, tags: tags.into_iter().map(Into::into).collect() })
                .collect(),
            locked: v.locked,
        }
    }
}

/// A picture behind a channel's messages.
#[derive(Debug, Clone)]
pub struct ChannelBackground {
    /// `mxc://`, cropped and turned but not toned.
    pub url: String,
    /// How it's toned as it's shown, as JSON (`null` for not at all).
    pub tone_json: String,
}

/// A channel's backgrounds: our own, which goes over the server's.
#[derive(Debug, Clone)]
pub struct ChannelBackgrounds {
    pub own: Option<ChannelBackground>,
    pub server: Option<ChannelBackground>,
}

/// Who may invite us; see `miscord_core::invite_rules`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum InviteMode {
    Anyone,
    /// Only the people and servers listed.
    Chosen,
    Nobody,
    /// Lists another app made, kept until changed here.
    Custom,
}

impl From<miscord_core::invite_rules::InviteMode> for InviteMode {
    fn from(m: miscord_core::invite_rules::InviteMode) -> Self {
        use miscord_core::invite_rules::InviteMode as M;
        match m {
            M::Anyone => Self::Anyone,
            M::Chosen => Self::Chosen,
            M::Nobody => Self::Nobody,
            M::Custom => Self::Custom,
        }
    }
}

impl From<InviteMode> for miscord_core::invite_rules::InviteMode {
    fn from(m: InviteMode) -> Self {
        match m {
            InviteMode::Anyone => Self::Anyone,
            InviteMode::Chosen => Self::Chosen,
            InviteMode::Nobody => Self::Nobody,
            InviteMode::Custom => Self::Custom,
        }
    }
}

/// Who may invite us, and the people and servers allowed when it's those
/// chosen.
#[derive(Debug, Clone)]
pub struct InviteRules {
    pub mode: InviteMode,
    pub users: Vec<String>,
    pub servers: Vec<String>,
}

/// What changed about someone's identity; see `miscord_core::identity_warnings`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum IdentityChange {
    /// Their identity isn't the one we knew.
    Changed,
    /// We'd verified them, and their identity isn't the one we verified.
    VerifiedChanged,
}

/// Someone in a room whose identity changed, until it's acknowledged.
#[derive(Debug, Clone)]
pub struct IdentityWarning {
    pub user_id: String,
    pub name: Option<String>,
    pub change: IdentityChange,
}

impl From<miscord_core::identity_warnings::IdentityWarning> for IdentityWarning {
    fn from(w: miscord_core::identity_warnings::IdentityWarning) -> Self {
        use miscord_core::identity_warnings::IdentityChange as C;
        Self {
            user_id: w.user_id,
            name: w.name,
            change: match w.change {
                C::Changed => IdentityChange::Changed,
                C::VerifiedChanged => IdentityChange::VerifiedChanged,
            },
        }
    }
}

/// A message box's draft, as our devices share it.
#[derive(Debug, Clone)]
pub struct SyncedDraft {
    pub text: String,
    pub mentions: Vec<DraftMention>,
    /// When it was written (ms since the epoch).
    pub ts_ms: i64,
}

/// A mention picked in a draft: its text there and where it points.
#[derive(Debug, Clone)]
pub struct DraftMention {
    pub text: String,
    pub href: String,
}

impl From<miscord_core::carry_on::Draft> for SyncedDraft {
    fn from(d: miscord_core::carry_on::Draft) -> Self {
        Self {
            text: d.text,
            mentions: d.mentions.into_iter().map(|m| DraftMention { text: m.text, href: m.href }).collect(),
            ts_ms: d.ts as i64,
        }
    }
}

impl From<SyncedDraft> for miscord_core::carry_on::Draft {
    fn from(d: SyncedDraft) -> Self {
        Self {
            text: d.text,
            mentions: d
                .mentions
                .into_iter()
                .map(|m| miscord_core::carry_on::Mention { text: m.text, href: m.href })
                .collect(),
            ts: d.ts_ms.max(0) as u64,
        }
    }
}

/// Where we were reading in a room, as our devices share it: the message
/// at the bottom of the view and how far above the bottom; none at the
/// newest.
#[derive(Debug, Clone)]
pub struct SyncedReading {
    pub event_id: Option<String>,
    pub from_bottom: f64,
    /// When we got there (ms since the epoch).
    pub ts_ms: i64,
}

impl From<miscord_core::carry_on::Reading> for SyncedReading {
    fn from(r: miscord_core::carry_on::Reading) -> Self {
        Self { event_id: r.event_id, from_bottom: r.from_bottom, ts_ms: r.ts as i64 }
    }
}

impl From<SyncedReading> for miscord_core::carry_on::Reading {
    fn from(r: SyncedReading) -> Self {
        Self { event_id: r.event_id, from_bottom: r.from_bottom, ts: r.ts_ms.max(0) as u64 }
    }
}

/// A bridged app (WhatsApp, Signal, Telegram, Slack), and our accounts on it.
#[derive(Debug, Clone)]
pub struct ChatBridge {
    pub id: String,
    /// What the app is called.
    pub name: String,
    /// Its icon, an mxc:// URI, or empty.
    pub icon: String,
    pub flows: Vec<BridgeFlow>,
    pub logins: Vec<BridgeLogin>,
}

/// A way of signing in to a bridged app.
#[derive(Debug, Clone)]
pub struct BridgeFlow {
    pub id: String,
    pub name: String,
    pub description: String,
}

/// Which of a chat app's chats show in Direct Messages too.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ChatAppDms {
    None,
    Picked,
    All,
}

impl From<ChatAppDms> for miscord_core::chat_apps::InDms {
    fn from(d: ChatAppDms) -> Self {
        match d {
            ChatAppDms::None => Self::None,
            ChatAppDms::Picked => Self::Picked,
            ChatAppDms::All => Self::All,
        }
    }
}

/// A chat app's own settings.
#[derive(Debug, Clone)]
pub struct ChatAppSettings {
    /// The spaces its bridge keeps our chats in; learned, not set.
    pub spaces: Vec<String>,
    pub in_dms: ChatAppDms,
    /// With [`ChatAppDms::Picked`], the chats that show in Direct Messages.
    pub picked: Vec<String>,
    /// Its spaces show on the rail; off, its chats go to Direct Messages
    /// and Home.
    pub rail: bool,
    pub read_receipts: bool,
    pub typing: bool,
}

impl From<(miscord_core::chat_apps::InDms, miscord_core::chat_apps::AppSettings)> for ChatAppSettings {
    fn from((in_dms, s): (miscord_core::chat_apps::InDms, miscord_core::chat_apps::AppSettings)) -> Self {
        use miscord_core::chat_apps::InDms;
        Self {
            spaces: s.spaces,
            in_dms: match in_dms {
                InDms::None => ChatAppDms::None,
                InDms::Picked => ChatAppDms::Picked,
                InDms::All => ChatAppDms::All,
            },
            picked: s.picked,
            rail: s.rail,
            read_receipts: s.read_receipts,
            typing: s.typing,
        }
    }
}

/// A chat a chat app brought in.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AppChat {
    pub room_id: String,
    /// The bridge's name for the app: `gmessages`.
    pub app: String,
}

/// An account of ours on a bridged app.
#[derive(Debug, Clone)]
pub struct BridgeLogin {
    pub id: String,
    /// A phone number, a username.
    pub name: String,
    /// `CONNECTED`, `CONNECTING`, `BAD_CREDENTIALS`, `TRANSIENT_DISCONNECT`…
    pub state: String,
    pub problem: Option<String>,
    /// Working, or on its way to: not signed out or broken.
    pub working: bool,
}

/// A step of signing in to a bridged app.
#[derive(Debug, Clone)]
pub struct BridgeLoginStep {
    pub process: String,
    pub step_id: String,
    pub instructions: String,
    pub ask: BridgeAsk,
}

/// What signing in asks of us next.
#[derive(Debug, Clone)]
pub enum BridgeAsk {
    /// Fill these in.
    Fields { fields: Vec<BridgeField> },
    /// Show this and wait: `qr` (to make a QR code of, `modules` and
    /// `width` as it's drawn), `code`, `emoji`, `nothing`.
    Show { kind: String, data: String, image_url: String, modules: Vec<bool>, width: u32 },
    /// Sign in on this web page, in Miscord's own browser where it has one
    /// that can read what the page left behind, or in a browser and paste
    /// it; `script`, run in the page, finds what it can.
    Cookies { url: String, script: String, fields: Vec<BridgeField>, page: BridgePage },
    /// Signed in.
    Done { login_id: String },
    /// A step Miscord can't do (a passkey).
    Unsupported { kind: String },
}

/// Something to fill in while signing in.
#[derive(Debug, Clone)]
pub struct BridgeField {
    pub id: String,
    /// `phone_number`, `password`, `2fa_code`, `token`, `email`, `username`, `url`, `domain`, `select`…
    pub kind: String,
    pub name: String,
    pub description: String,
    pub default_value: String,
    pub optional: bool,
    pub pattern: String,
    pub options: Vec<String>,
    /// A web page's cookie the value is (`d`), and its site.
    pub cookie: String,
    pub cookie_domain: String,
    /// The page's local storage key it's in.
    pub local_storage: String,
    /// Found by the step's script: the bridge's name for it.
    pub special: String,
}

/// A cookie the browser holds before opening a step's page.
#[derive(Debug, Clone)]
pub struct BridgePageCookie {
    pub name: String,
    pub value: String,
    pub domain: String,
    pub path: String,
    pub secure: bool,
    pub http_only: bool,
}

/// What the browser doing a step's web page needs.
#[derive(Debug, Clone)]
pub struct BridgePage {
    /// Run at the start of every page, before its own scripts.
    pub init_script: String,
    pub cookies: Vec<BridgePageCookie>,
    /// Run unseen: a check the page makes by itself.
    pub hidden: bool,
    /// Can't be done without running its script.
    pub script_required: bool,
    /// A regular expression the address matches once it's done, or empty.
    pub done_at: String,
}

impl From<miscord_core::chat_bridges::Bridge> for ChatBridge {
    fn from(b: miscord_core::chat_bridges::Bridge) -> Self {
        Self {
            id: b.id,
            name: b.name,
            icon: b.icon,
            flows: b.flows.into_iter().map(|f| BridgeFlow { id: f.id, name: f.name, description: f.description }).collect(),
            logins: b
                .logins
                .into_iter()
                .map(|l| BridgeLogin { working: l.working(), id: l.id, name: l.name, state: l.state, problem: l.problem })
                .collect(),
        }
    }
}

impl From<miscord_core::chat_bridges::Step> for BridgeLoginStep {
    fn from(s: miscord_core::chat_bridges::Step) -> Self {
        use miscord_core::chat_bridges::Ask;
        let field = |f: miscord_core::chat_bridges::Field| BridgeField {
            id: f.id,
            kind: f.kind,
            name: f.name,
            description: f.description,
            default_value: f.default_value,
            optional: f.optional,
            pattern: f.pattern,
            options: f.options,
            cookie: f.cookie,
            cookie_domain: f.cookie_domain,
            local_storage: f.local_storage,
            special: f.special,
        };
        Self {
            process: s.process,
            step_id: s.step_id,
            instructions: s.instructions,
            ask: match s.ask {
                Ask::Fields(fields) => BridgeAsk::Fields { fields: fields.into_iter().map(field).collect() },
                Ask::Cookies { url, script, fields, page } => BridgeAsk::Cookies {
                    url,
                    script,
                    fields: fields.into_iter().map(field).collect(),
                    page: BridgePage {
                        init_script: page.init_script,
                        cookies: page
                            .cookies
                            .into_iter()
                            .map(|c| BridgePageCookie {
                                name: c.name,
                                value: c.value,
                                domain: c.domain,
                                path: c.path,
                                secure: c.secure,
                                http_only: c.http_only,
                            })
                            .collect(),
                        hidden: page.hidden,
                        script_required: page.script_required,
                        done_at: page.done_at,
                    },
                },
                Ask::Show { kind, data, image_url } => {
                    let (modules, width) = (kind == "qr")
                        .then(|| miscord_core::auth::qr_modules(data.as_bytes()))
                        .flatten()
                        .unwrap_or_default();
                    BridgeAsk::Show { kind, data, image_url, modules, width }
                }
                Ask::Done { login_id } => BridgeAsk::Done { login_id },
                Ask::Unsupported { kind } => BridgeAsk::Unsupported { kind },
            },
        }
    }
}
