//! A room's message timeline, as plain data the UI can render.
//!
//! Wraps matrix-sdk-ui's [`Timeline`], which already folds edits, reactions,
//! redactions and local echoes into the items they belong to. Here those
//! items are flattened into [`TimelineEntry`] values and the SDK's list diffs
//! are passed through as [`EntryDiff`]s, so the UI can patch its list rather
//! than rebuild it.

use std::path::PathBuf;
use std::sync::Arc;

use futures_util::{Stream, StreamExt};
use matrix_sdk::Room;
use matrix_sdk::attachment::{AttachmentInfo, BaseAudioInfo, BaseFileInfo, BaseImageInfo, BaseVideoInfo};
use matrix_sdk::room::edit::EditedContent;
use matrix_sdk::ruma::events::receipt::ReceiptThread;
use matrix_sdk::ruma::events::room::MediaSource;
use matrix_sdk::ruma::events::room::message::{
    MessageFormat, MessageType, RoomMessageEventContentWithoutRelation,
};
use matrix_sdk::ruma::events::AnyMessageLikeEventContent;
use matrix_sdk::ruma::events::room::ImageInfo;
use matrix_sdk::ruma::events::sticker::StickerEventContent;
use matrix_sdk::ruma::{OwnedEventId, OwnedMxcUri, OwnedTransactionId, OwnedUserId, UInt, UserId};
use matrix_sdk_ui::eyeball_im::VectorDiff;
use matrix_sdk::ruma::events::room::member::MembershipChange as MemberChange;
use matrix_sdk::ruma::events::{AnySyncStateEvent, AnySyncTimelineEvent, StateEventContentChange, SyncStateEvent};
use matrix_sdk::ruma::room_version_rules::RoomVersionRules;
use matrix_sdk_ui::timeline::{
    AnyOtherStateEventContentChange, AttachmentConfig, AttachmentSource, EventSendState, EventTimelineItem, MembershipChange, MsgLikeKind, Profile, RoomExt,
    Timeline, TimelineDetails, TimelineEventFocusThreadMode, TimelineEventItemId, TimelineFocus, TimelineItem, TimelineItemContent, TimelineItemKind,
    VirtualTimelineItem, default_event_filter,
};
use serde::Serialize;
use tokio::sync::broadcast::error::RecvError;

use crate::effects::Effect;
use crate::compose::Draft;
use crate::emotes::PackImage;
use crate::session::{Error, Result};

/// How the UI refers to an event when acting on it.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub enum ItemId {
    Event(String),
    /// A local echo that hasn't reached the server yet.
    Transaction(String),
}

impl From<TimelineEventItemId> for ItemId {
    fn from(id: TimelineEventItemId) -> Self {
        match id {
            TimelineEventItemId::EventId(e) => Self::Event(e.to_string()),
            TimelineEventItemId::TransactionId(t) => Self::Transaction(t.to_string()),
        }
    }
}

impl TryFrom<&ItemId> for TimelineEventItemId {
    type Error = Error;

    fn try_from(id: &ItemId) -> Result<Self> {
        Ok(match id {
            ItemId::Event(e) => Self::EventId(OwnedEventId::try_from(e.as_str())?),
            ItemId::Transaction(t) => Self::TransactionId(OwnedTransactionId::from(t.as_str())),
        })
    }
}

