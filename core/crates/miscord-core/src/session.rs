//! Login, session restore, and the sync loop.
//!
//! Secrets never touch disk in plain text here: [`Session::login`] hands back
//! the session as JSON for the caller to keep in the platform keychain, and
//! the caller supplies the passphrase that encrypts the local sqlite store.

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet, VecDeque};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use matrix_sdk::authentication::matrix::MatrixSession;
use matrix_sdk::authentication::oauth::OAuthSession;
use futures_util::{Stream, StreamExt};
use matrix_sdk::config::SyncSettings;
use matrix_sdk::encryption::recovery::RecoveryState;
use matrix_sdk::encryption::{BackupDownloadStrategy, EncryptionSettings, VerificationState};
use matrix_sdk::notification_settings::NotificationSettings;
use matrix_sdk::ruma::{OwnedRoomOrAliasId, OwnedServerName, OwnedUserId};
use matrix_sdk::sliding_sync::Version as SlidingSyncVersion;
use matrix_sdk::{AuthSession, Client, LoopCtrl, SessionChange, ThreadingSupport};
use matrix_sdk_ui::room_list_service::State as RoomListState;
use matrix_sdk_ui::sync_service::{State as ServiceState, SyncService};
use serde::{Deserialize, Serialize};
use tokio::sync::{OnceCell, broadcast, watch};
use tracing::{debug, info, warn};

use crate::bots::in_or_invited;

/// Starting a DM, one at a time: two at once with the same person (a double
/// tap, the friends list and a profile together) would each make a room.
static DM_STARTING: tokio::sync::Mutex<()> = tokio::sync::Mutex::const_new(());
use crate::model::members::MemberGroup;
use crate::model::spaces::{NotifyLevel, RoomSnapshot};
use crate::notifications::MessageNotification;
use crate::snapshot::{ServerList, build_list, hierarchy, invites, local_snapshots_kept};
use crate::search::Search;
use crate::timeline::{RoomTimeline, TimelineKind};
use matrix_sdk::event_cache::SearchBackfillStrategy;
use matrix_sdk::search_index::SearchIndexStoreKind;

/// Account data types of Miscord's own settings, which our devices share.
const SETTINGS_PREFIX: &str = "com.miscord.";

pub(crate) const DEVICE_NAME: &str = "Miscord";
const JOIN_SYNC_TIMEOUT: Duration = Duration::from_secs(30);
/// How long the sync loop waits after a failed request, doubling up to the
/// maximum while the network stays down.
const RETRY_MIN: Duration = Duration::from_secs(1);
const RETRY_MAX: Duration = Duration::from_secs(30);
/// Notifications kept for a background check while nothing is listening.
const MAX_PENDING: usize = 50;

/// Our status's expiry before the profile has been looked at.
const STATUS_UNKNOWN: u64 = u64::MAX;

/// How long after our membership of a server's room changes to check it
/// still has our server profile and name colour.
const RESTORE_LOOK_AFTER: Duration = Duration::from_secs(3);
/// Marks a store whose to-device position is fit for sliding sync.
const SLIDING_SYNC_READY: &str = "sliding-sync-ready";

/// The message search index, beside the store.
const SEARCH_INDEX: &str = "search";

/// The SDK's stores that can be fetched again: the timeline and media
/// caches. They go in the system's cache folder once the app names it.
/// The store holding a session's own keys, beside the state store.
const CRYPTO_STORE: &str = "matrix-sdk-crypto.sqlite3";

/// What a sign-in without its store says, which the app recognises.
pub const STORE_MISSING: &str = "This device's encrypted data is missing: sign in again, as a new session";

const CACHE_STORES: [&str; 2] = ["matrix-sdk-event-cache.sqlite3", "matrix-sdk-media.sqlite3"];

static CACHE_DIR: std::sync::RwLock<Option<PathBuf>> = std::sync::RwLock::new(None);

/// Puts the message and media caches under `dir` (the system's cache
/// folder) instead of beside the store, each store's in a folder named as
/// its own data folder, so accounts never share one. Called once at
/// startup, before any session opens.
pub fn set_cache_dir(dir: PathBuf) {
    *CACHE_DIR.write().unwrap() = Some(dir);
}

/// Where the caches for the store in `data_dir` go.
fn cache_dir(data_dir: &Path) -> PathBuf {
    cache_dir_under(CACHE_DIR.read().unwrap().as_deref(), data_dir)
}

fn cache_dir_under(base: Option<&Path>, data_dir: &Path) -> PathBuf {
    match (base, data_dir.file_name()) {
        (Some(base), Some(name)) => base.join(name),
        _ => data_dir.join("store"),
    }
}

/// Moves caches left beside the store by older versions into the cache
/// folder. A cache that can't be moved is dropped; it fills again.
fn move_caches(data_dir: &Path) {
    move_caches_between(&data_dir.join("store"), &cache_dir(data_dir));
}

fn move_caches_between(store: &Path, cache: &Path) {
    if store == cache || !store.exists() {
        return;
    }
    let Ok(entries) = std::fs::read_dir(store) else { return };
    for entry in entries.flatten() {
        let name = entry.file_name();
        if !CACHE_STORES.iter().any(|c| name.to_string_lossy().starts_with(c)) {
            continue;
        }
        let to = cache.join(&name);
        let moved = !to.exists() && std::fs::create_dir_all(cache).is_ok() && std::fs::rename(entry.path(), &to).is_ok();
        if !moved {
            let _ = std::fs::remove_file(entry.path());
        }
    }
}
/// Identifies our pushers on the homeserver.
pub const PUSHER_APP_ID: &str = "app.miscord.miscord";

#[derive(Debug, thiserror::Error)]
pub enum Error {
    #[error(transparent)]
    Matrix(#[from] matrix_sdk::Error),
    #[error(transparent)]
    Build(#[from] matrix_sdk::ClientBuildError),
    #[error(transparent)]
    Http(#[from] matrix_sdk::HttpError),
    #[error("invalid stored session: {0}")]
    Session(#[from] serde_json::Error),
    #[error("not logged in")]
    NotLoggedIn,
    #[error("invalid identifier: {0}")]
    Id(#[from] matrix_sdk::ruma::IdParseError),
    #[error(transparent)]
    Io(#[from] std::io::Error),
    #[error("timeline: {0}")]
    Timeline(String),
    #[error("unknown room {0}")]
    UnknownRoom(String),
    #[error("recovery failed: {0}")]
    Recovery(String),
    #[error("media: {0}")]
    Media(String),
    #[error("notification settings: {0}")]
    Notifications(String),
    #[error("sign-in: {0}")]
    OAuth(String),
    #[error("sync: {0}")]
    Sync(String),
    #[error("profile: {0}")]
    Profile(String),
    #[error("sessions: {0}")]
    Devices(String),
    #[error("{0}")]
    Invalid(String),
    /// A saved sign-in whose encrypted store is gone: see [`Session::restore`].
    #[error("{STORE_MISSING}")]
    StoreMissing,
}

/// Whether the account has secure backup set up, asked of the homeserver
/// until it answers, as the SDK decides it: none without secret storage;
/// set up when this session holds the cross-signing keys and backs up.
async fn checked_recovery(client: &Client) -> Recovery {
    let mut wait = Duration::from_secs(5);
    loop {
        let encryption = client.encryption();
        match encryption.secret_storage().is_enabled().await {
            Ok(false) => return Recovery::Disabled,
            Ok(true) => {
                let keys = encryption.cross_signing_status().await.is_some_and(|s| s.is_complete());
                return if keys && encryption.backups().are_enabled().await {
                    Recovery::Enabled
                } else {
                    Recovery::Incomplete
                };
            }
            Err(e) => debug!("couldn't ask whether there's a backup, again in {wait:?}: {e}"),
        }
        tokio::time::sleep(wait).await;
        wait = (wait * 2).min(Duration::from_secs(5 * 60));
    }
}

/// Whether the account has secure backup set up, from this session's view.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum Recovery {
    Unknown,
    /// Backup is set up and this session has the key.
    Enabled,
    /// The account has no secure backup.
    Disabled,
    /// Backup exists but this session hasn't unlocked it yet.
    Incomplete,
}

impl From<RecoveryState> for Recovery {
    fn from(state: RecoveryState) -> Self {
        match state {
            RecoveryState::Enabled => Self::Enabled,
            RecoveryState::Disabled => Self::Disabled,
            RecoveryState::Incomplete => Self::Incomplete,
            _ => Self::Unknown,
        }
    }
}

/// How the server wants to know it's us before an identity reset.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum IdentityResetAuth {
    /// It didn't ask: the reset is done.
    None,
    /// The account's password.
    Password,
    /// Approval on the account's page, at `url`, for browser sign-ins.
    Browser { url: String },
    /// A way Miscord can't offer (single sign-on through another site,
    /// say); the reset can be finished from the account's own page.
    Unsupported,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub struct Security {
    /// This session is verified by the account's cross-signing identity.
    pub verified: bool,
    pub recovery: Recovery,
}

pub type Result<T, E = Error> = std::result::Result<T, E>;

/// How far back [`Session::member_since`] follows someone's membership
/// changes before giving up.
const MEMBER_HISTORY_STEPS: usize = 40;

/// A field of a member event's content.
fn member_field<'a>(event: &'a serde_json::Value, field: &str) -> Option<&'a str> {
    event.get("content")?.get(field)?.as_str()
}

/// What the caller stores in the keychain to restore a session later.
/// One of `session` (password login) and `oauth` is set.
#[derive(Serialize, Deserialize)]
struct StoredSession {
    homeserver: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    session: Option<MatrixSession>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    oauth: Option<OAuthSession>,
    /// When it was made, in milliseconds since the epoch: tokens saved
    /// beside the store later than this are newer (see [`crate::tokens`]).
    #[serde(default, skip_serializing_if = "is_zero")]
    saved_at: u64,
}

fn is_zero(n: &u64) -> bool {
    *n == 0
}

/// Something that happened to the session's tokens.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SessionEvent {
    /// New tokens; save [`Session::session_json`] again.
    TokensRefreshed,
    /// The server no longer accepts this session. With `soft_logout` the
    /// local data may be kept for signing in again as the same device.
    SignedOut { soft_logout: bool },
}

/// How the sync loop is getting on, for the UI.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum SyncState {
    Connected,
    /// The last request failed and the loop is about to try again.
    Reconnecting { error: String },
}

/// Doubling waits between failed sync requests.
struct Backoff(Mutex<Option<Duration>>);

impl Backoff {
    fn new() -> Self {
        Self(Mutex::new(None))
    }

    /// The wait before the next try, which then doubles.
    fn next(&self) -> Duration {
        let mut d = self.0.lock().unwrap();
        let wait = d.unwrap_or(RETRY_MIN);
        *d = Some((wait * 2).min(RETRY_MAX));
        wait
    }

    /// Back to normal; true if it had been failing.
    fn reset(&self) -> bool {
        self.0.lock().unwrap().take().is_some()
    }
}

/// Errors the loop can't get past by trying again: the server has
/// signed this session out. An unknown token isn't that while there's a
/// refresh token: it has only run out (as while a phone sleeps), and each
/// request refreshes it and goes again; one the server turns down signs
/// out through [`SessionChange::UnknownToken`] instead.
fn sync_error_is_fatal(client: &Client, e: &matrix_sdk::Error) -> bool {
    use matrix_sdk::ruma::api::error::ErrorKind;
    matches!(e.client_api_error_kind(), Some(ErrorKind::UnknownToken { .. }))
        && client.session_tokens().is_none_or(|t| t.refresh_token.is_none())
}

/// Puts the tokens saved beside the store in `stored`'s place when they're
/// the same device's and newer: refreshed after the app last saved it.
fn newer_tokens(stored: &mut StoredSession, saved: Option<crate::tokens::Saved>) {
    let Some(saved) = saved.filter(|s| s.at_ms > stored.saved_at) else { return };
    let (meta, tokens) = match (&mut stored.oauth, &mut stored.session) {
        (Some(oauth), _) => (&oauth.user.meta, &mut oauth.user.tokens),
        (None, Some(session)) => (&session.meta, &mut session.tokens),
        (None, None) => return,
    };
    if meta.user_id.as_str() != saved.user_id || meta.device_id.as_str() != saved.device_id {
        return;
    }
    if *tokens != saved.tokens() {
        info!("restoring with the tokens refreshed after the session was last saved");
        *tokens = saved.tokens();
    }
    stored.saved_at = saved.at_ms;
}

pub struct Session {
    client: Client,
    data_dir: PathBuf,
    servers: watch::Sender<ServerList>,
    hierarchy: Arc<Mutex<HashMap<String, Hierarchy>>>,
    /// Hierarchies are being asked for, in the background.
    hierarchy_fetching: Arc<AtomicBool>,
    /// Asks for the server list to be built again, numbered, and the last
    /// of them a finished build covers; builds go one at a time.
    refresh_asked: AtomicU64,
    refresh_covered: watch::Sender<u64>,
    refreshing: tokio::sync::Mutex<()>,
    /// Each room's snapshot as the last build read it, and which rooms
    /// have changed since: a build reads only those again (see
    /// [`crate::snapshot::local_snapshots_kept`]).
    snapshots_kept: Mutex<HashMap<String, RoomSnapshot>>,
    snapshots_changed: Arc<Mutex<Changed>>,
    /// DMs made here, by who with, until the server lists them as DMs.
    dms_made: Arc<Mutex<HashMap<OwnedUserId, matrix_sdk::ruma::OwnedRoomId>>>,
    /// Some came: the list is built again with them.
    hierarchy_ready: Arc<tokio::sync::Notify>,
    /// When the list is next built again for a temporary channel ending.
    expiry_wake: Arc<Mutex<Option<u64>>>,
    /// Temporary channels whose time is up, being removed.
    ending: Arc<Mutex<std::collections::HashSet<String>>>,
    /// Invites to channels and categories of our servers, being accepted.
    letting_in: Arc<Mutex<std::collections::HashSet<String>>>,
    notification_settings: OnceCell<NotificationSettings>,
    notify: Arc<NotifyState>,
    notification_handler: AtomicBool,
    /// The continuous sync loop is running.
    syncing: AtomicBool,
    /// [`Session::follow_rings`] is syncing.
    following: AtomicBool,
    /// Cuts short the wait before the sync loop's next try.
    retry: tokio::sync::Notify,
    /// Asks the running sync to drop the request it's waiting on and ask
    /// again: after the phone slept, that request may be long dead.
    wake: tokio::sync::Notify,
    /// Sliding sync, once we know the server offers it; `None` inside when
    /// it doesn't and the loop uses `/sync` instead.
    sliding: OnceCell<Option<Arc<SyncService>>>,
    /// Image packs fetched from the server, for rooms sync doesn't bring them for.
    packs: crate::emotes::PackCache,
    /// Cards for links to code, kept a while.
    code_cards: crate::code_links::CodeCards,
    /// Cards for links to Bluesky and fediverse posts, kept a while.
    post_cards: crate::social_posts::PostCards,
    /// The background sweep that fills the search index has started.
    search_sweep: AtomicBool,
    /// Whether our profile's old field names have been moved this session.
    profile_moved: AtomicBool,
    privacy: Arc<crate::privacy::Privacy>,
    /// History for newcomers, both ways; see [`crate::history_share`].
    history: Arc<crate::history_share::HistoryShare>,
    history_handler: AtomicBool,
    /// Rooms' bridges, trusted to send for their users; see
    /// [`crate::bridged_rooms`].
    bridged: Arc<crate::bridged_rooms::BridgedRooms>,
    /// The homeserver's version for new rooms, for upgrades.
    default_version: crate::upgrades::DefaultVersion,
    /// The threads we follow; see [`crate::thread_follows`].
    follows: Arc<crate::thread_follows::ThreadFollows>,
    /// Our status, for our messages to carry; see [`crate::message_status`].
    own_status: Arc<crate::message_status::OwnStatus>,
    /// What we're playing; see [`crate::activity`].
    activity: Arc<crate::activity::ActivityHub>,
    closed_dms: crate::dms::ClosedDms,
    chat_apps: Arc<crate::chat_apps::ChatApps>,
    /// Friends, ours in the account; see [`crate::friends`].
    friends: crate::friends::Friends,
    /// Room state of ours that sliding sync doesn't bring.
    room_state: Arc<crate::room_state::RoomState>,
    /// Asks to join friends' games, waiting for answers.
    join_waits: Arc<crate::join::Waits>,
    /// DMs pinned or unpinned here (their order, or None), until sync brings
    /// the tag back.
    written_pins: Mutex<std::collections::BTreeMap<String, (Option<f64>, std::time::Instant)>>,
    presence: Arc<crate::presence::Presences>,
    presence_handler: AtomicBool,
    verification_handler: AtomicBool,
    /// Our private tags' key, and whether its messages are listened for.
    tag_keys: Arc<crate::user_tags::TagKeys>,
    /// What this device plays, told to ListenBrainz and the like.
    scrobbling: Arc<crate::scrobble::Scrobbling>,
    tags_handler: AtomicBool,
    /// When our status clears itself: 0 for never, [`STATUS_UNKNOWN`]
    /// until the profile has been looked at.
    status_expires: AtomicU64,
    /// When people joined servers, by the membership event they were
    /// found from: none when it couldn't be told.
    member_since: Mutex<HashMap<String, Option<u64>>>,
    /// An identity reset waiting for the user to prove it's them.
    identity_reset: Mutex<Option<Arc<matrix_sdk::encryption::recovery::IdentityResetHandle>>>,
    /// Server levels set here, until sync brings them back.
    written_server_levels: Mutex<std::collections::BTreeMap<String, NotifyLevel>>,
    /// Servers whose run-out timeouts are being lifted.
    lifting: Mutex<std::collections::HashSet<String>>,
    /// Messages to send later that this device sends; see [`crate::scheduled`].
    held: Arc<crate::scheduled::Held>,
    /// OpenID tokens for anonymous polls' counters.
    poll_tokens: crate::anonymous_polls::Tokens,
    looks: Arc<crate::servers::LookCache>,
    /// People's profiles as last fetched, kept on disk.
    profile_cache: Arc<crate::profile_cache::ProfileCache>,
    roles: Arc<crate::roles::RolesCache>,
    super_reactions: broadcast::Sender<crate::super_reactions::SuperReaction>,
    /// Checklists ticked, as `(room ID, checklist's event ID)`.
    checklist_ticks: broadcast::Sender<(String, String)>,
    /// Docs channels whose pages changed, by room ID.
    docs_changed: broadcast::Sender<String>,
    /// Miscord's own settings in account data as they change, from any of
    /// our devices: (type, content as JSON).
    settings_changes: broadcast::Sender<(String, String)>,
    calls: watch::Sender<crate::calls::ActiveCalls>,
    voice_statuses: watch::Sender<crate::voice_status::Statuses>,
    own_sounds: watch::Sender<crate::own_sounds::OwnSounds>,
    /// Who's speaking in calls we're not in.
    listening: Arc<crate::calls::Listening>,
    rings: Arc<crate::calls::Rings>,
    /// The latest verification another session of ours asked for.
    verifications: watch::Sender<Option<crate::verification::Verification>>,
    /// Sessions that signed in to our account since we last looked.
    new_sessions: watch::Sender<Vec<crate::new_sessions::NewSession>>,
    /// New accounts asking back into our direct messages; see
    /// [`crate::identity`].
    handoffs: watch::Sender<Vec<crate::identity::Handoff>>,
}

/// Shared with the notification handler, which outlives a borrow of the session.
struct NotifyState {
    /// Off while the first sync after startup catches up.
    live: AtomicBool,
    sender: broadcast::Sender<MessageNotification>,
    /// Messages to read aloud; see [`crate::read_aloud`].
    spoken: broadcast::Sender<crate::read_aloud::Spoken>,
    /// Kept when nothing listens (the UI is gone), for a background check.
    pending: Mutex<VecDeque<MessageNotification>>,
    mentions: crate::mentions::MentionStore,
    /// Notifications still being worked out, as one waiting for its key.
    describing: tokio::sync::watch::Sender<usize>,
    /// The events lately decided on: sync brings a room's newest again
    /// when it's opened, and they shouldn't notify twice.
    decided: Mutex<VecDeque<String>>,
    /// Messages arriving long after they were sent, counted rather than
    /// notified; see [`crate::catch_up`].
    catching_up: Arc<crate::catch_up::CatchingUp>,
}

impl NotifyState {
    /// Whether the event `id` hasn't been decided on yet; it has now.
    fn first_time(&self, id: &str) -> bool {
        let mut decided = self.decided.lock().unwrap();
        if decided.iter().any(|d| d == id) {
            return false;
        }
        decided.push_back(id.to_owned());
        while decided.len() > MAX_DECIDED {
            decided.pop_front();
        }
        true
    }
}

/// How many events [`NotifyState::decided`] remembers.
const MAX_DECIDED: usize = 500;

/// Passes `n` to [`Session::notifications`] when it's live and not
/// disturbing, or keeps it for [`Session::background_check`] when nothing
/// listens.
async fn deliver(state: &NotifyState, client: &Client, n: MessageNotification, live: bool) {
    // Sent silently: a mention still reaches the inbox, before this. A VIP
    // gets through that, Do Not Disturb and a pause; not a device silenced
    // by hand.
    if !live || crate::devices::silenced(client).await {
        return;
    }
    if !n.vip && (n.silent || crate::presence::do_not_disturb(client).await) {
        return;
    }
    // Sent long before it came (a bridge's history, a computer back from
    // sleep): counted into its place's summary, not notified. Only while
    // the app listens: a background check is meant to bring what it finds,
    // which is minutes old by the time it looks.
    let now = crate::activity::now_ms();
    if !n.invite && state.sender.receiver_count() > 0 && crate::catch_up::late(n.timestamp, now) {
        state.catching_up.note(n.server_name.clone(), &n.room_id, now);
        return;
    }
    if state.sender.receiver_count() > 0 {
        let _ = state.sender.send(n);
    } else {
        let mut pending = state.pending.lock().unwrap();
        pending.push_back(n);
        while pending.len() > MAX_PENDING {
            pending.pop_front();
        }
    }
}

/// One notification being worked out, counted in [NotifyState::describing].
struct Describing(Arc<NotifyState>);

impl Describing {
    fn new(state: &Arc<NotifyState>) -> Self {
        state.describing.send_modify(|n| *n += 1);
        Self(state.clone())
    }
}

impl Drop for Describing {
    fn drop(&mut self) {
        self.0.describing.send_modify(|n| *n -= 1);
    }
}

/// A room a link leads to, as its homeserver describes it.
#[derive(Debug, Clone, PartialEq, Eq)]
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

/// How long a push during [`Session::follow_rings`] waits for its message
/// to come through that sync.
const PUSHED_WAIT: Duration = Duration::from_secs(5);

/// Clears [`Session::syncing`] (or another such flag) however its loop ends.
struct SyncingGuard<'a>(&'a AtomicBool);

impl Drop for SyncingGuard<'_> {
    fn drop(&mut self) {
        self.0.store(false, Ordering::SeqCst);
    }
}

/// The request error behind a sliding sync failure, if there is one.
fn sliding_sync_error(e: &matrix_sdk_ui::sync_service::Error) -> Option<&matrix_sdk::Error> {
    use matrix_sdk_ui::{encryption_sync_service, room_list_service, sync_service};
    match e {
        sync_service::Error::RoomList(room_list_service::Error::SlidingSync(e))
        | sync_service::Error::EncryptionSync(encryption_sync_service::Error::SlidingSync(e)) => Some(e),
        _ => None,
    }
}

/// Stops sliding sync however its loop ends, cancelled included: its
/// requests run on tasks of their own that would otherwise carry on.
struct StopOnDrop(Option<Arc<SyncService>>);

impl StopOnDrop {
    fn new(service: &Arc<SyncService>) -> Self {
        Self(Some(service.clone()))
    }

    /// Stops it now, and not again once dropped: a stop left to run on its
    /// own could catch the next check's start, which then never ends. Not
    /// for long either: should matrix-sdk's stop never return, a push's
    /// check mustn't hang on it.
    async fn now(mut self) {
        if let Some(service) = self.0.take()
            && tokio::time::timeout(Duration::from_secs(5), service.stop()).await.is_err()
        {
            warn!("sliding sync didn't stop; leaving it");
        }
    }

    /// Leaves it running, for whoever runs it now.
    fn leave(mut self) {
        self.0.take();
    }
}

impl Drop for StopOnDrop {
    fn drop(&mut self) {
        let Some(service) = self.0.take() else { return };
        if let Ok(runtime) = tokio::runtime::Handle::try_current() {
            runtime.spawn(async move { service.stop().await });
        }
    }
}

/// What a server's space hierarchy told us about rooms we haven't joined.
struct Hierarchy {
    /// The server's room IDs when it was fetched; refetch when they change.
    signature: Vec<String>,
    rooms: Vec<RoomSnapshot>,
    /// It listed every room we may see, so others are hidden from us.
    complete: bool,
    /// Rooms the server links to that it didn't describe: private ones,
    /// or ones it didn't know of yet, as a new channel on another
    /// homeserver, or one just opened to us. Asked about again, by
    /// [`HIERARCHY_RETRIES`], the last of them over and over.
    missing: bool,
    fetched: std::time::Instant,
    tries: usize,
    /// The server was opened: worth asking again, as how its channels are
    /// listed (order, symbols, who joins them) changes nothing we sync.
    wanted: bool,
}

/// How long to wait before asking again about a server whose hierarchy
/// left rooms out: soon after it changed, then now and then for good.
const HIERARCHY_RETRIES: [Duration; 6] = [
    Duration::from_secs(2),
    Duration::from_secs(5),
    Duration::from_secs(15),
    Duration::from_secs(30),
    Duration::from_secs(60),
    Duration::from_secs(300),
];

/// Which rooms sync has brought something for since the server list was
/// last built, or that all of them may have changed.
#[derive(Default)]
struct Changed {
    all: bool,
    rooms: HashSet<String>,
    whole_at: Option<std::time::Instant>,
}

/// Every room is read again for the server list at least this often.
const READ_ALL_ROOMS_EVERY: Duration = Duration::from_secs(60);

/// Asked again this often regardless, for changes to how channels are
/// listed in categories we haven't joined.
const HIERARCHY_MAX_AGE: Duration = Duration::from_secs(300);
/// Opening a server asks again, unless it was asked about this recently.
const HIERARCHY_OPENED_AGE: Duration = Duration::from_secs(10);

impl Hierarchy {
    /// Whether to ask again about `server`, now `signature`.
    fn stale(&self, signature: &[String]) -> bool {
        self.signature != signature
            || self.wanted
            || self.fetched.elapsed() >= HIERARCHY_MAX_AGE
            || self.missing && self.fetched.elapsed() >= HIERARCHY_RETRIES[self.tries.min(HIERARCHY_RETRIES.len() - 1)]
    }
}

/// Where servers' hierarchies are kept between runs: in the state store,
/// encrypted as the rest of it is, so a server's channels we haven't
/// joined show at once on starting while they're asked about again.
const HIERARCHY_STORE_KEY: &[u8] = b"miscord.hierarchies";

#[derive(serde::Serialize, serde::Deserialize)]
struct StoredHierarchy {
    signature: Vec<String>,
    rooms: Vec<RoomSnapshot>,
    complete: bool,
    missing: bool,
}

/// Keeps `cache` for the next run.
async fn save_hierarchies(client: &Client, cache: &Mutex<HashMap<String, Hierarchy>>) {
    let stored: HashMap<String, StoredHierarchy> = cache
        .lock()
        .unwrap()
        .iter()
        .map(|(id, h)| {
            let stored = StoredHierarchy {
                signature: h.signature.clone(),
                rooms: h.rooms.clone(),
                complete: h.complete,
                missing: h.missing,
            };
            (id.clone(), stored)
        })
        .collect();
    let Ok(bytes) = serde_json::to_vec(&stored) else { return };
    if let Err(e) = client.state_store().set_custom_value(HIERARCHY_STORE_KEY, bytes).await {
        warn!("couldn't keep servers' hierarchies: {e}");
    }
}

/// Every room and category ID in a server, to notice when it changes.
fn signature(server: &crate::model::spaces::Server) -> Vec<String> {
    let mut ids: Vec<String> = server
        .channels
        .iter()
        .chain(server.categories.iter().flat_map(|c| &c.channels))
        .map(|c| c.room_id.clone())
        .chain(server.categories.iter().map(|c| c.space_id.clone()))
        .collect();
    ids.sort();
    ids
}

/// The rooms a restricted join rule lets the members of in.
fn allowed_rooms(rule: Option<&matrix_sdk::ruma::room::JoinRuleSummary>) -> Vec<matrix_sdk::ruma::OwnedRoomId> {
    use matrix_sdk::ruma::room::JoinRuleSummary;
    match rule {
        Some(JoinRuleSummary::Restricted(r) | JoinRuleSummary::KnockRestricted(r)) => r.allowed_room_ids.clone(),
        _ => Vec::new(),
    }
}

/// A joined room's parents (`m.space.parent`) and the rooms its join rule
/// lets in, fresh from the homeserver: sync may not have brought a room
/// just joined yet. With the servers to reach each through.
async fn parents(
    client: &Client,
    room_id: &matrix_sdk::ruma::RoomId,
) -> Result<Vec<(matrix_sdk::ruma::OwnedRoomId, Vec<OwnedServerName>)>> {
    use matrix_sdk::ruma::api::client::state::get_state_events;
    let state = client.send(get_state_events::v3::Request::new(room_id.to_owned())).await?.room_state;
    let mut found: Vec<(matrix_sdk::ruma::OwnedRoomId, Vec<OwnedServerName>)> = Vec::new();
    for event in state {
        let Ok(Some(kind)) = event.get_field::<String>("type") else { continue };
        match kind.as_str() {
            "m.space.parent" => {
                let Ok(Some(key)) = event.get_field::<String>("state_key") else { continue };
                let Ok(id) = matrix_sdk::ruma::OwnedRoomId::try_from(key) else { continue };
                #[derive(Deserialize)]
                struct Parent {
                    #[serde(default)]
                    via: Vec<OwnedServerName>,
                }
                let via = event.get_field::<Parent>("content").ok().flatten().map(|p| p.via).unwrap_or_default();
                if !found.iter().any(|(f, _)| *f == id) {
                    found.push((id, via));
                }
            }
            "m.room.join_rules" => {
                #[derive(Deserialize)]
                struct Allow {
                    room_id: Option<matrix_sdk::ruma::OwnedRoomId>,
                }
                #[derive(Deserialize)]
                struct Rules {
                    #[serde(default)]
                    allow: Vec<Allow>,
                }
                let rules = event.get_field::<Rules>("content").ok().flatten();
                for id in rules.into_iter().flat_map(|r| r.allow).filter_map(|a| a.room_id) {
                    if !found.iter().any(|(f, _)| *f == id) {
                        found.push((id, Vec::new()));
                    }
                }
            }
            _ => {}
        }
    }
    Ok(found)
}

pub(crate) async fn let_in(client: &Client, room_id: &str, category: bool) -> Result<()> {
    let room_id = matrix_sdk::ruma::OwnedRoomId::try_from(room_id)?;
    client.join_room_by_id(&room_id).await?;
    if !category {
        return Ok(());
    }
    let (rooms, _) = hierarchy(client, room_id.as_str()).await?;
    let Some(category) = rooms.iter().find(|r| r.room_id == room_id.as_str()) else {
        return Ok(());
    };
    for link in category.children.iter().filter(|l| l.suggested) {
        let joined = rooms.iter().any(|r| r.room_id == link.room_id && r.joined)
            || matrix_sdk::ruma::RoomId::parse(&link.room_id)
                .ok()
                .and_then(|id| client.get_room(&id))
                .is_some_and(|r| r.state() == matrix_sdk::RoomState::Joined);
        if joined {
            continue;
        }
        let id = OwnedRoomOrAliasId::try_from(link.room_id.as_str())?;
        if let Err(e) = client.join_room_by_id_or_alias(&id, &parse_via(&link.via)?).await {
            warn!(channel = %link.room_id, "couldn't join with its category: {e}");
        }
    }
    Ok(())
}

/// The signed-in user's own profile.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Profile {
    pub user_id: String,
    pub display_name: Option<String>,
    pub avatar_url: Option<String>,
}

impl Session {
    /// A client on the store in `data_dir`. A new sign-in looks `homeserver`
    /// up (a server name or URL); a restored session already knows its
    /// homeserver's URL, and builds without the network.
    pub(crate) async fn build_client(
        homeserver: &str,
        data_dir: &Path,
        passphrase: Option<&str>,
        discover: bool,
    ) -> Result<Client> {
        let builder = crate::net::matrix_builder();
        let builder = if discover {
            builder.server_name_or_homeserver_url(homeserver)
        } else {
            builder.homeserver_url(homeserver)
        };
        // The search index, encrypted like the store when it is. On Windows
        // it's kept in memory: the SDK names each room's folder after the
        // room's ID, and the colon in every ID isn't allowed in a Windows
        // path, so on disk no room could ever be indexed.
        let index = data_dir.join(SEARCH_INDEX);
        let index = match passphrase {
            _ if cfg!(windows) => SearchIndexStoreKind::InMemory,
            Some(key) => SearchIndexStoreKind::EncryptedDirectory(index, key.to_owned()),
            None => SearchIndexStoreKind::UnencryptedDirectory(index),
        };
        move_caches(data_dir);
        let choices = crate::identity_warnings::choices(data_dir);
        let client = builder
            .search_index_store(index)
            // Lets the search sweep page back through history.
            .with_enable_automatic_back_pagination(true)
            // OAuth access tokens last minutes; refresh them as they expire.
            .handle_refresh_tokens()
            .sqlite_store_with_cache_path(data_dir.join("store"), cache_dir(data_dir), passphrase)
            // Thread replies get their own timelines and read receipts, and
            // don't make the channel itself unread; followed threads are the
            // server's thread subscriptions where it has them.
            .with_threading_support(ThreadingSupport::Enabled { with_subscriptions: true })
            .with_room_key_recipient_strategy(crate::identity_warnings::strategy(choices))
            .with_decryption_settings(crate::identity_warnings::decryption(choices))
            .with_encryption_settings(EncryptionSettings {
                auto_enable_cross_signing: true,
                // Fetch a message's key from backup when it fails to decrypt;
                // the default never downloads keys automatically.
                backup_download_strategy: BackupDownloadStrategy::AfterDecryptionFailure,
                auto_enable_backups: true,
            })
            .build()
            .await?;
        // Refreshed tokens are written down before they're used.
        let tokens = crate::tokens::TokenFile::new(data_dir, passphrase);
        client.set_session_callbacks(
            Box::new(|client| client.session_tokens().ok_or_else(|| "not signed in".into())),
            Box::new(move |client| Ok(tokens.save(&client)?)),
        )?;
        Ok(client)
    }

    pub(crate) fn new(client: Client, data_dir: &Path) -> Self {
        // Upload progress shows on the local echo of a file being sent.
        client.send_queue().enable_upload_progress(true);
        let privacy = Arc::new(crate::privacy::Privacy::load(data_dir));
        crate::piper::set_home(data_dir);
        Self {
            client,
            data_dir: data_dir.to_owned(),
            servers: watch::Sender::new(ServerList::default()),
            hierarchy: Arc::new(Mutex::new(HashMap::new())),
            hierarchy_fetching: Arc::new(AtomicBool::new(false)),
            refresh_asked: AtomicU64::new(0),
            refresh_covered: watch::Sender::new(0),
            refreshing: tokio::sync::Mutex::const_new(()),
            snapshots_kept: Mutex::default(),
            snapshots_changed: Arc::new(Mutex::new(Changed { all: true, ..Default::default() })),
            dms_made: Arc::default(),
            hierarchy_ready: Arc::new(tokio::sync::Notify::new()),
            expiry_wake: Arc::default(),
            ending: Arc::default(),
            letting_in: Default::default(),
            notification_settings: OnceCell::new(),
            notify: Arc::new(NotifyState {
                live: AtomicBool::new(false),
                sender: broadcast::Sender::new(64),
                spoken: broadcast::Sender::new(64),
                pending: Mutex::new(VecDeque::new()),
                mentions: Default::default(),
                describing: tokio::sync::watch::Sender::new(0),
                decided: Mutex::new(VecDeque::new()),
                catching_up: crate::catch_up::CatchingUp::new(),
            }),
            super_reactions: broadcast::Sender::new(64),
            checklist_ticks: broadcast::Sender::new(64),
            docs_changed: broadcast::Sender::new(64),
            settings_changes: broadcast::Sender::new(16),
            calls: watch::Sender::default(),
            voice_statuses: watch::Sender::default(),
            own_sounds: watch::Sender::default(),
            listening: Default::default(),
            rings: Arc::default(),
            verifications: watch::Sender::new(None),
            new_sessions: watch::Sender::new(Vec::new()),
            handoffs: watch::Sender::new(Vec::new()),
            notification_handler: AtomicBool::new(false),
            syncing: AtomicBool::new(false),
            following: AtomicBool::new(false),
            retry: tokio::sync::Notify::new(),
            wake: tokio::sync::Notify::new(),
            sliding: OnceCell::new(),
            packs: Default::default(),
            code_cards: Default::default(),
            post_cards: Default::default(),
            search_sweep: AtomicBool::new(false),
            profile_moved: AtomicBool::new(false),
            privacy: privacy.clone(),
            history: Arc::new(crate::history_share::HistoryShare::new(data_dir, privacy)),
            history_handler: AtomicBool::new(false),
            bridged: Arc::new(crate::bridged_rooms::BridgedRooms::new(data_dir)),
            default_version: Default::default(),
            follows: Default::default(),
            own_status: Default::default(),
            activity: Arc::new(crate::activity::ActivityHub::new(data_dir)),
            closed_dms: Default::default(),
            chat_apps: Default::default(),
            friends: Default::default(),
            room_state: Default::default(),
            join_waits: Default::default(),
            written_pins: Mutex::default(),
            presence: Default::default(),
            presence_handler: AtomicBool::new(false),
            verification_handler: AtomicBool::new(false),
            tag_keys: Default::default(),
            scrobbling: Arc::new(crate::scrobble::Scrobbling::new(data_dir)),
            tags_handler: AtomicBool::new(false),
            status_expires: AtomicU64::new(STATUS_UNKNOWN),
            member_since: Mutex::default(),
            identity_reset: Mutex::default(),
            written_server_levels: Mutex::default(),
            lifting: Mutex::default(),
            held: Arc::new(crate::scheduled::Held::load(data_dir)),
            poll_tokens: Default::default(),
            roles: Default::default(),
            looks: Default::default(),
            profile_cache: Default::default(),
        }
    }

    /// Password login. Returns the session and the JSON to keep in the keychain.
    ///
    /// `homeserver` may be a server name (`matrix.org`) or a URL.
    pub async fn login(
        data_dir: &Path,
        homeserver: &str,
        username: &str,
        password: &str,
        store_passphrase: Option<&str>,
    ) -> Result<(Self, String)> {
        forget_store(data_dir)?;
        let client = Self::build_client(homeserver, data_dir, store_passphrase, true).await?;
        client
            .matrix_auth()
            .login_username(login_name(username), password)
            .initial_device_display_name(&crate::devices::new_device_name())
            .await?;
        let session = Self::new(client, data_dir);
        let secret = session.session_json()?;
        Ok((session, secret))
    }

    /// Restore a session from the JSON [`Session::login`] returned.
    pub async fn restore(data_dir: &Path, session_json: &str, store_passphrase: Option<&str>) -> Result<Self> {
        let mut stored: StoredSession = serde_json::from_str(session_json)?;
        newer_tokens(&mut stored, crate::tokens::TokenFile::load(data_dir, store_passphrase));
        let session: AuthSession = match (stored.oauth, stored.session) {
            (Some(oauth), _) => AuthSession::OAuth(Box::new(oauth)),
            (None, Some(session)) => session.into(),
            (None, None) => return Err(Error::NotLoggedIn),
        };
        // A session's own keys are in its crypto store. Restored without it
        // (lost, or another copy of the app with another data folder but the
        // same saved sign-in), the client would make new keys under the old
        // device ID, which every other session rightly refuses to trust
        // ever after. So it isn't: signing in again makes a new session.
        // The old one isn't signed out, as its store may well live on
        // elsewhere, in that other copy.
        if !data_dir.join("store").join(CRYPTO_STORE).exists() {
            warn!("the saved sign-in's encrypted store is missing; not restoring it");
            return Err(Error::StoreMissing);
        }
        forget_sync_v2_to_device_token(data_dir, store_passphrase).await;
        let client = Self::build_client(&stored.homeserver, data_dir, store_passphrase, false).await?;
        client.restore_session(session).await?;
        let session = Self::new(client, data_dir);
        session.load_hierarchies().await;
        session.refresh_servers().await;
        Ok(session)
    }

    /// The current session as JSON. Re-save it after token refreshes.
    pub fn session_json(&self) -> Result<String> {
        let (session, oauth) = match self.client.session().ok_or(Error::NotLoggedIn)? {
            AuthSession::Matrix(session) => (Some(session), None),
            AuthSession::OAuth(oauth) => (None, Some(*oauth)),
            _ => return Err(Error::NotLoggedIn),
        };
        Ok(serde_json::to_string(&StoredSession {
            homeserver: self.client.homeserver().to_string(),
            session,
            oauth,
            saved_at: crate::tokens::now_ms(),
        })?)
    }

    /// Whether a soft logout can be answered with a password: the session
    /// signed in with one, not through the browser.
    pub fn signed_in_with_password(&self) -> bool {
        matches!(self.client.session(), Some(AuthSession::Matrix(_)))
    }

    /// After a soft logout, signs back in with `password` as this same
    /// device, so its messages, keys and verification are kept. Returns the
    /// session to save and restore from: this client keeps its old token.
    pub async fn reauthenticate(&self, password: &str) -> Result<String> {
        use matrix_sdk::authentication::matrix::MatrixSession;
        use matrix_sdk::ruma::api::client::session::login::v3::{LoginInfo, Password, Request};
        use matrix_sdk::ruma::api::client::uiaa::UserIdentifier;
        use matrix_sdk::{SessionMeta, SessionTokens};
        let Some(AuthSession::Matrix(old)) = self.client.session() else {
            return Err(Error::OAuth("this session signs in through the browser".into()));
        };
        // This client can't sign in again; one with no store makes the request.
        let asker = crate::net::matrix_builder().homeserver_url(self.client.homeserver()).build().await?;
        let user = UserIdentifier::from(&old.meta.user_id);
        let mut request = Request::new(LoginInfo::Password(Password::new(user, password.to_owned())));
        request.device_id = Some(old.meta.device_id.clone());
        request.refresh_token = old.tokens.refresh_token.is_some();
        let response = asker.send(request).await?;
        if response.device_id != old.meta.device_id || response.user_id != old.meta.user_id {
            return Err(Error::Session(serde::de::Error::custom("the server signed in a different device")));
        }
        let session = MatrixSession {
            meta: SessionMeta { user_id: response.user_id, device_id: response.device_id },
            tokens: SessionTokens { access_token: response.access_token, refresh_token: response.refresh_token },
        };
        Ok(serde_json::to_string(&StoredSession {
            homeserver: self.client.homeserver().to_string(),
            session: Some(session),
            oauth: None,
            saved_at: crate::tokens::now_ms(),
        })?)
    }

    /// Token refreshes and server-side sign-outs, as they happen.
    pub fn session_events(&self) -> impl Stream<Item = SessionEvent> + use<> {
        let rx = self.client.subscribe_to_session_changes();
        futures_util::stream::unfold(rx, |mut rx| async move {
            let event = match rx.recv().await {
                Ok(SessionChange::TokensRefreshed) => SessionEvent::TokensRefreshed,
                Ok(SessionChange::UnknownToken(data)) => SessionEvent::SignedOut { soft_logout: data.soft_logout },
                // Missed some; the newest tokens are what matter.
                Err(broadcast::error::RecvError::Lagged(_)) => SessionEvent::TokensRefreshed,
                Err(broadcast::error::RecvError::Closed) => return None,
            };
            Some((event, rx))
        })
    }

    pub fn client(&self) -> &Client {
        &self.client
    }

    /// Latest server tree; updates after every sync response.
    pub fn servers(&self) -> watch::Receiver<ServerList> {
        self.servers.subscribe()
    }

    /// The mentions inbox, newest first: what the server lists, plus
    /// mentions in encrypted rooms this device saw.
    pub async fn mentions(&self) -> Result<Vec<crate::mentions::Mention>> {
        self.notify.mentions.list(&self.client).await
    }

    /// Fetch older mentions from the server. Returns whether there are more.
    pub async fn older_mentions(&self) -> Result<bool> {
        self.notify.mentions.fetch_page(&self.client).await
    }

    /// Every unread channel and DM that isn't muted, with its unread
    /// messages; the most important first ([`crate::unreads::sort`]).
    pub async fn unreads(&self) -> Vec<crate::unreads::UnreadRoom> {
        let settings = self.notification_settings().await;
        let mut out = Vec::new();
        for room in self.client.joined_rooms() {
            let level = crate::notifications::room_level(settings, &room).await;
            if crate::unreads::counts(&room, level)
                && let Some(mut unread) = crate::unreads::unread_in(&room).await
            {
                let mut followed = Vec::new();
                let roots: std::collections::BTreeSet<_> =
                    unread.messages.iter().filter_map(|m| m.thread_root.clone()).collect();
                for root in roots {
                    if let Ok(id) = matrix_sdk::ruma::OwnedEventId::try_from(root.as_str())
                        && self.follows.following(&room, &id).await.unwrap_or(false)
                    {
                        followed.push(root);
                    }
                }
                unread.reason = crate::unreads::reason(&unread, &followed);
                out.push(unread);
            }
        }
        crate::unreads::sort(&mut out);
        out
    }

    /// Mark these rooms read, as [`Self::mark_read`] does one.
    pub async fn mark_rooms_read(&self, room_ids: &[String]) -> Result<()> {
        for id in room_ids {
            let room = self.joined_room(id)?;
            crate::notifications::mark_room_read(&self.client, &room, self.privacy.receipt(room.room_id())).await?;
        }
        self.refresh_servers().await;
        Ok(())
    }

    /// Take a mention out of the inbox.
    pub async fn dismiss_mention(&self, event_id: &str) {
        self.notify.mentions.dismiss(&self.client, event_id).await;
    }

    /// Take every mention in `rooms` out of the inbox, or all of them.
    pub async fn dismiss_mentions(&self, rooms: &[String]) {
        self.notify.mentions.dismiss_all(&self.client, rooms).await;
    }

    /// Super reactions as they arrive, ours included.
    /// Who's in each room's call, kept current while sync runs.
    pub fn calls(&self) -> watch::Receiver<crate::calls::ActiveCalls> {
        self.calls.subscribe()
    }

    /// Each voice channel's status, kept current while sync runs.
    pub fn voice_statuses(&self) -> watch::Receiver<crate::voice_status::Statuses> {
        self.voice_statuses.subscribe()
    }

    /// Our own soundboard sounds and entrance sound, kept current while
    /// sync runs.
    pub fn own_sounds(&self) -> watch::Receiver<crate::own_sounds::OwnSounds> {
        self.own_sounds.subscribe()
    }

    /// Adds a sound of our own, made from `data`, a sound file.
    pub async fn add_own_sound(&self, name: &str, emoji: &str, data: Vec<u8>, filename: &str) -> Result<()> {
        let now = crate::own_sounds::add(&self.client, name, emoji, data, filename).await?;
        self.own_sounds.send_replace(now);
        Ok(())
    }

    /// Takes a sound of ours away.
    pub async fn remove_own_sound(&self, id: &str) -> Result<()> {
        let now = crate::own_sounds::remove(&self.client, id).await?;
        self.own_sounds.send_replace(now);
        Ok(())
    }

    /// Sets the sound everyone hears as we join a call, or none.
    pub async fn set_entrance_sound(&self, entrance: Option<&str>) -> Result<()> {
        let now = crate::own_sounds::set_entrance(&self.client, entrance).await?;
        self.own_sounds.send_replace(now);
        Ok(())
    }

    /// One of our sounds, as the WAV file it's kept as.
    pub async fn own_sound_wav(&self, url: &str) -> Result<Vec<u8>> {
        crate::own_sounds::clip_wav(&self.client, url).await
    }

    /// Sets the status of the voice channel `room_id`, or clears it.
    pub async fn set_voice_status(&self, room_id: &str, status: Option<&str>) -> Result<()> {
        crate::voice_status::set_status(&self.joined_room(room_id)?, status).await
    }

    /// Watches who's speaking in the calls in `room_ids`, which we're not
    /// in, and stops watching any others.
    pub async fn listen_to_calls(&self, room_ids: &[String]) {
        self.listening.set(&self.client, room_ids).await;
    }

    /// Who's speaking in the calls [`Session::listen_to_calls`] watches, by
    /// room: everything now, then every change.
    pub fn call_speakers(&self) -> watch::Receiver<crate::calls::ActiveCalls> {
        self.listening.subscribe()
    }

    /// Whether we're in the call in `room_id` on another of our devices.
    pub async fn in_call_elsewhere(&self, room_id: &str) -> bool {
        let Ok(room) = self.joined_room(room_id) else { return false };
        let (Some(me), Some(device)) = (self.client.user_id(), self.client.device_id()) else { return false };
        crate::calls::call_members(&room).await.iter().any(|m| m.user == me && m.device != device)
    }

    /// Joins the call in `room_id`: a voice channel's, or a DM's.
    pub async fn join_call(&self, room_id: &str) -> Result<crate::calls::Call> {
        self.join_call_for(room_id, false, false).await
    }

    /// Joins `room_id`'s call to talk, or with `video` to see each other
    /// too, which a DM's ring tells the others; `alongside` another of our
    /// devices that's in it, which stays.
    pub async fn join_call_for(&self, room_id: &str, video: bool, alongside: bool) -> Result<crate::calls::Call> {
        // Answering, if it was ringing.
        self.rings.stop(room_id);
        crate::calls::Call::join_with(&self.joined_room(room_id)?, video, alongside).await
    }

    /// The calls ringing us, by room: now, then every change.
    pub fn rings(&self) -> watch::Receiver<BTreeMap<String, crate::calls::Ring>> {
        self.rings.subscribe()
    }

    /// Says no to the call ringing in `room_id`.
    pub async fn decline_call(&self, room_id: &str) -> Result<()> {
        crate::calls::decline(&self.joined_room(room_id)?, &self.rings).await
    }

    /// Says no to the ring `event_id` in `room_id`, which this process may
    /// never have seen (a notification's Decline while Miscord was closed).
    pub async fn decline_ring(&self, room_id: &str, event_id: &str) -> Result<()> {
        crate::calls::decline_ring(&self.joined_room(room_id)?, &self.rings, event_id).await
    }

    /// Rings us again for `ring`, which a notification brought while
    /// Miscord was closed, until it ends or the call does.
    pub fn restore_ring(&self, ring: crate::calls::Ring) {
        let Ok(id) = matrix_sdk::ruma::OwnedRoomId::try_from(ring.room_id.as_str()) else { return };
        let Some(room) = self.client.get_room(&id) else { return };
        let people = crate::calls::participants(&room);
        let me = self.client.user_id().map(|u| u.to_string());
        if people.is_empty() || me.is_some_and(|me| people.contains(&me)) {
            return;
        }
        self.rings.ring(ring);
    }

    /// The calls ringing us now that someone's still in, as a background
    /// check found them.
    pub fn ringing(&self) -> Vec<crate::calls::Ring> {
        let me = self.client.user_id().map(|u| u.to_string());
        self.rings
            .subscribe()
            .borrow()
            .values()
            .filter(|ring| {
                let Ok(id) = matrix_sdk::ruma::OwnedRoomId::try_from(ring.room_id.as_str()) else { return false };
                self.client.get_room(&id).is_some_and(|room| {
                    let people = crate::calls::participants(&room);
                    !people.is_empty() && !me.as_ref().is_some_and(|me| people.contains(me))
                })
            })
            .cloned()
            .collect()
    }

    pub fn super_reactions(&self) -> broadcast::Receiver<crate::super_reactions::SuperReaction> {
        self.super_reactions.subscribe()
    }

    /// Docs channels as their pages change, by room ID.
    pub fn docs_changed(&self) -> broadcast::Receiver<String> {
        self.docs_changed.subscribe()
    }

    /// A docs channel's pages, in their order.
    pub async fn doc_pages(&self, room_id: &str) -> Result<Vec<crate::docs::Page>> {
        crate::docs::pages(&self.joined_room(room_id)?).await
    }

    /// Whether we may write a docs channel's pages.
    pub async fn may_edit_docs(&self, room_id: &str) -> Result<bool> {
        Ok(crate::docs::may_edit(&self.joined_room(room_id)?).await)
    }

    /// Saves a page, `id` `None` for a new one; returns its ID.
    pub async fn save_doc_page(&self, room_id: &str, id: Option<&str>, title: &str, body: &str) -> Result<String> {
        crate::docs::save(&self.joined_room(room_id)?, id, title, body).await
    }

    pub async fn delete_doc_page(&self, room_id: &str, id: &str) -> Result<()> {
        crate::docs::delete(&self.joined_room(room_id)?, id).await
    }

    /// Puts a docs channel's pages in this order.
    pub async fn reorder_doc_pages(&self, room_id: &str, ids: &[String]) -> Result<()> {
        crate::docs::reorder(&self.joined_room(room_id)?, ids).await
    }

    /// Checklists as they're ticked, `(room ID, event ID)`, to ask
    /// [`Session::checklist_ticks`] again.
    pub fn checklists_ticked(&self) -> broadcast::Receiver<(String, String)> {
        self.checklist_ticks.subscribe()
    }

    /// Where the checklist `event_id`'s items stand.
    pub async fn checklist_ticks(&self, room_id: &str, event_id: &str) -> Result<Vec<crate::checklists::Tick>> {
        crate::checklists::ticks(&self.joined_room(room_id)?, event_id).await
    }

    /// Ticks (`done`) or unticks `items` of a checklist.
    pub async fn tick_checklist(&self, room_id: &str, event_id: &str, items: &[String], done: bool) -> Result<()> {
        crate::checklists::tick(&self.joined_room(room_id)?, event_id, items, done).await
    }

    /// Adds `items` to the end of a checklist we sent.
    pub async fn add_to_checklist(&self, room_id: &str, event_id: &str, items: &[String]) -> Result<()> {
        crate::checklists::add(&self.joined_room(room_id)?, event_id, items).await
    }

    /// Sends a checklist, in `thread` if given; anyone may tick it when
    /// `anyone`, otherwise only we may.
    pub async fn send_checklist(
        &self,
        room_id: &str,
        thread: Option<&str>,
        title: &str,
        items: &[String],
        anyone: bool,
    ) -> Result<String> {
        let room = self.joined_room(room_id)?;
        let mut content = crate::checklists::content(title, items, anyone)?;
        if let Some(root) = thread {
            content["m.relates_to"] = serde_json::json!({
                "rel_type": "m.thread",
                "event_id": root,
                "is_falling_back": true,
                "m.in_reply_to": {"event_id": root},
            });
        }
        Ok(room.send_raw("m.room.message", &content).await?.response.event_id.to_string())
    }

    /// Who's in the group `event_id` looks for, and who's waiting. Changes
    /// come through [`Session::checklists_ticked`], as ticks do.
    pub async fn lfg_roster(&self, room_id: &str, event_id: &str) -> Result<crate::lfg::Roster> {
        crate::lfg::roster_of(&self.joined_room(room_id)?, event_id).await
    }

    /// Joins (`join`) or leaves the group `event_id` looks for.
    pub async fn join_lfg(&self, room_id: &str, event_id: &str, join: bool) -> Result<()> {
        crate::lfg::join(&self.joined_room(room_id)?, event_id, join).await
    }

    /// Posts looking for a group, in `thread` if given.
    pub async fn send_lfg(
        &self,
        room_id: &str,
        thread: Option<&str>,
        game: &str,
        slots: u32,
        at_ms: Option<u64>,
        note: Option<&str>,
    ) -> Result<String> {
        let room = self.joined_room(room_id)?;
        let mut content = crate::lfg::content(game, slots, at_ms, note)?;
        if let Some(root) = thread {
            content["m.relates_to"] = serde_json::json!({
                "rel_type": "m.thread",
                "event_id": root,
                "is_falling_back": true,
                "m.in_reply_to": {"event_id": root},
            });
        }
        Ok(room.send_raw("m.room.message", &content).await?.response.event_id.to_string())
    }

    /// Miscord's settings of type `kind` (`com.miscord.*`) in our account
    /// data, as JSON, as last synced; and every change from now on, from
    /// any of our devices.
    pub async fn account_settings(&self, kind: &str) -> (Option<String>, broadcast::Receiver<(String, String)>) {
        let changes = self.settings_changes.subscribe();
        let now = self
            .client
            .account()
            .account_data_raw(matrix_sdk::ruma::events::GlobalAccountDataEventType::from(kind))
            .await
            .ok()
            .flatten()
            .map(|raw| raw.json().get().to_owned());
        (now, changes)
    }

    /// Keeps Miscord's settings of type `kind` in our account data, for our
    /// other devices; only `com.miscord.*` types.
    pub async fn set_account_settings(&self, kind: &str, json: &str) -> Result<()> {
        if !kind.starts_with(SETTINGS_PREFIX) {
            return Err(Error::Invalid(format!("{kind} isn't Miscord's")));
        }
        if crate::user_tags::SEALED.contains(&kind) {
            return Err(Error::Invalid(format!("{kind} is sealed: it has its own setter")));
        }
        let content: serde_json::Value = serde_json::from_str(json)?;
        if !content.is_object() {
            return Err(Error::Invalid("settings are a JSON object".into()));
        }
        let raw = matrix_sdk::ruma::serde::Raw::new(&content)?.cast_unchecked();
        self.client
            .account()
            .set_account_data_raw(matrix_sdk::ruma::events::GlobalAccountDataEventType::from(kind), raw)
            .await?;
        Ok(())
    }

    /// Messages that should notify, as they arrive. Only live ones: what the
    /// first sync after startup catches up on is left to the unread counts.
    pub fn notifications(&self) -> broadcast::Receiver<MessageNotification> {
        // Someone is showing them now; older ones would only be stale.
        self.notify.pending.lock().unwrap().clear();
        self.notify.sender.subscribe()
    }

    /// Messages to read aloud as they arrive: in the rooms being read
    /// aloud, and those sent with `/tts`; see [`crate::read_aloud`].
    pub fn spoken(&self) -> broadcast::Receiver<crate::read_aloud::Spoken> {
        self.notify.spoken.subscribe()
    }

    /// Summaries of messages arriving long after they were sent, by
    /// place, as they're counted; see [`crate::catch_up`].
    pub fn catching_up(&self) -> broadcast::Receiver<crate::catch_up::CatchUp> {
        self.notify.catching_up.summaries.subscribe()
    }

    /// If the sync loop is waiting to try again, try now; say, when the app
    /// comes back to the foreground or the network returns.
    pub fn retry_sync_now(&self) {
        self.retry.notify_waiters();
    }

    /// After the device slept: the sync request in flight may never answer
    /// (the connection died while asleep, and its timer doesn't count the
    /// sleep), so ask afresh, which brings what came meanwhile at once.
    /// Also retries now if sync was waiting to reconnect.
    pub fn wake_sync(&self) {
        self.retry.notify_waiters();
        if self.is_syncing() {
            self.wake.notify_one();
        }
    }

    /// Whether the continuous sync loop is running.
    pub fn is_syncing(&self) -> bool {
        self.syncing.load(Ordering::SeqCst)
    }

    /// One catch-up sync for a background task or a push, returning what
    /// should notify. If this session is already syncing, returns what
    /// arrived while nobody was listening; nothing when the UI is.
    /// Rooms read since (on any device) are left out.
    /// How long ago our account was last active, from the homeserver's
    /// presence: 0 while it's active now. None where presence is off.
    async fn active_elsewhere_ms(&self) -> Option<u64> {
        use matrix_sdk::ruma::api::client::presence::get_presence;
        let me = self.client.user_id()?.to_owned();
        let response = self.client.send(get_presence::v3::Request::new(me)).await.ok()?;
        if response.currently_active == Some(true) {
            return Some(0);
        }
        response.last_active_ago.and_then(|d| u64::try_from(d.as_millis()).ok())
    }

    /// Of `room_ids`, those read now, here or on another device: their
    /// notifications can go. Rooms we don't know are left alone.
    pub fn read_now(&self, room_ids: &[String]) -> Vec<String> {
        room_ids
            .iter()
            .filter(|id| {
                let Ok(id) = matrix_sdk::ruma::OwnedRoomId::try_from(id.as_str()) else { return false };
                self.client.get_room(&id).is_some_and(|room| {
                    room.num_unread_messages() == 0
                        && room.num_unread_notifications() == 0
                        && room.num_unread_mentions() == 0
                        && room.unread_notification_counts().notification_count == 0
                        && room.unread_notification_counts().highlight_count == 0
                        && !room.is_marked_unread()
                })
            })
            .cloned()
            .collect()
    }

    /// Of `room_ids`, those the homeserver says are read: the newest of
    /// its recent notifications for each is read, here or on another
    /// device. It asks the homeserver itself, so it holds while this
    /// session's sync is behind, as when a push wakes a phone whose app
    /// Android froze in the background. Rooms without a recent
    /// notification are left alone.
    pub async fn read_on_server(&self, room_ids: &[String]) -> Result<Vec<String>> {
        use matrix_sdk::ruma::api::client::push::get_notifications;
        if room_ids.is_empty() {
            return Ok(Vec::new());
        }
        let mut request = get_notifications::v3::Request::new();
        request.limit = Some(matrix_sdk::ruma::uint!(100));
        let response = self.client.send(request).await?;
        // Newest first: a room's first is its newest.
        let mut newest: HashMap<&str, bool> = HashMap::new();
        for n in &response.notifications {
            newest.entry(n.room_id.as_str()).or_insert(n.read);
        }
        Ok(room_ids.iter().filter(|id| newest.get(id.as_str()) == Some(&true)).cloned().collect())
    }

    pub async fn background_check(&self, timeout: Duration) -> Result<Vec<MessageNotification>> {
        if self.is_syncing() {
            if self.notify.sender.receiver_count() > 0 {
                return Ok(Vec::new());
            }
            let _ = tokio::time::timeout(timeout, self.described()).await;
        } else if self.following.load(Ordering::SeqCst) {
            // A push while a ring is followed, whose sync brings what it
            // was for: soon, though not before the push.
            let before = self.notify.pending.lock().unwrap().len();
            let _ = tokio::time::timeout(timeout.min(PUSHED_WAIT), async {
                while self.notify.pending.lock().unwrap().len() <= before {
                    tokio::time::sleep(Duration::from_millis(200)).await;
                }
            })
            .await;
            let _ = tokio::time::timeout(timeout, self.settled()).await;
        } else {
            let sliding = self.sliding_service().await?;
            self.presence.quiet(&self.client).await;
            self.register_notification_handler().await;
            // A call ringing us, which the push may have been for.
            let catching = crate::calls::catch_rings(&self.client, self.rings.clone());
            self.notify.live.store(true, Ordering::SeqCst);
            let synced = match &sliding {
                Some(service) => {
                    let mut responses = service.room_list_service().state();
                    service.start().await;
                    let stop = StopOnDrop::new(service);
                    // A stopped room list asks without waiting for news, so the
                    // first response comes straight back.
                    let first = async {
                        while let Some(state) = responses.next().await {
                            if state != RoomListState::Init {
                                break;
                            }
                        }
                    };
                    let started = tokio::time::Instant::now();
                    let synced = tokio::time::timeout(timeout, first).await.map(Ok);
                    // Syncing on while a message waits for its key, which
                    // comes that way.
                    let left = timeout.saturating_sub(started.elapsed());
                    let _ = tokio::time::timeout(left, self.settled()).await;
                    stop.now().await;
                    synced
                }
                // The server answers at once with whatever is new.
                None => {
                    let started = tokio::time::Instant::now();
                    let settings = SyncSettings::default().timeout(Duration::ZERO);
                    let synced =
                        tokio::time::timeout(timeout, self.client.sync_once(settings)).await.map(|r| r.map(drop));
                    let left = timeout.saturating_sub(started.elapsed());
                    let more = async {
                        let settings = SyncSettings::default().timeout(Duration::from_secs(1));
                        loop {
                            if self.client.sync_once(settings.clone()).await.is_err() {
                                tokio::time::sleep(Duration::from_millis(500)).await;
                            }
                        }
                    };
                    let _ = tokio::time::timeout(left, async {
                        tokio::select! {
                            () = self.settled() => {}
                            () = more => {}
                        }
                    })
                    .await;
                    synced
                }
            };
            self.notify.live.store(false, Ordering::SeqCst);
            self.client.remove_event_handler(catching);
            match synced {
                Ok(result) => result?,
                Err(_) => warn!("background sync timed out"),
            }
        }
        let pending: Vec<_> = self.notify.pending.lock().unwrap().drain(..).collect();
        // A ringing call rings rather than saying it started.
        let ringing: HashSet<String> = self.ringing().into_iter().map(|r| r.room_id).collect();
        // How lately we were active on another device: this one, checking in
        // the background, says it's quiet.
        let elsewhere = if pending.is_empty() { None } else { self.active_elsewhere_ms().await };
        Ok(pending
            .into_iter()
            .map(|n| MessageNotification { active_elsewhere_ms: elsewhere, ..n })
            .filter(|n| !(ringing.contains(&n.room_id) && n.body == crate::notifications::STARTED_A_CALL))
            .filter(|n| {
                let Ok(id) = matrix_sdk::ruma::OwnedRoomId::try_from(n.room_id.as_str()) else { return false };
                self.client.get_room(&id).is_some_and(|room| {
                    let server = room.unread_notification_counts();
                    n.invite
                        || room.num_unread_notifications() > 0
                        || room.num_unread_mentions() > 0
                        || server.notification_count > 0
                })
            })
            .collect())
    }

    /// Syncs on while the calls a background check found ring us, calling
    /// `ended` with each room whose ring stops: the caller hung up, we
    /// joined on another device or declined on one, or it rang out. Ends
    /// once none rings, or as soon as the app syncs in this process.
    pub async fn follow_rings(&self, ended: impl Fn(String) + Send) -> Result<()> {
        let mut watched: HashSet<String> = self.ringing().into_iter().map(|r| r.room_id).collect();
        if watched.is_empty() || self.is_syncing() {
            return Ok(());
        }
        if self.following.swap(true, Ordering::SeqCst) {
            return Ok(());
        }
        let _following = SyncingGuard(&self.following);
        // Messages that come meanwhile notify, as in a check.
        self.notify.live.store(true, Ordering::SeqCst);
        let mut feed = self.rings.subscribe();
        let until = feed.borrow().values().map(|r| r.until_ms).max().unwrap_or(0);
        let left = Duration::from_millis(until.saturating_sub(crate::calls::now_ms())) + Duration::from_secs(2);
        let catching = crate::calls::catch_rings(&self.client, self.rings.clone());
        let ending = crate::calls::end_rings(&self.client, self.rings.clone());
        let stopped = async {
            loop {
                let gone: Vec<String> = {
                    let now = feed.borrow_and_update();
                    watched.iter().filter(|room| !now.contains_key(*room)).cloned().collect()
                };
                for room in gone {
                    watched.remove(&room);
                    ended(room);
                }
                if watched.is_empty() || feed.changed().await.is_err() {
                    break;
                }
            }
        };
        // The app shares this session while it's open in this process.
        let app_opened = async {
            while !self.is_syncing() {
                tokio::time::sleep(Duration::from_millis(250)).await;
            }
        };
        let done = async {
            tokio::select! {
                () = stopped => {}
                () = app_opened => {}
            }
        };
        let result = match self.sliding_service().await {
            Ok(Some(service)) => {
                service.start().await;
                let stop = StopOnDrop::new(&service);
                let _ = tokio::time::timeout(left, done).await;
                if self.is_syncing() {
                    // The app's sync now, on this same service.
                    stop.leave();
                } else {
                    stop.now().await;
                }
                Ok(())
            }
            Ok(None) => {
                let more = async {
                    let settings = SyncSettings::default().timeout(Duration::from_secs(10));
                    loop {
                        if self.client.sync_once(settings.clone()).await.is_err() {
                            tokio::time::sleep(Duration::from_millis(500)).await;
                        }
                    }
                };
                let _ = tokio::time::timeout(left, async {
                    tokio::select! {
                        () = done => {}
                        () = more => {}
                    }
                })
                .await;
                Ok(())
            }
            Err(e) => Err(e.into()),
        };
        self.notify.live.store(false, Ordering::SeqCst);
        self.client.remove_event_handler(catching);
        self.client.remove_event_handler(ending);
        result
    }

    /// Once no notification is still being worked out, nor a ring
    /// waiting for its key.
    async fn settled(&self) {
        tokio::join!(self.described(), self.rings.deciphered());
    }

    /// Once no notification is still being worked out.
    async fn described(&self) {
        let mut describing = self.notify.describing.subscribe();
        let _ = describing.wait_for(|n| *n == 0).await;
    }

    /// Ask the homeserver to push to `pushkey` through the Matrix push
    /// gateway at `gateway_url`. Pushes carry only event and room IDs, so
    /// message contents never pass through the gateway; the device fetches
    /// and decrypts them itself.
    pub async fn set_pusher(&self, pushkey: &str, gateway_url: &str, device_name: &str) -> Result<()> {
        use matrix_sdk::ruma::api::client::push::{PusherIds, PusherInit, PusherKind};
        use matrix_sdk::ruma::push::{HttpPusherData, PushFormat};
        let mut data = HttpPusherData::new(gateway_url.to_owned());
        data.format = Some(PushFormat::EventIdOnly);
        let pusher = PusherInit {
            ids: PusherIds::new(pushkey.to_owned(), PUSHER_APP_ID.to_owned()),
            kind: PusherKind::Http(data),
            app_display_name: DEVICE_NAME.to_owned(),
            device_display_name: device_name.to_owned(),
            profile_tag: None,
            lang: "en".to_owned(),
        };
        self.client.pusher().set(pusher.into(), false).await?;
        Ok(())
    }

    /// Stop pushes to `pushkey`.
    pub async fn remove_pusher(&self, pushkey: &str) -> Result<()> {
        use matrix_sdk::ruma::api::client::push::PusherIds;
        let ids = PusherIds::new(pushkey.to_owned(), PUSHER_APP_ID.to_owned());
        self.client.pusher().delete(ids).await?;
        Ok(())
    }

    async fn notification_settings(&self) -> &NotificationSettings {
        self.notification_settings.get_or_init(|| self.client.notification_settings()).await
    }

    fn joined_room(&self, room_id: &str) -> Result<matrix_sdk::Room> {
        let id = matrix_sdk::ruma::OwnedRoomId::try_from(room_id)?;
        self.client.get_room(&id).ok_or_else(|| Error::UnknownRoom(room_id.to_owned()))
    }

    /// The joined channels of a server, from the latest server list.
    fn server_rooms(&self, space_id: &str) -> Vec<matrix_sdk::Room> {
        let ids: Vec<String> = self
            .servers
            .borrow()
            .servers
            .iter()
            .filter(|s| s.space_id == space_id)
            .flat_map(|s| s.all_channels().filter(|c| c.joined).map(|c| c.room_id.clone()).collect::<Vec<_>>())
            .collect();
        ids.iter().filter_map(|id| self.joined_room(id).ok()).collect()
    }

    /// Set when a room notifies: every message, mentions only, or never.
    pub async fn set_notify_level(&self, room_id: &str, level: NotifyLevel) -> Result<()> {
        let room = self.joined_room(room_id)?;
        // In a server with a level of its own, the channel keeps a rule
        // either way, or the server's level would come back over it.
        let in_leveled_server = {
            let levels = self.server_levels_with_defaults().await;
            self.servers.borrow().servers.iter().any(|s| {
                levels.contains_key(&s.space_id) && s.all_channels().any(|c| c.room_id == room_id)
            })
        };
        let settings = self.notification_settings().await;
        crate::notifications::set_room_level(settings, &room, level, in_leveled_server).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Levels chosen for whole servers, counting ones set here that sync
    /// hasn't brought back yet.
    async fn server_levels(&self) -> std::collections::BTreeMap<String, NotifyLevel> {
        let mut levels = crate::notifications::server_levels(&self.client).await;
        let mut written = self.written_server_levels.lock().unwrap();
        written.retain(|id, level| levels.get(id) != Some(level));
        levels.extend(written.iter().map(|(id, level)| (id.clone(), *level)));
        levels
    }

    /// [`Self::server_levels`], and for the servers not chosen for, the
    /// level their owners set as the default.
    async fn server_levels_with_defaults(&self) -> std::collections::BTreeMap<String, NotifyLevel> {
        let mut levels = self.server_levels().await;
        let spaces: Vec<String> = self.servers.borrow().servers.iter().map(|s| s.space_id.clone()).collect();
        for space in spaces {
            if let Some(level) = self.looks.get(&space).and_then(|l| l.default_notify) {
                levels.entry(space).or_insert(level);
            }
        }
        levels
    }

    /// Set every joined channel of a server to `level`, Discord's server mute.
    pub async fn set_server_notify_level(&self, space_id: &str, level: NotifyLevel) -> Result<()> {
        let settings = self.notification_settings().await;
        crate::notifications::set_server_level(&self.client, space_id, level).await?;
        self.written_server_levels.lock().unwrap().insert(space_id.to_owned(), level);
        for room in self.server_rooms(space_id) {
            crate::notifications::set_room_level(settings, &room, level, true).await?;
        }
        self.refresh_servers().await;
        Ok(())
    }

    /// The homeserver's limits: uploads, messages and streams.
    pub async fn limits(&self) -> crate::limits::Limits {
        crate::limits::fetch(&self.client).await
    }

    /// What DMs and group rooms notify for by default, and keywords; see
    /// [`crate::notifications::NotifyDefaults`].
    pub async fn notify_defaults(&self) -> crate::notifications::NotifyDefaults {
        crate::notifications::defaults(self.notification_settings().await).await
    }

    pub async fn set_default_notify_level(&self, direct: bool, level: NotifyLevel) -> Result<()> {
        crate::notifications::set_default_level(&self.client, self.notification_settings().await, direct, level).await?;
        self.refresh_servers().await;
        Ok(())
    }

    pub async fn set_notify_keywords(&self, keywords: &[String]) -> Result<()> {
        crate::notifications::set_keywords(&self.client, self.notification_settings().await, keywords).await
    }

    /// Mark a room read up to its newest message.
    pub async fn mark_read(&self, room_id: &str) -> Result<()> {
        let room = self.joined_room(room_id)?;
        crate::notifications::mark_room_read(&self.client, &room, self.privacy.receipt(room.room_id())).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Flag a room unread by hand (MSC2867), as Element does: it shows as
    /// unread on every device till it's read again.
    pub async fn mark_unread(&self, room_id: &str) -> Result<()> {
        self.joined_room(room_id)?.set_unread_flag(true).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Mark every unread channel of a server read.
    pub async fn mark_server_read(&self, space_id: &str) -> Result<()> {
        for room in self.server_rooms(space_id) {
            let unread = room.num_unread_messages() > 0 || room.is_marked_unread();
            if unread || room.unread_notification_counts().notification_count > 0 {
                crate::notifications::mark_room_read(&self.client, &room, self.privacy.receipt(room.room_id())).await?;
            }
        }
        self.refresh_servers().await;
        Ok(())
    }

    /// Passes the messages push rules say should notify to
    /// [`Session::notifications`] once live, or keeps them for
    /// [`Session::background_check`] when nothing listens.
    async fn register_notification_handler(&self) {
        use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedTimelineEvent;

        if self.notification_handler.swap(true, Ordering::SeqCst) {
            return;
        }
        let state = self.notify.clone();
        let follows = self.follows.clone();
        self.client
            .register_notification_handler(move |notification, room, client| {
                let state = state.clone();
                let follows = follows.clone();
                async move {
                    let live = state.live.load(Ordering::SeqCst);
                    // Aside from sync: an encrypted message's notification
                    // may wait for its key, which sync brings.
                    let describing = Describing::new(&state);
                    tokio::spawn(async move {
                        let _describing = describing;
                        let highlight = notification.actions.iter().any(|a| a.is_highlight());
                        // Encrypted, the rules couldn't tell a mention yet.
                        let encrypted = match &notification.event {
                            RawAnySyncOrStrippedTimelineEvent::Sync(raw) => {
                                let kind = raw.get_field::<String>("type").ok().flatten();
                                kind.as_deref() == Some("m.room.encrypted")
                            }
                            RawAnySyncOrStrippedTimelineEvent::Stripped(_) => false,
                        };
                        // Mentions from the catch-up sync still belong in the inbox.
                        if !live && !highlight && !encrypted {
                            return;
                        }
                        let Some(n) = crate::notifications::describe(&client, &room, &notification).await else {
                            return;
                        };
                        if n.event_id.as_deref().is_some_and(|id| !state.first_time(id)) {
                            return;
                        }
                        // Seen already, here or elsewhere: no notification,
                        // and no mention for the inbox either.
                        if !n.invite && crate::notifications::read_past(&room, &n).await {
                            return;
                        }
                        if n.highlight && !n.invite {
                            state.mentions.record(&client, n.clone()).await;
                            if let Some(root) = n.thread_root.as_deref().and_then(|r| matrix_sdk::ruma::OwnedEventId::try_from(r).ok())
                                && let Err(e) = follows.joined(&room, &root).await
                            {
                                debug!(%root, "couldn't follow a thread we're mentioned in: {e}");
                            }
                        }
                        // A reply in a thread we don't follow, mentions aside.
                        if let Some(root) = &n.thread_root
                            && !n.highlight
                            && !n.vip
                            && follows.overrules(&room, root, true).await
                        {
                            return;
                        }
                        deliver(&state, &client, n, live).await;
                    });
                }
            })
            .await;

        // Replies in threads we follow notify where the push rules said
        // not to, as in a channel set to mentions only (not a muted one).
        let state = self.notify.clone();
        let follows = self.follows.clone();
        self.client.add_event_handler(
            move |event: matrix_sdk::ruma::events::room::message::OriginalSyncRoomMessageEvent,
                  raw: matrix_sdk::event_handler::RawEvent,
                  actions: Vec<matrix_sdk::ruma::push::Action>,
                  room: matrix_sdk::Room,
                  client: Client| {
                let state = state.clone();
                let follows = follows.clone();
                async move {
                    use matrix_sdk::ruma::events::room::message::Relation;
                    let Some(Relation::Thread(thread)) = &event.content.relates_to else { return };
                    let live = state.live.load(Ordering::SeqCst);
                    if !live || actions.iter().any(|a| a.should_notify()) || Some(&*event.sender) == client.user_id() {
                        return;
                    }
                    if !follows.overrules(&room, thread.event_id.as_str(), false).await
                        || !state.first_time(event.event_id.as_str())
                    {
                        return;
                    }
                    let settings = client.notification_settings().await;
                    if crate::notifications::room_level(&settings, &room).await == NotifyLevel::Mute {
                        return;
                    }
                    let raw = matrix_sdk::ruma::serde::Raw::from_json(raw.0);
                    let describing = Describing::new(&state);
                    tokio::spawn(async move {
                        let _describing = describing;
                        if let Some(n) = crate::notifications::describe_event(&client, &room, &raw, false).await
                            && !crate::notifications::read_past(&room, &n).await
                        {
                            deliver(&state, &client, n, live).await;
                        }
                    });
                }
            },
        );

        // Messages to read aloud: the rooms being read, and `/tts` ones.
        let state = self.notify.clone();
        self.client.add_event_handler(
            move |event: matrix_sdk::ruma::events::room::message::OriginalSyncRoomMessageEvent,
                  raw: matrix_sdk::event_handler::RawEvent,
                  room: matrix_sdk::Room,
                  client: Client| {
                let state = state.clone();
                async move {
                    use matrix_sdk::ruma::events::room::message::Relation;
                    if !state.live.load(Ordering::SeqCst)
                        || matches!(event.content.relates_to, Some(Relation::Replacement(_)))
                        || state.spoken.receiver_count() == 0
                    {
                        return;
                    }
                    let json = serde_json::from_str::<serde_json::Value>(raw.0.get()).unwrap_or_default();
                    let tts = crate::read_aloud::is_tts(&json["content"]);
                    // Our own messages aren't read back to us, but for
                    // `/tts` ones: those everyone there hears, us too.
                    let ours = Some(&*event.sender) == client.user_id();
                    if ours && !tts || !tts && !crate::read_aloud::reading(room.room_id().as_str()) {
                        return;
                    }
                    let raw = matrix_sdk::ruma::serde::Raw::from_json(raw.0);
                    let Some(n) = crate::notifications::describe_event_from(&client, &room, &raw, false, ours).await
                    else {
                        return;
                    };
                    let _ = state.spoken.send(crate::read_aloud::Spoken {
                        room_id: n.room_id,
                        event_id: event.event_id.to_string(),
                        sender_id: n.sender_id,
                        sender_name: n.sender_name,
                        body: n.body,
                        room_name: n.room_name,
                        is_direct: n.is_direct,
                        tts,
                    });
                }
            },
        );

        // Reactions to our messages, for those who want to hear of them;
        // push rules can't pick them out (see reaction_notifications).
        let state = self.notify.clone();
        self.client.add_event_handler(
            move |event: matrix_sdk::ruma::events::reaction::OriginalSyncReactionEvent,
                  raw: matrix_sdk::event_handler::RawEvent,
                  room: matrix_sdk::Room,
                  client: Client| {
                let state = state.clone();
                async move {
                    let live = state.live.load(Ordering::SeqCst);
                    if !live || Some(&*event.sender) == client.user_id() || !state.first_time(event.event_id.as_str()) {
                        return;
                    }
                    let shortcode = serde_json::from_str::<serde_json::Value>(raw.0.get()).ok().and_then(|json| {
                        json["content"]["shortcode"]
                            .as_str()
                            .or_else(|| json["content"]["com.beeper.reaction.shortcode"].as_str())
                            .map(str::to_owned)
                    });
                    let describing = Describing::new(&state);
                    tokio::spawn(async move {
                        let _describing = describing;
                        let relation = event.content.relates_to;
                        if let Some(n) = crate::reaction_notifications::describe(
                            &client,
                            &room,
                            &event.sender,
                            &relation.key,
                            shortcode.as_deref(),
                            relation.event_id,
                            event.origin_server_ts.0.into(),
                        )
                        .await
                        {
                            deliver(&state, &client, n, live).await;
                        }
                    });
                }
            },
        );

        // Answers to what we posted (a group joined, a checklist ticked, a
        // poll we voted in ended); push rules can't pick them out either.
        let state = self.notify.clone();
        self.client.add_event_handler(
            move |raw: matrix_sdk::ruma::serde::Raw<matrix_sdk::ruma::events::AnySyncTimelineEvent>,
                  room: matrix_sdk::Room| {
                let state = state.clone();
                async move {
                    let live = state.live.load(Ordering::SeqCst);
                    let kind = raw.get_field::<String>("type").ok().flatten().unwrap_or_default();
                    let id = raw.get_field::<String>("event_id").ok().flatten().unwrap_or_default();
                    if !live || !crate::responses::may_be(&kind) || !state.first_time(&id) {
                        return;
                    }
                    let Ok(event) = serde_json::from_str::<serde_json::Value>(raw.json().get()) else { return };
                    let describing = Describing::new(&state);
                    tokio::spawn(async move {
                        let _describing = describing;
                        if let Some(n) = crate::responses::describe(&room, &event).await {
                            deliver(&state, &room.client(), n, live).await;
                        }
                    });
                }
            },
        );

        // Disappearing messages of ours to delete when they're due, and
        // view-once ones of ours that someone opened.
        self.client.add_event_handler(
            move |raw: matrix_sdk::ruma::serde::Raw<matrix_sdk::ruma::events::AnySyncTimelineEvent>,
                  room: matrix_sdk::Room| async move {
                let text = raw.json().get();
                let ours = text.contains(crate::disappearing::AFTER);
                let opened = text.contains(crate::disappearing::VIEWED);
                if !ours && !opened {
                    return;
                }
                let Ok(event) = serde_json::from_str::<serde_json::Value>(text) else { return };
                if ours {
                    crate::disappearing::noted(&room.client(), &room, &event).await;
                }
                if event["type"] == crate::disappearing::VIEWED {
                    tokio::spawn(async move { crate::disappearing::viewed(&room, &event).await });
                }
            },
        );

        // Someone knocking where we can let them in: the push rules keep
        // membership changes quiet, so it's told here.
        let state = self.notify.clone();
        self.client.add_event_handler(
            move |event: matrix_sdk::ruma::events::room::member::OriginalSyncRoomMemberEvent,
                  room: matrix_sdk::Room| {
                let state = state.clone();
                async move {
                    use matrix_sdk::ruma::events::room::member::MembershipState;
                    let live = state.live.load(Ordering::SeqCst);
                    if !live
                        || event.content.membership != MembershipState::Knock
                        || room.state() != matrix_sdk::RoomState::Joined
                        || !state.first_time(event.event_id.as_str())
                    {
                        return;
                    }
                    let client = room.client();
                    let describing = Describing::new(&state);
                    tokio::spawn(async move {
                        let _describing = describing;
                        if let Some(n) = crate::notifications::describe_knock(
                            &room,
                            &event.sender,
                            event.event_id.as_str(),
                            event.origin_server_ts.0.into(),
                        )
                        .await
                        {
                            deliver(&state, &client, n, live).await;
                        }
                    });
                }
            },
        );
    }

    /// Asks again about servers whose rooms weren't all described, when
    /// their wait is up, rather than at the next sync, which on a quiet
    /// account is half a minute away.
    async fn retry_hierarchies(&self) {
        loop {
            tokio::time::sleep(Duration::from_secs(1)).await;
            // Not while they're being asked: each stays due until its own
            // answer comes, and the whole list was built again every second
            // for as long as the slowest took.
            if self.hierarchy_fetching.load(Ordering::SeqCst) {
                continue;
            }
            // Only servers on the list: one we've left (its hierarchy still
            // cached) is never asked about again, so it stayed due and the
            // whole list was built again every second.
            let listed: BTreeSet<String> = self.servers.borrow().servers.iter().map(|s| s.space_id.clone()).collect();
            let due = self
                .hierarchy
                .lock()
                .unwrap()
                .iter()
                .any(|(id, h)| listed.contains(id) && h.stale(&h.signature));
            if due {
                self.refresh_changed_servers().await;
            }
        }
    }

    /// The server `space_id` was opened: what we know of the channels we
    /// haven't joined there is asked about again, unless it's fresh.
    pub fn server_opened(&self, space_id: &str) {
        if let Some(h) = self.hierarchy.lock().unwrap().get_mut(space_id)
            && h.fetched.elapsed() >= HIERARCHY_OPENED_AGE
        {
            h.wanted = true;
        }
    }

    /// The hierarchies kept from the last run, as old as can be, so
    /// they're shown at once and asked about again in the background.
    async fn load_hierarchies(&self) {
        let bytes = match self.client.state_store().get_custom_value(HIERARCHY_STORE_KEY).await {
            Ok(Some(bytes)) => bytes,
            Ok(None) => return,
            Err(e) => return warn!("kept hierarchies unavailable: {e}"),
        };
        let stored: HashMap<String, StoredHierarchy> = match serde_json::from_slice(&bytes) {
            Ok(stored) => stored,
            Err(e) => return warn!("kept hierarchies unreadable: {e}"),
        };
        let long_ago = std::time::Instant::now().checked_sub(HIERARCHY_MAX_AGE).unwrap_or_else(std::time::Instant::now);
        let mut cache = self.hierarchy.lock().unwrap();
        for (space_id, h) in stored {
            cache.entry(space_id).or_insert(Hierarchy {
                signature: h.signature,
                rooms: h.rooms,
                complete: h.complete,
                missing: h.missing,
                fetched: long_ago,
                tries: 0,
                wanted: false,
            });
        }
    }

    fn hierarchy_rooms(&self) -> Vec<RoomSnapshot> {
        self.hierarchy.lock().unwrap().values().flat_map(|h| h.rooms.iter().cloned()).collect()
    }

    /// Servers whose rooms the homeserver listed in full.
    fn listed_servers(&self) -> BTreeSet<String> {
        let cache = self.hierarchy.lock().unwrap();
        cache.iter().filter(|(_, h)| h.complete).map(|(id, _)| id.clone()).collect()
    }

    /// Being added to a private channel or category of a server we're in
    /// is an invite: accept it ourselves, as Discord would just show it.
    fn let_in(&self, all: &ServerList, list: &mut ServerList) {
        let ours: BTreeSet<&str> = all
            .servers
            .iter()
            .flat_map(|s| {
                s.all_channels()
                    .map(|c| c.room_id.as_str())
                    .chain(s.categories.iter().map(|c| c.space_id.as_str()))
            })
            .collect();
        // A role's room, which a role we were given comes with.
        let role_rooms = self.roles.role_rooms(all.servers.iter().map(|s| s.space_id.as_str()));
        let (mine, others): (Vec<_>, Vec<_>) = std::mem::take(&mut list.invites)
            .into_iter()
            .partition(|i| ours.contains(i.room_id.as_str()) || role_rooms.contains_key(&i.room_id));
        list.invites = others;
        for invite in mine {
            if !self.letting_in.lock().unwrap().insert(invite.room_id.clone()) {
                continue;
            }
            let client = self.client.clone();
            let letting_in = self.letting_in.clone();
            let server = role_rooms.get(&invite.room_id).cloned();
            tokio::spawn(async move {
                let result = match &server {
                    Some(server) => crate::roles::take_role(&client, server, &invite.room_id).await,
                    None => let_in(&client, &invite.room_id, invite.kind == crate::model::spaces::RoomKind::Space).await,
                };
                if let Err(e) = result {
                    warn!(room_id = %invite.room_id, "couldn't accept being added: {e}");
                }
                letting_in.lock().unwrap().remove(&invite.room_id);
            });
        }
    }

    /// Builds the server list again, reading every room, and waits till
    /// the list shown has it: for things done here, which may have changed
    /// any room and whose callers go on to look at the list.
    ///
    /// Everything that changes the list asks for a build (each sync
    /// response, room updates, joins…), often several at once, and builds
    /// go one at a time: asks that pile up while one runs are built once
    /// more, together, not once each.
    async fn refresh_servers(&self) {
        self.snapshots_changed.lock().unwrap().all = true;
        let ticket = self.refresh_ticket();
        self.drive_refreshes().await;
        let mut covered = self.refresh_covered.subscribe();
        // Built by whoever was building when this asked; it goes on till
        // every ask is covered.
        let _ = covered.wait_for(|covered| *covered >= ticket).await;
    }

    /// [`Session::refresh_servers`] without waiting for a build that's
    /// already under way elsewhere: for sync and what follows it, which
    /// mustn't hold up on a build that may itself be waiting on sync.
    async fn refresh_all_servers_soon(&self) {
        self.snapshots_changed.lock().unwrap().all = true;
        self.refresh_ticket();
        self.drive_refreshes().await;
    }

    /// As [`Session::refresh_all_servers_soon`], reading again only the
    /// rooms sync has brought something for since the last build.
    async fn refresh_changed_servers(&self) {
        self.refresh_ticket();
        self.drive_refreshes().await;
    }

    /// Numbers an ask for a build; a build that starts after this covers it.
    fn refresh_ticket(&self) -> u64 {
        self.refresh_asked.fetch_add(1, Ordering::SeqCst) + 1
    }

    /// Builds till every ask so far is covered, unless a build is already
    /// running, whose builder then does it. Nobody waits for the lock: a
    /// builder can be waiting on the store or on sync, and those asking may
    /// be what it waits on.
    async fn drive_refreshes(&self) {
        loop {
            let Ok(_one) = self.refreshing.try_lock() else { return };
            loop {
                let covers = self.refresh_asked.load(Ordering::SeqCst);
                if *self.refresh_covered.borrow() >= covers {
                    break;
                }
                self.build_servers().await;
                self.refresh_covered.send_modify(|covered| *covered = (*covered).max(covers));
            }
            drop(_one);
            // An ask that came as the last build finished, while its
            // builder still held the lock, is built for here.
            if *self.refresh_covered.borrow() >= self.refresh_asked.load(Ordering::SeqCst) {
                return;
            }
        }
    }

    /// Removes temporary channels whose time is up, where we may (they're
    /// already off everyone's list), and builds the list again when the next
    /// one ends, so it goes on time.
    fn tend_temporary_channels(&self, local: &[miscord_model::spaces::RoomSnapshot]) {
        let now = crate::tokens::now_ms();
        for (space, channel) in crate::snapshot::expired(local, now) {
            if !self.ending.lock().unwrap().insert(channel.clone()) {
                continue;
            }
            let (client, ending) = (self.client.clone(), self.ending.clone());
            tokio::spawn(async move {
                if let Err(e) = crate::servers::end_temporary(&client, &space, &channel).await {
                    warn!(%channel, "couldn't remove a temporary channel: {e}");
                }
                ending.lock().unwrap().remove(&channel);
            });
        }
        let Some(next) = crate::snapshot::next_expiry(local, now) else { return };
        {
            let mut wake = self.expiry_wake.lock().unwrap();
            if wake.is_some_and(|at| at <= next && at > now) {
                return;
            }
            *wake = Some(next);
        }
        let (wake, ready) = (self.expiry_wake.clone(), self.hierarchy_ready.clone());
        tokio::spawn(async move {
            tokio::time::sleep(std::time::Duration::from_millis(next.saturating_sub(now) + 500)).await;
            {
                let mut wake = wake.lock().unwrap();
                if *wake != Some(next) {
                    return;
                }
                *wake = None;
            }
            ready.notify_one();
        });
    }

    async fn build_servers(&self) {
        let changed = {
            let mut changed = self.snapshots_changed.lock().unwrap();
            // Everything now and then regardless, in case something that
            // matters came in a way not followed.
            let whole = changed.all || changed.whole_at.is_none_or(|at| at.elapsed() >= READ_ALL_ROOMS_EVERY);
            let rooms = std::mem::take(&mut changed.rooms);
            changed.all = false;
            if whole {
                changed.whole_at = Some(std::time::Instant::now());
            }
            (!whole).then_some(rooms)
        };
        let mut kept = std::mem::take(&mut *self.snapshots_kept.lock().unwrap());
        let settings = self.notification_settings().await;
        let started = std::time::Instant::now();
        let mut local = local_snapshots_kept(&self.client, settings, &mut kept, changed.as_ref()).await;
        *self.snapshots_kept.lock().unwrap() = kept;
        // Chat apps' own settings: one off the rail has its spaces left out.
        let apps = self.chat_apps.get(&self.client).await;
        self.chat_apps.before_list(&apps, &mut local);
        debug!(
            rooms = local.len(),
            read = changed.as_ref().map_or(local.len(), |c| c.len().min(local.len())),
            took = ?started.elapsed(),
            "rooms read for the server list"
        );
        self.tend_temporary_channels(&local);
        // Hidden rooms count towards noticing a change, or a new channel
        // nobody's told us about yet would never be looked up.
        let all = build_list(local.clone(), &self.hierarchy_rooms(), &BTreeSet::new());

        // Ask the server about rooms we haven't joined, once per change to a
        // server's room set, so unjoined channels show their real names.
        let stale: Vec<(String, Vec<String>)> = {
            let cache = self.hierarchy.lock().unwrap();
            all.servers
                .iter()
                .map(|s| (s.space_id.clone(), signature(s)))
                .filter(|(id, sig)| cache.get(id).is_none_or(|h| h.stale(sig)))
                .collect()
        };
        // Asked in the background: a slow homeserver (matrix.org takes a
        // while over a space on another) holds up neither the list, shown
        // at once with what's known, nor whatever refreshed it. It's built
        // again when they come, by [Session::follow_hierarchies].
        if !stale.is_empty() && !self.hierarchy_fetching.swap(true, Ordering::SeqCst) {
            let (client, cache, fetching, ready) = (
                self.client.clone(),
                self.hierarchy.clone(),
                self.hierarchy_fetching.clone(),
                self.hierarchy_ready.clone(),
            );
            let local = local.clone();
            tokio::spawn(async move {
                let known: BTreeSet<&str> = local.iter().map(|r| r.room_id.as_str()).collect();
                for (space_id, sig) in &stale {
                    let (mut rooms, complete) = hierarchy(&client, space_id).await.unwrap_or_else(|e| {
                        warn!(%space_id, "space hierarchy unavailable: {e}");
                        (Vec::new(), false)
                    });
                    let mut cache = cache.lock().unwrap();
                    // Not all of it this time: what we knew of the rest stays.
                    if !complete && let Some(before) = cache.get(space_id) {
                        let have: BTreeSet<String> = rooms.iter().map(|r| r.room_id.clone()).collect();
                        rooms.extend(before.rooms.iter().filter(|r| !have.contains(&r.room_id)).cloned());
                    }
                    let described: BTreeSet<&str> = rooms.iter().map(|r| r.room_id.as_str()).collect();
                    let missing =
                        sig.iter().any(|id| !known.contains(id.as_str()) && !described.contains(id.as_str()));
                    // Asked again about the same rooms: the next wait is longer.
                    let tries = cache.get(space_id).filter(|h| &h.signature == sig).map_or(0, |h| h.tries + 1);
                    let entry = Hierarchy {
                        signature: sig.clone(),
                        rooms,
                        complete,
                        missing,
                        fetched: std::time::Instant::now(),
                        tries,
                        wanted: false,
                    };
                    cache.insert(space_id.clone(), entry);
                }
                {
                    // Record the room set as it looks with the hierarchy merged
                    // in, so newly named sub-spaces don't trigger another fetch.
                    let mut cache = cache.lock().unwrap();
                    let known: Vec<RoomSnapshot> = cache.values().flat_map(|h| h.rooms.iter().cloned()).collect();
                    let all = build_list(local, &known, &BTreeSet::new());
                    for server in &all.servers {
                        if let Some(h) = cache.get_mut(&server.space_id) {
                            h.signature = signature(server);
                        }
                    }
                }
                save_hierarchies(&client, &cache).await;
                fetching.store(false, Ordering::SeqCst);
                ready.notify_one();
            });
        }
        let mut list = build_list(local, &self.hierarchy_rooms(), &self.listed_servers());

        // Sliding sync doesn't bring servers' looks; the cache has them.
        let spaces: Vec<String> = list.servers.iter().map(|s| s.space_id.clone()).collect();
        self.looks.fill(&self.client, &spaces).await;
        self.roles.fill(&self.client, &spaces).await;
        self.lift_expired_timeouts(&spaces).await;
        for server in &mut list.servers {
            if let Some(look) = self.looks.get(&server.space_id) {
                server.banner_url = look.banner_url;
                server.accent_color = look.accent_color;
                server.welcome_channel = look.welcome_channel;
                server.tagline = look.tagline;
                server.has_guide = look.guide.is_some();
            }
        }

        let mut levels = self.server_levels().await;
        for server in &list.servers {
            if let Some(level) = self.looks.get(&server.space_id).and_then(|l| l.default_notify) {
                levels.entry(server.space_id.clone()).or_insert(level);
            }
        }
        crate::notifications::follow_server_levels(&self.client, self.notification_settings().await, &mut list, &levels)
            .await;

        // Follow a status chosen on another device: on the side, as the
        // homeserver may hold it up (it limits how often presence is said),
        // and the list mustn't wait for it.
        let (presence, client) = (self.presence.clone(), self.client.clone());
        tokio::spawn(async move {
            if let Err(e) = presence.apply(&client).await {
                debug!("couldn't set presence: {e}");
            }
        });
        list.invites = invites(&self.client).await;
        self.let_in(&all, &mut list);
        self.apply_pins(&mut list).await;
        self.chat_apps.after_list(&apps, &mut list);
        let (receipts, typing) = self.chat_apps.kept_private(&apps);
        self.privacy.keep_private(receipts, typing);
        crate::dms::apply(&mut list, &self.closed_dms.get(&self.client).await);
        if let Some(me) = self.client.user_id() {
            let ours = self.friends.get(&self.client).await;
            list.friends = crate::friends::friends(&self.client, &self.room_state, me.as_str(), &ours, &list);
        }
        self.servers.send_if_modified(|current| {
            let changed = *current != list;
            *current = list;
            changed
        });
    }

    /// Sync until the client is logged out. A dropped connection or a
    /// failing server doesn't end it: it reports
    /// [`SyncState::Reconnecting`] and tries again, waiting longer each time.
    ///
    /// Uses sliding sync when the server offers it, so the room list arrives
    /// without downloading every room first; otherwise `/sync`.
    pub async fn sync(&self, on_state: impl Fn(SyncState) + Send + Sync) -> Result<()> {
        if self.syncing.swap(true, Ordering::SeqCst) {
            return Ok(());
        }
        let _guard = SyncingGuard(&self.syncing);
        let backoff = Backoff::new();
        self.notify.live.store(false, Ordering::SeqCst);
        self.register_notification_handler().await;
        self.register_presence_handler();
        // Each chat app's spaces, so its chats go where its settings say
        // from the start.
        let (client, chat_apps) = (self.client.clone(), self.chat_apps.clone());
        tokio::spawn(async move {
            let mut learned = false;
            for offered in crate::chat_bridges::offered(&client).await {
                match crate::chat_bridges::status(&client, &offered.id).await {
                    Ok(bridge) => learned |= learn_app_spaces(&client, &chat_apps, &bridge).await,
                    Err(e) => debug!(bridge = offered.id, "couldn't ask the bridge where our chats are: {e}"),
                }
            }
            if learned {
                debug!("chat apps' spaces learned");
            }
        });
        self.held.start(&self.client);
        crate::bots::load_vouched(&self.client).await;
        if !self.verification_handler.swap(true, Ordering::SeqCst) {
            crate::verification::receive(&self.client, self.verifications.clone());
        }
        if !self.tags_handler.swap(true, Ordering::SeqCst) {
            crate::user_tags::follow(&self.client, self.settings_changes.clone());
        }
        if !self.history_handler.swap(true, Ordering::SeqCst) {
            crate::history_share::follow(&self.client, self.history.clone());
        }
        // Whether this session can vouch for our others: only one holding
        // the account's keys can.
        if let Some(keys) = self.client.encryption().cross_signing_status().await {
            info!(
                master = keys.has_master,
                self_signing = keys.has_self_signing,
                user_signing = keys.has_user_signing,
                device = ?self.client.device_id(),
                "this session's cross-signing keys"
            );
        }
        tokio::select! {
            result = self.sync_inner(&backoff, &on_state) => result,
            () = self.follow_presence() => Ok(()),
            () = self.activity.run(&self.client, self.servers.subscribe(), self.room_state.clone()) => Ok(()),
            () = crate::activity::watch_sources(self.activity.clone()) => Ok(()),
            () = self.scrobbling.run(&self.client, &self.activity, &self.tag_keys) => Ok(()),
            () = self.follow_hierarchies() => Ok(()),
            () = crate::resume_sends::follow(self.client.clone()) => Ok(()),
            () = crate::calls::follow(self.client.clone(), self.calls.clone(), self.rings.clone()) => Ok(()),
            () = crate::voice_status::follow(self.client.clone(), self.voice_statuses.clone()) => Ok(()),
            () = crate::own_sounds::follow(self.client.clone(), self.own_sounds.clone()) => Ok(()),
            () = crate::dehydration::keep_fresh(self.client.clone()) => Ok(()),
            // Finishing would end sync, so it never does.
            () = async {
                crate::new_sessions::watch(self.client.clone(), self.data_dir.clone(), self.new_sessions.clone()).await;
                std::future::pending::<()>().await
            } => Ok(()),
            () = async {
                crate::identity::follow_handoffs(self.client.clone(), self.handoffs.clone()).await;
                std::future::pending::<()>().await
            } => Ok(()),
        }
    }

    /// Builds the list again whenever hierarchies asked for in the
    /// background come.
    async fn follow_hierarchies(&self) {
        loop {
            self.hierarchy_ready.notified().await;
            // What changed is the hierarchies, not the rooms we're in.
            self.refresh_changed_servers().await;
        }
    }

    async fn sync_inner(&self, backoff: &Backoff, on_state: &(impl Fn(SyncState) + Send + Sync)) -> Result<()> {
        let sliding = loop {
            match self.sliding_service().await {
                Ok(sliding) => break sliding,
                Err(e) if sync_error_is_fatal(&self.client, &e) => return Err(e.into()),
                Err(e) => self.wait_to_retry(&e, backoff, on_state).await,
            }
        };
        match sliding {
            Some(service) => {
                let _stop = StopOnDrop::new(&service);
                self.sync_sliding(&service, backoff, on_state).await
            }
            None => self.sync_v2(backoff, on_state).await,
        }
    }

    /// Keeps our presence as chosen, and asks after the people on screen
    /// every so often.
    async fn follow_presence(&self) {
        if let Err(e) = crate::profiles::follow_time_zone(&self.client).await {
            debug!("couldn't bring our time zone up to date: {e}");
        }
        loop {
            self.clear_expired_status().await;
            if let Err(e) = self.presence.apply(&self.client).await {
                debug!("couldn't set presence: {e}");
            }
            self.presence.refresh(&self.client).await;
            tokio::time::sleep(crate::presence::REFRESH_EVERY).await;
        }
    }

    /// Passes presence that `/sync` brings to [`Session::presence_changes`].
    fn register_presence_handler(&self) {
        if self.presence_handler.swap(true, Ordering::SeqCst) {
            return;
        }
        let presence = self.presence.clone();
        self.client.add_event_handler(move |event: matrix_sdk::ruma::events::presence::PresenceEvent| {
            let presence = presence.clone();
            async move { presence.handle_sync(&event) }
        });
        // What sync brings a room marks it changed for the server list,
        // which reads only those rooms again; account data that isn't a
        // room's (push rules, which rooms are DMs) may change any of them.
        let changed = self.snapshots_changed.clone();
        self.client.add_event_handler(move |_: Raw<AnySyncTimelineEvent>, room: matrix_sdk::Room| {
            changed.lock().unwrap().rooms.insert(room.room_id().to_string());
            async {}
        });
        let changed = self.snapshots_changed.clone();
        self.client.add_event_handler(move |_: Raw<AnySyncStateEvent>, room: matrix_sdk::Room| {
            changed.lock().unwrap().rooms.insert(room.room_id().to_string());
            async {}
        });
        let changed = self.snapshots_changed.clone();
        self.client.add_event_handler(
            move |_: Raw<matrix_sdk::ruma::events::AnyStrippedStateEvent>, room: matrix_sdk::Room| {
                changed.lock().unwrap().rooms.insert(room.room_id().to_string());
                async {}
            },
        );
        let changed = self.snapshots_changed.clone();
        self.client.add_event_handler(
            move |_: Raw<matrix_sdk::ruma::events::AnyRoomAccountDataEvent>, room: matrix_sdk::Room| {
                changed.lock().unwrap().rooms.insert(room.room_id().to_string());
                async {}
            },
        );
        let changed = self.snapshots_changed.clone();
        self.client.add_event_handler(move |_: Raw<matrix_sdk::ruma::events::AnyGlobalAccountDataEvent>| {
            changed.lock().unwrap().all = true;
            async {}
        });
        // Servers' looks and roles, whichever part of a sync response they
        // come in, and changes to who their admins are.
        use matrix_sdk::ruma::events::{AnySyncStateEvent, AnySyncTimelineEvent};
        use matrix_sdk::ruma::serde::Raw;
        let (looks, roles, supers) = (self.looks.clone(), self.roles.clone(), self.super_reactions.clone());
        let ticks = self.checklist_ticks.clone();
        let docs = self.docs_changed.clone();
        let profiles = self.profile_cache.clone();
        let room_state = self.room_state.clone();
        self.client.add_event_handler(move |event: Raw<AnySyncTimelineEvent>, room: matrix_sdk::Room| {
            let (looks, roles, supers, profiles) = (looks.clone(), roles.clone(), supers.clone(), profiles.clone());
            let (ticks, docs) = (ticks.clone(), docs.clone());
            let room_state = room_state.clone();
            async move {
                room_state.handle_event(room.room_id().as_str(), event.json().get());
                crate::bot_commands::handle_event(room.room_id().as_str(), event.json().get());
                profile_changed(&profiles, &room, event.json().get());
                let now = matrix_sdk::ruma::MilliSecondsSinceUnixEpoch::now().0.into();
                if let Some(reaction) = crate::super_reactions::parse(room.room_id().as_str(), event.json().get(), now) {
                    let _ = supers.send(reaction);
                }
                if let Some(ticked) = crate::checklists::ticked(room.room_id().as_str(), event.json().get()) {
                    let _ = ticks.send(ticked);
                }
                if let Some(changed) = crate::docs::changed(room.room_id().as_str(), event.json().get()) {
                    let _ = docs.send(changed);
                }
                looks.handle_event(room.room_id(), event.json().get());
                roles.handle_event(room.room_id(), event.json().get());
                if let Some(config) = roles.from_bridge(event.json().get()) {
                    tokio::spawn(crate::roles::apply_brought(room, config));
                } else if let Some(config) = roles.power_levels_changed(room.room_id(), event.json().get()) {
                    tokio::spawn(crate::roles::follow_power_levels(room, config));
                }
            }
        });
        // Answering DMs while we're out of office.
        let answered = crate::out_of_office::Answered::default();
        self.client.add_event_handler(move |event: Raw<AnySyncTimelineEvent>, room: matrix_sdk::Room| {
            let answered = answered.clone();
            async move {
                // Only messages are answered: the rest aren't parsed, nor
                // given a task each.
                if !event.json().get().contains("m.room.message") {
                    return;
                }
                if let Ok(json) = serde_json::from_str::<serde_json::Value>(event.json().get()) {
                    tokio::spawn(crate::out_of_office::handle(room, json, answered));
                }
            }
        });
        // Friends asking to join our game, and answers to our asks.
        let (activity, waits, friends) = (self.activity.clone(), self.join_waits.clone(), self.servers.subscribe());
        self.client.add_event_handler(move |event: Raw<AnySyncTimelineEvent>, room: matrix_sdk::Room| {
            let (activity, waits, friends) = (activity.clone(), waits.clone(), friends.clone());
            async move {
                let Some(me) = room.client().user_id().map(|u| u.to_string()) else { return };
                let now = crate::activity::now_ms();
                match crate::join::heard(event.json().get(), &me, now) {
                    Some(crate::join::Heard::Ask { from, app }) => {
                        let friend = friends.borrow().friends.iter().any(|f| {
                            f.user_id == from
                                && f.room_id == room.room_id().as_str()
                                && f.standing == crate::friends::Standing::Friends
                        });
                        if !friend {
                            return;
                        }
                        let secret = activity.rpc().join_secret(&app);
                        let mut content = serde_json::json!({ "app": app });
                        if let Some(secret) = secret {
                            content["secret"] = secret.into();
                        }
                        if let Err(e) = room.send_raw(crate::join::ANSWER, content).await {
                            debug!("couldn't answer an ask to join: {e}");
                        }
                    }
                    Some(crate::join::Heard::Answer { from, app, secret }) => waits.answered(&from, &app, secret),
                    None => {}
                }
            }
        });
        // Our settings, as another device of ours changes them.
        let settings = self.settings_changes.clone();
        let activity = self.activity.clone();
        self.client.add_event_handler(move |event: Raw<matrix_sdk::ruma::events::AnyGlobalAccountDataEvent>| {
            let (settings, activity) = (settings.clone(), activity.clone());
            async move {
                let Ok(Some(kind)) = event.get_field::<String>("type") else { return };
                // Another device's record, or what's shared, changed.
                if kind.starts_with(crate::activity::DEVICE_PREFIX) || kind == crate::activity::SETTINGS {
                    activity.wake();
                }
                // And the emoji we use most, kept where Element keeps them.
                if !kind.starts_with(SETTINGS_PREFIX) && kind != crate::recent_emoji::EVENT_TYPE {
                    return;
                }
                if let Ok(Some(content)) = event.get_field::<serde_json::Value>("content") {
                    let _ = settings.send((kind, content.to_string()));
                }
            }
        });
        let (looks, roles) = (self.looks.clone(), self.roles.clone());
        let servers = self.servers.subscribe();
        let profiles = self.profile_cache.clone();
        let room_state = self.room_state.clone();
        self.client.add_event_handler(move |event: Raw<AnySyncStateEvent>, room: matrix_sdk::Room| {
            let (looks, roles, servers, profiles) = (looks.clone(), roles.clone(), servers.clone(), profiles.clone());
            let room_state = room_state.clone();
            async move {
                room_state.handle_event(room.room_id().as_str(), event.json().get());
                crate::bot_commands::handle_event(room.room_id().as_str(), event.json().get());
                profile_changed(&profiles, &room, event.json().get());
                looks.handle_event(room.room_id(), event.json().get());
                roles.handle_event(room.room_id(), event.json().get());
                if let Some(config) = roles.from_bridge(event.json().get()) {
                    tokio::spawn(crate::roles::apply_brought(room, config));
                } else if let Some(config) = roles.power_levels_changed(room.room_id(), event.json().get()) {
                    tokio::spawn(crate::roles::follow_power_levels(room, config));
                } else if own_join(&room, event.json().get()) {
                    tokio::spawn(keep_server_look(room, servers));
                }
            }
        });
    }

    /// Once the rooms are in, pages back through recent history in the
    /// background so search finds older messages, encrypted ones included,
    /// and moves our profile's old field names. Once per session.
    fn start_search_sweep(&self) {
        if !self.profile_moved.swap(true, Ordering::SeqCst) {
            self.restore_server_looks();
            let client = self.client.clone();
            tokio::spawn(async move {
                if let Err(e) = crate::profiles::migrate(&client).await {
                    warn!("couldn't move old profile fields: {e}");
                }
                if let Err(e) = crate::profiles::refresh_worn_tag(&client).await {
                    warn!("couldn't refresh the server tag we wear: {e}");
                }
                crate::discord_bridge::catch_up(&client).await;
                if let Err(e) = crate::notify_rules::ensure(&client).await {
                    warn!("couldn't set what notifies: {e}");
                }
            });
            // What we sent that's to disappear goes when it's due, for as
            // long as the session lasts.
            let weak = self.client.downgrade();
            tokio::spawn(async move {
                loop {
                    let Some(client) = weak.get() else { break };
                    crate::disappearing::sweep(&client, crate::calls::now_ms()).await;
                    drop(client);
                    tokio::time::sleep(Duration::from_secs(20)).await;
                }
            });
        }
        if self.search_sweep.swap(true, Ordering::SeqCst) {
            return;
        }
        let client = self.client.clone();
        tokio::spawn(async move {
            if let Some(cache) = client.event_cache() {
                cache.run_search_backfill(SearchBackfillStrategy::Foreground).await;
            }
        });
    }

    /// Searches messages in `room_ids`, or every joined room when it's empty.
    pub fn search(&self, query: &str, room_ids: &[String], filters: crate::search::SearchFilters) -> Search {
        let rooms = if room_ids.is_empty() {
            self.client.joined_rooms()
        } else {
            room_ids
                .iter()
                .filter_map(|id| matrix_sdk::ruma::OwnedRoomId::try_from(id.as_str()).ok())
                .filter_map(|id| self.client.get_room(&id))
                .filter(|r| r.state() == matrix_sdk::RoomState::Joined)
                .collect()
        };
        Search::new(&self.client, query, rooms, filters)
    }

    /// Stop using sliding sync even where the server offers it; for tests.
    /// Takes effect if called before the first sync.
    pub fn disable_sliding_sync(&self) {
        let _ = self.sliding.set(None);
    }

    /// Whether this session syncs with sliding sync, once the first sync has
    /// found out.
    pub fn uses_sliding_sync(&self) -> Option<bool> {
        self.sliding.get().map(Option::is_some)
    }

    /// The sliding sync service, or `None` if the server doesn't offer it.
    /// Asks the server once; an error (say, offline) is asked again next time.
    async fn sliding_service(&self) -> Result<Option<Arc<SyncService>>, matrix_sdk::Error> {
        let service = self
            .sliding
            .get_or_try_init(|| async {
                use matrix_sdk::ruma::api::FeatureFlag;
                let features = self.client.supported_versions().await?.features;
                let version = if features.contains(&FeatureFlag::Msc4186Stable) {
                    SlidingSyncVersion::Stable
                } else if features.contains(&FeatureFlag::Msc4186) {
                    SlidingSyncVersion::Unstable
                } else {
                    return Ok(None);
                };
                self.client.set_sliding_sync_version(version);
                if let Err(e) = std::fs::write(self.data_dir.join(SLIDING_SYNC_READY), b"") {
                    warn!("couldn't mark the store ready for sliding sync: {e}");
                }
                // Not its offline mode, which retries at once whenever the server
                // answers, however the request failed; `sync_sliding` waits.
                let service = SyncService::builder(self.client.clone()).build().await.map_err(
                    |e| match e {
                        matrix_sdk_ui::sync_service::Error::RoomList(
                            matrix_sdk_ui::room_list_service::Error::SlidingSync(e),
                        ) => e,
                        e => matrix_sdk::Error::UnknownError(e.into()),
                    },
                )?;
                Ok::<_, matrix_sdk::Error>(Some(Arc::new(service)))
            })
            .await?;
        Ok(service.clone())
    }

    async fn sync_sliding(
        &self,
        service: &SyncService,
        backoff: &Backoff,
        on_state: &impl Fn(SyncState),
    ) -> Result<()> {
        // The room list's state is set again after every response, the same
        // value or not, so it doubles as "a response arrived".
        let mut responses = service.room_list_service().state();
        let mut states = service.state();
        service.start().await;
        let updates = self.follow_room_updates();
        tokio::pin!(updates);
        let result = loop {
            tokio::select! {
                Some(state) = responses.next() => {
                    if matches!(state, RoomListState::SettingUp | RoomListState::Recovering | RoomListState::Running) {
                        if backoff.reset() {
                            on_state(SyncState::Connected);
                        }
                        // The first response caught up on what happened while
                        // we were away; only notify from here on.
                        self.notify.live.store(true, Ordering::SeqCst);
                        self.refresh_changed_servers().await;
                        self.start_search_sweep();
                    }
                }
                Some(state) = states.next() => match state {
                    ServiceState::Error(e) => {
                        if sliding_sync_error(&e).is_some_and(|e| sync_error_is_fatal(&self.client, e)) {
                            break Err(Error::Sync(e.to_string()));
                        }
                        self.wait_to_retry(&e, backoff, on_state).await;
                        service.start().await;
                    }
                    ServiceState::Terminated | ServiceState::Idle => break Ok(()),
                    ServiceState::Running | ServiceState::Offline => {}
                },
                () = &mut updates => {}
                () = self.wake.notified() => {
                    service.stop().await;
                    service.start().await;
                }
            }
        };
        service.stop().await;
        result
    }

    async fn sync_v2(&self, backoff: &Backoff, on_state: &impl Fn(SyncState)) -> Result<()> {
        let settings = SyncSettings::default();
        loop {
            match self.client.sync_once(settings.clone()).await {
                Ok(_) => break,
                Err(e) if sync_error_is_fatal(&self.client, &e) => return Err(e.into()),
                Err(e) => self.wait_to_retry(&e, backoff, on_state).await,
            }
        }
        if backoff.reset() {
            on_state(SyncState::Connected);
        }
        self.notify.live.store(true, Ordering::SeqCst);
        self.refresh_all_servers_soon().await;
        self.start_search_sweep();

        let updates = self.follow_room_updates();
        tokio::pin!(updates);
        loop {
            let sync = self.client.sync_with_result_callback(settings.clone(), |result| async move {
                match result {
                    Ok(_) => {
                        if backoff.reset() {
                            on_state(SyncState::Connected);
                        }
                        self.refresh_changed_servers().await;
                    }
                    Err(e) if sync_error_is_fatal(&self.client, &e) => return Err(e),
                    Err(e) => self.wait_to_retry(&e, backoff, on_state).await,
                }
                Ok(LoopCtrl::Continue)
            });
            tokio::select! {
                result = sync => {
                    result?;
                    return Ok(());
                }
                () = &mut updates => return Ok(()),
                // Dropping the request in flight, and asking again.
                () = self.wake.notified() => {}
            }
        }
    }

    async fn wait_to_retry(&self, e: &(dyn std::fmt::Display + Sync), backoff: &Backoff, on_state: &impl Fn(SyncState)) {
        let wait = backoff.next();
        warn!("sync failed, trying again in {wait:?}: {e}");
        on_state(SyncState::Reconnecting { error: e.to_string() });
        tokio::select! {
            () = tokio::time::sleep(wait) => {}
            () = self.retry.notified() => {}
        }
    }

    /// Rooms change between syncs too: a message we send shows in the DM
    /// list at once, a room's latest event is worked out after the sync
    /// response that brought it, and marking a room read updates it.
    async fn follow_room_updates(&self) {
        tokio::select! {
            () = self.room_updates() => {}
            () = self.retry_hierarchies() => {}
            () = self.room_state_filled() => {}
            () = self.read_here() => {}
        }
    }

    /// A room read here shows as read at once; see [`crate::read_here`].
    async fn read_here(&self) {
        loop {
            crate::read_here::CHANGED.notified().await;
            self.refresh_all_servers_soon().await;
        }
    }

    /// Room state asked for in the background came in.
    async fn room_state_filled(&self) {
        loop {
            self.room_state.filled().await;
            self.refresh_all_servers_soon().await;
        }
    }

    async fn room_updates(&self) {
        let mut updates = self.client.room_info_notable_update_receiver();
        loop {
            match updates.recv().await {
                // Updates without a reason are bookkeeping, some of it caused
                // by reading rooms for the refresh itself.
                Ok(update) if update.reasons.is_empty() => {}
                Ok(update) => {
                    self.snapshots_changed.lock().unwrap().rooms.insert(update.room_id.to_string());
                    // Let a burst of them settle into one refresh.
                    tokio::time::sleep(Duration::from_millis(150)).await;
                    while let Ok(update) = updates.try_recv() {
                        self.snapshots_changed.lock().unwrap().rooms.insert(update.room_id.to_string());
                    }
                    self.refresh_changed_servers().await;
                }
                Err(broadcast::error::RecvError::Lagged(_)) => {}
                Err(broadcast::error::RecvError::Closed) => return,
            }
        }
    }

    /// Join a server (space) and, Discord-style, its suggested channels.
    ///
    /// Needs [`Session::sync`] running, since the space's children arrive
    /// through sync. Channel joins that fail (say, an invite-only room) are
    /// logged and skipped; the server still counts as joined.
    /// `space` may be an address or a link, which may name servers to join
    /// through as well as `via`.
    /// Returns its room ID.
    pub async fn join_server(&self, space: &str, via: &[String]) -> Result<String> {
        let (id, mut servers) = crate::servers::parse_address(space)?;
        servers.extend(parse_via(via)?);
        let room = self.client.join_room_by_id_or_alias(&id, &servers).await?;
        self.join_suggested(room.room_id().as_str()).await?;
        Ok(room.room_id().to_string())
    }

    /// After joining a server: wait for its channels to arrive, then join
    /// the suggested ones.
    async fn join_suggested(&self, space_id: &str) -> Result<()> {
        let space_id = space_id.to_owned();

        // Its channels, and which are suggested, come with its hierarchy,
        // asked for in the background once the server is listed.
        let mut servers = self.servers();
        let wait = servers.wait_for(|list| {
            list.servers.iter().any(|s| s.space_id == space_id)
                && self.hierarchy.lock().unwrap().contains_key(&space_id)
        });
        if tokio::time::timeout(JOIN_SYNC_TIMEOUT, wait).await.is_err() {
            warn!(%space_id, "space state didn't arrive in time; skipping auto-join");
            return Ok(());
        }

        let to_join: Vec<_> = self
            .servers
            .borrow()
            .servers
            .iter()
            .find(|s| s.space_id == space_id)
            .map(|s| s.suggested_to_join().into_iter().map(|c| (c.room_id.clone(), c.via.clone())).collect())
            .unwrap_or_default();

        for (channel, via) in to_join {
            let room_id = OwnedRoomOrAliasId::try_from(channel.as_str())?;
            if let Err(e) = self.client.join_room_by_id_or_alias(&room_id, &parse_via(&via)?).await {
                warn!(%channel, "auto-join failed: {e}");
            }
        }
        self.refresh_servers().await;
        Ok(())
    }

    /// Waits, for a while, until `space_id` is in the server list and
    /// `ready` says it's complete.
    async fn wait_for_server(&self, space_id: &str, ready: impl Fn(&crate::model::spaces::Server) -> bool) {
        self.refresh_servers().await;
        let mut servers = self.servers();
        let wait = servers.wait_for(|list| list.servers.iter().any(|s| s.space_id == space_id && ready(s)));
        if tokio::time::timeout(JOIN_SYNC_TIMEOUT, wait).await.is_err() {
            warn!(%space_id, "the server's changes didn't arrive in time");
        }
    }

    /// Creates a server, Discord's starter channels too when `starter` is
    /// set, and returns its ID once it's in the server list.
    pub async fn create_server(
        &self,
        name: &str,
        icon: Option<(Vec<u8>, String)>,
        access: crate::servers::Access,
        starter: bool,
    ) -> Result<String> {
        use crate::servers::Template;
        let template = if starter { Template::Starter } else { Template::Empty };
        self.create_server_from(name, icon, access, template).await
    }

    /// Creates a server laid out as `template`, and returns its ID once it's
    /// in the server list with its channels.
    pub async fn create_server_from(
        &self,
        name: &str,
        icon: Option<(Vec<u8>, String)>,
        access: crate::servers::Access,
        template: crate::servers::Template,
    ) -> Result<String> {
        let id = crate::servers::create_server(&self.client, name, icon, access, template).await?.to_string();
        let channels = template.channels();
        self.wait_for_server(&id, |s| s.all_channels().filter(|c| c.joined).count() >= channels).await;
        Ok(id)
    }

    /// A new channel in a server, inside `category` or loose at the top.
    /// Returns its room ID once the server list shows it.
    pub async fn create_channel(
        &self,
        server_id: &str,
        category: Option<&str>,
        name: &str,
        kind: crate::servers::ChannelKind,
        private: bool,
    ) -> Result<String> {
        self.create_channel_until(server_id, category, name, kind, private, None).await
    }

    /// [`Session::create_channel`], a temporary one when `expires` says
    /// when it ends (ms since the epoch).
    pub async fn create_channel_until(
        &self,
        server_id: &str,
        category: Option<&str>,
        name: &str,
        kind: crate::servers::ChannelKind,
        private: bool,
        expires: Option<u64>,
    ) -> Result<String> {
        let server = self.joined_room(server_id)?;
        let parent = match category {
            Some(id) => self.joined_room(id)?,
            None => server.clone(),
        };
        // In a private category, a channel that isn't private itself is
        // for the category's members.
        let open_to = match (private, self.private_category(server_id, category)) {
            (true, _) => None,
            (false, true) => Some(parent.room_id()),
            (false, false) => Some(server.room_id()),
        };
        // Private channels are encrypted even in servers anyone can join.
        let encrypted = private || crate::servers::encrypts_channels(&server);
        let room = crate::servers::create_channel(&self.client, open_to, &parent, name, kind, encrypted, expires).await?;
        if let Some(config) = self.roles.get(server_id).filter(|c| !c.roles.is_empty()) {
            let keyholders = crate::roles::keyholders(&server).await;
            crate::roles::apply(&config, &keyholders, std::slice::from_ref(&room)).await;
        }
        let id = room.room_id().to_string();
        self.wait_for_server(server_id, |s| s.all_channels().any(|c| c.room_id == id && c.joined)).await;
        Ok(id)
    }

    /// A new, empty category at the bottom of a server; only people added
    /// to it see it when `private`.
    pub async fn create_category(&self, server_id: &str, name: &str, private: bool) -> Result<String> {
        let server = self.joined_room(server_id)?;
        let id = crate::servers::create_category(&self.client, server.room_id(), name, private)
            .await?
            .room_id()
            .to_string();
        self.wait_for_server(server_id, |s| s.categories.iter().any(|c| c.space_id == id && c.private == private))
            .await;
        Ok(id)
    }

    fn private_category(&self, server_id: &str, category: Option<&str>) -> bool {
        let Some(category) = category else { return false };
        self.servers
            .borrow()
            .servers
            .iter()
            .filter(|s| s.space_id == server_id)
            .flat_map(|s| &s.categories)
            .any(|c| c.space_id == category && c.private)
    }

    /// Makes a channel or category private, so only people added to it and
    /// members of `roles` see it, or opens it to everyone in the server
    /// again. A category's channels follow it, unless they're private
    /// themselves. Nobody already in it is taken out.
    pub async fn set_private(&self, server_id: &str, room_id: &str, private: bool, roles: &[String]) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let room = self.joined_room(room_id)?;
        let (category, channels): (Option<String>, Vec<String>) = {
            let servers = self.servers.borrow();
            let s = servers
                .servers
                .iter()
                .find(|s| s.space_id == server_id)
                .ok_or_else(|| Error::Invalid(format!("not in server {server_id}")))?;
            match s.categories.iter().find(|c| c.space_id == room_id) {
                Some(c) => (None, c.channels.iter().map(|ch| ch.room_id.clone()).collect()),
                None => (
                    s.categories
                        .iter()
                        .find(|c| c.private && c.channels.iter().any(|ch| ch.room_id == room_id))
                        .map(|c| c.space_id.clone()),
                    Vec::new(),
                ),
            }
        };
        let open_to: Vec<matrix_sdk::ruma::OwnedRoomId> = match (private, &category) {
            (true, _) => {
                let config = crate::roles::fetch(&self.client, server.room_id()).await?;
                roles
                    .iter()
                    .filter_map(|id| config.role(id)?.room.as_deref())
                    .map(matrix_sdk::ruma::OwnedRoomId::try_from)
                    .collect::<std::result::Result<_, _>>()?
            }
            (false, Some(category)) => vec![self.joined_room(category)?.room_id().to_owned()],
            (false, None) => vec![server.room_id().to_owned()],
        };
        let open_to: Vec<&matrix_sdk::ruma::RoomId> = open_to.iter().map(|id| id.as_ref()).collect();
        crate::servers::set_open_to(&room, &open_to).await?;
        // A category's channels open to whoever may see the category.
        let (from, to) = if private { (server.room_id(), room.room_id()) } else { (room.room_id(), server.room_id()) };
        for channel in channels.iter().filter_map(|id| self.joined_room(id).ok()) {
            if crate::servers::open_to_members_of(&channel, from)
                && let Err(e) = crate::servers::set_open_to(&channel, &[to]).await
            {
                warn!(channel = %channel.room_id(), "couldn't follow its category: {e}");
            }
        }
        self.wait_for_server(server_id, |s| {
            s.categories.iter().any(|c| c.space_id == room_id && c.private == private)
                || s.all_channels().any(|c| c.room_id == room_id && c.private == private)
        })
        .await;
        Ok(())
    }

    /// Adds people to a private channel or category; they're let in as
    /// soon as their client sees it.
    pub async fn add_members(&self, room_id: &str, users: &[String]) -> Result<()> {
        let room = self.joined_room(room_id)?;
        for user in users {
            room.invite_user_by_id(&OwnedUserId::try_from(user.as_str())?).await?;
        }
        Ok(())
    }

    /// A server's events, soonest first, and whether we may make and change
    /// them; with `all`, past and cancelled ones too.
    pub async fn server_events(&self, server_id: &str, all: bool) -> Result<(Vec<crate::server_events::ServerEvent>, bool)> {
        let server = self.joined_room(server_id)?;
        let events = crate::server_events::list(&server, all).await?;
        Ok((events, crate::server_events::can_manage(&server).await))
    }

    /// Makes an event in a server (no `id`) or changes one; a new one is
    /// announced in `announce_in`, a channel of the server, when given.
    pub async fn save_server_event(
        &self,
        server_id: &str,
        id: Option<&str>,
        draft: &crate::server_events::EventDraft,
        announce_in: Option<&str>,
    ) -> Result<String> {
        let server = self.joined_room(server_id)?;
        let channel = announce_in.map(|room| self.joined_room(room)).transpose()?;
        let voice_name = match &draft.place {
            Some(crate::server_events::Place::Channel(room)) => match self.joined_room(room) {
                Ok(r) => r.cached_display_name().map(|n| n.to_string()).or_else(|| r.name()),
                Err(_) => None,
            },
            _ => None,
        };
        crate::server_events::save(&server, id, draft, channel.as_ref(), voice_name.as_deref()).await
    }

    /// Cancels one of a server's events.
    pub async fn cancel_server_event(&self, server_id: &str, id: &str) -> Result<()> {
        crate::server_events::cancel(&self.joined_room(server_id)?, id).await
    }

    /// Leaves out one time of a repeating event: the one starting at
    /// `start_ms`.
    pub async fn skip_server_event_time(&self, server_id: &str, id: &str, start_ms: u64) -> Result<()> {
        crate::server_events::skip(&self.joined_room(server_id)?, id, start_ms).await
    }

    /// Moves one time of a repeating event, the one starting at
    /// `start_ms`, to `to_ms`.
    pub async fn move_server_event_time(&self, server_id: &str, id: &str, start_ms: u64, to_ms: u64) -> Result<()> {
        crate::server_events::move_time(&self.joined_room(server_id)?, id, start_ms, to_ms).await
    }

    /// Who's going to one of a server's events, and who's interested; with
    /// `at_ms`, to the time of a repeating one starting then.
    pub async fn server_event_rsvps(
        &self,
        server_id: &str,
        id: &str,
        at_ms: Option<u64>,
    ) -> Result<std::collections::BTreeMap<String, crate::server_events::Going>> {
        let server = self.joined_room(server_id)?;
        let event = crate::server_events::get(&server, id).await?;
        crate::server_events::rsvps(&server, &event, at_ms).await
    }

    /// Says we're going to one of a server's events, interested, or
    /// neither; with `at_ms`, to the time of a repeating one starting then
    /// only.
    pub async fn rsvp_server_event(
        &self,
        server_id: &str,
        id: &str,
        going: Option<crate::server_events::Going>,
        at_ms: Option<u64>,
    ) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let event = crate::server_events::get(&server, id).await?;
        crate::server_events::rsvp(&server, &event, going, at_ms).await
    }

    /// A server's roles, fresh from the homeserver, and whether we may
    /// change them.
    pub async fn server_roles(&self, server_id: &str) -> Result<(crate::model::roles::RolesConfig, bool)> {
        let server = self.joined_room(server_id)?;
        let config = crate::roles::fetch(&self.client, server.room_id()).await?;
        self.roles.set(server_id, config.clone());
        let event = matrix_sdk::ruma::events::StateEventType::from(crate::model::roles::ROLES_EVENT_TYPE);
        let can = server.power_levels().await.is_ok_and(|l| l.user_can_send_state(server.own_user_id(), event));
        Ok((config, can))
    }

    /// What we may post in a room; see [`crate::servers::Posting`].
    pub async fn posting(&self, room_id: &str) -> Result<crate::servers::Posting> {
        let mut posting = crate::servers::posting(&self.joined_room(room_id)?).await;
        let me = self.client.user_id().map(|u| u.to_string()).unwrap_or_default();
        let server = self.server_of(room_id);
        posting.timed_out_until =
            server.as_ref().and_then(|s| self.roles.get(s)).and_then(|c| c.timed_out(&me, crate::model::roles::now_ms()));
        if let Some(server) = server.as_deref().and_then(|s| self.joined_room(s).ok()) {
            let now = crate::model::roles::now_ms();
            let lockdown = self.lockdown_of(&server, now).await;
            // Moderators are let through, as the bot lets them.
            if !posting.exempt {
                posting.join_gate = self.gate_status(&server).await;
                if let Some(lockdown) = lockdown {
                    posting.held_until = lockdown.holds_back(crate::lockdown::joined_at(&server, &me).await, now);
                }
            }
        }
        Ok(posting)
    }

    /// `server`'s lockdown while it's on. One that has run out is lifted by
    /// whoever's Miscord can and sees it first.
    async fn lockdown_of(&self, server: &matrix_sdk::Room, now: u64) -> Option<crate::lockdown::Lockdown> {
        let lockdown = self.kept_lockdown(server).await?;
        if lockdown.on(now) {
            return Some(lockdown);
        }
        if crate::lockdown::can_lock(server).await {
            let server = server.clone();
            let room_state = self.room_state.clone();
            tokio::spawn(async move {
                match crate::lockdown::end(&server, lockdown).await {
                    Ok(()) => lifted(&room_state, &server),
                    Err(e) => warn!("couldn't lift a lockdown that ran out: {e}"),
                }
            });
        }
        None
    }

    /// `server`'s lockdown as kept, even one that has run out.
    async fn kept_lockdown(&self, server: &matrix_sdk::Room) -> Option<crate::lockdown::Lockdown> {
        let event =
            self.room_state.get_now(&self.client, server.room_id().as_str(), crate::lockdown::LOCKDOWN, "").await?;
        crate::lockdown::from_event(&event)
    }

    /// A server's lockdown while it's on, and whether we may change it.
    pub async fn server_lockdown(&self, server_id: &str) -> Result<(Option<crate::lockdown::Lockdown>, bool)> {
        let server = self.joined_room(server_id)?;
        let now = crate::model::roles::now_ms();
        Ok((self.lockdown_of(&server, now).await, crate::lockdown::can_lock(&server).await))
    }

    /// Locks a server down until `until` (ms; none until lifted), holding
    /// back members who joined in the last `newcomers_minutes`.
    pub async fn lock_down(
        &self,
        server_id: &str,
        until: Option<u64>,
        newcomers_minutes: u32,
    ) -> Result<crate::lockdown::Lockdown> {
        let server = self.joined_room(server_id)?;
        let old = self.kept_lockdown(&server).await;
        let state = crate::lockdown::start(&server, old, until, newcomers_minutes, crate::model::roles::now_ms()).await?;
        self.room_state.wrote(
            server_id,
            crate::lockdown::LOCKDOWN,
            "",
            server.own_user_id().as_str(),
            serde_json::to_value(&state)?,
        );
        Ok(state)
    }

    /// Lifts a server's lockdown.
    pub async fn lift_lockdown(&self, server_id: &str) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let Some(state) = self.kept_lockdown(&server).await else { return Ok(()) };
        crate::lockdown::end(&server, state).await?;
        lifted(&self.room_state, &server);
        Ok(())
    }

    /// The content of `server`'s state event of ours `event_type`, as kept:
    /// sliding sync doesn't bring it, so it's asked for once and followed.
    async fn kept_state(&self, server: &matrix_sdk::Room, event_type: &str) -> Option<serde_json::Value> {
        let mut event = self.room_state.get_now(&self.client, server.room_id().as_str(), event_type, "").await?;
        Some(event["content"].take())
    }

    /// Notes state of ours we wrote in `server`, before sync brings it back.
    fn wrote_state(&self, server: &matrix_sdk::Room, event_type: &str, content: serde_json::Value) {
        self.room_state.wrote(server.room_id().as_str(), event_type, "", server.own_user_id().as_str(), content);
    }

    async fn join_gate(&self, server: &matrix_sdk::Room) -> Option<crate::automod::JoinGate> {
        crate::automod::join_gate_from(self.kept_state(server, crate::automod::JOIN_GATE).await?)
    }

    /// Where we stand with `server`'s join gate, putting back an agreement
    /// the homeserver dropped from our membership.
    async fn gate_status(&self, server: &matrix_sdk::Room) -> Option<crate::automod::GateStatus> {
        let gate = self.join_gate(server).await?;
        let mut status = crate::automod::status(server, gate.clone()).await?;
        if !status.agreed {
            let agreed = crate::notes::account_json(&self.client, crate::automod::AGREEMENTS).await;
            if agreed[server.room_id().as_str()].as_u64() == Some(u64::from(gate.version))
                && crate::automod::agree(server, &gate).await.is_ok()
            {
                status.agreed = true;
            }
        }
        Some(status)
    }

    /// Agrees to a server's join gate, here and in our account data.
    pub async fn agree_to_rules(&self, server_id: &str) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let gate = self
            .join_gate(&server)
            .await
            .ok_or_else(|| Error::Invalid("This server has no rules to agree to.".into()))?;
        let version = crate::automod::agree(&server, &gate).await?;
        let mut agreed = crate::notes::account_json(&self.client, crate::automod::AGREEMENTS).await;
        if !agreed.is_object() {
            agreed = serde_json::json!({});
        }
        agreed[server_id] = serde_json::json!(version);
        let raw = matrix_sdk::ruma::serde::Raw::new(&agreed)?.cast_unchecked();
        self.client
            .account()
            .set_account_data_raw(crate::automod::AGREEMENTS.into(), raw)
            .await?;
        Ok(())
    }

    /// A server's AutoMod and join gate, for its settings.
    pub async fn server_automod(
        &self,
        server_id: &str,
    ) -> Result<(crate::automod::AutoMod, Option<crate::automod::JoinGate>)> {
        let server = self.joined_room(server_id)?;
        let automod = self.kept_state(&server, crate::automod::AUTOMOD).await.and_then(crate::automod::automod_from);
        Ok((automod.unwrap_or_default(), self.join_gate(&server).await))
    }

    /// Which live-alert keys the Workflows bot has for a server, changing
    /// them first; see [`crate::workflow_keys`].
    pub async fn workflow_keys(
        &self,
        server_id: &str,
        change: &crate::workflow_keys::KeysChange,
    ) -> Result<crate::workflow_keys::KeysSet> {
        self.joined_room(server_id)?;
        crate::workflow_keys::ask(&self.client, server_id, change).await
    }

    /// A server's workflows, for its settings.
    pub async fn server_workflows(&self, server_id: &str) -> Result<Vec<crate::workflows::Workflow>> {
        let server = self.joined_room(server_id)?;
        Ok(self
            .kept_state(&server, crate::workflows::WORKFLOWS)
            .await
            .map(|c| crate::workflows::from_content(&c))
            .unwrap_or_default())
    }

    /// Keeps a server's workflows, for its Workflows bot to run.
    pub async fn set_server_workflows(&self, server_id: &str, workflows: Vec<crate::workflows::Workflow>) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let content = crate::workflows::set(&server, workflows).await?;
        self.wrote_state(&server, crate::workflows::WORKFLOWS, content);
        Ok(())
    }

    /// Follows the announcement channel `source_room` (of the server
    /// `source_server`) into `post_room` of our server `server_id`, as
    /// Discord's "Follow": a workflow for its Workflows bot, which joins
    /// the channel and reposts each message. The bot is brought into our
    /// server for it. Refused for a channel the bot can't read.
    pub async fn follow_channel(
        &self,
        server_id: &str,
        post_room: &str,
        source_room: &str,
        source_server: &str,
        source_name: &str,
    ) -> Result<()> {
        let source = self.joined_room(source_room)?;
        // The bot joins it by itself: open to anyone, or to the server's
        // members with the server open to anyone.
        use matrix_sdk::ruma::events::room::join_rules::JoinRule;
        let server_open = self
            .joined_room(source_server)
            .is_ok_and(|s| matches!(s.join_rule(), Some(JoinRule::Public)));
        let reachable = match source.join_rule() {
            Some(JoinRule::Public) => true,
            Some(JoinRule::Restricted(_) | JoinRule::KnockRestricted(_)) => server_open,
            _ => false,
        };
        if !reachable {
            return Err(Error::Invalid(
                "Only invited people can join this channel, so it can't be followed.".into(),
            ));
        }
        if source.latest_encryption_state().await.map(|s| s.is_encrypted()).unwrap_or(false) {
            return Err(Error::Invalid("This channel is encrypted, so it can't be followed.".into()));
        }
        let bot = crate::bots::offered(&self.client)
            .await
            .into_iter()
            .find(|b| b.user_id.starts_with("@workflows:"))
            .ok_or_else(|| Error::Invalid("Your homeserver has no Workflows bot to repost with.".into()))?;
        let via: Vec<String> = source.route().await.map(|v| v.into_iter().map(|s| s.to_string()).collect()).unwrap_or_default();
        self.add_bot(server_id, &bot.user_id, &[server_id.to_owned(), post_room.to_owned()]).await?;
        let mut workflows = self.server_workflows(server_id).await?;
        workflows.push(crate::workflows::Workflow {
            id: String::new(),
            name: format!("Following {source_name}"),
            enabled: true,
            when: crate::workflows::When::Follow {
                room: source_room.to_owned(),
                server: source_server.to_owned(),
                via,
                source: source_name.to_owned(),
            },
            then: crate::workflows::Then::Post { room: post_room.to_owned(), text: String::new() },
        });
        self.set_server_workflows(server_id, workflows).await
    }

    /// Keeps a server's AutoMod rules.
    pub async fn set_server_automod(&self, server_id: &str, config: crate::automod::AutoMod) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let content = crate::automod::set_automod(&server, config).await?;
        self.wrote_state(&server, crate::automod::AUTOMOD, content);
        Ok(())
    }

    /// Keeps a server's join gate (its rules and the newcomers' wait), or
    /// with `None` takes it away.
    pub async fn set_join_gate(&self, server_id: &str, gate: Option<(String, u32)>) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let old = self.join_gate(&server).await;
        let content = crate::automod::set_join_gate(&server, old, gate).await?;
        self.wrote_state(&server, crate::automod::JOIN_GATE, content);
        Ok(())
    }

    /// Adds a bot to a whole server: the server itself, its categories and
    /// every channel we're in, which AutoMod needs to find a channel's
    /// server and read its rules.
    pub async fn add_bot_everywhere(&self, server_id: &str, user_id: &str) -> Result<()> {
        let bot = crate::bots::offered(&self.client)
            .await
            .into_iter()
            .find(|b| b.user_id == user_id)
            .ok_or_else(|| Error::Invalid(format!("{user_id} isn't one of this server's bots")))?;
        let user = crate::bots::user(user_id)?;
        let mut ids: Vec<String> = vec![server_id.to_owned()];
        if let Some(s) = self.servers.borrow().servers.iter().find(|s| s.space_id == server_id) {
            ids.extend(s.categories.iter().map(|c| c.space_id.clone()));
            ids.extend(s.all_channels().filter(|c| c.joined).map(|c| c.room_id.clone()));
        }
        let rooms: Vec<matrix_sdk::Room> = ids.iter().filter_map(|id| self.joined_room(id).ok()).collect();
        crate::bots::each(&rooms, |room| crate::bots::add(room, &user, bot.level)).await
    }

    /// The server `room_id` is, or is a channel of.
    fn server_of(&self, room_id: &str) -> Option<String> {
        self.servers.borrow().servers.iter().find_map(|s| {
            (s.space_id == room_id || s.all_channels().any(|c| c.room_id == room_id)).then(|| s.space_id.clone())
        })
    }

    /// Who lowers everyone else in `room_id`'s calls while they talk: the
    /// server's priority speakers, from what's synced. None outside servers.
    pub fn priority_speakers(&self, room_id: &str) -> Vec<String> {
        self.server_of(room_id).and_then(|s| self.roles.get(&s)).map(|c| c.priority_speakers()).unwrap_or_default()
    }

    /// Times someone out of a server for `minutes`, as Discord does: they
    /// can read but not post, react or join a call. 0 lifts it.
    pub async fn timeout_member(
        &self,
        server_id: &str,
        user_id: &str,
        minutes: u32,
        reason: Option<&str>,
    ) -> Result<()> {
        use crate::model::roles::{Timeout, now_ms};
        let server = self.joined_room(server_id)?;
        let user = OwnedUserId::try_from(user_id)?;
        let levels = server.power_levels().await.map_err(matrix_sdk::Error::from)?;
        if !levels.user_can_kick_user(server.own_user_id(), &user) {
            return Err(Error::Invalid("you can't time out someone you don't outrank".into()));
        }
        let mut config = crate::roles::fetch(&self.client, server.room_id()).await?;
        match minutes {
            0 => {
                config.timeouts.remove(user_id);
            }
            m => {
                let reason = reason.map(str::trim).filter(|r| !r.is_empty()).map(str::to_owned);
                config.timeouts.insert(user_id.to_owned(), Timeout { until: now_ms() + u64::from(m) * 60_000, reason });
            }
        }
        self.store_roles(server_id, &config).await
    }

    /// Lifts timeouts that have run out in servers we may change the roles
    /// of: their power levels go back to what their roles give them.
    async fn lift_expired_timeouts(&self, spaces: &[String]) {
        let now = crate::model::roles::now_ms();
        let event = matrix_sdk::ruma::events::StateEventType::from(crate::model::roles::ROLES_EVENT_TYPE);
        for space in spaces {
            let Some(config) = self.roles.get(space) else { continue };
            if config.expired_timeouts(now).is_empty() || !self.lifting.lock().unwrap().insert(space.clone()) {
                continue;
            }
            let lifted = async {
                let server = self.joined_room(space)?;
                if !server.power_levels().await.is_ok_and(|l| l.user_can_send_state(server.own_user_id(), event.clone())) {
                    return Ok(());
                }
                let mut config = crate::roles::fetch(&self.client, server.room_id()).await?;
                let expired = config.expired_timeouts(now);
                if expired.is_empty() {
                    return Ok(());
                }
                config.timeouts.retain(|user, _| !expired.contains(user));
                self.store_roles(space, &config).await
            }
            .await;
            if let Err(e) = lifted {
                debug!(%space, "couldn't lift run-out timeouts: {e}");
            }
            self.lifting.lock().unwrap().remove(space);
        }
    }

    /// Sets a channel's slow mode: seconds between each person's messages.
    pub async fn set_slow_mode(&self, room_id: &str, seconds: u32) -> Result<()> {
        crate::servers::set_slow_mode(&self.joined_room(room_id)?, seconds).await
    }

    /// A channel's disappearing-messages timer, in milliseconds.
    pub async fn disappearing_timer(&self, room_id: &str) -> Result<Option<u64>> {
        Ok(crate::disappearing::timer(&self.room_state, &self.joined_room(room_id)?).await)
    }

    /// Sets a channel's disappearing-messages timer, `None` for off.
    pub async fn set_disappearing_timer(&self, room_id: &str, after_ms: Option<u64>) -> Result<()> {
        crate::disappearing::set_timer(&self.room_state, &self.joined_room(room_id)?, after_ms).await
    }

    /// The view-once messages we've opened, on any of our devices.
    pub async fn opened_once(&self) -> Vec<String> {
        crate::disappearing::opened(&self.client).await
    }

    /// Opens a view-once message: kept as opened, and its sender told.
    pub async fn open_once(&self, room_id: &str, event_id: &str) -> Result<()> {
        crate::disappearing::open(&self.joined_room(room_id)?, event_id).await
    }

    /// Sets a voice channel's quality, or for a server, the most its voice
    /// channels may be set to; see [`crate::call_quality`].
    pub async fn set_call_quality(&self, room_id: &str, quality: crate::call_quality::Quality) -> Result<()> {
        let room = self.joined_room(room_id)?;
        match room.is_space() {
            true => crate::call_quality::set_ceiling(&room, quality).await,
            false => crate::call_quality::set_channel(&room, quality).await,
        }
    }

    /// How a channel is listed in `parent_id`, its category or server:
    /// whether new members join it straight away, the symbol it's shown
    /// with (`None` for its kind's own), and whether it's for adults.
    pub async fn set_channel_listing(
        &self,
        parent_id: &str,
        channel_id: &str,
        suggested: bool,
        symbol: Option<&str>,
        nsfw: bool,
    ) -> Result<()> {
        let channel = matrix_sdk::ruma::OwnedRoomId::try_from(channel_id)?;
        crate::servers::set_channel_listing(&self.joined_room(parent_id)?, &channel, suggested, symbol, nsfw).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Makes a voice channel in `parent_id`, its category or server, a
    /// stage, or a plain voice channel again ([`crate::stage`]).
    pub async fn set_channel_stage(&self, parent_id: &str, channel_id: &str, stage: bool) -> Result<()> {
        let channel = matrix_sdk::ruma::OwnedRoomId::try_from(channel_id)?;
        crate::servers::set_stage(&self.joined_room(parent_id)?, &channel, stage).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Whether `user_id` is in any server we're in, as far as this device
    /// knows its members: for blurring pictures in DMs from strangers.
    pub async fn shares_server(&self, user_id: &str) -> Result<bool> {
        let user = OwnedUserId::try_from(user_id)?;
        for room in self.client.joined_rooms() {
            if !room.is_space() {
                continue;
            }
            if let Ok(Some(member)) = room.get_member_no_sync(&user).await
                && *member.membership() == matrix_sdk::ruma::events::room::member::MembershipState::Join
            {
                return Ok(true);
            }
        }
        Ok(false)
    }

    /// A channel's permission overrides for roles, and whether we may change
    /// them.
    pub async fn channel_overrides(&self, channel_id: &str) -> Result<(crate::model::roles::ChannelOverrides, bool)> {
        let channel = self.joined_room(channel_id)?;
        let overrides = crate::roles::fetch_overrides(&self.client, channel.room_id()).await?;
        let event = matrix_sdk::ruma::events::StateEventType::from(crate::model::roles::OVERRIDES_EVENT_TYPE);
        let can = channel.power_levels().await.is_ok_and(|l| l.user_can_send_state(channel.own_user_id(), event));
        Ok((overrides, can))
    }

    /// Sets a channel's permission overrides and writes them into its power
    /// levels. Returns the roles that get a permission anyway, or lose one,
    /// as Matrix has one level per person.
    pub async fn set_channel_overrides(
        &self,
        server_id: &str,
        channel_id: &str,
        overrides: &crate::model::roles::ChannelOverrides,
    ) -> Result<Vec<crate::model::roles::Warning>> {
        let server = self.joined_room(server_id)?;
        let channel = self.joined_room(channel_id)?;
        let config = crate::roles::fetch(&self.client, server.room_id()).await?;
        crate::roles::set_overrides(&server, &channel, &config, overrides).await
    }

    /// Lets anyone `@mention` a role, or only those who may mention everyone.
    pub async fn set_role_mentionable(&self, server_id: &str, role_id: &str, mentionable: bool) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let mut config = crate::roles::fetch(&self.client, server.room_id()).await?;
        let role = config
            .roles
            .iter_mut()
            .find(|r| r.id == role_id && r.id != crate::model::roles::EVERYONE)
            .ok_or_else(|| Error::Invalid(format!("no role {role_id}")))?;
        role.mentionable = mentionable;
        crate::roles::save(&server, &config).await?;
        self.roles.set(server_id, config);
        Ok(())
    }

    /// Links a role to a kind of Connection (`github`, `steam`…), or
    /// unlinks it with `None`: see [`crate::linked_roles`].
    pub async fn set_role_linked(&self, server_id: &str, role_id: &str, linked: Option<&str>) -> Result<()> {
        if let Some(kind) = linked
            && crate::linked_roles::kind(kind).is_none()
        {
            return Err(Error::Invalid("A role can't be linked to that kind of account.".into()));
        }
        let server = self.joined_room(server_id)?;
        let mut config = crate::roles::fetch(&self.client, server.room_id()).await?;
        let role = config
            .roles
            .iter_mut()
            .find(|r| r.id == role_id && r.id != crate::model::roles::EVERYONE)
            .ok_or_else(|| Error::Invalid(format!("no role {role_id}")))?;
        role.linked = linked.map(str::to_owned);
        crate::roles::save(&server, &config).await?;
        self.roles.set(server_id, config);
        Ok(())
    }

    /// Gives each linked role to the members whose Connection of its kind
    /// links back, and takes it from those whose doesn't, in every server
    /// whose roles we may change. Returns how many were given or taken.
    pub async fn apply_linked_roles(&self) -> Result<u32> {
        /// Members asked about in a server, at most, each time.
        const MEMBERS_MAX: usize = 1000;
        let servers: Vec<String> = self.servers.borrow().servers.iter().map(|s| s.space_id.clone()).collect();
        let mut asked = crate::linked_roles::Asked::default();
        let mut cards: HashMap<String, Option<crate::profiles::UserCard>> = HashMap::new();
        let mut changed = 0;
        for server_id in servers {
            let Ok((config, true)) = self.server_roles(&server_id).await else { continue };
            let linked: Vec<(String, crate::linked_accounts::Kind)> = config
                .roles
                .iter()
                .filter_map(|r| Some((r.id.clone(), crate::linked_roles::kind(r.linked.as_deref()?)?)))
                .collect();
            if linked.is_empty() {
                continue;
            }
            let server = self.joined_room(&server_id)?;
            let members = server.members(matrix_sdk::RoomMemberships::JOIN).await?;
            for (role_id, kind) in linked {
                let mut verdicts = Vec::new();
                for member in members.iter().take(MEMBERS_MAX) {
                    let user = member.user_id().to_string();
                    if !cards.contains_key(&user) {
                        let card = crate::profiles::fetch(&self.client, member.user_id()).await.ok();
                        cards.insert(user.clone(), card);
                    }
                    // A profile that couldn't be had says nothing either way.
                    let Some(Some(card)) = cards.get(&user) else {
                        verdicts.push((user, None));
                        continue;
                    };
                    let mut checks = Vec::new();
                    for link in card.links.iter().filter(|l| l.kind == kind) {
                        checks.push(asked.check(link, &user).await);
                    }
                    verdicts.push((user, crate::linked_roles::verdict(&checks)));
                }
                let config = crate::roles::fetch(&self.client, server.room_id()).await?;
                let (give, take) = crate::linked_roles::changes(&config, &role_id, &verdicts);
                if !give.is_empty() {
                    self.set_role_members(&server_id, &role_id, &give, true).await?;
                }
                if !take.is_empty() {
                    self.set_role_members(&server_id, &role_id, &take, false).await?;
                }
                changed += (give.len() + take.len()) as u32;
            }
        }
        Ok(changed)
    }

    /// Lets members pick a role for themselves, or stops it: its room opens
    /// to everyone in the server, or closes to invites again. Whoever picked
    /// it keeps it.
    pub async fn set_role_pickable(&self, server_id: &str, role_id: &str, pickable: bool) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let mut config = crate::roles::fetch(&self.client, server.room_id()).await?;
        let role = config
            .roles
            .iter_mut()
            .find(|r| r.id == role_id && r.id != crate::model::roles::EVERYONE)
            .ok_or_else(|| Error::Invalid(format!("no role {role_id}")))?;
        let room = role.room.clone().ok_or_else(|| Error::Invalid("That role has no room to be picked by.".into()))?;
        let room = self.joined_room(&room)?;
        crate::roles::open_role_room(&room, server.room_id(), pickable).await?;
        role.pickable = pickable;
        crate::roles::save(&server, &config).await?;
        self.roles.set(server_id, config);
        Ok(())
    }

    /// The roles members of a server may pick for themselves, and whether
    /// we have: in its room, or given it.
    pub async fn pickable_roles(&self, server_id: &str) -> Result<Vec<(crate::model::roles::Role, bool)>> {
        let server = self.joined_room(server_id)?;
        let config = crate::roles::fetch(&self.client, server.room_id()).await?;
        self.roles.set(server_id, config.clone());
        let me = self.client.user_id().ok_or(Error::NotLoggedIn)?;
        let mut roles: Vec<&crate::model::roles::Role> =
            config.roles.iter().filter(|r| r.pickable && r.room.is_some()).collect();
        roles.sort_by_key(|a| std::cmp::Reverse(a.position));
        Ok(roles
            .into_iter()
            .map(|role| {
                let in_room = role
                    .room
                    .as_deref()
                    .and_then(|id| self.joined_room(id).ok())
                    .is_some_and(|r| r.state() == matrix_sdk::RoomState::Joined);
                (role.clone(), in_room || config.has_role(me.as_str(), &role.id))
            })
            .collect())
    }

    /// Picks a role for ourselves, joining its room and the channels it
    /// opens, or drops it, leaving its room: a keyholder's Miscord then
    /// gives or takes the role itself ([`Self::apply_picked_roles`]).
    pub async fn pick_role(&self, server_id: &str, role_id: &str, pick: bool) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let config = crate::roles::fetch(&self.client, server.room_id()).await?;
        let room_id = config
            .role(role_id)
            .filter(|r| r.pickable)
            .and_then(|r| r.room.clone())
            .ok_or_else(|| Error::Invalid("You can't pick that role.".into()))?;
        let room_id = matrix_sdk::ruma::OwnedRoomId::try_from(room_id.as_str())?;
        if pick {
            // Its room is on the keyholders' servers, which let us in.
            let via: Vec<matrix_sdk::ruma::OwnedServerName> = crate::roles::keyholders(&server)
                .await
                .into_keys()
                .filter_map(|u| OwnedUserId::try_from(u).ok())
                .map(|u| u.server_name().to_owned())
                .collect::<std::collections::BTreeSet<_>>()
                .into_iter()
                .collect();
            self.client.join_room_by_id_or_alias(<&matrix_sdk::ruma::RoomOrAliasId>::from(&*room_id), &via).await?;
            crate::roles::join_opened(&self.client, server_id, room_id.as_str()).await?;
        } else if let Some(room) = self.client.get_room(&room_id)
            && room.state() == matrix_sdk::RoomState::Joined
        {
            room.leave().await?;
        }
        Ok(())
    }

    /// Gives each pickable role to whoever is in its room and takes it from
    /// whoever left, in every server whose roles we may change. Returns how
    /// many were given or taken.
    pub async fn apply_picked_roles(&self) -> Result<u32> {
        let servers: Vec<String> = self.servers.borrow().servers.iter().map(|s| s.space_id.clone()).collect();
        let mut changed = 0;
        for server_id in servers {
            let Ok((config, true)) = self.server_roles(&server_id).await else { continue };
            let pickable: Vec<(String, String)> =
                config.roles.iter().filter(|r| r.pickable).filter_map(|r| Some((r.id.clone(), r.room.clone()?))).collect();
            if pickable.is_empty() {
                continue;
            }
            let server = self.joined_room(&server_id)?;
            let keyholders: std::collections::BTreeSet<String> =
                crate::roles::keyholders(&server).await.into_keys().collect();
            for (role_id, room_id) in pickable {
                let Ok(room_id) = matrix_sdk::ruma::OwnedRoomId::try_from(room_id.as_str()) else { continue };
                let in_room = match crate::roles::role_room_members(&self.client, &room_id).await {
                    Ok(members) => members,
                    Err(e) => {
                        warn!(room = %room_id, "couldn't see who picked a role: {e}");
                        continue;
                    }
                };
                let config = crate::roles::fetch(&self.client, server.room_id()).await?;
                let (give, take) = config.picked_changes(&role_id, &in_room, &keyholders);
                if !give.is_empty() {
                    self.set_role_members(&server_id, &role_id, &give, true).await?;
                }
                if !take.is_empty() {
                    self.set_role_members(&server_id, &role_id, &take, false).await?;
                }
                changed += (give.len() + take.len()) as u32;
            }
        }
        Ok(changed)
    }

    /// Saves a server's roles and writes them into the power levels of its
    /// categories, the channels we're in and its role rooms.
    async fn store_roles(&self, server_id: &str, config: &crate::model::roles::RolesConfig) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let categories: Vec<String> = self
            .servers
            .borrow()
            .servers
            .iter()
            .filter(|s| s.space_id == server_id)
            .flat_map(|s| s.categories.iter().map(|c| c.space_id.clone()))
            .collect();
        let rooms: Vec<matrix_sdk::Room> = categories
            .iter()
            .chain(config.roles.iter().filter_map(|r| r.room.as_ref()))
            .filter_map(|id| self.joined_room(id).ok())
            .filter(|r| r.state() == matrix_sdk::RoomState::Joined)
            .chain(self.server_rooms(server_id))
            .collect();
        crate::roles::save_and_apply(&server, config, &rooms).await?;
        self.roles.set(server_id, config.clone());
        Ok(())
    }

    /// Creates a role, or changes one's name, colour and permissions. A new
    /// role goes at the bottom, just above everyone, with a room of its
    /// own. Returns its ID. `everyone` takes only permissions.
    pub async fn save_role(
        &self,
        server_id: &str,
        role_id: Option<&str>,
        name: &str,
        color: Option<&str>,
        permissions: crate::model::roles::Permissions,
        manage_events: bool,
    ) -> Result<String> {
        use crate::model::roles::{EVERYONE, Role};
        let server = self.joined_room(server_id)?;
        let name = name.trim();
        let color = color.map(str::trim).filter(|c| !c.is_empty()).map(str::to_lowercase);
        if let Some(c) = &color
            && !crate::servers::valid_color(c)
        {
            return Err(Error::Invalid(format!("{c} isn't a #rrggbb colour")));
        }
        if name.is_empty() && role_id != Some(EVERYONE) {
            return Err(Error::Invalid("a role needs a name".into()));
        }
        let mut config = crate::roles::fetch(&self.client, server.room_id()).await?;
        let existing = role_id.and_then(|id| config.roles.iter().position(|r| r.id == id));
        let id = match (role_id, existing) {
            (Some(_), Some(at)) => {
                let role = &mut config.roles[at];
                if role.id != EVERYONE {
                    role.name = name.to_owned();
                    role.color = color;
                }
                role.permissions = permissions;
                role.manage_events = manage_events;
                role.id.clone()
            }
            (Some(EVERYONE), None) => {
                config.roles.push(Role {
                    id: EVERYONE.into(),
                    name: "@everyone".into(),
                    color: None,
                    position: 0,
                    permissions,
                    room: None,
                    mentionable: false,
                    manage_events,
                    linked: None,
                    pickable: false,
                });
                EVERYONE.to_owned()
            }
            (Some(id), None) => return Err(Error::Invalid(format!("no role {id}"))),
            (None, _) => {
                let room = crate::roles::create_role_room(self.client.clone(), server.clone(), name.to_owned()).await?;
                for role in config.roles.iter_mut().filter(|r| r.id != EVERYONE) {
                    role.position += 1;
                }
                let id = room.room_id().to_string();
                config.roles.push(Role {
                    id: id.clone(),
                    name: name.to_owned(),
                    color,
                    position: 1,
                    permissions,
                    room: Some(id.clone()),
                    mentionable: false,
                    manage_events,
                    linked: None,
                    pickable: false,
                });
                id
            }
        };
        self.store_roles(server_id, &config).await?;
        Ok(id)
    }

    /// Deletes a role: nobody has it any more, and private channels it
    /// opened are for the people added to them (and other roles) alone.
    pub async fn delete_role(&self, server_id: &str, role_id: &str) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let mut config = crate::roles::fetch(&self.client, server.room_id()).await?;
        let Some(role) = config.role(role_id).cloned() else { return Ok(()) };
        config.remove_role(role_id);
        self.store_roles(server_id, &config).await?;
        if let Some(role_room) = role.room.as_deref() {
            let categories: Vec<String> = self
                .servers
                .borrow()
                .servers
                .iter()
                .filter(|s| s.space_id == server_id)
                .flat_map(|s| s.categories.iter().map(|c| c.space_id.clone()))
                .collect();
            let rooms = categories.iter().filter_map(|id| self.joined_room(id).ok()).chain(self.server_rooms(server_id));
            for room in rooms {
                let open_to = crate::servers::open_to(&room);
                if !open_to.iter().any(|id| id.as_str() == role_room) {
                    continue;
                }
                let rest: Vec<&matrix_sdk::ruma::RoomId> =
                    open_to.iter().filter(|id| id.as_str() != role_room).map(|id| id.as_ref()).collect();
                if let Err(e) = crate::servers::set_open_to(&room, &rest).await {
                    warn!(room = %room.room_id(), "couldn't close it to a deleted role: {e}");
                }
            }
            if let Ok(room) = self.joined_room(role_room) {
                room.leave().await?;
            }
        }
        self.refresh_servers().await;
        Ok(())
    }

    /// Puts a server's roles in order, most senior first.
    pub async fn reorder_roles(&self, server_id: &str, senior_first: &[String]) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let mut config = crate::roles::fetch(&self.client, server.room_id()).await?;
        config.reorder(senior_first);
        self.store_roles(server_id, &config).await
    }

    /// Gives people a role, or takes it from them. They're added to its
    /// room, which lets them into the private channels it opens; taking it
    /// away also takes them out of channels nothing else lets them into.
    pub async fn set_role_members(&self, server_id: &str, role_id: &str, users: &[String], has: bool) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let mut config = crate::roles::fetch(&self.client, server.room_id()).await?;
        let role = config.role(role_id).cloned().ok_or_else(|| Error::Invalid(format!("no role {role_id}")))?;
        for user in users {
            config.set_role(user, role_id, has);
        }
        // Storing them also invites them to the role's room, or takes them out.
        self.store_roles(server_id, &config).await?;
        // A pickable role's room is who has it, which storing leaves alone:
        // those handed it are let in, those it's taken from put out.
        if role.pickable
            && let Some(room) = role.room.as_deref().and_then(|id| self.joined_room(id).ok())
        {
            let in_room = crate::roles::role_room_members(&self.client, room.room_id()).await.unwrap_or_default();
            // Keyholders stay in every role room, to hand roles out.
            let keyholders = crate::roles::keyholders(&server).await;
            for user in users.iter().filter(|u| in_room.contains(*u) != has && (has || !keyholders.contains_key(*u))) {
                let Ok(user) = OwnedUserId::try_from(user.as_str()) else { continue };
                let done = if has { room.invite_user_by_id(&user).await } else { room.kick_user(&user, None).await };
                if let Err(e) = done {
                    warn!(%user, room = %room.room_id(), "couldn't change who's in a pickable role's room: {e}");
                }
            }
        }
        if !has && role.room.is_some() {
            // Admins can get into every role-locked room anyway.
            let keyholders = crate::roles::keyholders(&server).await;
            let users: Vec<OwnedUserId> = users
                .iter()
                .filter(|u| !keyholders.contains_key(u.as_str()))
                .map(|u| OwnedUserId::try_from(u.as_str()))
                .collect::<std::result::Result<_, _>>()?;
            let categories: Vec<String> = self
                .servers
                .borrow()
                .servers
                .iter()
                .filter(|s| s.space_id == server_id)
                .flat_map(|s| s.categories.iter().map(|c| c.space_id.clone()))
                .collect();
            let rooms: Vec<matrix_sdk::Room> =
                categories.iter().filter_map(|id| self.joined_room(id).ok()).chain(self.server_rooms(server_id)).collect();
            let gates: Vec<(String, Vec<String>)> = rooms
                .iter()
                .map(|r| (r.room_id().to_string(), crate::servers::open_to(r).iter().map(|id| id.to_string()).collect()))
                .collect();
            for user in &users {
                for lost in crate::roles::lost_rooms(&config, user.as_str(), &gates) {
                    let Some(room) = rooms.iter().find(|r| r.room_id().as_str() == lost) else { continue };
                    use matrix_sdk::ruma::events::room::member::MembershipState;
                    let in_it = matches!(
                        room.get_member(user).await,
                        Ok(Some(m)) if matches!(m.membership(), MembershipState::Join | MembershipState::Invite)
                    );
                    if in_it && let Err(e) = room.kick_user(user, Some("No longer has the role")).await {
                        warn!(%user, room = %lost, "couldn't take them out with the role: {e}");
                    }
                }
            }
        }
        Ok(())
    }

    /// Drags a server in the server list to just before `before`, or last.
    /// The order is the user's, in each server's room account data as
    /// Element keeps it, so every device and Element agree.
    pub async fn move_server(&self, server_id: &str, before: Option<&str>) -> Result<()> {
        use matrix_sdk::ruma::events::RoomAccountDataEventType;
        let changes = {
            let servers = self.servers.borrow();
            crate::model::spaces::server_order_changes(&servers.servers, server_id, before)
        };
        for (id, order) in &changes {
            let raw = matrix_sdk::ruma::serde::Raw::new(&serde_json::json!({ "order": order }))?.cast_unchecked();
            self.joined_room(id)?
                .set_account_data_raw(RoomAccountDataEventType::from(crate::model::spaces::SPACE_ORDER_EVENT), raw)
                .await?;
        }
        let in_place = |list: &ServerList| {
            let ids: Vec<&str> = list.servers.iter().map(|s| s.space_id.as_str()).collect();
            let at = ids.iter().position(|id| *id == server_id);
            match before {
                Some(b) => at.is_some_and(|i| ids.get(i + 1) == Some(&b)),
                None => at.is_some_and(|i| i + 1 == ids.len()),
            }
        };
        let mut servers = self.servers();
        if tokio::time::timeout(JOIN_SYNC_TIMEOUT, servers.wait_for(in_place)).await.is_err() {
            warn!(%server_id, "the new server order didn't come back in time");
        }
        Ok(())
    }

    /// Drags a channel or category within its server: into `category` (the
    /// server itself when `None`), just before `before`, or last.
    pub async fn arrange(
        &self,
        server_id: &str,
        item_id: &str,
        category: Option<&str>,
        before: Option<&str>,
    ) -> Result<()> {
        let from = {
            let servers = self.servers.borrow();
            let server = servers
                .servers
                .iter()
                .find(|s| s.space_id == server_id)
                .ok_or_else(|| Error::Invalid(format!("not in server {server_id}")))?;
            server
                .categories
                .iter()
                .find(|c| c.channels.iter().any(|ch| ch.room_id == item_id))
                .map_or(server_id, |c| c.space_id.as_str())
                .to_owned()
        };
        let from = self.joined_room(&from)?;
        let to = self.joined_room(category.unwrap_or(server_id))?;
        let item = matrix_sdk::ruma::OwnedRoomId::try_from(item_id)?;
        let before = before.map(matrix_sdk::ruma::OwnedRoomId::try_from).transpose()?;
        crate::servers::arrange(&self.client, &from, &to, &item, before.as_deref()).await?;
        self.wait_for_server(server_id, |s| {
            let ids: Vec<&str> = if s.categories.iter().any(|c| c.space_id == item_id) {
                s.categories.iter().map(|c| c.space_id.as_str()).collect()
            } else {
                let channels = match category {
                    Some(id) => s.categories.iter().find(|c| c.space_id == id).map(|c| &c.channels),
                    None => Some(&s.channels),
                };
                channels.into_iter().flatten().map(|c| c.room_id.as_str()).collect()
            };
            let Some(at) = ids.iter().position(|id| *id == item_id) else {
                return false;
            };
            ids.get(at + 1).copied() == before.as_ref().map(|b| b.as_str())
        })
        .await;
        Ok(())
    }

    /// Takes a channel out of its server for everyone, and leaves it.
    /// `parent` is the category it's in, or the server.
    pub async fn delete_channel(&self, parent: &str, channel_id: &str) -> Result<()> {
        let parent = self.joined_room(parent)?;
        let channel = matrix_sdk::ruma::OwnedRoomId::try_from(channel_id)?;
        crate::servers::unlink(&parent, &channel).await?;
        if let Some(room) = self.client.get_room(&channel)
            && room.state() == matrix_sdk::RoomState::Joined
        {
            let why = format!("#{} was deleted", room.name().unwrap_or_else(|| "The channel".into()));
            crate::ownership::close(&room, &why).await?;
        }
        self.refresh_servers().await;
        Ok(())
    }

    /// Deletes a category; as on Discord, its channels move to the top of
    /// the server rather than going with it.
    pub async fn delete_category(&self, server_id: &str, category_id: &str) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let category = self.joined_room(category_id)?;
        let channels: Vec<(String, Vec<String>)> = self
            .servers
            .borrow()
            .servers
            .iter()
            .filter(|s| s.space_id == server_id)
            .flat_map(|s| &s.categories)
            .filter(|c| c.space_id == category_id)
            .flat_map(|c| c.channels.iter().map(|ch| (ch.room_id.clone(), ch.via.clone())))
            .collect();
        for (channel, via) in channels {
            let channel = matrix_sdk::ruma::OwnedRoomId::try_from(channel)?;
            crate::servers::move_channel(&self.client, &category, &server, &channel, parse_via(&via)?).await?;
        }
        crate::servers::unlink(&server, category.room_id()).await?;
        let why = format!("{} was deleted", category.name().unwrap_or_else(|| "The category".into()));
        crate::ownership::close(&category, &why).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Leaves a server: its channels and categories, then the server.
    pub async fn leave_server(&self, server_id: &str) -> Result<()> {
        for room in self.server_tree(server_id) {
            if let Err(e) = room.leave().await {
                warn!(room_id = %room.room_id(), "couldn't leave: {e}");
            }
        }
        self.joined_room(server_id)?.leave().await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// A server's joined categories and channels.
    fn server_tree(&self, server_id: &str) -> Vec<matrix_sdk::Room> {
        let categories: Vec<String> = self
            .servers
            .borrow()
            .servers
            .iter()
            .filter(|s| s.space_id == server_id)
            .flat_map(|s| s.categories.iter().map(|c| c.space_id.clone()))
            .collect();
        let categories = categories.iter().filter_map(|id| self.joined_room(id).ok());
        self.server_rooms(server_id)
            .into_iter()
            .chain(categories)
            .filter(|r| r.state() == matrix_sdk::RoomState::Joined)
            .collect()
    }

    /// Takes someone out of a server and its channels.
    pub async fn kick_member(&self, server_id: &str, user_id: &str, reason: Option<&str>) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let user = OwnedUserId::try_from(user_id)?;
        crate::moderation::kick(&server, &self.server_tree(server_id), &user, reason).await
    }

    /// Bans someone from a server and its channels.
    pub async fn ban_member(&self, server_id: &str, user_id: &str, reason: Option<&str>) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let user = OwnedUserId::try_from(user_id)?;
        crate::moderation::ban(&server, &self.server_tree(server_id), &user, reason).await
    }

    /// Lifts someone's ban from a server and its channels.
    pub async fn unban_member(&self, server_id: &str, user_id: &str) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let user = OwnedUserId::try_from(user_id)?;
        crate::moderation::unban(&server, &self.server_tree(server_id), &user).await
    }

    /// Deletes what someone sent to a server's channels in the last `hours`,
    /// as Discord offers on a ban. Returns how many messages went.
    pub async fn purge_member_messages(
        &self,
        server_id: &str,
        user_id: &str,
        hours: u32,
        reason: Option<&str>,
    ) -> Result<u32> {
        let user = OwnedUserId::try_from(user_id)?;
        let since = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap_or_default()
            .saturating_sub(std::time::Duration::from_secs(u64::from(hours) * 3600));
        let rooms: Vec<matrix_sdk::Room> = self.server_rooms(server_id);
        Ok(crate::moderation::purge(&rooms, &user, since.as_millis() as u64, reason).await)
    }

    /// A server's audit log, from the server and every category and
    /// channel of it we're in; see [`crate::audit`].
    pub async fn audit_log(&self, server_id: &str) -> Result<Vec<crate::audit::AuditEntry>> {
        let server = self.joined_room(server_id)?;
        let rooms: Vec<matrix_sdk::Room> = std::iter::once(server).chain(self.server_tree(server_id)).collect();
        Ok(crate::audit::log(&rooms).await)
    }

    /// A server's insights over the last 30 days, from its membership and
    /// the channels we're in; hours in a time zone `offset_minutes` east of
    /// UTC. See [`crate::insights`].
    pub async fn server_insights(&self, server_id: &str, offset_minutes: i32) -> Result<crate::insights::Insights> {
        let server = self.joined_room(server_id)?;
        let channels = self.server_rooms(server_id);
        let now = matrix_sdk::ruma::MilliSecondsSinceUnixEpoch::now().0.into();
        Ok(crate::insights::gather(&server, &channels, now, offset_minutes).await)
    }

    /// Who's banned from a server.
    pub async fn bans(&self, server_id: &str) -> Result<Vec<crate::moderation::Ban>> {
        crate::moderation::bans(&self.joined_room(server_id)?).await
    }

    /// Invites people to a server. Its channels let members in, so the
    /// server is all they need inviting to.
    pub async fn invite_to_server(&self, server_id: &str, users: &[String]) -> Result<()> {
        let server = self.joined_room(server_id)?;
        for user in users {
            let user = OwnedUserId::try_from(user.as_str())?;
            // In or invited already: once is enough, and the server would
            // refuse it as an error.
            if !in_or_invited(&server, &user).await {
                server.invite_user_by_id(&user).await?;
            }
        }
        Ok(())
    }

    /// Invites people to one of a server's channels, landing them in it:
    /// whoever isn't in the server yet is invited to it too, and accepting
    /// either invite brings them into both (see [`Session::accept_invite`],
    /// and [`Session::let_in`] for a channel of a server joined first).
    pub async fn invite_to_channel(&self, server_id: &str, room_id: &str, users: &[String]) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let channel = self.joined_room(room_id)?;
        for user in users {
            let user = OwnedUserId::try_from(user.as_str())?;
            if !in_or_invited(&server, &user).await {
                server.invite_user_by_id(&user).await?;
            }
            if !in_or_invited(&channel, &user).await {
                channel.invite_user_by_id(&user).await?;
            }
        }
        Ok(())
    }

    /// The bots our homeserver offers (see [`crate::bots`]), each with the
    /// channels of `server_id` it's in or invited to.
    pub async fn server_bots(&self, server_id: &str) -> Result<Vec<crate::bots::ServerBot>> {
        let rooms = self.server_rooms(server_id);
        let mut out = Vec::new();
        for bot in crate::bots::offered(&self.client).await {
            let user = crate::bots::user(&bot.user_id)?;
            let mut channels = Vec::new();
            for room in &rooms {
                if in_or_invited(room, &user).await {
                    channels.push(room.room_id().to_string());
                }
            }
            out.push(crate::bots::ServerBot { bot, channels });
        }
        Ok(out)
    }

    /// Adds an offered bot to channels of `server_id`: raised to the level
    /// it needs there, and invited.
    pub async fn add_bot(&self, server_id: &str, user_id: &str, channels: &[String]) -> Result<()> {
        let bot = crate::bots::offered(&self.client)
            .await
            .into_iter()
            .find(|b| b.user_id == user_id)
            .ok_or_else(|| Error::Invalid(format!("{user_id} isn't one of this server's bots")))?;
        let user = crate::bots::user(user_id)?;
        let rooms = self.bot_rooms(server_id, channels);
        crate::bots::each(&rooms, |room| crate::bots::add(room, &user, bot.level)).await
    }

    /// A channel's webhooks and feeds: `None` when our homeserver has no
    /// hookshot to keep them; none listed while hookshot isn't in it.
    pub async fn channel_hooks(&self, room_id: &str) -> Result<Option<Vec<crate::hookshot::Hook>>> {
        let Some(hookshot) = crate::hookshot::find(&self.client).await else { return Ok(None) };
        let room = self.joined_room(room_id)?;
        if !in_or_invited(&room, &crate::bots::user(&hookshot.bot)?).await {
            return Ok(Some(Vec::new()));
        }
        crate::hookshot::list(&self.client, &hookshot, room_id).await.map(Some)
    }

    /// Hookshot, in the channel: added there first if it isn't.
    async fn hookshot_in(&self, server_id: &str, room_id: &str) -> Result<crate::hookshot::Hookshot> {
        let hookshot = crate::hookshot::find(&self.client)
            .await
            .ok_or_else(|| Error::Invalid("Your homeserver has no hookshot for webhooks and feeds.".into()))?;
        let room = self.joined_room(room_id)?;
        if !in_or_invited(&room, &crate::bots::user(&hookshot.bot)?).await {
            self.add_bot(server_id, &hookshot.bot, &[room_id.to_owned()]).await?;
        }
        Ok(hookshot)
    }

    /// Makes a webhook in a channel of `server_id`; its secret URL comes
    /// with it.
    pub async fn create_webhook(&self, server_id: &str, room_id: &str, name: &str) -> Result<crate::hookshot::Hook> {
        crate::hookshot::webhook_name(name)?;
        let hookshot = self.hookshot_in(server_id, room_id).await?;
        crate::hookshot::create_webhook(&self.client, &hookshot, room_id, name).await
    }

    /// Has a channel of `server_id` follow a feed.
    pub async fn create_feed(&self, server_id: &str, room_id: &str, url: &str, label: &str) -> Result<crate::hookshot::Hook> {
        let hookshot = self.hookshot_in(server_id, room_id).await?;
        crate::hookshot::create_feed(&self.client, &hookshot, room_id, url, label).await
    }

    /// Renames a channel's webhook, or relabels its feed.
    pub async fn rename_hook(&self, room_id: &str, hook: &crate::hookshot::Hook, name: &str) -> Result<crate::hookshot::Hook> {
        let hookshot = crate::hookshot::find(&self.client)
            .await
            .ok_or_else(|| Error::Invalid("Your homeserver has no hookshot for webhooks and feeds.".into()))?;
        crate::hookshot::rename(&self.client, &hookshot, room_id, hook, name).await
    }

    /// Removes a channel's webhook or feed.
    pub async fn remove_hook(&self, room_id: &str, id: &str) -> Result<()> {
        let hookshot = crate::hookshot::find(&self.client)
            .await
            .ok_or_else(|| Error::Invalid("Your homeserver has no hookshot for webhooks and feeds.".into()))?;
        crate::hookshot::remove(&self.client, &hookshot, room_id, id).await
    }

    /// Takes a bot out of channels of `server_id`, and back down there.
    pub async fn remove_bot(&self, server_id: &str, user_id: &str, channels: &[String]) -> Result<()> {
        let user = crate::bots::user(user_id)?;
        let rooms = self.bot_rooms(server_id, channels);
        crate::bots::each(&rooms, |room| crate::bots::remove(room, &user)).await
    }

    /// `channels` of `server_id` that we're in.
    fn bot_rooms(&self, server_id: &str, channels: &[String]) -> Vec<matrix_sdk::Room> {
        self.server_rooms(server_id)
            .into_iter()
            .filter(|r| channels.iter().any(|c| c == r.room_id().as_str()))
            .collect()
    }

    /// What a server's or channel's settings page shows.
    pub async fn room_settings(&self, room_id: &str) -> Result<crate::servers::RoomSettings> {
        let room = self.joined_room(room_id)?;
        let mut settings = crate::servers::settings(&room).await?;
        let server = self.servers.borrow().servers.iter().find_map(|s| {
            (s.categories.iter().any(|c| c.space_id == room_id) || s.all_channels().any(|c| c.room_id == room_id))
                .then(|| s.space_id.clone())
        });
        settings.private = self.servers.borrow().servers.iter().any(|s| {
            s.categories.iter().any(|c| c.space_id == room_id && c.private)
                || s.all_channels().any(|c| c.room_id == room_id && c.private)
        });
        if settings.private
            && let Some(config) = server.and_then(|s| self.roles.get(&s))
        {
            let open_to = crate::servers::open_to(&room);
            settings.roles = config
                .roles
                .iter()
                .filter(|r| r.room.as_deref().is_some_and(|id| open_to.iter().any(|o| o.as_str() == id)))
                .map(|r| r.id.clone())
                .collect();
        }
        Ok(settings)
    }

    /// Who's asking to join a server, fresh from the homeserver.
    pub async fn join_requests(&self, server_id: &str) -> Result<Vec<crate::servers::JoinRequest>> {
        let server = self.joined_room(server_id)?;
        server.sync_members().await?;
        crate::servers::join_requests(&server).await
    }

    /// Lets someone who asked to join a server in, or turns them away; the
    /// server's count follows.
    pub async fn answer_join_request(&self, server_id: &str, user_id: &str, accept: bool) -> Result<()> {
        let server = self.joined_room(server_id)?;
        crate::servers::answer_join_request(&server, &OwnedUserId::try_from(user_id)?, accept).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Gives a room or server an address on our homeserver, or with `None`
    /// takes it away; the new address, if any.
    pub async fn set_address(&self, room_id: &str, name: Option<&str>) -> Result<Option<String>> {
        crate::servers::set_address(&self.joined_room(room_id)?, name).await
    }

    /// Turns link previews on or off for everyone in a room.
    pub async fn set_room_link_previews(&self, room_id: &str, on: bool) -> Result<()> {
        crate::link_preview::set_room_disabled(&self.joined_room(room_id)?, !on).await
    }

    /// The user's own choice of link previews in a room (`None` for none),
    /// and whether they're shown there without it.
    pub async fn own_link_previews(&self, room_id: &str) -> Result<(Option<bool>, bool)> {
        let room = self.joined_room(room_id)?;
        let default = crate::link_preview::default_allowed(&room, self.privacy.get().link_previews).await;
        Ok((crate::link_preview::own_choice(&room).await, default))
    }

    /// Link previews on or off in a room just for this user, or `None` to go
    /// by their settings and the room's.
    pub async fn set_own_link_previews(&self, room_id: &str, on: Option<bool>) -> Result<()> {
        crate::link_preview::set_own_choice(&self.joined_room(room_id)?, on).await
    }

    /// A channel's or DM's backgrounds: our own, and the server's; see
    /// [`crate::backgrounds`].
    pub async fn channel_backgrounds(
        &self,
        room_id: &str,
    ) -> Result<(Option<crate::backgrounds::Background>, Option<crate::backgrounds::Background>)> {
        Ok(crate::backgrounds::of(&self.joined_room(room_id)?).await)
    }

    /// Sets a channel's background for everyone, or one of our own, toned
    /// as `tone_json` says; no `url` clears it.
    pub async fn set_channel_background(
        &self,
        room_id: &str,
        everyone: bool,
        url: Option<String>,
        tone_json: &str,
    ) -> Result<()> {
        let tone = serde_json::from_str(tone_json).unwrap_or(serde_json::Value::Null);
        let background = url.map(|url| crate::backgrounds::Background { url, tone });
        crate::backgrounds::set(&self.joined_room(room_id)?, everyone, background).await
    }

    /// A room's topic, or a server's description; empty clears it.
    pub async fn set_topic(&self, room_id: &str, topic: &str) -> Result<()> {
        self.joined_room(room_id)?.set_room_topic(topic.trim()).await?;
        Ok(())
    }

    /// A server's or channel's icon from picture bytes, or `None` to remove it.
    pub async fn set_room_icon(&self, room_id: &str, icon: Option<(Vec<u8>, String)>) -> Result<()> {
        crate::servers::set_icon(&self.client, &self.joined_room(room_id)?, icon).await
    }

    /// A server's banner from picture bytes, or `None` to remove it.
    pub async fn set_server_banner(&self, server_id: &str, banner: Option<(Vec<u8>, String)>) -> Result<()> {
        let look = crate::servers::set_banner(&self.client, &self.joined_room(server_id)?, banner).await?;
        self.looks.set(server_id, look);
        self.refresh_servers().await;
        Ok(())
    }

    /// A server's accent colour as `#rrggbb`, or `None` for the app's own.
    pub async fn set_server_accent(&self, server_id: &str, color: Option<&str>) -> Result<()> {
        let look = crate::servers::set_accent(&self.joined_room(server_id)?, color).await?;
        self.looks.set(server_id, look);
        self.refresh_servers().await;
        Ok(())
    }

    /// The channel a server's newcomers land in and are joined to, or `None`
    /// for its first.
    pub async fn set_welcome_channel(&self, server_id: &str, channel_id: Option<&str>) -> Result<()> {
        let channel = channel_id.map(matrix_sdk::ruma::OwnedRoomId::try_from).transpose()?;
        let look = crate::servers::set_welcome_channel(&self.joined_room(server_id)?, channel.as_deref()).await?;
        self.looks.set(server_id, look);
        self.refresh_servers().await;
        Ok(())
    }

    /// The line under a server's name on its invites and guide, or `None`.
    pub async fn set_server_tagline(&self, server_id: &str, tagline: Option<&str>) -> Result<()> {
        let look = crate::servers::set_tagline(&self.joined_room(server_id)?, tagline).await?;
        self.looks.set(server_id, look);
        self.refresh_servers().await;
        Ok(())
    }

    /// The picture behind a server's invites and guide, from picture bytes,
    /// or `None` to remove it.
    pub async fn set_server_splash(&self, server_id: &str, splash: Option<(Vec<u8>, String)>) -> Result<()> {
        let look = crate::servers::set_splash(&self.client, &self.joined_room(server_id)?, splash).await?;
        self.looks.set(server_id, look);
        self.refresh_servers().await;
        Ok(())
    }

    /// A server's guide for newcomers, or `None` (or an empty one) for none.
    pub async fn set_server_guide(&self, server_id: &str, guide: Option<crate::servers::ServerGuide>) -> Result<()> {
        let look = crate::servers::set_guide(&self.joined_room(server_id)?, guide.as_ref()).await?;
        self.looks.set(server_id, look);
        self.refresh_servers().await;
        Ok(())
    }

    /// A server's look: ours from what sync keeps, or one we're invited to or
    /// were linked to from its homeserver, which tells only members unless
    /// the server is readable by anyone; then it's empty.
    pub async fn server_look(&self, server_id: &str) -> crate::servers::Look {
        if let Some(look) = self.looks.get(server_id) {
            return look;
        }
        let Ok(id) = matrix_sdk::ruma::OwnedRoomId::try_from(server_id) else {
            return Default::default();
        };
        match crate::servers::fetch_look(&self.client, &id).await {
            Ok(parts) => parts.look(),
            Err(e) => {
                tracing::debug!("look of {server_id}: {e}");
                Default::default()
            }
        }
    }

    /// What a server's channels notify its members for until they choose:
    /// every message or mentions only, or `None` for their account's default.
    pub async fn set_server_default_notify(&self, server_id: &str, level: Option<NotifyLevel>) -> Result<()> {
        let look = crate::servers::set_default_notify(&self.joined_room(server_id)?, level).await?;
        self.looks.set(server_id, look);
        self.refresh_servers().await;
        Ok(())
    }

    /// Deletes a server we own: closes every channel, category and role
    /// room of it, then the server, taking everyone we outrank out of them
    /// (see [`crate::ownership::close`]). Channels we hadn't joined are
    /// joined first, to close them too.
    pub async fn delete_server(&self, server_id: &str) -> Result<()> {
        let server = self.joined_room(server_id)?;
        if !crate::ownership::is_owner(&server).await {
            return Err(Error::Invalid("only the server's owners can delete it".into()));
        }
        // Each channel's ID, servers to join it through, and whether we're in it.
        type Channels = Vec<(String, Vec<String>, bool)>;
        let (channels, categories): (Channels, Vec<String>) = {
            let list = self.servers.borrow();
            let Some(s) = list.servers.iter().find(|s| s.space_id == server_id) else {
                return Err(Error::Invalid("that server isn't in the list".into()));
            };
            (
                s.all_channels().map(|c| (c.room_id.clone(), c.via.clone(), c.joined)).collect(),
                s.categories.iter().map(|c| c.space_id.clone()).collect(),
            )
        };
        for (id, via, _) in channels.iter().filter(|(_, _, joined)| !joined) {
            let room_id = OwnedRoomOrAliasId::try_from(id.as_str())?;
            if let Err(e) = self.client.join_room_by_id_or_alias(&room_id, &parse_via(via)?).await {
                warn!(channel = %id, "couldn't join it to close it: {e}");
            }
        }
        let role_rooms: Vec<String> = match crate::roles::fetch(&self.client, server.room_id()).await {
            Ok(config) => config.roles.into_iter().filter_map(|r| r.room).collect(),
            Err(e) => {
                warn!("couldn't fetch the server's roles: {e}");
                Vec::new()
            }
        };
        let why = format!("{} was deleted", server.name().unwrap_or_else(|| "The server".into()));
        let ids = channels.iter().map(|(id, _, _)| id).chain(&categories).chain(&role_rooms);
        for room in ids.filter_map(|id| self.joined_room(id).ok()) {
            if room.state() == matrix_sdk::RoomState::Joined
                && let Err(e) = crate::ownership::close(&room, &why).await
            {
                warn!(room_id = %room.room_id(), "couldn't close it: {e}");
            }
        }
        crate::ownership::close(&server, &why).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Makes someone an owner of a server, in all of it we're in; with
    /// `step_down`, we keep only what our roles give us.
    pub async fn hand_over_server(&self, server_id: &str, user_id: &str, step_down: bool) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let user = OwnedUserId::try_from(user_id)?;
        let config = crate::roles::fetch(&self.client, server.room_id()).await?;
        let rooms: Vec<matrix_sdk::Room> = self
            .server_tree(server_id)
            .into_iter()
            .chain(
                config
                    .roles
                    .iter()
                    .filter_map(|r| self.joined_room(r.room.as_deref()?).ok())
                    .filter(|r| r.state() == matrix_sdk::RoomState::Joined),
            )
            .collect();
        crate::ownership::hand_over(&server, &rooms, &user, step_down, &config).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// A server's tag, or `None` to remove it. Our own copy follows at once
    /// if we wear it; other wearers' follow when they next open Miscord, and
    /// members see the new tag straight away.
    pub async fn set_server_tag(&self, server_id: &str, tag: Option<crate::servers::ServerTag>) -> Result<()> {
        let look = crate::servers::set_tag(&self.joined_room(server_id)?, tag.as_ref()).await?;
        self.looks.set(server_id, look);
        self.refresh_servers().await;
        if crate::profiles::own_worn_tag(&self.client).await?.is_some_and(|w| w.server_id == server_id) {
            crate::profiles::refresh_worn_tag(&self.client).await?;
        }
        Ok(())
    }

    /// A server's tag, as the homeserver has it now, and whether we wear it.
    pub async fn server_tag(&self, server_id: &str) -> Result<crate::servers::TagState> {
        let room = self.joined_room(server_id)?;
        let parts = crate::servers::fetch_look(&self.client, room.room_id()).await?;
        let tag = parts.look().tag;
        self.looks.set(server_id, parts);
        let wearing = crate::profiles::own_worn_tag(&self.client).await?.is_some_and(|w| w.server_id == server_id);
        Ok(crate::servers::TagState { tag, wearing })
    }

    /// The tags of the servers we're in that have one, in the server
    /// list's order, with each server's name: the ones we could wear.
    pub async fn wearable_tags(&self) -> Vec<(crate::profiles::WornTag, Option<String>)> {
        let servers: Vec<(String, Option<String>)> =
            self.servers.borrow().servers.iter().map(|s| (s.space_id.clone(), s.name.clone())).collect();
        let mut tags = Vec::new();
        for (id, name) in servers {
            let look = match self.looks.get(&id) {
                Some(look) => look,
                None => {
                    let Ok(room) = self.joined_room(&id) else { continue };
                    match crate::servers::fetch_look(&self.client, room.room_id()).await {
                        Ok(parts) => {
                            self.looks.set(&id, parts.clone());
                            parts.look()
                        }
                        Err(e) => {
                            warn!("couldn't fetch the look of {id}: {e}");
                            continue;
                        }
                    }
                }
            };
            if let Some(tag) = look.tag {
                tags.push((crate::profiles::WornTag { server_id: id, tag }, name));
            }
        }
        tags
    }

    /// Wears a server's tag beside our name everywhere, or none. Wearing one
    /// takes off any other.
    pub async fn wear_server_tag(&self, server_id: Option<&str>) -> Result<()> {
        let worn = match server_id {
            Some(id) => {
                let tag = self.server_tag(id).await?.tag.ok_or_else(|| Error::Invalid("that server has no tag".into()))?;
                Some(crate::profiles::WornTag { server_id: id.to_owned(), tag })
            }
            None => None,
        };
        crate::profiles::set_worn_tag(&self.client, worn.as_ref()).await
    }

    /// Who can join a server: invitees only, or anyone with its link.
    pub async fn set_server_access(&self, server_id: &str, access: crate::servers::Access) -> Result<()> {
        crate::servers::set_access(&self.joined_room(server_id)?, access).await
    }

    /// Lists a server in our homeserver's directory, for Discover, or not.
    pub async fn set_server_listed(&self, server_id: &str, listed: bool) -> Result<()> {
        crate::servers::set_listed(&self.joined_room(server_id)?, listed).await
    }

    /// Public servers from a homeserver's directory (ours when `None`).
    pub async fn discover(
        &self,
        homeserver: Option<&str>,
        term: Option<&str>,
        since: Option<String>,
    ) -> Result<crate::discover::DiscoverPage> {
        crate::discover::discover(&self.client, homeserver, term, since).await
    }

    /// A link anyone can join the server with, when it's open to anyone.
    pub async fn server_invite_link(&self, server_id: &str) -> Result<Option<String>> {
        crate::servers::invite_link(&self.joined_room(server_id)?).await
    }

    /// A link that lands anyone who may join the server in one of its
    /// channels, as a Discord channel invite does; see
    /// [`crate::servers::channel_link`].
    pub async fn channel_invite_link(&self, server_id: &str, room_id: &str) -> Result<Option<String>> {
        let link = crate::servers::invite_link(&self.joined_room(server_id)?).await?;
        Ok(link.map(|l| crate::servers::channel_link(&l, room_id)))
    }

    /// Asks to join a server that takes knocks; its admins let us in.
    pub async fn knock(&self, space: &str, via: &[String]) -> Result<()> {
        let (id, mut servers) = crate::servers::parse_address(space)?;
        servers.extend(parse_via(via)?);
        self.client.knock(id, None, servers).await?;
        Ok(())
    }

    /// What a link to a room or alias leads to; see [`LinkedRoom`].
    pub async fn linked_room(&self, room: &str, via: &[String]) -> Result<LinkedRoom> {
        use matrix_sdk::ruma::room::JoinRuleSummary;
        let id = OwnedRoomOrAliasId::try_from(room)?;
        let preview = self.client.get_room_preview(&id, parse_via(via)?).await?;
        Ok(LinkedRoom {
            room_id: preview.room_id.to_string(),
            name: preview.name,
            topic: preview.topic,
            avatar_url: preview.avatar_url.map(|u| u.to_string()),
            members: preview.num_joined_members,
            space: preview.room_type == Some(matrix_sdk::ruma::room::RoomType::Space),
            joined: preview.state == Some(matrix_sdk::RoomState::Joined),
            knock: matches!(preview.join_rule, Some(JoinRuleSummary::Knock | JoinRuleSummary::KnockRestricted(_))),
            knocked: preview.state == Some(matrix_sdk::RoomState::Knocked),
        })
    }

    /// The rooms we've asked to join and are waiting on, as sync tells.
    pub fn knocked_rooms(&self) -> Vec<String> {
        self.client
            .rooms()
            .into_iter()
            .filter(|r| r.state() == matrix_sdk::RoomState::Knocked)
            .map(|r| r.room_id().to_string())
            .collect()
    }

    /// Join a single room, such as an unjoined channel of a server.
    pub async fn join_room(&self, room: &str, via: &[String]) -> Result<()> {
        let id = OwnedRoomOrAliasId::try_from(room)?;
        self.client.join_room_by_id_or_alias(&id, &parse_via(via)?).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Accept an invite. A server invite also joins its suggested channels,
    /// and an accepted DM goes into the account's DM list (`m.direct`).
    pub async fn accept_invite(&self, room_id: &str) -> Result<()> {
        let room = self.joined_room(room_id)?;
        let details = room.invite_details().await.ok();
        let direct = details.as_ref().is_some_and(|d| crate::snapshot::invited_to_dm(d.invitee.event()));
        let space = room.is_space();
        room.join().await?;
        if direct && let Err(e) = room.set_is_direct(true).await {
            warn!(%room_id, "couldn't mark the DM as direct: {e}");
        }
        if space {
            self.join_suggested(room_id).await?;
        } else if !direct {
            // Invited to a channel along with its server: into the server too.
            match self.servers_above(room.room_id()).await {
                Ok(above) => {
                    let invited = |id: &matrix_sdk::ruma::OwnedRoomId| {
                        self.client.get_room(id).filter(|r| r.state() == matrix_sdk::RoomState::Invited)
                    };
                    if let Some(server) = above.iter().find_map(|(id, _)| invited(id)) {
                        server.join().await?;
                        self.join_suggested(server.room_id().as_str()).await?;
                    }
                }
                Err(e) => warn!(%room_id, "couldn't look for its server: {e}"),
            }
        }
        self.refresh_servers().await;
        Ok(())
    }

    /// The spaces a room is in, or lets in the members of, and theirs in
    /// turn: a channel's category, then its server. Nearest first.
    async fn servers_above(
        &self,
        room_id: &matrix_sdk::ruma::RoomId,
    ) -> Result<Vec<(matrix_sdk::ruma::OwnedRoomId, Vec<OwnedServerName>)>> {
        let mut found = parents(&self.client, room_id).await?;
        // A category we're not in tells who it lets in through its preview.
        let mut i = 0;
        while i < found.len() && found.len() < 8 {
            let (id, via) = found[i].clone();
            i += 1;
            let joined = self.client.get_room(&id).is_some_and(|r| r.state() == matrix_sdk::RoomState::Joined);
            if joined || i > 4 {
                continue;
            }
            let Ok(preview) = self.client.get_room_preview(<&matrix_sdk::ruma::RoomOrAliasId>::from(&*id), via.clone()).await else { continue };
            for above in allowed_rooms(preview.join_rule.as_ref()) {
                if !found.iter().any(|(f, _)| *f == above) {
                    found.push((above, via.clone()));
                }
            }
        }
        Ok(found)
    }

    /// Decline an invite; with `block`, also ignore whoever sent it, so
    /// their messages and invites stop arriving.
    pub async fn decline_invite(&self, room_id: &str, block: bool) -> Result<()> {
        let room = self.joined_room(room_id)?;
        let inviter = room.invite_details().await.ok().map(|d| d.inviter_id);
        room.leave().await?;
        if block && let Some(inviter) = inviter {
            self.client.account().ignore_user(&inviter).await?;
        }
        self.refresh_servers().await;
        Ok(())
    }

    /// Our DM with `user` we're in: as the account lists it, or one made
    /// here that the server hasn't listed back yet.
    fn existing_dm(&self, user: &matrix_sdk::ruma::UserId) -> Option<matrix_sdk::Room> {
        let joined = |room: matrix_sdk::Room| (room.state() == matrix_sdk::RoomState::Joined).then_some(room);
        if let Some(room) = self.client.get_dm_room(user).and_then(joined) {
            return Some(room);
        }
        let made = self.dms_made.lock().unwrap().get(user).cloned()?;
        self.client.get_room(&made).and_then(joined)
    }

    /// A DM `user` invited us to that's still waiting, taken up as
    /// [`Self::accept_invite`] does, rather than making a second one beside
    /// it; none when there's no such invite.
    async fn take_up_dm_invite_from(&self, user: &matrix_sdk::ruma::UserId) -> Result<Option<matrix_sdk::Room>> {
        for room in self.client.invited_rooms() {
            let Ok(details) = room.invite_details().await else { continue };
            if details.inviter_id != user || !crate::snapshot::invited_to_dm(details.invitee.event()) {
                continue;
            }
            self.accept_invite(room.room_id().as_str()).await?;
            return Ok(Some(room));
        }
        Ok(None)
    }

    /// Asks `user_id` to be friends, or accepts their asking: in our DM
    /// with them, the one they invited us to, or a new one whose invite is
    /// marked as a friend request. Returns the DM's room ID.
    pub async fn add_friend(&self, user_id: &str) -> Result<String> {
        let user = OwnedUserId::try_from(user_id)?;
        let ours = self.friends.get(&self.client).await;
        let known = {
            let list = self.servers.borrow();
            let named = ours.people.get(user_id).map(|o| o.room.clone());
            let listed = list.friends.iter().find(|f| f.user_id == user_id).map(|f| f.room_id.clone());
            let any_dm = list
                .direct_messages
                .iter()
                .chain(&list.closed_direct_messages)
                .find(|dm| dm.dm_partner.as_deref() == Some(user_id))
                .map(|dm| dm.room_id.clone());
            [named, listed, any_dm]
                .into_iter()
                .flatten()
                .find(|id| self.joined_room(id).is_ok_and(|r| r.state() == matrix_sdk::RoomState::Joined))
        };
        let _one = DM_STARTING.lock().await;
        let room = match known {
            Some(id) => {
                let room = self.joined_room(&id)?;
                // They left it: asked back in, marked.
                if !crate::friends::present(&room, &user).await {
                    crate::friends::invite(&room, &user).await?;
                }
                room
            }
            // Their request, or a DM they asked us into: taken up.
            None => match self.take_up_dm_invite_from(&user).await? {
                Some(room) => room,
                None => match self.existing_dm(&user) {
                    Some(room) => room,
                    None => {
                        let room = crate::friends::start_dm_for(&self.client, &user).await?;
                        self.dms_made.lock().unwrap().insert(user.clone(), room.room_id().to_owned());
                        room
                    }
                },
            },
        };
        self.friends.say(&self.client, &self.room_state, &room, user_id, true).await?;
        self.refresh_servers().await;
        Ok(room.room_id().to_string())
    }

    /// Accepts a friend request that came as an invite: joins the DM and
    /// says yes in it.
    pub async fn accept_friend_invite(&self, room_id: &str) -> Result<()> {
        let room = self.joined_room(room_id)?;
        let inviter = room.invite_details().await.ok().map(|d| d.inviter_id);
        self.accept_invite(room_id).await?;
        if let Some(inviter) = inviter {
            if let Err(e) = self.client.account().mark_as_dm(room.room_id(), std::slice::from_ref(&inviter)).await {
                warn!(%room_id, "couldn't mark the DM as direct: {e}");
            }
            self.friends.say(&self.client, &self.room_state, &room, inviter.as_str(), true).await?;
        }
        self.refresh_servers().await;
        Ok(())
    }

    /// What games that talk to Discord say here; see [`crate::join`].
    pub fn game_reports(&self) -> Arc<crate::activity_rpc::Reports> {
        self.activity.rpc()
    }

    /// Asks a friend to let us join their game `app` (a Discord
    /// application), in our DM, and hands what they answer to our copy of
    /// the game. Returns whether the game's open here already; if not, it's
    /// to be started (`discord-<app>://`), and it gets the join once it
    /// connects.
    pub async fn ask_to_join(&self, user_id: &str, app: &str) -> Result<bool> {
        if !self.activity.rpc().listening() {
            return Err(Error::Invalid(
                "Miscord isn't answering games here: turn on showing your games in Settings → Activity, \
                 with Discord closed"
                    .into(),
            ));
        }
        let room_id = self
            .servers
            .borrow()
            .friends
            .iter()
            .find(|f| f.user_id == user_id && f.standing == crate::friends::Standing::Friends)
            .map(|f| f.room_id.clone())
            .ok_or_else(|| Error::Invalid("Only friends can join each other's games".into()))?;
        let room = self.joined_room(&room_id)?;
        let answer = self.join_waits.wait(user_id, app);
        room.send_raw(crate::join::ASK, serde_json::json!({ "app": app })).await?;
        match tokio::time::timeout(crate::join::WAIT, answer).await {
            Ok(Ok(Some(secret))) => Ok(self.activity.rpc().hand_join(app, secret)),
            Ok(_) => Err(Error::Invalid("They can't be joined right now".into())),
            Err(_) => Err(Error::Invalid("Their Miscord didn't answer".into())),
        }
    }

    /// Removes a friend, declines their request or cancels ours: no, said
    /// in our DM, which ends it for both.
    pub async fn remove_friend(&self, user_id: &str) -> Result<()> {
        let room_id = self.servers.borrow().friends.iter().find(|f| f.user_id == user_id).map(|f| f.room_id.clone());
        let room_id = match room_id {
            Some(id) => id,
            None => match self.friends.get(&self.client).await.people.remove(user_id) {
                Some(ours) => ours.room,
                None => return Ok(()),
            },
        };
        let room = self.joined_room(&room_id)?;
        self.friends.say(&self.client, &self.room_state, &room, user_id, false).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Reports an invite (a message request, mostly spam) to our
    /// homeserver's admins, then declines it, blocking whoever sent it.
    pub async fn report_invite(&self, room_id: &str, reason: &str) -> Result<()> {
        let room = self.joined_room(room_id)?;
        let reason = if reason.trim().is_empty() { "Spam invite" } else { reason.trim() };
        if let Err(e) = room.report_room(reason.to_owned()).await {
            // Not every homeserver takes room reports (spec 1.13): declining still helps.
            warn!("couldn't report the invite: {e}");
        }
        self.decline_invite(room_id, true).await
    }

    /// Closes a DM, as in Discord: it leaves the list until someone writes
    /// in it again, or it's opened from elsewhere.
    pub async fn close_dm(&self, room_id: &str) -> Result<()> {
        let newest = self
            .servers
            .borrow()
            .direct_messages
            .iter()
            .find(|dm| dm.room_id == room_id)
            .and_then(|dm| dm.last_message.as_ref())
            .map_or(0, |m| m.timestamp);
        self.closed_dms.close(&self.client, room_id, newest).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Pins a DM to the sidebar, after the others, or unpins it. Kept as
    /// the room's `m.favourite` tag, so other devices (and clients) agree.
    pub async fn pin_dm(&self, room_id: &str, pinned: bool) -> Result<()> {
        let room = self.joined_room(room_id)?;
        let order = if pinned {
            let others: Vec<String> =
                self.servers.borrow().pinned_dms.iter().filter(|id| *id != room_id).cloned().collect();
            let mut last = None::<f64>;
            for id in &others {
                if let Ok(r) = self.joined_room(id) {
                    let o = self.pin_order_of(&r).await;
                    last = Some(last.map_or(o, |l| l.max(o)));
                }
            }
            // Halfway from the last to 1, keeping within the spec's 0 to 1.
            Some(last.map_or(0.5, |l| (l.min(1.0) + 1.0) / 2.0))
        } else {
            None
        };
        room.set_is_favourite(pinned, order).await?;
        self.written_pins.lock().unwrap().insert(room_id.to_owned(), (order, std::time::Instant::now()));
        if pinned {
            self.closed_dms.reopen(&self.client, room_id).await?;
        }
        self.refresh_servers().await;
        Ok(())
    }

    /// A pinned DM's order, counting one written here.
    async fn pin_order_of(&self, room: &matrix_sdk::Room) -> f64 {
        let written = self.written_pins.lock().unwrap().get(room.room_id().as_str()).and_then(|(o, _)| *o);
        match written {
            Some(o) => o,
            None => crate::snapshot::pin_order(room).await,
        }
    }

    /// Pins set here that sync hasn't brought back yet win, for a while;
    /// then the pinned DMs are put in their order.
    async fn apply_pins(&self, list: &mut ServerList) {
        self.written_pins.lock().unwrap().retain(|id, (order, at)| {
            let Some(dm) = list.direct_messages.iter_mut().find(|dm| &dm.room_id == id) else { return false };
            if dm.pinned == order.is_some() || at.elapsed() > std::time::Duration::from_secs(30) {
                return false;
            }
            dm.pinned = order.is_some();
            true
        });
        let mut pinned = Vec::new();
        for dm in list.direct_messages.iter().filter(|dm| dm.pinned) {
            let order = match self.joined_room(&dm.room_id) {
                Ok(room) => self.pin_order_of(&room).await,
                Err(_) => 1.0,
            };
            pinned.push((order, dm.name.clone().unwrap_or_default().to_lowercase(), dm.room_id.clone()));
        }
        pinned.sort_by(|a, b| a.0.total_cmp(&b.0).then_with(|| a.1.cmp(&b.1)));
        list.pinned_dms = pinned.into_iter().map(|(_, _, id)| id).collect();
    }

    /// Whether the server takes streams from OBS into calls (going live).
    pub async fn can_go_live(&self) -> bool {
        crate::live::service_url(&self.client).await.is_some()
    }

    /// Writes everything of this account worth taking to another one to
    /// `path`, locked with `passphrase`; with `keys`, its message keys too.
    /// The messages of the rooms in `history` go in too, as `progress` shows.
    pub async fn export_account(
        &self,
        path: &Path,
        passphrase: &str,
        keys: bool,
        history: &[String],
        progress: &crate::account_history::Progress,
        identity_key: Option<String>,
    ) -> Result<crate::account_export::AccountArchive> {
        let mut archive =
            crate::account_export::export(&self.client, &self.data_dir, passphrase, keys, history, progress).await?;
        archive.identity_key = identity_key.filter(|k| crate::identity::public_of(k).is_ok());
        let sealed = {
            let (archive, passphrase) = (archive.clone(), passphrase.to_owned());
            tokio::task::spawn_blocking(move || crate::account_export::seal(&archive, &passphrase))
                .await
                .map_err(|e| Error::Invalid(e.to_string()))??
        };
        let partial = path.with_extension("partial");
        tokio::fs::write(&partial, sealed).await?;
        tokio::fs::rename(&partial, path).await?;
        Ok(archive)
    }

    /// The conversations whose history can go in an export: direct
    /// messages first, then channels by server, then other rooms.
    pub fn history_choices(&self) -> Vec<crate::account_history::Choice> {
        let servers = self.servers.borrow();
        let mut choices: Vec<_> = self
            .client
            .joined_rooms()
            .into_iter()
            .filter(|r| !r.is_space())
            .map(|room| {
                let id = room.room_id().as_str();
                let server = servers.servers.iter().find(|s| s.all_channels().any(|c| c.room_id == id));
                crate::account_history::Choice {
                    room_id: id.to_owned(),
                    name: room
                        .cached_display_name()
                        .map(|n| n.to_string())
                        .or_else(|| room.name())
                        .unwrap_or_else(|| id.to_owned()),
                    direct: !room.direct_targets().is_empty(),
                    server: server.map(|s| s.name.clone().unwrap_or_else(|| s.space_id.clone())),
                }
            })
            .collect();
        choices.sort_by(|a, b| {
            (!a.direct, a.server.is_none(), &a.server, a.name.to_lowercase()).cmp(&(
                !b.direct,
                b.server.is_none(),
                &b.server,
                b.name.to_lowercase(),
            ))
        });
        choices
    }

    /// What moving to another account goes through, in order: each server
    /// and then its channels, then other rooms, then direct messages.
    pub fn handover_steps(&self) -> Vec<crate::account_handover::Step> {
        use crate::account_export::RoomKind;
        use crate::account_handover::Step;
        let servers = self.servers.borrow();
        let mut steps = Vec::new();
        let mut seen = std::collections::HashSet::new();
        let name_of = |room: &matrix_sdk::Room| {
            room.cached_display_name()
                .map(|n| n.to_string())
                .or_else(|| room.name())
                .unwrap_or_else(|| room.room_id().to_string())
        };
        for server in &servers.servers {
            let Ok(space) = self.joined_room(&server.space_id) else { continue };
            if space.state() != matrix_sdk::RoomState::Joined {
                continue;
            }
            let server_name = server.name.clone().unwrap_or_else(|| name_of(&space));
            seen.insert(server.space_id.clone());
            seen.extend(server.categories.iter().map(|c| c.space_id.clone()));
            steps.push(Step {
                room_id: server.space_id.clone(),
                name: server_name.clone(),
                kind: RoomKind::Server,
                server: None,
            });
            for channel in server.all_channels().filter(|c| c.joined) {
                if !seen.insert(channel.room_id.clone()) {
                    continue;
                }
                let Ok(room) = self.joined_room(&channel.room_id) else { continue };
                steps.push(Step {
                    room_id: channel.room_id.clone(),
                    name: channel.name.clone().unwrap_or_else(|| name_of(&room)),
                    kind: RoomKind::Room,
                    server: Some(server_name.clone()),
                });
            }
            // A server's role rooms come with its roles.
            if let Some(config) = self.roles.get(&server.space_id) {
                seen.extend(config.roles.iter().filter_map(|r| r.room.clone()));
            }
        }
        let mut rest: Vec<Step> = self
            .client
            .joined_rooms()
            .into_iter()
            .filter(|r| !seen.contains(r.room_id().as_str()) && !crate::roles::is_role_room(r))
            .filter(|r| !r.is_space())
            .map(|room| Step {
                room_id: room.room_id().to_string(),
                name: name_of(&room),
                kind: if room.direct_targets().is_empty() { RoomKind::Room } else { RoomKind::Direct },
                server: None,
            })
            .collect();
        rest.sort_by_key(|s| (s.kind == RoomKind::Direct, s.name.to_lowercase()));
        steps.extend(rest);
        steps
    }

    /// One step of moving to `to`: invites it, and with `give` raises it
    /// to our level; for a server, its categories too and, with `give`,
    /// the roles we have there. Returns what became of it, and how many
    /// roles it was given.
    pub async fn hand_on_room(
        &self,
        room_id: &str,
        to: &str,
        give: bool,
    ) -> Result<(crate::account_handover::HandedOn, u32)> {
        use crate::account_handover::hand_on;
        let to = matrix_sdk::ruma::OwnedUserId::try_from(to)?;
        let me = self.client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
        if to == me {
            return Err(Error::Invalid("that's this account".into()));
        }
        let reason = format!("{me} is moving to {to}");
        let room = self.joined_room(room_id)?;
        let handed = hand_on(&room, &to, give, &reason).await;
        if !room.is_space() {
            return Ok((handed, 0));
        }
        let categories: Vec<String> = self
            .servers
            .borrow()
            .servers
            .iter()
            .filter(|s| s.space_id == room_id)
            .flat_map(|s| s.categories.iter().map(|c| c.space_id.clone()))
            .collect();
        for category in categories {
            if let Ok(category) = self.joined_room(&category) {
                hand_on(&category, &to, give, &reason).await;
            }
        }
        if !give {
            return Ok((handed, 0));
        }
        let Ok(mut config) = crate::roles::fetch(&self.client, room.room_id()).await else {
            return Ok((handed, 0));
        };
        let ours = config.members.get(me.as_str()).cloned().unwrap_or_default();
        let theirs = config.members.entry(to.to_string()).or_default();
        let new: Vec<String> = ours.into_iter().filter(|r| !theirs.contains(r)).collect();
        if new.is_empty() {
            return Ok((handed, 0));
        }
        theirs.extend(new.iter().cloned());
        match self.store_roles(room_id, &config).await {
            Ok(()) => Ok((handed, new.len() as u32)),
            Err(e) => {
                warn!(room_id, "couldn't give the new account our roles: {e}");
                Ok((handed, 0))
            }
        }
    }

    /// How many invites from `from` (our other accounts) are waiting.
    pub async fn handover_invites(&self, from: &[String]) -> u32 {
        crate::account_handover::invited_by(&self.client, from).await.len() as u32
    }

    /// Accepts every invite from `from`: joined, and couldn't.
    pub async fn accept_handover(&self, from: &[String]) -> (u32, u32) {
        crate::account_handover::accept_from(&self.client, from).await
    }

    /// Publishes this account's identity claim, signed with `key`, naming
    /// `others` (the accounts it's linked to).
    pub async fn link_identity(&self, key: &str, others: &[String]) -> Result<()> {
        crate::identity::publish(&self.client, key, others).await
    }

    /// Takes this account's identity claim down.
    pub async fn unlink_identity(&self) -> Result<()> {
        crate::identity::unpublish(&self.client).await
    }

    /// The identity key's public half this account's claim is signed by,
    /// if it has a sound one.
    pub async fn own_identity(&self) -> Option<String> {
        let me = self.client.user_id()?.to_owned();
        crate::identity::claim_of(&self.client, &me).await.map(|c| c.key)
    }

    /// The accounts `user_id` is shown linked to.
    pub async fn linked_accounts(&self, user_id: &str) -> Vec<String> {
        let Ok(user) = matrix_sdk::ruma::UserId::parse(user_id) else { return Vec::new() };
        crate::identity::linked(&self.client, &user).await
    }

    /// Whether `a` and `b` are linked.
    pub async fn same_person(&self, a: &str, b: &str) -> bool {
        match (matrix_sdk::ruma::UserId::parse(a), matrix_sdk::ruma::UserId::parse(b)) {
            (Ok(a), Ok(b)) => crate::identity::same_person(&self.client, &a, &b).await,
            _ => false,
        }
    }

    /// Asks `people` to let this account into `room_id`, which `old` (our
    /// linked old account) was in. Returns how many devices were asked.
    pub async fn ask_handoff(&self, room_id: &str, old: &str, people: &[String]) -> Result<u32> {
        crate::identity::ask_handoff(&self.client, room_id, old, people).await
    }

    /// New accounts asking back into our direct messages: now, then every
    /// change.
    /// Every notification cadence chosen; see [`crate::cadence`].
    pub async fn cadence_settings(&self) -> crate::cadence::CadenceSettings {
        crate::cadence::load(&self.client).await
    }

    /// Chooses how often `target` alerts: "default" (channels), "direct"
    /// (DMs), a server's space ID (`server`) or a room's; `None` takes a
    /// server's or room's choice away.
    pub async fn set_cadence(&self, target: &str, server: bool, cadence: Option<crate::cadence::Cadence>) -> Result<()> {
        let mut settings = crate::cadence::load(&self.client).await;
        settings.set(target, server, cadence);
        crate::cadence::save(&self.client, &settings).await
    }

    /// The account's VIPs: people and conversations that always get through.
    pub async fn vip_settings(&self) -> crate::vip::VipSettings {
        crate::vip::load(&self.client).await
    }

    /// Makes `id`, a person's user ID or a room's ID, a VIP or not.
    pub async fn set_vip(&self, id: &str, on: bool) -> Result<()> {
        if Some(id) == self.client.user_id().map(|u| u.as_str()) {
            return Err(Error::Invalid("you're always with yourself".into()));
        }
        crate::vip::set(&self.client, id, on).await
    }

    /// Blocks someone: Matrix's ignore list, so the homeserver stops
    /// sending us their messages and invites, here and in every client.
    pub async fn block_user(&self, user_id: &str) -> Result<()> {
        let user = OwnedUserId::try_from(user_id)?;
        if Some(user.as_ref()) == self.client.user_id() {
            return Err(Error::Invalid("you can't block yourself".into()));
        }
        Ok(self.client.account().ignore_user(&user).await?)
    }

    /// Members of `room_id` whose identity changed, now and as it changes,
    /// until the receiver is dropped.
    pub async fn identity_warnings(
        &self,
        room_id: &str,
    ) -> Result<watch::Receiver<Vec<crate::identity_warnings::IdentityWarning>>> {
        let room = self.joined_room(room_id)?;
        let (sender, receiver) = watch::channel(Vec::new());
        tokio::spawn(crate::identity_warnings::follow(room, sender));
        Ok(receiver)
    }

    /// Acknowledges someone's new identity; see [`crate::identity_warnings`].
    pub async fn acknowledge_identity(&self, user_id: &str) -> Result<()> {
        crate::identity_warnings::acknowledge(&self.client, &OwnedUserId::try_from(user_id)?).await
    }

    /// Whether room keys go only to sessions their owners verified.
    pub fn verified_sessions_only(&self) -> bool {
        crate::identity_warnings::choices(&self.data_dir).verified_sessions_only
    }

    /// Chooses whether room keys go only to verified sessions, from the
    /// next start.
    pub fn set_verified_sessions_only(&self, only: bool) -> Result<()> {
        let mut choices = crate::identity_warnings::choices(&self.data_dir);
        choices.verified_sessions_only = only;
        crate::identity_warnings::set_choices(&self.data_dir, choices)
    }

    /// Who may invite us, and the people and servers allowed when it's
    /// those chosen; see [`crate::invite_rules`].
    pub async fn invite_rules(&self) -> (crate::invite_rules::InviteMode, Vec<String>, Vec<String>) {
        let rules = crate::invite_rules::fetched(&self.client).await;
        (rules.mode(), rules.allowed_users, rules.allowed_servers)
    }

    /// Keeps who may invite us, where the homeserver looks.
    pub async fn set_invite_rules(
        &self,
        mode: crate::invite_rules::InviteMode,
        users: Vec<String>,
        servers: Vec<String>,
    ) -> Result<()> {
        if mode == crate::invite_rules::InviteMode::Custom {
            return Err(Error::Invalid("Pick anyone, nobody, or the people and servers allowed.".into()));
        }
        for user in &users {
            let user = user.trim();
            if !user.contains('*') && !user.contains('?') && OwnedUserId::try_from(user).is_err() {
                return Err(Error::Invalid(format!("{user} isn't a Matrix ID, like @name:example.org.")));
            }
        }
        let rules = crate::invite_rules::Rules::chosen(mode, users, servers);
        crate::invite_rules::keep(&self.client, &rules).await
    }

    pub async fn unblock_user(&self, user_id: &str) -> Result<()> {
        Ok(self.client.account().unignore_user(&OwnedUserId::try_from(user_id)?).await?)
    }

    /// The people we've blocked, now and as it changes. Call it within the
    /// runtime: a task follows the changes.
    pub fn blocked(&self) -> watch::Receiver<Vec<String>> {
        let mut changes = self.client.subscribe_to_ignore_user_list_changes();
        let ids = |list: Vec<OwnedUserId>| list.into_iter().map(|u| u.to_string()).collect::<Vec<_>>();
        let (sender, receiver) = watch::channel(ids(changes.get()));
        tokio::spawn(async move {
            while let Some(list) = changes.next().await {
                if sender.send(ids(list)).is_err() {
                    break;
                }
            }
        });
        receiver
    }

    /// A room's version, and its upgrades either way.
    pub async fn room_upgrade(&self, room_id: &str) -> Result<crate::upgrades::UpgradeInfo> {
        let room = self.joined_room(room_id)?;
        let default = self.default_version.get(&self.client).await;
        Ok(crate::upgrades::info(&self.client, &room, default).await)
    }

    /// Upgrades a room to `version`; returns the new room's ID.
    pub async fn upgrade_room(&self, room_id: &str, version: &str) -> Result<String> {
        let room = self.joined_room(room_id)?;
        Ok(crate::upgrades::upgrade(&self.client, &room, version).await?.to_string())
    }

    /// Joins the room an upgraded one was replaced by; returns its ID.
    pub async fn join_new_version(&self, room_id: &str) -> Result<String> {
        let room = self.joined_room(room_id)?;
        Ok(crate::upgrades::join_new_version(&self.client, &room).await?.room_id().to_string())
    }

    /// Newcomers asking for a room's history, waiting for our yes or no.
    pub fn history_asks(&self) -> watch::Receiver<Vec<crate::history_share::HistoryAsk>> {
        self.history.asks()
    }

    /// Sends a newcomer the history they asked for, or not.
    pub async fn answer_history_ask(&self, request_id: &str, send: bool) -> Result<()> {
        self.history.answer_held(&self.client, request_id, send).await
    }

    pub fn handoffs(&self) -> watch::Receiver<Vec<crate::identity::Handoff>> {
        self.handoffs.subscribe()
    }

    /// Answers a handoff: lets `new` in, or not; either way it's dealt with.
    pub async fn answer_handoff(&self, room_id: &str, new: &str, accept: bool) -> Result<()> {
        let old = self.handoffs.borrow().iter().find(|h| h.room_id == room_id && h.new == new).map(|h| h.old.clone());
        if accept {
            let old = old.ok_or_else(|| Error::Invalid("nobody asked to come in".into()))?;
            crate::identity::let_back_in(&self.client, room_id, &old, new).await?;
        }
        self.handoffs.send_if_modified(|list| {
            let before = list.len();
            list.retain(|h| !(h.room_id == room_id && h.new == new));
            list.len() != before
        });
        Ok(())
    }

    /// Brings in the profile of an export. Returns how many fields were set.
    pub async fn import_account_profile(&self, archive: &crate::account_export::AccountArchive) -> Result<u32> {
        crate::account_export::import_profile(&self.client, archive).await
    }

    /// Brings in the settings of an export. Returns how many were set.
    pub async fn import_account_settings(&self, archive: &crate::account_export::AccountArchive) -> Result<u32> {
        crate::account_export::import_settings(&self.client, archive).await
    }

    /// Joins one of an export's rooms again.
    pub async fn import_account_room(
        &self,
        archive: &crate::account_export::AccountArchive,
        room_id: &str,
    ) -> crate::account_export::JoinOutcome {
        match archive.rooms.iter().find(|r| r.id == room_id) {
            Some(room) => crate::account_export::import_room(&self.client, archive, room).await,
            None => crate::account_export::JoinOutcome::Failed("not in the export".into()),
        }
    }

    /// Brings in an export's message keys. Returns how many were new, of
    /// how many.
    pub async fn import_account_keys(
        &self,
        archive: &crate::account_export::AccountArchive,
        passphrase: &str,
    ) -> Result<(u64, u64)> {
        crate::account_export::import_keys(&self.client, &self.data_dir, archive, passphrase).await
    }

    /// Whether our homeserver makes calendar feeds.
    pub async fn can_subscribe_calendar(&self) -> bool {
        crate::calendar_feeds::service_url(&self.client).await.is_some()
    }

    /// Our calendar feed of a server's events; with `reset`, a new link.
    pub async fn calendar_feed(&self, server_id: &str, reset: bool) -> Result<crate::calendar_feeds::CalendarFeed> {
        crate::calendar_feeds::feed(&self.client, server_id, reset).await
    }

    /// Ends our calendar feed of a server's events.
    pub async fn revoke_calendar_feed(&self, server_id: &str) -> Result<()> {
        crate::calendar_feeds::revoke(&self.client, server_id).await
    }

    /// Whether our server makes call links; see [`crate::call_links`].
    pub async fn can_make_call_links(&self) -> bool {
        crate::call_links::service_url(&self.client).await.is_some()
    }

    /// Makes a link anyone can join `room_id`'s call from, for `hours`.
    pub async fn create_call_link(&self, room_id: &str, hours: u32) -> Result<crate::call_links::CallLink> {
        crate::call_links::create(&self.joined_room(room_id)?, hours).await
    }

    /// The call links we made for `room_id` that are still going.
    pub async fn call_links(&self, room_id: &str) -> Result<Vec<crate::call_links::CallLink>> {
        Ok(crate::call_links::ours(&self.joined_room(room_id)?).await)
    }

    /// Ends a call link we made for `room_id`.
    pub async fn end_call_link(&self, room_id: &str, code: &str) -> Result<()> {
        crate::call_links::end(&self.joined_room(room_id)?, code).await
    }

    /// Whether our server can bring Discord servers over; see [`crate::discord_bridge`].
    pub async fn can_bring_over_discord(&self) -> bool {
        crate::discord_bridge::service_url(&self.client).await.is_some()
    }

    /// Where we stand with our server's Discord bridge.
    pub async fn discord_bridge_status(&self) -> Result<crate::discord_bridge::DiscordBridgeStatus> {
        crate::discord_bridge::status(&self.client).await
    }

    /// Checks a Discord bot token, without giving it to the bridge.
    pub async fn check_discord_bot(&self, token: &str) -> Result<crate::discord_bridge::DiscordTokenCheck> {
        crate::discord_bridge::check(&self.client, token).await
    }

    /// Gives our server's Discord bridge our bot.
    pub async fn sign_in_discord_bot(&self, token: &str) -> Result<crate::discord_bridge::DiscordBridgeStatus> {
        crate::discord_bridge::sign_in(&self.client, token).await
    }

    /// Takes our bot back from the Discord bridge.
    pub async fn sign_out_discord_bot(&self) -> Result<crate::discord_bridge::DiscordBridgeStatus> {
        crate::discord_bridge::sign_out(&self.client).await
    }

    /// Brings a Discord server over and joins it, with its channels: its
    /// space's room ID.
    pub async fn bring_over_discord(&self, guild_id: &str) -> Result<String> {
        let space = crate::discord_bridge::bring_over(&self.client, guild_id).await?;
        let server = self.client.user_id().ok_or(Error::NotLoggedIn)?.server_name().to_string();
        let space = self.join_server(&space, &[server]).await?;
        // The server's ours either way; channels left without a relay are
        // set up when it's opened from here again.
        match crate::discord_bridge::set_up_relays(&self.client, &space).await {
            Ok(0) => {}
            Ok(left) => tracing::warn!(left, "Discord channels still without a relay"),
            Err(e) => tracing::warn!("setting up the Discord relays: {e}"),
        }
        Ok(space)
    }

    /// How many of a Discord server we brought over have moved.
    pub async fn discord_moved(&self, space: &str) -> Result<crate::discord_bridge::DiscordMoved> {
        crate::discord_bridge::moved(&self.client, space).await
    }

    /// Tells a Discord server we brought over that it's moving.
    pub async fn announce_discord_move(&self, space: &str) -> Result<crate::discord_bridge::DiscordMoved> {
        crate::discord_bridge::announce(&self.client, space).await
    }

    /// Sends everyone on Discord who hasn't moved their own link by DM:
    /// how many it's sending.
    pub async fn send_discord_links(&self, space: &str) -> Result<u32> {
        crate::discord_bridge::send_links(&self.client, space).await
    }

    /// Makes Discord's side of a server we brought over read only, or opens it again.
    pub async fn set_discord_read_only(&self, space: &str, on: bool) -> Result<crate::discord_bridge::DiscordMoved> {
        crate::discord_bridge::set_read_only(&self.client, space, on).await
    }

    /// Claims a Discord person's link for us and joins the server: its
    /// space's room ID and name.
    pub async fn claim_discord_link(&self, code: &str) -> Result<(String, String)> {
        let (space, guild) = crate::discord_bridge::claim(&self.client, code).await?;
        let server = matrix_sdk::ruma::RoomId::parse(&space)?.server_name().map(|s| s.to_string());
        let space = self.join_server(&space, &server.into_iter().collect::<Vec<_>>()).await?;
        Ok((space, guild))
    }

    /// Whether our homeserver makes invite links.
    pub async fn can_make_invite_links(&self) -> bool {
        crate::invites::service_url(&self.client).await.is_some()
    }

    /// Makes an invite link to `space`; see [`crate::invites::create`].
    pub async fn create_invite_link(&self, space: &str, max_uses: u32, expires_in: u32) -> Result<crate::invites::InviteLink> {
        crate::invites::create(&self.client, space, max_uses, expires_in).await
    }

    /// The live invite links to `space` we may see, and whether we may end
    /// others'.
    pub async fn invite_links(&self, space: &str) -> Result<(Vec<crate::invites::InviteLink>, bool)> {
        crate::invites::list(&self.client, space).await
    }

    /// Ends an invite link.
    pub async fn revoke_invite_link(&self, code: &str) -> Result<()> {
        crate::invites::revoke(&self.client, code).await
    }

    /// Uses an invite link and joins its server: the space we're in, and
    /// its name.
    pub async fn use_invite_link(&self, link: &str) -> Result<(String, String)> {
        let (space, name, mut via) = crate::invites::claim(&self.client, link).await?;
        if let Some(server) = matrix_sdk::ruma::RoomId::parse(&space)?.server_name().map(|s| s.to_string())
            && !via.contains(&server)
        {
            via.push(server);
        }
        let space = self.join_server(&space, &via).await?;
        Ok((space, name))
    }

    /// Gives the channels of a Discord server we brought over the relay
    /// webhooks they're still without: how many are left without one.
    pub async fn set_up_discord_relays(&self, space: &str) -> Result<u32> {
        Ok(crate::discord_bridge::set_up_relays(&self.client, space).await?.try_into().unwrap_or(u32::MAX))
    }

    /// Our stream key for going live in `room_id`'s call; see [`crate::live`].
    pub async fn stream_key(&self, room_id: &str, reset: bool) -> Result<crate::live::StreamKey> {
        crate::live::stream_key(&self.client, room_id, reset).await
    }

    /// Takes our stream key for `room_id`'s call away.
    pub async fn remove_stream_key(&self, room_id: &str) -> Result<()> {
        crate::live::remove_stream_key(&self.client, room_id).await
    }

    /// Brings a closed DM back to the list; cheap when it isn't closed.
    pub async fn reopen_dm(&self, room_id: &str) -> Result<()> {
        if !self.servers.borrow().closed_direct_messages.iter().any(|dm| dm.room_id == room_id) {
            return Ok(());
        }
        self.closed_dms.reopen(&self.client, room_id).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Leaves a room, such as a group DM.
    pub async fn leave_room(&self, room_id: &str) -> Result<()> {
        self.joined_room(room_id)?.leave().await?;
        self.closed_dms.reopen(&self.client, room_id).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Renames a room, such as a group DM; an empty name goes back to
    /// listing who's in it.
    pub async fn rename_room(&self, room_id: &str, name: &str) -> Result<()> {
        self.joined_room(room_id)?.set_name(name.trim().to_owned()).await?;
        Ok(())
    }

    /// The servers both we and `user_id` are in, as (space ID, name, avatar).
    pub async fn mutual_servers(&self, user_id: &str) -> Result<Vec<(String, String, Option<String>)>> {
        let user = OwnedUserId::try_from(user_id)?;
        let servers: Vec<_> = self
            .servers
            .borrow()
            .servers
            .iter()
            .map(|s| (s.space_id.clone(), s.name.clone(), s.avatar_url.clone()))
            .collect();
        let mut mutual = Vec::new();
        for (space_id, name, avatar) in servers {
            let Ok(space) = self.joined_room(&space_id) else { continue };
            // The space's own members first; asking the server only when
            // they haven't been loaded.
            let member = match space.get_member_no_sync(&user).await {
                Ok(Some(m)) => Some(m),
                _ => space.get_member(&user).await.ok().flatten(),
            };
            if member.is_some_and(|m| *m.membership() == matrix_sdk::ruma::events::room::member::MembershipState::Join) {
                mutual.push((space_id, name.unwrap_or_else(|| "Server".to_owned()), avatar));
            }
        }
        Ok(mutual)
    }

    /// A DM with `users`: for a single person the one there is already
    /// (ours, theirs waiting as an invite, or one made a moment ago that the
    /// server hasn't listed back yet), otherwise a new encrypted room (a
    /// group DM for several). Returns its room ID.
    pub async fn start_dm(&self, users: &[String]) -> Result<String> {
        let users: Vec<OwnedUserId> = users.iter().map(|u| u.as_str().try_into()).collect::<Result<_, _>>()?;
        if let [user] = &users[..] {
            // One at a time, so asking twice at once doesn't make two.
            let _one = DM_STARTING.lock().await;
            if let Some(room) = self.existing_dm(user) {
                return Ok(room.room_id().to_string());
            }
            if let Some(room) = self.take_up_dm_invite_from(user).await? {
                return Ok(room.room_id().to_string());
            }
            let room = self.client.create_dm(user).await?;
            self.dms_made.lock().unwrap().insert(user.clone(), room.room_id().to_owned());
            self.refresh_servers().await;
            return Ok(room.room_id().to_string());
        }
        use matrix_sdk::ruma::api::client::room::create_room::v3::{Request, RoomPreset};
        use matrix_sdk::ruma::events::InitialStateEvent;
        use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
        let mut request = Request::new();
        request.invite = users;
        request.is_direct = true;
        request.preset = Some(RoomPreset::TrustedPrivateChat);
        request.initial_state =
            vec![InitialStateEvent::with_empty_state_key(RoomEncryptionEventContent::with_recommended_defaults()).to_raw_any()];
        let room = self.client.create_room(request).await?;
        self.refresh_servers().await;
        Ok(room.room_id().to_string())
    }

    /// The note to self: a DM with nobody else in it, for notes, links and
    /// drafts, as Slack and Armada have; made the first time. Spec fields
    /// only: an encrypted room named "Note to self", kept in `m.direct` under
    /// our own ID, so other clients list it among DMs too. Returns its room ID.
    pub async fn note_to_self(&self) -> Result<String> {
        use matrix_sdk::ruma::api::client::room::create_room::v3::{Request, RoomPreset};
        use matrix_sdk::ruma::events::InitialStateEvent;
        use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
        let me = self.client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
        if let Some(room) = self.client.joined_rooms().into_iter().find(|r| is_note_to_self(r, &me)) {
            return Ok(room.room_id().to_string());
        }
        let mut request = Request::new();
        request.name = Some("Note to self".to_owned());
        request.is_direct = true;
        request.preset = Some(RoomPreset::TrustedPrivateChat);
        request.initial_state =
            vec![InitialStateEvent::with_empty_state_key(RoomEncryptionEventContent::with_recommended_defaults()).to_raw_any()];
        let room = self.client.create_room(request).await?;
        self.client.account().mark_as_dm(room.room_id(), std::slice::from_ref(&me)).await?;
        self.refresh_servers().await;
        Ok(room.room_id().to_string())
    }

    /// People to start a DM with, from the homeserver's user directory
    /// (people who share a room with us, plus public ones). A full user ID
    /// is looked up directly when the directory doesn't list it.
    pub async fn search_users(&self, term: &str) -> Result<Vec<Profile>> {
        use matrix_sdk::ruma::api::client::profile::{AvatarUrl, DisplayName};
        let term = term.trim();
        let me = self.client.user_id().map(ToOwned::to_owned);
        let response = self.client.search_users(term, 20).await?;
        let mut found: Vec<Profile> = response
            .results
            .into_iter()
            .filter(|u| Some(&u.user_id) != me.as_ref())
            .map(|u| Profile {
                user_id: u.user_id.to_string(),
                display_name: u.display_name,
                avatar_url: u.avatar_url.map(|a| a.to_string()),
            })
            .collect();
        if let Ok(id) = OwnedUserId::try_from(term)
            && Some(&id) != me.as_ref()
            && !found.iter().any(|p| p.user_id == id.as_str())
            && let Ok(profile) = self.client.account().fetch_user_profile_of(&id).await
        {
            found.insert(
                0,
                Profile {
                    user_id: id.to_string(),
                    display_name: profile.get_static::<DisplayName>().ok().flatten(),
                    avatar_url: profile.get_static::<AvatarUrl>().ok().flatten().map(|u| u.to_string()),
                },
            );
        }
        Ok(found)
    }

    /// Open a joined room's timeline, or with `thread` (its root event ID) one thread's.
    pub async fn timeline(&self, room_id: &str, kind: TimelineKind, thread: Option<&str>) -> Result<RoomTimeline> {
        let id = matrix_sdk::ruma::OwnedRoomId::try_from(room_id)?;
        let room = self.client.get_room(&id).ok_or_else(|| Error::UnknownRoom(room_id.to_owned()))?;
        // The room list only brings each room's newest message; subscribe to
        // the open room so all of its new messages arrive.
        if let Some(Some(service)) = self.sliding.get() {
            service.room_list_service().set_room_subscriptions(&[&id]).await;
        }
        Ok(RoomTimeline::open(&room, kind, thread).await?.with_privacy(self.privacy.clone()).with_follows(self.follows.clone()).with_own_status(self.own_status.clone(), self.activity.clone()).with_history(self.history.clone()).with_bridges(self.bridged.clone()).with_room_state(self.room_state.clone()))
    }

    /// A room's history around `event_id`; see [`RoomTimeline::open_around`].
    pub async fn timeline_around(&self, room_id: &str, kind: TimelineKind, event_id: &str) -> Result<RoomTimeline> {
        let id = matrix_sdk::ruma::OwnedRoomId::try_from(room_id)?;
        let room = self.client.get_room(&id).ok_or_else(|| Error::UnknownRoom(room_id.to_owned()))?;
        // As for the live timeline: its edits and reactions come with the
        // room's messages, which only a subscription brings in full.
        if let Some(Some(service)) = self.sliding.get() {
            service.room_list_service().set_room_subscriptions(&[&id]).await;
        }
        Ok(RoomTimeline::open_around(&room, kind, event_id).await?.with_privacy(self.privacy.clone()).with_follows(self.follows.clone()).with_own_status(self.own_status.clone(), self.activity.clone()).with_history(self.history.clone()).with_bridges(self.bridged.clone()).with_room_state(self.room_state.clone()))
    }

    /// A room's pinned messages; see [`RoomTimeline::open_pinned`].
    pub async fn pinned_timeline(&self, room_id: &str, kind: TimelineKind) -> Result<RoomTimeline> {
        Ok(RoomTimeline::open_pinned(&self.joined_room(room_id)?, kind).await?.with_privacy(self.privacy.clone()).with_follows(self.follows.clone()).with_own_status(self.own_status.clone(), self.activity.clone()).with_history(self.history.clone()).with_bridges(self.bridged.clone()).with_room_state(self.room_state.clone()))
    }

    /// Our status as chosen; see [`crate::presence`].
    pub async fn presence_status(&self) -> crate::presence::Status {
        self.presence.status(&self.client).await
    }

    pub async fn set_presence_status(&self, status: crate::presence::Status) -> Result<()> {
        self.presence.set_status(&self.client, status).await
    }

    /// When paused notifications come back; see [`crate::presence`].
    pub async fn notifications_paused_until(&self) -> Option<u64> {
        self.presence.paused_until(&self.client).await
    }

    /// Pauses notifications on every device until `until` (ms since the
    /// epoch), or brings them back with `None`.
    pub async fn pause_notifications(&self, until: Option<u64>) -> Result<()> {
        self.presence.pause(&self.client, until).await
    }

    /// The app came into sight (`false`) or went out of it (`true`).
    pub async fn set_away(&self, away: bool) -> Result<()> {
        self.presence.set_away(&self.client, away).await
    }

    /// Follows these people's presence, instead of whoever was followed.
    pub async fn track_presence(&self, user_ids: &[String]) {
        self.presence.track(&self.client, user_ids).await
    }

    /// Presence heard so far, and changes from now on.
    pub fn presence_changes(
        &self,
    ) -> (Vec<crate::presence::UserPresence>, broadcast::Receiver<Vec<crate::presence::UserPresence>>) {
        let changes = self.presence.changes();
        (self.presence.all(), changes)
    }

    /// What reading, typing and links tell others; see [`crate::privacy`].
    pub fn privacy(&self) -> crate::privacy::PrivacySettings {
        self.privacy.get()
    }

    pub fn set_privacy(&self, settings: crate::privacy::PrivacySettings) -> Result<()> {
        self.privacy.set(settings)
    }

    /// A room's pinned event IDs now, then each change; see [`crate::pins::watch`].
    pub fn pins(&self, room_id: &str) -> Result<(Vec<String>, impl Stream<Item = Vec<String>> + use<>)> {
        Ok(crate::pins::watch(&self.joined_room(room_id)?))
    }

    /// Whether we may pin and unpin messages in a room.
    pub async fn can_pin(&self, room_id: &str) -> Result<bool> {
        Ok(crate::pins::can_pin(&self.joined_room(room_id)?).await)
    }

    /// Whether we may notify everyone in a room with `@room`.
    pub async fn can_mention_room(&self, room_id: &str) -> Result<bool> {
        let room = self.joined_room(room_id)?;
        let Some(me) = self.client.user_id() else { return Ok(false) };
        Ok(room.power_levels().await.is_ok_and(|levels| levels.user_can_trigger_room_notification(me)))
    }

    /// Whether we may delete other people's messages here, as moderators
    /// do (the room's `redact` level).
    pub async fn can_delete_others(&self, room_id: &str) -> Result<bool> {
        let room = self.joined_room(room_id)?;
        let Some(me) = self.client.user_id() else { return Ok(false) };
        Ok(room.power_levels().await.is_ok_and(|levels| levels.user_can_redact_event_of_other(me)))
    }

    /// Pin a message, or unpin it.
    pub async fn set_pinned(&self, room_id: &str, event_id: &str, pinned: bool) -> Result<()> {
        crate::pins::set_pinned(&self.joined_room(room_id)?, event_id, pinned).await
    }

    /// Messages by room and event ID, as notifications show them (for the
    /// saved list): `None` for one that can't be found or read.
    pub async fn describe_messages(&self, ids: &[(String, String)]) -> Vec<Option<crate::notifications::MessageNotification>> {
        let fetches = ids.iter().map(|(room_id, event_id)| async move {
            let room = self.client.get_room(&matrix_sdk::ruma::OwnedRoomId::try_from(room_id.as_str()).ok()?)?;
            let event_id = matrix_sdk::ruma::OwnedEventId::try_from(event_id.as_str()).ok()?;
            let event = room.load_or_fetch_event(&event_id, None).await.ok()?;
            crate::notifications::describe_message(&room, event.raw()).await
        });
        futures_util::future::join_all(fetches).await
    }

    /// Forwards a message from `room_id` into each of `to`, after
    /// `comment` where given. Returns the rooms it couldn't go to, with why.
    pub async fn forward_message(
        &self,
        room_id: &str,
        event_id: &str,
        to: &[String],
        comment: Option<&crate::compose::Draft>,
    ) -> Result<Vec<(String, String)>> {
        crate::forward::forward(&self.client, &self.joined_room(room_id)?, event_id, to, comment).await
    }

    /// Sends a poll in a room (in `thread` where given): `max_selections`
    /// answers each, results shown as votes come in when `disclosed`, and
    /// ending by itself at `ends_at` where given.
    #[allow(clippy::too_many_arguments)]
    pub async fn send_poll(
        &self,
        room_id: &str,
        thread: Option<&str>,
        question: &str,
        answers: &[String],
        max_selections: u32,
        disclosed: bool,
        ends_at: Option<u64>,
        anonymous: bool,
    ) -> Result<String> {
        let room = self.joined_room(room_id)?;
        let counter = match anonymous {
            true => Some(crate::anonymous_polls::counter(&self.client).await.ok_or_else(|| {
                Error::Invalid("Your server can't count anonymous votes.".into())
            })?),
            false => None,
        };
        let content =
            crate::polls::start_content(question, answers, max_selections, disclosed, ends_at, counter.as_deref())?;
        let thread = thread.map(matrix_sdk::ruma::OwnedEventId::try_from).transpose()?;
        let answer_ids: Vec<serde_json::Value> = content[crate::polls::START]["answers"]
            .as_array()
            .map(|a| a.iter().map(|a| a["id"].clone()).collect())
            .unwrap_or_default();
        let max = content[crate::polls::START]["max_selections"].clone();
        let id = crate::polls::send(&room, &self.held, content, thread.as_ref()).await?;
        if let Some(counter) = counter {
            let body = serde_json::json!({
                "answers": answer_ids,
                "max_selections": max,
                "disclosed": disclosed,
                "ends_at": ends_at,
            });
            if let Err(e) = self.poll_tokens.ask(&self.client, &counter, "register", room_id, id.as_str(), body).await {
                // Nobody's votes could count: it goes again.
                let _ = room.redact(&id, Some("The poll's counter couldn't take it"), None).await;
                return Err(e);
            }
        }
        Ok(id.to_string())
    }

    /// Sends where we are, once (`m.location`, as other apps send it).
    pub async fn send_location(
        &self,
        room_id: &str,
        at: crate::location::Position,
        description: Option<&str>,
    ) -> Result<()> {
        if !at.valid() {
            return Err(Error::Invalid("That isn't a place on Earth.".into()));
        }
        let room = self.joined_room(room_id)?;
        let content = crate::location::message(at, description, crate::activity::now_ms());
        room.send(matrix_sdk::ruma::events::room::message::RoomMessageEventContent::new(
            matrix_sdk::ruma::events::room::message::MessageType::Location(content),
        ))
        .await?;
        Ok(())
    }

    /// Starts sharing where we are live in `room_id` for `for_ms` (MSC3489):
    /// others see a card that moves as [`Self::send_live_position`] sends
    /// where we are, until it runs out or [`Self::stop_live_location`].
    pub async fn start_live_location(&self, room_id: &str, for_ms: u64, description: Option<String>) -> Result<()> {
        let room = self.joined_room(room_id)?;
        room.start_live_location_share(for_ms, description.filter(|d| !d.trim().is_empty())).await?;
        Ok(())
    }

    /// Where we are now, to a live share started in `room_id`; false when
    /// it isn't live any more (stopped elsewhere, or run out).
    pub async fn send_live_position(&self, room_id: &str, at: crate::location::Position) -> Result<bool> {
        if !at.valid() {
            return Err(Error::Invalid("That isn't a place on Earth.".into()));
        }
        let room = self.joined_room(room_id)?;
        match room.send_location_beacon(at.geo_uri()).await {
            Ok(_) => Ok(true),
            Err(matrix_sdk::BeaconError::NotLive | matrix_sdk::BeaconError::NotFound) => Ok(false),
            Err(e) => Err(Error::Invalid(format!("couldn't send where you are: {e}"))),
        }
    }

    /// Stops sharing where we are live in `room_id`, if we were.
    pub async fn stop_live_location(&self, room_id: &str) -> Result<()> {
        let room = self.joined_room(room_id)?;
        match room.stop_live_location_share().await {
            Ok(_) | Err(matrix_sdk::BeaconError::NotLive | matrix_sdk::BeaconError::NotFound) => Ok(()),
            Err(e) => Err(Error::Invalid(format!("couldn't stop sharing where you are: {e}"))),
        }
    }

    /// Whether our server can count anonymous votes.
    pub async fn anonymous_polls(&self) -> bool {
        crate::anonymous_polls::counter(&self.client).await.is_some()
    }

    /// An anonymous poll's totals, from its `counter`.
    pub async fn poll_tally(&self, room_id: &str, event_id: &str, counter: &str) -> Result<crate::anonymous_polls::Tally> {
        self.poll_tokens.tally(&self.client, counter, room_id, event_id).await
    }

    /// Votes in an anonymous poll: the answers picked, none to take it back.
    pub async fn anonymous_vote(
        &self,
        room_id: &str,
        event_id: &str,
        counter: &str,
        answers: &[String],
    ) -> Result<crate::anonymous_polls::Tally> {
        self.poll_tokens.vote(&self.client, counter, room_id, event_id, answers).await
    }

    /// Ends an anonymous poll of ours at its counter, which shows everyone
    /// it's ended.
    pub async fn end_anonymous_poll(&self, room_id: &str, event_id: &str, counter: &str) -> Result<crate::anonymous_polls::Tally> {
        self.poll_tokens.end(&self.client, counter, room_id, event_id).await
    }

    /// Schedules a message to go out in a room at `send_at_ms`, replying to
    /// `reply_to` and in `thread` (root event IDs) where given.
    pub async fn schedule_message(
        &self,
        room_id: &str,
        draft: &crate::compose::Draft,
        reply_to: Option<&str>,
        thread: Option<&str>,
        send_at_ms: u64,
    ) -> Result<crate::scheduled::Scheduled> {
        let room = self.joined_room(room_id)?;
        let placement = crate::scheduled::Placement {
            reply_to: reply_to.map(matrix_sdk::ruma::OwnedEventId::try_from).transpose()?,
            thread: thread.map(matrix_sdk::ruma::OwnedEventId::try_from).transpose()?,
        };
        let content = crate::scheduled::place(&room, crate::timeline::message(draft), &placement).await?;
        let mut json = serde_json::to_value(content)?;
        if draft.is_silent() {
            json[crate::compose::SILENT] = serde_json::Value::Bool(true);
        }
        crate::scheduled::schedule(&room, &self.held, json, send_at_ms).await
    }

    /// Messages waiting to be sent, soonest first: everywhere, or in one room.
    pub async fn scheduled_messages(&self, room_id: Option<&str>) -> Result<Vec<crate::scheduled::Scheduled>> {
        crate::scheduled::list(&self.client, &self.held, room_id).await
    }

    /// Don't send a scheduled message.
    pub async fn cancel_scheduled(&self, id: &str) -> Result<()> {
        crate::scheduled::cancel(&self.client, &self.held, id).await
    }

    /// Send a scheduled message now.
    pub async fn send_scheduled_now(&self, id: &str) -> Result<()> {
        crate::scheduled::send_now(&self.client, &self.held, id).await
    }

    /// Change a scheduled message's text (with `draft`) or when it goes out.
    pub async fn reschedule(
        &self,
        id: &str,
        draft: Option<&crate::compose::Draft>,
        send_at_ms: u64,
    ) -> Result<crate::scheduled::Scheduled> {
        let content = draft.map(crate::timeline::message);
        crate::scheduled::reschedule(&self.client, &self.held, id, content, send_at_ms).await
    }

    /// The custom emoji and sticker packs usable in a room: the user's own,
    /// the ones they enabled everywhere, the room's and its spaces'.
    pub async fn image_packs(&self, room_id: &str) -> Result<Vec<crate::emotes::Pack>> {
        let id = matrix_sdk::ruma::OwnedRoomId::try_from(room_id)?;
        let room = self.client.get_room(&id).ok_or_else(|| Error::UnknownRoom(room_id.to_owned()))?;
        let ancestors = self.spaces_containing(room_id);
        let sliding = self.uses_sliding_sync() == Some(true);
        Ok(crate::emotes::packs_for(&self.client, &room, &ancestors, &self.packs, sliding).await)
    }

    /// A room's (or server's) own packs, and whether we may change them.
    pub async fn room_packs(&self, room_id: &str) -> Result<(Vec<crate::emotes::Pack>, bool)> {
        let id = matrix_sdk::ruma::OwnedRoomId::try_from(room_id)?;
        let room = self.client.get_room(&id).ok_or_else(|| Error::UnknownRoom(room_id.to_owned()))?;
        let sliding = self.uses_sliding_sync() == Some(true);
        Ok(crate::emotes::room_own_packs(&self.client, &room, &self.packs, sliding).await)
    }

    /// Where to add images in a room that has no pack yet.
    pub fn new_room_pack_id(&self, room_id: &str) -> Result<String> {
        Ok(crate::emotes::new_room_pack_id(&matrix_sdk::ruma::OwnedRoomId::try_from(room_id)?))
    }

    /// The card for a link to code (an issue, pull request, commit or lines
    /// of a file on GitHub, GitLab or Codeberg); none for other links.
    pub async fn code_card(&self, url: &str) -> Option<crate::code_links::CodeCard> {
        self.code_cards.card(url).await
    }

    /// The card for a link to a post on Bluesky or the fediverse (Mastodon
    /// and the servers that speak its API), a PeerTube or Streamable video, or
    /// a Reddit or Imgur post with the key for it in `keys`; none for other links.
    pub async fn post_card(
        &self,
        url: &str,
        keys: &crate::social_posts::SiteKeys,
    ) -> Option<crate::social_posts::PostCard> {
        self.post_cards.card(url, keys).await
    }

    pub async fn personal_pack(&self) -> crate::emotes::Pack {
        crate::emotes::personal_pack(&self.client).await
    }

    /// Add an image to a pack by its ID; see [`crate::emotes::new_room_pack_id`]
    /// for a room that has none yet.
    pub async fn add_pack_image(
        &self,
        pack_id: &str,
        shortcode: &str,
        data: Vec<u8>,
        filename: &str,
        emoticon: bool,
        sticker: bool,
    ) -> Result<()> {
        crate::emotes::add_image(&self.client, &self.packs, pack_id, shortcode, data, filename, (emoticon, sticker)).await
    }

    pub async fn remove_pack_image(&self, pack_id: &str, shortcode: &str) -> Result<()> {
        crate::emotes::remove_image(&self.client, &self.packs, pack_id, shortcode).await
    }

    /// Uploads several pictures into a pack at once; see [`crate::emotes::add_images`].
    pub async fn add_pack_images(
        &self,
        pack_id: &str,
        images: Vec<(String, Vec<u8>, String)>,
        emoticon: bool,
        sticker: bool,
    ) -> Result<Vec<(String, String)>> {
        crate::emotes::add_images(&self.client, &self.packs, pack_id, images, (emoticon, sticker)).await
    }

    /// Every pack in the rooms and servers we're in, ours first.
    pub async fn browse_packs(&self) -> Vec<crate::emotes::FoundPack> {
        let sliding = self.uses_sliding_sync() == Some(true);
        crate::emotes::browse(&self.client, &self.packs, sliding).await
    }

    /// The packs of the room at a link, joined or not.
    pub async fn packs_at(&self, link: &str) -> Result<Vec<crate::emotes::FoundPack>> {
        crate::emotes::packs_at(&self.client, &self.packs, link).await
    }

    /// The servers whose emoji we may change, as (space, name, icon), by name:
    /// where a picture or pack can be copied.
    pub async fn pack_servers(&self) -> Vec<(String, String, Option<String>)> {
        let servers: Vec<(String, String, Option<String>)> = self
            .servers
            .borrow()
            .servers
            .iter()
            .map(|s| (s.space_id.clone(), s.name.clone().unwrap_or_default(), s.avatar_url.clone()))
            .collect();
        let mut ours = Vec::new();
        for (id, name, icon) in servers {
            if let Ok(room) = self.joined_room(&id)
                && crate::emotes::can_edit_packs(&room).await
            {
                ours.push((id, name, icon));
            }
        }
        ours.sort_by_key(|(_, name, _)| name.to_lowercase());
        ours
    }

    /// Adds pictures to one of our packs, re-using them: how many went in.
    pub async fn copy_pack_images(&self, pack_id: &str, images: &[crate::emotes::PackImage]) -> Result<usize> {
        crate::emotes::copy_images(&self.client, &self.packs, pack_id, images).await
    }

    /// Copies a whole pack into a server we may change: the new pack's ID.
    pub async fn copy_pack_into(&self, room_id: &str, pack: &crate::emotes::Pack) -> Result<String> {
        let room = self.joined_room(room_id)?;
        crate::emotes::copy_pack_into(&self.client, &self.packs, &room, pack).await
    }

    /// Uploads pictures into a server we may change as a new pack named
    /// `name`: those that couldn't be added, with why.
    pub async fn add_pack_images_as_pack(
        &self,
        room_id: &str,
        name: &str,
        images: Vec<(String, Vec<u8>, String)>,
        emoticon: bool,
        sticker: bool,
    ) -> Result<Vec<(String, String)>> {
        let room = self.joined_room(room_id)?;
        let (_, failed) =
            crate::emotes::add_images_as_pack(&self.client, &self.packs, &room, name, images, (emoticon, sticker))
                .await?;
        Ok(failed)
    }

    pub async fn rename_pack_image(&self, pack_id: &str, old: &str, new: &str) -> Result<()> {
        crate::emotes::rename_image(&self.client, &self.packs, pack_id, old, new).await
    }

    pub async fn set_pack_name(&self, pack_id: &str, name: Option<&str>) -> Result<()> {
        crate::emotes::set_pack_name(&self.client, &self.packs, pack_id, name).await
    }

    pub async fn set_pack_icon(&self, pack_id: &str, icon: Option<(Vec<u8>, String)>) -> Result<()> {
        crate::emotes::set_pack_icon(&self.client, &self.packs, pack_id, icon).await
    }

    /// The room packs we enabled in every room, by ID.
    pub async fn packs_enabled_everywhere(&self) -> Vec<String> {
        crate::emotes::enabled_everywhere(&self.client).await.into_iter().collect()
    }

    pub async fn set_pack_everywhere(&self, pack_id: &str, on: bool) -> Result<()> {
        crate::emotes::set_enabled_everywhere(&self.client, pack_id, on).await
    }

    /// The spaces a room is in, closest first: its category, then its server.
    fn spaces_containing(&self, room_id: &str) -> Vec<matrix_sdk::ruma::OwnedRoomId> {
        let list = self.servers.borrow();
        let ids = list.servers.iter().find_map(|server| {
            if server.space_id == room_id {
                return Some(vec![]);
            }
            if server.channels.iter().any(|c| c.room_id == room_id) {
                return Some(vec![server.space_id.clone()]);
            }
            server
                .categories
                .iter()
                .find(|cat| cat.space_id == room_id || cat.channels.iter().any(|c| c.room_id == room_id))
                .map(|cat| {
                    if cat.space_id == room_id { vec![server.space_id.clone()] } else { vec![cat.space_id.clone(), server.space_id.clone()] }
                })
        });
        ids.unwrap_or_default().into_iter().filter_map(|id| matrix_sdk::ruma::OwnedRoomId::try_from(id).ok()).collect()
    }

    /// The threads in a joined room.
    pub fn threads(&self, room_id: &str) -> Result<crate::threads::ThreadList> {
        let id = matrix_sdk::ruma::OwnedRoomId::try_from(room_id)?;
        let room = self.client.get_room(&id).ok_or_else(|| Error::UnknownRoom(room_id.to_owned()))?;
        Ok(crate::threads::ThreadList::new(room))
    }

    /// A forum's posts; see [`crate::forum`]. Keep it while they're shown.
    pub async fn forum_posts(&self, room_id: &str) -> Result<crate::forum::ForumPosts> {
        crate::forum::ForumPosts::new(&self.joined_room(room_id)?).await
    }

    /// A channel's forum, its tags; `None` if it's no forum.
    /// The commands the bots in a room offer (MSC4332), for `/`.
    pub async fn bot_commands(&self, room_id: &str) -> Result<Vec<crate::bot_commands::BotCommand>> {
        Ok(crate::bot_commands::of_room(&self.joined_room(room_id)?).await)
    }

    pub async fn forum(&self, room_id: &str) -> Result<Option<crate::forum::Forum>> {
        Ok(crate::forum::forum(&self.joined_room(room_id)?).await)
    }

    /// Changes a forum's tags, or makes a channel a forum.
    pub async fn set_forum(&self, room_id: &str, forum: &crate::forum::Forum) -> Result<()> {
        crate::forum::set_forum(&self.joined_room(room_id)?, forum).await
    }

    /// Posts in a forum; returns the post's ID, its thread's root.
    pub async fn forum_post(&self, room_id: &str, title: &str, text: &str, tags: &[String]) -> Result<String> {
        crate::forum::post(&self.joined_room(room_id)?, title, text, tags).await
    }

    /// Posts in a forum with a picture; returns the post's ID.
    pub async fn forum_post_picture(
        &self,
        room_id: &str,
        title: &str,
        text: &str,
        tags: &[String],
        data: Vec<u8>,
        filename: String,
    ) -> Result<String> {
        crate::forum::post_picture(&self.joined_room(room_id)?, title, text, tags, data, filename).await
    }

    /// Makes a server's text channel a forum: its messages so far each a
    /// post, as other apps' are. Its link in the server is marked so it's
    /// listed as one; a channel that's a forum already keeps its tags.
    pub async fn turn_into_forum(&self, server_id: &str, room_id: &str) -> Result<()> {
        let server = self.joined_room(server_id)?;
        let room = self.joined_room(room_id)?;
        if crate::forum::forum(&room).await.is_none() {
            crate::forum::set_forum(&room, &crate::forum::Forum::default()).await?;
        }
        crate::servers::mark_forum(&server, room.room_id()).await
    }

    /// Whether we follow the thread from `root` in a joined room; see
    /// [`crate::thread_follows`].
    pub async fn thread_following(&self, room_id: &str, root: &str) -> Result<bool> {
        let root = matrix_sdk::ruma::OwnedEventId::try_from(root)?;
        self.follows.following(&self.joined_room(room_id)?, &root).await
    }

    pub async fn set_thread_following(&self, room_id: &str, root: &str, follow: bool) -> Result<()> {
        let root = matrix_sdk::ruma::OwnedEventId::try_from(root)?;
        self.follows.set_following(&self.joined_room(room_id)?, &root, follow).await
    }

    /// Keep followed threads in account data even where the server has
    /// thread subscriptions, so tests can try both.
    #[doc(hidden)]
    pub fn keep_thread_follows_locally(&self) {
        self.follows.keep_locally();
    }

    /// When we last read a room, by the newest of our read receipts there
    /// (public or private) that covers `thread`: with a thread root, that
    /// thread's own receipt; without, the unthreaded receipt, which covers
    /// the whole room, threads included. `None` when there's none we know.
    pub async fn read_at(&self, room_id: &str, thread: Option<&str>) -> Result<Option<u64>> {
        use matrix_sdk::ruma::events::receipt::{ReceiptThread, ReceiptType};
        let id = matrix_sdk::ruma::OwnedRoomId::try_from(room_id)?;
        let room = self.client.get_room(&id).ok_or_else(|| Error::UnknownRoom(room_id.to_owned()))?;
        let me = self.client.user_id().ok_or(Error::NotLoggedIn)?;
        let thread = match thread {
            Some(root) => ReceiptThread::Thread(matrix_sdk::ruma::OwnedEventId::try_from(root)?),
            None => ReceiptThread::Unthreaded,
        };
        let mut newest = None;
        for kind in [ReceiptType::Read, ReceiptType::ReadPrivate] {
            if let Some((_, receipt)) = room.load_user_receipt(kind, &thread, me).await?
                && let Some(ts) = receipt.ts
            {
                newest = newest.max(Some(u64::from(ts.0)));
            }
        }
        Ok(newest)
    }

    /// Whether this session can read encrypted history, updated as it changes.
    /// When the SDK can't tell whether there's a backup (it asks once, as
    /// the session starts, and an answer that doesn't come, offline say,
    /// leaves it unknown until secret storage changes), it's asked again
    /// here until the homeserver answers.
    pub fn security(&self) -> impl Stream<Item = Security> + use<> {
        enum Change {
            Verified(VerificationState),
            Recovery(matrix_sdk::encryption::recovery::RecoveryState),
            Checked(Recovery),
        }
        let encryption = self.client.encryption();
        let verification = encryption.verification_state();
        let recovery = encryption.recovery().state_stream();
        let current = Security {
            verified: verification.get() == VerificationState::Verified,
            recovery: encryption.recovery().state().into(),
        };
        let checked = match current.recovery {
            Recovery::Unknown => {
                let client = self.client.clone();
                futures_util::stream::once(async move { checked_recovery(&client).await }).left_stream()
            }
            _ => futures_util::stream::empty().right_stream(),
        };
        let changes = futures_util::stream::select(
            futures_util::stream::select(verification.map(Change::Verified), recovery.map(Change::Recovery)),
            checked.map(Change::Checked),
        );
        futures_util::stream::once(async move { current }).chain(changes.scan(current, |state, change| {
            match change {
                Change::Verified(v) => state.verified = v == VerificationState::Verified,
                Change::Recovery(r) => state.recovery = r.into(),
                // The SDK's own answer, when it has one, goes first.
                Change::Checked(r) if state.recovery == Recovery::Unknown => state.recovery = r,
                Change::Checked(_) => {}
            }
            std::future::ready(Some(*state))
        }))
    }


    /// Whether the server holds other keys for this session's device than
    /// this session has: its keys were made anew under the same device ID,
    /// as when its store was lost, and every other session rightly refuses
    /// them ever after. Signing in again, as a new session, is the way out.
    pub async fn keys_changed(&self) -> Result<bool> {
        use matrix_sdk::ruma::api::client::keys::get_keys::v3::Request;
        let user = self.client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
        let device = self.client.device_id().ok_or(Error::NotLoggedIn)?.to_owned();
        let Some(ours) = self.client.encryption().ed25519_key().await else { return Ok(false) };
        let mut request = Request::new();
        request.device_keys.insert(user.clone(), vec![device.clone()]);
        let response = self.client.send(request).await?;
        let Some(raw) = response.device_keys.get(&user).and_then(|devices| devices.get(&device)) else {
            return Ok(false);
        };
        let keys: serde_json::Value = serde_json::from_str(raw.json().get())?;
        let theirs = keys["keys"][format!("ed25519:{device}")].as_str();
        let changed = theirs.is_some_and(|theirs| theirs != ours);
        if changed {
            warn!(%device, "the server holds other keys for this session than it has");
        }
        Ok(changed)
    }

    /// Whether this session can vouch for our others when verifying them:
    /// it holds the account's self-signing key, as one set up here or
    /// verified with the recovery key does, and one verified by emoji
    /// doesn't.
    pub async fn can_vouch(&self) -> bool {
        self.client.encryption().cross_signing_status().await.is_some_and(|k| k.has_self_signing)
    }

    /// The account's sessions, this one first.
    pub async fn devices(&self) -> Result<Vec<crate::devices::DeviceInfo>> {
        crate::devices::list(&self.client).await
    }

    /// Says which app and system this session is, for the account's
    /// sessions lists (ours and Element's).
    pub async fn announce_client(&self, version: &str, os: &str) -> Result<()> {
        crate::devices::announce(&self.client, version, os).await
    }

    /// This session's device ID.
    pub fn device_id(&self) -> Option<String> {
        self.client.device_id().map(|d| d.to_string())
    }

    /// This session's notifications were turned off, here or from another.
    pub async fn notifications_silenced(&self) -> bool {
        crate::devices::silenced(&self.client).await
    }

    /// Turns a session's notifications on or off, ours or another's.
    pub async fn set_device_notifications(&self, device_id: &str, on: bool) -> Result<()> {
        crate::devices::set_notifications(&self.client, device_id, on).await
    }

    pub async fn rename_device(&self, device_id: &str, name: &str) -> Result<()> {
        crate::devices::rename(&self.client, device_id, name).await
    }

    /// Signs other sessions out; see [`crate::devices::sign_out`].
    pub async fn sign_out_devices(
        &self,
        device_ids: &[String],
        password: Option<&str>,
    ) -> Result<crate::devices::SignOut> {
        crate::devices::sign_out(&self.client, device_ids, password).await
    }

    /// Deletes the account for good; see [`crate::devices::delete_account`].
    pub async fn delete_account(&self, password: Option<&str>, erase: bool) -> Result<crate::devices::SignOut> {
        crate::devices::delete_account(&self.client, password, erase).await
    }

    /// A page of the account's website, for accounts on an authentication
    /// service.
    pub async fn account_page(&self, page: crate::devices::Page<'_>) -> Option<String> {
        crate::devices::account_page(&self.client, page).await
    }

    /// Asks our other sessions to verify this one, comparing emoji.
    pub async fn verify_this_session(&self) -> Result<crate::verification::Verification> {
        crate::verification::verify_this_session(&self.client).await
    }

    /// Asks `user_id` to verify with us, in our DM with them.
    pub async fn verify_user(&self, user_id: &str) -> Result<crate::verification::Verification> {
        crate::verification::verify_user(&self.client, user_id).await
    }

    /// The verification in request `flow_id` with `user_id`, while it's
    /// still going.
    pub async fn resume_verification(
        &self,
        user_id: &str,
        flow_id: &str,
    ) -> Result<Option<crate::verification::Verification>> {
        crate::verification::resume(&self.client, user_id, flow_id).await
    }

    /// Whether we've verified `user_id`; none when there's nothing to verify.
    pub async fn user_verified(&self, user_id: &str) -> Result<Option<bool>> {
        crate::verification::user_verified(&self.client, user_id).await
    }

    /// Asks our session `device_id` to verify with this one.
    pub async fn verify_session(&self, device_id: &str) -> Result<crate::verification::Verification> {
        crate::verification::verify_device(&self.client, device_id).await
    }

    /// Verifications our other sessions ask for: the latest, then each new
    /// one.
    pub fn verification_requests(&self) -> watch::Receiver<Option<crate::verification::Verification>> {
        self.verifications.subscribe()
    }

    /// Starts the dehydrated device in the background, now the recovery
    /// key has opened secret storage; see [`crate::dehydration`].
    fn dehydrate(&self, recovery_key: &str) {
        let (client, key) = (self.client.clone(), recovery_key.to_owned());
        tokio::spawn(async move { crate::dehydration::recovered(&client, &key).await });
    }

    /// Sets up secure backup for an account without it: message keys go
    /// up encrypted, and the returned recovery key (or `passphrase`, if
    /// given) gets them back on a new session.
    pub async fn enable_recovery(&self, passphrase: Option<&str>) -> Result<String> {
        let recovery = self.client.encryption().recovery();
        let enable = recovery.enable();
        let enable = match passphrase.map(str::trim).filter(|p| !p.is_empty()) {
            Some(passphrase) => enable.with_passphrase(passphrase),
            None => enable,
        };
        let key = enable.await.map_err(|e| Error::Recovery(e.to_string()))?;
        self.tag_keys.recovered(&self.client, &key, &self.settings_changes).await;
        self.dehydrate(&key);
        Ok(key)
    }

    /// A new recovery key (or `passphrase`) for an account that has
    /// backup; the old one stops working.
    pub async fn reset_recovery_key(&self, passphrase: Option<&str>) -> Result<String> {
        let recovery = self.client.encryption().recovery();
        let reset = recovery.reset_key();
        let reset = match passphrase.map(str::trim).filter(|p| !p.is_empty()) {
            Some(passphrase) => reset.with_passphrase(passphrase),
            None => reset,
        };
        let key = reset.await.map_err(|e| Error::Recovery(e.to_string()))?;
        // Secret storage starts over without our own secrets.
        self.tag_keys.recovered(&self.client, &key, &self.settings_changes).await;
        self.dehydrate(&key);
        Ok(key)
    }

    /// Starts again with a new identity, for when every other session and
    /// the recovery key are gone: the old backup and cross-signing keys are
    /// dropped, so messages only they could open stay locked, and everyone
    /// who'd verified us sees a new identity. The server usually wants to
    /// know it's us first: then this says how, and
    /// [`Self::finish_identity_reset`] carries on.
    pub async fn start_identity_reset(&self) -> Result<IdentityResetAuth> {
        use matrix_sdk::encryption::CrossSigningResetAuthType;
        let recovery = self.client.encryption().recovery();
        let handle = recovery.reset_identity().await.map_err(|e| Error::Recovery(e.to_string()))?;
        let Some(handle) = handle else {
            *self.identity_reset.lock().unwrap() = None;
            return Ok(IdentityResetAuth::None);
        };
        let auth = match handle.auth_type() {
            CrossSigningResetAuthType::OAuth(oauth) => {
                IdentityResetAuth::Browser { url: oauth.approval_url.to_string() }
            }
            CrossSigningResetAuthType::Uiaa(uiaa) => {
                let password = uiaa.auth_info().flows.iter().any(|flow| {
                    flow.stages.iter().all(|stage| *stage == matrix_sdk::ruma::api::client::uiaa::AuthType::Password)
                });
                if password { IdentityResetAuth::Password } else { IdentityResetAuth::Unsupported }
            }
        };
        *self.identity_reset.lock().unwrap() = Some(Arc::new(handle));
        Ok(auth)
    }

    /// Finishes the reset [`Self::start_identity_reset`] began: with the
    /// account's password, or once it's been approved in the browser (this
    /// waits up to two minutes for that).
    pub async fn finish_identity_reset(&self, password: Option<&str>) -> Result<()> {
        use matrix_sdk::encryption::CrossSigningResetAuthType;
        use matrix_sdk::ruma::api::client::uiaa::{MatrixUserIdentifier, UserIdentifier};
        let handle = self.identity_reset.lock().unwrap().clone();
        let handle = handle.ok_or_else(|| Error::Recovery("no reset under way".into()))?;
        let auth = match (handle.auth_type(), password) {
            (CrossSigningResetAuthType::OAuth(oauth), _) => oauth.as_auth_data(),
            (CrossSigningResetAuthType::Uiaa(uiaa), Some(password)) => {
                let user_id = self.client.user_id().ok_or(Error::NotLoggedIn)?;
                uiaa.as_password_auth_data(
                    UserIdentifier::Matrix(MatrixUserIdentifier::new(user_id.to_string())),
                    password.to_owned(),
                )
            }
            (CrossSigningResetAuthType::Uiaa(_), None) => return Err(Error::Recovery("the password is needed".into())),
        };
        handle.reset(auth).await.map_err(|e| Error::Recovery(e.to_string()))?;
        self.identity_reset.lock().unwrap().take();
        Ok(())
    }

    /// Gives up on a reset that was waiting to know it's us. The old
    /// backup is already gone by then; setting up recovery makes a new one.
    pub async fn cancel_identity_reset(&self) {
        let handle = self.identity_reset.lock().unwrap().take();
        if let Some(handle) = handle {
            handle.cancel().await;
        }
    }

    /// Sessions that signed in to our account since we last looked, not
    /// yet verified: now, then every change.
    pub fn new_sessions(&self) -> watch::Receiver<Vec<crate::new_sessions::NewSession>> {
        self.new_sessions.subscribe()
    }

    /// Stops telling us about `device_id`: it was us, or it's dealt with.
    pub fn dismiss_new_session(&self, device_id: &str) {
        self.new_sessions.send_if_modified(|sessions| {
            let before = sessions.len();
            sessions.retain(|s| s.device_id != device_id);
            sessions.len() != before
        });
    }

    /// Verify this session with the account's recovery key or passphrase.
    /// This unlocks key backup, so older encrypted messages can be read.
    pub async fn recover(&self, key: &str) -> Result<()> {
        self.client.encryption().recovery().recover(key.trim()).await.map_err(|e| Error::Recovery(e.to_string()))?;
        self.tag_keys.recovered(&self.client, key.trim(), &self.settings_changes).await;
        self.dehydrate(key.trim());
        Ok(())
    }

    /// The other chat apps the homeserver bridges in; see [`crate::chat_bridges`].
    pub async fn chat_bridges(&self) -> Vec<crate::chat_bridges::Offered> {
        crate::chat_bridges::offered(&self.client).await
    }

    /// A bridge, and our accounts on it. Learns the spaces it keeps our
    /// chats in, for [`crate::chat_apps`].
    pub async fn chat_bridge(&self, bridge: &str) -> Result<crate::chat_bridges::Bridge> {
        let found = crate::chat_bridges::status(&self.client, bridge).await?;
        if learn_app_spaces(&self.client, &self.chat_apps, &found).await {
            self.refresh_servers().await;
        }
        Ok(found)
    }

    /// A chat app's own settings; see [`crate::chat_apps`].
    pub async fn chat_app_settings(&self, app: &str) -> crate::chat_apps::AppSettings {
        self.chat_apps.get(&self.client).await.remove(app).unwrap_or_default()
    }

    /// Changes a chat app's own settings. The spaces it keeps chats in are
    /// learned, not set, and stay as they were.
    pub async fn set_chat_app_settings(&self, app: &str, settings: crate::chat_apps::AppSettings) -> Result<()> {
        let changed = self
            .chat_apps
            .update(&self.client, app, |s| {
                let spaces = std::mem::take(&mut s.spaces);
                *s = crate::chat_apps::AppSettings { spaces, ..settings };
            })
            .await?;
        if changed {
            self.refresh_servers().await;
        }
        Ok(())
    }

    /// Shows a chat app's chat in Direct Messages, or keeps it out: picked
    /// from then on, the app's others staying as they were.
    pub async fn show_app_chat_in_dms(&self, room_id: &str, shown: bool) -> Result<()> {
        let Some(app) = self.chat_apps.app_of(room_id) else { return Ok(()) };
        let others: Vec<String> = self
            .servers
            .borrow()
            .app_chats
            .iter()
            .filter(|(room, a)| *a == app && room != room_id)
            .map(|(room, _)| room.clone())
            .collect();
        let changed = self
            .chat_apps
            .update(&self.client, &app, |s| {
                // What showed before stays showing, as picks.
                let mut picked = match s.in_dms(&app) {
                    crate::chat_apps::InDms::All => others,
                    crate::chat_apps::InDms::Picked => s.picked.clone(),
                    crate::chat_apps::InDms::None => Vec::new(),
                };
                picked.retain(|r| r != room_id);
                if shown {
                    picked.push(room_id.to_owned());
                }
                s.picked = picked;
                s.chosen_dms = Some(crate::chat_apps::InDms::Picked);
                s.rail = true;
            })
            .await?;
        if changed {
            self.refresh_servers().await;
        }
        Ok(())
    }

    /// Starts signing in to a bridged app.
    /// `again` signs a login back in, rather than adding one.
    pub async fn start_bridge_login(
        &self,
        bridge: &str,
        flow: &str,
        again: Option<&str>,
    ) -> Result<crate::chat_bridges::Step> {
        crate::chat_bridges::start(&self.client, bridge, flow, again).await
    }

    /// The chats a bridged app brought in that we're still in.
    pub async fn bridge_chats(&self, bridge: &str) -> Result<usize> {
        Ok(crate::chat_bridges::chats(&self.client, bridge).await?.len())
    }

    /// Leaves every chat a bridged app brought in: how many were left.
    pub async fn leave_bridge_chats(&self, bridge: &str) -> Result<u32> {
        crate::chat_bridges::leave_chats(&self.client, bridge).await
    }

    /// Answers a sign-in step that asked for something.
    pub async fn answer_bridge_login(
        &self,
        bridge: &str,
        step: &crate::chat_bridges::Step,
        values: std::collections::BTreeMap<String, String>,
    ) -> Result<crate::chat_bridges::Step> {
        crate::chat_bridges::answer(&self.client, bridge, step, values).await
    }

    /// Answers a sign-in step done on a web page, with what it left behind.
    pub async fn answer_bridge_cookies(
        &self,
        bridge: &str,
        step: &crate::chat_bridges::Step,
        values: std::collections::BTreeMap<String, String>,
    ) -> Result<crate::chat_bridges::Step> {
        crate::chat_bridges::answer_cookies(&self.client, bridge, step, values).await
    }

    /// Waits on a sign-in step that showed something (a code to scan).
    pub async fn wait_bridge_login(&self, bridge: &str, step: &crate::chat_bridges::Step) -> Result<crate::chat_bridges::Step> {
        crate::chat_bridges::wait(&self.client, bridge, step).await
    }

    /// Gives up signing in to a bridged app.
    pub async fn cancel_bridge_login(&self, bridge: &str, process: &str) -> Result<()> {
        crate::chat_bridges::cancel(&self.client, bridge, process).await
    }

    /// Signs an account of ours out of a bridged app.
    pub async fn log_out_of_bridge(&self, bridge: &str, login: &str) -> Result<()> {
        crate::chat_bridges::log_out(&self.client, bridge, login).await
    }

    /// A message box's draft from our other devices; see [`crate::carry_on`].
    pub async fn synced_draft(&self, key: &str) -> Option<crate::carry_on::Draft> {
        crate::carry_on::get(&self.tag_keys, &self.client, key).await
    }

    /// Where we were reading in a room, on whichever of our devices was last.
    pub async fn synced_reading(&self, key: &str) -> Option<crate::carry_on::Reading> {
        crate::carry_on::reading(&self.tag_keys, &self.client, key).await
    }

    /// Keeps where we were reading in a room for our other devices.
    pub async fn sync_reading(&self, key: &str, reading: crate::carry_on::Reading) -> Result<()> {
        crate::carry_on::set_reading(&self.tag_keys, &self.client, key, reading).await
    }

    /// Keeps a message box's draft for our other devices; empty when it's gone.
    pub async fn sync_draft(&self, key: &str, draft: crate::carry_on::Draft) -> Result<()> {
        crate::carry_on::set(&self.tag_keys, &self.client, key, draft).await
    }

    /// Where we scrobble, without the tokens; see [`crate::scrobble`].
    pub async fn scrobbling(&self) -> crate::scrobble::View {
        self.scrobbling.view(&self.tag_keys, &self.client).await
    }

    /// The Jellyfin servers we're signed in to.
    pub async fn jellyfin_servers(&self) -> Vec<crate::jellyfin::Server> {
        crate::jellyfin::servers(&self.tag_keys, &self.client).await
    }

    /// Signs in to the Jellyfin server at `address`.
    pub async fn jellyfin_sign_in(&self, address: &str, name: &str, password: &str) -> Result<crate::jellyfin::Server> {
        crate::jellyfin::sign_in(&self.tag_keys, &self.client, address, name, password).await
    }

    /// Signs out of a Jellyfin server.
    pub async fn jellyfin_sign_out(&self, server_id: &str) -> Result<()> {
        crate::jellyfin::sign_out(&self.tag_keys, &self.client, server_id).await
    }

    /// What's in a Jellyfin library or folder, its libraries with none, or
    /// what matches `search`.
    pub async fn jellyfin_items(
        &self,
        server_id: &str,
        parent: Option<&str>,
        search: Option<&str>,
    ) -> Result<Vec<crate::jellyfin::Item>> {
        crate::jellyfin::items(&self.tag_keys, &self.client, server_id, parent, search).await
    }

    /// Where we stream a Jellyfin item from, with our own sign-in.
    pub async fn jellyfin_stream(&self, server_id: &str, item: &str) -> Result<String> {
        crate::jellyfin::stream_url(&self.tag_keys, &self.client, server_id, item).await
    }

    /// Scrobbles to ListenBrainz, or a server at `url` speaking its API,
    /// with `token`; the account's name, as the server says.
    pub async fn connect_listenbrainz(&self, token: &str, url: Option<&str>) -> Result<String> {
        self.scrobbling
            .connect_listenbrainz(&self.tag_keys, &self.client, token, url)
            .await
    }

    /// Stops scrobbling to ListenBrainz.
    pub async fn disconnect_listenbrainz(&self) -> Result<()> {
        self.scrobbling.disconnect_listenbrainz(&self.tag_keys, &self.client).await
    }

    /// Begins letting Miscord into Last.fm, or a server at `url` speaking
    /// its API, with the API `key` and `secret` made there: the page where
    /// it's approved.
    pub async fn begin_lastfm(&self, key: &str, secret: &str, url: Option<&str>) -> Result<String> {
        self.scrobbling.begin_lastfm(key, secret, url).await
    }

    /// Who approved Miscord on Last.fm, once they have; `None` until then.
    pub async fn finish_lastfm(&self) -> Result<Option<String>> {
        self.scrobbling.finish_lastfm(&self.tag_keys, &self.client).await
    }

    /// Stops scrobbling to Last.fm.
    pub async fn disconnect_lastfm(&self) -> Result<()> {
        self.scrobbling.disconnect_lastfm(&self.tag_keys, &self.client).await
    }

    /// Whether what our scrobbling services say we're playing is shown,
    /// while nothing plays here.
    pub async fn set_scrobble_show_heard(&self, on: bool) -> Result<()> {
        self.scrobbling.set_show_heard(&self.tag_keys, &self.client, on).await
    }

    /// Leaves `players` to scrobble on their own.
    pub async fn set_scrobble_skip_players(&self, players: Vec<String>) -> Result<()> {
        self.scrobbling
            .set_skip_players(&self.tag_keys, &self.client, players)
            .await
    }

    /// Our private tags on people; see [`crate::user_tags`].
    pub async fn user_tags(&self) -> crate::user_tags::TagsView {
        self.tag_keys.view(&self.client).await
    }

    /// Puts `tags` on `user_id`, replacing theirs; none takes them all off.
    pub async fn set_user_tags(&self, user_id: &str, tags: Vec<crate::user_tags::UserTag>) -> Result<()> {
        matrix_sdk::ruma::UserId::parse(user_id)?;
        self.tag_keys.set(&self.client, user_id, tags).await
    }

    /// The signed-in user's display name and avatar.
    pub async fn profile(&self) -> Result<Profile> {
        let user_id = self.client.user_id().ok_or(Error::NotLoggedIn)?.to_string();
        let profile = self.client.account().fetch_user_profile().await?;
        Ok(Profile {
            user_id,
            display_name: profile.get_static::<matrix_sdk::ruma::api::client::profile::DisplayName>().ok().flatten(),
            avatar_url: profile
                .get_static::<matrix_sdk::ruma::api::client::profile::AvatarUrl>()
                .ok()
                .flatten()
                .map(|u| u.to_string()),
        })
    }

    /// Someone's profile card: name, avatar and the extended fields.
    /// Our private note about someone; see [`crate::notes`].
    pub async fn note(&self, user_id: &str) -> Option<String> {
        crate::notes::note(&self.client, user_id).await
    }

    /// Keeps our private note about someone; blank removes it.
    pub async fn set_note(&self, user_id: &str, text: &str) -> Result<()> {
        crate::notes::set_note(&self.client, user_id, text).await
    }

    /// The emoji we use most, with their counts; see [`crate::recent_emoji`].
    pub async fn recent_emoji(&self) -> Vec<(String, u64)> {
        crate::recent_emoji::recent(&self.client).await
    }

    /// Counts a use of an emoji (or a custom emoji's `mxc://` URI).
    pub async fn use_emoji(&self, emoji: &str) -> Result<Vec<(String, u64)>> {
        crate::recent_emoji::add(&self.client, emoji).await
    }

    pub async fn user_card(&self, user_id: &str) -> Result<crate::profiles::UserCard> {
        let user_id = matrix_sdk::ruma::OwnedUserId::try_from(user_id)?;
        let fields = crate::profiles::fetch_fields(&self.client, &user_id).await?;
        let card = crate::profiles::card_of(user_id.as_str(), &fields);
        self.profile_cache.put(&self.client, user_id.as_str(), fields);
        Ok(self.checked_card(&user_id, card).await)
    }

    /// The profiles kept from before, read from disk the first time, with
    /// when each was fetched (ms since the epoch; 0 for one sync says has
    /// changed since). They're as they were: ask [`Session::user_card`]
    /// for anything that matters.
    pub async fn kept_user_cards(&self) -> Vec<(crate::profiles::UserCard, u64)> {
        self.profile_cache.load(&self.client).await;
        let mut cards = Vec::new();
        for (user_id, kept) in self.profile_cache.all() {
            let Ok(id) = matrix_sdk::ruma::OwnedUserId::try_from(user_id.as_str()) else { continue };
            let card = crate::profiles::card_of(&user_id, &kept.fields);
            cards.push((self.checked_card(&id, card).await, kept.at));
        }
        cards
    }

    /// The people whose name or avatar sync shows has changed, whose kept
    /// profiles are out of date.
    pub fn profile_changes(&self) -> broadcast::Receiver<String> {
        self.profile_cache.changes()
    }

    /// `card` with its worn tag checked against the server's.
    async fn checked_card(
        &self,
        user_id: &matrix_sdk::ruma::UserId,
        mut card: crate::profiles::UserCard,
    ) -> crate::profiles::UserCard {
        if let Some(worn) = card.server_tag.take() {
            card.server_tag = self.check_worn_tag(user_id, worn).await;
        }
        card
    }

    /// A worn tag as its server has it, when we're in the server too: none
    /// if the server has dropped its tag or they aren't a member. Servers
    /// we're not in can't be asked, so their tags show as worn.
    async fn check_worn_tag(
        &self,
        user_id: &matrix_sdk::ruma::UserId,
        worn: crate::profiles::WornTag,
    ) -> Option<crate::profiles::WornTag> {
        let Ok(room) = self.joined_room(&worn.server_id) else { return Some(worn) };
        if room.state() != matrix_sdk::RoomState::Joined {
            return Some(worn);
        }
        let look = match self.looks.get(&worn.server_id) {
            Some(look) => look,
            None => match crate::servers::fetch_look(&self.client, room.room_id()).await {
                Ok(parts) => {
                    self.looks.set(&worn.server_id, parts.clone());
                    parts.look()
                }
                Err(_) => return Some(worn),
            },
        };
        let tag = look.tag?;
        // Members not loaded yet count; only someone we know has gone doesn't.
        if let Ok(Some(member)) = room.get_member_no_sync(user_id).await
            && *member.membership() != matrix_sdk::ruma::events::room::member::MembershipState::Join
        {
            return None;
        }
        Some(crate::profiles::WornTag { server_id: worn.server_id, tag })
    }

    /// Whether the server lets us set pronouns, bio, banner and the like.
    pub async fn can_edit_profile_extras(&self) -> bool {
        crate::profiles::can_edit_extras(&self.client).await
    }

    pub async fn edit_profile(&self, edit: crate::profiles::ProfileEdit) -> Result<()> {
        let shares_zone = match &edit {
            crate::profiles::ProfileEdit::ShareTimeZone(on) => Some(*on),
            _ => None,
        };
        let (expires, status) = match &edit {
            crate::profiles::ProfileEdit::Status(s) => (Some(s.as_ref().and_then(|s| s.expires_ts)), Some(s.clone())),
            _ => (None, None),
        };
        // A rename's rewritten memberships get our server profiles back as
        // they sync in (keep_server_look).
        crate::profiles::edit(&self.client, edit).await?;
        if let Some(expires) = expires {
            self.status_expires.store(expires.unwrap_or(0), Ordering::SeqCst);
        }
        if let Some(status) = status {
            self.own_status.set(status.filter(|s| !s.emoji.trim().is_empty() || !s.text.trim().is_empty()));
        }
        if let Some(on) = shares_zone {
            self.own_status.set_shares_zone(on);
        }
        if let Some(me) = self.client.user_id() {
            self.profile_cache.stale(&self.client, me.as_str());
        }
        Ok(())
    }

    /// What this device sees being played of `kind`, from a source of its
    /// own; see [`crate::activity`].
    pub fn set_activity_here(&self, kind: crate::activity::Kind, seen: Option<crate::activity::Seen>) {
        self.activity.set_here(kind, seen);
    }

    /// How talking to OBS goes, for the Live mark.
    pub fn obs_state(&self) -> crate::activity_obs::ObsState {
        self.activity.obs_state()
    }

    /// Whether this device has OBS's password.
    pub fn has_obs_password(&self) -> bool {
        crate::activity_obs::password(&self.activity.data_dir()).is_some()
    }

    /// Keeps OBS's password on this device alone (None forgets it).
    pub fn set_obs_password(&self, password: Option<&str>) -> Result<()> {
        self.activity
            .set_obs_password(password)
            .map_err(|e| Error::Invalid(format!("Couldn't keep the password: {e}")))
    }

    /// What all our devices together say we're playing: now, then each
    /// change; see [`crate::activity::merge`].
    pub fn watch_playing(&self) -> tokio::sync::watch::Receiver<crate::activity::Shown> {
        self.activity.watch_shown()
    }

    /// What a program on this computer says we're playing, through our
    /// API; see [`crate::activity::ActivityHub::set_told`].
    pub fn set_told_playing(&self, activity: Option<crate::activity::Activity>) {
        self.activity.set_told(activity);
    }

    /// Clears our status once its time is up; see
    /// [`crate::profiles::clear_expired_status`].
    async fn clear_expired_status(&self) {
        let expires = self.status_expires.load(Ordering::SeqCst);
        let now: u64 = matrix_sdk::ruma::MilliSecondsSinceUnixEpoch::now().get().into();
        if expires == 0 || (expires != STATUS_UNKNOWN && expires > now) {
            return;
        }
        match crate::profiles::clear_expired_status(&self.client).await {
            Ok(next) => self.status_expires.store(next.unwrap_or(0), Ordering::SeqCst),
            Err(e) => debug!("couldn't clear our status: {e}"),
        }
    }

    /// A new avatar or banner from image bytes, or `None` to remove it.
    pub async fn set_profile_image(
        &self,
        which: crate::profiles::ProfileImage,
        image: Option<(Vec<u8>, String)>,
    ) -> Result<()> {
        crate::profiles::set_image(&self.client, which, image).await
    }

    pub async fn thumbnail(&self, mxc: &str, size: u32, animated: bool) -> Result<Vec<u8>> {
        crate::media::thumbnail(&self.client, mxc, size, animated).await
    }

    pub async fn attachment(&self, source_json: &str, max_size: Option<u32>) -> Result<Vec<u8>> {
        crate::media::attachment(&self.client, source_json, max_size).await
    }

    /// Where to stream an unencrypted attachment from; see [`crate::media::stream`].
    pub async fn stream_attachment(&self, source_json: &str) -> Result<Option<(String, Option<String>)>> {
        crate::media::stream(&self.client, source_json).await
    }

    /// [`Session::save_attachment`], telling `progress` the bytes so far
    /// and the total.
    pub async fn download_attachment(
        &self,
        source_json: &str,
        path: &std::path::Path,
        progress: impl Fn(u64, Option<u64>) + Send,
    ) -> Result<()> {
        crate::media::save_with_progress(&self.client, source_json, path, progress).await
    }

    /// Whether the transcript model is on this device; see [`crate::transcripts`].
    pub fn have_transcript_model(&self) -> bool {
        crate::transcripts::have_model(&self.data_dir)
    }

    /// Fetches the transcript model, telling `progress` the bytes so far of
    /// the whole.
    pub async fn fetch_transcript_model(&self, progress: impl Fn(u64, u64) + Send + Sync) -> Result<()> {
        crate::transcripts::fetch_model(&self.data_dir, progress).await
    }

    /// Deletes the transcript model from this device.
    pub fn forget_transcript_model(&self) -> Result<()> {
        crate::transcripts::forget_model(&self.data_dir)
    }

    /// Where a voice message's transcript is kept: in the store, encrypted
    /// as the rest of it, by the file's address, as the same file is the
    /// same words wherever it's sent.
    fn transcript_key(source_json: &str) -> Result<Vec<u8>> {
        let uri = match serde_json::from_str(source_json)? {
            matrix_sdk::ruma::events::room::MediaSource::Plain(uri) => uri,
            matrix_sdk::ruma::events::room::MediaSource::Encrypted(file) => file.url,
        };
        Ok(format!("com.miscord.transcript:{uri}").into_bytes())
    }

    /// The transcript kept for a voice message, when one was made here.
    pub async fn voice_transcript(&self, source_json: &str) -> Result<Option<crate::transcripts::Transcript>> {
        let key = Self::transcript_key(source_json)?;
        let kept = self.client.state_store().get_custom_value(&key).await.map_err(|e| Error::Media(e.to_string()))?;
        Ok(kept.and_then(|bytes| serde_json::from_slice(&bytes).ok()))
    }

    /// What a voice message says, made on this device and kept; the one kept
    /// when there is one.
    pub async fn transcribe_voice(&self, source_json: &str) -> Result<crate::transcripts::Transcript> {
        if let Some(kept) = self.voice_transcript(source_json).await? {
            return Ok(kept);
        }
        let ogg = crate::media::attachment(&self.client, source_json, None).await?;
        let transcript = crate::transcripts::transcribe(&self.data_dir, ogg).await?;
        let key = Self::transcript_key(source_json)?;
        if let Err(e) = self.client.state_store().set_custom_value(&key, serde_json::to_vec(&transcript)?).await {
            tracing::warn!("couldn't keep a transcript: {e}");
        }
        Ok(transcript)
    }

    pub async fn save_attachment(&self, source_json: &str, path: &std::path::Path) -> Result<()> {
        crate::media::save(&self.client, source_json, path).await
    }

    pub async fn link_preview(&self, url: &str) -> Result<Option<crate::link_preview::LinkPreview>> {
        crate::link_preview::fetch(&self.client, url).await
    }

    /// Our name colour in a server alone (MSC4522's per-room colour): set in
    /// our membership of the server and each of its channels we're in, and
    /// remembered in the account to be put back when the homeserver drops
    /// it. `None` goes back to our profile's colour.
    pub async fn set_server_name_color(
        &self,
        space_id: &str,
        name: Option<crate::profiles::NameColor>,
    ) -> Result<()> {
        let space = self.joined_room(space_id)?;
        crate::profiles::remember_server_name_color(&self.client, space_id, name.clone()).await?;
        for room in std::iter::once(space).chain(self.server_rooms(space_id)) {
            crate::profiles::set_room_name_color(&room, name.clone()).await?;
        }
        Ok(())
    }

    /// The name colour we picked for a server.
    pub async fn server_name_color(&self, space_id: &str) -> Result<Option<crate::profiles::NameColor>> {
        Ok(crate::profiles::server_name_colors(&self.client).await.remove(space_id))
    }

    /// How we look in one server, over our profile: a nickname, avatar,
    /// bio and banner of its own, set in our membership of the server and
    /// each of its channels we're in, and remembered in the account to be
    /// put back when the homeserver rewrites them. An empty profile goes
    /// back to our own.
    pub async fn set_server_profile(&self, space_id: &str, profile: crate::profiles::ServerProfile) -> Result<()> {
        let profile = profile.checked()?;
        let space = self.joined_room(space_id)?;
        crate::profiles::remember_server_profile(&self.client, space_id, &profile).await?;
        let global = crate::profiles::global_name_and_avatar(&self.client).await?;
        for room in std::iter::once(space).chain(self.server_rooms(space_id)) {
            crate::profiles::put_server_look(&room, Some(&profile), None, &global).await?;
        }
        Ok(())
    }

    /// The profile we set for a server; empty when we haven't.
    pub async fn server_profile(&self, space_id: &str) -> crate::profiles::ServerProfile {
        crate::profiles::server_profiles(&self.client).await.remove(space_id).unwrap_or_default()
    }

    /// Uploads a picture for later use, such as a server avatar, giving its
    /// `mxc://` URI.
    pub async fn upload_picture(&self, data: Vec<u8>, filename: &str) -> Result<String> {
        Ok(crate::media::upload_picture(&self.client, data, filename).await?.to_string())
    }

    /// Someone's profile card as a server shows it: the bio and banner they
    /// set for it over their profile's.
    pub async fn user_card_in(&self, user_id: &str, server_id: &str) -> Result<crate::profiles::UserCard> {
        use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState;
        use matrix_sdk::ruma::events::StateEventType;

        let mut card = self.user_card(user_id).await?;
        let Ok(space) = self.joined_room(server_id) else { return Ok(card) };
        if card.activity_by_server {
            let now = crate::model::roles::now_ms();
            (card.activity, card.activity_until) = crate::activity_servers::shown_in(&self.room_state, &self.client, &space, user_id, now).await;
        }
        let Ok(Some(RawAnySyncOrStrippedState::Sync(raw))) =
            space.get_state_event(StateEventType::RoomMember, user_id).await
        else {
            return Ok(card);
        };
        let event: serde_json::Value = serde_json::from_str(raw.json().get()).unwrap_or_default();
        let content = event.get("content").cloned().unwrap_or_default();
        if content.get("membership").and_then(serde_json::Value::as_str) != Some("join") {
            return Ok(card);
        }
        let extras = crate::profiles::ServerProfile::extras_of(&content);
        card.bio = extras.bio.or(card.bio);
        card.banner_url = extras.banner_url.or(card.banner_url);
        card.label = extras.label;
        Ok(card)
    }

    /// Whether members of `server_id` may show what they're playing there
    /// (server by server), as its power levels say.
    pub async fn activity_allowed(&self, server_id: &str) -> Result<bool> {
        Ok(crate::activity_servers::allowed(&self.joined_room(server_id)?).await)
    }

    /// Whether we may show what we're playing in `server_id`.
    pub async fn may_show_activity_in(&self, server_id: &str) -> Result<bool> {
        let space = self.joined_room(server_id)?;
        let user = self.client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
        Ok(crate::activity_servers::may_set(&space, &user).await)
    }

    /// Lets members of `server_id` show what they're playing there, or
    /// takes that back.
    pub async fn allow_activity(&self, server_id: &str, on: bool) -> Result<()> {
        crate::activity_servers::allow(&self.joined_room(server_id)?, on).await?;
        self.activity.wake();
        Ok(())
    }

    /// Who `user_id`, someone brought over from Discord, is in the server
    /// now that they've moved; None for anyone else, or before they have.
    pub async fn discord_now_known_as(&self, server_id: &str, user_id: &str) -> Result<Option<String>> {
        let space = matrix_sdk::ruma::OwnedRoomId::try_from(server_id)?;
        Ok(crate::discord_bridge::now_known_as(&self.client, &space, user_id).await)
    }

    /// When `user_id` joined the server, in milliseconds since the epoch.
    /// Their membership event is only its latest change (a nickname, a
    /// server profile put back), so the chain of changes is followed back
    /// to the join. None when it can't be told: they aren't in it, or
    /// history from then can't be seen.
    pub async fn member_since(&self, server_id: &str, user_id: &str) -> Result<Option<u64>> {
        use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState;
        use matrix_sdk::ruma::events::StateEventType;

        let space = self.joined_room(server_id)?;
        let mut state = space.get_state_event(StateEventType::RoomMember, user_id).await?;
        if state.is_none() {
            // Members are loaded lazily: theirs may not be here yet.
            space.sync_members().await?;
            state = space.get_state_event(StateEventType::RoomMember, user_id).await?;
        }
        let Some(RawAnySyncOrStrippedState::Sync(raw)) = state else {
            return Ok(None);
        };
        let mut event: serde_json::Value = serde_json::from_str(raw.json().get()).unwrap_or_default();
        let Some(latest) = event.get("event_id").and_then(serde_json::Value::as_str).map(str::to_owned) else {
            return Ok(None);
        };
        if let Some(known) = self.member_since.lock().unwrap().get(&latest) {
            return Ok(*known);
        }
        if member_field(&event, "membership") != Some("join") {
            return Ok(None);
        }
        let mut since = None;
        // Each nickname or picture change is a step; past this many, give up.
        for _ in 0..MEMBER_HISTORY_STEPS {
            let ts = event.get("origin_server_ts").and_then(serde_json::Value::as_u64);
            let before = event.pointer("/unsigned/prev_content/membership").and_then(serde_json::Value::as_str);
            if before.is_some_and(|m| m != "join") {
                since = ts;
                break;
            }
            let replaces = event.pointer("/unsigned/replaces_state").and_then(serde_json::Value::as_str);
            let Some(replaces) = replaces.and_then(|id| matrix_sdk::ruma::EventId::parse(id).ok()) else {
                // Nothing before it: the first membership there was.
                since = if before.is_none() { ts } else { None };
                break;
            };
            let Ok(previous) = space.event(&replaces, None).await else { break };
            let previous: serde_json::Value = serde_json::from_str(previous.raw().json().get()).unwrap_or_default();
            if member_field(&previous, "membership") != Some("join") {
                since = ts;
                break;
            }
            event = previous;
        }
        self.member_since.lock().unwrap().insert(latest, since);
        Ok(since)
    }

    /// Puts our server profiles and name colours back into all our
    /// memberships, in the background, once at start: they may have been
    /// rewritten while we were away. After that, keep_server_look follows
    /// each membership as it syncs.
    fn restore_server_looks(&self) {
        let rooms: Vec<(String, Vec<matrix_sdk::Room>)> = self
            .servers
            .borrow()
            .servers
            .iter()
            .map(|s| s.space_id.clone())
            .collect::<Vec<_>>()
            .into_iter()
            .map(|space| {
                let rooms = self.joined_room(&space).into_iter().chain(self.server_rooms(&space)).collect();
                (space, rooms)
            })
            .collect();
        let client = self.client.clone();
        tokio::spawn(async move {
            let colors = crate::profiles::server_name_colors(&client).await;
            let profiles = crate::profiles::server_profiles(&client).await;
            if colors.is_empty() && profiles.is_empty() {
                return;
            }
            let global = match crate::profiles::global_name_and_avatar(&client).await {
                Ok(global) => global,
                Err(e) => return warn!("couldn't fetch our profile to put server profiles back: {e}"),
            };
            for (space, rooms) in rooms {
                let profile = profiles.get(&space);
                let color = colors.get(&space).map(|c| Some(c.clone()));
                if profile.is_none() && color.is_none() {
                    continue;
                }
                for room in rooms {
                    if let Err(e) = crate::profiles::put_server_look(&room, profile, color.clone(), &global).await {
                        warn!("couldn't put our server profile back in {}: {e}", room.room_id());
                    }
                }
            }
        });
    }

    pub async fn member_groups(&self, room_id: &str, server_id: Option<&str>) -> Result<Vec<MemberGroup>> {
        let roles = match server_id {
            Some(id) => match self.roles.get(id) {
                Some(config) => Some(config),
                None => self.server_roles(id).await.ok().map(|r| r.0),
            },
            None => None,
        };
        crate::members::member_groups(&self.client, room_id, server_id, roles.as_ref()).await
    }

    /// Log out on the server and delete local data.
    ///
    /// Local data goes even if the server can't be told (offline, or it
    /// already ended the session), so the next login starts clean. It goes
    /// too while something else (a background check) still holds this
    /// session; that only finishes on files no longer there.
    pub async fn logout(&self) -> Result<()> {
        if let Some(Some(service)) = self.sliding.get() {
            service.stop().await;
        }
        let result = self.client.logout().await;
        forget_store(&self.data_dir)?;
        Ok(result?)
    }
}

/// Whether a room is the note to self: a DM whose only `m.direct` person
/// is us.
pub(crate) fn is_note_to_self(room: &matrix_sdk::Room, me: &matrix_sdk::ruma::UserId) -> bool {
    let targets = room.direct_targets();
    targets.len() == 1 && targets.iter().all(|t| t.as_user_id() == Some(me))
}

/// Whether a state event is our own membership, joined: a channel just
/// joined, or the homeserver rewriting it after a change of name or avatar.
/// Marks someone's kept profile stale when a membership event shows their
/// name or avatar changed.
fn profile_changed(profiles: &Arc<crate::profile_cache::ProfileCache>, room: &matrix_sdk::Room, event: &str) {
    if !event.contains("m.room.member") {
        return;
    }
    let Ok(event) = serde_json::from_str::<serde_json::Value>(event) else { return };
    if let Some(user_id) = crate::profile_cache::changed_by(&event) {
        profiles.stale(&room.client(), user_id);
    }
}

fn own_join(room: &matrix_sdk::Room, event: &str) -> bool {
    let Ok(event) = serde_json::from_str::<serde_json::Value>(event) else { return false };
    event["type"] == "m.room.member"
        && event["state_key"].as_str() == Some(room.own_user_id().as_str())
        && event["content"]["membership"] == "join"
}

/// Puts our server profile and name colour back into our membership of a
/// server's room, when the server has them and it lacks them: for a channel
/// just joined, or after the homeserver rewrote it with our profile's name,
/// whichever app changed that.
async fn keep_server_look(room: matrix_sdk::Room, servers: watch::Receiver<ServerList>) {
    // Let the server list catch up with a channel just joined, and a
    // rename reach the rest of our rooms.
    tokio::time::sleep(RESTORE_LOOK_AFTER).await;
    let room_id = room.room_id().as_str();
    let space = servers
        .borrow()
        .servers
        .iter()
        .find(|s| s.space_id == room_id || s.all_channels().any(|c| c.room_id == room_id))
        .map(|s| s.space_id.clone());
    let Some(space) = space else { return };
    let client = room.client();
    let profile = crate::profiles::server_profiles(&client).await.remove(&space);
    let color = crate::profiles::server_name_colors(&client).await.remove(&space).map(Some);
    if profile.is_none() && color.is_none() {
        return;
    }
    let global = match crate::profiles::global_name_and_avatar(&client).await {
        Ok(global) => global,
        Err(e) => return warn!("couldn't fetch our profile to keep a server profile: {e}"),
    };
    // Sends nothing when it's already so, as after our own fix arrives.
    if let Err(e) = crate::profiles::put_server_look(&room, profile.as_ref(), color, &global).await {
        warn!("couldn't put our server profile back in {room_id}: {e}");
    }
}

/// Deletes the local store: on signing out, and before a new sign-in, when
/// whatever is left belongs to a session that's no longer saved. The new
/// device's keys can't share it with the old one's.
pub fn forget_store(data_dir: &Path) -> Result<()> {
    for dir in [data_dir.join("store"), data_dir.join(SEARCH_INDEX), cache_dir(data_dir)] {
        if dir.exists() {
            std::fs::remove_dir_all(dir)?;
        }
    }
    let _ = std::fs::remove_file(data_dir.join(SLIDING_SYNC_READY));
    crate::tokens::TokenFile::forget(data_dir);
    Ok(())
}

/// Synapse keeps separate to-device positions for `/sync` and sliding sync,
/// and rejects a `/sync` one in a sliding sync request. matrix-sdk means to
/// drop it when that happens, but no longer recognises Synapse's error, so a
/// store that has only seen `/sync` drops it here before the client opens.
/// `/sync` itself doesn't use it.
async fn forget_sync_v2_to_device_token(data_dir: &Path, passphrase: Option<&str>) {
    use matrix_sdk_base::crypto::store::CryptoStore;
    let store_dir = data_dir.join("store");
    if data_dir.join(SLIDING_SYNC_READY).exists() || !store_dir.exists() {
        return;
    }
    let result = async {
        let store = matrix_sdk::SqliteCryptoStore::open(&store_dir, passphrase).await.map_err(|e| e.to_string())?;
        store.delete_next_batch_token().await.map_err(|e| e.to_string())
    };
    if let Err(e) = result.await {
        warn!("couldn't clear the old to-device token: {e}");
    }
}

pub(crate) fn parse_via(via: &[String]) -> Result<Vec<OwnedServerName>> {
    Ok(via.iter().map(|s| s.parse()).collect::<Result<_, _>>()?)
}


/// Notes a lockdown we lifted, before sync brings it back.
fn lifted(room_state: &crate::room_state::RoomState, server: &matrix_sdk::Room) {
    room_state.wrote(
        server.room_id().as_str(),
        crate::lockdown::LOCKDOWN,
        "",
        server.own_user_id().as_str(),
        serde_json::json!({}),
    );
}


/// A username as the homeserver keeps it, for signing in there: its own
/// part, lowercase, so "Alice" (a phone's keyboard starting it with a
/// capital) and "@Alice:example.org" are both "alice". Synapse takes either
/// and lowercases them itself; MAS, which signs in for servers that use it,
/// looks the name up as it's given and found neither.
fn login_name(input: &str) -> String {
    let name = input.trim();
    let name = match name.strip_prefix('@').and_then(|rest| rest.split_once(':')) {
        Some((local, _server)) => local,
        None => name,
    };
    name.to_lowercase()
}

/// Keeps the spaces `bridge` holds our chats in with its app's settings,
/// adding to those already known (a signed-out login's space still holds
/// its chats). Whether any were new.
async fn learn_app_spaces(
    client: &Client,
    chat_apps: &crate::chat_apps::ChatApps,
    bridge: &crate::chat_bridges::Bridge,
) -> bool {
    let spaces: Vec<String> = bridge.logins.iter().filter_map(|l| l.space.clone()).collect();
    if spaces.is_empty() {
        return false;
    }
    chat_apps
        .update(client, &bridge.id, |s| {
            for space in spaces {
                if !s.spaces.contains(&space) {
                    s.spaces.push(space);
                }
            }
        })
        .await
        .unwrap_or_else(|e| {
            warn!(bridge = bridge.id, "couldn't keep the chat app's spaces: {e}");
            false
        })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn usernames_are_signed_in_lowercase() {
        assert_eq!(login_name(" Alice "), "alice");
        assert_eq!(login_name("@Alice:example.org"), "alice", "the server's the one signed in at");
        assert_eq!(login_name("alice"), "alice");
    }

    #[test]
    fn caches_move_out_of_the_store_and_the_rest_stays() {
        let root = std::env::temp_dir().join(format!("miscord-caches-{}", std::process::id()));
        let (store, cache) = (root.join("data/store"), root.join("cache/matrix"));
        std::fs::create_dir_all(&store).unwrap();
        for name in [
            "matrix-sdk-state.sqlite3",
            "matrix-sdk-crypto.sqlite3",
            "matrix-sdk-event-cache.sqlite3",
            "matrix-sdk-event-cache.sqlite3-wal",
            "matrix-sdk-media.sqlite3",
        ] {
            std::fs::write(store.join(name), name).unwrap();
        }
        move_caches_between(&store, &cache);
        let names = |dir: &Path| {
            let mut names: Vec<_> =
                std::fs::read_dir(dir).unwrap().map(|e| e.unwrap().file_name().into_string().unwrap()).collect();
            names.sort();
            names
        };
        assert_eq!(names(&store), ["matrix-sdk-crypto.sqlite3", "matrix-sdk-state.sqlite3"]);
        assert_eq!(
            names(&cache),
            ["matrix-sdk-event-cache.sqlite3", "matrix-sdk-event-cache.sqlite3-wal", "matrix-sdk-media.sqlite3"]
        );
        assert_eq!(std::fs::read_to_string(cache.join("matrix-sdk-media.sqlite3")).unwrap(), "matrix-sdk-media.sqlite3");

        // A cache already in place wins; the stale copy is dropped.
        std::fs::write(store.join("matrix-sdk-media.sqlite3"), "old").unwrap();
        move_caches_between(&store, &cache);
        assert!(!store.join("matrix-sdk-media.sqlite3").exists());
        assert_eq!(std::fs::read_to_string(cache.join("matrix-sdk-media.sqlite3")).unwrap(), "matrix-sdk-media.sqlite3");
        std::fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn each_store_has_its_own_cache_folder() {
        let base = Path::new("/cache");
        assert_eq!(cache_dir_under(Some(base), Path::new("/data/matrix")), Path::new("/cache/matrix"));
        assert_eq!(cache_dir_under(Some(base), Path::new("/data/matrix-b2")), Path::new("/cache/matrix-b2"));
        assert_eq!(cache_dir_under(None, Path::new("/data/matrix")), Path::new("/data/matrix/store"));
    }

    #[test]
    fn sync_retries_back_off_and_reset() {
        let backoff = Backoff::new();
        assert!(!backoff.reset());
        let waits: Vec<u64> = (0..7).map(|_| backoff.next().as_secs()).collect();
        assert_eq!(waits, [1, 2, 4, 8, 16, 30, 30]);
        assert!(backoff.reset());
        assert_eq!(backoff.next(), RETRY_MIN);
    }

    #[test]
    fn password_sessions_saved_before_oauth_still_load() {
        let json = r#"{"homeserver":"https://example.org/","session":{"user_id":"@me:example.org","device_id":"DEV","access_token":"tok"}}"#;
        let stored: StoredSession = serde_json::from_str(json).unwrap();
        assert!(stored.oauth.is_none());
        assert_eq!(stored.session.unwrap().meta.device_id, "DEV");
    }

    #[test]
    fn tokens_refreshed_after_the_session_was_saved_are_restored() {
        use crate::tokens::Saved;
        let json = r#"{"homeserver":"https://example.org/","oauth":{"client_id":"01ABC","user_id":"@me:example.org","device_id":"DEV","access_token":"old","refresh_token":"used"},"saved_at":100}"#;
        let refreshed = |at_ms, device_id: &str| Saved {
            user_id: "@me:example.org".into(),
            device_id: device_id.into(),
            at_ms,
            access_token: "new".into(),
            refresh_token: Some("fresh".into()),
        };
        let tokens = |stored: &StoredSession| stored.oauth.as_ref().unwrap().user.tokens.clone();

        let mut stored: StoredSession = serde_json::from_str(json).unwrap();
        newer_tokens(&mut stored, Some(refreshed(200, "DEV")));
        assert_eq!(tokens(&stored).refresh_token.as_deref(), Some("fresh"));
        assert_eq!(tokens(&stored).access_token, "new");

        // Saved since (signed back in, say): the keychain's are newer.
        let mut stored: StoredSession = serde_json::from_str(json).unwrap();
        newer_tokens(&mut stored, Some(refreshed(50, "DEV")));
        assert_eq!(tokens(&stored).refresh_token.as_deref(), Some("used"));

        // Another device's, from a sign-in before this one.
        let mut stored: StoredSession = serde_json::from_str(json).unwrap();
        newer_tokens(&mut stored, Some(refreshed(200, "OTHER")));
        assert_eq!(tokens(&stored).refresh_token.as_deref(), Some("used"));

        // A password session's too; one saved before this has no time.
        let json = r#"{"homeserver":"https://example.org/","session":{"user_id":"@me:example.org","device_id":"DEV","access_token":"old","refresh_token":"used"}}"#;
        let mut stored: StoredSession = serde_json::from_str(json).unwrap();
        newer_tokens(&mut stored, Some(refreshed(1, "DEV")));
        assert_eq!(stored.session.unwrap().tokens.refresh_token.as_deref(), Some("fresh"));
    }

    /// Against a homeserver (`MISCORD_TEST_HOMESERVER`): a refresh is
    /// written down as it happens, and a restore from the session saved
    /// before it signs in with the new tokens, not the used ones.
    #[tokio::test]
    async fn a_refresh_survives_the_app_not_saving_it() {
        use matrix_sdk::ruma::api::client::account::register::v3::Request as RegisterRequest;
        use matrix_sdk::ruma::api::client::uiaa::{AuthData, Dummy};
        let Some(hs) = std::env::var("MISCORD_TEST_HOMESERVER").ok().filter(|s| !s.is_empty()) else {
            eprintln!("MISCORD_TEST_HOMESERVER not set; skipping");
            return;
        };
        let dir = std::env::temp_dir().join(format!("miscord-refresh-{}", crate::tokens::now_ms()));
        std::fs::create_dir_all(&dir).unwrap();
        let passphrase = Some("hunter2");
        let client = Session::build_client(&hs, &dir, passphrase, false).await.unwrap();
        let mut request = RegisterRequest::new();
        request.username = Some(format!("refresh{}", crate::tokens::now_ms()));
        request.password = Some("correct horse".into());
        request.auth = Some(AuthData::Dummy(Dummy::new()));
        request.refresh_token = true;
        client.matrix_auth().register(request).await.unwrap();
        let used = client.session_tokens().unwrap();
        assert!(used.refresh_token.is_some(), "the homeserver gives refresh tokens");
        let session = Session::new(client.clone(), &dir);
        let saved = session.session_json().unwrap();

        tokio::time::sleep(Duration::from_millis(5)).await;
        client.refresh_access_token().await.unwrap();
        let fresh = client.session_tokens().unwrap();
        assert_ne!(fresh.refresh_token, used.refresh_token);
        drop(session);
        drop(client);

        let restored = Session::restore(&dir, &saved, passphrase).await.unwrap();
        assert_eq!(restored.client.session_tokens().unwrap(), fresh);
        restored.client.whoami().await.unwrap();
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn oauth_sessions_round_trip() {
        let json = r#"{"homeserver":"https://example.org/","oauth":{"client_id":"01ABC","user_id":"@me:example.org","device_id":"DEV","access_token":"tok","refresh_token":"ref"}}"#;
        let stored: StoredSession = serde_json::from_str(json).unwrap();
        assert!(stored.session.is_none());
        let oauth = stored.oauth.as_ref().unwrap();
        assert_eq!(oauth.client_id.as_str(), "01ABC");
        assert_eq!(oauth.user.tokens.refresh_token.as_deref(), Some("ref"));
        let again: serde_json::Value = serde_json::from_str(&serde_json::to_string(&stored).unwrap()).unwrap();
        assert_eq!(again, serde_json::from_str::<serde_json::Value>(json).unwrap());
    }
}
