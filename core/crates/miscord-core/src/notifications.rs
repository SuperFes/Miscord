//! Notification levels, read markers, and the messages worth a notification.
//!
//! Which events notify is decided by the account's push rules, evaluated by
//! matrix-sdk on each sync (after decryption, so mentions in encrypted rooms
//! count). This module turns those events into something to show.

use std::time::Duration;

use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedTimelineEvent;
use matrix_sdk::notification_settings::{IsEncrypted, IsOneToOne, NotificationSettings, RoomNotificationMode};
use tracing::{debug, warn};
use matrix_sdk::ruma::OwnedEventId;
use matrix_sdk::ruma::api::client::receipt::create_receipt::v3::ReceiptType;
use matrix_sdk::ruma::events::receipt::ReceiptThread;
use matrix_sdk::ruma::events::room::member::MembershipState;
use matrix_sdk::ruma::events::room::message::MessageType;
use matrix_sdk::ruma::events::{
    AnyMessageLikeEventContent, AnyStrippedStateEvent, AnySyncMessageLikeEvent, AnySyncTimelineEvent,
    SyncMessageLikeEvent,
};
use matrix_sdk::sync::Notification;
use matrix_sdk::{Client, Room};
use miscord_model::spaces::NotifyLevel;
use matrix_sdk::ruma::events::room::message::Relation;
use matrix_sdk::ruma::serde::Raw;
use serde::{Deserialize, Serialize};

use crate::session::{Error, Result};

/// Longest body we hand to the system; notification popups cut it anyway.
const MAX_BODY_CHARS: usize = 400;

/// A message (or invite) that should notify.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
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
    /// A mention or keyword, not just any message.
    pub highlight: bool,
    pub invite: bool,
    /// Milliseconds since the epoch.
    pub timestamp: u64,
    /// The thread's root, for a reply in a thread.
    #[serde(default)]
    pub thread_root: Option<String>,
    /// The server (top-level space) the room is a channel of, if any.
    #[serde(default)]
    pub server_name: Option<String>,
    /// The conversation's picture, for its notification: the server's icon
    /// for a channel, the room's own outside a server, none for a DM (its
    /// sender is the picture).
    #[serde(default)]
    pub conversation_avatar: Option<String>,
    /// Sent silently ([`crate::compose::SILENT`]): not to be notified of.
    #[serde(default)]
    pub silent: bool,
    /// How often its conversation alerts; see [`crate::cadence`].
    #[serde(default)]
    pub cadence: crate::cadence::Cadence,
    /// We posted there in the few minutes before it: we're in the
    /// conversation, so it needn't pop up.
    #[serde(default)]
    pub talking: bool,
    /// Found by a background check: how long ago our account was active
    /// on another device, 0 for now; none where it isn't known.
    #[serde(default)]
    pub active_elsewhere_ms: Option<u64>,
    /// From a VIP, or in a VIP conversation ([`crate::vip`]): it gets
    /// through quiet hours, pause and the conversation's cadence.
    #[serde(default)]
    pub vip: bool,
    /// Someone asking to join a room or server we can let them into
    /// (a knock): the room is where to answer it.
    #[serde(default)]
    pub join_request: bool,
}

/// How long after posting somewhere replies there stay quiet.
const TALKING_MS: u64 = 5 * 60 * 1000;

/// Whether we posted in `room` within [`TALKING_MS`] before `at`, from the
/// messages it has in memory.
async fn posted_lately(room: &Room, at: u64) -> bool {
    let client = room.client();
    let Some(me) = client.user_id().map(ToOwned::to_owned) else { return false };
    let Some(cache) = client.event_cache() else { return false };
    let Ok((events, _drop)) = cache.room(room.room_id()).await else { return false };
    events
        .rfind_map_event_in_memory_by(|event| {
            let raw = event.raw();
            let ts: u64 = raw.get_field("origin_server_ts").ok()??;
            if ts > at {
                return None;
            }
            if at - ts > TALKING_MS {
                // Older than that, and so is all before it.
                return Some(false);
            }
            let sender: String = raw.get_field("sender").ok()??;
            let kind: String = raw.get_field("type").ok()??;
            (sender == me.as_str() && matches!(kind.as_str(), "m.room.message" | "m.room.encrypted" | "m.sticker"))
                .then_some(true)
        })
        .await
        .ok()
        .flatten()
        .unwrap_or(false)
}

fn level(mode: RoomNotificationMode) -> NotifyLevel {
    match mode {
        RoomNotificationMode::AllMessages => NotifyLevel::All,
        RoomNotificationMode::MentionsAndKeywordsOnly => NotifyLevel::Mentions,
        RoomNotificationMode::Mute => NotifyLevel::Mute,
    }
}

