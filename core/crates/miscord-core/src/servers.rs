//! Making and arranging servers: a space holding categories (sub-spaces)
//! and channels, as Discord lays them out.
//!
//! Channels and categories are `restricted` to the server's members, so
//! being in the server is enough to join them: invites go to the server
//! alone. A server only its invitees can join has encrypted channels; one
//! anyone with the link can join doesn't, since encryption does little for
//! rooms anyone may walk into.

use matrix_sdk::ruma::api::client::room::create_room::v3::{CreationContent, Request as CreateRoom, RoomPreset};
use matrix_sdk::ruma::events::room::avatar::RoomAvatarEventContent;
use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
use matrix_sdk::ruma::events::room::join_rules::{AllowRule, JoinRule, Restricted, RoomJoinRulesEventContent};
use matrix_sdk::ruma::events::space::child::SpaceChildEventContent;
use matrix_sdk::ruma::events::space::parent::SpaceParentEventContent;
use matrix_sdk::ruma::events::{InitialStateEvent, StateEventType, StaticEventContent};
use matrix_sdk::ruma::room::RoomType;
use matrix_sdk::ruma::serde::Raw;
use matrix_sdk::ruma::matrix_uri::MatrixId;
use matrix_sdk::ruma::{
    MatrixToUri, MatrixUri, OwnedRoomId, OwnedRoomOrAliasId, OwnedServerName, RoomId, SpaceChildOrder, UserId,
};
use matrix_sdk::ruma::events::room::power_levels::UserPowerLevel;
use miscord_model::order::{Sibling, place};
use miscord_model::spaces::{ChildLink, NotifyLevel};
use matrix_sdk::{Client, Room, RoomMemberships};
use serde::{Deserialize, Serialize};
use serde_json::json;

use crate::session::{Error, Result};

/// The room type of a new voice channel: an MSC3417 call room.
pub(crate) const VOICE_ROOM_TYPE: &str = "org.matrix.msc3417.call";

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum ChannelKind {
    Text,
    Voice,
    /// A text channel of posts, each a thread; see [`crate::forum`].
    Forum,
    /// A channel of pages; see [`crate::docs`].
    Docs,
}

/// Who can join a new server.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Access {
    /// Only people invited; its channels are encrypted.
    Invite,
    /// Anyone with its link or address.
    Link,
    /// Anyone may ask to join (knock), and those who may invite let them
    /// in; its channels are encrypted.
    Knock,
}

/// What a new server starts with, as Discord's templates.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Template {
    /// Nothing: no channels at all.
    Empty,
    /// Discord's own: `#general` and a voice channel.
    Starter,
    Gaming,
    Friends,
    Study,
    Club,
    Creators,
    Community,
    Developers,
}

/// A template channel: its name, kind, and what it's for.
type Planned = (&'static str, ChannelKind, Purpose);

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Purpose {
    Chat,
    /// Where newcomers land: the server's welcome channel.
    Welcome,
    /// Only admins post.
    Announcements,
}

use ChannelKind::{Text, Voice};
use Purpose::{Announcements, Chat, Welcome};

impl Template {
    /// Its categories and their channels, in order.
    fn layout(self) -> &'static [(&'static str, &'static [Planned])] {
        match self {
            Self::Empty => &[],
            Self::Starter => &[
                ("Text Channels", &[("general", Text, Chat)]),
                ("Voice Channels", &[("General", Voice, Chat)]),
            ],
            Self::Gaming => &[
                ("Text Channels", &[
                    ("general", Text, Chat),
                    ("clips-and-highlights", Text, Chat),
                    ("looking-for-group", Text, Chat),
                ]),
                ("Voice Channels", &[("Lobby", Voice, Chat), ("Squad 1", Voice, Chat), ("Squad 2", Voice, Chat)]),
            ],
            Self::Friends => &[
                ("Text Channels", &[("general", Text, Chat), ("memes", Text, Chat), ("plans", Text, Chat)]),
                ("Voice Channels", &[("Hangout", Voice, Chat), ("Movie Night", Voice, Chat)]),
            ],
            Self::Study => &[
                ("Information", &[("welcome", Text, Welcome), ("resources", Text, Chat)]),
                ("Text Channels", &[
                    ("general", Text, Chat),
                    ("homework-help", Text, Chat),
                    ("session-planning", Text, Chat),
                    ("off-topic", Text, Chat),
                ]),
                ("Voice Channels", &[("Lounge", Voice, Chat), ("Study Room 1", Voice, Chat), ("Study Room 2", Voice, Chat)]),
            ],
            Self::Club => &[
                ("Information", &[("welcome", Text, Welcome), ("announcements", Text, Announcements)]),
                ("Text Channels", &[("general", Text, Chat), ("events", Text, Chat), ("ideas", Text, Chat)]),
                ("Voice Channels", &[("Meeting Room", Voice, Chat), ("Lounge", Voice, Chat)]),
            ],
            Self::Creators => &[
                ("Information", &[("welcome", Text, Welcome), ("announcements", Text, Announcements)]),
                ("Text Channels", &[
                    ("general", Text, Chat),
                    ("showcase", Text, Chat),
                    ("feedback", Text, Chat),
                    ("collabs", Text, Chat),
                ]),
                ("Voice Channels", &[("Lounge", Voice, Chat), ("Studio", Voice, Chat)]),
            ],
            Self::Community => &[
                ("Information", &[("welcome", Text, Welcome), ("announcements", Text, Announcements)]),
                ("Text Channels", &[
                    ("general", Text, Chat),
                    ("introductions", Text, Chat),
                    ("events", Text, Chat),
                    ("off-topic", Text, Chat),
                ]),
                ("Voice Channels", &[("Lounge", Voice, Chat), ("Town Hall", Voice, Chat)]),
            ],
            Self::Developers => &[
                ("Information", &[("welcome", Text, Welcome), ("announcements", Text, Announcements)]),
                ("Text Channels", &[
                    ("general", Text, Chat),
                    ("help", Text, Chat),
                    ("showcase", Text, Chat),
                    ("off-topic", Text, Chat),
                ]),
                ("Voice Channels", &[("Pairing", Voice, Chat), ("Standup", Voice, Chat)]),
            ],
        }
    }

    /// How many channels a server made from it starts with.
    pub fn channels(self) -> usize {
        self.layout().iter().map(|(_, channels)| channels.len()).sum()
    }
}

/// How many channels a new server starts with.
pub fn starter_channels() -> usize {
    Template::Starter.channels()
}

fn own_server(client: &Client) -> Result<OwnedServerName> {
    Ok(client.user_id().ok_or(Error::NotLoggedIn)?.server_name().to_owned())
}

/// Rooms in a space, and the space itself, only take messages and changes
/// from admins: members chat in channels.
fn admin_only_events<T>() -> Result<Raw<T>> {
    // Members answer the server's events there, though, and say what
    // they're playing when that's server by server.
    Ok(Raw::new(&json!({
        "events_default": 100,
        "events": {
            crate::model::roles::SERVER_EVENT_PATCH_TYPE: 0,
            crate::activity_servers::EVENT: 0,
        },
    }))?
    .cast_unchecked())
}

/// Creates a server laid out as `template`: its welcome channel set, and
/// its announcement channels for admins to post in. Returns its space ID.
pub async fn create_server(
    client: &Client,
    name: &str,
    icon: Option<(Vec<u8>, String)>,
    access: Access,
    template: Template,
) -> Result<OwnedRoomId> {
    let mut request = CreateRoom::new();
    request.name = Some(name.trim().to_owned());
    let mut creation = CreationContent::new();
    creation.room_type = Some(RoomType::Space);
    request.creation_content = Some(Raw::new(&creation)?);
    request.preset = Some(match access {
        Access::Invite | Access::Knock => RoomPreset::PrivateChat,
        Access::Link => RoomPreset::PublicChat,
    });
    if access == Access::Knock {
        request
            .initial_state
            .push(InitialStateEvent::with_empty_state_key(RoomJoinRulesEventContent::new(JoinRule::Knock)).to_raw_any());
    }
    request.power_level_content_override = Some(admin_only_events()?);
    if let Some((data, filename)) = icon {
        let url = crate::media::upload_picture(client, data, &filename).await?;
        let mut avatar = RoomAvatarEventContent::new();
        avatar.url = Some(url);
        request
            .initial_state
            .push(InitialStateEvent::with_empty_state_key(avatar).to_raw_any());
    }
    let space = client.create_room(request).await?;
    for (category, channels) in template.layout() {
        let category = create_category(client, space.room_id(), category, false).await?;
        for (channel, kind, purpose) in *channels {
            let room =
                create_channel(client, Some(space.room_id()), &category, channel, *kind, access != Access::Link, None).await?;
            match purpose {
                Chat => {}
                Welcome => {
                    set_welcome_channel(&space, Some(room.room_id())).await?;
                }
                Announcements => {
                    let everyone_reads = miscord_model::roles::ChannelOverrides {
                        overrides: vec![miscord_model::roles::Override {
                            role_id: miscord_model::roles::EVERYONE.into(),
                            allow: miscord_model::roles::Permissions::empty(),
                            deny: miscord_model::roles::Permissions::SEND_MESSAGES,
                        }],
                    };
                    crate::roles::set_overrides(&space, &room, &Default::default(), &everyone_reads).await?;
                }
            }
        }
    }
    Ok(space.room_id().to_owned())
}

