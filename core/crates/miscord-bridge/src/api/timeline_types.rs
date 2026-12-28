//! Dart-facing mirrors of `miscord_core::timeline`.

use std::collections::HashMap;

use miscord_core::timeline as core;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ItemId {
    Event(String),
    Transaction(String),
}

/// What a timeline is for; see `miscord_core::timeline::TimelineKind`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TimelineKind {
    Standalone,
    ServerChannel,
    ServerActivity,
    /// A server's welcome channel, which shows who joined.
    WelcomeChannel,
}

impl From<TimelineKind> for core::TimelineKind {
    fn from(k: TimelineKind) -> Self {
        match k {
            TimelineKind::Standalone => Self::Standalone,
            TimelineKind::ServerChannel => Self::ServerChannel,
            TimelineKind::ServerActivity => Self::ServerActivity,
            TimelineKind::WelcomeChannel => Self::WelcomeChannel,
        }
    }
}

/// Why a message couldn't be decrypted; see `miscord_core::timeline::Undecryptable`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Undecryptable {
    Waiting,
    BeforeJoined,
    NotMarkedShared,
    HistoryNotShared,
    NobodyHasKeys,
    NobodyToAsk,
    VerifyThisSession,
    NoBackup,
    WithheldUnverified,
    Withheld,
    UntrustedSender,
    NotFromSender,
}

impl From<core::Undecryptable> for Undecryptable {
    fn from(u: core::Undecryptable) -> Self {
        use core::Undecryptable as U;
        match u {
            U::Waiting => Self::Waiting,
            U::BeforeJoined => Self::BeforeJoined,
            U::NotMarkedShared => Self::NotMarkedShared,
            U::HistoryNotShared => Self::HistoryNotShared,
            U::NobodyHasKeys => Self::NobodyHasKeys,
            U::NobodyToAsk => Self::NobodyToAsk,
            U::VerifyThisSession => Self::VerifyThisSession,
            U::NoBackup => Self::NoBackup,
            U::WithheldUnverified => Self::WithheldUnverified,
            U::Withheld => Self::Withheld,
            U::UntrustedSender => Self::UntrustedSender,
            U::NotFromSender => Self::NotFromSender,
        }
    }
}

/// A warning about who really sent a message.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Shield {
    /// Red: treat it with suspicion. Grey: just can't be sure.
    pub red: bool,
    pub reason: ShieldReason,
}

/// See `miscord_core::timeline::ShieldReason`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ShieldReason {
    AuthenticityNotGuaranteed,
    UnknownDevice,
    UnsignedDevice,
    UnverifiedIdentity,
    VerificationViolation,
    MismatchedSender,
    SentInClear,
}