fn mode(level: NotifyLevel) -> RoomNotificationMode {
    match level {
        NotifyLevel::All => RoomNotificationMode::AllMessages,
        NotifyLevel::Mentions => RoomNotificationMode::MentionsAndKeywordsOnly,
        NotifyLevel::Mute => RoomNotificationMode::Mute,
    }
}

async fn default_mode(settings: &NotificationSettings, room: &Room) -> RoomNotificationMode {
    let encrypted = room.encryption_state().is_encrypted();
    let one_to_one = room.active_members_count() == 2;
    settings
        .get_default_room_notification_mode(encrypted.into(), one_to_one.into())
        .await
}

/// The room's level: its own rule if it has one, else the account default
/// for rooms like it.
pub async fn room_level(settings: &NotificationSettings, room: &Room) -> NotifyLevel {
    let mode = match settings.get_user_defined_room_notification_mode(room.room_id()).await {
        Some(mode) => mode,
        None => default_mode(settings, room).await,
    };
    level(mode)
}

/// Set a room's level. Choosing the account default removes the room's own
/// rule, so later changes to the default apply to it again, unless
/// `keep_rule`: a channel unmuted in a muted server keeps saying so.
pub async fn set_room_level(
    settings: &NotificationSettings,
    room: &Room,
    new: NotifyLevel,
    keep_rule: bool,
) -> Result<()> {
    let mut changes = settings.subscribe_to_changes();
    let apply = async || {
        if !keep_rule && mode(new) == default_mode(settings, room).await {
            settings.delete_user_defined_room_rules(room.room_id()).await
        } else {
            settings.set_room_notification_mode(room.room_id(), mode(new)).await
        }
    };
    let mut result = apply().await;
    // A rule taken away a moment ago (a VIP's) that the SDK hasn't heard
    // of yet: once it has, again.
    if matches!(result, Err(matrix_sdk::NotificationSettingsError::UnableToRemovePushRule)) {
        let _ = tokio::time::timeout(std::time::Duration::from_secs(5), changes.recv()).await;
        result = apply().await;
    }
    result.map_err(|e| Error::Notifications(e.to_string()))?;
    // The SDK takes a VIP room's rule as one of the room's own and may take
    // it away; and a room's new rule goes above the VIPs'. They go back,
    // on top.
    crate::vip::raise(&room.client()).await;
    Ok(())
}

/// Levels chosen for whole servers, kept so channels joined later follow
/// them (push rules are per room).
const SERVER_LEVELS: &str = "com.miscord.server_notify";

/// `{"levels": {"!space": "mute"}}`: `all`, `mentions` or `mute`.
#[derive(Default, Serialize, Deserialize)]
struct ServerLevels {
    #[serde(default)]
    levels: std::collections::BTreeMap<String, String>,
}

fn level_name(level: NotifyLevel) -> &'static str {
    match level {
        NotifyLevel::All => "all",
        NotifyLevel::Mentions => "mentions",
        NotifyLevel::Mute => "mute",
    }
}

async fn stored_server_levels(client: &Client) -> std::collections::BTreeMap<String, String> {
    let raw = client
        .account()
        .account_data_raw(matrix_sdk::ruma::events::GlobalAccountDataEventType::from(SERVER_LEVELS))
        .await;
    match raw {
        Ok(Some(raw)) => serde_json::from_str::<ServerLevels>(raw.json().get()).unwrap_or_default().levels,
        _ => Default::default(),
    }
}

/// Server ID to the level chosen for it.
pub async fn server_levels(client: &Client) -> std::collections::BTreeMap<String, NotifyLevel> {
    let named = |name: &str| {
        [NotifyLevel::All, NotifyLevel::Mentions, NotifyLevel::Mute].into_iter().find(|l| level_name(*l) == name)
    };
    stored_server_levels(client)
        .await
        .into_iter()
        .filter_map(|(id, name)| Some((id, named(&name)?)))
        .collect()
}

pub async fn set_server_level(client: &Client, space_id: &str, level: NotifyLevel) -> Result<()> {
    let mut levels = stored_server_levels(client).await;
    levels.insert(space_id.to_owned(), level_name(level).to_owned());
    let raw = Raw::new(&ServerLevels { levels })?.cast_unchecked();
    client
        .account()
        .set_account_data_raw(matrix_sdk::ruma::events::GlobalAccountDataEventType::from(SERVER_LEVELS), raw)
        .await?;
    Ok(())
}