/// A new channel in `parent`: the server itself, or one of its categories.
pub async fn create_channel(
    client: &Client,
    open_to: Option<&RoomId>,
    parent: &Room,
    name: &str,
    kind: ChannelKind,
    encrypted: bool,
    expires: Option<u64>,
) -> Result<Room> {
    let mut request = child_request(client, open_to, parent.room_id())?;
    // As typed: capitals and spaces are fine in Matrix room names.
    request.name = Some(name.trim().to_owned());
    if kind == ChannelKind::Voice {
        let mut creation = CreationContent::new();
        creation.room_type = Some(RoomType::from(VOICE_ROOM_TYPE));
        request.creation_content = Some(Raw::new(&creation)?);
        // Everyone may join the call, as in Element Call's rooms; roles that
        // take Connect away raise this.
        // And whoever's in it may say what it's for.
        request.power_level_content_override = Some(
            Raw::new(&json!({ "events": { crate::calls::MEMBER_EVENT: 0, crate::voice_status::EVENT: 0 } }))?
                .cast_unchecked(),
        );
    }
    if kind == ChannelKind::Forum {
        request.initial_state.push(crate::forum::initial_state(&crate::forum::Forum::default())?);
    }
    if encrypted {
        request.initial_state.push(
            InitialStateEvent::with_empty_state_key(RoomEncryptionEventContent::with_recommended_defaults())
                .to_raw_any(),
        );
    }
    let room = client.create_room(request).await?;
    let field = match kind {
        ChannelKind::Forum => Some(FORUM_FIELD),
        ChannelKind::Docs => Some(DOCS_FIELD),
        _ => None,
    };
    if field.is_none() && expires.is_none() {
        return add_child(client, parent, room).await;
    }
    let mut content = serde_json::json!({ "via": [own_server(client)?], "suggested": true });
    if let Some(field) = field {
        content[field] = true.into();
    }
    if let Some(expires) = expires {
        content[EXPIRES_FIELD] = expires.into();
    }
    parent.send_state_event_raw("m.space.child", room.room_id().as_str(), content).await?;
    Ok(room)
}

/// Ends the temporary channel `channel` in `space`, when we may: off the
/// server for everyone, and closed. Others who may can be doing the same.
pub async fn end_temporary(client: &Client, space: &str, channel: &str) -> Result<()> {
    let (space, channel) = (RoomId::parse(space)?, RoomId::parse(channel)?);
    let Some(parent) = client.get_room(&space) else { return Ok(()) };
    if !can_send(&parent, parent.own_user_id(), StateEventType::SpaceChild).await {
        return Ok(());
    }
    unlink(&parent, &channel).await?;
    if let Some(room) = client.get_room(&channel)
        && room.state() == matrix_sdk::RoomState::Joined
    {
        let why = format!("#{}'s time is up", room.name().unwrap_or_else(|| "The channel".into()));
        crate::ownership::close(&room, &why).await?;
    }
    Ok(())
}

/// A new category in `server`, private when `private`.
pub async fn create_category(client: &Client, server: &RoomId, name: &str, private: bool) -> Result<Room> {
    let parent = client
        .get_room(server)
        .ok_or_else(|| Error::UnknownRoom(server.to_string()))?;
    let mut request = child_request(client, (!private).then_some(server), server)?;
    request.name = Some(name.trim().to_owned());
    let mut creation = CreationContent::new();
    creation.room_type = Some(RoomType::Space);
    request.creation_content = Some(Raw::new(&creation)?);
    request.power_level_content_override = Some(admin_only_events()?);
    add_child(client, &parent, client.create_room(request).await?).await
}

/// A room naming `parent` as its home, that members of `open_to` may join.
fn child_request(client: &Client, open_to: Option<&RoomId>, parent: &RoomId) -> Result<CreateRoom> {
    let via = vec![own_server(client)?];
    let mut request = CreateRoom::new();
    request.preset = Some(RoomPreset::PrivateChat);
    request.initial_state = vec![
        InitialStateEvent::with_empty_state_key(RoomJoinRulesEventContent::new(join_rule(open_to.as_slice())))
            .to_raw_any(),
        InitialStateEvent::new(parent.to_owned(), canonical_parent(via)).to_raw_any(),
    ];
    Ok(request)
}

/// Members of any of `open_to` may join; only people invited, when empty.
fn join_rule(open_to: &[&RoomId]) -> JoinRule {
    if open_to.is_empty() {
        return JoinRule::Invite;
    }
    JoinRule::Restricted(Restricted::new(
        open_to.iter().map(|room| AllowRule::room_membership((*room).to_owned())).collect(),
    ))
}

/// Opens a channel or category to members of `open_to` (the server, a
/// category or role rooms), or keeps it to people added to it when that's
/// empty. People already in it stay.
pub async fn set_open_to(room: &Room, open_to: &[&RoomId]) -> Result<()> {
    room.send_state_event(RoomJoinRulesEventContent::new(join_rule(open_to))).await?;
    Ok(())
}

/// Whether members of `space` may join `room`, by its join rule.
pub fn open_to_members_of(room: &Room, space: &RoomId) -> bool {
    open_to(room).iter().any(|id| id == space)
}

/// The rooms whose members may join `room`, by its join rule.
pub fn open_to(room: &Room) -> Vec<OwnedRoomId> {
    match room.join_rule() {
        Some(JoinRule::Restricted(r) | JoinRule::KnockRestricted(r)) => r
            .allow
            .iter()
            .filter_map(|a| match a {
                AllowRule::RoomMembership(m) => Some(m.room_id.clone()),
                _ => None,
            })
            .collect(),
        _ => Vec::new(),
    }
}

fn canonical_parent(via: Vec<OwnedServerName>) -> SpaceParentEventContent {
    let mut content = SpaceParentEventContent::new(via);
    content.canonical = true;
    content
}

/// Lists `child` in `parent`, suggested so new members join it straight away.
async fn add_child(client: &Client, parent: &Room, child: Room) -> Result<Room> {
    link(parent, child.room_id(), vec![own_server(client)?]).await?;
    Ok(child)
}

async fn link(parent: &Room, child: &RoomId, via: Vec<OwnedServerName>) -> Result<()> {
    let mut content = SpaceChildEventContent::new(via);
    content.suggested = true;
    parent.send_state_event_for_key(&child.to_owned(), content).await?;
    Ok(())
}

/// Where a child link keeps the symbol its channel is shown with.
pub const SYMBOL_FIELD: &str = "com.miscord.symbol";

/// Where a child link marks its channel for adults. The spec has no such
/// mark; Miscord's own, on the link so it's known before joining.
pub const NSFW_FIELD: &str = "com.miscord.nsfw";

/// Where a child link marks its channel a forum, so it's listed as one
/// before its own state's synced (sliding sync doesn't bring ours).
pub const FORUM_FIELD: &str = "com.miscord.forum";

/// Where a child link marks its channel a docs channel ([`crate::docs`]).
pub const DOCS_FIELD: &str = "com.miscord.docs";

/// Where a child link marks its voice channel a stage ([`crate::stage`]).
pub const STAGE_FIELD: &str = "com.miscord.stage";

/// Where a child link says when its temporary channel ends, in ms since
/// the epoch. Spec rooms don't end; on the link so everyone's list drops it
/// on time, before whoever may removes it.
pub const EXPIRES_FIELD: &str = "com.miscord.expires";

/// `name` as a symbol's name: a short word of lowercase letters, digits
/// and `_`. Which ones are drawn is up to the app; others show as `#`.
pub fn valid_symbol(name: &str) -> Option<String> {
    let ok = !name.is_empty()
        && name.len() <= 32
        && name.bytes().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'_');
    ok.then(|| name.to_owned())
}

