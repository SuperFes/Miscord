//! Login, session restore, and the sync loop.
//!
//! Secrets never touch disk in plain text here: [`Session::login`] hands back
//! the session as JSON for the caller to keep in the platform keychain, and
//! the caller supplies the passphrase that encrypts the local sqlite store.

use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};

use matrix_sdk::authentication::matrix::MatrixSession;
use futures_util::future::Either;
use futures_util::{Stream, StreamExt};
use matrix_sdk::config::SyncSettings;
use matrix_sdk::encryption::recovery::RecoveryState;
use matrix_sdk::encryption::{BackupDownloadStrategy, EncryptionSettings, VerificationState};
use matrix_sdk::notification_settings::NotificationSettings;
use matrix_sdk::ruma::{OwnedRoomOrAliasId, OwnedServerName};
use matrix_sdk::{Client, LoopCtrl};
use serde::{Deserialize, Serialize};
use tokio::sync::{OnceCell, broadcast, watch};
use tracing::warn;

use crate::model::members::MemberGroup;
use crate::model::spaces::{NotifyLevel, RoomSnapshot};
use crate::notifications::MessageNotification;
use crate::snapshot::{ServerList, build_list, hierarchy, local_snapshots};
use crate::timeline::{RoomTimeline, TimelineKind};

const DEVICE_NAME: &str = "Miscord";
const JOIN_SYNC_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(30);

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

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub struct Security {
    /// This session is verified by the account's cross-signing identity.
    pub verified: bool,
    pub recovery: Recovery,
}

pub type Result<T, E = Error> = std::result::Result<T, E>;

/// What the caller stores in the keychain to restore a session later.
#[derive(Serialize, Deserialize)]
struct StoredSession {
    homeserver: String,
    session: MatrixSession,
}

pub struct Session {
    client: Client,
    data_dir: PathBuf,
    servers: watch::Sender<ServerList>,
    hierarchy: Mutex<HashMap<String, Hierarchy>>,
    notification_settings: OnceCell<NotificationSettings>,
    notifications: broadcast::Sender<MessageNotification>,
    notification_handler: AtomicBool,
}

/// What a server's space hierarchy told us about rooms we haven't joined.
struct Hierarchy {
    /// The server's room IDs when it was fetched; refetch when they change.
    signature: Vec<String>,
    rooms: Vec<RoomSnapshot>,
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

/// The signed-in user's own profile.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Profile {
    pub user_id: String,
    pub display_name: Option<String>,
    pub avatar_url: Option<String>,
}

impl Session {
    async fn build_client(homeserver: &str, data_dir: &Path, passphrase: Option<&str>) -> Result<Client> {
        Ok(Client::builder()
            .server_name_or_homeserver_url(homeserver)
            .sqlite_store(data_dir.join("store"), passphrase)
            .with_encryption_settings(EncryptionSettings {
                auto_enable_cross_signing: true,
                // Fetch a message's key from backup when it fails to decrypt;
                // the default never downloads keys automatically.
                backup_download_strategy: BackupDownloadStrategy::AfterDecryptionFailure,
                auto_enable_backups: true,
            })
            .build()
            .await?)
    }