/// Gives channels with no level of their own their server's (`levels`),
/// as they're joined; returns whether any changed.
pub async fn follow_server_levels(
    client: &Client,
    settings: &NotificationSettings,
    list: &mut crate::snapshot::ServerList,
    levels: &std::collections::BTreeMap<String, NotifyLevel>,
) -> bool {
    let mut changed = false;
    for server in &mut list.servers {
        let Some(&level) = levels.get(&server.space_id) else { continue };
        let channels = server.channels.iter_mut().chain(server.categories.iter_mut().flat_map(|c| &mut c.channels));
        for channel in channels.filter(|c| c.joined && c.notify != level) {
            let Ok(room_id) = matrix_sdk::ruma::RoomId::parse(&channel.room_id) else { continue };
            if settings.get_user_defined_room_notification_mode(&room_id).await.is_some() {
                continue;
            }
            let Some(room) = client.get_room(&room_id) else { continue };
            match set_room_level(settings, &room, level, true).await {
                Ok(()) => {
                    channel.notify = level;
                    changed = true;
                }
                Err(e) => debug!(room_id = %channel.room_id, "couldn't give a channel its server's level: {e}"),
            }
        }
    }
    changed
}

/// The account's defaults: what DMs and group rooms (channels too) notify
/// for when they have no level of their own, and the words that count as
/// mentions. Push rules, so other Matrix apps follow them too.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NotifyDefaults {
    pub direct: NotifyLevel,
    pub group: NotifyLevel,
    pub keywords: Vec<String>,
}

pub async fn defaults(settings: &NotificationSettings) -> NotifyDefaults {
    let direct = settings.get_default_room_notification_mode(IsEncrypted::Yes, IsOneToOne::Yes).await;
    let group = settings.get_default_room_notification_mode(IsEncrypted::Yes, IsOneToOne::No).await;
    NotifyDefaults {
        direct: level(direct),
        group: level(group),
        keywords: settings.enabled_keywords().await.into_iter().collect(),
    }
}

/// Sets the default for DMs (`direct`) or group rooms, encrypted or not,
/// and for polls started in them where the homeserver has MSC3930's rules
/// (Synapse doesn't, which matrix-sdk's own setter fails on). A default
/// can't be mute (push rules have no such default), so mute means mentions
/// only.
pub async fn set_default_level(
    client: &Client,
    settings: &NotificationSettings,
    direct: bool,
    new: NotifyLevel,
) -> Result<()> {
    use matrix_sdk::ruma::push::{Action, PredefinedUnderrideRuleId as Rule, SoundTweakValue, Tweak};
    let actions = match new {
        NotifyLevel::All => vec![Action::Notify, Action::SetTweak(Tweak::Sound(SoundTweakValue::Default))],
        NotifyLevel::Mentions | NotifyLevel::Mute => vec![],
    };
    let (rooms, poll) = match direct {
        true => ([Rule::EncryptedRoomOneToOne, Rule::RoomOneToOne], Rule::PollStartOneToOne),
        false => ([Rule::Encrypted, Rule::Message], Rule::PollStart),
    };
    for rule in rooms {
        settings
            .set_underride_push_rule_actions(rule, actions.clone())
            .await
            .map_err(|e| Error::Notifications(e.to_string()))?;
    }
    if let Err(e) = settings.set_underride_push_rule_actions(poll, actions.clone()).await {
        debug!("no poll push rule to follow the default: {e}");
    }
    crate::notify_rules::follow_default(client, direct, actions).await;
    Ok(())
}

/// Makes these the words that notify like a mention, adding and removing
/// keyword rules to match. matrix-sdk's rules only notify; ours highlight
/// too, as Element's do, so they reach the mentions inbox.
pub async fn set_keywords(client: &Client, settings: &NotificationSettings, keywords: &[String]) -> Result<()> {
    use matrix_sdk::ruma::api::client::push::{RuleKind, set_pushrule_actions};
    use matrix_sdk::ruma::push::{Action, HighlightTweakValue, SoundTweakValue, Tweak};
    let want: Vec<String> = keywords.iter().map(|k| k.trim().to_owned()).filter(|k| !k.is_empty()).collect();
    let have = settings.enabled_keywords().await;
    for gone in have.iter().filter(|k| !want.contains(k)) {
        settings.remove_keyword(gone).await.map_err(|e| Error::Notifications(e.to_string()))?;
    }
    for new in want.into_iter().filter(|k| !have.contains(k)) {
        settings.add_keyword(new.clone()).await.map_err(|e| Error::Notifications(e.to_string()))?;
        let actions = vec![
            Action::Notify,
            Action::SetTweak(Tweak::Sound(SoundTweakValue::Default)),
            Action::SetTweak(Tweak::Highlight(HighlightTweakValue::Yes)),
        ];
        let request = set_pushrule_actions::v3::Request::new(RuleKind::Content, new.clone(), actions);
        if let Err(e) = client.send(request).await {
            debug!("keyword {new} notifies without highlighting: {e}");
        }
    }
    Ok(())
}