/// `link` written back as an `m.space.child` event's content, with
/// `order` as given, keeping its symbol.
fn link_content(link: &ChildLink, via: Vec<OwnedServerName>, order: Option<&str>) -> serde_json::Value {
    let mut content = serde_json::json!({ "via": via });
    if let Some(order) = order {
        content["order"] = order.into();
    }
    if link.suggested {
        content["suggested"] = true.into();
    }
    if let Some(symbol) = &link.symbol {
        content[SYMBOL_FIELD] = symbol.clone().into();
    }
    if link.nsfw {
        content[NSFW_FIELD] = true.into();
    }
    if link.forum {
        content[FORUM_FIELD] = true.into();
    }
    if link.docs {
        content[DOCS_FIELD] = true.into();
    }
    if link.stage {
        content[STAGE_FIELD] = true.into();
    }
    if let Some(expires) = link.expires {
        content[EXPIRES_FIELD] = expires.into();
    }
    content
}

/// How a channel is listed in `parent`: whether new members join it
/// straight away (`suggested`, the spec's own), and the symbol it's shown
/// with (`com.miscord.symbol`), `None` for its kind's own; and whether
/// it's for adults (`com.miscord.nsfw`).
pub async fn set_channel_listing(
    parent: &Room,
    child: &RoomId,
    suggested: bool,
    symbol: Option<&str>,
    nsfw: bool,
) -> Result<()> {
    let symbol = match symbol {
        Some(name) => Some(valid_symbol(name).ok_or_else(|| Error::Invalid(format!("not a symbol: {name}")))?),
        None => None,
    };
    let link = crate::snapshot::children(parent)
        .await
        .into_iter()
        .find(|l| l.room_id == child.as_str())
        .ok_or_else(|| Error::Invalid(format!("{child} isn't in {}", parent.room_id())))?;
    let via: Vec<OwnedServerName> = link.via.iter().filter_map(|v| v.parse().ok()).collect();
    let order = link.order.clone();
    let link = ChildLink { suggested, symbol, nsfw, ..link };
    parent
        .send_state_event_raw("m.space.child", child.as_str(), link_content(&link, via, order.as_deref()))
        .await?;
    Ok(())
}

/// Marks `child`'s link in `parent` a forum's, so it's listed as one.
pub async fn mark_forum(parent: &Room, child: &RoomId) -> Result<()> {
    let link = crate::snapshot::children(parent)
        .await
        .into_iter()
        .find(|l| l.room_id == child.as_str())
        .ok_or_else(|| Error::Invalid(format!("{child} isn't in {}", parent.room_id())))?;
    if link.forum {
        return Ok(());
    }
    let via: Vec<OwnedServerName> = link.via.iter().filter_map(|v| v.parse().ok()).collect();
    let order = link.order.clone();
    let link = ChildLink { forum: true, ..link };
    parent
        .send_state_event_raw("m.space.child", child.as_str(), link_content(&link, via, order.as_deref()))
        .await?;
    Ok(())
}

/// Makes `child`'s link in `parent` a stage's, or a plain voice
/// channel's again ([`crate::stage`]).
pub async fn set_stage(parent: &Room, child: &RoomId, stage: bool) -> Result<()> {
    let link = crate::snapshot::children(parent)
        .await
        .into_iter()
        .find(|l| l.room_id == child.as_str())
        .ok_or_else(|| Error::Invalid(format!("{child} isn't in {}", parent.room_id())))?;
    if link.stage == stage {
        return Ok(());
    }
    let via: Vec<OwnedServerName> = link.via.iter().filter_map(|v| v.parse().ok()).collect();
    let order = link.order.clone();
    let link = ChildLink { stage, ..link };
    parent
        .send_state_event_raw("m.space.child", child.as_str(), link_content(&link, via, order.as_deref()))
        .await?;
    Ok(())
}

/// Makes `child` in `parent` a temporary channel, ending at `expires` (ms
/// since the epoch), or a lasting one again.
pub async fn set_expires(parent: &Room, child: &RoomId, expires: Option<u64>) -> Result<()> {
    let link = crate::snapshot::children(parent)
        .await
        .into_iter()
        .find(|l| l.room_id == child.as_str())
        .ok_or_else(|| Error::Invalid(format!("{child} isn't in {}", parent.room_id())))?;
    if link.expires == expires {
        return Ok(());
    }
    let via: Vec<OwnedServerName> = link.via.iter().filter_map(|v| v.parse().ok()).collect();
    let order = link.order.clone();
    let link = ChildLink { expires, ..link };
    parent
        .send_state_event_raw("m.space.child", child.as_str(), link_content(&link, via, order.as_deref()))
        .await?;
    Ok(())
}

/// Takes `child` out of `parent`. An empty event, not a redaction, is how
/// a link is undone; the child's own pointer back goes too, when we may.
pub async fn unlink(parent: &Room, child: &RoomId) -> Result<()> {
    parent
        .send_state_event_raw(SpaceChildEventContent::TYPE, child.as_str(), json!({}))
        .await?;
    if let Some(room) = parent.client().get_room(child)
        && can_send(&room, room.own_user_id(), StateEventType::SpaceParent).await
        && room
            .get_state_event_static_for_key::<SpaceParentEventContent, _>(parent.room_id())
            .await
            .ok()
            .flatten()
            .is_some()
    {
        room.send_state_event_raw(SpaceParentEventContent::TYPE, parent.room_id().as_str(), json!({}))
            .await?;
    }
    Ok(())
}

async fn can_send(room: &Room, user: &UserId, event: StateEventType) -> bool {
    room.power_levels()
        .await
        .is_ok_and(|levels| levels.user_can_send_state(user, event))
}

/// Moves a channel from `from` to `to`, keeping where it can be joined from.
pub async fn move_channel(
    client: &Client,
    from: &Room,
    to: &Room,
    channel: &RoomId,
    via: Vec<OwnedServerName>,
) -> Result<()> {
    let via = if via.is_empty() { vec![own_server(client)?] } else { via };
    // Listed as it was: joined by newcomers or not, with its symbol.
    let old = crate::snapshot::children(from).await.into_iter().find(|l| l.room_id == channel.as_str());
    let listing = old.unwrap_or(ChildLink { suggested: true, ..Default::default() });
    to.send_state_event_raw("m.space.child", channel.as_str(), link_content(&listing, via.clone(), None))
        .await?;
    unlink(from, channel).await?;
    if let Some(room) = client.get_room(channel)
        && can_send(&room, room.own_user_id(), StateEventType::SpaceParent).await
    {
        room.send_state_event_for_key(&to.room_id().to_owned(), canonical_parent(via))
            .await?;
    }
    Ok(())
}

/// Drags `child` (a channel or category) into `to`, just before `before`,
/// or last when that's `None`. Only rooms of its own sort are its
/// siblings, since channels and categories are listed apart. Coming from
/// another parent `from`, it's taken out of that one too.
pub async fn arrange(client: &Client, from: &Room, to: &Room, child: &RoomId, before: Option<&RoomId>) -> Result<()> {
    let is_space = |id: &str| {
        RoomId::parse(id)
            .ok()
            .and_then(|id| client.get_room(&id))
            .is_some_and(|room| room.is_space())
    };
    let space = is_space(child.as_str());
    let mut links = crate::snapshot::children(to).await;
    miscord_model::spaces::sort_children(&mut links);
    links.retain(|l| is_space(&l.room_id) == space);
    let siblings: Vec<Sibling> = links
        .iter()
        .map(|l| Sibling {
            room_id: l.room_id.clone(),
            order: l.order.clone(),
        })
        .collect();
    let moving = from.room_id() != to.room_id();
    let old = if moving {
        crate::snapshot::children(from)
            .await
            .into_iter()
            .find(|l| l.room_id == child.as_str())
    } else {
        None
    };
    let writes = place(&siblings, child.as_str(), before.map(RoomId::as_str));
    for (id, key) in writes {
        let link = links.iter().find(|l| l.room_id == id).or(old.as_ref());
        let via: Vec<OwnedServerName> = match link {
            Some(link) if !link.via.is_empty() => link.via.iter().filter_map(|v| v.parse().ok()).collect(),
            _ => vec![own_server(client)?],
        };
        SpaceChildOrder::parse(&key).map_err(|e| Error::Invalid(e.to_string()))?;
        // A link new here is suggested; one moved keeps how it was listed.
        let fresh = ChildLink { suggested: true, ..Default::default() };
        let content = link_content(link.unwrap_or(&fresh), via, Some(&key));
        to.send_state_event_raw("m.space.child", &id, content).await?;
    }
    if moving {
        unlink(from, child).await?;
        if let Some(room) = client.get_room(child)
            && can_send(&room, room.own_user_id(), StateEventType::SpaceParent).await
        {
            let via = old
                .map(|l| l.via.iter().filter_map(|v| v.parse().ok()).collect::<Vec<_>>())
                .filter(|v| !v.is_empty())
                .map_or_else(|| own_server(client).map(|s| vec![s]), Ok)?;
            room.send_state_event_for_key(&to.room_id().to_owned(), canonical_parent(via))
                .await?;
        }
    }
    Ok(())
}