/// One of a [gallery](EntryContent::Gallery)'s pictures, videos or files:
/// [`EntryContent::Media`]'s fields.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct GalleryPart {
    pub kind: MediaKind,
    pub filename: String,
    pub size: Option<u64>,
    pub source_json: Option<String>,
    pub width: Option<u32>,
    pub height: Option<u32>,
    pub mimetype: Option<String>,
    pub duration_ms: Option<u64>,
    pub thumbnail_json: Option<String>,
    pub animated: bool,
    pub alt: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum MediaKind {
    Image,
    Video,
    Audio,
    File,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub enum EntryContent {
    Text {
        body: String,
        /// `org.matrix.custom.html` formatted body, when the sender included one.
        html: Option<String>,
        emote: bool,
        notice: bool,
        edited: bool,
        /// Only emoji: rendered large, like Discord's jumbo emoji.
        emoji_only: bool,
        /// The [effect](crate::effects) it plays as it comes in, by name.
        effect: Option<String>,
    },
    Media {
        kind: MediaKind,
        filename: String,
        /// Text sent with the file, in Markdown-ish plain text.
        caption: Option<String>,
        /// The caption's HTML, where its mentions' links are.
        caption_html: Option<String>,
        /// Bytes, when the sender said.
        size: Option<u64>,
        /// Serialized [`MediaSource`], to download (and decrypt) the file later.
        source_json: Option<String>,
        width: Option<u32>,
        height: Option<u32>,
        /// MIME type, when the sender said.
        mimetype: Option<String>,
        /// Length of audio and video, in milliseconds.
        duration_ms: Option<u64>,
        /// Serialized [`MediaSource`] of a preview image, such as a video's poster frame.
        thumbnail_json: Option<String>,
        /// A GIF or other animated image, to show whole: thumbnails don't move.
        animated: bool,
        /// A voice message ([MSC3245]), recorded to be heard, not a song.
        ///
        /// [MSC3245]: https://github.com/matrix-org/matrix-spec-proposals/pull/3245
        voice: bool,
        /// Audio's loudness over time, each 0 to 1024, when the sender said.
        waveform: Option<Vec<u16>>,
        /// A picture's description for those who can't see it ([MSC3552]'s
        /// alt text), when the sender gave one.
        ///
        /// [MSC3552]: https://github.com/matrix-org/matrix-spec-proposals/pull/3552
        alt: Option<String>,
    },
    /// Several pictures, videos or files in one message, as [MSC4274]'s
    /// galleries are sent by other apps (Cinny, Element X), with one caption.
    ///
    /// [MSC4274]: https://github.com/matrix-org/matrix-spec-proposals/pull/4274
    Gallery {
        caption: Option<String>,
        caption_html: Option<String>,
        /// Each a [`Self::Media`].
        items: Vec<GalleryPart>,
    },
    Sticker {
        body: String,
        source_json: Option<String>,
        width: Option<u32>,
        height: Option<u32>,
    },
    /// A GIF or sticker from the GIF search, sent as its link; see
    /// [`crate::gifs`].
    Gif(crate::gifs::ExternalGif),
    Poll(crate::polls::Poll),
    /// A place shared, once or live; see [`crate::location`].
    Location(crate::location::Location),
    /// A message announcing one of a server's events, drawn as its card;
    /// `body` is the text other apps show.
    EventAnnouncement { server_id: String, event: String, body: String },
    /// A [checklist](crate::checklists); where its items stand is asked
    /// separately, as the timeline doesn't gather ticks.
    Checklist(crate::checklists::Checklist),
    /// [Looking for group](crate::lfg); who's in is asked separately, as
    /// for a checklist.
    Lfg(crate::lfg::Group),
    /// A game server's status card, kept up to date by the Workflows bot.
    GameServer(crate::game_servers::GameServerStatus),
    /// The sender asks `to` to verify with them by comparing emoji; the
    /// message's event ID is the request's flow.
    VerificationRequest { to: String },
    Redacted,
    UnableToDecrypt { reason: Undecryptable },
    /// Membership, profile and other state changes, as one line of text
    /// that starts with who did it. `room` is a room the change refers to,
    /// such as the channel added to a server, for the UI to name.
    Notice { text: String, room: Option<String> },
    /// The sender joined, which the UI greets, as Discord's system channel
    /// does.
    Joined,
    Unsupported { description: String },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Reaction {
    pub key: String,
    pub count: u32,
    pub by_me: bool,
    pub senders: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct ReplyPreview {
    pub event_id: String,
    /// `None` until the replied-to event has been loaded.
    pub sender: Option<String>,
    pub sender_name: Option<String>,
    pub body: Option<String>,
}

/// What a thread root shows under it: how many replies and the newest one.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct ThreadSummary {
    pub replies: u32,
    /// `None` until the newest reply has been loaded.
    pub latest: Option<ThreadEvent>,
}

/// A thread's root or newest reply, for summaries and the thread list.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct ThreadEvent {
    pub event_id: String,
    pub sender: String,
    pub sender_name: Option<String>,
    pub sender_avatar: Option<String>,
    pub timestamp_ms: u64,
    /// One line, like a reply preview.
    pub body: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub enum SendState {
    Sent,
    /// Waiting for the server. For uploads, `sent` of `total` bytes are
    /// done; `total` is 0 when there is nothing to upload or no progress yet.
    Sending { sent: u64, total: u64 },
    Failed { message: String, recoverable: bool },
}

/// Why a message couldn't be decrypted, as something to do about it.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum Undecryptable {
    /// The key may still come, from the sender or our other sessions.
    Waiting,
    /// Sent before we joined: never meant for us, though someone who was
    /// there may send it.
    BeforeJoined,
    /// Sent before we joined, not marked as history for later members by
    /// whoever sent it: nobody may send it.
    NotMarkedShared,
    /// Sent before we joined; the room doesn't share its history with
    /// later members now.
    HistoryNotShared,
    /// Sent before we joined; those asked no longer have its keys.
    NobodyHasKeys,
    /// Sent before we joined, with nobody who was there to ask.
    NobodyToAsk,
    /// Older history needs this session verified, to get keys from backup.
    VerifyThisSession,
    /// Older history needs a key backup, which the account doesn't have.
    NoBackup,
    /// The sender doesn't share keys with unverified sessions.
    WithheldUnverified,
    /// The sender chose not to share it with us.
    Withheld,
    /// Hidden: from a device its owner hasn't vouched for, or someone whose
    /// identity changed.
    UntrustedSender,
    /// Refused: its key isn't its sender's, or it's damaged. A bridge's
    /// messages are this until the room's bridge is known.
    NotFromSender,
}

/// A warning about who really sent a message, in an encrypted room.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub struct Shield {
    /// Red: treat it with suspicion. Grey: just can't be sure.
    pub red: bool,
    pub reason: ShieldReason,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum ShieldReason {
    /// Its key came from a backup or was shared later, so where it came
    /// from can't be proven.
    AuthenticityNotGuaranteed,
    /// From a device we don't know (it may have been signed out since).
    UnknownDevice,
    /// From a device its owner hasn't verified.
    UnsignedDevice,
    /// From someone we haven't verified.
    UnverifiedIdentity,
    /// From someone we had verified, whose identity has changed since.
    VerificationViolation,
    /// Its sender doesn't match the device that encrypted it.
    MismatchedSender,
    /// Sent unencrypted in an encrypted room.
    SentInClear,
}

fn shield(event: &EventTimelineItem) -> Option<Shield> {
    use matrix_sdk_ui::timeline::{TimelineEventShieldState as State, TimelineEventShieldStateCode as Code};
    let (red, code) = match event.get_shield(false) {
        State::Red { code } => (true, code),
        State::Grey { code } => (false, code),
        State::None => return None,
    };
    // Our homeserver's own bots can't verify their devices as people do.
    if code == Code::UnsignedDevice && crate::bots::vouched(event.sender()) {
        return None;
    }
    let reason = match code {
        Code::AuthenticityNotGuaranteed => ShieldReason::AuthenticityNotGuaranteed,
        Code::UnknownDevice => ShieldReason::UnknownDevice,
        Code::UnsignedDevice => ShieldReason::UnsignedDevice,
        Code::UnverifiedIdentity => ShieldReason::UnverifiedIdentity,
        Code::VerificationViolation => ShieldReason::VerificationViolation,
        Code::MismatchedSender => ShieldReason::MismatchedSender,
        Code::SentInClear => ShieldReason::SentInClear,
    };
    Some(Shield { red, reason })
}

/// The items a change brings in.
fn added(diff: &VectorDiff<Arc<TimelineItem>>) -> Vec<&Arc<TimelineItem>> {
    match diff {
        VectorDiff::Append { values } | VectorDiff::Reset { values } => values.iter().collect(),
        VectorDiff::PushFront { value }
        | VectorDiff::PushBack { value }
        | VectorDiff::Insert { value, .. }
        | VectorDiff::Set { value, .. } => vec![value],
        _ => Vec::new(),
    }
}

/// Tells `history` of `item` if it's a message sent before we joined.
fn note_locked(history: &Arc<crate::history_share::HistoryShare>, room: &Room, item: &TimelineItem) {
    use matrix_sdk_base::crypto::types::events::UtdCause;
    use matrix_sdk_ui::timeline::EncryptedMessage;
    let Some(event) = item.as_event() else { return };
    let TimelineItemContent::MsgLike(m) = event.content() else { return };
    let MsgLikeKind::UnableToDecrypt(EncryptedMessage::MegolmV1AesSha2 { session_id, cause, .. }) = &m.kind else {
        return;
    };
    if *cause == UtdCause::SentBeforeWeJoined {
        history.locked(&room.client(), room.room_id(), event.event_id(), event.sender(), session_id);
    }
}

/// Whether `item` is a message refused as not from its sender: a bridge's,
/// keyed by its bot's device, if the room's bridge isn't known yet.
fn refused(item: &TimelineItem) -> bool {
    use matrix_sdk_base::crypto::types::events::UtdCause;
    use matrix_sdk_ui::timeline::EncryptedMessage;
    let Some(event) = item.as_event() else { return false };
    let TimelineItemContent::MsgLike(m) = event.content() else { return false };
    matches!(
        &m.kind,
        MsgLikeKind::UnableToDecrypt(EncryptedMessage::MegolmV1AesSha2 { cause: UtdCause::Malformed, .. })
    )
}

/// Whether `item` is a message refused for its sender's device: unverified
/// by its owner, unknown, or its owner's identity changed.
fn untrusted(item: &TimelineItem) -> bool {
    use matrix_sdk_base::crypto::types::events::UtdCause;
    use matrix_sdk_ui::timeline::EncryptedMessage;
    let Some(event) = item.as_event() else { return false };
    let TimelineItemContent::MsgLike(m) = event.content() else { return false };
    matches!(
        &m.kind,
        MsgLikeKind::UnableToDecrypt(EncryptedMessage::MegolmV1AesSha2 {
            cause: UtdCause::UnsignedDevice | UtdCause::UnknownDevice | UtdCause::VerificationViolation,
            ..
        })
    )
}

/// Tries `timeline`'s locked messages again: all, or those from `senders`.
fn retry_locked(timeline: Arc<Timeline>, senders: Option<std::collections::HashSet<OwnedUserId>>) {
    use matrix_sdk_ui::timeline::EncryptedMessage;
    tokio::spawn(async move {
        let sessions: Vec<String> = timeline
            .items()
            .await
            .iter()
            .filter_map(|item| {
                let event = item.as_event()?;
                if senders.as_ref().is_some_and(|s| !s.contains(event.sender())) {
                    return None;
                }
                let TimelineItemContent::MsgLike(m) = event.content() else { return None };
                let MsgLikeKind::UnableToDecrypt(EncryptedMessage::MegolmV1AesSha2 { session_id, .. }) = &m.kind
                else {
                    return None;
                };
                Some(session_id.clone())
            })
            .collect();
        if !sessions.is_empty() {
            timeline.retry_decryption(sessions).await;
        }
    });
}

/// A message sent before we joined, with why it stays locked if that's
/// known.
fn with_unsendable(entry: &mut TimelineEntry, history: &crate::history_share::HistoryShare, room: &matrix_sdk::ruma::RoomId) {
    use crate::history_share::Unsendable;
    let TimelineEntry::Event(event) = entry else { return };
    let EntryContent::UnableToDecrypt { reason } = &mut event.content else {
        return;
    };
    let ItemId::Event(id) = &event.id else { return };
    if *reason != Undecryptable::BeforeJoined {
        return;
    }
    *reason = match history.unsendable(room, id) {
        Some(Unsendable::NotMarked) => Undecryptable::NotMarkedShared,
        Some(Unsendable::Closed) => Undecryptable::HistoryNotShared,
        Some(Unsendable::NoKeys) => Undecryptable::NobodyHasKeys,
        Some(Unsendable::NobodyToAsk) => Undecryptable::NobodyToAsk,
        None => return,
    };
}

impl EntryDiff {
    fn entries_mut(&mut self) -> Vec<&mut TimelineEntry> {
        match self {
            Self::Append { values } | Self::Reset { values } => values.iter_mut().collect(),
            Self::PushFront { value } | Self::PushBack { value } | Self::Insert { value, .. } | Self::Set { value, .. } => {
                vec![value]
            }
            _ => Vec::new(),
        }
    }
}

fn undecryptable(message: &matrix_sdk_ui::timeline::EncryptedMessage) -> Undecryptable {
    use matrix_sdk_base::crypto::types::events::UtdCause;
    let matrix_sdk_ui::timeline::EncryptedMessage::MegolmV1AesSha2 { cause, .. } = message else {
        return Undecryptable::Waiting;
    };
    match cause {
        UtdCause::SentBeforeWeJoined => Undecryptable::BeforeJoined,
        UtdCause::HistoricalMessageAndDeviceIsUnverified => Undecryptable::VerifyThisSession,
        UtdCause::HistoricalMessageAndBackupIsDisabled => Undecryptable::NoBackup,
        UtdCause::WithheldForUnverifiedOrInsecureDevice => Undecryptable::WithheldUnverified,
        UtdCause::WithheldBySender => Undecryptable::Withheld,
        UtdCause::VerificationViolation | UtdCause::UnsignedDevice | UtdCause::UnknownDevice => {
            Undecryptable::UntrustedSender
        }
        UtdCause::Malformed => Undecryptable::NotFromSender,
        _ => Undecryptable::Waiting,
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct EventEntry {
    pub id: ItemId,
    pub sender: String,
    pub sender_name: Option<String>,
    pub sender_avatar: Option<String>,
    pub timestamp_ms: u64,
    pub is_own: bool,
    pub editable: bool,
    pub can_reply: bool,
    pub highlighted: bool,
    pub content: EntryContent,
    pub reactions: Vec<Reaction>,
    pub reply_to: Option<ReplyPreview>,
    /// Set on a message that starts a thread.
    pub thread: Option<ThreadSummary>,
    pub send_state: SendState,
    /// Who has read up to this message and no further, most recent first.
    /// Leaves out us and the sender.
    pub read_by: Vec<String>,
    /// Link previews the sender bundled; see [`crate::link_preview::bundled`].
    pub bundled_previews: Option<Vec<crate::link_preview::LinkPreview>>,
    /// A warning about who really sent it.
    pub shield: Option<Shield>,
    /// Forwarded from elsewhere: where it first came from.
    pub forwarded: Option<crate::forward::Forwarded>,
    /// The sender's status when they sent it; see [`crate::message_status`].
    pub status: Option<crate::message_status::MessageStatus>,
    /// The sender's clock when they sent it; see [`crate::message_time`].
    pub local_time: Option<crate::message_time::LocalTime>,
    /// What the sender was playing when they sent it, a game first; see
    /// [`crate::activity::on_message`].
    pub playing: Vec<crate::activity::Activity>,
    /// The language it's in, as the sender's device found it; see
    /// [`crate::message_lang`].
    pub lang: Option<String>,
    /// A bot's buttons, menus and forms (MSC4139), as the latest edit has them.
    pub prompts: Option<crate::prompts::Prompts>,
    /// When it disappears, milliseconds since the epoch; see
    /// [`crate::disappearing`].
    pub expires_ms: Option<u64>,
    /// A picture or video that opens once.
    pub view_once: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub enum TimelineEntry {
    Event(Box<EventEntry>),
    DateDivider { timestamp_ms: u64 },
    ReadMarker,
    TimelineStart,
    /// Something the SDK added that we don't render.
    Other,
}

/// [`VectorDiff`] with our entries instead of SDK items.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub enum EntryDiff {
    Append { values: Vec<TimelineEntry> },
    Clear,
    PushFront { value: TimelineEntry },
    PushBack { value: TimelineEntry },
    PopFront,
    PopBack,
    Insert { index: u32, value: TimelineEntry },
    Set { index: u32, value: TimelineEntry },
    Remove { index: u32 },
    Truncate { length: u32 },
    Reset { values: Vec<TimelineEntry> },
}

fn entries(items: impl IntoIterator<Item = Arc<TimelineItem>>, me: &UserId, late: Option<&LateEdits>) -> Vec<TimelineEntry> {
    items.into_iter().map(|i| entry_with(&i, me, late)).collect()
}

fn diff(diff: VectorDiff<Arc<TimelineItem>>, me: &UserId, late: Option<&LateEdits>) -> EntryDiff {
    let entry = |value: &TimelineItem| entry_with(value, me, late);
    match diff {
        VectorDiff::Append { values } => EntryDiff::Append { values: entries(values, me, late) },
        VectorDiff::Clear => EntryDiff::Clear,
        VectorDiff::PushFront { value } => EntryDiff::PushFront { value: entry(&value) },
        VectorDiff::PushBack { value } => EntryDiff::PushBack { value: entry(&value) },
        VectorDiff::PopFront => EntryDiff::PopFront,
        VectorDiff::PopBack => EntryDiff::PopBack,
        VectorDiff::Insert { index, value } => EntryDiff::Insert { index: index as u32, value: entry(&value) },
        VectorDiff::Set { index, value } => EntryDiff::Set { index: index as u32, value: entry(&value) },
        VectorDiff::Remove { index } => EntryDiff::Remove { index: index as u32 },
        VectorDiff::Truncate { length } => EntryDiff::Truncate { length: length as u32 },
        VectorDiff::Reset { values } => EntryDiff::Reset { values: entries(values, me, late) },
    }
}

/// An edit that came by sync to a timeline opened around an older
/// message: the newest of a message's, by when it was sent.
struct LateEdit {
    ts: u64,
    sender: OwnedUserId,
    msgtype: MessageType,
}

/// Edits a timeline opened around an older message hears of but doesn't
/// hold: new events don't join it, and matrix-sdk-ui (0.20) then shows an
/// older edit it does hold, as a message's first, over the newer one. Here
/// they're kept, and the newest shown where it's newer than the SDK's.
struct LateEdits {
    edits: std::sync::Mutex<std::collections::HashMap<OwnedEventId, LateEdit>>,
    /// The message an edit came for.
    changed: tokio::sync::broadcast::Sender<OwnedEventId>,
}

impl LateEdits {
    fn new() -> Self {
        Self { edits: Default::default(), changed: tokio::sync::broadcast::channel(64).0 }
    }

    /// Notes `event` if it's an edit newer than any we have of its message.
    fn note(&self, event: &matrix_sdk::deserialized_responses::TimelineEvent) {
        use matrix_sdk::ruma::events::room::message::Relation;
        use matrix_sdk::ruma::events::{AnySyncMessageLikeEvent, SyncMessageLikeEvent};

        let Ok(AnySyncTimelineEvent::MessageLike(AnySyncMessageLikeEvent::RoomMessage(SyncMessageLikeEvent::Original(m)))) =
            event.raw().deserialize()
        else {
            return;
        };
        let Some(Relation::Replacement(r)) = m.content.relates_to else { return };
        let ts: u64 = m.origin_server_ts.0.into();
        {
            let mut edits = self.edits.lock().unwrap();
            if edits.get(&r.event_id).is_some_and(|e| e.ts >= ts) {
                return;
            }
            edits.insert(r.event_id.clone(), LateEdit { ts, sender: m.sender, msgtype: r.new_content.msgtype });
        }
        let _ = self.changed.send(r.event_id);
    }

    /// What `event` says, if we have an edit of it newer than the SDK shows.
    fn newer(&self, event: &EventTimelineItem) -> Option<EntryContent> {
        let id = event.event_id()?;
        let edits = self.edits.lock().unwrap();
        let edit = edits.get(id).filter(|e| e.sender == event.sender())?;
        let shown: u64 = event
            .latest_edit_json()
            .and_then(|raw| raw.get_field::<matrix_sdk::ruma::MilliSecondsSinceUnixEpoch>("origin_server_ts").ok().flatten())
            .map_or(0, |ts| ts.0.into());
        (edit.ts > shown).then(|| message_content(&edit.msgtype, true, false))
    }
}

/// A message's reactions in the order they were first put on it, each with
/// its senders in the order they joined in. The timeline has them in the
/// order it came across them, which after paging back or a restart isn't
/// that; an emoji's place is its earliest reaction's.
fn in_order(reactions: &matrix_sdk_ui::timeline::ReactionsByKeyBySender, me: &UserId) -> Vec<Reaction> {
    let mut keyed: Vec<_> = reactions
        .iter()
        .map(|(key, senders)| {
            let mut by: Vec<_> = senders.iter().map(|(user, info)| (info.timestamp, user)).collect();
            by.sort_by_key(|(at, _)| *at);
            let first = by.first().map(|(at, _)| *at);
            let reaction = Reaction {
                key: key.clone(),
                count: senders.len() as u32,
                by_me: senders.contains_key(me),
                senders: by.into_iter().map(|(_, u)| u.to_string()).collect(),
            };
            (first, reaction)
        })
        .collect();
    keyed.sort_by_key(|(first, _)| *first);
    keyed.into_iter().map(|(_, r)| r).collect()
}

/// `me` is the logged-in user, to mark our own reactions.
pub fn entry(item: &TimelineItem, me: &UserId) -> TimelineEntry {
    entry_with(item, me, None)
}

fn entry_with(item: &TimelineItem, me: &UserId, late: Option<&LateEdits>) -> TimelineEntry {
    match item.kind() {
        TimelineItemKind::Event(event) if is_hidden(event.content()) => TimelineEntry::Other,
        TimelineItemKind::Event(event) => {
            let mut entry = event_entry(event, me);
            if let Some(content) = late.and_then(|l| l.newer(event)) {
                entry.content = content;
            }
            TimelineEntry::Event(Box::new(entry))
        }
        TimelineItemKind::Virtual(VirtualTimelineItem::DateDivider(ts)) => {
            TimelineEntry::DateDivider { timestamp_ms: ts.0.into() }
        }
        TimelineItemKind::Virtual(VirtualTimelineItem::ReadMarker) => TimelineEntry::ReadMarker,
        TimelineItemKind::Virtual(VirtualTimelineItem::TimelineStart) => TimelineEntry::TimelineStart,
        #[allow(unreachable_patterns)]
        _ => TimelineEntry::Other,
    }
}

/// Which space a room is in: worth nothing in its timeline, the way moving
/// a channel shows nothing on Discord. A cleared one (empty content, which
/// is how moving takes a room out of its old category) can't even be read.
/// Nor are people joining and leaving a call, which the channel list shows.
fn is_hidden(content: &TimelineItemContent) -> bool {
    use matrix_sdk::ruma::events::StateEventType;
    match content {
        TimelineItemContent::OtherState(s) => match s.content() {
            AnyOtherStateEventContentChange::SpaceParent(_) => true,
            AnyOtherStateEventContentChange::_Custom { event_type } => event_type == crate::calls::MEMBER_EVENT,
            _ => false,
        },
        TimelineItemContent::FailedToParseState { event_type, .. } => {
            *event_type == StateEventType::SpaceParent || event_type.to_string() == crate::calls::MEMBER_EVENT
        }
        _ => false,
    }
}

/// Display name and avatar, once loaded.
pub(crate) fn profile(profile: &TimelineDetails<Profile>) -> (Option<String>, Option<String>) {
    match profile {
        TimelineDetails::Ready(p) => (p.display_name.clone(), p.avatar_url.as_ref().map(|u| u.to_string())),
        _ => (None, None),
    }
}

/// The link previews bundled in a message, or in its latest edit.
fn bundled_previews(event: &EventTimelineItem) -> Option<Vec<crate::link_preview::LinkPreview>> {
    let (raw, edit) = match event.latest_edit_json() {
        Some(raw) => (raw, true),
        None => (event.original_json()?, false),
    };
    // Most messages have none: skip parsing them again on every change.
    if !raw.json().get().contains(crate::link_preview::BUNDLED) {
        return None;
    }
    let json: serde_json::Value = raw.deserialize_as().ok()?;
    let content = if edit { &json["content"]["m.new_content"] } else { &json["content"] };
    crate::link_preview::bundled(content)
}

/// Where a forwarded message came from.
fn forwarded(event: &EventTimelineItem) -> Option<crate::forward::Forwarded> {
    let raw = event.original_json()?;
    // Most messages aren't: skip parsing them again on every change.
    let text = raw.json().get();
    if !text.contains(crate::forward::FORWARD_INFO) && !text.contains("m.forwarded") {
        return None;
    }
    let json: serde_json::Value = raw.deserialize_as().ok()?;
    crate::forward::Forwarded::of(&json["content"])
}

/// A poll's start content, for what the timeline doesn't keep of it.
fn poll_content(event: &EventTimelineItem) -> Option<serde_json::Value> {
    let raw = event.original_json()?;
    let text = raw.json().get();
    if !text.contains(crate::polls::ENDS) && !text.contains(crate::anonymous_polls::ANONYMOUS) {
        return None;
    }
    let mut json: serde_json::Value = raw.deserialize_as().ok()?;
    Some(json["content"].take())
}

/// The anonymous poll a message is ([`crate::polls::anonymous_of`]).
fn anonymous_poll(event: &EventTimelineItem) -> Option<crate::polls::Poll> {
    let raw = event.original_json()?;
    if !raw.json().get().contains(crate::anonymous_polls::ANONYMOUS) {
        return None;
    }
    let json: serde_json::Value = raw.deserialize_as().ok()?;
    if json["type"] != "m.room.message" {
        return None;
    }
    crate::polls::anonymous_of(&json["content"])
}

/// The checklist a message is, as last edited.
fn checklist(event: &EventTimelineItem) -> Option<crate::checklists::Checklist> {
    let (raw, edit) = match event.latest_edit_json() {
        Some(raw) => (raw, true),
        None => (event.original_json()?, false),
    };
    if !raw.json().get().contains(crate::checklists::FIELD) {
        return None;
    }
    let json: serde_json::Value = raw.deserialize_as().ok()?;
    crate::checklists::of(if edit { &json["content"]["m.new_content"] } else { &json["content"] })
}

/// The group a message looks for, as last edited.
fn lfg(event: &EventTimelineItem) -> Option<crate::lfg::Group> {
    let (raw, edit) = match event.latest_edit_json() {
        Some(raw) => (raw, true),
        None => (event.original_json()?, false),
    };
    if !raw.json().get().contains(crate::lfg::FIELD) {
        return None;
    }
    let json: serde_json::Value = raw.deserialize_as().ok()?;
    crate::lfg::of(if edit { &json["content"]["m.new_content"] } else { &json["content"] })
}

/// The game server status card a message is, as last edited.
fn game_server(event: &EventTimelineItem) -> Option<crate::game_servers::GameServerStatus> {
    let (raw, edit) = match event.latest_edit_json() {
        Some(raw) => (raw, true),
        None => (event.original_json()?, false),
    };
    if !raw.json().get().contains(crate::game_servers::FIELD) {
        return None;
    }
    let json: serde_json::Value = raw.deserialize_as().ok()?;
    crate::game_servers::of(if edit { &json["content"]["m.new_content"] } else { &json["content"] })
}

/// The server event a message announces, unless it's been edited into
/// something else.
fn event_announcement(event: &EventTimelineItem) -> Option<EntryContent> {
    if event.latest_edit_json().is_some() {
        return None;
    }
    let raw = event.original_json()?;
    if !raw.json().get().contains(crate::server_events::ANNOUNCEMENT) {
        return None;
    }
    let json: serde_json::Value = raw.deserialize_as().ok()?;
    let (server_id, id) = crate::server_events::announced(&json["content"])?;
    let body = json["content"]["body"].as_str().unwrap_or_default().to_owned();
    Some(EntryContent::EventAnnouncement { server_id, event: id, body })
}

/// The GIF a message is, unless it's been edited into something else.
fn gif(event: &EventTimelineItem) -> Option<crate::gifs::ExternalGif> {
    if event.latest_edit_json().is_some() {
        return None;
    }
    let raw = event.original_json()?;
    // Most messages aren't: skip parsing them again on every change.
    if !raw.json().get().contains(crate::gifs::FIELD) {
        return None;
    }
    let json: serde_json::Value = raw.deserialize_as().ok()?;
    crate::gifs::ExternalGif::of(&json["content"])
}

/// Where alt text goes in a picture's content, as [MSC3552] has it.
///
/// [MSC3552]: https://github.com/matrix-org/matrix-spec-proposals/pull/3552
pub(crate) const ALT_TEXT: &str = "org.matrix.msc1767.alt_text";
const TEXT_BLOCK: &str = "org.matrix.msc1767.text";

/// `alt` as a picture's content carries it.
pub(crate) fn alt_text_content(alt: &str) -> serde_json::Value {
    serde_json::json!({ TEXT_BLOCK: [{ "body": alt }] })
}

/// The alt text in a picture's `content`, if any.
pub(crate) fn alt_text_of(content: &serde_json::Value) -> Option<String> {
    let block = &content[ALT_TEXT];
    let texts = block[TEXT_BLOCK].as_array().or_else(|| block["m.text"].as_array())?;
    // Plain text first, as the proposal's text blocks list it.
    let text = texts
        .iter()
        .find(|t| t["mimetype"].as_str().is_none_or(|m| m == "text/plain"))
        .or(texts.first())?;
    text["body"].as_str().map(str::trim).filter(|t| !t.is_empty()).map(str::to_owned)
}

/// A picture's content with its alt text, from its latest edit or itself.
fn with_alt(mut content: EntryContent, event: &EventTimelineItem) -> EntryContent {
    if let EntryContent::Media { kind: MediaKind::Image, alt, .. } = &mut content {
        let (raw, edit) = match event.latest_edit_json() {
            Some(raw) => (raw, true),
            None => match event.original_json() {
                Some(raw) => (raw, false),
                None => return content,
            },
        };
        // Most pictures have none: skip parsing them again on every change.
        if raw.json().get().contains(ALT_TEXT)
            && let Ok(json) = raw.deserialize_as::<serde_json::Value>()
        {
            *alt = alt_text_of(if edit { &json["content"]["m.new_content"] } else { &json["content"] });
        }
    }
    content
}

fn event_entry(event: &EventTimelineItem, me: &UserId) -> EventEntry {
    let gone = disappearing(event);
    let (sender_name, sender_avatar) = profile(event.sender_profile());
    let msg_like = event.content().as_msglike();
    let who = display_name(event.sender(), sender_name.as_deref());

    EventEntry {
        id: event.identifier().into(),
        sender: event.sender().to_string(),
        sender_name,
        sender_avatar,
        timestamp_ms: event.timestamp().0.into(),
        is_own: event.is_own(),
        editable: event.is_editable() && anonymous_poll(event).is_none() && checklist(event).is_none() && lfg(event).is_none(),
        can_reply: event.can_be_replied_to(),
        highlighted: event.is_highlighted(),
        content: match msg_like.map(|m| &m.kind) {
            Some(MsgLikeKind::Poll(p)) => EntryContent::Poll(crate::polls::of(p, me, poll_content(event).as_ref())),
            _ => match (anonymous_poll(event), event_announcement(event)) {
                (Some(poll), _) => EntryContent::Poll(poll),
                (None, _) if let Some(list) = checklist(event) => EntryContent::Checklist(list),
                (None, _) if let Some(group) = lfg(event) => EntryContent::Lfg(group),
                (None, _) if let Some(status) = game_server(event) => EntryContent::GameServer(status),
                (None, Some(announcement)) => announcement,
                (None, None) => gif(event).map_or_else(
                    || with_alt(content(event.content(), event.contains_only_emojis(), &who), event),
                    EntryContent::Gif,
                ),
            },
        },
        reactions: in_order(event.reactions(), me),
        reply_to: msg_like.and_then(|m| m.in_reply_to.as_ref()).map(|r| {
            let (sender, sender_name, body) = match &r.event {
                TimelineDetails::Ready(e) => (
                    Some(e.sender.to_string()),
                    profile(&e.sender_profile).0,
                    Some(summary(&e.content, &display_name(&e.sender, None))),
                ),
                _ => (None, None, None),
            };
            ReplyPreview { event_id: r.event_id.to_string(), sender, sender_name, body }
        }),
        thread: msg_like.and_then(|m| m.thread_summary.as_ref()).map(|t| ThreadSummary {
            replies: t.num_replies,
            latest: match &t.latest_event {
                TimelineDetails::Ready(e) => {
                    let (name, avatar) = profile(&e.sender_profile);
                    Some(ThreadEvent {
                        event_id: match &e.identifier {
                            TimelineEventItemId::EventId(id) => id.to_string(),
                            TimelineEventItemId::TransactionId(id) => id.to_string(),
                        },
                        sender: e.sender.to_string(),
                        body: summary(&e.content, &display_name(&e.sender, name.as_deref())),
                        sender_name: name,
                        sender_avatar: avatar,
                        timestamp_ms: e.timestamp.0.into(),
                    })
                }
                _ => None,
            },
        }),
        send_state: match event.send_state() {
            None | Some(EventSendState::Sent { .. }) => SendState::Sent,
            Some(EventSendState::NotSentYet { progress }) => {
                let p = progress.as_ref().map(|p| &p.progress);
                SendState::Sending {
                    sent: p.map_or(0, |p| p.current as u64),
                    total: p.map_or(0, |p| p.total as u64),
                }
            }
            Some(EventSendState::SendingFailed { error, is_recoverable }) => {
                let message = crate::identity_warnings::send_failure(error)
                    .map_or_else(|| error.to_string(), str::to_owned);
                SendState::Failed { message, recoverable: *is_recoverable }
            }
        },
        read_by: read_by(event, me),
        bundled_previews: bundled_previews(event),
        forwarded: forwarded(event),
        shield: shield(event),
        status: sender_status(event),
        local_time: sender_local_time(event),
        playing: sender_playing(event),
        lang: message_lang(event),
        expires_ms: gone.0,
        view_once: gone.1,
        prompts: prompts(event).map(|p| p.for_user(me.as_str())),
    }
}

/// A bot's prompts on a message, as its latest edit has them.
fn prompts(event: &EventTimelineItem) -> Option<crate::prompts::Prompts> {
    let raw = event.latest_edit_json().or_else(|| event.original_json())?;
    // Most messages have none: skip parsing them again on every change.
    let text = raw.json().get();
    if !text.contains(crate::prompts::PROMPTS)
        && !text.contains("\"m.prompts\"")
        && !text.contains(crate::prompts::BUTTONS)
        && !text.contains("\"m.buttons\"")
    {
        return None;
    }
    let json: serde_json::Value = raw.deserialize_as().ok()?;
    let content = &json["content"];
    crate::prompts::of(match &content["m.new_content"] {
        new if new.is_object() => new,
        _ => content,
    })
}

/// The sender's status as the message first carried it: an edit keeps it.
fn sender_status(event: &EventTimelineItem) -> Option<crate::message_status::MessageStatus> {
    let raw = event.original_json()?;
    // Most messages carry none: skip parsing them again on every change.
    if !raw.json().get().contains(crate::message_status::FIELD) {
        return None;
    }
    let json: serde_json::Value = raw.deserialize_as().ok()?;
    crate::message_status::MessageStatus::of(&json["content"])
}

/// The sender's local time as the message first carried it.
fn sender_local_time(event: &EventTimelineItem) -> Option<crate::message_time::LocalTime> {
    let raw = event.original_json()?;
    if !raw.json().get().contains(crate::message_time::FIELD) {
        return None;
    }
    let json: serde_json::Value = raw.deserialize_as().ok()?;
    crate::message_time::LocalTime::of(&json["content"])
}

/// What the sender was playing as the message first carried it.
fn sender_playing(event: &EventTimelineItem) -> Vec<crate::activity::Activity> {
    let Some(raw) = event.original_json() else { return Vec::new() };
    if !raw.json().get().contains(crate::activity::MESSAGE_FIELD) {
        return Vec::new();
    }
    raw.deserialize_as::<serde_json::Value>()
        .map(|json| crate::activity::on_message(&json["content"]))
        .unwrap_or_default()
}

/// When a message goes, and whether it opens once; see
/// [`crate::disappearing`].
fn disappearing(event: &EventTimelineItem) -> (Option<u64>, bool) {
    let Some(raw) = event.original_json() else { return (None, false) };
    let text = raw.json().get();
    if !text.contains(crate::disappearing::AFTER) && !text.contains(crate::disappearing::VIEW_ONCE) {
        return (None, false);
    }
    let Ok(json) = raw.deserialize_as::<serde_json::Value>() else { return (None, false) };
    (crate::disappearing::expires(&json["content"]), crate::disappearing::is_view_once(&json["content"]))
}

/// The language the sender's device found the message in as it was sent.
fn message_lang(event: &EventTimelineItem) -> Option<String> {
    let raw = event.original_json()?;
    if !raw.json().get().contains(crate::message_lang::FIELD) {
        return None;
    }
    let json: serde_json::Value = raw.deserialize_as().ok()?;
    crate::message_lang::of(&json["content"])
}

fn read_by(event: &EventTimelineItem, me: &UserId) -> Vec<String> {
    let mut receipts: Vec<_> = event
        .read_receipts()
        .iter()
        .filter(|(user, _)| *user != me && *user != event.sender())
        .collect();
    receipts.sort_by_key(|(_, r)| std::cmp::Reverse(r.ts));
    receipts.into_iter().map(|(user, _)| user.to_string()).collect()
}

/// A display name, falling back to the localpart of the user ID.
pub(crate) fn display_name(user: &UserId, name: Option<&str>) -> String {
    name.filter(|n| !n.trim().is_empty()).map_or_else(|| user.localpart().to_owned(), str::to_owned)
}

/// One-line summary of any content, for reply previews.
pub(crate) fn summary(content: &TimelineItemContent, who: &str) -> String {
    match self::content(content, false, who) {
        EntryContent::Text { body, .. } => body,
        EntryContent::Media { caption: Some(caption), .. } => caption,
        EntryContent::Media { filename, .. } => filename,
        EntryContent::Gallery { caption: Some(caption), .. } => caption,
        EntryContent::Gallery { items, .. } => gallery_summary(&items),
        EntryContent::Sticker { body, .. } => body,
        EntryContent::Gif(gif) => gif.summary(),
        EntryContent::Poll(poll) => poll.question,
        EntryContent::Checklist(list) => list.title,
        EntryContent::Lfg(group) => format!("Looking for group: {}", group.game),
        EntryContent::GameServer(status) => status.name,
        EntryContent::Location(place) => crate::location::summary(&place),
        EntryContent::EventAnnouncement { body, .. } => body.lines().next().unwrap_or_default().to_owned(),
        EntryContent::VerificationRequest { .. } => "Asked to verify".into(),
        EntryContent::Redacted => "Message deleted".into(),
        EntryContent::UnableToDecrypt { .. } => "Unable to decrypt".into(),
        EntryContent::Notice { text, .. } => text,
        EntryContent::Joined => format!("{who} joined"),
        EntryContent::Unsupported { description } => description,
    }
}

struct MediaParts<'a> {
    filename: &'a str,
    caption: Option<&'a str>,
    caption_html: Option<&'a matrix_sdk::ruma::events::room::message::FormattedBody>,
    source: &'a MediaSource,
    bytes: Option<UInt>,
    dims: Option<(u32, u32)>,
    mimetype: Option<&'a str>,
    duration: Option<std::time::Duration>,
    thumbnail: Option<&'a MediaSource>,
    animated: bool,
    voice: bool,
    waveform: Option<Vec<u16>>,
}

/// What a message of `msgtype` shows, as first sent.
pub(crate) fn content_of(msgtype: &MessageType) -> EntryContent {
    message_content(msgtype, false, false)
}

/// What a message of `msgtype` shows.
fn message_content(msgtype: &MessageType, edited: bool, emoji_only: bool) -> EntryContent {
    let text = |body: &str, formatted: Option<&matrix_sdk::ruma::events::room::message::FormattedBody>, emote, notice| {
        EntryContent::Text {
            body: body.to_owned(),
            html: formatted.filter(|f| f.format == MessageFormat::Html).map(|f| f.body.clone()),
            emote,
            notice,
            edited,
            emoji_only,
            // Bots' notices don't set anything off.
            effect: (!notice).then(|| Effect::of_emoji(body)).flatten().map(|e| e.name().to_owned()),
        }
    };
    let dims = |w: Option<_>, h: Option<_>| match (w, h) {
        (Some(w), Some(h)) => Some((u32::try_from(w).unwrap_or(0), u32::try_from(h).unwrap_or(0))),
        _ => None,
    };
    match msgtype {
        MessageType::Text(t) => text(&t.body, t.formatted.as_ref(), false, false),
        MessageType::Emote(t) => text(&t.body, t.formatted.as_ref(), true, false),
        MessageType::Notice(t) => text(&t.body, t.formatted.as_ref(), false, true),
        MessageType::VerificationRequest(r) => EntryContent::VerificationRequest { to: r.to.to_string() },
        MessageType::Image(i) => media(
            MediaKind::Image,
            MediaParts {
                filename: i.filename(),
                caption: i.caption(),
                caption_html: i.formatted_caption(),
                source: &i.source,
                bytes: i.info.as_ref().and_then(|i| i.size),
                dims: i.info.as_ref().and_then(|i| dims(i.width, i.height)),
                mimetype: i.info.as_ref().and_then(|i| i.mimetype.as_deref()),
                duration: None,
                thumbnail: i.info.as_ref().and_then(|i| i.thumbnail_source.as_ref()),
                animated: i.info.as_ref().and_then(|i| i.is_animated) == Some(true),
                voice: false,
                waveform: None,
            },
        ),
        MessageType::Video(v) => media(
            MediaKind::Video,
            MediaParts {
                filename: v.filename(),
                caption: v.caption(),
                caption_html: v.formatted_caption(),
                source: &v.source,
                bytes: v.info.as_ref().and_then(|i| i.size),
                dims: v.info.as_ref().and_then(|i| dims(i.width, i.height)),
                mimetype: v.info.as_ref().and_then(|i| i.mimetype.as_deref()),
                duration: v.info.as_ref().and_then(|i| i.duration),
                thumbnail: v.info.as_ref().and_then(|i| i.thumbnail_source.as_ref()),
                animated: false,
                voice: false,
                waveform: None,
            },
        ),
        MessageType::Audio(a) => media(
            MediaKind::Audio,
            MediaParts {
                filename: a.filename(),
                caption: a.caption(),
                caption_html: a.formatted_caption(),
                source: &a.source,
                bytes: a.info.as_ref().and_then(|i| i.size),
                dims: None,
                mimetype: a.info.as_ref().and_then(|i| i.mimetype.as_deref()),
                duration: a.info.as_ref().and_then(|i| i.duration).or(a.audio.as_ref().map(|d| d.duration)),
                thumbnail: None,
                animated: false,
                voice: a.voice.is_some(),
                waveform: a.audio.as_ref().filter(|d| !d.waveform.is_empty()).map(|d| {
                    d.waveform.iter().map(|w| u16::try_from(u64::from(w.get())).unwrap_or(1024)).collect()
                }),
            },
        ),
        MessageType::Location(l) => match crate::location::of_message(l) {
            Some(place) => EntryContent::Location(place),
            None => text(&l.body, None, false, false),
        },
        MessageType::File(f) => media(
            MediaKind::File,
            MediaParts {
                filename: f.filename(),
                caption: f.caption(),
                caption_html: f.formatted_caption(),
                source: &f.source,
                bytes: f.info.as_ref().and_then(|i| i.size),
                dims: None,
                mimetype: f.info.as_ref().and_then(|i| i.mimetype.as_deref()),
                duration: None,
                thumbnail: f.info.as_ref().and_then(|i| i.thumbnail_source.as_ref()),
                animated: false,
                voice: false,
                waveform: None,
            },
        ),
        other if other.msgtype() == GALLERY_MSGTYPE => gallery(other, edited),
        // An effect's message type has a text message's fields.
        other => {
            let data = other.data();
            let html = (data.get("format").and_then(|f| f.as_str()) == Some("org.matrix.custom.html"))
                .then(|| data.get("formatted_body").and_then(|b| b.as_str()).map(str::to_owned))
                .flatten();
            let effect = Effect::of_msgtype(other.msgtype()).or_else(|| Effect::of_emoji(other.body()));
            EntryContent::Text {
                body: other.body().to_owned(),
                html: html.filter(|_| effect.is_some()),
                emote: false,
                notice: false,
                edited,
                emoji_only: false,
                effect: effect.map(|e| e.name().to_owned()),
            }
        }
    }
}

/// [MSC4274]'s gallery message type, still unstable.
///
/// [MSC4274]: https://github.com/matrix-org/matrix-spec-proposals/pull/4274
pub(crate) const GALLERY_MSGTYPE: &str = "dm.filament.gallery";

/// A gallery: its `itemtypes` are each an image, video, audio or file
/// message's content with `itemtype` for `msgtype`, read as those are. One
/// that can't be read is left out; with none left it shows as its text.
fn gallery(message: &MessageType, edited: bool) -> EntryContent {
    let data = message.data();
    let items: Vec<GalleryPart> = data
        .get("itemtypes")
        .and_then(|i| i.as_array())
        .into_iter()
        .flatten()
        .filter_map(|item| {
            let mut item = item.as_object()?.clone();
            let itemtype = item.remove("itemtype")?;
            item.insert("msgtype".into(), itemtype);
            let part: MessageType = serde_json::from_value(serde_json::Value::Object(item)).ok()?;
            match message_content(&part, false, false) {
                EntryContent::Media {
                    kind,
                    filename,
                    size,
                    source_json,
                    width,
                    height,
                    mimetype,
                    duration_ms,
                    thumbnail_json,
                    animated,
                    alt,
                    ..
                } => Some(GalleryPart {
                    kind,
                    filename,
                    size,
                    source_json,
                    width,
                    height,
                    mimetype,
                    duration_ms,
                    thumbnail_json,
                    animated,
                    alt,
                }),
                _ => None,
            }
        })
        .collect();
    let body = message.body().trim();
    if items.is_empty() {
        return EntryContent::Text {
            body: body.to_owned(),
            html: None,
            emote: false,
            notice: false,
            edited,
            emoji_only: false,
            effect: None,
        };
    }
    let html = (data.get("format").and_then(|f| f.as_str()) == Some("org.matrix.custom.html"))
        .then(|| data.get("formatted_body").and_then(|b| b.as_str()).map(str::to_owned))
        .flatten();
    let caption = (!body.is_empty()).then(|| body.to_owned());
    EntryContent::Gallery { caption_html: caption.as_ref().and(html), caption, items }
}

/// "3 photos", "2 videos", "4 files": what a gallery without a caption
/// stands for in a reply or a notification.
pub(crate) fn gallery_summary(items: &[GalleryPart]) -> String {
    let n = items.len();
    let all = |kind| items.iter().all(|i| i.kind == kind);
    let what = if all(MediaKind::Image) {
        if n == 1 { "photo" } else { "photos" }
    } else if all(MediaKind::Video) {
        if n == 1 { "video" } else { "videos" }
    } else if n == 1 {
        "file"
    } else {
        "files"
    };
    format!("{n} {what}")
}

fn media(kind: MediaKind, m: MediaParts<'_>) -> EntryContent {
    EntryContent::Media {
        kind,
        filename: m.filename.to_owned(),
        caption: m.caption.map(str::to_owned),
        // The formatted caption only counts with a caption to go with it.
        caption_html: m
            .caption
            .and(m.caption_html)
            .filter(|f| f.format == MessageFormat::Html)
            .map(|f| f.body.clone()),
        size: m.bytes.map(u64::from),
        source_json: serde_json::to_string(m.source).ok(),
        width: m.dims.map(|s| s.0),
        height: m.dims.map(|s| s.1),
        mimetype: m.mimetype.map(str::to_owned),
        duration_ms: m.duration.map(|d| u64::try_from(d.as_millis()).unwrap_or(u64::MAX)),
        thumbnail_json: m.thumbnail.and_then(|t| serde_json::to_string(t).ok()),
        // Senders don't always set the flag, so a GIF counts whatever it says.
        animated: kind == MediaKind::Image
            && (m.animated
                || m.mimetype == Some("image/gif")
                || m.filename.to_ascii_lowercase().ends_with(".gif")),
        voice: m.voice,
        waveform: m.waveform,
        alt: None,
    }
}

fn content(content: &TimelineItemContent, emoji_only: bool, who: &str) -> EntryContent {
    match content {
        TimelineItemContent::MsgLike(m) => match &m.kind {
            MsgLikeKind::Message(msg) => message_content(msg.msgtype(), msg.is_edited(), emoji_only),
            MsgLikeKind::Sticker(s) => {
                let c = s.content();
                EntryContent::Sticker {
                    body: c.body.clone(),
                    source_json: serde_json::to_string(&MediaSource::from(c.source.clone())).ok(),
                    width: c.info.width.and_then(|w| u32::try_from(w).ok()),
                    height: c.info.height.and_then(|h| u32::try_from(h).ok()),
                }
            }
            // Who voted for what needs us: filled in by `event_entry`.
            MsgLikeKind::Poll(p) => EntryContent::Poll(crate::polls::of(p, matrix_sdk::ruma::user_id!("@nobody:invalid"), None)),
            MsgLikeKind::Redacted => EntryContent::Redacted,
            MsgLikeKind::UnableToDecrypt(message) => EntryContent::UnableToDecrypt { reason: undecryptable(message) },
            MsgLikeKind::LiveLocation(state) => EntryContent::Location(crate::location::of_live(state)),
            _ => EntryContent::Unsupported { description: "Unsupported message".into() },
        },
        TimelineItemContent::MembershipChange(m) => {
            let target = m.display_name().unwrap_or_else(|| m.user_id().to_string());
            // Someone else kicking, banning or inviting them: who, and why.
            let done = match m.change() {
                Some(MembershipChange::Kicked) => Some("kicked"),
                Some(MembershipChange::Banned | MembershipChange::KickedAndBanned) => Some("banned"),
                Some(MembershipChange::Unbanned) => Some("unbanned"),
                Some(MembershipChange::Invited) => Some("invited"),
                Some(MembershipChange::InvitationRevoked) => Some("took back the invite of"),
                _ => None,
            };
            if let Some(verb) = done
                && who != target
            {
                let reason = match m.content() {
                    StateEventContentChange::Original { content, .. } => content.reason.as_deref(),
                    _ => None,
                };
                let text = match reason.map(str::trim).filter(|r| !r.is_empty()) {
                    Some(reason) => format!("{who} {verb} {target}: {reason}"),
                    None => format!("{who} {verb} {target}"),
                };
                return EntryContent::Notice { text, room: None };
            }
            if matches!(m.change(), Some(MembershipChange::Joined | MembershipChange::InvitationAccepted)) {
                return EntryContent::Joined;
            }
            let who = target;
            let what = match m.change() {
                Some(MembershipChange::Joined | MembershipChange::InvitationAccepted) => "joined",
                Some(MembershipChange::Left) => "left",
                Some(MembershipChange::Banned | MembershipChange::KickedAndBanned) => "was banned",
                Some(MembershipChange::Unbanned) => "was unbanned",
                Some(MembershipChange::Kicked) => "was kicked",
                Some(MembershipChange::Invited) => "was invited",
                Some(MembershipChange::InvitationRejected) => "declined the invitation",
                Some(MembershipChange::InvitationRevoked) => "had their invitation revoked",
                Some(MembershipChange::Knocked) => "asked to join",
                _ => "updated their membership",
            };
            EntryContent::Notice { text: format!("{who} {what}"), room: None }
        }
        TimelineItemContent::ProfileChange(p) => {
            let text = match p.displayname_change() {
                Some(change) => match (&change.old, &change.new) {
                    (Some(old), Some(new)) => format!("{old} is now known as {new}"),
                    (None, Some(new)) => format!("{who} set their name to {new}"),
                    (Some(old), None) => format!("{old} removed their display name"),
                    (None, None) => format!("{who} updated their profile"),
                },
                None => format!("{who} changed their avatar"),
            };
            EntryContent::Notice { text, room: None }
        }
        TimelineItemContent::OtherState(s) => other_state(s.content(), s.state_key(), who),
        // Empty content takes a room out of a space.
        TimelineItemContent::FailedToParseState { event_type, state_key, .. }
            if *event_type == matrix_sdk::ruma::events::StateEventType::SpaceChild =>
        {
            EntryContent::Notice { text: format!("{who} removed"), room: Some(state_key.clone()) }
        }
        TimelineItemContent::FailedToParseState { event_type, error, .. } => {
            tracing::warn!(%event_type, "couldn't read a state event: {error}");
            EntryContent::Unsupported { description: format!("Unreadable {event_type}: {error}") }
        }
        TimelineItemContent::FailedToParseMessageLike { event_type, error } => {
            tracing::warn!(%event_type, "couldn't read an event: {error}");
            EntryContent::Unsupported { description: format!("Unreadable {event_type}: {error}") }
        }
        _ => EntryContent::Unsupported { description: "Unsupported event".into() },
    }
}

fn other_state(change: &AnyOtherStateEventContentChange, state_key: &str, who: &str) -> EntryContent {
    use AnyOtherStateEventContentChange as S;
    let mut room = None;
    let what = match change {
        S::RoomName(StateEventContentChange::Original { content, .. }) => {
            format!("changed the name to {}", content.name)
        }
        S::RoomName(_) => "removed the name".to_owned(),
        S::RoomTopic(_) => "changed the topic".to_owned(),
        S::RoomAvatar(_) => "changed the icon".to_owned(),
        S::RoomCreate(_) => "created this".to_owned(),
        S::RoomEncryption(_) => "turned on end-to-end encryption".to_owned(),
        S::RoomPowerLevels(_) => "updated roles and permissions".to_owned(),
        S::RoomJoinRules(_) => "changed who can join".to_owned(),
        S::RoomPinnedEvents(StateEventContentChange::Original { content, prev_content }) => {
            let before = prev_content.as_ref().and_then(|p| p.pinned.as_ref()).map_or(0, Vec::len);
            match content.pinned.len().cmp(&before) {
                std::cmp::Ordering::Greater => "pinned a message".to_owned(),
                std::cmp::Ordering::Less => "unpinned a message".to_owned(),
                std::cmp::Ordering::Equal => "changed the pinned messages".to_owned(),
            }
        }
        S::RoomPinnedEvents(_) => "changed the pinned messages".to_owned(),
        S::SpaceChild(change) => {
            room = Some(state_key.to_owned());
            match change {
                StateEventContentChange::Original { content, .. } if !content.via.is_empty() => "added".to_owned(),
                _ => "removed".to_owned(),
            }
        }
        _ => "changed the settings".to_owned(),
    };
    EntryContent::Notice { text: format!("{who} {what}"), room }
}

/// A file to send: one on disk, or bytes such as a pasted image.
#[derive(Debug, Clone)]
pub enum Upload {
    Path(PathBuf),
    Bytes { data: Vec<u8>, filename: String },
}

/// How to send a file.
#[derive(Debug, Clone, Default)]
pub struct UploadOptions {
    /// Send a big picture as a smaller copy; see [`crate::pictures::prepare`].
    pub compress: bool,
    /// What the app found out about a video, which we can't decode here.
    pub video: Option<VideoDetails>,
    /// A picture's description for those who can't see it.
    pub alt_text: Option<String>,
    /// A picture or video that opens once for each person; see
    /// [`crate::disappearing`].
    pub view_once: bool,
}

/// A video's size and length, and a frame from it to show before it plays.
#[derive(Debug, Clone, Default)]
pub struct VideoDetails {
    pub width: Option<u32>,
    pub height: Option<u32>,
    pub duration_ms: Option<u64>,
    /// A picture of one frame (PNG or JPEG).
    pub poster: Option<Vec<u8>>,
}

pub(crate) fn as_thumbnail(p: crate::pictures::Encoded) -> matrix_sdk::attachment::Thumbnail {
    matrix_sdk::attachment::Thumbnail {
        size: UInt::new(p.data.len() as u64).unwrap_or_default(),
        width: p.width.into(),
        height: p.height.into(),
        content_type: p.mime,
        data: p.data,
    }
}

/// The MIME type and event metadata for a file, from its name and, for
/// images, its header (pasted images often come without a useful name).
fn describe(filename: &str, data: &[u8]) -> (mime::Mime, AttachmentInfo) {
    let size = UInt::new(data.len() as u64);
    let dims = imagesize::blob_size(data).ok();
    let sniffed = crate::formats::mime_of(data);
    // An image's header beats its name.
    let mime = sniffed
        .or_else(|| mime_guess::from_path(filename).first())
        .unwrap_or(mime::APPLICATION_OCTET_STREAM);
    let info = match mime.type_() {
        mime::IMAGE => AttachmentInfo::Image(BaseImageInfo {
            width: dims.and_then(|d| UInt::new(d.width as u64)),
            height: dims.and_then(|d| UInt::new(d.height as u64)),
            size,
            is_animated: (mime == mime::IMAGE_GIF).then_some(true),
            ..Default::default()
        }),
        mime::VIDEO => AttachmentInfo::Video(BaseVideoInfo { size, ..Default::default() }),
        mime::AUDIO => AttachmentInfo::Audio(BaseAudioInfo { size, ..Default::default() }),
        _ => AttachmentInfo::File(BaseFileInfo { size }),
    };
    (mime, info)
}

/// What a timeline is for, which decides what it shows.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TimelineKind {
    /// A DM or a room outside any server: everything.
    Standalone,
    /// A channel in a server: joins, leaves, profile changes and changes to
    /// roles and permissions are left out, because the server's activity
    /// feed shows each of them once.
    ServerChannel,
    /// A server's space room, shown as its activity feed.
    ServerActivity,
    /// A server's welcome channel: a channel that shows who joined, as
    /// Discord's system channel does, but not who left or renamed.
    WelcomeChannel,
}

fn is_member_noise(event: &AnySyncTimelineEvent) -> bool {
    let AnySyncTimelineEvent::State(AnySyncStateEvent::RoomMember(SyncStateEvent::Original(ev))) = event else {
        return false;
    };
    matches!(
        ev.membership_change(),
        MemberChange::Joined
            | MemberChange::Left
            | MemberChange::InvitationAccepted
            | MemberChange::ProfileChanged { .. }
            | MemberChange::None
    )
}

/// A change to roles and permissions, which saving a server's roles writes
/// into every channel's power levels at once: the server's activity feed
/// shows it, once, rather than every channel.
fn is_permissions_noise(event: &AnySyncTimelineEvent) -> bool {
    matches!(event, AnySyncTimelineEvent::State(AnySyncStateEvent::RoomPowerLevels(_)))
}

/// A message sent with an [effect](crate::effects), not an edit to one:
/// its message type is Element's own, which the SDK's filter leaves out,
/// so it showed while it was being sent and then never again.
fn is_effect(event: &AnySyncTimelineEvent) -> bool {
    use matrix_sdk::ruma::events::room::message::Relation;
    use matrix_sdk::ruma::events::{AnySyncMessageLikeEvent, SyncMessageLikeEvent};

    let AnySyncTimelineEvent::MessageLike(AnySyncMessageLikeEvent::RoomMessage(SyncMessageLikeEvent::Original(m))) = event else {
        return false;
    };
    Effect::of_msgtype(m.content.msgtype.msgtype()).is_some() && !matches!(m.content.relates_to, Some(Relation::Replacement(_)))
}

/// What any timeline shows: the SDK's choice, and effects.
fn shown(event: &AnySyncTimelineEvent, rules: &RoomVersionRules) -> bool {
    is_effect(event) || default_event_filter(event, rules)
}

fn server_channel_filter(event: &AnySyncTimelineEvent, rules: &RoomVersionRules) -> bool {
    !is_member_noise(event) && !is_permissions_noise(event) && shown(event, rules)
}

fn is_join(event: &AnySyncTimelineEvent) -> bool {
    let AnySyncTimelineEvent::State(AnySyncStateEvent::RoomMember(SyncStateEvent::Original(ev))) = event else {
        return false;
    };
    matches!(ev.membership_change(), MemberChange::Joined | MemberChange::InvitationAccepted)
}

fn welcome_channel_filter(event: &AnySyncTimelineEvent, rules: &RoomVersionRules) -> bool {
    (is_join(event) || !is_member_noise(event)) && !is_permissions_noise(event) && shown(event, rules)
}

/// A room's live timeline.
pub struct RoomTimeline {
    timeline: Arc<Timeline>,
    me: OwnedUserId,
    /// The root of the thread this is the timeline of, rather than the channel's.
    thread: Option<OwnedEventId>,
    /// Around an older message rather than live: reading it marks nothing read.
    focused: bool,
    /// The last event a channel's read receipt went to, to skip repeats.
    last_read: std::sync::Mutex<Option<OwnedEventId>>,
    /// Super reactions found per message, with how many reactions it had then.
    supers: std::sync::Mutex<std::collections::HashMap<OwnedEventId, (usize, Vec<crate::super_reactions::SuperReaction>)>>,
    /// Edit histories asked for, with the latest edit each was found with.
    edit_histories: std::sync::Mutex<std::collections::HashMap<OwnedEventId, EditHistory>>,
    privacy: Arc<crate::privacy::Privacy>,
    /// The threads we follow: replying in one follows it.
    follows: Option<Arc<crate::thread_follows::ThreadFollows>>,
    /// Opened around an older message: the edits it misses, and what
    /// listens for them.
    late: Option<(Arc<LateEdits>, AbortOnDrop)>,
    /// Our status, for our messages to carry; see [`crate::message_status`].
    own_status: Arc<crate::message_status::OwnStatus>,
    activity: Option<Arc<crate::activity::ActivityHub>>,
    /// Told of messages sent before we joined, to ask for their keys.
    history: Option<Arc<crate::history_share::HistoryShare>>,
    /// Asked to look for a room's bridge when a message is refused as not
    /// from its sender.
    bridges: Option<Arc<crate::bridged_rooms::BridgedRooms>>,
    /// Our state that sync doesn't bring: the room's disappearing timer.
    room_state: Arc<crate::room_state::RoomState>,
}

/// A message's versions, with the latest edit they were found with.
type EditHistory = (Option<String>, Vec<EditVersion>);

/// One version of an edited message: the original or an edit.
#[derive(Clone, Debug)]
pub struct EditVersion {
    pub timestamp_ms: u64,
    pub content: EntryContent,
}

impl EditVersion {
    /// The version `event` gives, with `content` what it says (an edit's
    /// new content); none for one that isn't a message, or was undecryptable.
    fn of(event: &serde_json::Value, content: &serde_json::Value) -> Option<Self> {
        let msgtype: MessageType = serde_json::from_value(content.clone()).ok()?;
        Some(Self {
            timestamp_ms: event["origin_server_ts"].as_u64().unwrap_or_default(),
            content: message_content(&msgtype, false, false),
        })
    }
}

/// Stops a task when dropped.
struct AbortOnDrop(tokio::task::JoinHandle<()>);

impl Drop for AbortOnDrop {
    fn drop(&mut self) {
        self.0.abort();
    }
}

/// Listens to `room`'s events for the edits a timeline opened around an
/// older message misses.
async fn follow_late_edits(room: &Room) -> Result<(Arc<LateEdits>, AbortOnDrop)> {
    use matrix_sdk::event_cache::RoomEventCacheUpdate;

    let late = Arc::new(LateEdits::new());
    let client = room.client();
    let events = client.event_cache().ok_or_else(|| Error::Timeline("no event cache".into()))?;
    let (cache, handles) = events.room(room.room_id()).await.map_err(|e| Error::Timeline(e.to_string()))?;
    let (_, mut updates) = cache.subscribe().await.map_err(|e| Error::Timeline(e.to_string()))?;
    let noting = late.clone();
    let task = tokio::spawn(async move {
        let _handles = handles;
        loop {
            match updates.recv().await {
                Ok(RoomEventCacheUpdate::UpdateTimelineEvents(update)) => {
                    for d in update.diffs {
                        match d {
                            VectorDiff::Append { values } | VectorDiff::Reset { values } => {
                                values.iter().for_each(|e| noting.note(e))
                            }
                            VectorDiff::PushFront { value }
                            | VectorDiff::PushBack { value }
                            | VectorDiff::Insert { value, .. }
                            | VectorDiff::Set { value, .. } => noting.note(&value),
                            _ => {}
                        }
                    }
                }
                Ok(_) | Err(RecvError::Lagged(_)) => {}
                Err(RecvError::Closed) => break,
            }
        }
    });
    Ok((late, AbortOnDrop(task)))
}

impl RoomTimeline {
    /// How many bytes `text`, sent here, would be over the server's limit
    /// on a message; 0 when it fits. See [`crate::limits::message_over`].
    pub fn message_over(&self, text: &str) -> u64 {
        crate::limits::message_over(text, self.timeline.room().encryption_state().is_encrypted())
    }

    /// The room's live timeline, or with `thread` (a root event ID) that
    /// thread's. Replies in threads stay out of the live timeline; their
    /// root shows a [`ThreadSummary`] instead.
    pub async fn open(room: &Room, kind: TimelineKind, thread: Option<&str>) -> Result<Self> {
        let thread = thread.map(OwnedEventId::try_from).transpose()?;
        let focus = match &thread {
            Some(root) => TimelineFocus::Thread { thread_id: root.clone() },
            None => TimelineFocus::Live { hide_threaded_events: true },
        };
        Self::build(room, kind, focus, thread, false).await
    }

    /// The room's history around `event_id`, for a message too old to page
    /// back to. Loads further with [`Self::paginate_back`] and
    /// [`Self::paginate_forward`]; new messages don't arrive in it.
    pub async fn open_around(room: &Room, kind: TimelineKind, event_id: &str) -> Result<Self> {
        let focus = TimelineFocus::Event {
            target: OwnedEventId::try_from(event_id)?,
            num_context_events: 40,
            thread_mode: TimelineEventFocusThreadMode::Automatic { hide_threaded_events: true },
        };
        let mut timeline = Self::build(room, kind, focus, None, true).await?;
        timeline.late = Some(follow_late_edits(room).await?);
        Ok(timeline)
    }

    /// The room's pinned messages, oldest first. Pinning and unpinning
    /// update it; reading it marks nothing read.
    pub async fn open_pinned(room: &Room, kind: TimelineKind) -> Result<Self> {
        Self::build(room, kind, TimelineFocus::PinnedEvents, None, true).await
    }

    async fn build(
        room: &Room,
        kind: TimelineKind,
        focus: TimelineFocus,
        thread: Option<OwnedEventId>,
        focused: bool,
    ) -> Result<Self> {
        let builder = room.timeline_builder().with_focus(focus);
        let builder = match kind {
            TimelineKind::ServerChannel => builder.event_filter(server_channel_filter),
            TimelineKind::WelcomeChannel => builder.event_filter(welcome_channel_filter),
            TimelineKind::Standalone | TimelineKind::ServerActivity => builder.event_filter(shown),
        };
        let timeline = Arc::new(builder.build().await.map_err(|e| Error::Timeline(e.to_string()))?);
        // Senders' names and pictures come from the room's members, which a
        // lazily loaded room may not have: a bridge's users showed as their
        // IDs. Asked for once in the background, as Element X does; the room
        // keeps them after.
        let fetching = Arc::downgrade(&timeline);
        tokio::spawn(async move {
            if let Some(timeline) = fetching.upgrade() {
                timeline.fetch_members().await;
            }
        });
        Ok(Self {
            timeline,
            me: room.own_user_id().to_owned(),
            thread,
            focused,
            last_read: std::sync::Mutex::new(None),
            supers: Default::default(),
            edit_histories: Default::default(),
            privacy: Default::default(),
            follows: None,
            late: None,
            own_status: Default::default(),
            activity: None,
            history: None,
            bridges: None,
            room_state: Default::default(),
        })
    }

    /// Follow `privacy` for receipts, typing notices and link previews,
    /// rather than the defaults.
    pub fn with_privacy(mut self, privacy: Arc<crate::privacy::Privacy>) -> Self {
        self.privacy = privacy;
        self
    }

    /// Our status as the session knows it, and what we're playing, for our
    /// messages to carry.
    pub fn with_own_status(
        mut self,
        own_status: Arc<crate::message_status::OwnStatus>,
        activity: Arc<crate::activity::ActivityHub>,
    ) -> Self {
        self.own_status = own_status;
        self.activity = Some(activity);
        self
    }

    /// Messages sent before we joined are asked for from who was there.
    pub fn with_room_state(mut self, state: Arc<crate::room_state::RoomState>) -> Self {
        self.room_state = state;
        self
    }

    pub fn with_history(mut self, history: Arc<crate::history_share::HistoryShare>) -> Self {
        self.history = Some(history);
        self
    }

    /// Look for the room's bridge when its messages are refused as not from
    /// their senders, and try them again once it's known.
    pub fn with_bridges(mut self, bridges: Arc<crate::bridged_rooms::BridgedRooms>) -> Self {
        self.bridges = Some(bridges);
        self
    }

    pub fn with_follows(mut self, follows: Arc<crate::thread_follows::ThreadFollows>) -> Self {
        self.follows = Some(follows);
        self
    }

    /// Current entries plus a stream of batched diffs.
    pub async fn subscribe(&self) -> (Vec<TimelineEntry>, impl Stream<Item = Vec<EntryDiff>> + use<>) {
        enum Update {
            Diffs(Vec<VectorDiff<Arc<TimelineItem>>>),
            Edited(OwnedEventId),
            /// Why locked messages stay so, newly known.
            Unsendable,
            /// The room's bridge, newly known: its refused messages can be
            /// tried again.
            Bridged,
            /// These people's devices changed (one verified since, say): their
            /// refused messages can be tried again.
            Devices(std::collections::HashSet<OwnedUserId>),
        }
        let (items, stream) = self.timeline.subscribe().await;
        let me = self.me.clone();
        let late = self.late.as_ref().map(|(l, _)| l.clone());
        let locked = self.history.clone().map(|h| (h, self.timeline.room().clone()));
        if let Some((history, room)) = &locked {
            for item in &items {
                note_locked(history, room, item);
            }
        }
        // Refused for a device that may have been verified while we were
        // away (a bot's, signed by the box's key signer, say): tried again
        // once now, as no change to it will come.
        if items.iter().any(|item| untrusted(item)) {
            retry_locked(self.timeline.clone(), None);
        }
        let bridges = self.bridges.clone().map(|b| (b, self.timeline.room().clone()));
        if let Some((bridges, room)) = &bridges
            && items.iter().any(|item| refused(item))
        {
            bridges.look(room);
        }
        let fix = {
            let locked = locked.clone();
            move |entry: &mut TimelineEntry| {
                if let Some((history, room)) = &locked {
                    with_unsendable(entry, history, room.room_id());
                }
            }
        };
        let mut first = entries(items.clone(), &me, late.as_deref());
        first.iter_mut().for_each(&fix);
        let room_id = self.timeline.room().room_id().to_owned();
        let unsendable = futures_util::stream::unfold(locked.as_ref().map(|(h, _)| h.changes()), move |rx| {
            let room_id = room_id.clone();
            async move {
                let mut rx = rx?;
                loop {
                    match rx.recv().await {
                        Ok(room) if room == room_id => return Some((Update::Unsendable, Some(rx))),
                        Ok(_) | Err(RecvError::Lagged(_)) => continue,
                        Err(RecvError::Closed) => return None,
                    }
                }
            }
        });
        let bridged = futures_util::stream::unfold(
            bridges.as_ref().map(|(b, room)| (b.changes(), room.room_id().to_owned())),
            |state| async move {
                let (mut rx, room_id) = state?;
                loop {
                    match rx.recv().await {
                        Ok(room) if room == room_id => return Some((Update::Bridged, Some((rx, room_id)))),
                        Ok(_) | Err(RecvError::Lagged(_)) => continue,
                        Err(RecvError::Closed) => return None,
                    }
                }
            },
        );
        let timeline = self.timeline.clone();
        let keep_shown = late.is_some() || locked.is_some();
        // Edits to messages it has, as they come: the item it's at, again.
        let edited = futures_util::stream::unfold(late.as_ref().map(|l| l.changed.subscribe()), |rx| async move {
            let mut rx = rx?;
            loop {
                match rx.recv().await {
                    Ok(id) => return Some((Update::Edited(id), Some(rx))),
                    Err(RecvError::Lagged(_)) => continue,
                    Err(RecvError::Closed) => return None,
                }
            }
        });
        // Devices changing, such as a bot's being signed after its messages
        // were refused as from a device its owner hadn't verified.
        let devices = self.timeline.room().client().encryption().devices_stream().await.ok().map(Box::pin);
        let devices = futures_util::stream::unfold(devices, |stream| async move {
            let mut stream = stream?;
            loop {
                let updates = stream.next().await?;
                let users: std::collections::HashSet<OwnedUserId> =
                    updates.new.keys().chain(updates.changed.keys()).cloned().collect();
                if !users.is_empty() {
                    return Some((Update::Devices(users), Some(stream)));
                }
            }
        });
        let mut shown = items;
        let updates = futures_util::stream::select(stream.map(Update::Diffs), edited);
        let unsendable = futures_util::stream::select(futures_util::stream::select(unsendable, bridged), devices);
        let stream = futures_util::stream::select(updates, unsendable)
            .map(move |update| match update {
                Update::Diffs(diffs) => diffs
                    .into_iter()
                    .map(|d| {
                        if let Some((history, room)) = &locked {
                            for item in added(&d) {
                                note_locked(history, room, item);
                            }
                        }
                        if let Some((bridges, room)) = &bridges
                            && added(&d).into_iter().any(|item| refused(item))
                        {
                            bridges.look(room);
                        }
                        if keep_shown {
                            d.clone().apply(&mut shown);
                        }
                        let mut d = diff(d, &me, late.as_deref());
                        d.entries_mut().into_iter().for_each(&fix);
                        d
                    })
                    .collect(),
                Update::Edited(id) => shown
                    .iter()
                    .position(|i| i.as_event().and_then(|e| e.event_id()) == Some(&id))
                    .map(|index| {
                        let mut value = entry_with(&shown[index], &me, late.as_deref());
                        fix(&mut value);
                        EntryDiff::Set { index: index as u32, value }
                    })
                    .into_iter()
                    .collect(),
                Update::Bridged => {
                    retry_locked(timeline.clone(), None);
                    Vec::new()
                }
                Update::Devices(users) => {
                    retry_locked(timeline.clone(), Some(users));
                    Vec::new()
                }
                // Each locked message again, with its reason.
                Update::Unsendable => shown
                    .iter()
                    .enumerate()
                    .filter_map(|(index, item)| {
                        let mut value = entry_with(item, &me, late.as_deref());
                        let TimelineEntry::Event(e) = &value else { return None };
                        if !matches!(e.content, EntryContent::UnableToDecrypt { reason: Undecryptable::BeforeJoined }) {
                            return None;
                        }
                        fix(&mut value);
                        Some(EntryDiff::Set { index: index as u32, value })
                    })
                    .collect(),
            })
            .filter(|diffs: &Vec<EntryDiff>| std::future::ready(!diffs.is_empty()));
        (first, Box::pin(stream))
    }

    /// The room's newest loaded event, in a thread or not.
    async fn newest_event(&self) -> Option<OwnedEventId> {
        let room = self.timeline.room();
        let (cache, _handles) = room.client().event_cache()?.room(room.room_id()).await.ok()?;
        cache.rfind_map_event_in_memory_by(|e| e.event_id().map(ToOwned::to_owned)).await.ok().flatten()
    }

    /// Load older messages. Returns `true` once the start of the room is reached.
    pub async fn paginate_back(&self, count: u16) -> Result<bool> {
        self.timeline.paginate_backwards(count).await.map_err(|e| Error::Timeline(e.to_string()))
    }

    /// Load newer messages into a timeline opened with [`Self::open_around`].
    /// Returns `true` once the newest message is in; a live timeline always is.
    pub async fn paginate_forward(&self, count: u16) -> Result<bool> {
        self.timeline.paginate_forwards(count).await.map_err(|e| Error::Timeline(e.to_string()))
    }

    /// Send a message from the composer, optionally as a reply; see
    /// [`crate::compose`].
    pub async fn send(&self, draft: &Draft, reply_to: Option<&str>) -> Result<()> {
        // A bot's command (MSC4332): its text, the bot mentioned, and the
        // arguments typed out for it.
        let room_id = self.timeline.room().room_id().to_string();
        let commands = crate::bot_commands::known(&room_id);
        if let Some(call) = crate::bot_commands::invocation(&commands, crate::compose::is_ours, &draft.text) {
            let call = call?;
            let content = RoomMessageEventContentWithoutRelation::text_plain(call.body)
                .add_mentions(matrix_sdk::ruma::events::Mentions::with_user_ids([call.bot]));
            let mut extra = self.extras(draft.is_silent(), None).await;
            extra.insert(crate::bot_commands::BLOCK.to_owned(), call.block);
            return self.send_with_extra(content, reply_to, extra).await;
        }
        let content = message(draft);
        let mut extra = self.extras(draft.is_silent(), Some(&draft.text)).await;
        if draft.is_tts() {
            extra.insert(crate::compose::TTS.to_owned(), serde_json::Value::Bool(true));
        }
        // Previews go along where they're allowed, so other clients needn't
        // ask their homeservers about the links. Replies and threads need
        // relations the raw send can't add.
        if reply_to.is_none() && self.thread.is_none() {
            let urls = crate::link_preview::urls_to_preview(&draft.text);
            if !urls.is_empty() && self.previews_allowed().await {
                return self.send_with_previews(content, &urls, extra).await;
            }
        }
        if !extra.is_empty() {
            return self.send_with_extra(content, reply_to, extra).await;
        }
        let result = match reply_to {
            Some(event_id) => self.timeline.send_reply(content, OwnedEventId::try_from(event_id)?).await,
            None => self.timeline.send(content.with_relation(None).into()).await,
        };
        result.map(|_| ()).map_err(|e| Error::Timeline(e.to_string())).inspect(|_| self.replied())
    }

    /// Sends `bot`'s command `name` with what was written in each of its
    /// arguments' boxes, by name (MSC4332): its text, the bot mentioned,
    /// and the arguments typed out.
    pub async fn send_bot_command(
        &self,
        bot: &str,
        name: &str,
        written: &[(String, String)],
        silent: bool,
        reply_to: Option<&str>,
    ) -> Result<()> {
        let room_id = self.timeline.room().room_id().to_string();
        let call = crate::bot_commands::written(&crate::bot_commands::known(&room_id), bot, name, written)?;
        let content = RoomMessageEventContentWithoutRelation::text_plain(call.body)
            .add_mentions(matrix_sdk::ruma::events::Mentions::with_user_ids([call.bot]));
        let mut extra = self.extras(silent, None).await;
        extra.insert(crate::bot_commands::BLOCK.to_owned(), call.block);
        self.send_with_extra(content, reply_to, extra).await
    }

    /// Our own fields for a message: [`crate::compose::SILENT`] when
    /// `silent`, our status and what we're playing where we put them on
    /// messages, our local time while we show our time zone, and the
    /// language of `text` (what's typed) when it can be told.
    async fn extras(&self, silent: bool, text: Option<&str>) -> serde_json::Map<String, serde_json::Value> {
        let mut extra = self.disappearing(false).await;
        if silent {
            extra.insert(crate::compose::SILENT.to_owned(), serde_json::Value::Bool(true));
        }
        if let Some(lang) = text.and_then(crate::message_lang::detect) {
            extra.insert(crate::message_lang::FIELD.to_owned(), lang.into());
        }
        if let Some(status) = self.own_status.stamp(&self.timeline.room().client()).await {
            extra.insert(crate::message_status::FIELD.to_owned(), status);
        }
        if let Some(time) = self.own_status.local_time(&self.timeline.room().client()).await {
            extra.insert(crate::message_time::FIELD.to_owned(), time);
        }
        if let Some(activity) = &self.activity
            && let Some(playing) = activity.message_stamp()
        {
            // Server by server, only where it's shown.
            let shown = !activity.stamps_by_server() || {
                let server = crate::notifications::server_of(self.timeline.room()).await.map(|s| s.0);
                activity.stamps_in(server.as_deref())
            };
            if shown {
                extra.insert(crate::activity::MESSAGE_FIELD.to_owned(), playing);
            }
        }
        extra
    }

    /// When what's sent now goes, by the room's timer, and whether it's
    /// `view_once`; see [`crate::disappearing`].
    async fn disappearing(&self, view_once: bool) -> serde_json::Map<String, serde_json::Value> {
        let timer = crate::disappearing::timer(&self.room_state, self.timeline.room()).await;
        crate::disappearing::fields(timer, view_once, crate::calls::now_ms())
    }

    /// Sends `content` with our own fields ([`Self::extras`]), its relations
    /// added here since the timeline's reply can't carry them.
    async fn send_with_extra(
        &self,
        content: RoomMessageEventContentWithoutRelation,
        reply_to: Option<&str>,
        extra: serde_json::Map<String, serde_json::Value>,
    ) -> Result<()> {
        let placement = crate::scheduled::Placement {
            reply_to: reply_to.map(OwnedEventId::try_from).transpose()?,
            thread: self.thread.clone(),
        };
        let content = crate::scheduled::place(self.timeline.room(), content, &placement).await?;
        self.timeline
            .send_with_extra_content(content.into(), Some(extra))
            .await
            .map(|_| ())
            .map_err(|e| Error::Timeline(e.to_string()))
            .inspect(|_| self.replied())
    }

    /// We've sent something here: in a thread, we follow it now.
    fn replied(&self) {
        let (Some(root), Some(follows)) = (self.thread.clone(), self.follows.clone()) else { return };
        let room = self.timeline.room().clone();
        tokio::spawn(async move {
            if let Err(e) = follows.joined(&room, &root).await {
                tracing::debug!(%root, "couldn't follow a thread we replied in: {e}");
            }
        });
    }

    /// Sends `content` with previews of `urls` bundled ([MSC4095]), asking
    /// the homeserver for them for a moment at most: a slow page goes without.
    ///
    /// [MSC4095]: https://github.com/matrix-org/matrix-spec-proposals/pull/4095
    async fn send_with_previews(
        &self,
        content: RoomMessageEventContentWithoutRelation,
        urls: &[String],
        extra: serde_json::Map<String, serde_json::Value>,
    ) -> Result<()> {
        let room = self.timeline.room();
        let client = room.client();
        let fetches = urls.iter().map(|url| crate::link_preview::fetch(&client, url));
        let previews = tokio::time::timeout(std::time::Duration::from_secs(2), futures_util::future::join_all(fetches))
            .await
            .unwrap_or_default();
        let bundle: Vec<serde_json::Value> =
            previews.into_iter().flatten().flatten().map(|p| crate::link_preview::to_bundle(&p)).collect();
        let mut json = serde_json::to_value(content.with_relation(None))?;
        if let serde_json::Value::Object(fields) = &mut json {
            fields.extend(extra);
        }
        if !bundle.is_empty() {
            json[crate::link_preview::BUNDLED] = serde_json::Value::Array(bundle);
        }
        let raw = matrix_sdk::ruma::serde::Raw::new(&json)?.cast_unchecked();
        room.send_queue().send_raw(raw, "m.room.message".into()).await.map_err(|e| Error::Timeline(e.to_string()))?;
        Ok(())
    }

    /// Upload a file and send it, with an optional Markdown caption. The
    /// send queue shows it in the timeline straight away, reports upload
    /// progress there, and encrypts it in encrypted rooms.
    pub async fn send_attachment(
        &self,
        upload: Upload,
        caption: Option<&Draft>,
        reply_to: Option<&str>,
        options: UploadOptions,
    ) -> Result<()> {
        let (data, filename) = match upload {
            Upload::Bytes { data, filename } => (data, filename),
            Upload::Path(path) => {
                let filename = path
                    .file_name()
                    .and_then(|n| n.to_str())
                    .ok_or_else(|| Error::Media(format!("can't send {}", path.display())))?
                    .to_owned();
                let data = tokio::task::spawn_blocking(move || std::fs::read(path))
                    .await
                    .map_err(|e| Error::Media(e.to_string()))??;
                (data, filename)
            }
        };
        let (mime, mut info) = describe(&filename, &data);
        let mut thumbnail = None;
        let (data, filename, mime) = match (mime.type_(), options.video) {
            (mime::IMAGE, _) => {
                let compress = options.compress;
                let (data, filename, mime, prepared) = tokio::task::spawn_blocking(move || {
                    match crate::pictures::prepare(data.clone(), filename.clone(), mime.clone(), compress) {
                        Some(mut p) => {
                            let thumbnail = p.thumbnail.take();
                            let data = std::mem::take(&mut p.data);
                            (data, p.filename.clone(), p.mime.clone(), Some((p, thumbnail)))
                        }
                        None => (data, filename, mime, None),
                    }
                })
                .await
                .map_err(|e| Error::Media(e.to_string()))?;
                if let (Some((p, small)), AttachmentInfo::Image(image)) = (prepared, &mut info) {
                    image.width = UInt::new(p.width.into());
                    image.height = UInt::new(p.height.into());
                    image.size = UInt::new(data.len() as u64);
                    image.blurhash = p.blurhash;
                    thumbnail = small.map(as_thumbnail);
                }
                (data, filename, mime)
            }
            (mime::VIDEO, video) => {
                // What the app found, or what the file's headers say.
                let video = video.unwrap_or_else(|| {
                    let found = crate::videos::details(&data);
                    VideoDetails {
                        width: found.map(|f| f.0),
                        height: found.map(|f| f.1),
                        duration_ms: found.map(|f| f.2),
                        poster: None,
                    }
                });
                let mut data = data;
                if let AttachmentInfo::Video(v) = &mut info {
                    v.width = video.width.map(UInt::from);
                    v.height = video.height.map(UInt::from);
                    v.duration = video.duration_ms.map(std::time::Duration::from_millis);
                    // The app's picture, or the video's own first frame
                    // (H.264 in MP4 or QuickTime, VP8 or VP9 in WebM); the file goes to the
                    // decoding thread and comes back.
                    let (back, made) = match video.poster {
                        Some(poster) => {
                            let made = tokio::task::spawn_blocking(move || crate::pictures::poster(&poster))
                                .await
                                .map_err(|e| Error::Media(e.to_string()))?;
                            (data, made)
                        }
                        None => tokio::task::spawn_blocking(move || {
                            let made = crate::video_frames::first_frame(&data).and_then(crate::pictures::poster_of);
                            (data, made)
                        })
                        .await
                        .map_err(|e| Error::Media(e.to_string()))?,
                    };
                    data = back;
                    if let Some((frame, blurhash)) = made {
                        v.blurhash = blurhash;
                        thumbnail = Some(as_thumbnail(frame));
                    }
                }
                (data, filename, mime)
            }
            _ => (data, filename, mime),
        };
        // After making a smaller copy, which may fit where the original doesn't.
        let client = self.timeline.room().client();
        if let Ok(max) = client.load_or_fetch_max_upload_size().await
            && data.len() as u64 > u64::from(max)
        {
            return Err(Error::Media(format!(
                "{filename} is {}, over the server's {} limit",
                megabytes(data.len() as u64),
                megabytes(max.into())
            )));
        }
        let (caption, mentions) = caption.filter(|c| !c.is_blank()).map(Draft::content).unzip();
        let alt = options.alt_text.as_deref().map(str::trim).filter(|a| !a.is_empty() && mime.type_() == mime::IMAGE);
        let config = AttachmentConfig {
            info: Some(info),
            thumbnail,
            caption,
            mentions,
            in_reply_to: reply_to.map(OwnedEventId::try_from).transpose()?,
            extra_content: {
                let view_once = options.view_once && matches!(mime.type_(), mime::IMAGE | mime::VIDEO);
                let mut extra = self.disappearing(view_once).await;
                if let Some(alt) = alt {
                    extra.insert(ALT_TEXT.to_owned(), alt_text_content(alt));
                }
                (!extra.is_empty()).then_some(extra)
            },
            ..Default::default()
        };
        self.timeline
            .send_attachment(AttachmentSource::Data { bytes: data, filename }, mime, config)
            .use_send_queue()
            .await
            .map_err(|e| Error::Timeline(e.to_string()))
            .inspect(|_| self.replied())
    }

    /// Sends a recorded voice message ([MSC3245]), replying to `reply_to`
    /// where given, encrypted in encrypted rooms as any file.
    ///
    /// [MSC3245]: https://github.com/matrix-org/matrix-spec-proposals/pull/3245
    pub async fn send_voice(&self, clip: crate::voice_messages::VoiceClip, reply_to: Option<&str>) -> Result<()> {
        let config = AttachmentConfig {
            info: Some(AttachmentInfo::Voice(BaseAudioInfo {
                duration: Some(std::time::Duration::from_millis(clip.duration_ms)),
                size: UInt::new(clip.data.len() as u64),
                waveform: Some(clip.waveform),
            })),
            in_reply_to: reply_to.map(OwnedEventId::try_from).transpose()?,
            extra_content: Some(self.disappearing(false).await).filter(|e| !e.is_empty()),
            ..Default::default()
        };
        let mime: mime::Mime = "audio/ogg".parse().map_err(|_| Error::Media("audio/ogg".into()))?;
        let filename = "Voice message.ogg".to_owned();
        self.timeline
            .send_attachment(AttachmentSource::Data { bytes: clip.data, filename }, mime, config)
            .use_send_queue()
            .await
            .map_err(|e| Error::Timeline(e.to_string()))
            .inspect(|_| self.replied())
    }

    /// Takes the link previews off one of our messages, as Discord's
    /// "Remove embeds" does: an edit with the same text and an empty list of
    /// bundled previews, which tells every client to show none.
    pub async fn remove_previews(&self, item: &ItemId) -> Result<()> {
        let ItemId::Event(id) = item else {
            return Err(Error::Timeline("the message hasn't been sent yet".into()));
        };
        let event_id = OwnedEventId::try_from(id.as_str())?;
        let event = self
            .timeline
            .item_by_event_id(&event_id)
            .await
            .ok_or_else(|| Error::Timeline("message not found".into()))?;
        let (raw, edit) = match event.latest_edit_json() {
            Some(raw) => (raw, true),
            None => (event.original_json().ok_or_else(|| Error::Timeline("message not found".into()))?, false),
        };
        let json: serde_json::Value = raw.deserialize_as()?;
        let mut content = if edit { json["content"]["m.new_content"].clone() } else { json["content"].clone() };
        let serde_json::Value::Object(fields) = &mut content else {
            return Err(Error::Timeline("not a message".into()));
        };
        fields.remove("m.relates_to");
        fields.insert(crate::link_preview::BUNDLED.into(), serde_json::json!([]));
        let mut replacement = content.clone();
        replacement["m.new_content"] = content;
        replacement["m.relates_to"] = serde_json::json!({ "rel_type": "m.replace", "event_id": event_id });
        self.timeline.room().send_raw("m.room.message", replacement).await?;
        Ok(())
    }

    pub async fn edit(&self, item: &ItemId, draft: &Draft) -> Result<()> {
        let content = EditedContent::RoomMessage(message(draft));
        match self.timeline.edit(&item.try_into()?, content).await {
            Ok(()) => Ok(()),
            // Not in the timeline any more, though it's shown, as just after
            // the connection came back: the room sends the edit instead.
            // Made from the message itself, so only people it didn't
            // mention before are mentioned (and notified) by the edit.
            Err(matrix_sdk_ui::timeline::Error::EventNotInTimeline(_)) if let ItemId::Event(id) = item => {
                let room = self.timeline.room();
                let replacement = room
                    .make_edit_event(&OwnedEventId::try_from(id.as_str())?, EditedContent::RoomMessage(message(draft)))
                    .await
                    .map_err(|e| Error::Timeline(e.to_string()))?;
                room.send(replacement).await?;
                Ok(())
            }
            Err(e) => Err(Error::Timeline(e.to_string())),
        }
    }

    /// Votes in a poll: the answers picked, none to take our vote back.
    pub async fn vote(&self, item: &ItemId, answers: Vec<String>) -> Result<()> {
        let ItemId::Event(id) = item else { return Err(Error::Invalid("That poll hasn't been sent yet.".into())) };
        let content = crate::polls::vote(OwnedEventId::try_from(id.as_str())?, answers);
        self.timeline.send(content.into()).await.map(|_| ()).map_err(|e| Error::Timeline(e.to_string()))
    }

    /// Ends a poll now.
    pub async fn end_poll(&self, item: &ItemId) -> Result<()> {
        let ItemId::Event(id) = item else { return Err(Error::Invalid("That poll hasn't been sent yet.".into())) };
        let content = crate::polls::end(OwnedEventId::try_from(id.as_str())?);
        self.timeline.send(content.into()).await.map(|_| ()).map_err(|e| Error::Timeline(e.to_string()))
    }

    /// Answers a bot's prompt on `item`: MSC4139's a reply in its thread,
    /// MSC4604's button its command.
    pub async fn answer_prompt(&self, item: &ItemId, prompt_id: &str, answer: crate::prompts::Answer) -> Result<()> {
        let ItemId::Event(id) = item else { return Err(Error::Invalid("That message hasn't been sent yet.".into())) };
        let event_id = OwnedEventId::try_from(id.as_str())?;
        // Its prompts as last edited, as only those count.
        let latest = self.timeline.item_by_event_id(&event_id).await.and_then(|item| {
            let raw = item.latest_edit_json()?;
            let json: serde_json::Value = raw.deserialize_as().ok()?;
            Some(json["content"]["m.new_content"].clone()).filter(serde_json::Value::is_object)
        });
        crate::prompts::answer(self.timeline.room(), &event_id, latest, prompt_id, answer).await
    }

    /// The thread this is the timeline of.
    pub fn thread_root(&self) -> Option<&OwnedEventId> {
        self.thread.as_ref()
    }

    /// Send a pack image as a sticker; in a thread's timeline it joins the thread.
    pub async fn send_sticker(&self, image: &PackImage) -> Result<()> {
        let mut info = ImageInfo::new();
        info.width = image.width.map(UInt::from);
        info.height = image.height.map(UInt::from);
        let body = image.body.clone().unwrap_or_else(|| format!(":{}:", image.shortcode));
        let content = StickerEventContent::new(body, info, OwnedMxcUri::from(image.url.as_str()));
        self.timeline
            .send(AnyMessageLikeEventContent::Sticker(content))
            .await
            .map(|_| ())
            .map_err(|e| Error::Timeline(e.to_string()))
            .inspect(|_| self.replied())
    }

    /// Send a GIF or sticker from the GIF search as its link; in a thread's
    /// timeline it joins the thread.
    pub async fn send_gif(&self, gif: &crate::gifs::ExternalGif) -> Result<()> {
        let content = matrix_sdk::ruma::events::room::message::RoomMessageEventContent::text_plain(&gif.link);
        let mut extra = self.extras(false, None).await;
        extra.insert(crate::gifs::FIELD.into(), gif.field());
        // Not previewed: it shows itself, and the homeserver shouldn't keep
        // a copy of it.
        extra.insert(crate::link_preview::BUNDLED.into(), serde_json::json!([]));
        self.timeline
            .send_with_extra_content(content.into(), Some(extra))
            .await
            .map(|_| ())
            .map_err(|e| Error::Timeline(e.to_string()))
            .inspect(|_| self.replied())
    }

    /// A reaction's key is an emoji, or an `mxc://` URI for a custom one.
    pub async fn toggle_reaction(&self, item: &ItemId, key: &str) -> Result<()> {
        match self.timeline.toggle_reaction(&item.try_into()?, key).await {
            Ok(_) => Ok(()),
            // Not in the timeline any more, though it's shown, as just after
            // the connection came back: the room does it instead.
            Err(matrix_sdk_ui::timeline::Error::EventNotInTimeline(_)) if let ItemId::Event(id) = item => {
                toggle_reaction_in(self.timeline.room(), &OwnedEventId::try_from(id.as_str())?, key).await
            }
            Err(e) => Err(Error::Timeline(e.to_string())),
        }
    }

    /// The super reactions on the messages loaded, from the event cache, as
    /// the timeline doesn't keep them: so they stay super after a restart.
    /// Only messages whose reactions changed since the last call are looked
    /// at again.
    pub async fn super_reactions(&self) -> Vec<crate::super_reactions::SuperReaction> {
        let room = self.timeline.room();
        let mut wanted = Vec::new();
        for item in self.timeline.items().await.iter() {
            let Some(event) = item.as_event() else { continue };
            let Some(id) = event.event_id() else { continue };
            let count: usize = event.reactions().values().map(|senders| senders.len()).sum();
            if count > 0 {
                wanted.push((id.to_owned(), count));
            }
        }
        let mut found = Vec::new();
        for (id, count) in wanted {
            let cached = self.supers.lock().unwrap().get(&id).filter(|(n, _)| *n == count).map(|(_, s)| s.clone());
            let supers = match cached {
                Some(supers) => supers,
                None => {
                    let supers = crate::super_reactions::kept_for(room, &id).await;
                    self.supers.lock().unwrap().insert(id, (count, supers.clone()));
                    supers
                }
            };
            found.extend(supers);
        }
        found
    }

    /// Reacts with `key` as a super reaction, which Miscord shows off with a
    /// burst. Only sent messages can have one.
    pub async fn send_super_reaction(&self, item: &ItemId, key: &str) -> Result<()> {
        let ItemId::Event(event_id) = item else {
            return Err(Error::Timeline("the message hasn't been sent yet".into()));
        };
        crate::super_reactions::send(self.timeline.room(), event_id, key).await
    }

    pub async fn redact(&self, item: &ItemId, reason: Option<&str>) -> Result<()> {
        match self.timeline.redact(&item.try_into()?, reason).await {
            Ok(()) => Ok(()),
            // As for edits: the room deletes it instead.
            Err(
                matrix_sdk_ui::timeline::Error::EventNotInTimeline(_)
                | matrix_sdk_ui::timeline::Error::RedactError(matrix_sdk_ui::timeline::RedactError::ItemNotFound(_)),
            ) if let ItemId::Event(id) = item => {
                self.timeline.room().redact(&OwnedEventId::try_from(id.as_str())?, reason, None).await?;
                Ok(())
            }
            Err(e) => Err(Error::Timeline(e.to_string())),
        }
    }

    /// Reports a message to the homeserver's admins, with a reason for them.
    pub async fn report(&self, item: &ItemId, reason: Option<&str>) -> Result<()> {
        let ItemId::Event(event_id) = item else {
            return Err(Error::Timeline("the message hasn't been sent yet".into()));
        };
        let event_id = matrix_sdk::ruma::OwnedEventId::try_from(event_id.as_str())
            .map_err(|e| Error::Timeline(e.to_string()))?;
        self.timeline
            .room()
            .report_content(event_id, reason.map(str::to_owned))
            .await
            .map(|_| ())
            .map_err(|e| Error::Timeline(e.to_string()))
    }

    /// What a message said before each of its edits, oldest first, ending
    /// with what it says now. Only its sender's own edits count, as the spec
    /// has it. Kept till the message is edited again.
    pub async fn edit_history(&self, event_id: &str) -> Result<Vec<EditVersion>> {
        let event_id = OwnedEventId::try_from(event_id)?;
        let latest = self
            .timeline
            .item_by_event_id(&event_id)
            .await
            .and_then(|item| item.latest_edit_json().and_then(|raw| raw.get_field::<String>("event_id").ok().flatten()));
        if let Some((seen, versions)) = self.edit_histories.lock().unwrap().get(&event_id)
            && *seen == latest
        {
            return Ok(versions.clone());
        }
        let room = self.timeline.room();
        let original = room
            .load_or_fetch_event(&event_id, None)
            .await
            .map_err(|e| Error::Timeline(e.to_string()))?;
        let original: serde_json::Value =
            original.raw().deserialize_as().map_err(|e| Error::Timeline(e.to_string()))?;
        let sender = original["sender"].as_str().unwrap_or_default().to_owned();
        let mut versions: Vec<EditVersion> = EditVersion::of(&original, &original["content"]).into_iter().collect();
        let mut edits = Vec::new();
        let mut from = None;
        // A message edited hundreds of times shows its first hundreds.
        for _ in 0..10 {
            let page = room
                .relations(
                    event_id.clone(),
                    matrix_sdk::room::RelationsOptions {
                        from,
                        dir: matrix_sdk::ruma::api::Direction::Forward,
                        limit: Some(UInt::from(50u32)),
                        include_relations: matrix_sdk::room::IncludeRelations::RelationsOfType(
                            matrix_sdk::ruma::events::relation::RelationType::Replacement,
                        ),
                        recurse: false,
                    },
                )
                .await
                .map_err(|e| Error::Timeline(e.to_string()))?;
            for event in page.chunk {
                let Ok(json) = event.raw().deserialize_as::<serde_json::Value>() else { continue };
                if json["sender"].as_str() != Some(sender.as_str()) {
                    continue;
                }
                edits.extend(EditVersion::of(&json, &json["content"]["m.new_content"]));
            }
            from = page.next_batch_token;
            if from.is_none() {
                break;
            }
        }
        edits.sort_by_key(|v| v.timestamp_ms);
        versions.extend(edits);
        self.edit_histories.lock().unwrap().insert(event_id, (latest, versions.clone()));
        Ok(versions)
    }

    /// Load the event a reply points at, so its preview fills in.
    pub async fn fetch_reply(&self, event_id: &str) -> Result<()> {
        self.timeline
            .fetch_details_for_event(&OwnedEventId::try_from(event_id)?)
            .await
            .map_err(|e| Error::Timeline(e.to_string()))
    }

    /// Who else is typing, after every change.
    pub fn typing(&self) -> impl Stream<Item = Vec<String>> + use<> {
        let (guard, rx) = self.timeline.room().subscribe_to_typing_notifications();
        futures_util::stream::unfold((guard, rx), |(guard, mut rx)| async move {
            loop {
                match rx.recv().await {
                    Ok(users) => return Some((users.iter().map(ToString::to_string).collect(), (guard, rx))),
                    Err(RecvError::Lagged(_)) => continue,
                    Err(RecvError::Closed) => return None,
                }
            }
        })
    }

    /// Tell the room we are or have stopped typing. The SDK skips repeats
    /// within its resend window, so this can be called on every keystroke.
    /// With typing notices turned off, only "stopped" is sent, so one
    /// already showing ends.
    pub async fn set_typing(&self, typing: bool) -> Result<()> {
        let typing = typing && self.privacy.typing(self.timeline.room().room_id());
        self.timeline.room().typing_notice(typing).await.map_err(|e| Error::Timeline(e.to_string()))
    }

    /// Whether to show link previews here; see [`crate::link_preview::previews_allowed`].
    pub async fn previews_allowed(&self) -> bool {
        crate::link_preview::previews_allowed(self.timeline.room(), self.privacy.get().link_previews).await
    }

    /// Whether to show previews senders bundled; see [`crate::link_preview::bundled_allowed`].
    pub async fn bundled_previews_allowed(&self) -> bool {
        crate::link_preview::bundled_allowed(self.timeline.room(), self.privacy.get().link_previews).await
    }

    pub async fn mark_read(&self) -> Result<()> {
        if self.focused {
            return Ok(());
        }
        if let Some(root) = &self.thread {
            // A thread with no replies yet: servers won't take a thread
            // receipt on the root, which isn't in its own thread, and
            // there's nothing in it to read.
            if self.timeline.latest_event_id().await.as_ref() == Some(root) {
                return Ok(());
            }
            return self
                .timeline
                .mark_as_read(self.privacy.receipt(self.timeline.room().room_id()))
                .await
                .map(|_| ())
                .map_err(|e| Error::Timeline(e.to_string()));
        }
        // A channel sends an unthreaded receipt at the room's newest event,
        // thread replies included: servers count thread replies in a room's
        // unread count, so the channel would otherwise stay unread after
        // reading it. The SDK's own count only takes receipts on channel
        // messages, so when the newest event is in a thread the channel's
        // newest message gets a main-timeline receipt too.
        let channel = self.timeline.latest_event_id().await;
        let Some(newest) = self.newest_event().await.or_else(|| channel.clone()) else { return Ok(()) };
        {
            let mut last = self.last_read.lock().unwrap();
            if last.as_ref() == Some(&newest) {
                return Ok(());
            }
            *last = Some(newest.clone());
        }
        let room = self.timeline.room();
        let receipt = self.privacy.receipt(room.room_id());
        // Opened from a notification, the phone's connection may not be
        // back yet: try again for a little while before giving up.
        let mut sent = Ok(());
        for wait in [0, 1, 3, 8] {
            tokio::time::sleep(std::time::Duration::from_secs(wait)).await;
            sent = room.send_single_receipt(receipt.clone(), ReceiptThread::Unthreaded, newest.clone()).await;
            if let Some(channel) = channel.as_ref().filter(|c| **c != newest)
                && sent.is_ok()
            {
                sent = room.send_single_receipt(receipt.clone(), ReceiptThread::Main, channel.clone()).await;
            }
            // A newer read is on its way instead.
            if sent.is_ok() || self.last_read.lock().unwrap().as_ref() != Some(&newest) {
                break;
            }
        }
        if sent.is_err() && self.last_read.lock().unwrap().as_ref() == Some(&newest) {
            *self.last_read.lock().unwrap() = None;
        }
        // The "new" line follows, on all our devices: the fully read marker
        // is our own, never seen by others, so it moves whatever the privacy.
        if sent.is_ok() {
            use matrix_sdk::ruma::api::client::receipt::create_receipt::v3::ReceiptType;
            // Read: every count shows it now, not once sync brings it back.
            crate::read_here::mark(room);
            sent = room.send_single_receipt(ReceiptType::FullyRead, ReceiptThread::Unthreaded, newest).await;
        }
        sent.map_err(|e| Error::Timeline(e.to_string()))
    }
}

/// A text message from the composer, with its mentions.
pub(crate) fn message(draft: &Draft) -> RoomMessageEventContentWithoutRelation {
    let (message, mentions) = draft.message();
    RoomMessageEventContentWithoutRelation::new(message).add_mentions(mentions)
}

fn megabytes(bytes: u64) -> String {
    format!("{:.1} MB", bytes as f64 / 1_000_000.0)
}


/// Takes our `key` reaction off `event_id` in `room`, or puts one on when
/// there's none, asking the homeserver which we've sent rather than a
/// timeline.
pub async fn toggle_reaction_in(room: &matrix_sdk::Room, event_id: &OwnedEventId, key: &str) -> Result<()> {
    use matrix_sdk::ruma::events::reaction::ReactionEventContent;
    use matrix_sdk::ruma::events::relation::Annotation;

    if let Some((id, _)) = own_reaction(room, event_id, key).await? {
        room.redact(&id, None, None).await?;
        return Ok(());
    }
    room.send(ReactionEventContent::new(Annotation::new(event_id.clone(), key.to_owned()))).await?;
    Ok(())
}

/// Our reaction to `event_id` with `key`, if we have one, and whether it's
/// a super one: asked of the homeserver, as the timeline may not have it.
pub async fn own_reaction(
    room: &matrix_sdk::Room,
    event_id: &OwnedEventId,
    key: &str,
) -> Result<Option<(OwnedEventId, bool)>> {
    use matrix_sdk::room::{IncludeRelations, RelationsOptions};
    use matrix_sdk::ruma::events::relation::RelationType;

    let me = room.own_user_id().to_string();
    let mut from = None;
    // At most a few hundred reactions are looked through.
    for _ in 0..5 {
        let options = RelationsOptions {
            from: from.take(),
            limit: Some(UInt::from(100u32)),
            include_relations: IncludeRelations::RelationsOfType(RelationType::Annotation),
            ..Default::default()
        };
        let page = room.relations(event_id.clone(), options).await?;
        for event in &page.chunk {
            let Ok(json) = serde_json::from_str::<serde_json::Value>(event.raw().json().get()) else { continue };
            let ours = json["type"] == "m.reaction"
                && json["sender"] == me.as_str()
                && json["content"]["m.relates_to"]["key"] == key;
            if ours && let Some(id) = event.event_id() {
                return Ok(Some((id.to_owned(), json["content"][crate::super_reactions::SUPER] == true)));
            }
        }
        match page.next_batch_token {
            Some(token) => from = Some(token),
            None => break,
        }
    }
    Ok(None)
}

#[cfg(test)]
mod tests {
    use matrix_sdk::ruma::serde::Raw;
    use serde_json::json;

    use super::*;

    #[test]
    fn alt_text_is_read_as_sent_and_as_the_proposal_has_it() {
        let sent = serde_json::json!({ ALT_TEXT: alt_text_content("A cat on a keyboard") });
        assert_eq!(alt_text_of(&sent).as_deref(), Some("A cat on a keyboard"));
        let stable = serde_json::json!({ ALT_TEXT: { "m.text": [
            { "mimetype": "text/html", "body": "<b>A cat</b>" },
            { "body": " A cat " },
        ] } });
        assert_eq!(alt_text_of(&stable).as_deref(), Some("A cat"));
        assert_eq!(alt_text_of(&serde_json::json!({ ALT_TEXT: { TEXT_BLOCK: [{ "body": "  " }] } })), None);
        assert_eq!(alt_text_of(&serde_json::json!({ "body": "cat.png" })), None);
    }

    #[test]
    fn reactions_keep_the_order_they_were_put_on_in() {
        use matrix_sdk::ruma::MilliSecondsSinceUnixEpoch;
        use matrix_sdk_ui::timeline::{ReactionInfo, ReactionsByKeyBySender};

        let mut reactions = ReactionsByKeyBySender::default();
        let mut react = |key: &str, who: &str, at: u32| {
            let info = ReactionInfo {
                timestamp: MilliSecondsSinceUnixEpoch(at.into()),
                send_state: None,
            };
            reactions.entry(key.to_owned()).or_default().insert(UserId::parse(who).unwrap(), info);
        };
        // As the timeline might come across them after a restart.
        react("🍒", "@robin:x", 30);
        react("🔥", "@mira:x", 20);
        react("👍", "@robin:x", 10);
        react("🔥", "@me:x", 5);
        let me = UserId::parse("@me:x").unwrap();
        let ordered = in_order(&reactions, &me);
        let keys: Vec<_> = ordered.iter().map(|r| r.key.as_str()).collect();
        assert_eq!(keys, ["🔥", "👍", "🍒"]);
        assert_eq!(ordered[0].senders, ["@me:x", "@mira:x"]);
        assert!(ordered[0].by_me);
    }

    #[test]
    fn galleries_from_other_apps_are_their_pictures_with_one_caption() {
        let message: MessageType = serde_json::from_value(json!({
            "msgtype": "dm.filament.gallery",
            "body": "Our trip",
            "format": "org.matrix.custom.html",
            "formatted_body": "<b>Our</b> trip",
            "itemtypes": [
                { "itemtype": "m.image", "body": "beach.jpg", "url": "mxc://a/1",
                  "info": { "w": 800, "h": 600, "mimetype": "image/jpeg" } },
                { "itemtype": "m.video", "body": "waves.mp4", "file": { "url": "mxc://a/2", "v": "v2",
                  "key": { "kty": "oct", "key_ops": ["encrypt", "decrypt"], "alg": "A256CTR", "k": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", "ext": true },
                  "iv": "AAAAAAAAAAAAAAAAAAAAAA", "hashes": { "sha256": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" } },
                  "info": { "duration": 4000 } },
                { "itemtype": "m.unknown", "body": "?" },
                { "body": "no type" }
            ]
        }))
        .unwrap();
        let EntryContent::Gallery { caption, caption_html, items } = content_of(&message) else {
            panic!("not a gallery");
        };
        assert_eq!(caption.as_deref(), Some("Our trip"));
        assert_eq!(caption_html.as_deref(), Some("<b>Our</b> trip"));
        assert_eq!(items.len(), 2);
        assert_eq!((items[0].kind, items[0].filename.as_str()), (MediaKind::Image, "beach.jpg"));
        assert_eq!((items[0].width, items[0].height), (Some(800), Some(600)));
        assert_eq!((items[1].kind, items[1].duration_ms), (MediaKind::Video, Some(4000)));
        assert!(items[1].source_json.as_deref().is_some_and(|s| s.contains("mxc://a/2")));
        assert_eq!(gallery_summary(&items), "2 files");
        assert_eq!(gallery_summary(&items[..1]), "1 photo");

        let nothing: MessageType =
            serde_json::from_value(json!({ "msgtype": "dm.filament.gallery", "body": "old app", "itemtypes": [] }))
                .unwrap();
        assert!(matches!(content_of(&nothing), EntryContent::Text { body, .. } if body == "old app"));
    }

    #[test]
    fn a_request_to_verify_is_its_card_not_its_fallback_text() {
        let msgtype: MessageType = serde_json::from_value(json!({
            "msgtype": "m.key.verification.request",
            "body": "@kai:x is requesting to verify your key, but your client does not support in-chat key \
                     verification.",
            "to": "@sam:x",
            "from_device": "KAIPHONE",
            "methods": ["m.sas.v1"],
        }))
        .unwrap();
        assert_eq!(message_content(&msgtype, false, false), EntryContent::VerificationRequest { to: "@sam:x".into() });
    }

    #[test]
    fn effect_messages_stay_in_the_timeline_but_edits_to_them_dont() {
        let event = |content: serde_json::Value| -> AnySyncTimelineEvent {
            serde_json::from_value(json!({
                "type": "m.room.message", "event_id": "$e", "sender": "@a:x",
                "origin_server_ts": 1, "content": content,
            }))
            .unwrap()
        };
        let rules = matrix_sdk::ruma::RoomVersionId::V11.rules().unwrap();
        let confetti = event(json!({"msgtype": "nic.custom.confetti", "body": "yay"}));
        assert!(shown(&confetti, &rules));
        assert!(server_channel_filter(&confetti, &rules));
        let edit = event(json!({
            "msgtype": "nic.custom.confetti", "body": "* yay!",
            "m.new_content": {"msgtype": "nic.custom.confetti", "body": "yay!"},
            "m.relates_to": {"rel_type": "m.replace", "event_id": "$o"},
        }));
        assert!(!shown(&edit, &rules));
        assert!(!shown(&event(json!({"msgtype": "org.example.other", "body": "hi"})), &rules));
        assert!(shown(&event(json!({"msgtype": "m.text", "body": "hi"})), &rules));
    }

    #[test]
    fn effects_come_from_elements_message_types_and_emoji() {
        let effect = |content: serde_json::Value| match message_content(&serde_json::from_value(content).unwrap(), false, false) {
            EntryContent::Text { effect, html, .. } => (effect, html),
            other => panic!("not text: {other:?}"),
        };
        let confetti = json!({"msgtype": "nic.custom.confetti", "body": "yay", "format": "org.matrix.custom.html", "formatted_body": "<b>yay</b>"});
        assert_eq!(effect(confetti), (Some("confetti".into()), Some("<b>yay</b>".into())));
        assert_eq!(effect(json!({"msgtype": "m.text", "body": "snow ❄️"})).0.as_deref(), Some("snowfall"));
        assert_eq!(effect(json!({"msgtype": "m.notice", "body": "🎉 deployed"})).0, None, "not from bots");
        assert_eq!(effect(json!({"msgtype": "org.example.other", "body": "hi"})).0, None);
    }

    fn member(membership: &str, prev: Option<serde_json::Value>, name: &str) -> AnySyncTimelineEvent {
        let mut ev = json!({
            "type": "m.room.member",
            "state_key": "@alice:x",
            "sender": "@alice:x",
            "event_id": "$1",
            "origin_server_ts": 1,
            "content": { "membership": membership, "displayname": name },
        });
        if let Some(prev) = prev {
            ev["unsigned"] = json!({ "prev_content": prev });
        }
        Raw::<AnySyncTimelineEvent>::from_json_string(ev.to_string()).unwrap().deserialize().unwrap()
    }

    const PNG_1X1: &[u8] = &[
        0x89, b'P', b'N', b'G', 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, b'I', b'H', b'D', b'R', 0, 0, 0, 3, 0, 0, 0, 2, 8,
        6, 0, 0, 0,
    ];

    #[test]
    fn pasted_images_are_sniffed() {
        let (mime, info) = describe("clipboard", PNG_1X1);
        assert_eq!(mime, mime::IMAGE_PNG);
        let AttachmentInfo::Image(info) = info else { panic!("not an image") };
        assert_eq!((info.width, info.height), (UInt::new(3), UInt::new(2)));
    }

    #[test]
    fn files_are_typed_by_name() {
        assert_eq!(describe("notes.pdf", b"%PDF").0, mime::APPLICATION_PDF);
        assert!(matches!(describe("clip.mp4", b"").1, AttachmentInfo::Video(_)));
        assert_eq!(describe("mystery", b"??").0, mime::APPLICATION_OCTET_STREAM);
        // A PNG saved as .png keeps its own type.
        assert_eq!(describe("shot.png", PNG_1X1).0, mime::IMAGE_PNG);
    }

    #[test]
    fn joins_leaves_and_renames_are_noise() {
        assert!(is_member_noise(&member("join", None, "Alice")));
        assert!(is_member_noise(&member("leave", Some(json!({ "membership": "join" })), "Alice")));
        let rename = member("join", Some(json!({ "membership": "join", "displayname": "Al" })), "Alice");
        assert!(is_member_noise(&rename));
    }

    #[test]
    fn moderation_and_messages_stay_in_channels() {
        let mut kick = member("leave", Some(json!({ "membership": "join" })), "Alice");
        if let AnySyncTimelineEvent::State(AnySyncStateEvent::RoomMember(SyncStateEvent::Original(ev))) = &mut kick {
            ev.sender = "@mod:x".try_into().unwrap();
        }
        assert!(!is_member_noise(&kick), "a kick is channel-specific");

        let message = json!({
            "type": "m.room.message",
            "sender": "@alice:x",
            "event_id": "$2",
            "origin_server_ts": 1,
            "content": { "msgtype": "m.text", "body": "hi" },
        });
        let message = Raw::<AnySyncTimelineEvent>::from_json_string(message.to_string()).unwrap().deserialize().unwrap();
        assert!(!is_member_noise(&message));
        assert!(!is_permissions_noise(&message));

        // Saving roles changes every channel's power levels: not a line in each.
        let levels = json!({
            "type": "m.room.power_levels",
            "sender": "@alice:x",
            "state_key": "",
            "event_id": "$3",
            "origin_server_ts": 1,
            "content": { "users": { "@alice:x": 100 } },
        });
        let levels = Raw::<AnySyncTimelineEvent>::from_json_string(levels.to_string()).unwrap().deserialize().unwrap();
        assert!(is_permissions_noise(&levels));
    }
}