/// Mark everything in a joined room read, up to the newest event we have.
/// `receipt` is public or private; see [`crate::privacy::Privacy::receipt`].
pub async fn mark_room_read(client: &Client, room: &Room, receipt: ReceiptType) -> Result<()> {
    if room.is_marked_unread() {
        room.set_unread_flag(false).await?;
    }
    // The newest event loaded here; for a room not opened since starting,
    // whose events aren't loaded, the newest one sync told of (as the room
    // list shows it). Without either, nothing would be marked, and it would
    // stay unread however often it was read.
    // And the newest that isn't in a thread: matrix-sdk counts a room's
    // unread messages from receipts on those only, so with a thread reply
    // newest, the room would stay unread after marking it (as the
    // timeline's own marking does too).
    let (in_memory, channel) = match client.event_cache() {
        Some(cache) => match cache.room(room.room_id()).await {
            Ok((events, _drop)) => (
                events
                    .rfind_map_event_in_memory_by(|event| event.event_id().map(ToOwned::to_owned))
                    .await
                    .ok()
                    .flatten(),
                events
                    .rfind_map_event_in_memory_by(|event| {
                        let threaded = event
                            .raw()
                            .get_field::<serde_json::Value>("content")
                            .ok()
                            .flatten()
                            .and_then(|c| c.pointer("/m.relates_to/rel_type")?.as_str().map(|t| t == "m.thread"))
                            .unwrap_or(false);
                        if threaded { None } else { event.event_id().map(ToOwned::to_owned) }
                    })
                    .await
                    .ok()
                    .flatten(),
            ),
            Err(e) => {
                debug!(room = %room.room_id(), "no event cache for marking read: {e}");
                (None, None)
            }
        },
        None => (None, None),
    };
    let latest: Option<OwnedEventId> = in_memory.or_else(|| room.latest_event().event_id());
    if latest.is_none() {
        warn!(room = %room.room_id(), "nothing to mark read up to");
    }
    if let Some(event_id) = latest {
        room.send_single_receipt(receipt.clone(), ReceiptThread::Unthreaded, event_id.clone())
            .await?;
        if let Some(channel) = channel.filter(|c| *c != event_id) {
            room.send_single_receipt(receipt, ReceiptThread::Main, channel).await?;
        }
        // Where the "new" line goes, on all our devices: our own, never seen by others.
        room.send_single_receipt(ReceiptType::FullyRead, ReceiptThread::Unthreaded, event_id)
            .await?;
        crate::read_here::mark(room);
    }
    Ok(())
}

/// Whether we've read past `n` already: a read receipt of ours in its room
/// (or its thread) sent after it arrived. A catch-up can bring messages
/// we've seen again, as when replying from a notification changes the
/// room and the next background check gets its latest messages back.
pub async fn read_past(room: &Room, n: &MessageNotification) -> bool {
    let Some(me) = room.client().user_id().map(ToOwned::to_owned) else { return false };
    let mut threads = vec![ReceiptThread::Unthreaded, ReceiptThread::Main];
    if let Some(root) = n.thread_root.as_deref().and_then(|r| OwnedEventId::try_from(r).ok()) {
        threads.push(ReceiptThread::Thread(root));
    }
    use matrix_sdk::ruma::events::receipt::ReceiptType as Kind;
    for kind in [Kind::Read, Kind::ReadPrivate] {
        for thread in &threads {
            if let Ok(Some((_, receipt))) = room.load_user_receipt(kind.clone(), thread, &me).await
                && receipt.ts.is_some_and(|ts| u64::from(ts.0) >= n.timestamp)
            {
                return true;
            }
        }
    }
    false
}