/// New channels are encrypted unless anyone may join the server.
pub fn encrypts_channels(server: &Room) -> bool {
    !matches!(server.join_rule(), Some(JoinRule::Public))
}

/// A link that lets anyone join the server, or ask to, when it's open to
/// them.
pub async fn invite_link(server: &Room) -> Result<Option<String>> {
    if !matches!(server.join_rule(), Some(JoinRule::Public | JoinRule::Knock | JoinRule::KnockRestricted(_))) {
        return Ok(None);
    }
    Ok(Some(server.matrix_to_permalink().await?.to_string()))
}

/// The query parameter naming the channel a server's link lands in.
pub const CHANNEL_PARAM: &str = "com.miscord.channel";

/// A server's link, `server_link`, landing in `channel`: a channel only the
/// server's members may join can't be previewed or joined from its own
/// link by anyone else, so it's the server's, which other clients open as
/// is, with the channel for Miscord to open once in.
pub fn channel_link(server_link: &str, channel: &str) -> String {
    let encoded: String = channel
        .bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => (b as char).to_string(),
            _ => format!("%{b:02X}"),
        })
        .collect();
    let sep = if server_link.contains('?') { '&' } else { '?' };
    format!("{server_link}{sep}{CHANNEL_PARAM}={encoded}")
}

/// The state event with what Matrix has no field for: a server's accent
/// colour. Other clients ignore it. Older Miscords kept the banner here too.
pub const LOOK_EVENT: &str = "com.miscord.server";

/// A server's banner, as MSC4221 proposes for room banners: its unstable
/// event type, which we write, and the spec's once it's merged, read first.
pub const BANNER_EVENT: &str = "page.codeberg.everypizza.room.banner";
const STABLE_BANNER_EVENT: &str = "m.room.banner";

/// The state events a server's look comes from.
const LOOK_EVENTS: [&str; 3] = [STABLE_BANNER_EVENT, BANNER_EVENT, LOOK_EVENT];

/// A server's banner, accent colour and tag, and the rest of what its
/// owners chose in [`LOOK_EVENT`].
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Look {
    pub banner_url: Option<String>,
    pub accent_color: Option<String>,
    pub tag: Option<ServerTag>,
    /// The channel newcomers land in, and are joined to.
    pub welcome_channel: Option<String>,
    /// What the server's channels notify for, for members who haven't
    /// chosen for the server: every message or mentions only.
    pub default_notify: Option<NotifyLevel>,
    /// A line under its name on invites and its guide, as Discord's.
    pub tagline: Option<String>,
    /// A wide picture behind its invites and guide (Discord's invite
    /// splash), `mxc://`.
    pub splash_url: Option<String>,
    /// Discord's server guide: what newcomers see first.
    pub guide: Option<ServerGuide>,
}

/// Longest tagline, in characters.
pub const TAGLINE_MAX: usize = 120;

/// A server's welcome page, Discord's "Server Guide": a welcome, its rules
/// and the channels to start in. Kept under `guide` in [`LOOK_EVENT`].
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct ServerGuide {
    /// A few lines of welcome, in Markdown.
    pub welcome: Option<String>,
    pub rules: Vec<String>,
    /// Where to start, each with a line saying what it's for.
    pub channels: Vec<GuideChannel>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct GuideChannel {
    pub room_id: String,
    pub note: Option<String>,
}

/// Limits on a guide, as Discord's: its welcome, each rule and each
/// channel's note, in characters, and how many rules and channels.
pub const GUIDE_WELCOME_MAX: usize = 1000;
pub const GUIDE_RULE_MAX: usize = 300;
pub const GUIDE_RULES_MAX: usize = 20;
pub const GUIDE_NOTE_MAX: usize = 100;
pub const GUIDE_CHANNELS_MAX: usize = 8;

/// [`text`] trimmed, when it's there and no longer than `max` characters.
fn short_text(text: &str, max: usize) -> Option<String> {
    let text = text.trim();
    (!text.is_empty() && text.chars().count() <= max).then(|| text.to_owned())
}

impl ServerGuide {
    /// A guide from our event's JSON: what's too long or isn't text just
    /// goes, and a guide with nothing in it is none.
    pub fn from_json(value: &serde_json::Value) -> Option<Self> {
        let welcome = value.get("welcome").and_then(|w| w.as_str()).and_then(|w| short_text(w, GUIDE_WELCOME_MAX));
        let rules: Vec<String> = value
            .get("rules")
            .and_then(|r| r.as_array())
            .map(|r| r.iter().filter_map(|r| r.as_str()).filter_map(|r| short_text(r, GUIDE_RULE_MAX)).collect())
            .unwrap_or_default();
        let channels: Vec<GuideChannel> = value
            .get("channels")
            .and_then(|c| c.as_array())
            .map(|c| {
                c.iter()
                    .filter_map(|c| {
                        let room_id = c.get("room_id")?.as_str().filter(|id| RoomId::parse(*id).is_ok())?.to_owned();
                        let note = c.get("note").and_then(|n| n.as_str()).and_then(|n| short_text(n, GUIDE_NOTE_MAX));
                        Some(GuideChannel { room_id, note })
                    })
                    .collect()
            })
            .unwrap_or_default();
        let guide = Self {
            welcome,
            rules: rules.into_iter().take(GUIDE_RULES_MAX).collect(),
            channels: channels.into_iter().take(GUIDE_CHANNELS_MAX).collect(),
        };
        (!guide.is_empty()).then_some(guide)
    }

    pub fn is_empty(&self) -> bool {
        self.welcome.is_none() && self.rules.is_empty() && self.channels.is_empty()
    }

    pub fn to_json(&self) -> serde_json::Value {
        let mut guide = json!({
            "rules": self.rules,
            "channels": self.channels.iter().map(|c| {
                let mut channel = json!({ "room_id": c.room_id });
                if let Some(note) = &c.note {
                    channel["note"] = note.clone().into();
                }
                channel
            }).collect::<Vec<_>>(),
        });
        if let Some(welcome) = &self.welcome {
            guide["welcome"] = welcome.clone().into();
        }
        guide
    }

    /// The guide tidied (blank rules and notes dropped), or why it can't be one.
    pub fn checked(&self) -> Result<Self> {
        let too_long = |what: &str, max: usize| Error::Invalid(format!("{what} can be {max} characters at most"));
        let welcome = match self.welcome.as_deref().map(str::trim).filter(|w| !w.is_empty()) {
            Some(w) => Some(short_text(w, GUIDE_WELCOME_MAX).ok_or_else(|| too_long("The welcome", GUIDE_WELCOME_MAX))?),
            None => None,
        };
        let mut rules = Vec::new();
        for rule in self.rules.iter().map(|r| r.trim()).filter(|r| !r.is_empty()) {
            rules.push(short_text(rule, GUIDE_RULE_MAX).ok_or_else(|| too_long("A rule", GUIDE_RULE_MAX))?);
        }
        if rules.len() > GUIDE_RULES_MAX {
            return Err(Error::Invalid(format!("A guide has {GUIDE_RULES_MAX} rules at most")));
        }
        let mut channels = Vec::new();
        for c in &self.channels {
            RoomId::parse(&c.room_id).map_err(|_| Error::Invalid(format!("{} isn't a channel", c.room_id)))?;
            let note = match c.note.as_deref().map(str::trim).filter(|n| !n.is_empty()) {
                Some(n) => Some(short_text(n, GUIDE_NOTE_MAX).ok_or_else(|| too_long("A channel's note", GUIDE_NOTE_MAX))?),
                None => None,
            };
            if !channels.iter().any(|g: &GuideChannel| g.room_id == c.room_id) {
                channels.push(GuideChannel { room_id: c.room_id.clone(), note });
            }
        }
        if channels.len() > GUIDE_CHANNELS_MAX {
            return Err(Error::Invalid(format!("A guide has {GUIDE_CHANNELS_MAX} channels at most")));
        }
        Ok(Self { welcome, rules, channels })
    }
}

/// A server's short tag and badge, which its members may wear beside their
/// names, Discord-style. Kept under `tag` in [`LOOK_EVENT`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ServerTag {
    /// One to [`TAG_MAX`] letters or digits.
    pub text: String,
    /// A built-in badge's id.
    pub badge: Option<String>,
    /// Two `#rrggbb`, start then end; empty for the app's accent.
    pub colors: Vec<String>,
}

/// A server's tag and whether we wear it.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct TagState {
    pub tag: Option<ServerTag>,
    pub wearing: bool,
}

