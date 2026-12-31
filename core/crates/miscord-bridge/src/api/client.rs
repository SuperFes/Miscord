//! The client handle Dart holds on to.

use std::collections::HashMap;
use std::future::Future;
use std::path::Path;
use std::sync::{Arc, LazyLock, Mutex, Weak};
use std::time::Duration;

use flutter_rust_bridge::frb;
use miscord_core::{Session, SyncState};
use tokio::runtime::Runtime;
use tokio::task::JoinHandle;

use futures_util::StreamExt;

use crate::api::types::{Hook, ChannelBackground, ChannelBackgrounds, ScrobbleView, SyncedDraft, SyncedReading, ChatBridge, BridgeLoginStep, ChatAppSettings, UserTag, UserTagsView, KeptCard,
    AuditEntry, AutoModRule, Ban, ServerAutoMod, ServerLockdown, ServerBot, IdentityResetAuth, ServerTemplate, ChannelOverride, ChannelOverrides, DownloadProgress, OverrideWarning, Posting, JoinRequest, StreamSource, OwnLinkPreviews,
    AccountPage, ChannelKind, DeviceInfo, DiscoverPage, LinkPreview, MemberGroup, Mention, MessageNotification, UnreadRoom, MessageRef, MutualServer, NameColor, LinkedRoom, NotifyDefaults, NotifyLevel, ServerLimits, Permission,
    PresenceStatus, PrivacySettings, Profile, RecentEmoji, ProfileEdit, ProfileImage, RoomSettings, Security, ServerAccess, ServerList, ServerGuide, ServerLook, ServerProfile, ServerRoles, ServerTag, ServerTagState, SessionEvent, SuperReaction, WearableTag, SignOut,
    StreamKey, SyncStatus, UserCard, UserPresence, to_flags,
};
use crate::frb_generated::StreamSink;

/// A link anyone can join a call from.
#[derive(Debug, Clone)]
pub struct CallLink {
    pub url: String,
    pub code: String,
    pub expires_at: u64,
}

/// A Discord bot the bridge takes.
#[derive(Debug, Clone)]
pub struct DiscordBot {
    pub id: String,
    pub name: String,
}

/// A Discord server our bot is in: its icon an mxc:// URI or empty, its
/// space once brought over.
#[derive(Debug, Clone)]
pub struct DiscordGuild {
    pub id: String,
    pub name: String,
    pub icon: String,
    pub space: Option<String>,
}

/// Where we stand with our server's Discord bridge.
#[derive(Debug, Clone)]
pub struct DiscordBridgeStatus {
    pub signed_in: bool,
    pub connected: bool,
    pub bot: Option<DiscordBot>,
    /// Adds the bot to a Discord server.
    pub invite_url: Option<String>,
    pub guilds: Vec<DiscordGuild>,
}

/// A bot token checked with Discord: the switches still off in the
/// Developer Portal (`server_members`, `message_content`).
#[derive(Debug, Clone)]
pub struct DiscordTokenCheck {
    pub bot: DiscordBot,
    pub missing: Vec<String>,
    pub invite_url: String,
}

/// How many of a server's Discord people have moved: Discord's people
/// (bots left out), how many have their own link, how many claimed it, who
/// (newest first), whether Discord's side is read only, and whether
/// `/miscord` reaches our server.
#[derive(Debug, Clone)]
pub struct DiscordMoved {
    pub members: u32,
    pub invited: u32,
    pub moved: u32,
    pub people: Vec<DiscordMover>,
    pub read_only: bool,
    pub commands: bool,
}

/// Someone who moved: their Discord name, and who they are here.
#[derive(Debug, Clone)]
pub struct DiscordMover {
    pub name: String,
    pub user_id: String,
}

fn discord_moved(moved: miscord_core::discord_bridge::DiscordMoved) -> DiscordMoved {
    DiscordMoved {
        members: moved.members,
        invited: moved.invited,
        moved: moved.moved,
        people: moved.people.into_iter().map(|(name, user_id)| DiscordMover { name, user_id }).collect(),
        read_only: moved.read_only,
        commands: moved.commands,
    }
}

/// A Discord person's own link to a server, read before signing in: the
/// code to claim once in, the homeserver to sign up on, the Discord
/// server, their name and picture there, their invite code for signing up
/// when the server hands them out, and whether someone used it already.
#[derive(Debug, Clone)]
pub struct DiscordJoinInfo {
    pub code: String,
    pub server: String,
    pub guild: String,
    pub name: String,
    pub avatar_url: String,
    pub registration_token: Option<String>,
    pub claimed: bool,
}

/// A server joined through a Discord person's link: its space and name.
#[derive(Debug, Clone)]
pub struct DiscordClaimed {
    pub space: String,
    pub guild: String,
}

/// Reads a Discord person's link to a server; None when `link` isn't one.
pub async fn discord_join_info(link: String) -> anyhow::Result<Option<DiscordJoinInfo>> {
    let info = on_runtime(async move { miscord_core::discord_bridge::join_info(&link).await }).await?;
    Ok(info.map(|i| DiscordJoinInfo {
        code: i.code,
        server: i.server,
        guild: i.guild,
        name: i.name,
        avatar_url: i.avatar_url,
        registration_token: i.registration_token,
        claimed: i.claimed,
    }))
}

/// An invite link to a server.
#[derive(Debug, Clone)]
pub struct InviteLink {
    pub code: String,
    pub url: String,
    pub space: String,
    /// Who made it.
    pub creator: String,
    /// Milliseconds since the epoch.
    pub created_ms: u64,
    pub uses: u32,
    /// 0: no limit.
    pub max_uses: u32,
    /// Milliseconds since the epoch; None: never.
    pub expires_at_ms: Option<u64>,
    /// Someone without an account can sign up with it.
    pub signs_up: bool,
}

/// The invite links to a server we may see, and whether we may end
/// others'.
#[derive(Debug, Clone)]
pub struct InviteLinks {
    pub links: Vec<InviteLink>,
    pub may_manage: bool,
}

/// What an invite link says, read before signing in.
#[derive(Debug, Clone)]
pub struct InviteInfo {
    pub code: String,
    /// The link itself, for using it once signed in.
    pub link: String,
    /// The homeserver to sign up on.
    pub server: String,
    pub space: String,
    pub name: String,
    pub topic: String,
    pub members: u32,
    pub inviter_name: String,
    pub icon_url: Option<String>,
    /// The invite code for signing up, when the link has one.
    pub registration_token: Option<String>,
    pub expires_at_ms: Option<u64>,
}

/// A server joined by an invite link: its space and name.
#[derive(Debug, Clone)]
pub struct InviteJoined {
    pub space: String,
    pub name: String,
}

fn invite_link(l: miscord_core::invites::InviteLink) -> InviteLink {
    InviteLink {
        code: l.code,
        url: l.url,
        space: l.space,
        creator: l.creator,
        created_ms: l.created_ms,
        uses: l.uses,
        max_uses: l.max_uses,
        expires_at_ms: l.expires_at_ms,
        signs_up: l.signs_up,
    }
}

/// Reads an invite link, signed in or not; None when `link` isn't one.
pub async fn invite_link_info(link: String) -> anyhow::Result<Option<InviteInfo>> {
    let info = on_runtime(async move { miscord_core::invites::info(&link).await }).await?;
    Ok(info.map(|i| InviteInfo {
        code: i.code,
        link: i.link,
        server: i.server,
        space: i.space,
        name: i.name,
        topic: i.topic,
        members: i.members,
        inviter_name: i.inviter_name,
        icon_url: i.icon_url,
        registration_token: i.registration_token,
        expires_at_ms: i.expires_at_ms,
    }))
}

fn discord_bot(bot: miscord_core::discord_bridge::DiscordBot) -> DiscordBot {
    DiscordBot { id: bot.id, name: bot.name }
}

fn discord_status(status: miscord_core::discord_bridge::DiscordBridgeStatus) -> DiscordBridgeStatus {
    DiscordBridgeStatus {
        signed_in: status.signed_in,
        connected: status.connected,
        bot: status.bot.map(discord_bot),
        invite_url: status.invite_url,
        guilds: status
            .guilds
            .into_iter()
            .map(|g| DiscordGuild { id: g.id, name: g.name, icon: g.icon, space: g.space })
            .collect(),
    }
}

/// What a background check found: messages to notify, and calls ringing us.
#[derive(Debug, Clone)]
pub struct BackgroundFound {
    pub notifications: Vec<MessageNotification>,
    pub rings: Vec<crate::api::calls::IncomingCall>,
}

/// matrix-sdk wants a multi-threaded tokio runtime; we own one rather than
/// depend on whichever executor the bridge happens to use.
pub(crate) static RUNTIME: LazyLock<Runtime> = LazyLock::new(|| Runtime::new().expect("tokio runtime"));

pub(crate) async fn on_runtime<T: Send + 'static>(f: impl Future<Output = T> + Send + 'static) -> T {
    RUNTIME.spawn(f).await.expect("task panicked")
}

/// Live sessions by data directory. A background task or push handler
/// runs in the app's process, possibly while the UI is up; sharing the one
/// session keeps two clients off the same store.
static SESSIONS: LazyLock<Mutex<HashMap<String, Weak<Session>>>> = LazyLock::new(Default::default);

fn live_session(data_dir: &str) -> Option<Arc<Session>> {
    SESSIONS.lock().unwrap().get(data_dir).and_then(Weak::upgrade)
}

/// Stops handing out `session`: it's signed out, though a background task
/// may still hold it.
fn unregister(session: &Arc<Session>) {
    SESSIONS.lock().unwrap().retain(|_, live| !std::ptr::eq(live.as_ptr(), Arc::as_ptr(session)));
}

pub(crate) fn register(data_dir: &str, session: Session) -> Arc<Session> {
    let session = Arc::new(session);
    SESSIONS.lock().unwrap().insert(data_dir.to_owned(), Arc::downgrade(&session));
    session
}

/// The process's session for `data_dir`, restoring it if there is none.
async fn shared_session(
    data_dir: String,
    session_json: String,
    store_passphrase: Option<String>,
) -> anyhow::Result<Arc<Session>> {
    if let Some(session) = live_session(&data_dir) {
        return Ok(session);
    }
    let session = on_runtime({
        let data_dir = data_dir.clone();
        async move { Session::restore(Path::new(&data_dir), &session_json, store_passphrase.as_deref()).await }
    })
    .await?;
    // Another caller may have restored it meanwhile; keep theirs.
    Ok(live_session(&data_dir).unwrap_or_else(|| register(&data_dir, session)))
}

#[frb(opaque)]
pub struct MiscordClient {
    session: Arc<Session>,
    sync_task: Mutex<Option<JoinHandle<()>>>,
}

impl MiscordClient {
    pub(crate) fn new(session: Arc<Session>) -> Self {
        Self { session, sync_task: Mutex::new(None) }
    }

    #[frb(ignore)]
    pub(crate) fn session(&self) -> Arc<Session> {
        self.session.clone()
    }

    #[frb(sync)]
    pub fn user_id(&self) -> Option<String> {
        self.session.client().user_id().map(|u| u.to_string())
    }

    /// The session as JSON, for the platform keychain; pass it to [`restore`]
    /// next launch. Re-save it periodically in case tokens rotated.
    #[frb(sync)]
    pub fn session_json(&self) -> anyhow::Result<String> {
        Ok(self.session.session_json()?)
    }

    /// Whether a soft logout can be answered with a password, rather than
    /// signing in through the browser again.
    #[frb(sync)]
    pub fn signed_in_with_password(&self) -> bool {
        self.session.signed_in_with_password()
    }

    /// After a soft logout, signs back in with `password` as the same device,
    /// keeping this device's messages and keys. Returns the session to save
    /// and [`restore`] from; once it succeeds this client stops and is done
    /// with. A wrong password leaves it as it was, to try again.
    pub async fn reauthenticate(&self, password: String) -> anyhow::Result<String> {
        let session = self.session.clone();
        let saved = on_runtime(async move { session.reauthenticate(&password).await }).await?;
        let task = self.sync_task.lock().unwrap().take();
        if let Some(task) = task {
            task.abort();
            let _ = task.await;
        }
        unregister(&self.session);
        Ok(saved)
    }