/// What to show for `notification`, or `None` for events not worth one
/// (our own, redacted, or kinds we don't display).
pub async fn describe(client: &Client, room: &Room, notification: &Notification) -> Option<MessageNotification> {
    let highlight = notification.actions.iter().any(|a| a.is_highlight());
    match &notification.event {
        RawAnySyncOrStrippedTimelineEvent::Sync(raw) => describe_event(client, room, raw, highlight).await,
        RawAnySyncOrStrippedTimelineEvent::Stripped(raw) => {
            let me = client.user_id()?;
            match raw.deserialize().ok()? {
                AnyStrippedStateEvent::RoomMember(ev)
                    if ev.content.membership == MembershipState::Invite && ev.state_key == me =>
                {
                    // A message request, or one our invite rules turn away:
                    // shown apart, quietly.
                    if !crate::snapshot::shares_a_room(client, &ev.sender).await
                        || !crate::invite_rules::stored(client).await.allows(&ev.sender)
                    {
                        return None;
                    }
                    let ts = std::time::SystemTime::now()
                        .duration_since(std::time::UNIX_EPOCH)
                        .map(|d| d.as_millis() as u64)
                        .unwrap_or_default();
                    let mut n = notification_for(room, &ev.sender, None, ts, "Invited you".to_owned()).await;
                    n.highlight = highlight;
                    n.invite = true;
                    Some(n)
                }
                _ => None,
            }
        }
    }
}

/// The same for a timeline event, from sync or the server's notification list.
pub async fn describe_event(
    client: &Client,
    room: &Room,
    raw: &Raw<AnySyncTimelineEvent>,
    highlight: bool,
) -> Option<MessageNotification> {
    describe_event_from(client, room, raw, highlight, false).await
}

/// As [describe_event], and for our own messages too if [ours] (a `/tts`
/// one we sent is read aloud to us as well, as to everyone there).
pub async fn describe_event_from(
    client: &Client,
    room: &Room,
    raw: &Raw<AnySyncTimelineEvent>,
    highlight: bool,
    ours: bool,
) -> Option<MessageNotification> {
    let mut event = raw.deserialize().ok()?;
    let mut raw = raw.clone();
    let mut highlight = highlight;
    if !ours && Some(event.sender()) == client.user_id() {
        return None;
    }
    // The push rules only saw it encrypted: they're asked again, so a
    // mention in it counts and a muted word stays quiet.
    if is_encrypted(&event)
        && let Some((decrypted, actions)) = decrypted(room, &raw).await
        && let Ok(readable) = decrypted.deserialize()
    {
        if let Some(actions) = actions {
            if !actions.iter().any(|a| a.should_notify()) {
                return None;
            }
            highlight |= actions.iter().any(|a| a.is_highlight());
        }
        event = readable;
        raw = decrypted;
    }
    let body = raw_body(&raw, &event)?;
    let mut n = notification_for(
        room,
        event.sender(),
        Some(event.event_id().to_string()),
        event.origin_server_ts().0.into(),
        String::new(),
    )
    .await;
    n.body = truncate(&body.render(&n.sender_name));
    n.highlight = highlight;
    n.thread_root = thread_root(&event);
    n.silent = raw.get_field::<serde_json::Value>("content").ok().flatten().is_some_and(|c| c[crate::compose::SILENT] == true);
    Some(n)
}

/// How long a notification waits for an encrypted message's key, which
/// often comes a moment after the message; tried again at each step.
const KEY_WAITS: [Duration; 6] = [
    Duration::ZERO,
    Duration::from_millis(250),
    Duration::from_millis(500),
    Duration::from_secs(1),
    Duration::from_secs(2),
    Duration::from_secs(4),
];

fn is_encrypted(event: &AnySyncTimelineEvent) -> bool {
    matches!(
        event,
        AnySyncTimelineEvent::MessageLike(AnySyncMessageLikeEvent::RoomEncrypted(SyncMessageLikeEvent::Original(_)))
    )
}

/// `raw`, encrypted, decrypted once its key is here (from the sender, or
/// the key backup, which asking starts), with what the push rules say of
/// it; `None` if the key doesn't come in time.
pub(crate) async fn decrypted(
    room: &Room,
    raw: &Raw<AnySyncTimelineEvent>,
) -> Option<(Raw<AnySyncTimelineEvent>, Option<Vec<matrix_sdk::ruma::push::Action>>)> {
    use matrix_sdk::deserialized_responses::TimelineEventKind;
    use matrix_sdk::ruma::events::room::encrypted::OriginalSyncRoomEncryptedEvent;

    // Checked by the caller: it's an m.room.encrypted message.
    let encrypted = raw.cast_ref_unchecked::<OriginalSyncRoomEncryptedEvent>();
    let rules = room.push_context().await.ok().flatten();
    for wait in KEY_WAITS {
        tokio::time::sleep(wait).await;
        if let Ok(event) = room.decrypt_event(encrypted, rules.as_ref()).await
            && matches!(event.kind, TimelineEventKind::Decrypted(_))
        {
            return Some((event.raw().clone(), event.push_actions().map(<[_]>::to_vec)));
        }
    }
    None
}