/// Longest tag, in characters; Discord's is four too.
pub const TAG_MAX: usize = 4;

/// A tag's text, trimmed, when it's one to four letters or digits.
pub fn tag_text(text: &str) -> Option<String> {
    let text = text.trim();
    let n = text.chars().count();
    ((1..=TAG_MAX).contains(&n) && text.chars().all(char::is_alphanumeric)).then(|| text.to_owned())
}

impl ServerTag {
    /// A tag from an event's or profile's JSON; junk gives none, and a bad
    /// badge or colours just go.
    pub fn from_json(value: &serde_json::Value) -> Option<Self> {
        let text = tag_text(value.get("text")?.as_str()?)?;
        let badge = value.get("badge").and_then(|b| b.as_str()).and_then(crate::profiles::decoration_id);
        let colors: Vec<String> = value
            .get("colors")
            .and_then(|c| c.as_array())
            .map(|c| c.iter().filter_map(|c| c.as_str()).map(str::to_lowercase).filter(|c| valid_color(c)).collect())
            .unwrap_or_default();
        let colors = if colors.len() == 2 { colors } else { Vec::new() };
        Some(Self { text, badge, colors })
    }

    pub fn to_json(&self) -> serde_json::Value {
        let mut tag = json!({ "text": self.text });
        if let Some(badge) = &self.badge {
            tag["badge"] = badge.clone().into();
        }
        if !self.colors.is_empty() {
            tag["colors"] = self.colors.clone().into();
        }
        tag
    }

    /// The tag tidied, or why it can't be one.
    pub fn checked(&self) -> Result<Self> {
        let text = tag_text(&self.text)
            .ok_or_else(|| Error::Invalid(format!("a tag is 1 to {TAG_MAX} letters or digits, not {:?}", self.text)))?;
        let badge = match self.badge.as_deref().map(str::trim).filter(|b| !b.is_empty()) {
            Some(b) => Some(crate::profiles::decoration_id(b).ok_or_else(|| Error::Invalid(format!("{b} isn't a badge")))?),
            None => None,
        };
        let colors: Vec<String> = self.colors.iter().map(|c| c.trim().to_lowercase()).collect();
        if !(colors.is_empty() || colors.len() == 2 && colors.iter().all(|c| valid_color(c))) {
            return Err(Error::Invalid("a tag has two #rrggbb colours, or none".into()));
        }
        Ok(Self { text, badge, colors })
    }
}

pub(crate) type Content = serde_json::Map<String, serde_json::Value>;

/// The contents of a server's look events, by type; missing ones are empty.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct LookParts(std::collections::HashMap<&'static str, Content>);

impl LookParts {
    fn get(&self, event_type: &str) -> Option<&Content> {
        self.0.get(event_type)
    }

    fn set(&mut self, event_type: &'static str, content: Content) {
        self.0.insert(event_type, content);
    }

    pub fn look(&self) -> Look {
        let text = |event_type: &str, key: &str| {
            self.get(event_type)?.get(key)?.as_str().filter(|s| !s.is_empty()).map(str::to_owned)
        };
        let mxc = |url: Option<String>| url.filter(|u| u.starts_with("mxc://"));
        Look {
            banner_url: mxc(text(STABLE_BANNER_EVENT, "url"))
                .or_else(|| mxc(text(BANNER_EVENT, "url")))
                .or_else(|| mxc(text(LOOK_EVENT, "banner"))),
            accent_color: text(LOOK_EVENT, "accent_color").filter(|c| valid_color(c)),
            tag: self.get(LOOK_EVENT).and_then(|ours| ours.get("tag")).and_then(ServerTag::from_json),
            welcome_channel: text(LOOK_EVENT, "welcome_channel").filter(|id| RoomId::parse(id).is_ok()),
            default_notify: match text(LOOK_EVENT, "default_notifications").as_deref() {
                Some("all") => Some(NotifyLevel::All),
                Some("mentions") => Some(NotifyLevel::Mentions),
                _ => None,
            },
            tagline: text(LOOK_EVENT, "tagline").and_then(|t| short_text(&t, TAGLINE_MAX)),
            splash_url: mxc(text(LOOK_EVENT, "splash")),
            guide: self.get(LOOK_EVENT).and_then(|ours| ours.get("guide")).and_then(ServerGuide::from_json),
        }
    }
}

/// An event's content from the store, which has it with `/sync` but not
/// with sliding sync: that only brings the state types it asks for.
pub(crate) async fn stored_content(room: &Room, event_type: &str) -> Option<Content> {
    use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState;
    let raw = room.get_state_event(StateEventType::from(event_type), "").await.ok()??;
    let json = match raw {
        RawAnySyncOrStrippedState::Sync(raw) => raw.json().get().to_owned(),
        RawAnySyncOrStrippedState::Stripped(raw) => raw.json().get().to_owned(),
    };
    let mut event: serde_json::Value = serde_json::from_str(&json).ok()?;
    match event.get_mut("content")?.take() {
        serde_json::Value::Object(map) => Some(map),
        _ => None,
    }
}

/// An event's content from the homeserver; empty when there's none.
pub(crate) async fn fetched_content(client: &Client, room_id: &RoomId, event_type: &str) -> Result<Content> {
    use matrix_sdk::ruma::api::client::state::get_state_event_for_key;
    let request = get_state_event_for_key::v3::Request::new(room_id.to_owned(), event_type.into(), String::new());
    match client.send(request).await {
        Ok(response) => Ok(serde_json::from_str(response.event_or_content.get()).unwrap_or_default()),
        Err(e) if e.client_api_error_kind() == Some(&matrix_sdk::ruma::api::error::ErrorKind::NotFound) => {
            Ok(Content::new())
        }
        Err(e) => Err(e.into()),
    }
}

/// The look as the store has it; see [`LookCache`] for sliding sync.
pub async fn look(room: &Room) -> Look {
    let mut parts = LookParts::default();
    for event_type in LOOK_EVENTS {
        if let Some(content) = stored_content(room, event_type).await {
            parts.set(event_type, content);
        }
    }
    parts.look()
}

/// The look's events straight from the homeserver.
pub async fn fetch_look(client: &Client, room_id: &RoomId) -> Result<LookParts> {
    let (stable, unstable, ours) = futures_util::future::try_join3(
        fetched_content(client, room_id, STABLE_BANNER_EVENT),
        fetched_content(client, room_id, BANNER_EVENT),
        fetched_content(client, room_id, LOOK_EVENT),
    )
    .await?;
    let mut parts = LookParts::default();
    parts.set(STABLE_BANNER_EVENT, stable);
    parts.set(BANNER_EVENT, unstable);
    parts.set(LOOK_EVENT, ours);
    Ok(parts)
}

pub(crate) fn valid_color(c: &str) -> bool {
    c.len() == 7 && c.starts_with('#') && c[1..].chars().all(|ch| ch.is_ascii_hexdigit())
}

/// Servers' looks fetched from the homeserver, since sliding sync doesn't
/// bring their events; kept up to date by sync's events and our own changes.
#[derive(Default)]
pub struct LookCache {
    looks: std::sync::Mutex<std::collections::HashMap<String, LookParts>>,
}

impl LookCache {
    pub fn get(&self, room_id: &str) -> Option<Look> {
        self.looks.lock().unwrap().get(room_id).map(LookParts::look)
    }

    pub fn set(&self, room_id: &str, parts: LookParts) {
        self.looks.lock().unwrap().insert(room_id.to_owned(), parts);
    }

    /// Fetches the looks of `rooms` not asked about yet. A failure is
    /// asked about again next time.
    pub async fn fill(&self, client: &Client, rooms: &[String]) {
        let missing: Vec<&String> = {
            let looks = self.looks.lock().unwrap();
            rooms.iter().filter(|id| !looks.contains_key(*id)).collect()
        };
        let fetches = missing.into_iter().map(|id| async move {
            let room_id = matrix_sdk::ruma::OwnedRoomId::try_from(id.as_str()).ok()?;
            match fetch_look(client, &room_id).await {
                Ok(parts) => Some((id.clone(), parts)),
                Err(e) => {
                    tracing::debug!(%id, "couldn't fetch the server's look: {e}");
                    None
                }
            }
        });
        for (id, parts) in futures_util::future::join_all(fetches).await.into_iter().flatten() {
            self.set(&id, parts);
        }
    }