    /// Stream token refreshes (save [`MiscordClient::session_json`] again)
    /// and the server signing this session out.
    #[frb(sync)]
    pub fn watch_session(&self, sink: StreamSink<SessionEvent>) {
        let events = self.session.session_events();
        RUNTIME.spawn(async move {
            let mut events = Box::pin(events);
            while let Some(event) = events.next().await {
                if sink.add(event.into()).is_err() {
                    break;
                }
            }
        });
    }

    /// Of `room_ids`, those read now, here or on another device, as the
    /// last sync left them: their notifications can go.
    #[frb(sync)]
    pub fn read_now(&self, room_ids: Vec<String>) -> Vec<String> {
        self.session.read_now(&room_ids)
    }

    /// Of `room_ids`, those the homeserver says are read, here or on
    /// another device, asking it rather than going by this session's sync,
    /// which may be behind.
    pub async fn read_on_server(&self, room_ids: Vec<String>) -> anyhow::Result<Vec<String>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.read_on_server(&room_ids).await }).await?)
    }

    /// For a background task or a push: catch up once and return what
    /// should notify, and the calls ringing us. Save
    /// [`MiscordClient::session_json`] afterwards, as tokens may have been
    /// refreshed.
    pub async fn background_check(&self) -> anyhow::Result<BackgroundFound> {
        let session = self.session.clone();
        on_runtime(async move {
            let found = session.background_check(Duration::from_secs(25)).await?;
            Ok::<_, miscord_core::Error>(BackgroundFound {
                notifications: found.into_iter().map(Into::into).collect(),
                rings: crate::api::calls::IncomingCall::marked(
                    session.ringing().iter().map(Into::into),
                    &session.vip_settings().await,
                ),
            })
        })
        .await
        .map_err(Into::into)
    }

    /// After [Self::background_check] found calls ringing us, syncs on while
    /// they ring, giving each room whose ring stopped (hung up, answered or
    /// declined on another device, or rung out); ends once none rings, or
    /// once the app syncs in this process.
    pub async fn follow_rings(&self, ended: StreamSink<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        on_runtime(async move {
            session
                .follow_rings(move |room| {
                    let _ = ended.add(room);
                })
                .await
        })
        .await
        .map_err(Into::into)
    }

    /// Start the background sync loop. Calling it again while running does nothing.
    #[frb(sync)]
    pub fn start_sync(&self, status: StreamSink<SyncStatus>) {
        let mut task = self.sync_task.lock().unwrap();
        if task.as_ref().is_some_and(|t| !t.is_finished()) {
            return;
        }
        // Already syncing for an earlier UI in this process.
        if self.session.is_syncing() {
            let _ = status.add(SyncStatus::Running);
            return;
        }
        let session = self.session.clone();
        *task = Some(RUNTIME.spawn(async move {
            let _ = status.add(SyncStatus::Running);
            let reconnecting = |state| {
                let _ = status.add(match state {
                    SyncState::Connected => SyncStatus::Running,
                    SyncState::Reconnecting { error } => SyncStatus::Reconnecting { message: error },
                });
            };
            let result = session.sync(reconnecting).await;
            let _ = status.add(match result {
                Ok(()) => SyncStatus::Stopped,
                Err(e) => SyncStatus::Failed { message: e.to_string() },
            });
        }));
    }

    /// While sync is reconnecting, skip the rest of the wait and try now.
    #[frb(sync)]
    pub fn retry_sync_now(&self) {
        self.session.retry_sync_now();
    }

    /// After the device slept: sync drops the request it was waiting on and
    /// asks again, so what came meanwhile arrives now (Sailfish's wake-ups).
    #[frb(sync)]
    pub fn wake_sync(&self) {
        self.session.wake_sync();
    }

    /// Stream the server tree: the current value immediately, then every change.
    #[frb(sync)]
    pub fn watch_servers(&self, sink: StreamSink<ServerList>) {
        let mut rx = self.session.servers();
        RUNTIME.spawn(async move {
            loop {
                let list: ServerList = rx.borrow_and_update().clone().into();
                // Dart closed the stream.
                if sink.add(list).is_err() || rx.changed().await.is_err() {
                    break;
                }
            }
        });
    }

    /// Stream this session's encryption status: current value first, then changes.
    #[frb(sync)]
    pub fn watch_security(&self, sink: StreamSink<Security>) {
        let stream = self.session.security();
        RUNTIME.spawn(async move {
            let mut stream = Box::pin(stream);
            while let Some(state) = stream.next().await {
                if sink.add(state.into()).is_err() {
                    break;
                }
            }
        });
    }

    /// Stream messages that should notify, as they arrive while syncing.
    /// Catching up after startup doesn't notify; the unread counts show it.
    #[frb(sync)]
    pub fn watch_notifications(&self, sink: StreamSink<MessageNotification>) {
        let mut rx = self.session.notifications();
        RUNTIME.spawn(async move {
            loop {
                match rx.recv().await {
                    Ok(n) => {
                        if sink.add(n.into()).is_err() {
                            break;
                        }
                    }
                    // Fell behind; the dropped ones still count as unread.
                    Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => continue,
                    Err(tokio::sync::broadcast::error::RecvError::Closed) => break,
                }
            }
        });
    }

    /// Stream messages to read aloud as they arrive: in the rooms being
    /// read aloud, and those sent with `/tts`.
    pub fn watch_spoken(&self, sink: StreamSink<crate::api::speech::SpokenMessage>) {
        let mut rx = self.session.spoken();
        RUNTIME.spawn(async move {
            loop {
                match rx.recv().await {
                    Ok(s) => {
                        if sink.add(s.into()).is_err() {
                            break;
                        }
                    }
                    Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => continue,
                    Err(tokio::sync::broadcast::error::RecvError::Closed) => break,
                }
            }
        });
    }

    /// Stream summaries of messages arriving long after they were sent (a
    /// bridge bringing in a service's history), by place, each a count so
    /// far, to show as one quiet notification a place.
    pub fn watch_catching_up(&self, sink: StreamSink<CatchingUp>) {
        let mut rx = self.session.catching_up();
        RUNTIME.spawn(async move {
            loop {
                match rx.recv().await {
                    Ok(c) => {
                        if sink.add(CatchingUp { place: c.place, messages: c.messages, chats: c.chats }).is_err() {
                            break;
                        }
                    }
                    Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => continue,
                    Err(tokio::sync::broadcast::error::RecvError::Closed) => break,
                }
            }
        });
    }

    /// Stream super reactions as they arrive, ours included, to burst on
    /// the messages they're on.
    #[frb(sync)]
    pub fn watch_super_reactions(&self, sink: StreamSink<SuperReaction>) {
        let mut rx = self.session.super_reactions();
        RUNTIME.spawn(async move {
            loop {
                match rx.recv().await {
                    Ok(r) => {
                        if sink.add(r.into()).is_err() {
                            break;
                        }
                    }
                    // Missed bursts are only missed bursts.
                    Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => continue,
                    Err(tokio::sync::broadcast::error::RecvError::Closed) => break,
                }
            }
        });
    }

    /// When a room notifies: every message, mentions only, or never.
    pub async fn set_notify_level(&self, room_id: String, level: NotifyLevel) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_notify_level(&room_id, level.into()).await }).await?)
    }

    /// Every notification cadence chosen.
    pub async fn cadence_settings(&self) -> crate::api::types::CadenceSettings {
        let session = self.session.clone();
        on_runtime(async move { session.cadence_settings().await }).await.into()
    }

    /// The account's VIPs, who and where always gets through.
    pub async fn vip_settings(&self) -> crate::api::types::VipSettings {
        let session = self.session.clone();
        let s = on_runtime(async move { session.vip_settings().await }).await;
        crate::api::types::VipSettings {
            people: s.people.into_iter().collect(),
            rooms: s.rooms.into_iter().collect(),
        }
    }

    /// Makes `id` (someone's user ID, or a room's ID) a VIP, or not.
    pub async fn set_vip(&self, id: String, on: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_vip(&id, on).await }).await?)
    }

    /// How often `target` alerts: "default" for channels, "direct" for DMs,
    /// or a server's (`server`) or room's ID; `None` takes a server's or
    /// room's own choice away.
    pub async fn set_cadence(
        &self,
        target: String,
        server: bool,
        cadence: Option<crate::api::types::NotifyCadence>,
    ) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_cadence(&target, server, cadence.map(Into::into)).await }).await?)
    }

    /// Set every joined channel of a server to `level`.
    pub async fn set_server_notify_level(&self, space_id: String, level: NotifyLevel) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_server_notify_level(&space_id, level.into()).await }).await?)
    }

    /// The homeserver's limits: uploads, messages and streams.
    pub async fn server_limits(&self) -> ServerLimits {
        let session = self.session.clone();
        on_runtime(async move { session.limits().await }).await.into()
    }

    /// What DMs and group rooms notify for by default, and keywords.
    pub async fn notify_defaults(&self) -> NotifyDefaults {
        let session = self.session.clone();
        on_runtime(async move { session.notify_defaults().await }).await.into()
    }

    /// The default for DMs (`direct`) or group rooms and channels; mute
    /// means mentions only.
    pub async fn set_default_notify_level(&self, direct: bool, level: NotifyLevel) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_default_notify_level(direct, level.into()).await }).await?)
    }

    /// The words that notify like a mention.
    pub async fn set_notify_keywords(&self, keywords: Vec<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_notify_keywords(&keywords).await }).await?)
    }

    /// Presence heard so far, then batches of changes as they come.
    #[frb(sync)]
    /// Miscord's settings of type `kind` (`com.miscord.*`) in our account
    /// data, as JSON: what's there now, if anything, then each change any
    /// of our devices makes.
    pub fn watch_account_settings(&self, kind: String, sink: StreamSink<String>) {
        let session = self.session.clone();
        RUNTIME.spawn(async move {
            let (now, mut rx) = session.account_settings(&kind).await;
            if let Some(now) = now {
                if sink.add(now).is_err() {
                    return;
                }
            }
            loop {
                match rx.recv().await {
                    Ok((changed, json)) if changed == kind => {
                        if sink.add(json).is_err() {
                            break;
                        }
                    }
                    Ok(_) | Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => continue,
                    Err(tokio::sync::broadcast::error::RecvError::Closed) => break,
                }
            }
        });
    }

    /// Keeps Miscord's settings of type `kind` in our account data, for our
    /// other devices.
    pub async fn set_account_settings(&self, kind: String, json: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_account_settings(&kind, &json).await }).await?)
    }

    pub fn watch_presence(&self, sink: StreamSink<Vec<UserPresence>>) {
        let (now, mut rx) = self.session.presence_changes();
        RUNTIME.spawn(async move {
            if sink.add(now.into_iter().map(Into::into).collect()).is_err() {
                return;
            }
            loop {
                match rx.recv().await {
                    Ok(batch) => {
                        if sink.add(batch.into_iter().map(Into::into).collect()).is_err() {
                            break;
                        }
                    }
                    Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => continue,
                    Err(tokio::sync::broadcast::error::RecvError::Closed) => break,
                }
            }
        });
    }

    /// Follows these people's presence (the ones on screen), instead of
    /// whoever was followed before.
    pub async fn track_presence(&self, user_ids: Vec<String>) {
        let session = self.session.clone();
        on_runtime(async move { session.track_presence(&user_ids).await }).await
    }

    /// Our status as chosen: online, idle or invisible.
    pub async fn presence_status(&self) -> PresenceStatus {
        let session = self.session.clone();
        on_runtime(async move { session.presence_status().await }).await.into()
    }

    /// Chooses our status, for every device.
    pub async fn set_presence_status(&self, status: PresenceStatus) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_presence_status(status.into()).await }).await?)
    }

    /// When paused notifications come back (ms since the epoch); null when
    /// they aren't paused.
    pub async fn notifications_paused_until(&self) -> Option<u64> {
        let session = self.session.clone();
        on_runtime(async move { session.notifications_paused_until().await }).await
    }

    /// Pauses notifications on every device until `until` (ms since the
    /// epoch), or brings them back with null.
    pub async fn pause_notifications(&self, until: Option<u64>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.pause_notifications(until).await }).await?)
    }

    /// The app went out of sight (`away`) or came back; online shows as idle
    /// while it's away.
    pub async fn set_away(&self, away: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_away(away).await }).await?)
    }

    /// What reading, typing and links tell others.
    #[frb(sync)]
    pub fn privacy(&self) -> PrivacySettings {
        self.session.privacy().into()
    }

    /// Saves `settings`; open timelines follow them straight away.
    #[frb(sync)]
    pub fn set_privacy(&self, settings: PrivacySettings) -> anyhow::Result<()> {
        Ok(self.session.set_privacy(settings.into())?)
    }

    /// Mark a room read up to its newest message.
    pub async fn mark_read(&self, room_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.mark_read(&room_id).await }).await?)
    }

    /// Flag a room unread by hand, on every device, till it's read again.
    pub async fn mark_unread(&self, room_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.mark_unread(&room_id).await }).await?)
    }

    /// Mark every unread channel of a server read.
    pub async fn mark_server_read(&self, space_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.mark_server_read(&space_id).await }).await?)
    }

    /// Have the homeserver push to `pushkey` (a UnifiedPush endpoint)
    /// through the Matrix gateway at `gateway_url`. Pushes carry only IDs.
    pub async fn set_pusher(&self, pushkey: String, gateway_url: String, device_name: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_pusher(&pushkey, &gateway_url, &device_name).await }).await?)
    }

    /// Stop pushes to `pushkey`.
    pub async fn remove_pusher(&self, pushkey: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.remove_pusher(&pushkey).await }).await?)
    }

    /// Sets up secure backup; returns the recovery key to write down (the
    /// passphrase works too, when given).
    pub async fn enable_recovery(&self, passphrase: Option<String>) -> anyhow::Result<String> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.enable_recovery(passphrase.as_deref()).await }).await?)
    }

    /// A new recovery key (and passphrase, when given); the old ones stop
    /// working.
    pub async fn reset_recovery_key(&self, passphrase: Option<String>) -> anyhow::Result<String> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.reset_recovery_key(passphrase.as_deref()).await }).await?)
    }

    /// Starts again with a new identity, when every other session and the
    /// recovery key are lost; says how the server wants to know it's you.
    pub async fn start_identity_reset(&self) -> anyhow::Result<IdentityResetAuth> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.start_identity_reset().await }).await?.into())
    }

    /// Finishes the reset with the password, or once it's approved in the
    /// browser (waiting up to two minutes).
    pub async fn finish_identity_reset(&self, password: Option<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        on_runtime(async move { session.finish_identity_reset(password.as_deref()).await }).await?;
        Ok(())
    }

    /// Gives up on a reset waiting to know it's you.
    pub async fn cancel_identity_reset(&self) {
        let session = self.session.clone();
        on_runtime(async move { session.cancel_identity_reset().await }).await;
    }

    /// Verify this session with the recovery key or passphrase.
    pub async fn recover(&self, key: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        on_runtime(async move { session.recover(&key).await }).await?;
        Ok(())
    }

    /// Messages by room and event ID (`(room, event)` pairs), as
    /// notifications show them: `None` for one that can't be found or read.
    pub async fn describe_messages(&self, ids: Vec<MessageRef>) -> Vec<Option<MessageNotification>> {
        let session = self.session.clone();
        let ids: Vec<(String, String)> = ids.into_iter().map(|r| (r.room_id, r.event_id)).collect();
        let found = on_runtime(async move { session.describe_messages(&ids).await }).await;
        found.into_iter().map(|m| m.map(Into::into)).collect()
    }

    /// The mentions inbox, newest first.
    pub async fn mentions(&self) -> anyhow::Result<Vec<Mention>> {
        let session = self.session.clone();
        let mentions = on_runtime(async move { session.mentions().await }).await?;
        Ok(mentions.into_iter().map(Into::into).collect())
    }

    /// Fetch older mentions from the server; false once there are no more.
    pub async fn older_mentions(&self) -> anyhow::Result<bool> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.older_mentions().await }).await?)
    }

    /// Take a mention out of the inbox.
    pub async fn dismiss_mention(&self, event_id: String) {
        let session = self.session.clone();
        on_runtime(async move { session.dismiss_mention(&event_id).await }).await;
    }

    /// Take every mention in `room_ids` out of the inbox, or all of them when empty.
    pub async fn dismiss_mentions(&self, room_ids: Vec<String>) {
        let session = self.session.clone();
        on_runtime(async move { session.dismiss_mentions(&room_ids).await }).await;
    }

    /// Every unread channel and DM that isn't muted, with its unread
    /// messages oldest first; the most important first, as Catch up
    /// shows them.
    pub async fn unreads(&self) -> Vec<UnreadRoom> {
        let session = self.session.clone();
        let rooms = on_runtime(async move { session.unreads().await }).await;
        rooms.into_iter().map(Into::into).collect()
    }

    /// Mark these rooms read up to their newest messages.
    pub async fn mark_rooms_read(&self, room_ids: Vec<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.mark_rooms_read(&room_ids).await }).await?)
    }

    /// The account's sessions, this one first.
    pub async fn devices(&self) -> anyhow::Result<Vec<DeviceInfo>> {
        let session = self.session.clone();
        let devices = on_runtime(async move { session.devices().await }).await?;
        Ok(devices.into_iter().map(Into::into).collect())
    }

    /// Says which app and system this session is, for the account's
    /// sessions lists (ours and Element's).
    pub async fn announce_client(&self, version: String, os: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.announce_client(&version, &os).await }).await?)
    }

    /// Turns a session's notifications on or off, ours or another's.
    pub async fn set_device_notifications(&self, device_id: String, enabled: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_device_notifications(&device_id, enabled).await }).await?)
    }

    pub async fn rename_device(&self, device_id: String, name: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.rename_device(&device_id, &name).await }).await?)
    }

    /// Signs sessions out. Without a password this may come back asking for
    /// one, or with the account page to finish on.
    pub async fn sign_out_devices(&self, device_ids: Vec<String>, password: Option<String>) -> anyhow::Result<SignOut> {
        let session = self.session.clone();
        let result = on_runtime(async move { session.sign_out_devices(&device_ids, password.as_deref()).await }).await?;
        Ok(result.into())
    }

    /// Deletes the account for good: signed out everywhere and out of every
    /// room. `erase` also asks the homeserver to keep its messages from
    /// anyone who hadn't seen them. As with signing out, this may come back
    /// asking for the password, or with the account page to finish on.
    pub async fn delete_account(&self, password: Option<String>, erase: bool) -> anyhow::Result<SignOut> {
        let session = self.session.clone();
        let result = on_runtime(async move { session.delete_account(password.as_deref(), erase).await }).await?;
        Ok(result.into())
    }

    /// The address of a page of the account's website, for accounts signed in
    /// through an authentication service; `None` for password accounts.
    pub async fn account_page(&self, page: AccountPage) -> Option<String> {
        let session = self.session.clone();
        on_runtime(async move {
            let page = match page {
                AccountPage::Account => miscord_core::devices::Page::Account,
                AccountPage::Sessions => miscord_core::devices::Page::Sessions,
            };
            session.account_page(page).await
        })
        .await
    }

    /// Your display name and avatar.
    pub async fn profile(&self) -> anyhow::Result<Profile> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.profile().await }).await?.into())
    }

    /// Our private note about someone, only ours to see.
    pub async fn note(&self, user_id: String) -> anyhow::Result<Option<String>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.note(&user_id).await }).await)
    }

    /// Keeps our private note about someone; blank removes it.
    pub async fn set_note(&self, user_id: String, text: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_note(&user_id, &text).await }).await?)
    }

    /// Our private tags on people: now, then again whenever they change on
    /// any device of ours or this one gets their key.
    pub fn watch_user_tags(&self, sink: StreamSink<UserTagsView>) {
        let session = self.session.clone();
        RUNTIME.spawn(async move {
            let (_, mut rx) = session.account_settings(miscord_core::user_tags::EVENT_TYPE).await;
            if sink.add(session.user_tags().await.into()).is_err() {
                return;
            }
            loop {
                match rx.recv().await {
                    Ok((changed, _)) if changed == miscord_core::user_tags::EVENT_TYPE => {
                        if sink.add(session.user_tags().await.into()).is_err() {
                            break;
                        }
                    }
                    Ok(_) | Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => continue,
                    Err(tokio::sync::broadcast::error::RecvError::Closed) => break,
                }
            }
        });
    }

    /// Where we scrobble (never the tokens): now, then again whenever it
    /// changes on any device of ours or this one gets the key.
    pub fn watch_scrobbling(&self, sink: StreamSink<ScrobbleView>) {
        let session = self.session.clone();
        RUNTIME.spawn(async move {
            let (_, mut rx) = session.account_settings(miscord_core::scrobble::EVENT_TYPE).await;
            if sink.add(session.scrobbling().await.into()).is_err() {
                return;
            }
            loop {
                match rx.recv().await {
                    Ok((changed, _)) if changed == miscord_core::scrobble::EVENT_TYPE => {
                        if sink.add(session.scrobbling().await.into()).is_err() {
                            break;
                        }
                    }
                    Ok(_) | Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => continue,
                    Err(tokio::sync::broadcast::error::RecvError::Closed) => break,
                }
            }
        });
    }

    /// How talking to OBS goes, for the Live mark's settings.
    #[frb(sync)]
    pub fn obs_status(&self) -> ObsStatus {
        use miscord_core::activity_obs::ObsState as S;
        match self.session.obs_state() {
            S::Off => ObsStatus::Off,
            S::NotFound => ObsStatus::NotFound,
            S::NeedsPassword => ObsStatus::NeedsPassword,
            S::WrongPassword => ObsStatus::WrongPassword,
            S::Connected { live: false } => ObsStatus::Connected,
            S::Connected { live: true } => ObsStatus::Live,
        }
    }

    /// Whether this device has OBS's WebSocket password.
    #[frb(sync)]
    pub fn has_obs_password(&self) -> bool {
        self.session.has_obs_password()
    }

    /// Keeps OBS's WebSocket password on this device alone, never in the
    /// account; empty or None forgets it.
    #[frb(sync)]
    pub fn set_obs_password(&self, password: Option<String>) -> anyhow::Result<()> {
        Ok(self.session.set_obs_password(password.as_deref())?)
    }

    /// What all our devices together say we're playing, as others see it:
    /// now, then each change. Streaming first, then the game, then music.
    #[frb(sync)]
    pub fn watch_playing(&self, sink: StreamSink<Vec<crate::api::types::PlayingNow>>) {
        let mut rx = self.session.watch_playing();
        RUNTIME.spawn(async move {
            loop {
                let now: Vec<crate::api::types::PlayingNow> = {
                    let shown = rx.borrow_and_update();
                    [&shown.live, &shown.game, &shown.music].into_iter().flatten().cloned().map(Into::into).collect()
                };
                if sink.add(now).is_err() || rx.changed().await.is_err() {
                    break;
                }
            }
        });
    }

    /// What a program on this computer says we're playing, through our API:
    /// shown as a game while no game's seen here (and games are shared);
    /// `None` takes it off.
    #[frb(sync)]
    pub fn set_told_playing(&self, name: Option<String>, details: Option<String>) {
        self.session.set_told_playing(name.map(|name| miscord_core::activity::Activity {
            kind: miscord_core::activity::Kind::Game,
            name,
            artist: None,
            album: None,
            app: None,
            details,
            since: None,
            ends: None,
            picture: None,
            link: None,
            join: None,
        }));
    }

    /// The other chat apps the homeserver bridges in, by name (`whatsapp`).
    pub async fn chat_bridges(&self) -> Vec<String> {
        let session = self.session.clone();
        on_runtime(async move { session.chat_bridges().await }).await.into_iter().map(|b| b.id).collect()
    }

    /// A bridged app, and our accounts on it.
    pub async fn chat_bridge(&self, bridge: String) -> anyhow::Result<ChatBridge> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.chat_bridge(&bridge).await }).await?.into())
    }

    /// Starts signing in to a bridged app the way `flow` does; `again` is
    /// a login of ours to sign back in, rather than adding another.
    pub async fn start_bridge_login(
        &self,
        bridge: String,
        flow: String,
        again: Option<String>,
    ) -> anyhow::Result<BridgeLoginStep> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.start_bridge_login(&bridge, &flow, again.as_deref()).await }).await?.into())
    }

    /// How many chats a bridged app brought in that we're still in.
    pub async fn bridge_chat_count(&self, bridge: String) -> anyhow::Result<u32> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.bridge_chats(&bridge).await }).await? as u32)
    }

    /// Leaves every chat a bridged app brought in, its spaces too: how many
    /// were left.
    pub async fn leave_bridge_chats(&self, bridge: String) -> anyhow::Result<u32> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.leave_bridge_chats(&bridge).await }).await?)
    }

    /// A chat app's own settings.
    pub async fn chat_app_settings(&self, app: String) -> ChatAppSettings {
        let session = self.session.clone();
        let s = on_runtime(async move {
            let s = session.chat_app_settings(&app).await;
            (s.in_dms(&app), s)
        })
        .await;
        ChatAppSettings::from(s)
    }

    /// Changes a chat app's own settings.
    pub async fn set_chat_app_settings(&self, app: String, settings: ChatAppSettings) -> anyhow::Result<()> {
        let session = self.session.clone();
        let settings = miscord_core::chat_apps::AppSettings {
            spaces: Vec::new(),
            chosen_dms: Some(settings.in_dms.into()),
            picked: settings.picked,
            rail: settings.rail,
            read_receipts: settings.read_receipts,
            typing: settings.typing,
        };
        Ok(on_runtime(async move { session.set_chat_app_settings(&app, settings).await }).await?)
    }

    /// Shows a chat app's chat in Direct Messages, or keeps it out.
    pub async fn show_app_chat_in_dms(&self, room_id: String, shown: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.show_app_chat_in_dms(&room_id, shown).await }).await?)
    }

    /// Answers a sign-in step that asked for something, by field ID.
    pub async fn answer_bridge_login(
        &self,
        bridge: String,
        process: String,
        step_id: String,
        values: HashMap<String, String>,
    ) -> anyhow::Result<BridgeLoginStep> {
        let session = self.session.clone();
        let step = bridge_step(process, step_id);
        let values = values.into_iter().collect();
        Ok(on_runtime(async move { session.answer_bridge_login(&bridge, &step, values).await }).await?.into())
    }

    /// Answers a sign-in step done on a web page (a token, a cookie), by
    /// field ID.
    pub async fn answer_bridge_cookies(
        &self,
        bridge: String,
        process: String,
        step_id: String,
        values: HashMap<String, String>,
    ) -> anyhow::Result<BridgeLoginStep> {
        let session = self.session.clone();
        let step = bridge_step(process, step_id);
        let values = values.into_iter().collect();
        Ok(on_runtime(async move { session.answer_bridge_cookies(&bridge, &step, values).await }).await?.into())
    }

    /// Waits on a sign-in step that showed something (a code to scan), for
    /// the next.
    pub async fn wait_bridge_login(
        &self,
        bridge: String,
        process: String,
        step_id: String,
    ) -> anyhow::Result<BridgeLoginStep> {
        let session = self.session.clone();
        let step = bridge_step(process, step_id);
        Ok(on_runtime(async move { session.wait_bridge_login(&bridge, &step).await }).await?.into())
    }

    /// Gives up signing in to a bridged app.
    pub async fn cancel_bridge_login(&self, bridge: String, process: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.cancel_bridge_login(&bridge, &process).await }).await?)
    }

    /// Signs an account of ours out of a bridged app: its chats stop coming.
    pub async fn log_out_of_bridge(&self, bridge: String, login: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.log_out_of_bridge(&bridge, &login).await }).await?)
    }

    /// A message box's draft from our other devices (`key` the room's ID,
    /// or `room/thread/root` for a thread's); none when there's none or
    /// this device hasn't the key to read them yet.
    pub async fn synced_draft(&self, key: String) -> Option<SyncedDraft> {
        let session = self.session.clone();
        on_runtime(async move { session.synced_draft(&key).await }).await.map(Into::into)
    }

    /// Where we were reading in a room (`key` as the app keeps it), on
    /// whichever of our devices was last; none when it isn't known.
    pub async fn synced_reading(&self, key: String) -> Option<SyncedReading> {
        let session = self.session.clone();
        on_runtime(async move { session.synced_reading(&key).await }).await.map(Into::into)
    }

    /// Keeps where we were reading in a room for our other devices.
    pub async fn sync_reading(&self, key: String, reading: SyncedReading) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.sync_reading(&key, reading.into()).await }).await?)
    }

    /// Keeps a message box's draft for our other devices; empty text when
    /// it's been sent or cleared.
    pub async fn sync_draft(&self, key: String, draft: SyncedDraft) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.sync_draft(&key, draft.into()).await }).await?)
    }

    /// Where we scrobble, as it is now.
    pub async fn scrobbling(&self) -> anyhow::Result<ScrobbleView> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.scrobbling().await }).await.into())
    }

    /// Scrobbles to ListenBrainz with `token` (or to a server at `url`
    /// speaking its API), once the server says it's good; the account's
    /// name.
    pub async fn connect_listenbrainz(&self, token: String, url: Option<String>) -> anyhow::Result<String> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.connect_listenbrainz(&token, url.as_deref()).await }).await?)
    }

    /// Stops scrobbling to ListenBrainz, forgetting its token.
    pub async fn disconnect_listenbrainz(&self) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.disconnect_listenbrainz().await }).await?)
    }

    /// Begins letting Miscord into Last.fm (or a server at `url` speaking
    /// its API) with the API `key` and `secret` made there: the page to
    /// open, where it's approved.
    pub async fn begin_lastfm(&self, key: String, secret: String, url: Option<String>) -> anyhow::Result<String> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.begin_lastfm(&key, &secret, url.as_deref()).await }).await?)
    }

    /// Who approved Miscord on Last.fm, once they have; none until then.
    pub async fn finish_lastfm(&self) -> anyhow::Result<Option<String>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.finish_lastfm().await }).await?)
    }

    /// Stops scrobbling to Last.fm, forgetting its session.
    pub async fn disconnect_lastfm(&self) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.disconnect_lastfm().await }).await?)
    }

    /// Whether what our scrobbling services say we're playing is shown,
    /// while nothing plays here.
    pub async fn set_scrobble_show_heard(&self, on: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_scrobble_show_heard(on).await }).await?)
    }

    /// Leaves `players` (by name) to scrobble on their own.
    pub async fn set_scrobble_skip_players(&self, players: Vec<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_scrobble_skip_players(players).await }).await?)
    }

    /// Puts `tags` on someone, replacing theirs; none takes them all off.
    pub async fn set_user_tags(&self, user_id: String, tags: Vec<UserTag>) -> anyhow::Result<()> {
        let session = self.session.clone();
        let tags = tags.into_iter().map(Into::into).collect();
        Ok(on_runtime(async move { session.set_user_tags(&user_id, tags).await }).await?)
    }

    /// The emoji we use most, each with how often, the last used first;
    /// shared with Element in our account data.
    pub async fn recent_emoji(&self) -> anyhow::Result<Vec<RecentEmoji>> {
        let session = self.session.clone();
        let list = on_runtime(async move { session.recent_emoji().await }).await;
        Ok(list.into_iter().map(RecentEmoji::from).collect())
    }

    /// Counts a use of an emoji, or a custom emoji's `mxc://` URI, and
    /// returns the list as it now stands.
    pub async fn use_emoji(&self, emoji: String) -> anyhow::Result<Vec<RecentEmoji>> {
        let session = self.session.clone();
        let list = on_runtime(async move { session.use_emoji(&emoji).await }).await?;
        Ok(list.into_iter().map(RecentEmoji::from).collect())
    }

    /// Someone's profile card, fetched from their server.
    pub async fn user_card(&self, user_id: String) -> anyhow::Result<UserCard> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.user_card(&user_id).await }).await?.into())
    }

    /// The profile cards kept on disk from before, with when each was
    /// fetched; shown at once while they're asked for again.
    pub async fn kept_user_cards(&self) -> Vec<KeptCard> {
        let session = self.session.clone();
        on_runtime(async move { session.kept_user_cards().await })
            .await
            .into_iter()
            .map(|(card, fetched_ms)| KeptCard { card: card.into(), fetched_ms })
            .collect()
    }

    /// The people whose name or avatar sync shows has changed, by user id.
    #[frb(sync)]
    pub fn watch_profile_changes(&self, sink: StreamSink<String>) {
        let mut rx = self.session.profile_changes();
        RUNTIME.spawn(async move {
            loop {
                match rx.recv().await {
                    Ok(user_id) => {
                        if sink.add(user_id).is_err() {
                            break;
                        }
                    }
                    Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => continue,
                    Err(tokio::sync::broadcast::error::RecvError::Closed) => break,
                }
            }
        });
    }

    /// Whether the server lets us set pronouns, bio, banner and status.
    pub async fn can_edit_profile_extras(&self) -> bool {
        let session = self.session.clone();
        on_runtime(async move { session.can_edit_profile_extras().await }).await
    }

    pub async fn edit_profile(&self, edit: ProfileEdit) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.edit_profile(edit.into()).await }).await?)
    }

    /// Upload a new avatar or banner, or remove it when `data` is `None`.
    pub async fn set_profile_image(
        &self,
        which: ProfileImage,
        data: Option<Vec<u8>>,
        filename: String,
    ) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_profile_image(which.into(), data.map(|d| (d, filename))).await })
            .await?)
    }

    /// Image bytes for an `mxc://` URI (an avatar or server icon), scaled
    /// by the server to about `size` pixels square. Cached locally. With
    /// `animated`, an animated picture's thumbnail moves too.
    pub async fn thumbnail(&self, mxc: String, size: u32, animated: bool) -> anyhow::Result<Vec<u8>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.thumbnail(&mxc, size, animated).await }).await?)
    }

    /// A message attachment from its `source_json`, decrypted if needed.
    /// `max_size` asks for a thumbnail instead of the whole file.
    pub async fn attachment(&self, source_json: String, max_size: Option<u32>) -> anyhow::Result<Vec<u8>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.attachment(&source_json, max_size).await }).await?)
    }

    /// Where a player can stream an unencrypted attachment from, so a big
    /// video starts at once; none for encrypted ones.
    pub async fn stream_attachment(&self, source_json: String) -> anyhow::Result<Option<StreamSource>> {
        let session = self.session.clone();
        let found = on_runtime(async move { session.stream_attachment(&source_json).await }).await?;
        Ok(found.map(|(url, authorization)| StreamSource { url, authorization }))
    }

    /// Downloads a whole attachment, decrypted, to `path`, reporting how far
    /// it's got; the stream ends once it's written, or with the error.
    #[frb(sync)]
    pub fn download_attachment(&self, source_json: String, path: String, sink: StreamSink<DownloadProgress>) {
        let session = self.session.clone();
        RUNTIME.spawn(async move {
            let report = |received, total| {
                let _ = sink.add(DownloadProgress { received, total, done: false });
            };
            match session.download_attachment(&source_json, Path::new(&path), report).await {
                Ok(()) => {
                    let _ = sink.add(DownloadProgress { received: 0, total: None, done: true });
                }
                Err(e) => {
                    let _ = sink.add_error(anyhow::anyhow!(e));
                }
            }
        });
    }

    /// Whether the voice message transcript model is on this device.
    #[frb(sync)]
    pub fn have_transcript_model(&self) -> bool {
        self.session.have_transcript_model()
    }

    /// The transcript model's size, to say before fetching it.
    #[frb(sync)]
    pub fn transcript_model_bytes(&self) -> u64 {
        miscord_core::transcripts::MODEL_BYTES
    }

    /// Fetches the transcript model, its progress as a download's; `done`
    /// once it's here and checked.
    pub fn fetch_transcript_model(&self, sink: StreamSink<DownloadProgress>) {
        let session = self.session.clone();
        RUNTIME.spawn(async move {
            let report = |received, total| {
                let _ = sink.add(DownloadProgress { received, total: Some(total), done: false });
            };
            match session.fetch_transcript_model(report).await {
                Ok(()) => {
                    let _ = sink.add(DownloadProgress { received: 0, total: None, done: true });
                }
                Err(e) => {
                    let _ = sink.add_error(anyhow::anyhow!(e));
                }
            }
        });
    }

    /// Deletes the transcript model from this device.
    pub fn forget_transcript_model(&self) -> anyhow::Result<()> {
        Ok(self.session.forget_transcript_model()?)
    }

    /// The transcript kept for a voice message, if one was made here.
    pub async fn voice_transcript(&self, source_json: String) -> anyhow::Result<Option<Transcript>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.voice_transcript(&source_json).await }).await?.map(Transcript::from))
    }

    /// What a voice message says, made on this device (the model must be
    /// here) and kept.
    pub async fn transcribe_voice(&self, source_json: String) -> anyhow::Result<Transcript> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.transcribe_voice(&source_json).await }).await?.into())
    }

    /// Downloads a whole attachment, decrypted, to `path`. Parent folders
    /// are created; an existing file is replaced.
    pub async fn save_attachment(&self, source_json: String, path: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.save_attachment(&source_json, std::path::Path::new(&path)).await }).await?)
    }

    /// OpenGraph data for an `http(s)` URL, fetched by the homeserver.
    /// `None` when there's nothing to show or for other kinds of link.
    /// The card for a link to code (an issue, pull request, commit or lines
    /// of a file on GitHub, GitLab or Codeberg); none for other links. The
    /// forge is asked straight from this device.
    pub async fn code_card(&self, url: String) -> Option<crate::api::types::CodeCard> {
        let session = self.session.clone();
        on_runtime(async move { session.code_card(&url).await }).await.map(Into::into)
    }

    /// The card for a link to a post: Bluesky, the fediverse, PeerTube,
    /// Streamable, and Reddit and Imgur with the user's key in `keys`.
    pub async fn post_card(
        &self,
        url: String,
        keys: crate::api::types::SiteKeys,
    ) -> Option<crate::api::types::PostCard> {
        let session = self.session.clone();
        let keys = keys.into();
        on_runtime(async move { session.post_card(&url, &keys).await }).await.map(Into::into)
    }

    pub async fn link_preview(&self, url: String) -> anyhow::Result<Option<LinkPreview>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.link_preview(&url).await }).await?.map(Into::into))
    }

    /// Our name colour in one server alone, over our profile's; `None` goes
    /// back to the profile's.
    pub async fn set_server_name_color(&self, space_id: String, color: Option<NameColor>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_server_name_color(&space_id, color.map(Into::into)).await }).await?)
    }

    /// The name colour we picked for a server, if any.
    pub async fn server_name_color(&self, space_id: String) -> anyhow::Result<Option<NameColor>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.server_name_color(&space_id).await }).await?.map(Into::into))
    }

    /// How we look in one server: a nickname, avatar, bio and banner of its
    /// own over our profile's. Pictures are `mxc://` URIs from
    /// [`Self::upload_picture`]; an empty profile goes back to our own.
    pub async fn set_server_profile(&self, space_id: String, profile: ServerProfile) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_server_profile(&space_id, profile.into()).await }).await?)
    }

    /// The profile we set for a server; all unset when we haven't.
    pub async fn server_profile(&self, space_id: String) -> anyhow::Result<ServerProfile> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.server_profile(&space_id).await }).await.into())
    }

    /// Uploads image bytes, giving their `mxc://` URI.
    pub async fn upload_picture(&self, data: Vec<u8>, filename: String) -> anyhow::Result<String> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.upload_picture(data, &filename).await }).await?)
    }

    /// When they joined the server, in milliseconds since the epoch; none
    /// when it can't be told.
    pub async fn member_since(&self, server_id: String, user_id: String) -> anyhow::Result<Option<u64>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.member_since(&server_id, &user_id).await }).await?)
    }

    /// Who `user_id`, someone brought over from Discord, is in the server
    /// now that they've moved; none for anyone else, or before they have.
    pub async fn discord_now_known_as(&self, server_id: String, user_id: String) -> anyhow::Result<Option<String>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.discord_now_known_as(&server_id, &user_id).await }).await?)
    }

    /// Whether members of the server may show what they're playing there,
    /// when theirs is shown server by server.
    pub async fn activity_allowed(&self, server_id: String) -> anyhow::Result<bool> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.activity_allowed(&server_id).await }).await?)
    }

    /// Whether we may show what we're playing in the server.
    pub async fn may_show_activity_in(&self, server_id: String) -> anyhow::Result<bool> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.may_show_activity_in(&server_id).await }).await?)
    }

    /// Lets the server's members show what they're playing there, or takes
    /// that back (for admins).
    pub async fn allow_activity(&self, server_id: String, on: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.allow_activity(&server_id, on).await }).await?)
    }

    /// Someone's profile card as a server shows it: the bio and banner they
    /// set for that server over their profile's, and what they're playing as
    /// that server's shown when they choose server by server.
    pub async fn user_card_in(&self, user_id: String, server_id: String) -> anyhow::Result<UserCard> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.user_card_in(&user_id, &server_id).await }).await?.into())
    }

    /// A room's joined members grouped by role, most senior first. Pass the
    /// room's server so its named roles are used.
    pub async fn members(&self, room_id: String, server_id: Option<String>) -> anyhow::Result<Vec<MemberGroup>> {
        let session = self.session.clone();
        let groups = on_runtime(async move { session.member_groups(&room_id, server_id.as_deref()).await }).await?;
        Ok(groups.into_iter().map(Into::into).collect())
    }

    /// Join a server (Matrix space) by address, ID or link, plus its suggested
    /// channels. Returns its room ID.
    pub async fn join_server(&self, space: String, via: Vec<String>) -> anyhow::Result<String> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.join_server(&space, &via).await }).await?)
    }

    /// Creates a server, with Discord's starter channels when `starter` is
    /// set; `icon` is image bytes and their file name. Returns its ID once
    /// it's in the server list.
    pub async fn create_server(
        &self,
        name: String,
        icon: Option<Vec<u8>>,
        icon_name: String,
        access: ServerAccess,
        template: ServerTemplate,
    ) -> anyhow::Result<String> {
        let session = self.session.clone();
        Ok(on_runtime(async move {
            session.create_server_from(&name, icon.map(|d| (d, icon_name)), access.into(), template.into()).await
        })
        .await?)
    }

    /// A new channel in a server, inside `category` or loose at the top.
    pub async fn create_channel(
        &self,
        server_id: String,
        category: Option<String>,
        name: String,
        kind: ChannelKind,
        private: bool,
        expires: Option<u64>,
    ) -> anyhow::Result<String> {
        let session = self.session.clone();
        Ok(on_runtime(async move {
            session.create_channel_until(&server_id, category.as_deref(), &name, kind.into(), private, expires).await
        })
        .await?)
    }

    /// A new category; only people added to it see it when `private`.
    pub async fn create_category(&self, server_id: String, name: String, private: bool) -> anyhow::Result<String> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.create_category(&server_id, &name, private).await }).await?)
    }

    /// Makes a channel or category private, for people added to it and
    /// members of `roles`, or opens it to the server again; a category's
    /// channels follow it.
    pub async fn set_private(
        &self,
        server_id: String,
        room_id: String,
        private: bool,
        roles: Vec<String>,
    ) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_private(&server_id, &room_id, private, &roles).await }).await?)
    }

    /// A server's roles, most senior first, and whether we may change them.
    pub async fn server_roles(&self, server_id: String) -> anyhow::Result<ServerRoles> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.server_roles(&server_id).await }).await?.into())
    }

    /// What we may post in a room: at all, and how often.
    pub async fn posting(&self, room_id: String) -> anyhow::Result<Posting> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.posting(&room_id).await }).await?.into())
    }

    /// A server's AutoMod rules and join gate, for its settings.
    pub async fn server_automod(&self, server_id: String) -> anyhow::Result<ServerAutoMod> {
        let session = self.session.clone();
        let (config, gate) = on_runtime(async move { session.server_automod(&server_id).await }).await?;
        Ok(ServerAutoMod {
            enabled: config.enabled,
            rules: config.rules.into_iter().map(Into::into).collect(),
            alert_room: config.alert_room,
            gate_wait_minutes: gate.as_ref().map_or(0, |g| g.wait_minutes),
            gate_rules: gate.filter(|g| g.enabled).map(|g| g.rules),
        })
    }

    /// Keeps a server's AutoMod rules, and where it tells moderators.
    pub async fn set_server_automod(
        &self,
        server_id: String,
        enabled: bool,
        rules: Vec<AutoModRule>,
        alert_room: Option<String>,
    ) -> anyhow::Result<()> {
        let session = self.session.clone();
        let config = miscord_core::automod::AutoMod {
            enabled,
            rules: rules.into_iter().map(Into::into).collect(),
            alert_room,
        };
        Ok(on_runtime(async move { session.set_server_automod(&server_id, config).await }).await?)
    }

    /// Keeps a server's join gate: the rules newcomers agree to and how
    /// many minutes they wait; with no rules, it goes.
    pub async fn set_join_gate(&self, server_id: String, rules: Option<String>, wait_minutes: u32) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_join_gate(&server_id, rules.map(|r| (r, wait_minutes))).await }).await?)
    }

    /// A server's lockdown during a raid, and whether we may change it.
    pub async fn server_lockdown(&self, server_id: String) -> anyhow::Result<ServerLockdown> {
        let session = self.session.clone();
        let (lockdown, can) = on_runtime(async move { session.server_lockdown(&server_id).await }).await?;
        Ok(ServerLockdown::from_core(lockdown, can))
    }

    /// Locks a server down until `until` (ms since the epoch; none until
    /// lifted): nobody new gets in, only moderators invite, and members who
    /// joined in the last `newcomers_minutes` can't post.
    pub async fn lock_down(
        &self,
        server_id: String,
        until: Option<u64>,
        newcomers_minutes: u32,
    ) -> anyhow::Result<ServerLockdown> {
        let session = self.session.clone();
        let state = on_runtime(async move { session.lock_down(&server_id, until, newcomers_minutes).await }).await?;
        Ok(ServerLockdown::from_core(Some(state), true))
    }

    /// Lifts a server's lockdown, putting back who could join and invite.
    pub async fn lift_lockdown(&self, server_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.lift_lockdown(&server_id).await }).await?)
    }

    /// Agrees to a server's join gate.
    pub async fn agree_to_rules(&self, server_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.agree_to_rules(&server_id).await }).await?)
    }

    /// Adds a bot to the whole server: itself, its categories and channels.
    pub async fn add_bot_everywhere(&self, server_id: String, user_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.add_bot_everywhere(&server_id, &user_id).await }).await?)
    }

    /// Sets a channel's slow mode: seconds between each person's messages,
    /// 0 for none.
    pub async fn set_slow_mode(&self, room_id: String, seconds: u32) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_slow_mode(&room_id, seconds).await }).await?)
    }

    /// A channel's disappearing-messages timer, in milliseconds; none when off.
    pub async fn disappearing_timer(&self, room_id: String) -> anyhow::Result<Option<u64>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.disappearing_timer(&room_id).await }).await?)
    }

    /// Sets a channel's disappearing-messages timer: one of
    /// [`disappearing_choices`], or none for off.
    pub async fn set_disappearing_timer(&self, room_id: String, after_ms: Option<u64>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_disappearing_timer(&room_id, after_ms).await }).await?)
    }

    /// The view-once messages we've opened, on any of our devices.
    pub async fn opened_once(&self) -> Vec<String> {
        let session = self.session.clone();
        on_runtime(async move { session.opened_once().await }).await
    }

    /// Opens a view-once message: kept as opened, and its sender told.
    pub async fn open_once(&self, room_id: String, event_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.open_once(&room_id, &event_id).await }).await?)
    }

    /// Sets a voice channel's quality in kbps, 0 for the default; for a
    /// server, the most its voice channels may be set to, 0 for no limit.
    pub async fn set_call_quality(&self, room_id: String, voice_kbps: u32, stream_kbps: u32) -> anyhow::Result<()> {
        let session = self.session.clone();
        let quality = miscord_core::call_quality::Quality {
            voice_kbps,
            stream_kbps,
        };
        Ok(on_runtime(async move { session.set_call_quality(&room_id, quality).await }).await?)
    }

    /// The server `space_id` was opened: the channels we haven't joined
    /// there are asked about again, unless that was just done.
    #[frb(sync)]
    pub fn server_opened(&self, space_id: String) {
        self.session.server_opened(&space_id);
    }

    /// How a channel is listed in `parent_id`, its category or server:
    /// whether new members join it straight away, and the symbol it's shown
    /// with (a name, as `announcement`), `None` for its kind's own, and
    /// whether it's for adults.
    pub async fn set_channel_listing(
        &self,
        parent_id: String,
        channel_id: String,
        suggested: bool,
        symbol: Option<String>,
        nsfw: bool,
    ) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move {
            session.set_channel_listing(&parent_id, &channel_id, suggested, symbol.as_deref(), nsfw).await
        })
        .await?)
    }

    /// Makes a voice channel in `parent_id`, its category or server, a
    /// stage channel, or a plain voice channel again.
    pub async fn set_channel_stage(&self, parent_id: String, channel_id: String, stage: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_channel_stage(&parent_id, &channel_id, stage).await }).await?)
    }

    /// Whether `user_id` is in any server we're in, as far as this device
    /// knows.
    pub async fn shares_server(&self, user_id: String) -> anyhow::Result<bool> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.shares_server(&user_id).await }).await?)
    }

    /// A channel's permission overrides for roles, and whether we may change
    /// them.
    pub async fn channel_overrides(&self, channel_id: String) -> anyhow::Result<ChannelOverrides> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.channel_overrides(&channel_id).await }).await?.into())
    }

    /// Sets a channel's permission overrides, written into its power levels.
    /// Returns where a role gets a permission anyway, or lacks one.
    pub async fn set_channel_overrides(
        &self,
        server_id: String,
        channel_id: String,
        overrides: Vec<ChannelOverride>,
    ) -> anyhow::Result<Vec<OverrideWarning>> {
        let session = self.session.clone();
        let overrides = miscord_core::model::roles::ChannelOverrides {
            overrides: overrides.into_iter().map(Into::into).collect(),
        };
        let warnings =
            on_runtime(async move { session.set_channel_overrides(&server_id, &channel_id, &overrides).await }).await?;
        Ok(OverrideWarning::from_warnings(warnings))
    }

    /// Links a role to a kind of Connection, or unlinks it with `None`.
    pub async fn set_role_linked(&self, server_id: String, role_id: String, linked: Option<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_role_linked(&server_id, &role_id, linked.as_deref()).await }).await?)
    }

    /// Lets members pick a role for themselves, or stops it.
    pub async fn set_role_pickable(&self, server_id: String, role_id: String, pickable: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_role_pickable(&server_id, &role_id, pickable).await }).await?)
    }

    /// The roles members of a server may pick for themselves, most senior
    /// first, and whether we have.
    pub async fn pickable_roles(&self, server_id: String) -> anyhow::Result<Vec<crate::api::types::PickableRole>> {
        let session = self.session.clone();
        let roles = on_runtime(async move { session.pickable_roles(&server_id).await }).await?;
        Ok(roles
            .into_iter()
            .map(|(r, picked)| crate::api::types::PickableRole { id: r.id, name: r.name, color: r.color, picked })
            .collect())
    }

    /// Picks a role for ourselves, or drops it.
    pub async fn pick_role(&self, server_id: String, role_id: String, pick: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.pick_role(&server_id, &role_id, pick).await }).await?)
    }

    /// Gives pickable roles to whoever picked them and takes them from
    /// whoever dropped them, in the servers whose roles we may change; how
    /// many were given or taken.
    pub async fn apply_picked_roles(&self) -> anyhow::Result<u32> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.apply_picked_roles().await }).await?)
    }

    /// Gives and takes linked roles in the servers whose roles we may change,
    /// asking the members' sites; how many were given or taken.
    pub async fn apply_linked_roles(&self) -> anyhow::Result<u32> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.apply_linked_roles().await }).await?)
    }

    /// Lets anyone `@mention` a role, or only those who may mention everyone.
    pub async fn set_role_mentionable(&self, server_id: String, role_id: String, mentionable: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_role_mentionable(&server_id, &role_id, mentionable).await }).await?)
    }

    /// Creates a role (no `role_id`) at the bottom, or changes one. Returns its ID.
    pub async fn save_role(
        &self,
        server_id: String,
        role_id: Option<String>,
        name: String,
        color: Option<String>,
        permissions: Vec<Permission>,
    ) -> anyhow::Result<String> {
        let session = self.session.clone();
        let flags = to_flags(&permissions);
        let manage_events = permissions.contains(&Permission::ManageEvents);
        Ok(on_runtime(async move {
            session.save_role(&server_id, role_id.as_deref(), &name, color.as_deref(), flags, manage_events).await
        })
        .await?)
    }

    pub async fn delete_role(&self, server_id: String, role_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.delete_role(&server_id, &role_id).await }).await?)
    }

    /// Puts a server's roles in order, most senior first.
    pub async fn reorder_roles(&self, server_id: String, senior_first: Vec<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.reorder_roles(&server_id, &senior_first).await }).await?)
    }

    /// Gives people a role, or takes it away.
    pub async fn set_role_members(
        &self,
        server_id: String,
        role_id: String,
        user_ids: Vec<String>,
        has: bool,
    ) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_role_members(&server_id, &role_id, &user_ids, has).await }).await?)
    }

    /// Adds people to a private channel or category.
    pub async fn add_members(&self, room_id: String, user_ids: Vec<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.add_members(&room_id, &user_ids).await }).await?)
    }

    /// Drags a server in the server list to just before `before`, or last;
    /// kept in the account, so every device agrees.
    pub async fn move_server(&self, server_id: String, before: Option<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.move_server(&server_id, before.as_deref()).await }).await?)
    }

    /// Drags a channel or category within its server: into `category` (the
    /// server itself when `None`), just before `before`, or last.
    pub async fn arrange(
        &self,
        server_id: String,
        item_id: String,
        category: Option<String>,
        before: Option<String>,
    ) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move {
            session.arrange(&server_id, &item_id, category.as_deref(), before.as_deref()).await
        })
        .await?)
    }

    /// Takes a channel out of its server for everyone, and leaves it.
    /// `parent` is its category, or the server.
    pub async fn delete_channel(&self, parent: String, channel_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.delete_channel(&parent, &channel_id).await }).await?)
    }

    /// Deletes a category; its channels move to the top of the server.
    pub async fn delete_category(&self, server_id: String, category_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.delete_category(&server_id, &category_id).await }).await?)
    }

    /// Leaves a server and all its channels.
    pub async fn leave_server(&self, server_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.leave_server(&server_id).await }).await?)
    }

    pub async fn invite_to_server(&self, server_id: String, user_ids: Vec<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.invite_to_server(&server_id, &user_ids).await }).await?)
    }

    /// Invites people to a server's channel, and to the server when they
    /// aren't in it; accepting either brings them into both.
    pub async fn invite_to_channel(
        &self,
        server_id: String,
        room_id: String,
        user_ids: Vec<String>,
    ) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.invite_to_channel(&server_id, &room_id, &user_ids).await }).await?)
    }

    /// What a server's or channel's settings page shows.
    pub async fn room_settings(&self, room_id: String) -> anyhow::Result<RoomSettings> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.room_settings(&room_id).await }).await?.into())
    }

    /// Who's asking to join a server.
    pub async fn join_requests(&self, server_id: String) -> anyhow::Result<Vec<JoinRequest>> {
        let session = self.session.clone();
        let requests = on_runtime(async move { session.join_requests(&server_id).await }).await?;
        Ok(requests.into_iter().map(Into::into).collect())
    }

    /// Lets someone who asked to join a server in, or turns them away.
    pub async fn answer_join_request(&self, server_id: String, user_id: String, accept: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.answer_join_request(&server_id, &user_id, accept).await }).await?)
    }

    /// Takes someone out of a server and its channels; they can come back
    /// if invited.
    pub async fn kick_member(&self, server_id: String, user_id: String, reason: Option<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.kick_member(&server_id, &user_id, reason.as_deref()).await }).await?)
    }

    /// Times someone out of a server for `minutes`: they can read but not
    /// post, react or join a call. 0 lifts it.
    pub async fn timeout_member(
        &self,
        server_id: String,
        user_id: String,
        minutes: u32,
        reason: Option<String>,
    ) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.timeout_member(&server_id, &user_id, minutes, reason.as_deref()).await })
            .await?)
    }

    /// Bans someone from a server and its channels.
    pub async fn ban_member(&self, server_id: String, user_id: String, reason: Option<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.ban_member(&server_id, &user_id, reason.as_deref()).await }).await?)
    }

    /// Lifts someone's ban from a server and its channels.
    pub async fn unban_member(&self, server_id: String, user_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.unban_member(&server_id, &user_id).await }).await?)
    }

    /// Who's banned from a server.
    /// Deletes what someone sent to a server's channels in the last
    /// `hours`. Returns how many messages went.
    pub async fn purge_member_messages(
        &self,
        server_id: String,
        user_id: String,
        hours: u32,
        reason: Option<String>,
    ) -> anyhow::Result<u32> {
        let session = self.session.clone();
        Ok(on_runtime(async move {
            session.purge_member_messages(&server_id, &user_id, hours, reason.as_deref()).await
        })
        .await?)
    }

    /// A server's audit log, newest first: kicks, bans, moderators' deletions
    /// and changes to roles, pins, channels and settings.
    pub async fn audit_log(&self, server_id: String) -> anyhow::Result<Vec<AuditEntry>> {
        let session = self.session.clone();
        let log = on_runtime(async move { session.audit_log(&server_id).await }).await?;
        Ok(log.into_iter().map(Into::into).collect())
    }

    pub async fn bans(&self, server_id: String) -> anyhow::Result<Vec<Ban>> {
        let session = self.session.clone();
        let bans = on_runtime(async move { session.bans(&server_id).await }).await?;
        Ok(bans.into_iter().map(Into::into).collect())
    }

    /// The bots our homeserver offers, each with the channels of the
    /// server it's in or invited to; none when it offers none.
    pub async fn server_bots(&self, server_id: String) -> anyhow::Result<Vec<ServerBot>> {
        let session = self.session.clone();
        let bots = on_runtime(async move { session.server_bots(&server_id).await }).await?;
        Ok(bots.into_iter().map(Into::into).collect())
    }

    /// A channel's webhooks and feeds; `None` when our homeserver has no
    /// hookshot to keep them.
    pub async fn channel_hooks(&self, room_id: String) -> anyhow::Result<Option<Vec<Hook>>> {
        let session = self.session.clone();
        let hooks = on_runtime(async move { session.channel_hooks(&room_id).await }).await?;
        Ok(hooks.map(|h| h.into_iter().map(Into::into).collect()))
    }

    /// Makes a webhook in a channel of a server (hookshot added there
    /// first if it isn't); its secret URL comes with it.
    pub async fn create_webhook(&self, server_id: String, room_id: String, name: String) -> anyhow::Result<Hook> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.create_webhook(&server_id, &room_id, &name).await }).await?.into())
    }

    /// Has a channel of a server follow an RSS or Atom feed.
    pub async fn create_feed(&self, server_id: String, room_id: String, url: String, label: String) -> anyhow::Result<Hook> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.create_feed(&server_id, &room_id, &url, &label).await }).await?.into())
    }

    /// Renames a channel's webhook, or relabels its feed.
    pub async fn rename_hook(&self, room_id: String, hook: Hook, name: String) -> anyhow::Result<Hook> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.rename_hook(&room_id, &hook.into(), &name).await }).await?.into())
    }

    /// Removes a channel's webhook (its URL stops working) or feed.
    pub async fn remove_hook(&self, room_id: String, id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.remove_hook(&room_id, &id).await }).await?)
    }

    /// Adds an offered bot to channels of a server: raised to the level it
    /// needs there, and invited.
    pub async fn add_bot(&self, server_id: String, user_id: String, channels: Vec<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.add_bot(&server_id, &user_id, &channels).await }).await?)
    }

    /// Takes a bot out of channels of a server, and back down there.
    pub async fn remove_bot(&self, server_id: String, user_id: String, channels: Vec<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.remove_bot(&server_id, &user_id, &channels).await }).await?)
    }

    /// Gives a room or server an address on our homeserver (the name before
    /// the `:`), or with `None` takes it away; the new address, if any.
    pub async fn set_address(&self, room_id: String, name: Option<String>) -> anyhow::Result<Option<String>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_address(&room_id, name.as_deref()).await }).await?)
    }

    /// Turns link previews on or off for everyone in a room.
    pub async fn set_room_link_previews(&self, room_id: String, enabled: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_room_link_previews(&room_id, enabled).await }).await?)
    }

    /// The user's own choice of link previews in a room.
    pub async fn own_link_previews(&self, room_id: String) -> anyhow::Result<OwnLinkPreviews> {
        let session = self.session.clone();
        let (choice, default_on) = on_runtime(async move { session.own_link_previews(&room_id).await }).await?;
        Ok(OwnLinkPreviews { choice, default_on })
    }

    /// Link previews on or off in a room just for this user, or none to go
    /// by their settings and the room's.
    pub async fn set_own_link_previews(&self, room_id: String, enabled: Option<bool>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_own_link_previews(&room_id, enabled).await }).await?)
    }

    /// A channel's or DM's backgrounds: our own, and the server's.
    pub async fn channel_backgrounds(&self, room_id: String) -> anyhow::Result<ChannelBackgrounds> {
        let session = self.session.clone();
        let (own, server) = on_runtime(async move { session.channel_backgrounds(&room_id).await }).await?;
        let shown = |b: miscord_core::backgrounds::Background| ChannelBackground { url: b.url, tone_json: b.tone.to_string() };
        Ok(ChannelBackgrounds { own: own.map(shown), server: server.map(shown) })
    }

    /// Sets a channel's background for everyone (needs the power to change
    /// its settings), or our own; no `url` clears it. `tone_json` is the
    /// toning, applied as it's shown.
    pub async fn set_channel_background(
        &self,
        room_id: String,
        everyone: bool,
        url: Option<String>,
        tone_json: String,
    ) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_channel_background(&room_id, everyone, url, &tone_json).await }).await?)
    }

    /// A channel's topic, or a server's description; empty clears it.
    pub async fn set_topic(&self, room_id: String, topic: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_topic(&room_id, &topic).await }).await?)
    }

    /// A server's or channel's icon from picture bytes, or none to remove it.
    pub async fn set_room_icon(&self, room_id: String, data: Option<Vec<u8>>, filename: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_room_icon(&room_id, data.map(|d| (d, filename))).await }).await?)
    }

    /// A server's banner from picture bytes, or none to remove it.
    pub async fn set_server_banner(
        &self,
        server_id: String,
        data: Option<Vec<u8>>,
        filename: String,
    ) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_server_banner(&server_id, data.map(|d| (d, filename))).await }).await?)
    }

    /// A server's accent colour as `#rrggbb`, or none for the app's own.
    pub async fn set_server_accent(&self, server_id: String, color: Option<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_server_accent(&server_id, color.as_deref()).await }).await?)
    }

    /// The channel a server's newcomers land in and are joined to, or `None`
    /// for its first.
    pub async fn set_welcome_channel(&self, server_id: String, channel_id: Option<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_welcome_channel(&server_id, channel_id.as_deref()).await }).await?)
    }

    /// The line under a server's name on its invites and guide, or none.
    pub async fn set_server_tagline(&self, server_id: String, tagline: Option<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_server_tagline(&server_id, tagline.as_deref()).await }).await?)
    }

    /// The picture behind a server's invites and guide, or none.
    pub async fn set_server_splash(
        &self,
        server_id: String,
        data: Option<Vec<u8>>,
        filename: String,
    ) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_server_splash(&server_id, data.map(|d| (d, filename))).await }).await?)
    }

    /// A server's guide for newcomers, or none.
    pub async fn set_server_guide(&self, server_id: String, guide: Option<ServerGuide>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_server_guide(&server_id, guide.map(Into::into)).await }).await?)
    }

    /// How a server looks to newcomers: ours, or one we're invited or linked
    /// to (empty unless its homeserver lets us see).
    pub async fn server_look(&self, server_id: String) -> anyhow::Result<ServerLook> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.server_look(&server_id).await }).await.into())
    }

    /// What a server's channels notify members for until they choose: all
    /// or mentions, or `None` for their account's default.
    pub async fn set_server_default_notify(&self, server_id: String, level: Option<NotifyLevel>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_server_default_notify(&server_id, level.map(Into::into)).await }).await?)
    }

    /// Deletes a server we own: everyone we outrank is taken out of it and
    /// all its channels, which are closed, and we leave.
    pub async fn delete_server(&self, server_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.delete_server(&server_id).await }).await?)
    }

    /// Makes someone an owner of a server; with `step_down`, we keep only
    /// what our roles give us.
    pub async fn hand_over_server(&self, server_id: String, user_id: String, step_down: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.hand_over_server(&server_id, &user_id, step_down).await }).await?)
    }

    /// A server's tag, or `None` to remove it.
    pub async fn set_server_tag(&self, server_id: String, tag: Option<ServerTag>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_server_tag(&server_id, tag.map(Into::into)).await }).await?)
    }

    /// The tags of the servers we're in that have one, to pick one to wear.
    pub async fn wearable_tags(&self) -> Vec<WearableTag> {
        let session = self.session.clone();
        on_runtime(async move { session.wearable_tags().await })
            .await
            .into_iter()
            .map(|(w, server_name)| WearableTag { server_id: w.server_id, server_name, tag: w.tag.into() })
            .collect()
    }

    /// A server's tag as it is now, and whether we wear it.
    pub async fn server_tag(&self, server_id: String) -> anyhow::Result<ServerTagState> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.server_tag(&server_id).await }).await?.into())
    }

    /// Wears a server's tag beside our name everywhere, or none.
    pub async fn wear_server_tag(&self, server_id: Option<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.wear_server_tag(server_id.as_deref()).await }).await?)
    }

    /// Who can join a server: invitees only, or anyone with its link.
    pub async fn set_server_access(&self, server_id: String, access: ServerAccess) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_server_access(&server_id, access.into()).await }).await?)
    }

    /// Lists a server in our homeserver's directory, for Discover, or not.
    pub async fn set_server_listed(&self, server_id: String, listed: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_server_listed(&server_id, listed).await }).await?)
    }

    /// Public servers matching `term` from `homeserver`'s directory (ours
    /// when none), from `since` of an earlier page.
    pub async fn discover(
        &self,
        homeserver: Option<String>,
        term: Option<String>,
        since: Option<String>,
    ) -> anyhow::Result<DiscoverPage> {
        let session = self.session.clone();
        let page =
            on_runtime(async move { session.discover(homeserver.as_deref(), term.as_deref(), since).await }).await?;
        Ok(page.into())
    }

    /// A link anyone can join the server with; none when it's invite-only.
    pub async fn server_invite_link(&self, server_id: String) -> anyhow::Result<Option<String>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.server_invite_link(&server_id).await }).await?)
    }

    /// The server's link, landing in one of its channels in Miscord; none
    /// when the server is invite-only.
    pub async fn channel_invite_link(&self, server_id: String, room_id: String) -> anyhow::Result<Option<String>> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.channel_invite_link(&server_id, &room_id).await }).await?)
    }

    /// Asks to join a server that takes knocks.
    pub async fn knock(&self, space: String, via: Vec<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.knock(&space, &via).await }).await?)
    }

    /// Accept an invite. A server invite also joins its suggested channels.
    pub async fn accept_invite(&self, room_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.accept_invite(&room_id).await }).await?)
    }

    /// Decline an invite; `block` also ignores whoever sent it.
    pub async fn decline_invite(&self, room_id: String, block: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.decline_invite(&room_id, block).await }).await?)
    }

    /// Report an invite to our homeserver's admins, then decline it and
    /// block whoever sent it.
    pub async fn report_invite(&self, room_id: String, reason: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.report_invite(&room_id, &reason).await }).await?)
    }

    /// Ask someone to be friends, or accept their asking. Returns the DM
    /// it's in.
    pub async fn add_friend(&self, user_id: String) -> anyhow::Result<String> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.add_friend(&user_id).await }).await?)
    }

    /// Accept a friend request that came as an invite.
    pub async fn accept_friend_invite(&self, room_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.accept_friend_invite(&room_id).await }).await?)
    }

    /// Ask a friend to let us join their game `app`, and hand their answer
    /// to our copy of it. Returns whether the game's open here already; if
    /// not, start it with `discord-<app>://`.
    pub async fn ask_to_join(&self, user_id: String, app: String) -> anyhow::Result<bool> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.ask_to_join(&user_id, &app).await }).await?)
    }

    /// Remove a friend, decline their request or cancel ours.
    pub async fn remove_friend(&self, user_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.remove_friend(&user_id).await }).await?)
    }

    /// Close a DM: it leaves the list until someone writes in it again.
    pub async fn close_dm(&self, room_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.close_dm(&room_id).await }).await?)
    }

    /// Pin a DM to the sidebar (after the others), or unpin it.
    pub async fn pin_dm(&self, room_id: String, pinned: bool) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.pin_dm(&room_id, pinned).await }).await?)
    }

    /// Whether our server makes call links.
    pub async fn can_make_call_links(&self) -> bool {
        let session = self.session.clone();
        on_runtime(async move { session.can_make_call_links().await }).await
    }

    /// Makes a link anyone can join a room's call from, in a browser and
    /// without an account, lasting `hours`: (its URL, its code to end it,
    /// when it ends in ms since the epoch).
    pub async fn create_call_link(&self, room_id: String, hours: u32) -> anyhow::Result<CallLink> {
        let session = self.session.clone();
        let link = on_runtime(async move { session.create_call_link(&room_id, hours).await }).await?;
        Ok(CallLink { url: link.url, code: link.code, expires_at: link.expires_at })
    }

    /// The call links we made for a room that are still going, here or
    /// on another of our devices, oldest first.
    pub async fn call_links(&self, room_id: String) -> anyhow::Result<Vec<CallLink>> {
        let session = self.session.clone();
        let links = on_runtime(async move { session.call_links(&room_id).await }).await?;
        Ok(links.into_iter().map(|l| CallLink { url: l.url, code: l.code, expires_at: l.expires_at }).collect())
    }

    /// Ends a call link we made for a room.
    pub async fn end_call_link(&self, room_id: String, code: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.end_call_link(&room_id, &code).await }).await?)
    }

    /// Whether our server can bring Discord servers over.
    pub async fn can_bring_over_discord(&self) -> bool {
        let session = self.session.clone();
        on_runtime(async move { session.can_bring_over_discord().await }).await
    }

    /// Where we stand with our server's Discord bridge.
    pub async fn discord_bridge_status(&self) -> anyhow::Result<DiscordBridgeStatus> {
        let session = self.session.clone();
        Ok(discord_status(on_runtime(async move { session.discord_bridge_status().await }).await?))
    }

    /// Checks a Discord bot token with Discord, without giving it to the
    /// bridge.
    pub async fn check_discord_bot(&self, token: String) -> anyhow::Result<DiscordTokenCheck> {
        let session = self.session.clone();
        let found = on_runtime(async move { session.check_discord_bot(&token).await }).await?;
        Ok(DiscordTokenCheck { bot: discord_bot(found.bot), missing: found.missing, invite_url: found.invite_url })
    }

    /// Gives our server's Discord bridge our bot.
    pub async fn sign_in_discord_bot(&self, token: String) -> anyhow::Result<DiscordBridgeStatus> {
        let session = self.session.clone();
        Ok(discord_status(on_runtime(async move { session.sign_in_discord_bot(&token).await }).await?))
    }

    /// Takes our bot back from the Discord bridge.
    pub async fn sign_out_discord_bot(&self) -> anyhow::Result<DiscordBridgeStatus> {
        let session = self.session.clone();
        Ok(discord_status(on_runtime(async move { session.sign_out_discord_bot().await }).await?))
    }

    /// Brings a Discord server over and joins it: its space's room ID.
    pub async fn bring_over_discord(&self, guild_id: String) -> anyhow::Result<String> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.bring_over_discord(&guild_id).await }).await?)
    }

    /// Gives a Discord server we brought over the relay webhooks its
    /// channels are still without, so everyone's messages reach Discord:
    /// how many are left without one.
    pub async fn set_up_discord_relays(&self, space: String) -> anyhow::Result<u32> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.set_up_discord_relays(&space).await }).await?)
    }

    /// How many of a Discord server we brought over have moved.
    pub async fn discord_moved(&self, space: String) -> anyhow::Result<DiscordMoved> {
        let session = self.session.clone();
        Ok(discord_moved(on_runtime(async move { session.discord_moved(&space).await }).await?))
    }

    /// Tells a Discord server we brought over that it's moving (with
    /// `/miscord` when Discord can reach our server).
    pub async fn announce_discord_move(&self, space: String) -> anyhow::Result<DiscordMoved> {
        let session = self.session.clone();
        Ok(discord_moved(on_runtime(async move { session.announce_discord_move(&space).await }).await?))
    }

    /// Sends everyone on Discord who hasn't moved their own link by DM:
    /// how many it's sending.
    pub async fn send_discord_links(&self, space: String) -> anyhow::Result<u32> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.send_discord_links(&space).await }).await?)
    }

    /// Makes Discord's side of a server we brought over read only (only the
    /// bot and our webhooks still post there), or opens it again.
    pub async fn set_discord_read_only(&self, space: String, on: bool) -> anyhow::Result<DiscordMoved> {
        let session = self.session.clone();
        Ok(discord_moved(on_runtime(async move { session.set_discord_read_only(&space, on).await }).await?))
    }

    /// Claims a Discord person's link (its code) for us, making their
    /// Discord self ours, and joins the server.
    pub async fn claim_discord_link(&self, code: String) -> anyhow::Result<DiscordClaimed> {
        let session = self.session.clone();
        let (space, guild) = on_runtime(async move { session.claim_discord_link(&code).await }).await?;
        Ok(DiscordClaimed { space, guild })
    }

    /// Whether our homeserver makes invite links.
    pub async fn can_make_invite_links(&self) -> bool {
        let session = self.session.clone();
        on_runtime(async move { session.can_make_invite_links().await }).await
    }

    /// Makes an invite link to `space`: up to `max_uses` uses (0: no
    /// limit), for `expires_in` seconds (0: forever). Lets the link
    /// service's bot into the server the first time.
    pub async fn create_invite_link(&self, space: String, max_uses: u32, expires_in: u32) -> anyhow::Result<InviteLink> {
        let session = self.session.clone();
        Ok(invite_link(on_runtime(async move { session.create_invite_link(&space, max_uses, expires_in).await }).await?))
    }

    /// The live invite links to `space` we may see.
    pub async fn invite_links(&self, space: String) -> anyhow::Result<InviteLinks> {
        let session = self.session.clone();
        let (links, may_manage) = on_runtime(async move { session.invite_links(&space).await }).await?;
        Ok(InviteLinks { links: links.into_iter().map(invite_link).collect(), may_manage })
    }

    /// Ends an invite link.
    pub async fn revoke_invite_link(&self, code: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.revoke_invite_link(&code).await }).await?)
    }

    /// Uses an invite link, from any server, and joins its server.
    pub async fn use_invite_link(&self, link: String) -> anyhow::Result<InviteJoined> {
        let session = self.session.clone();
        let (space, name) = on_runtime(async move { session.use_invite_link(&link).await }).await?;
        Ok(InviteJoined { space, name })
    }

    /// Whether the server takes streams from OBS into calls (going live).
    pub async fn can_go_live(&self) -> bool {
        let session = self.session.clone();
        on_runtime(async move { session.can_go_live().await }).await
    }

    /// Our stream key for going live in a room's call: the same each time
    /// until `reset`, which makes a new one and stops the old one working.
    pub async fn stream_key(&self, room_id: String, reset: bool) -> anyhow::Result<StreamKey> {
        let session = self.session.clone();
        let key = on_runtime(async move { session.stream_key(&room_id, reset).await }).await?;
        Ok(StreamKey { url: key.url, key: key.key })
    }

    /// Take our stream key for a room's call away.
    pub async fn remove_stream_key(&self, room_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.remove_stream_key(&room_id).await }).await?)
    }

    /// Bring a closed DM back to the list, on opening it.
    pub async fn reopen_dm(&self, room_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.reopen_dm(&room_id).await }).await?)
    }

    /// Leave a room, such as a group DM.
    pub async fn leave_room(&self, room_id: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.leave_room(&room_id).await }).await?)
    }

    /// Rename a room, such as a group DM; empty goes back to listing members.
    pub async fn rename_room(&self, room_id: String, name: String) -> anyhow::Result<()> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.rename_room(&room_id, &name).await }).await?)
    }

    /// The servers we share with someone, for their profile.
    pub async fn mutual_servers(&self, user_id: String) -> anyhow::Result<Vec<MutualServer>> {
        let session = self.session.clone();
        let servers = on_runtime(async move { session.mutual_servers(&user_id).await }).await?;
        Ok(servers.into_iter().map(|(space_id, name, avatar_url)| MutualServer { space_id, name, avatar_url }).collect())
    }

    /// The DM with these people, created if needed (a group DM for several).
    /// Returns its room ID.
    pub async fn start_dm(&self, user_ids: Vec<String>) -> anyhow::Result<String> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.start_dm(&user_ids).await }).await?)
    }

    /// The note to self, made the first time: a DM with nobody else in it.
    pub async fn note_to_self(&self) -> anyhow::Result<String> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.note_to_self().await }).await?)
    }

    /// People to message, from the homeserver's user directory.
    pub async fn search_users(&self, term: String) -> anyhow::Result<Vec<Profile>> {
        let session = self.session.clone();
        let found = on_runtime(async move { session.search_users(&term).await }).await?;
        Ok(found.into_iter().map(Into::into).collect())
    }

    /// What a link to a room or alias leads to, joined or not.
    /// The rooms we've asked to join and are waiting on.
    #[frb(sync)]
    pub fn knocked_rooms(&self) -> Vec<String> {
        self.session.knocked_rooms()
    }

    pub async fn linked_room(&self, room: String, via: Vec<String>) -> anyhow::Result<LinkedRoom> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.linked_room(&room, &via).await }).await?.into())
    }

    /// Whether we may notify everyone in a room with `@room`.
    pub async fn can_mention_room(&self, room_id: String) -> anyhow::Result<bool> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.can_mention_room(&room_id).await }).await?)
    }

    /// Whether we may delete other people's messages in a room.
    pub async fn can_delete_others(&self, room_id: String) -> anyhow::Result<bool> {
        let session = self.session.clone();
        Ok(on_runtime(async move { session.can_delete_others(&room_id).await }).await?)
    }

    /// Join a single room, such as an unjoined channel of a server.
    pub async fn join_room(&self, room: String, via: Vec<String>) -> anyhow::Result<()> {
        let session = self.session.clone();
        on_runtime(async move { session.join_room(&room, &via).await }).await?;
        Ok(())
    }
}

