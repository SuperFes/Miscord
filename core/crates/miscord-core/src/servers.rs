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
use matrix_sdk::ruma::{MatrixToUri, MatrixUri, OwnedRoomId, OwnedRoomOrAliasId, OwnedServerName, RoomId, UserId};
use matrix_sdk::{Client, Room};
use serde::{Deserialize, Serialize};
use serde_json::json;

use crate::session::{Error, Result};

/// The room type of a new voice channel: an MSC3417 call room.
const VOICE_ROOM_TYPE: &str = "org.matrix.msc3417.call";

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum ChannelKind {
    Text,
    Voice,
}

/// Who can join a new server.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Access {
    /// Only people invited; its channels are encrypted.
    Invite,
    /// Anyone with its link or address.
    Link,
}

/// Discord's starter layout: a category of text channels and one of voice.
const STARTER: &[(&str, &[(&str, ChannelKind)])] = &[
    ("Text Channels", &[("general", ChannelKind::Text)]),
    ("Voice Channels", &[("General", ChannelKind::Voice)]),
];

/// How many channels a new server starts with.
pub fn starter_channels() -> usize {
    STARTER.iter().map(|(_, channels)| channels.len()).sum()
}

/// A Discord channel name: lower case, with dashes for spaces. Voice
/// channel names are left as they are, as Discord does.
pub fn channel_name(name: &str, kind: ChannelKind) -> String {
    let name = name.trim();
    match kind {
        ChannelKind::Voice => name.to_owned(),
        ChannelKind::Text => {
            let mut out = String::new();
            for word in name.split_whitespace() {
                if !out.is_empty() {
                    out.push('-');
                }
                out.extend(word.chars().flat_map(char::to_lowercase));
            }
            out
        }
    }
}

fn own_server(client: &Client) -> Result<OwnedServerName> {
    Ok(client.user_id().ok_or(Error::NotLoggedIn)?.server_name().to_owned())
}

/// Rooms in a space, and the space itself, only take messages and changes
/// from admins: members chat in channels.
fn admin_only_events<T>() -> Result<Raw<T>> {
    Ok(Raw::new(&json!({ "events_default": 100 }))?.cast_unchecked())
}

/// Creates a server, with the starter layout when `starter` is set.
/// Returns its space ID.
pub async fn create_server(
    client: &Client,
    name: &str,
    icon: Option<(Vec<u8>, String)>,
    access: Access,
    starter: bool,
) -> Result<OwnedRoomId> {
    let mut request = CreateRoom::new();
    request.name = Some(name.trim().to_owned());
    let mut creation = CreationContent::new();
    creation.room_type = Some(RoomType::Space);
    request.creation_content = Some(Raw::new(&creation)?);
    request.preset = Some(match access {
        Access::Invite => RoomPreset::PrivateChat,
        Access::Link => RoomPreset::PublicChat,
    });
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
    if starter {
        for (category, channels) in STARTER {
            let category = create_category(client, space.room_id(), category).await?;
            for (channel, kind) in *channels {
                create_channel(
                    client,
                    space.room_id(),
                    &category,
                    channel,
                    *kind,
                    access == Access::Invite,
                )
                .await?;
            }
        }
    }
    Ok(space.room_id().to_owned())
}

/// A new channel in `parent`: the server itself, or one of its categories.
pub async fn create_channel(
    client: &Client,
    server: &RoomId,
    parent: &Room,
    name: &str,
    kind: ChannelKind,
    encrypted: bool,
) -> Result<Room> {
    let mut request = child_request(client, server, parent.room_id())?;
    request.name = Some(channel_name(name, kind));
    if kind == ChannelKind::Voice {
        let mut creation = CreationContent::new();
        creation.room_type = Some(RoomType::from(VOICE_ROOM_TYPE));
        request.creation_content = Some(Raw::new(&creation)?);
    }
    if encrypted {
        request.initial_state.push(
            InitialStateEvent::with_empty_state_key(RoomEncryptionEventContent::with_recommended_defaults())
                .to_raw_any(),
        );
    }
    add_child(client, parent, client.create_room(request).await?).await
}