    /// Follows a banner or `com.miscord.server` event that sync brought,
    /// once the server's look is known.
    pub fn handle_event(&self, room_id: &RoomId, json: &str) {
        // Every event in every room comes here: most aren't parsed at all.
        if !LOOK_EVENTS.iter().any(|t| json.contains(t)) {
            return;
        }
        let Ok(event) = serde_json::from_str::<serde_json::Value>(json) else { return };
        let Some(event_type) = event.get("type").and_then(|t| t.as_str()) else { return };
        let Some(event_type) = LOOK_EVENTS.into_iter().find(|t| *t == event_type) else { return };
        if event.get("state_key").and_then(|k| k.as_str()) != Some("") {
            return;
        }
        let content = match event.get("content") {
            Some(serde_json::Value::Object(map)) => map.clone(),
            _ => Content::new(),
        };
        if let Some(parts) = self.looks.lock().unwrap().get_mut(room_id.as_str()) {
            parts.set(event_type, content);
        }
    }
}

/// A new banner from picture bytes, or none. It goes in MSC4221's event,
/// and any banner older Miscords left in ours is dropped. Returns the
/// look's events as they now are.
pub async fn set_banner(client: &Client, room: &Room, banner: Option<(Vec<u8>, String)>) -> Result<LookParts> {
    let mut content = Content::new();
    if let Some((data, filename)) = banner {
        let mime = mime_guess::from_path(&filename).first_or_octet_stream().essence_str().to_owned();
        let url = crate::media::upload_picture(client, data, &filename).await?;
        content.insert("url".into(), url.to_string().into());
        content.insert("info".into(), serde_json::json!({ "mimetype": mime }));
    }
    room.send_state_event_raw(BANNER_EVENT, "", serde_json::Value::Object(content)).await?;
    let mut parts = fetch_look(client, room.room_id()).await?;
    if let Some(mut ours) = parts.get(LOOK_EVENT).cloned()
        && ours.remove("banner").is_some()
    {
        room.send_state_event_raw(LOOK_EVENT, "", serde_json::Value::Object(ours.clone())).await?;
        parts.set(LOOK_EVENT, ours);
    }
    Ok(parts)
}

/// The server's accent colour as `#rrggbb`, or none, kept beside the rest
/// of our event. Returns the look's events as they now are.
pub async fn set_accent(room: &Room, color: Option<&str>) -> Result<LookParts> {
    let color = color.map(str::trim).filter(|c| !c.is_empty()).map(str::to_lowercase);
    if let Some(c) = &color
        && !valid_color(c)
    {
        return Err(Error::Invalid(format!("{c} isn't a #rrggbb colour")));
    }
    set_look_field(room, "accent_color", color.map(serde_json::Value::String)).await
}

/// One field of our event set, or taken out, keeping the rest. Returns the
/// look's events as they now are.
async fn set_look_field(room: &Room, key: &str, value: Option<serde_json::Value>) -> Result<LookParts> {
    let mut parts = fetch_look(&room.client(), room.room_id()).await?;
    let mut ours = parts.get(LOOK_EVENT).cloned().unwrap_or_default();
    match value {
        Some(value) => ours.insert(key.to_owned(), value),
        None => ours.remove(key),
    };
    room.send_state_event_raw(LOOK_EVENT, "", serde_json::Value::Object(ours.clone())).await?;
    parts.set(LOOK_EVENT, ours);
    Ok(parts)
}

/// The server's tag, or none, kept beside the rest of our event. Returns
/// the look's events as they now are.
pub async fn set_tag(room: &Room, tag: Option<&ServerTag>) -> Result<LookParts> {
    let tag = tag.map(ServerTag::checked).transpose()?;
    set_look_field(room, "tag", tag.map(|t| t.to_json())).await
}

/// The channel newcomers land in and are joined to, or none (they land in
/// the first). Returns the look's events as they now are.
pub async fn set_welcome_channel(room: &Room, channel: Option<&RoomId>) -> Result<LookParts> {
    set_look_field(room, "welcome_channel", channel.map(|c| c.as_str().into())).await
}

/// What the server's channels notify for, for members who haven't chosen:
/// every message or mentions only, or none (their account's default).
/// Returns the look's events as they now are.
pub async fn set_default_notify(room: &Room, level: Option<NotifyLevel>) -> Result<LookParts> {
    let level = match level {
        None => None,
        Some(NotifyLevel::All) => Some("all"),
        Some(NotifyLevel::Mentions) => Some("mentions"),
        Some(NotifyLevel::Mute) => return Err(Error::Invalid("a server can't be muted for everyone".into())),
    };
    set_look_field(room, "default_notifications", level.map(Into::into)).await
}

/// The line under the server's name on invites and its guide, or none.
/// Returns the look's events as they now are.
pub async fn set_tagline(room: &Room, tagline: Option<&str>) -> Result<LookParts> {
    let tagline = match tagline.map(str::trim).filter(|t| !t.is_empty()) {
        Some(t) => Some(
            short_text(t, TAGLINE_MAX)
                .ok_or_else(|| Error::Invalid(format!("a tagline can be {TAGLINE_MAX} characters at most")))?,
        ),
        None => None,
    };
    set_look_field(room, "tagline", tagline.map(Into::into)).await
}

/// The picture behind the server's invites and guide, from picture bytes,
/// or none. Returns the look's events as they now are.
pub async fn set_splash(client: &Client, room: &Room, splash: Option<(Vec<u8>, String)>) -> Result<LookParts> {
    let url = match splash {
        Some((data, filename)) => Some(crate::media::upload_picture(client, data, &filename).await?.to_string()),
        None => None,
    };
    set_look_field(room, "splash", url.map(Into::into)).await
}

/// The server's guide, or none (an empty one is none). Returns the look's
/// events as they now are.
pub async fn set_guide(room: &Room, guide: Option<&ServerGuide>) -> Result<LookParts> {
    let guide = guide.map(ServerGuide::checked).transpose()?.filter(|g| !g.is_empty());
    set_look_field(room, "guide", guide.map(|g| g.to_json())).await
}

/// What a server's or channel's settings page shows, and what we may change.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct RoomSettings {
    /// The name it was given; `None` when it has none of its own.
    pub name: Option<String>,
    pub topic: Option<String>,
    pub avatar_url: Option<String>,
    /// Anyone may join it, not just people invited (or a server's members).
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
    pub can_ban: bool,
    /// Private channels and categories: the roles whose members may join.
    pub roles: Vec<String>,
    /// Servers only: Miscord's banner, accent colour and tag.
    pub banner_url: Option<String>,
    pub accent_color: Option<String>,
    pub tag: Option<ServerTag>,
    pub can_change_look: bool,
    /// Links are previewed here unless people choose otherwise
    /// (`org.matrix.room.preview_urls`).
    pub link_previews: bool,
    pub can_change_link_previews: bool,
    /// Whether we can set the channel's background for everyone
    /// ([`crate::backgrounds`]).
    pub can_change_background: bool,
    /// Its address, like `#haven:example.org` (`m.room.canonical_alias`).
    pub address: Option<String>,
    pub can_change_address: bool,
    /// Channels: seconds between each person's messages, 0 for none.
    pub slow_mode: u32,
    pub can_change_slow_mode: bool,
    /// Voice channels: how good their calls are (see
    /// [`crate::call_quality`]), changed by whoever may change slow mode.
    /// Servers: the most their voice channels may be set to, changed by
    /// whoever may change the look.
    pub quality: crate::call_quality::Quality,
    /// Servers only: see [`Look`].
    pub welcome_channel: Option<String>,
    pub default_notify: Option<NotifyLevel>,
    pub tagline: Option<String>,
    pub splash_url: Option<String>,
    pub guide: Option<ServerGuide>,
    /// We're an owner (power level 100, or a creator), who may delete it
    /// and hand it on.
    pub owner: bool,
    /// We created it in a room version that keeps creators above everyone
    /// (12 and later), so we can't step down.
    pub creator: bool,
}