/// Password login. Save [`MiscordClient::session_json`] afterwards.
pub async fn login(
    data_dir: String,
    homeserver: String,
    username: String,
    password: String,
    store_passphrase: Option<String>,
) -> anyhow::Result<MiscordClient> {
    let dir = data_dir.clone();
    let (session, _) = on_runtime(async move {
        Session::login(Path::new(&dir), &homeserver, &username, &password, store_passphrase.as_deref()).await
    })
    .await?;
    Ok(MiscordClient::new(register(&data_dir, session)))
}

pub async fn restore(
    data_dir: String,
    session_json: String,
    store_passphrase: Option<String>,
) -> anyhow::Result<MiscordClient> {
    Ok(MiscordClient::new(shared_session(data_dir, session_json, store_passphrase).await?))
}

/// Puts the message and media caches under `dir`, the system's cache
/// folder, each account's in a folder named as its data folder. Call once
/// at startup, before restoring or signing in.
#[frb(sync)]
pub fn set_cache_dir(dir: String) {
    miscord_core::session::set_cache_dir(dir.into());
}

/// Delete local data without telling the server, for a saved session that
/// can't be opened. The next sign-in starts clean.
pub fn forget_local_data(data_dir: String) -> anyhow::Result<()> {
    SESSIONS.lock().unwrap().remove(&data_dir);
    Ok(miscord_core::session::forget_store(std::path::Path::new(&data_dir))?)
}