/// A new category in `server`.
pub async fn create_category(client: &Client, server: &RoomId, name: &str) -> Result<Room> {
    let parent = client
        .get_room(server)
        .ok_or_else(|| Error::UnknownRoom(server.to_string()))?;
    let mut request = child_request(client, server, server)?;
    request.name = Some(name.trim().to_owned());
    let mut creation = CreationContent::new();
    creation.room_type = Some(RoomType::Space);
    request.creation_content = Some(Raw::new(&creation)?);
    request.power_level_content_override = Some(admin_only_events()?);
    add_child(client, &parent, client.create_room(request).await?).await
}

/// A room any member of `server` may join, naming `parent` as its home.
fn child_request(client: &Client, server: &RoomId, parent: &RoomId) -> Result<CreateRoom> {
    let via = vec![own_server(client)?];
    let mut request = CreateRoom::new();
    request.preset = Some(RoomPreset::PrivateChat);
    let allow = vec![AllowRule::room_membership(server.to_owned())];
    request.initial_state = vec![
        InitialStateEvent::with_empty_state_key(RoomJoinRulesEventContent::new(JoinRule::Restricted(Restricted::new(
            allow,
        ))))
        .to_raw_any(),
        InitialStateEvent::new(parent.to_owned(), canonical_parent(via)).to_raw_any(),
    ];
    Ok(request)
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
    link(to, channel, via.clone()).await?;
    unlink(from, channel).await?;
    if let Some(room) = client.get_room(channel)
        && can_send(&room, room.own_user_id(), StateEventType::SpaceParent).await
    {
        room.send_state_event_for_key(&to.room_id().to_owned(), canonical_parent(via))
            .await?;
    }
    Ok(())
}

/// New channels are encrypted unless anyone may join the server.
pub fn encrypts_channels(server: &Room) -> bool {
    !matches!(server.join_rule(), Some(JoinRule::Public))
}

/// A link that lets anyone join the server, when it's open to anyone.
pub async fn invite_link(server: &Room) -> Result<Option<String>> {
    if encrypts_channels(server) {
        return Ok(None);
    }
    Ok(Some(server.matrix_to_permalink().await?.to_string()))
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
    pub encrypted: bool,
    /// Listed in the homeserver's directory, so Discover shows it.
    pub listed: bool,
    pub can_rename: bool,
    pub can_change_topic: bool,
    pub can_change_avatar: bool,
    pub can_change_access: bool,
}

pub async fn settings(room: &Room) -> Result<RoomSettings> {
    let levels = room.power_levels().await.ok();
    let me = room.own_user_id();
    let can = |event: StateEventType| levels.as_ref().is_some_and(|l| l.user_can_send_state(me, event));
    Ok(RoomSettings {
        name: room.name(),
        topic: room.topic(),
        avatar_url: room.avatar_url().map(|u| u.to_string()),
        open: !encrypts_channels(room),
        encrypted: room.latest_encryption_state().await?.is_encrypted(),
        listed: listed(room).await,
        can_rename: can(StateEventType::RoomName),
        can_change_topic: can(StateEventType::RoomTopic),
        can_change_avatar: can(StateEventType::RoomAvatar),
        can_change_access: can(StateEventType::RoomJoinRules),
    })
}

/// Whether the room is in its homeserver's directory; false when the
/// homeserver won't say.
async fn listed(room: &Room) -> bool {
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

/// Opens a server to anyone with its link, or closes it to invitees only.
/// Its channels stay as they were made: encrypted or not.
pub async fn set_access(room: &Room, access: Access) -> Result<()> {
    let rule = match access {
        Access::Invite => JoinRule::Invite,
        Access::Link => JoinRule::Public,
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
    use super::*;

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
    fn text_channel_names_are_lowercase_and_dashed() {
        assert_eq!(channel_name("  Off Topic  chat ", ChannelKind::Text), "off-topic-chat");
        assert_eq!(channel_name("Ünïcode Ok", ChannelKind::Text), "ünïcode-ok");
        assert_eq!(channel_name(" Hang Out ", ChannelKind::Voice), "Hang Out");
    }

    #[test]
    fn starter_has_a_text_and_a_voice_channel() {
        assert_eq!(starter_channels(), 2);
    }
}