impl From<core::ShieldReason> for ShieldReason {
    fn from(r: core::ShieldReason) -> Self {
        use core::ShieldReason as R;
        match r {
            R::AuthenticityNotGuaranteed => Self::AuthenticityNotGuaranteed,
            R::UnknownDevice => Self::UnknownDevice,
            R::UnsignedDevice => Self::UnsignedDevice,
            R::UnverifiedIdentity => Self::UnverifiedIdentity,
            R::VerificationViolation => Self::VerificationViolation,
            R::MismatchedSender => Self::MismatchedSender,
            R::SentInClear => Self::SentInClear,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MediaKind {
    Image,
    Video,
    Audio,
    File,
}

#[derive(Debug, Clone)]
pub enum EntryContent {
    Text { body: String, html: Option<String>, emote: bool, notice: bool, edited: bool, emoji_only: bool, effect: Option<String> },
    Media {
        kind: MediaKind,
        filename: String,
        caption: Option<String>,
        caption_html: Option<String>,
        size: Option<u64>,
        source_json: Option<String>,
        width: Option<u32>,
        height: Option<u32>,
        mimetype: Option<String>,
        duration_ms: Option<u64>,
        thumbnail_json: Option<String>,
        animated: bool,
        /// A voice message, recorded to be heard.
        voice: bool,
        /// Loudness over time, each 0 to 1024.
        waveform: Option<Vec<u16>>,
        /// A picture's description for those who can't see it.
        alt: Option<String>,
    },
    /// Several pictures, videos or files in one message (MSC4274, as other
    /// apps send them), with one caption.
    Gallery { caption: Option<String>, caption_html: Option<String>, items: Vec<GalleryPart> },
    Sticker { body: String, source_json: Option<String>, width: Option<u32>, height: Option<u32> },
    /// A GIF or sticker from the GIF search, sent as its link.
    Gif(ExternalGif),
    Poll(Poll),
    /// A place shared, once or live.
    Location(SharedLocation),
    /// A message announcing one of a server's events: shown as its card,
    /// `body` being what other apps show.
    EventAnnouncement { server_id: String, event: String, body: String },
    Checklist(crate::api::checklists::Checklist),
    /// Looking for group; who's in is asked separately (`lfg_roster`).
    Lfg(crate::api::lfg::LfgGroup),
    /// A game server's status card, kept up to date by the Workflows bot.
    GameServer(GameServerStatus),
    /// The sender asks `to` to verify with them by comparing emoji; the
    /// message's event ID is the request's flow.
    VerificationRequest { to: String },
    Redacted,
    UnableToDecrypt { reason: Undecryptable },
    Notice { text: String, room: Option<String> },
    /// The sender joined.
    Joined,
    Unsupported { description: String },
}

/// One of a gallery's pictures, videos or files.
#[derive(Debug, Clone)]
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

impl From<core::GalleryPart> for GalleryPart {
    fn from(p: core::GalleryPart) -> Self {
        Self {
            kind: p.kind.into(),
            filename: p.filename,
            size: p.size,
            source_json: p.source_json,
            width: p.width,
            height: p.height,
            mimetype: p.mimetype,
            duration_ms: p.duration_ms,
            thumbnail_json: p.thumbnail_json,
            animated: p.animated,
            alt: p.alt,
        }
    }
}

#[derive(Debug, Clone)]
pub struct Reaction {
    pub key: String,
    pub count: u32,
    pub by_me: bool,
    pub senders: Vec<String>,
}

#[derive(Debug, Clone)]
pub struct ReplyPreview {
    pub event_id: String,
    pub sender: Option<String>,
    pub sender_name: Option<String>,
    pub body: Option<String>,
}

/// A thread's root or newest reply.
#[derive(Debug, Clone)]
pub struct ThreadEvent {
    pub event_id: String,
    pub sender: String,
    pub sender_name: Option<String>,
    pub sender_avatar: Option<String>,
    pub timestamp_ms: u64,
    pub body: String,
}

/// Under a message that starts a thread.
#[derive(Debug, Clone)]
pub struct ThreadSummary {
    pub replies: u32,
    pub latest: Option<ThreadEvent>,
}

/// One row of a channel's thread list.
#[derive(Debug, Clone)]
pub struct ThreadItem {
    pub root: ThreadEvent,
    pub latest: Option<ThreadEvent>,
    pub replies: u32,
}

impl From<core::ThreadEvent> for ThreadEvent {
    fn from(e: core::ThreadEvent) -> Self {
        Self {
            event_id: e.event_id,
            sender: e.sender,
            sender_name: e.sender_name,
            sender_avatar: e.sender_avatar,
            timestamp_ms: e.timestamp_ms,
            body: e.body,
        }
    }
}

impl From<miscord_core::threads::ThreadItem> for ThreadItem {
    fn from(i: miscord_core::threads::ThreadItem) -> Self {
        Self { root: i.root.into(), latest: i.latest.map(Into::into), replies: i.replies }
    }
}

#[derive(Debug, Clone)]
pub enum SendState {
    Sent,
    /// For uploads, `sent` of `total` bytes are done; `total` is 0 when
    /// there's nothing to upload or no progress yet.
    Sending { sent: u64, total: u64 },
    Failed { message: String, recoverable: bool },
}

#[derive(Debug, Clone)]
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
    pub thread: Option<ThreadSummary>,
    pub send_state: SendState,
    pub read_by: Vec<String>,
    /// Link previews the sender bundled; empty when they removed them.
    pub bundled_previews: Option<Vec<crate::api::types::LinkPreview>>,
    /// A warning about who really sent it.
    pub shield: Option<Shield>,
    /// Forwarded from elsewhere: where it first came from.
    pub forwarded: Option<Forwarded>,
    /// The sender's status when they sent it (no expiry: it's kept).
    pub status: Option<crate::api::types::UserStatus>,
    /// The sender's clock when they sent it, where they show their time zone.
    pub local_time: Option<SenderTime>,
    /// What the sender was playing when they sent it, a game first; no
    /// times or pictures, just names.
    pub playing: Vec<crate::api::types::PlayingNow>,
    /// The language it's in (a BCP 47 tag, `en`), as the sender's device
    /// found it as it was sent; none when it couldn't say or wasn't Miscord.
    pub lang: Option<String>,
    /// A bot's buttons, menus and forms (MSC4139), as its latest edit has them.
    pub prompts: Option<BotPrompts>,
    /// When it disappears, milliseconds since the epoch.
    pub expires_ms: Option<u64>,
    /// A picture or video that opens once.
    pub view_once: bool,
}

/// A bot's buttons, menus and forms on a message.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BotPrompts {
    /// Shown in the message's place where prompts are understood.
    pub intro: Option<String>,
    pub intro_html: Option<String>,
    /// Who may answer; everyone when `None`, nobody when empty.
    pub scope: Option<Vec<String>>,
    /// We're among those who may answer.
    pub can_answer: bool,
    /// MSC4604's buttons: each press sends a command, and they can be
    /// pressed again.
    pub buttons: bool,
    pub prompts: Vec<BotPrompt>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BotPrompt {
    pub id: String,
    pub label: String,
    pub kind: BotPromptKind,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum BotPromptKind {
    /// Answers when pressed; with a link, opens it instead; with `copy`,
    /// copies that; with a command, asks for its arguments and sends it.
    Button {
        style: PromptStyle,
        url: Option<String>,
        emoji: Option<String>,
        /// Which row, from 1, where the bot says.
        row: Option<u32>,
        copy: Option<String>,
        command: Option<ButtonCommand>,
        disabled: bool,
    },
    /// A line of text, which `validator` (a regex for the whole of it) checks.
    Input { validator: Option<String>, placeholder: Option<String> },
    /// Between `min` and `max` of `options`.
    Select { options: Vec<PromptOption>, min: u32, max: u32, placeholder: Option<String> },
    /// A button that opens a form.
    Form { title: String, fields: Vec<PromptField> },
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PromptStyle {
    Primary,
    Secondary,
    Success,
    Warning,
    Danger,
}

/// The command an MSC4604 button sends, its arguments asked for first.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ButtonCommand {
    pub command: String,
    pub arguments: Vec<crate::api::bot_commands::BotArgument>,
    pub hidden: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PromptOption {
    pub id: String,
    pub label: String,
    pub description: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PromptField {
    pub id: String,
    pub label: String,
    pub paragraph: bool,
    pub required: bool,
    pub placeholder: Option<String>,
    pub validator: Option<String>,
}

/// An answer to a bot's prompt.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PromptAnswer {
    Pressed,
    Typed { text: String },
    Picked { ids: Vec<String> },
    /// A form's fields, by id.
    Filled { fields: Vec<PromptFieldValue> },
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PromptFieldValue {
    pub id: String,
    pub value: String,
}

impl From<PromptAnswer> for miscord_core::prompts::Answer {
    fn from(a: PromptAnswer) -> Self {
        match a {
            PromptAnswer::Pressed => Self::Pressed,
            PromptAnswer::Typed { text } => Self::Typed(text),
            PromptAnswer::Picked { ids } => Self::Picked(ids),
            PromptAnswer::Filled { fields } => Self::Filled(fields.into_iter().map(|f| (f.id, f.value)).collect()),
        }
    }
}

impl From<miscord_core::prompts::Prompts> for BotPrompts {
    fn from(p: miscord_core::prompts::Prompts) -> Self {
        use miscord_core::prompts::{ButtonStyle, PromptKind};
        Self {
            intro: p.intro,
            intro_html: p.intro_html,
            scope: p.scope,
            can_answer: p.can_answer,
            buttons: p.buttons,
            prompts: p
                .prompts
                .into_iter()
                .map(|p| BotPrompt {
                    id: p.id,
                    label: p.label,
                    kind: match p.kind {
                        PromptKind::Button { style, url, emoji, row, copy, command, disabled } => {
                            BotPromptKind::Button {
                                style: match style {
                                    ButtonStyle::Primary => PromptStyle::Primary,
                                    ButtonStyle::Secondary => PromptStyle::Secondary,
                                    ButtonStyle::Success => PromptStyle::Success,
                                    ButtonStyle::Warning => PromptStyle::Warning,
                                    ButtonStyle::Danger => PromptStyle::Danger,
                                },
                                url,
                                emoji,
                                row,
                                copy,
                                command: command.map(|c| ButtonCommand {
                                    command: c.command,
                                    arguments: c.arguments.into_iter().map(Into::into).collect(),
                                    hidden: c.hidden,
                                }),
                                disabled,
                            }
                        }
                        PromptKind::Input { validator, placeholder } => BotPromptKind::Input { validator, placeholder },
                        PromptKind::Select { options, min, max, placeholder } => BotPromptKind::Select {
                            options: options
                                .into_iter()
                                .map(|o| PromptOption { id: o.id, label: o.label, description: o.description })
                                .collect(),
                            min,
                            max,
                            placeholder,
                        },
                        PromptKind::Form { title, fields } => BotPromptKind::Form {
                            title,
                            fields: fields
                                .into_iter()
                                .map(|f| PromptField {
                                    id: f.id,
                                    label: f.label,
                                    paragraph: f.paragraph,
                                    required: f.required,
                                    placeholder: f.placeholder,
                                    validator: f.validator,
                                })
                                .collect(),
                        },
                    },
                })
                .collect(),
        }
    }
}

/// A sender's clock when they sent a message.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SenderTime {
    /// Minutes ahead of UTC (behind when negative) then.
    pub offset_minutes: i32,
    /// Their time zone's IANA name.
    pub zone: Option<String>,
}

/// A poll ([MSC3381]): its answers with their votes so far.
///
/// [MSC3381]: https://github.com/matrix-org/matrix-spec-proposals/pull/3381
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Poll {
    pub question: String,
    pub answers: Vec<PollAnswer>,
    /// How many answers each voter may pick; 1 for a single choice.
    pub max_selections: u32,
    /// Results show as votes come in, not only once it's ended.
    pub disclosed: bool,
    pub ended: bool,
    pub voters: u32,
    /// When it ends by itself, in milliseconds since the epoch.
    pub ends_at: Option<u64>,
    /// Anonymous: where its votes are counted, rather than in the room.
    pub anonymous: Option<String>,
}

/// An anonymous poll's totals, from its counter.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PollTally {
    /// Votes per answer ID; none while results are hidden.
    pub answers: Option<HashMap<String, u32>>,
    pub voters: u32,
    pub ended: bool,
    /// Our own vote.
    pub mine: Vec<String>,
}

impl From<miscord_core::anonymous_polls::Tally> for PollTally {
    fn from(t: miscord_core::anonymous_polls::Tally) -> Self {
        Self { answers: t.answers.map(|a| a.into_iter().collect()), voters: t.voters, ended: t.ended, mine: t.mine }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PollAnswer {
    pub id: String,
    pub text: String,
    pub votes: u32,
    /// We picked it.
    pub mine: bool,
}

/// Where a forwarded message first came from.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Forwarded {
    pub sender: String,
    pub room_id: String,
    pub event_id: Option<String>,
    pub timestamp_ms: Option<u64>,
}

// Boxing `Event` would leak a wrapper into the generated Dart type.
#[allow(clippy::large_enum_variant)]
#[derive(Debug, Clone)]
pub enum TimelineEntry {
    Event(EventEntry),
    DateDivider { timestamp_ms: u64 },
    ReadMarker,
    TimelineStart,
    Other,
}

#[derive(Debug, Clone)]
pub enum TimelineDiff {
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

impl From<core::ItemId> for ItemId {
    fn from(id: core::ItemId) -> Self {
        match id {
            core::ItemId::Event(e) => Self::Event(e),
            core::ItemId::Transaction(t) => Self::Transaction(t),
        }
    }
}

impl From<ItemId> for core::ItemId {
    fn from(id: ItemId) -> Self {
        match id {
            ItemId::Event(e) => Self::Event(e),
            ItemId::Transaction(t) => Self::Transaction(t),
        }
    }
}

impl From<core::MediaKind> for MediaKind {
    fn from(k: core::MediaKind) -> Self {
        match k {
            core::MediaKind::Image => Self::Image,
            core::MediaKind::Video => Self::Video,
            core::MediaKind::Audio => Self::Audio,
            core::MediaKind::File => Self::File,
        }
    }
}

/// One version of an edited message: the original or an edit.
pub struct EditVersion {
    pub timestamp_ms: u64,
    pub content: EntryContent,
}

impl From<core::EditVersion> for EditVersion {
    fn from(v: core::EditVersion) -> Self {
        Self { timestamp_ms: v.timestamp_ms, content: v.content.into() }
    }
}

impl From<core::EntryContent> for EntryContent {
    fn from(c: core::EntryContent) -> Self {
        use core::EntryContent as C;
        match c {
            C::Text { body, html, emote, notice, edited, emoji_only, effect } => {
                Self::Text { body, html, emote, notice, edited, emoji_only, effect }
            }
            C::Media {
                kind,
                filename,
                caption,
                caption_html,
                size,
                source_json,
                width,
                height,
                mimetype,
                duration_ms,
                thumbnail_json,
                animated,
                voice,
                waveform,
                alt,
            } => Self::Media {
                kind: kind.into(),
                filename,
                caption,
                caption_html,
                size,
                source_json,
                width,
                height,
                mimetype,
                duration_ms,
                thumbnail_json,
                animated,
                voice,
                waveform,
                alt,
            },
            C::Gallery { caption, caption_html, items } => {
                Self::Gallery { caption, caption_html, items: items.into_iter().map(Into::into).collect() }
            }
            C::Sticker { body, source_json, width, height } => Self::Sticker { body, source_json, width, height },
            C::Gif(gif) => Self::Gif(gif.into()),
            C::EventAnnouncement { server_id, event, body } => Self::EventAnnouncement { server_id, event, body },
            C::Checklist(list) => Self::Checklist(list.into()),
            C::Lfg(group) => Self::Lfg(group.into()),
            C::GameServer(s) => Self::GameServer(GameServerStatus {
                game: s.game,
                address: s.address,
                name: s.name,
                up: s.up,
                players: s.players,
                max: s.max,
                map: s.map,
                motd: s.motd,
                version: s.version,
                since_ms: s.since_ms,
            }),
            C::VerificationRequest { to } => Self::VerificationRequest { to },
            C::Poll(p) => Self::Poll(Poll {
                question: p.question,
                answers: p
                    .answers
                    .into_iter()
                    .map(|a| PollAnswer { id: a.id, text: a.text, votes: a.votes, mine: a.mine })
                    .collect(),
                max_selections: p.max_selections,
                disclosed: p.disclosed,
                ended: p.ended,
                voters: p.voters,
                ends_at: p.ends_at,
                anonymous: p.anonymous,
            }),
            C::Location(l) => Self::Location(l.into()),
            C::Redacted => Self::Redacted,
            C::UnableToDecrypt { reason } => Self::UnableToDecrypt { reason: reason.into() },
            C::Notice { text, room } => Self::Notice { text, room },
            C::Joined => Self::Joined,
            C::Unsupported { description } => Self::Unsupported { description },
        }
    }
}

impl From<core::EventEntry> for EventEntry {
    fn from(e: core::EventEntry) -> Self {
        Self {
            id: e.id.into(),
            sender: e.sender,
            sender_name: e.sender_name,
            sender_avatar: e.sender_avatar,
            timestamp_ms: e.timestamp_ms,
            is_own: e.is_own,
            editable: e.editable,
            can_reply: e.can_reply,
            highlighted: e.highlighted,
            content: e.content.into(),
            reactions: e
                .reactions
                .into_iter()
                .map(|r| Reaction { key: r.key, count: r.count, by_me: r.by_me, senders: r.senders })
                .collect(),
            reply_to: e.reply_to.map(|r| ReplyPreview {
                event_id: r.event_id,
                sender: r.sender,
                sender_name: r.sender_name,
                body: r.body,
            }),
            thread: e.thread.map(|t| ThreadSummary { replies: t.replies, latest: t.latest.map(Into::into) }),
            send_state: match e.send_state {
                core::SendState::Sent => SendState::Sent,
                core::SendState::Sending { sent, total } => SendState::Sending { sent, total },
                core::SendState::Failed { message, recoverable } => SendState::Failed { message, recoverable },
            },
            read_by: e.read_by,
            bundled_previews: e.bundled_previews.map(|ps| ps.into_iter().map(Into::into).collect()),
            shield: e.shield.map(|s| Shield { red: s.red, reason: s.reason.into() }),
            forwarded: e.forwarded.map(|f| Forwarded {
                sender: f.sender,
                room_id: f.room_id,
                event_id: f.event_id,
                timestamp_ms: f.timestamp_ms,
            }),
            status: e.status.map(|s| crate::api::types::UserStatus { emoji: s.emoji, text: s.text, expires_ts: None }),
            local_time: e.local_time.map(|t| SenderTime { offset_minutes: t.offset_minutes, zone: t.zone }),
            playing: e.playing.into_iter().map(Into::into).collect(),
            lang: e.lang,
            prompts: e.prompts.map(Into::into),
            expires_ms: e.expires_ms,
            view_once: e.view_once,
        }
    }
}

impl From<core::TimelineEntry> for TimelineEntry {
    fn from(e: core::TimelineEntry) -> Self {
        match e {
            core::TimelineEntry::Event(e) => Self::Event((*e).into()),
            core::TimelineEntry::DateDivider { timestamp_ms } => Self::DateDivider { timestamp_ms },
            core::TimelineEntry::ReadMarker => Self::ReadMarker,
            core::TimelineEntry::TimelineStart => Self::TimelineStart,
            core::TimelineEntry::Other => Self::Other,
        }
    }
}

fn all(values: Vec<core::TimelineEntry>) -> Vec<TimelineEntry> {
    values.into_iter().map(Into::into).collect()
}

impl From<core::EntryDiff> for TimelineDiff {
    fn from(d: core::EntryDiff) -> Self {
        use core::EntryDiff as D;
        match d {
            D::Append { values } => Self::Append { values: all(values) },
            D::Clear => Self::Clear,
            D::PushFront { value } => Self::PushFront { value: value.into() },
            D::PushBack { value } => Self::PushBack { value: value.into() },
            D::PopFront => Self::PopFront,
            D::PopBack => Self::PopBack,
            D::Insert { index, value } => Self::Insert { index, value: value.into() },
            D::Set { index, value } => Self::Set { index, value: value.into() },
            D::Remove { index } => Self::Remove { index },
            D::Truncate { length } => Self::Truncate { length },
            D::Reset { values } => Self::Reset { values: all(values) },
        }
    }
}

/// A custom emoji or sticker from a pack.
#[derive(Debug, Clone)]
pub struct PackImage {
    pub shortcode: String,
    pub url: String,
    pub body: Option<String>,
    pub width: Option<u32>,
    pub height: Option<u32>,
    pub emoticon: bool,
    pub sticker: bool,
}

/// An image pack usable in a room; see `miscord_core::emotes`.
#[derive(Debug, Clone)]
pub struct ImagePack {
    pub id: String,
    pub name: String,
    pub avatar_url: Option<String>,
    pub room_id: Option<String>,
    pub state_key: String,
    pub images: Vec<PackImage>,
}

impl From<miscord_core::emotes::PackImage> for PackImage {
    fn from(i: miscord_core::emotes::PackImage) -> Self {
        Self {
            shortcode: i.shortcode,
            url: i.url,
            body: i.body,
            width: i.width,
            height: i.height,
            emoticon: i.emoticon,
            sticker: i.sticker,
        }
    }
}

/// A place someone shared; see `miscord_core::location`.
#[derive(Debug, Clone)]
pub struct SharedLocation {
    /// Where, in degrees; none for a live one with no place sent yet.
    pub latitude: Option<f64>,
    pub longitude: Option<f64>,
    /// How far off it may be, in metres.
    pub uncertainty_m: Option<f64>,
    /// What the place is, when the sender named it.
    pub description: Option<String>,
    /// Where the sender is (or was), not a pin they dropped.
    pub own: bool,
    /// When it was there (ms since the epoch).
    pub at_ms: Option<u64>,
    /// Shared live: until when (ms since the epoch).
    pub live_until: Option<u64>,
    /// Shared live and still going.
    pub live: bool,
}

impl From<miscord_core::location::Location> for SharedLocation {
    fn from(l: miscord_core::location::Location) -> Self {
        let miscord_core::location::Location {
            latitude,
            longitude,
            uncertainty_m,
            description,
            own,
            at_ms,
            live_until,
            live,
        } = l;
        Self { latitude, longitude, uncertainty_m, description, own, at_ms, live_until, live }
    }
}

/// A GIF or sticker from the GIF search; see `miscord_core::gifs`.
#[derive(Debug, Clone)]
pub struct ExternalGif {
    /// The file shown in Miscord.
    pub url: String,
    /// The link sent as the message, for every other client.
    pub link: String,
    pub width: u32,
    pub height: u32,
    pub title: String,
    pub sticker: bool,
}

impl From<miscord_core::gifs::ExternalGif> for ExternalGif {
    fn from(g: miscord_core::gifs::ExternalGif) -> Self {
        let miscord_core::gifs::ExternalGif { url, link, width, height, title, sticker } = g;
        Self { url, link, width, height, title, sticker }
    }
}

impl From<ExternalGif> for miscord_core::gifs::ExternalGif {
    fn from(g: ExternalGif) -> Self {
        let ExternalGif { url, link, width, height, title, sticker } = g;
        Self { url, link, width, height, title, sticker }
    }
}

impl From<PackImage> for miscord_core::emotes::PackImage {
    fn from(i: PackImage) -> Self {
        Self {
            shortcode: i.shortcode,
            url: i.url,
            body: i.body,
            width: i.width,
            height: i.height,
            emoticon: i.emoticon,
            sticker: i.sticker,
        }
    }
}

impl From<miscord_core::emotes::Pack> for ImagePack {
    fn from(p: miscord_core::emotes::Pack) -> Self {
        Self {
            id: p.id,
            name: p.name,
            avatar_url: p.avatar_url,
            room_id: p.room_id,
            state_key: p.state_key,
            images: p.images.into_iter().map(Into::into).collect(),
        }
    }
}

impl From<ImagePack> for miscord_core::emotes::Pack {
    fn from(p: ImagePack) -> Self {
        Self {
            id: p.id,
            name: p.name,
            avatar_url: p.avatar_url,
            room_id: p.room_id,
            state_key: p.state_key,
            images: p.images.into_iter().map(Into::into).collect(),
        }
    }
}

/// A server whose emoji we may change: where pictures and packs can go.
#[derive(Debug, Clone)]
pub struct PackServer {
    pub room_id: String,
    pub name: String,
    pub avatar_url: Option<String>,
}

/// A pack found while browsing; see `miscord_core::emotes::FoundPack`.
#[derive(Debug, Clone)]
pub struct FoundPack {
    pub pack: ImagePack,
    /// The room or server it's in; empty for our own.
    pub room_name: String,
    pub in_server: bool,
    pub can_edit: bool,
    pub everywhere: bool,
    pub joined: bool,
}

impl From<miscord_core::emotes::FoundPack> for FoundPack {
    fn from(f: miscord_core::emotes::FoundPack) -> Self {
        Self {
            pack: f.pack.into(),
            room_name: f.room_name,
            in_server: f.in_server,
            can_edit: f.can_edit,
            everywhere: f.everywhere,
            joined: f.joined,
        }
    }
}

/// A picture to add to a pack, under a shortcode.
#[derive(Debug, Clone)]
pub struct NewPackImage {
    pub shortcode: String,
    pub data: Vec<u8>,
    pub filename: String,
}

/// What a pack file brought in from elsewhere holds: pictures to upload
/// (a zip), or a pack already on Matrix (its JSON), whose pictures are
/// re-used; see `miscord_core::pack_import`.
#[derive(Debug, Clone)]
pub struct PackFileRead {
    /// The pack's name, from the file or what it says.
    pub name: String,
    /// Pictures to upload, each under the shortcode it came with.
    pub pictures: Vec<NewPackImage>,
    /// A pack on Matrix, to copy rather than upload.
    pub on_matrix: Option<ImagePack>,
    /// What was left out, and why.
    pub skipped: Vec<String>,
}

impl From<miscord_core::pack_import::PackFile> for PackFileRead {
    fn from(f: miscord_core::pack_import::PackFile) -> Self {
        use miscord_core::pack_import::PackFile;
        match f {
            PackFile::Pictures { name, pictures, skipped } => Self {
                name,
                pictures: pictures
                    .into_iter()
                    .map(|p| NewPackImage { shortcode: p.shortcode, data: p.data, filename: p.filename })
                    .collect(),
                on_matrix: None,
                skipped,
            },
            PackFile::OnMatrix(pack) => Self {
                name: pack.name.clone(),
                pictures: Vec::new(),
                on_matrix: Some(pack.into()),
                skipped: Vec::new(),
            },
        }
    }
}

/// A picture that couldn't be added to a pack, and why.
#[derive(Debug, Clone)]
pub struct PackImageFailure {
    pub shortcode: String,
    pub error: String,
}

/// A room's own packs, and whether we may change them.
#[derive(Debug, Clone)]
pub struct RoomPacks {
    pub packs: Vec<ImagePack>,
    pub can_edit: bool,
    /// The ID to add to when the room has no pack yet.
    pub new_pack_id: String,
}

/// What the composer sends: Markdown as it was typed, the mentions picked
/// in it (what was typed for each → its `matrix.to` link), and the custom
/// emoji it may use (shortcode → `mxc://` URI).
#[derive(Debug, Clone, Default)]
pub struct Draft {
    pub text: String,
    pub mentions: HashMap<String, String>,
    pub emotes: HashMap<String, String>,
    /// The roles a mention may name, by ID: a mention picked as
    /// `miscord-role:<id>` notifies the role's members.
    pub roles: HashMap<String, RoleMention>,
    /// Sent without notifying anyone, as `@silent` first does.
    pub silent: bool,
}

/// A role that may be mentioned: its colour and who has it.
#[derive(Debug, Clone, Default)]
pub struct RoleMention {
    pub color: Option<String>,
    pub members: Vec<String>,
}

impl From<Draft> for miscord_core::compose::Draft {
    fn from(d: Draft) -> Self {
        let roles = d
            .roles
            .into_iter()
            .map(|(id, r)| {
                let members = r.members.iter().filter_map(|m| m.as_str().try_into().ok()).collect();
                (id, miscord_core::compose::RoleMention { color: r.color, members })
            })
            .collect();
        Self {
            text: d.text,
            mentions: d.mentions.into_iter().collect(),
            emotes: d.emotes.into_iter().collect(),
            roles,
            silent: d.silent,
        }
    }
}

/// How to send a file.
#[derive(Debug, Clone, Default)]
pub struct UploadOptions {
    /// Send a big picture as a smaller copy, without its metadata.
    pub compress: bool,
    /// What the app found out about a video.
    pub video: Option<VideoDetails>,
    /// A picture's description for those who can't see it.
    pub alt_text: Option<String>,
    /// A picture or video that opens once for each person.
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

impl From<UploadOptions> for miscord_core::timeline::UploadOptions {
    fn from(o: UploadOptions) -> Self {
        Self {
            compress: o.compress,
            video: o.video.map(|v| miscord_core::timeline::VideoDetails {
                width: v.width,
                height: v.height,
                duration_ms: v.duration_ms,
                poster: v.poster,
            }),
            alt_text: o.alt_text,
            view_once: o.view_once,
        }
    }
}

/// A game server's status, as its card shows it.
#[derive(Debug, Clone)]
pub struct GameServerStatus {
    /// `minecraft` or `source` (Steam's A2S).
    pub game: String,
    pub address: String,
    pub name: String,
    pub up: bool,
    pub players: u32,
    pub max: u32,
    pub map: String,
    pub motd: String,
    pub version: String,
    /// When it last changed, in ms.
    pub since_ms: u64,
}