pub async fn settings(room: &Room) -> Result<RoomSettings> {
    let levels = room.power_levels().await.ok();
    let me = room.own_user_id();
    let can = |event: StateEventType| levels.as_ref().is_some_and(|l| l.user_can_send_state(me, event));
    let look = if room.is_space() { fetch_look(&room.client(), room.room_id()).await?.look() } else { Look::default() };
    Ok(RoomSettings {
        name: room.name(),
        topic: room.topic(),
        avatar_url: room.avatar_url().map(|u| u.to_string()),
        open: !encrypts_channels(room),
        knock: matches!(room.join_rule(), Some(JoinRule::Knock | JoinRule::KnockRestricted(_))),
        encrypted: room.latest_encryption_state().await?.is_encrypted(),
        listed: listed(room).await,
        can_rename: can(StateEventType::RoomName),
        can_change_topic: can(StateEventType::RoomTopic),
        can_change_avatar: can(StateEventType::RoomAvatar),
        can_change_access: can(StateEventType::RoomJoinRules),
        private: false,
        can_invite: levels.as_ref().is_some_and(|l| l.user_can_invite(me)),
        can_ban: levels.as_ref().is_some_and(|l| l.user_can_ban(me)),
        roles: Vec::new(),
        banner_url: look.banner_url,
        accent_color: look.accent_color,
        tag: look.tag,
        can_change_look: can(StateEventType::from(LOOK_EVENT)) && can(StateEventType::from(BANNER_EVENT)),
        link_previews: !crate::link_preview::room_disabled(room).await,
        can_change_link_previews: can(StateEventType::from("org.matrix.room.preview_urls")),
        can_change_background: can(StateEventType::from(crate::backgrounds::EVENT)),
        address: room.canonical_alias().map(|a| a.to_string()),
        can_change_address: can(StateEventType::RoomCanonicalAlias),
        slow_mode: slow_mode(room).await,
        can_change_slow_mode: can(StateEventType::from(CHANNEL_EVENT)),
        quality: match room.is_space() {
            true => crate::call_quality::ceiling(room).await,
            false => crate::call_quality::channel(room).await,
        },
        welcome_channel: look.welcome_channel,
        default_notify: look.default_notify,
        tagline: look.tagline,
        splash_url: look.splash_url,
        guide: look.guide,
        owner: crate::ownership::is_owner(room).await,
        creator: levels.as_ref().is_some_and(|l| l.for_user(me) == UserPowerLevel::Infinite),
    })
}

/// Miscord's settings for a channel: `{"slow_mode": 30}`.
pub const CHANNEL_EVENT: &str = "com.miscord.channel";

/// Longest slow mode, as Discord's: six hours.
pub const SLOW_MODE_MAX: u32 = 6 * 60 * 60;

/// A channel's slow mode in seconds, 0 for none. Matrix can't enforce it:
/// Miscord holds back its own members' messages.
pub async fn slow_mode(room: &Room) -> u32 {
    let content = match stored_content(room, CHANNEL_EVENT).await {
        Some(c) => c,
        None => fetched_content(&room.client(), room.room_id(), CHANNEL_EVENT).await.unwrap_or_default(),
    };
    content.get("slow_mode").and_then(|s| s.as_u64()).map_or(0, |s| s.min(u64::from(SLOW_MODE_MAX)) as u32)
}

/// Sets a channel's slow mode, keeping the rest of its settings.
pub async fn set_slow_mode(room: &Room, seconds: u32) -> Result<()> {
    if seconds > SLOW_MODE_MAX {
        return Err(Error::Invalid(format!("slow mode is at most {SLOW_MODE_MAX} seconds")));
    }
    let mut content = fetched_content(&room.client(), room.room_id(), CHANNEL_EVENT).await?;
    match seconds {
        0 => content.remove("slow_mode"),
        s => content.insert("slow_mode".into(), s.into()),
    };
    room.send_state_event_raw(CHANNEL_EVENT, "", serde_json::Value::Object(content)).await?;
    Ok(())
}

/// What we may post in a channel: whether at all, and how long to wait
/// between messages.
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct Posting {
    pub can_post: bool,
    /// Seconds between messages; 0 for none.
    pub slow_mode: u32,
    /// Moderators aren't slowed down, as on Discord.
    pub exempt: bool,
    /// Timed out until then (ms since the epoch), so we can't post.
    pub timed_out_until: Option<u64>,
    /// We may join its call: a role with Connect, as Discord's.
    pub can_connect: bool,
    /// The server's join gate, which keeps us from posting until we've
    /// agreed to its rules (and waited); see [`crate::automod`].
    pub join_gate: Option<crate::automod::GateStatus>,
    /// Held back as a newcomer while the server's locked down: until then
    /// (ms since the epoch), or `u64::MAX` until it's lifted; see
    /// [`crate::lockdown`].
    pub held_until: Option<u64>,
}

pub async fn posting(room: &Room) -> Posting {
    let me = room.own_user_id();
    let Ok(levels) = room.power_levels().await else {
        return Posting { can_post: true, can_connect: true, ..Posting::default() };
    };
    Posting {
        can_connect: !matches!(crate::calls::connect(room, &levels, me), crate::calls::Connect::Denied),
        can_post: levels.user_can_send_message(me, matrix_sdk::ruma::events::MessageLikeEventType::RoomMessage),
        slow_mode: slow_mode(room).await,
        exempt: levels.user_can_redact_event_of_other(me)
            || levels.user_can_send_state(me, StateEventType::from(CHANNEL_EVENT)),
        timed_out_until: None,
        join_gate: None,
        held_until: None,
    }
}

/// The part of an address before the server: letters, digits, `.`, `_`
/// and `-`, as people type them into a link.
pub fn address_name(name: &str) -> Option<String> {
    let name = name.trim().trim_start_matches('#').to_lowercase();
    (!name.is_empty()
        && name.len() <= 64
        && name.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '-')))
    .then_some(name)
}

/// Gives the room an address on our homeserver, `#name:server`, or with
/// `None` takes its address away. The old one leaves the homeserver's
/// directory where we may take it out, freeing the name, as Discord's
/// vanity links do. The new address, if any.
pub async fn set_address(room: &Room, name: Option<&str>) -> Result<Option<String>> {
    use matrix_sdk::ruma::{OwnedRoomAliasId, RoomAliasId};
    let client = room.client();
    let old = room.canonical_alias();
    let new = match name {
        Some(name) => {
            let local = address_name(name).ok_or_else(|| {
                Error::Invalid("an address is up to 64 letters, digits, dots, dashes and underscores".into())
            })?;
            let server = room.own_user_id().server_name();
            Some(OwnedRoomAliasId::try_from(format!("#{local}:{server}"))?)
        }
        None => None,
    };
    if new == old {
        return Ok(new.map(|a| a.to_string()));
    }
    if let Some(alias) = &new {
        match client.resolve_room_alias(alias).await {
            Ok(found) if found.room_id == room.room_id() => {}
            Ok(_) => return Err(Error::Invalid(format!("{alias} is taken"))),
            Err(_) => client.create_room_alias(alias, room.room_id()).await?,
        }
    }
    let alt: Vec<OwnedRoomAliasId> =
        room.alt_aliases().into_iter().filter(|a| Some(a) != new.as_ref() && Some(a) != old.as_ref()).collect();
    room.privacy_settings().update_canonical_alias(new.clone(), alt).await?;
    if let Some(old) = old.filter(|a| a.server_name() == room.own_user_id().server_name()) {
        let old: &RoomAliasId = &old;
        if let Err(e) = client.remove_room_alias(old).await {
            tracing::info!("couldn't take {old} out of the directory: {e}");
        }
    }
    Ok(new.map(|a| a.to_string()))
}

/// Whether the room is in its homeserver's directory; false when the
/// homeserver won't say.
pub(crate) async fn listed(room: &Room) -> bool {
    use matrix_sdk::ruma::api::client::directory::get_room_visibility;
    use matrix_sdk::ruma::api::client::room::Visibility;
    let request = get_room_visibility::v3::Request::new(room.room_id().to_owned());
    room.client().send(request).await.is_ok_and(|r| r.visibility == Visibility::Public)
}

/// Lists the room in its homeserver's directory, or takes it out.
pub async fn set_listed(room: &Room, listed: bool) -> Result<()> {
    use matrix_sdk::ruma::api::client::directory::set_room_visibility;
    use matrix_sdk::ruma::api::client::room::Visibility;
    let visibility = if listed { Visibility::Public } else { Visibility::Private };
    room.client().send(set_room_visibility::v3::Request::new(room.room_id().to_owned(), visibility)).await?;
    Ok(())
}

/// A new icon from picture bytes, or none.
pub async fn set_icon(client: &Client, room: &Room, icon: Option<(Vec<u8>, String)>) -> Result<()> {
    match icon {
        Some((data, filename)) => {
            let url = crate::media::upload_picture(client, data, &filename).await?;
            room.set_avatar_url(&url, None).await?;
        }
        None => {
            room.remove_avatar().await?;
        }
    }
    Ok(())
}

/// Someone asking to join a room or server.
#[derive(Clone, Debug, PartialEq)]
pub struct JoinRequest {
    pub user_id: String,
    pub name: Option<String>,
    pub avatar_url: Option<String>,
    /// What they said when asking.
    pub reason: Option<String>,
}

/// Who's asking to join `room`, oldest first as the server gave them.
pub async fn join_requests(room: &Room) -> Result<Vec<JoinRequest>> {
    Ok(room
        .members(RoomMemberships::KNOCK)
        .await?
        .into_iter()
        .map(|m| JoinRequest {
            user_id: m.user_id().to_string(),
            name: m.display_name().map(str::to_owned),
            avatar_url: m.avatar_url().map(|u| u.to_string()),
            reason: m.event().reason().map(str::to_owned),
        })
        .collect())
}