/// Log out on the server and delete local data. The client is unusable afterwards.
///
/// It borrows the client rather than taking it: taking it needs every other
/// reference on the app's side gone first, and its event streams can still be
/// closing as signing out starts.
pub async fn logout(client: &MiscordClient) -> anyhow::Result<()> {
    let task = client.sync_task.lock().unwrap().take();
    if let Some(task) = task {
        task.abort();
        let _ = task.await;
    }
    let session = client.session.clone();
    unregister(&session);
    on_runtime(async move { session.logout().await }).await?;
    Ok(())
}

/// Where this device's log is kept, for a tester to send; none until
/// there's one.
#[frb(sync)]
pub fn log_file_path() -> Option<String> {
    crate::logging::log_path().map(|p| p.display().to_string())
}

/// Keeps the log in `dir` from now on: phones, whose apps only know their
/// own folder once they've started, say where.
#[frb(sync)]
pub fn set_log_dir(dir: String) {
    crate::logging::use_dir(std::path::Path::new(&dir));
}

/// A line from the app's side (Flutter's debugPrint), into the same log.
#[frb(sync)]
pub fn log_app(line: String) {
    tracing::info!(target: "miscord_app", "{line}");
}

#[frb(init)]
pub fn init_app() {
    // Walking the stack for a panic's backtrace segfaults on Linux: the
    // Flutter engine exports its own unwinder's `_Unwind_GetIP`, which
    // libgcc's unwinder then calls. Without a backtrace a panic reaches
    // Dart as an error instead of taking the app down. The bridge would
    // turn them on; setting RUST_BACKTRACE yourself still wins.
    #[cfg(target_os = "linux")]
    if std::env::var_os("RUST_BACKTRACE").is_none() {
        std::env::set_var("RUST_BACKTRACE", "0");
    }
    flutter_rust_bridge::setup_default_user_utils();
    crate::logging::start();
    // Before any call, as WebRTC's set up once for all of them.
    miscord_core::calls::watch_streams_live();
    crate::problems::install();
}