    fn new(client: Client, data_dir: &Path) -> Self {
        // Upload progress shows on the local echo of a file being sent.
        client.send_queue().enable_upload_progress(true);
        Self {
            client,
            data_dir: data_dir.to_owned(),
            servers: watch::Sender::new(ServerList::default()),
            hierarchy: Mutex::new(HashMap::new()),
            notification_settings: OnceCell::new(),
            notifications: broadcast::Sender::new(64),
            notification_handler: AtomicBool::new(false),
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
        let client = Self::build_client(homeserver, data_dir, store_passphrase).await?;
        client
            .matrix_auth()
            .login_username(username, password)
            .initial_device_display_name(DEVICE_NAME)
            .await?;
        let session = Self::new(client, data_dir);
        let secret = session.session_json()?;
        Ok((session, secret))
    }

    /// Restore a session from the JSON [`Session::login`] returned.
    pub async fn restore(data_dir: &Path, session_json: &str, store_passphrase: Option<&str>) -> Result<Self> {
        let stored: StoredSession = serde_json::from_str(session_json)?;
        let client = Self::build_client(&stored.homeserver, data_dir, store_passphrase).await?;
        client.restore_session(stored.session).await?;
        let session = Self::new(client, data_dir);
        session.refresh_servers().await;
        Ok(session)
    }

    /// The current session as JSON. Re-save it after token refreshes.
    pub fn session_json(&self) -> Result<String> {
        let session = self.client.matrix_auth().session().ok_or(Error::NotLoggedIn)?;
        Ok(serde_json::to_string(&StoredSession {
            homeserver: self.client.homeserver().to_string(),
            session,
        })?)
    }

    pub fn client(&self) -> &Client {
        &self.client
    }

    /// Latest server tree; updates after every sync response.
    pub fn servers(&self) -> watch::Receiver<ServerList> {
        self.servers.subscribe()
    }

    /// Messages that should notify, as they arrive. Only live ones: what the
    /// first sync after startup catches up on is left to the unread counts.
    pub fn notifications(&self) -> broadcast::Receiver<MessageNotification> {
        self.notifications.subscribe()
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
        crate::notifications::set_room_level(self.notification_settings().await, &room, level).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Set every joined channel of a server to `level`, Discord's server mute.
    pub async fn set_server_notify_level(&self, space_id: &str, level: NotifyLevel) -> Result<()> {
        let settings = self.notification_settings().await;
        for room in self.server_rooms(space_id) {
            crate::notifications::set_room_level(settings, &room, level).await?;
        }
        self.refresh_servers().await;
        Ok(())
    }

    /// Mark a room read up to its newest message.
    pub async fn mark_read(&self, room_id: &str) -> Result<()> {
        crate::notifications::mark_room_read(&self.client, &self.joined_room(room_id)?).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Mark every unread channel of a server read.
    pub async fn mark_server_read(&self, space_id: &str) -> Result<()> {
        for room in self.server_rooms(space_id) {
            let unread = room.num_unread_messages() > 0 || room.is_marked_unread();
            if unread || room.unread_notification_counts().notification_count > 0 {
                crate::notifications::mark_room_read(&self.client, &room).await?;
            }
        }
        self.refresh_servers().await;
        Ok(())
    }

    /// Passes the messages push rules say should notify to
    /// [`Session::notifications`], once `live` is set.
    async fn register_notification_handler(&self, live: std::sync::Arc<AtomicBool>) {
        if self.notification_handler.swap(true, Ordering::SeqCst) {
            return;
        }
        let sender = self.notifications.clone();
        self.client
            .register_notification_handler(move |notification, room, client| {
                let sender = sender.clone();
                let live = live.clone();
                async move {
                    if !live.load(Ordering::SeqCst) || sender.receiver_count() == 0 {
                        return;
                    }
                    if let Some(n) = crate::notifications::describe(&client, &room, &notification).await {
                        let _ = sender.send(n);
                    }
                }
            })
            .await;
    }

    fn hierarchy_rooms(&self) -> Vec<RoomSnapshot> {
        self.hierarchy.lock().unwrap().values().flat_map(|h| h.rooms.iter().cloned()).collect()
    }

    async fn refresh_servers(&self) {
        let local = local_snapshots(&self.client, self.notification_settings().await).await;
        let mut list = build_list(local.clone(), &self.hierarchy_rooms());

        // Ask the server about rooms we haven't joined, once per change to a
        // server's room set, so unjoined channels show their real names.
        let stale: Vec<(String, Vec<String>)> = {
            let cache = self.hierarchy.lock().unwrap();
            list.servers
                .iter()
                .map(|s| (s.space_id.clone(), signature(s)))
                .filter(|(id, sig)| cache.get(id).is_none_or(|h| &h.signature != sig))
                .collect()
        };
        if !stale.is_empty() {
            for (space_id, sig) in &stale {
                let rooms = hierarchy(&self.client, space_id).await.unwrap_or_else(|e| {
                    warn!(%space_id, "space hierarchy unavailable: {e}");
                    Vec::new()
                });
                self.hierarchy.lock().unwrap().insert(space_id.clone(), Hierarchy { signature: sig.clone(), rooms });
            }
            list = build_list(local, &self.hierarchy_rooms());
            // Record the room set as it looks with the hierarchy merged in, so
            // newly named sub-spaces don't trigger another fetch.
            let mut cache = self.hierarchy.lock().unwrap();
            for server in &list.servers {
                if let Some(h) = cache.get_mut(&server.space_id) {
                    h.signature = signature(server);
                }
            }
        }

        self.servers.send_if_modified(|current| {
            let changed = *current != list;
            *current = list;
            changed
        });
    }

    /// Sync until the client is logged out or an unrecoverable error occurs.
    pub async fn sync(&self) -> Result<()> {
        let settings = SyncSettings::default();
        let live = std::sync::Arc::new(AtomicBool::new(false));
        self.register_notification_handler(live.clone()).await;
        self.client.sync_once(settings.clone()).await?;
        live.store(true, Ordering::SeqCst);
        self.refresh_servers().await;

        self.client
            .sync_with_callback(settings, |_response| async {
                self.refresh_servers().await;
                LoopCtrl::Continue
            })
            .await?;
        Ok(())
    }

    /// Join a server (space) and, Discord-style, its suggested channels.
    ///
    /// Needs [`Session::sync`] running, since the space's children arrive
    /// through sync. Channel joins that fail (say, an invite-only room) are
    /// logged and skipped; the server still counts as joined.
    pub async fn join_server(&self, space: &str, via: &[String]) -> Result<()> {
        let id = OwnedRoomOrAliasId::try_from(space)?;
        let room = self.client.join_room_by_id_or_alias(&id, &parse_via(via)?).await?;
        let space_id = room.room_id().to_string();

        let mut servers = self.servers();
        let wait = servers.wait_for(|list| list.servers.iter().any(|s| s.space_id == space_id));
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

    /// Join a single room, such as an unjoined channel of a server.
    pub async fn join_room(&self, room: &str, via: &[String]) -> Result<()> {
        let id = OwnedRoomOrAliasId::try_from(room)?;
        self.client.join_room_by_id_or_alias(&id, &parse_via(via)?).await?;
        self.refresh_servers().await;
        Ok(())
    }

    /// Open the timeline of a joined room.
    pub async fn timeline(&self, room_id: &str, kind: TimelineKind) -> Result<RoomTimeline> {
        let id = matrix_sdk::ruma::OwnedRoomId::try_from(room_id)?;
        let room = self.client.get_room(&id).ok_or_else(|| Error::UnknownRoom(room_id.to_owned()))?;
        RoomTimeline::open(&room, kind).await
    }

    /// Whether this session can read encrypted history, updated as it changes.
    pub fn security(&self) -> impl Stream<Item = Security> + use<> {
        let encryption = self.client.encryption();
        let verification = encryption.verification_state();
        let recovery = encryption.recovery().state_stream();
        let current = Security {
            verified: verification.get() == VerificationState::Verified,
            recovery: encryption.recovery().state().into(),
        };
        futures_util::stream::once(async move { current }).chain(
            futures_util::stream::select(
                verification.map(Either::Left),
                recovery.map(Either::Right),
            )
            .scan(current, |state, change| {
                match change {
                    Either::Left(v) => state.verified = v == VerificationState::Verified,
                    Either::Right(r) => state.recovery = r.into(),
                }
                std::future::ready(Some(*state))
            }),
        )
    }

    /// Verify this session with the account's recovery key or passphrase.
    /// This unlocks key backup, so older encrypted messages can be read.
    pub async fn recover(&self, key: &str) -> Result<()> {
        self.client.encryption().recovery().recover(key.trim()).await.map_err(|e| Error::Recovery(e.to_string()))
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

    pub async fn thumbnail(&self, mxc: &str, size: u32) -> Result<Vec<u8>> {
        crate::media::thumbnail(&self.client, mxc, size).await
    }

    pub async fn attachment(&self, source_json: &str, max_size: Option<u32>) -> Result<Vec<u8>> {
        crate::media::attachment(&self.client, source_json, max_size).await
    }

    pub async fn save_attachment(&self, source_json: &str, path: &std::path::Path) -> Result<()> {
        crate::media::save(&self.client, source_json, path).await
    }

    pub async fn link_preview(&self, url: &str) -> Result<Option<crate::link_preview::LinkPreview>> {
        crate::link_preview::fetch(&self.client, url).await
    }

    pub async fn member_groups(&self, room_id: &str, server_id: Option<&str>) -> Result<Vec<MemberGroup>> {
        crate::members::member_groups(&self.client, room_id, server_id).await
    }

    /// Log out on the server and delete local data.
    pub async fn logout(self) -> Result<()> {
        self.client.matrix_auth().logout().await?;
        drop(self.client);
        let store = self.data_dir.join("store");
        if store.exists() {
            std::fs::remove_dir_all(store)?;
        }
        Ok(())
    }
}

fn parse_via(via: &[String]) -> Result<Vec<OwnedServerName>> {
    Ok(via.iter().map(|s| s.parse()).collect::<Result<_, _>>()?)
}