/// A message as a search result shows it: ours too, and all of its text.
pub async fn describe_message(room: &Room, raw: &Raw<AnySyncTimelineEvent>) -> Option<MessageNotification> {
    let Ok(event) = raw.deserialize() else {
        return describe_unreadable(room, raw).await;
    };
    let body = raw_body(raw, &event)?;
    let mut n = notification_for(
        room,
        event.sender(),
        Some(event.event_id().to_string()),
        event.origin_server_ts().0.into(),
        String::new(),
    )
    .await;
    n.body = body.render(&n.sender_name).trim().to_owned();
    n.thread_root = thread_root(&event);
    Some(n)
}

/// A message whose content doesn't read as its type says (as some bridges'
/// and bots' do): at least who it's from, and when, as Matrix counts it
/// unread all the same. Nothing for what isn't a message.
async fn describe_unreadable(room: &Room, raw: &Raw<AnySyncTimelineEvent>) -> Option<MessageNotification> {
    let kind = raw.get_field::<String>("type").ok().flatten()?;
    let message = matches!(
        kind.as_str(),
        "m.room.message" | "m.sticker" | "m.room.encrypted" | "m.message" | "m.poll.start" | "org.matrix.msc3381.poll.start"
    );
    if !message || raw.get_field::<serde_json::Value>("state_key").ok().flatten().is_some() {
        return None;
    }
    let sender = raw.get_field::<matrix_sdk::ruma::OwnedUserId>("sender").ok().flatten()?;
    let event_id = raw.get_field::<String>("event_id").ok().flatten();
    let ts = raw.get_field::<u64>("origin_server_ts").ok().flatten().unwrap_or(0);
    Some(notification_for(room, &sender, event_id, ts, "Sent a message".to_owned()).await)
}

/// Whether `space` lists `child` as one of its rooms.
async fn has_child(space: &Room, child: &matrix_sdk::ruma::RoomId) -> bool {
    use matrix_sdk::deserialized_responses::RawSyncOrStrippedState;
    use matrix_sdk::ruma::events::SyncStateEvent;
    use matrix_sdk::ruma::events::space::child::SpaceChildEventContent;
    match space.get_state_event_static_for_key::<SpaceChildEventContent, _>(child).await {
        Ok(Some(RawSyncOrStrippedState::Sync(raw))) => {
            // An empty `via` means it was taken out again.
            matches!(raw.deserialize(), Ok(SyncStateEvent::Original(ev)) if !ev.content.via.is_empty())
        }
        _ => false,
    }
}

/// The server a room is a channel of, its name and icon: the topmost joined
/// space above it, through categories. Works from what's stored, so a
/// background check, which has no server list, can name it too.
pub(crate) async fn server_of(room: &Room) -> Option<(String, Option<String>, Option<String>)> {
    let spaces: Vec<Room> = room.client().joined_rooms().into_iter().filter(|r| r.is_space()).collect();
    let mut top: Option<&Room> = None;
    let mut current = room.room_id().to_owned();
    // A server, a category in it, a channel: rarely deeper.
    for _ in 0..4 {
        let mut parent = None;
        for space in &spaces {
            if space.room_id() != current && has_child(space, &current).await {
                parent = Some(space);
                break;
            }
        }
        let Some(parent) = parent else { break };
        current = parent.room_id().to_owned();
        top = Some(parent);
    }
    let top = top?;
    let name = top.display_name().await.ok().map(|n| n.to_string()).or_else(|| top.name());
    Some((top.room_id().to_string(), name, top.avatar_url().map(|u| u.to_string())))
}