/// The app's version as problem reports name it (`AppVersion.report`), kept
/// in each one the core makes from now on.
pub fn set_report_version(version: String) {
    crate::problems::set_version(version);
}

/// A step to go on from, as the bridge named it.
fn bridge_step(process: String, step_id: String) -> miscord_core::chat_bridges::Step {
    miscord_core::chat_bridges::Step {
        process,
        step_id,
        instructions: String::new(),
        ask: miscord_core::chat_bridges::Ask::Unsupported { kind: String::new() },
    }
}

/// How talking to OBS on this computer goes, for the Live mark.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ObsStatus {
    /// The Live mark isn't on.
    Off,
    /// Nothing answers: OBS isn't running, or its WebSocket server is off.
    NotFound,
    /// Its server has a password, and none is set here.
    NeedsPassword,
    /// The password here was refused.
    WrongPassword,
    /// Talking to it; not streaming.
    Connected,
    /// Streaming.
    Live,
}

/// What a voice message says, and the language it was heard in
/// (Whisper's code: `en`, `de`, …).
pub struct Transcript {
    pub text: String,
    pub language: String,
}

impl From<miscord_core::transcripts::Transcript> for Transcript {
    fn from(t: miscord_core::transcripts::Transcript) -> Self {
        Self { text: t.text, language: t.language }
    }
}

/// A linked account from what was typed (a name, a handle or its page's
/// address), as it would be kept; an error says what's wrong with it.
#[frb(sync)]
pub fn tidy_linked_account(kind: crate::api::types::LinkedAccountKind, typed: String) -> anyhow::Result<crate::api::types::LinkedAccount> {
    Ok(miscord_core::linked_accounts::tidy(kind.into(), &typed)?.into())
}

/// Asks a linked account's site, from this device, whether it says it's
/// `user_id`'s.
pub async fn check_linked_account(
    account: crate::api::types::LinkedAccount,
    user_id: String,
) -> crate::api::types::LinkCheck {
    on_runtime(async move { miscord_core::linked_accounts::check(&account.into(), &user_id).await })
        .await
        .into()
}

/// The timers a channel's disappearing messages can have, in milliseconds.
#[flutter_rust_bridge::frb(sync)]
pub fn disappearing_choices() -> Vec<u64> {
    miscord_core::disappearing::CHOICES.to_vec()
}

/// Messages that came in long after they were sent, in one place, so far.
#[derive(Debug, Clone)]
pub struct CatchingUp {
    /// The server or bridge space, by name; none for direct messages.
    pub place: Option<String>,
    pub messages: u64,
    pub chats: u64,
}