/// Lets someone who asked to join in (an invite, which a knock turns into
/// a join), or turns them away.
pub async fn answer_join_request(room: &Room, user: &UserId, accept: bool) -> Result<()> {
    if accept {
        room.invite_user_by_id(user).await?;
    } else {
        room.kick_user(user, None).await?;
    }
    Ok(())
}

/// Opens a server to anyone with its link, or closes it to invitees only.
/// Its channels stay as they were made: encrypted or not.
pub async fn set_access(room: &Room, access: Access) -> Result<()> {
    let rule = match access {
        Access::Invite => JoinRule::Invite,
        Access::Link => JoinRule::Public,
        Access::Knock => JoinRule::Knock,
    };
    room.send_state_event(RoomJoinRulesEventContent::new(rule)).await?;
    Ok(())
}

/// A server's address as people paste it: `#alias:server`, a room ID, or
/// a `matrix.to` or `matrix:` link, with the servers to join through.
pub fn parse_address(input: &str) -> Result<(OwnedRoomOrAliasId, Vec<OwnedServerName>)> {
    let input = input.trim();
    let link = if input.starts_with("https://matrix.to/") {
        MatrixToUri::parse(input).map(|uri| (uri.id().clone(), uri.via().to_vec())).ok()
    } else if input.starts_with("matrix:") {
        MatrixUri::parse(input).map(|uri| (uri.id().clone(), uri.via().to_vec())).ok()
    } else {
        None
    };
    match link {
        Some((MatrixId::Room(id), via)) => Ok((id.into(), via)),
        Some((MatrixId::RoomAlias(alias), via)) => Ok((alias.into(), via)),
        Some((MatrixId::Event(room, _), via)) => Ok((room, via)),
        _ => Ok((OwnedRoomOrAliasId::try_from(input)?, Vec::new())),
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn a_channel_link_is_its_servers_with_the_channel() {
        assert_eq!(
            super::channel_link("https://matrix.to/#/!srv:hs.org?via=hs.org", "!chan:hs.org"),
            "https://matrix.to/#/!srv:hs.org?via=hs.org&com.miscord.channel=%21chan%3Ahs.org"
        );
        assert_eq!(
            super::channel_link("https://matrix.to/#/%23arcade:hs.org", "!c"),
            "https://matrix.to/#/%23arcade:hs.org?com.miscord.channel=%21c"
        );
    }

    #[test]
    fn banners_come_from_the_proposal_then_older_miscords() {
        let content = |v: serde_json::Value| v.as_object().unwrap().clone();
        let mut parts = LookParts::default();
        parts.set(LOOK_EVENT, content(serde_json::json!({ "banner": "mxc://x/old", "accent_color": "#abcdef" })));
        assert_eq!(parts.look().banner_url.as_deref(), Some("mxc://x/old"));
        parts.set(BANNER_EVENT, content(serde_json::json!({ "url": "mxc://x/unstable" })));
        assert_eq!(parts.look().banner_url.as_deref(), Some("mxc://x/unstable"));
        parts.set(STABLE_BANNER_EVENT, content(serde_json::json!({ "url": "mxc://x/stable" })));
        assert_eq!(parts.look().banner_url.as_deref(), Some("mxc://x/stable"));
        assert_eq!(parts.look().accent_color.as_deref(), Some("#abcdef"));
        // A banner that isn't an mxc:// picture doesn't count.
        parts.set(STABLE_BANNER_EVENT, content(serde_json::json!({ "url": "https://x/no" })));
        assert_eq!(parts.look().banner_url.as_deref(), Some("mxc://x/unstable"));
    }

    use super::*;

    #[test]
    fn guides_keep_what_fits() {
        let content = |v: serde_json::Value| v.as_object().unwrap().clone();
        let mut parts = LookParts::default();
        parts.set(
            LOOK_EVENT,
            content(json!({
                "tagline": "  A place for nerds  ",
                "splash": "https://not/mxc",
                "guide": {
                    "welcome": "Hi!",
                    "rules": ["Be kind", "", 7, "x".repeat(GUIDE_RULE_MAX + 1)],
                    "channels": [{ "room_id": "!a:x", "note": "Say hi" }, { "room_id": "nope" }],
                },
            })),
        );
        let look = parts.look();
        assert_eq!(look.tagline.as_deref(), Some("A place for nerds"));
        assert_eq!(look.splash_url, None);
        let guide = look.guide.unwrap();
        assert_eq!(guide.welcome.as_deref(), Some("Hi!"));
        assert_eq!(guide.rules, ["Be kind"]);
        assert_eq!(guide.channels, [GuideChannel { room_id: "!a:x".into(), note: Some("Say hi".into()) }]);
        assert_eq!(ServerGuide::from_json(&guide.to_json()), Some(guide));

        // Nothing in it is no guide.
        parts.set(LOOK_EVENT, content(json!({ "guide": { "rules": [" "] } })));
        assert_eq!(parts.look().guide, None);
    }

    #[test]
    fn guides_are_checked_before_saving() {
        let guide = ServerGuide {
            welcome: Some("  ".into()),
            rules: vec![" Be kind ".into(), "".into()],
            channels: vec![
                GuideChannel { room_id: "!a:x".into(), note: Some(" ".into()) },
                GuideChannel { room_id: "!a:x".into(), note: None },
            ],
        };
        let checked = guide.checked().unwrap();
        assert_eq!(checked.welcome, None);
        assert_eq!(checked.rules, ["Be kind"]);
        assert_eq!(checked.channels, [GuideChannel { room_id: "!a:x".into(), note: None }]);
        let long = ServerGuide { rules: vec!["x".repeat(GUIDE_RULE_MAX + 1)], ..Default::default() };
        assert!(long.checked().is_err());
        let bad = ServerGuide { channels: vec![GuideChannel { room_id: "x".into(), note: None }], ..Default::default() };
        assert!(bad.checked().is_err());
    }

    #[test]
    fn tags_are_short_and_tidy() {
        let content = |v: serde_json::Value| v.as_object().unwrap().clone();
        let mut parts = LookParts::default();
        parts.set(
            LOOK_EVENT,
            content(json!({ "tag": { "text": " NËRD ", "badge": "leaf", "colors": ["#AABBCC", "#112233"] } })),
        );
        let tag = parts.look().tag.unwrap();
        assert_eq!(tag.text, "NËRD");
        assert_eq!(tag.badge.as_deref(), Some("leaf"));
        assert_eq!(tag.colors, ["#aabbcc", "#112233"]);
        assert_eq!(ServerTag::from_json(&tag.to_json()), Some(tag));

        // A bad badge or colours just go; bad text means no tag.
        let tag = ServerTag::from_json(&json!({ "text": "ok", "badge": "../x", "colors": ["#abcdef"] })).unwrap();
        assert_eq!((tag.badge, tag.colors.len()), (None, 0));
        for text in ["", "TOOLONG", "a b", "x!", "💀"] {
            assert_eq!(ServerTag::from_json(&json!({ "text": text })), None, "{text:?}");
        }

        let typed = ServerTag { text: "Hi".into(), badge: Some(" star ".into()), colors: vec!["#FF0000".into(), "#00ff00".into()] };
        assert_eq!(typed.checked().unwrap().colors, ["#ff0000", "#00ff00"]);
        assert!(ServerTag { text: "HELLO".into(), ..typed.clone() }.checked().is_err());
        assert!(ServerTag { colors: vec!["red".into(), "blue".into()], ..typed }.checked().is_err());
    }

    #[test]
    fn addresses_come_as_aliases_ids_and_links() {
        let (id, via) = parse_address(" #hq:example.org ").unwrap();
        assert_eq!((id.as_str(), via.len()), ("#hq:example.org", 0));
        let (id, via) = parse_address("https://matrix.to/#/!abc:example.org?via=example.org&via=other.net").unwrap();
        assert_eq!(id.as_str(), "!abc:example.org");
        assert_eq!(via, ["example.org", "other.net"]);
        let (id, _) = parse_address("https://matrix.to/#/%23hq:example.org").unwrap();
        assert_eq!(id.as_str(), "#hq:example.org");
        let (id, via) = parse_address("matrix:roomid/abc:example.org?via=example.org").unwrap();
        assert_eq!((id.as_str(), via.len()), ("!abc:example.org", 1));
        assert!(parse_address("not an address").is_err());
    }

    #[test]
    fn starter_has_a_text_and_a_voice_channel() {
        assert_eq!(starter_channels(), 2);
    }
}