pub(crate) async fn notification_for(
    room: &Room,
    sender: &matrix_sdk::ruma::UserId,
    event_id: Option<String>,
    timestamp: u64,
    body: String,
) -> MessageNotification {
    let member = room.get_member_no_sync(sender).await.ok().flatten();
    let sender_name = member
        .as_ref()
        .and_then(|m| m.display_name().map(str::to_owned))
        .unwrap_or_else(|| sender.localpart().to_owned());
    let sender_avatar = member.as_ref().and_then(|m| m.avatar_url()).map(|u| u.to_string());
    let is_direct = room.is_direct().await.unwrap_or(false);
    let server = server_of(room).await;
    let cadence = crate::cadence::load(&room.client()).await.for_room(
        room.room_id().as_str(),
        server.as_ref().map(|(id, _, _)| id.as_str()),
        is_direct,
    );
    let conversation_avatar = match &server {
        Some((_, _, icon)) => icon.clone(),
        None if is_direct => None,
        None => room.avatar_url().map(|u| u.to_string()),
    };
    MessageNotification {
        room_id: room.room_id().to_string(),
        event_id,
        sender_id: sender.to_string(),
        sender_name,
        sender_avatar,
        room_name: room
            .display_name()
            .await
            .ok()
            .map(|n| n.to_string())
            .or_else(|| room.name()),
        is_direct,
        body,
        highlight: false,
        invite: false,
        timestamp,
        thread_root: None,
        server_name: server.and_then(|(_, name, _)| name),
        conversation_avatar,
        silent: false,
        cadence,
        talking: posted_lately(room, timestamp).await,
        active_elsewhere_ms: None,
        vip: crate::vip::load(&room.client()).await.covers(room.room_id().as_str(), sender.as_str()),
        join_request: false,
    }
}

/// Someone knocking on `room`, for whoever can let them in: a notification
/// the push rules never give (membership changes are quiet by default).
/// None when we can't invite there, or it's us.
pub async fn describe_knock(
    room: &Room,
    sender: &matrix_sdk::ruma::UserId,
    event_id: &str,
    timestamp: u64,
) -> Option<MessageNotification> {
    if sender == room.own_user_id() || !room.power_levels().await.ok()?.user_can_invite(room.own_user_id()) {
        return None;
    }
    let mut n = notification_for(room, sender, Some(event_id.to_owned()), timestamp, "Asks to join".to_owned()).await;
    n.join_request = true;
    // Answering it is the point: it isn't held back like chatter.
    n.highlight = true;
    Some(n)
}

/// The thread a message is a reply in.
fn thread_root(event: &AnySyncTimelineEvent) -> Option<String> {
    match event {
        AnySyncTimelineEvent::MessageLike(AnySyncMessageLikeEvent::RoomMessage(SyncMessageLikeEvent::Original(ev))) => {
            match &ev.content.relates_to {
                Some(Relation::Thread(thread)) => Some(thread.event_id.to_string()),
                _ => None,
            }
        }
        _ => None,
    }
}

pub(crate) enum Body {
    Plain(String),
    /// `/me` messages, shown as "* Sender action".
    Emote(String),
}

impl Body {
    pub(crate) fn render(self, sender_name: &str) -> String {
        match self {
            Body::Plain(body) => body,
            Body::Emote(action) => format!("* {sender_name} {action}"),
        }
    }
}

fn message_body(msgtype: &MessageType) -> Body {
    Body::Plain(match msgtype {
        MessageType::Emote(e) => return Body::Emote(e.body.clone()),
        MessageType::Text(t) => strip_reply_fallback(&t.body),
        MessageType::Notice(n) => strip_reply_fallback(&n.body),
        MessageType::Image(_) => "Sent an image".to_owned(),
        MessageType::Video(_) => "Sent a video".to_owned(),
        MessageType::Audio(_) => "Sent audio".to_owned(),
        MessageType::File(f) => format!("Sent a file: {}", f.filename()),
        MessageType::Location(_) => "Shared a location".to_owned(),
        other if other.msgtype() == crate::timeline::GALLERY_MSGTYPE => match crate::timeline::content_of(other) {
            crate::timeline::EntryContent::Gallery { caption: Some(caption), .. } => caption,
            crate::timeline::EntryContent::Gallery { items, .. } => {
                format!("Sent {}", crate::timeline::gallery_summary(&items))
            }
            _ => other.body().to_owned(),
        },
        other => other.body().to_owned(),
    })
}

/// What a call's start says, as a message.
pub(crate) const STARTED_A_CALL: &str = "Started a call";

/// A one-line description of a timeline event.
pub(crate) fn body(event: &AnySyncTimelineEvent) -> Option<Body> {
    let AnySyncTimelineEvent::MessageLike(event) = event else {
        return None;
    };
    Some(match event {
        // An edit (that mentions us anew): what it says now, not its "* " fallback.
        AnySyncMessageLikeEvent::RoomMessage(SyncMessageLikeEvent::Original(ev)) => match &ev.content.relates_to {
            Some(Relation::Replacement(r)) => message_body(&r.new_content.msgtype),
            _ => message_body(&ev.content.msgtype),
        },
        AnySyncMessageLikeEvent::Sticker(SyncMessageLikeEvent::Original(_)) => Body::Plain("Sent a sticker".to_owned()),
        // Its key never came: at least who it's from, and where.
        AnySyncMessageLikeEvent::RoomEncrypted(SyncMessageLikeEvent::Original(_)) => {
            Body::Plain("Sent a message".to_owned())
        }
        AnySyncMessageLikeEvent::UnstablePollStart(SyncMessageLikeEvent::Original(_))
        | AnySyncMessageLikeEvent::PollStart(SyncMessageLikeEvent::Original(_)) => {
            Body::Plain("Started a poll".to_owned())
        }
        // Counted unread, as a poll's start is.
        AnySyncMessageLikeEvent::UnstablePollEnd(SyncMessageLikeEvent::Original(_))
        | AnySyncMessageLikeEvent::PollEnd(SyncMessageLikeEvent::Original(_)) => Body::Plain("Ended a poll".to_owned()),
        AnySyncMessageLikeEvent::CallInvite(_) | AnySyncMessageLikeEvent::CallNotify(_) => {
            Body::Plain(STARTED_A_CALL.to_owned())
        }
        _ => return None,
    })
}

/// A GIF from the search: its body is only a link, so it's described by
/// its title instead.
pub(crate) fn gif_body(content: Option<serde_json::Value>) -> Option<Body> {
    crate::gifs::ExternalGif::of(&content?).map(|gif| Body::Plain(gif.summary()))
}

/// [`body`], for an event whose raw JSON is at hand, which a GIF's details
/// are only in.
pub(crate) fn raw_body(raw: &Raw<AnySyncTimelineEvent>, event: &AnySyncTimelineEvent) -> Option<Body> {
    gif_body(raw.get_field("content").ok().flatten()).or_else(|| body(event))
}

/// The same for a message we're still sending.
pub(crate) fn content_body(content: &AnyMessageLikeEventContent) -> Option<Body> {
    match content {
        AnyMessageLikeEventContent::RoomMessage(c) => Some(message_body(&c.msgtype)),
        AnyMessageLikeEventContent::Sticker(_) => Some(Body::Plain("Sent a sticker".to_owned())),
        _ => None,
    }
}

/// Old clients quote the message being replied to as `> ` lines first.
fn strip_reply_fallback(body: &str) -> String {
    if !body.starts_with("> ") {
        return body.to_owned();
    }
    let mut lines = body.lines().skip_while(|l| l.starts_with('>'));
    match lines.next() {
        Some("") | None => lines.collect::<Vec<_>>().join("\n"),
        Some(first) => std::iter::once(first).chain(lines).collect::<Vec<_>>().join("\n"),
    }
}

pub(crate) fn truncate(body: &str) -> String {
    let body = body.trim();
    match body.char_indices().nth(MAX_BODY_CHARS) {
        Some((cut, _)) => format!("{}…", body[..cut].trim_end()),
        None => body.to_owned(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reply_fallbacks_are_dropped() {
        assert_eq!(strip_reply_fallback("> <@a:b> hi\n> there\n\nsure"), "sure");
        assert_eq!(strip_reply_fallback("plain > text"), "plain > text");
        assert_eq!(strip_reply_fallback("> quote only"), "");
    }

    #[test]
    fn a_gif_is_described_by_its_title_not_its_link() {
        let link = "https://static.klipy.com/ii/abc/md.gif";
        let event = |extra: serde_json::Value| {
            let mut content = serde_json::json!({ "msgtype": "m.text", "body": link });
            content.as_object_mut().unwrap().extend(extra.as_object().unwrap().clone());
            Raw::<AnySyncTimelineEvent>::from_json_string(
                serde_json::json!({
                    "type": "m.room.message", "event_id": "$a", "sender": "@kai:example.org",
                    "origin_server_ts": 1, "content": content,
                })
                .to_string(),
            )
            .unwrap()
        };
        let gif = event(serde_json::json!({ crate::gifs::FIELD: {
            "url": "https://static.klipy.com/ii/abc/md.webp", "width": 200, "height": 100, "title": "Wave",
        }}));
        let render = |raw: &Raw<AnySyncTimelineEvent>| raw_body(raw, &raw.deserialize().unwrap()).unwrap().render("Kai");
        assert_eq!(render(&gif), "Wave (GIF)");
        assert_eq!(render(&event(serde_json::json!({}))), link, "a plain link stays a link");
    }

    #[test]
    fn long_bodies_are_cut_on_a_character() {
        let long = "é".repeat(MAX_BODY_CHARS + 10);
        let cut = truncate(&long);
        assert_eq!(cut.chars().count(), MAX_BODY_CHARS + 1);
        assert!(cut.ends_with('…'));
        assert_eq!(truncate("  short  "), "short");
    }
}
