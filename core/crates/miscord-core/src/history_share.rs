//! History for newcomers: what was said in a channel before someone joined
//! it, opened for them by the members who were there.
//!
//! Matrix passes history on with an invite (MSC4268, which the SDK does),
//! but only from whoever invited someone to that very room, so it never
//! reaches people who join a server's channels through the server. Here a
//! newcomer's Miscord asks the members likely to have the keys, in an
//! encrypted to-device message ([`REQUEST`]); a member's Miscord checks
//! who's asking and, as its owner chose (see
//! [`crate::privacy::SendHistory`]), answers with the keys it holds for that
//! room that were meant to be shared with later members (MSC3061's
//! `shared_history`), in an encrypted file ([`KEYS`]). Whoever asked takes
//! only that room's keys, and tells the others it has them ([`DONE`]), so
//! the channel doesn't all answer at once.
//!
//! What can't be sent is said too: an answer names the sessions its sender
//! holds that weren't meant for later members, and those it doesn't have,
//! and the locked messages say why they stay locked ([`Unsendable`]).

use std::collections::{HashMap, HashSet, VecDeque};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD as B64;
use matrix_sdk::deserialized_responses::EncryptionInfo;
use matrix_sdk::media::{MediaFormat, MediaRequestParameters};
use matrix_sdk::ruma::events::AnyToDeviceEvent;
use matrix_sdk::ruma::events::room::history_visibility::HistoryVisibility;
use matrix_sdk::ruma::events::room::member::MembershipState;
use matrix_sdk::ruma::events::room::{EncryptedFile, MediaSource};
use matrix_sdk::ruma::serde::Raw;
use matrix_sdk::ruma::{EventId, OwnedDeviceId, OwnedRoomId, OwnedUserId, RoomId, UserId};
use matrix_sdk::{Client, Room, RoomState};
use matrix_sdk_base::crypto::CollectStrategy;
use serde::{Deserialize, Serialize};
use serde_json::json;
use tokio::sync::{broadcast, watch};
use tracing::{debug, info, warn};

use crate::privacy::{Privacy, SendHistory};
use crate::session::{Error, Result};

/// A newcomer asking for a room's history.
pub const REQUEST: &str = "com.miscord.history_request";
/// The keys, answering a [`REQUEST`].
pub const KEYS: &str = "com.miscord.history_keys";
/// The newcomer has them: nobody else need answer.
pub const DONE: &str = "com.miscord.history_done";

/// How long after noticing locked messages before asking, so a page of
/// them goes in one request.
const GATHER: Duration = Duration::from_secs(3);
/// A room is asked about again only after this, for what's still locked.
const ASK_EVERY: Duration = Duration::from_secs(10 * 60);
/// Whom to ask at most: the locked messages' senders first, then admins.
const MOST_ASKED: usize = 6;
/// Sessions named in one request at most; more are asked for next time.
const MOST_SESSIONS: usize = 200;
/// The longest an answer waits at random, so that whoever answers first
/// can stop the rest.
const MOST_WAIT_MS: u64 = 15_000;
/// Answers to a request are taken for this long.
const ANSWERS_FOR: Duration = Duration::from_secs(30 * 60);
/// Requests remembered as done.
const MOST_DONE: usize = 256;
/// Locked messages remembered per room, to say why they stay locked.
const MOST_REMEMBERED: usize = 5_000;
/// PBKDF2 rounds for the file sent, whose passphrase is random and travels
/// Olm-encrypted, so it needn't be slow to guess.
const SENT_ROUNDS: u32 = 10_000;

/// Someone asking for a room's history, waiting for our yes or no.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HistoryAsk {
    pub request_id: String,
    pub room_id: String,
    pub room_name: Option<String>,
    pub user_id: String,
    pub user_name: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
struct Request {
    request_id: String,
    room_id: OwnedRoomId,
    #[serde(default)]
    session_ids: Vec<String>,
    /// Everyone asked, for the newcomer's [`DONE`].
    #[serde(default)]
    asked: Vec<OwnedUserId>,
}

/// Why a message sent before we joined stays locked.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Unsendable {
    /// Not marked as history for later members (MSC3061) by whoever sent
    /// it: the app they used doesn't, or the room didn't share history
    /// then.
    NotMarked,
    /// The room doesn't share its history with later members now.
    Closed,
    /// Those asked don't have its keys any more.
    NoKeys,
    /// Nobody who was there to ask.
    NobodyToAsk,
}

/// An answer: the keys we can send, if any, and what of the rest we can't.
#[derive(Debug, Serialize, Deserialize)]
struct Keys {
    request_id: String,
    room_id: OwnedRoomId,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    file: Option<EncryptedFile>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    passphrase: Option<String>,
    count: usize,
    /// Sessions asked for that we hold, but weren't meant for later members.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    not_shared: Vec<String>,
    /// Sessions asked for that we don't hold.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    missing: Vec<String>,
}

/// What's known of a room's locked messages.
#[derive(Debug, Default)]
struct Fates {
    /// The session each locked message is in, by event ID.
    events: HashMap<String, String>,
    sessions: HashMap<String, Unsendable>,
    /// What goes for them all: the room keeps history from newcomers, or
    /// there's nobody to ask.
    all: Option<Unsendable>,
}

#[derive(Debug, Serialize, Deserialize)]
struct Done {
    request_id: String,
}

/// A request of ours, still taking answers.
#[derive(Debug)]
struct Asked {
    room_id: OwnedRoomId,
    users: Vec<OwnedUserId>,
    at: Instant,
    /// Whether the others have been told it's done.
    told: bool,
}

/// Locked messages noticed in a room, not yet asked for.
#[derive(Debug, Default)]
struct Locked {
    senders: Vec<OwnedUserId>,
    sessions: Vec<String>,
    /// A task is gathering them, to ask after [`GATHER`].
    gathering: bool,
}

/// A request we were asked, held for our owner's answer.
#[derive(Debug, Clone)]
struct Held {
    request: Request,
    from: OwnedUserId,
    device: OwnedDeviceId,
}

/// Both sides of it, for a session.
#[derive(Debug)]
pub struct HistoryShare {
    data_dir: PathBuf,
    privacy: Arc<Privacy>,
    locked: Mutex<HashMap<OwnedRoomId, Locked>>,
    /// When each room was last asked about.
    last_asked: Mutex<HashMap<OwnedRoomId, Instant>>,
    /// Our requests, by ID.
    ours: Mutex<HashMap<String, Asked>>,
    /// Others' requests that someone has answered, or we have.
    done: Mutex<VecDeque<String>>,
    held: Mutex<HashMap<String, Held>>,
    asks: watch::Sender<Vec<HistoryAsk>>,
    fates: Mutex<HashMap<OwnedRoomId, Fates>>,
    /// Rooms whose locked messages have a new reason to be.
    changed: broadcast::Sender<OwnedRoomId>,
}

impl HistoryShare {
    pub fn new(data_dir: &Path, privacy: Arc<Privacy>) -> Self {
        Self {
            data_dir: data_dir.to_owned(),
            privacy,
            locked: Default::default(),
            last_asked: Default::default(),
            ours: Default::default(),
            done: Default::default(),
            held: Default::default(),
            asks: watch::Sender::new(Vec::new()),
            fates: Default::default(),
            changed: broadcast::Sender::new(16),
        }
    }

    /// Why the locked message `event_id` in `room` stays so, once known.
    pub fn unsendable(&self, room: &RoomId, event_id: &str) -> Option<Unsendable> {
        let fates = self.fates.lock().unwrap();
        let fates = fates.get(room)?;
        let session = fates.events.get(event_id)?;
        fates.sessions.get(session).copied().or(fates.all)
    }

    /// Rooms whose locked messages have a new reason to be, as it comes.
    pub fn changes(&self) -> broadcast::Receiver<OwnedRoomId> {
        self.changed.subscribe()
    }

    /// Says why sessions of `room` stay locked: `all` for every one, or
    /// `sessions` each; [`Unsendable::NotMarked`] isn't taken back by
    /// [`Unsendable::NoKeys`].
    fn learn(&self, room: &RoomId, all: Option<Option<Unsendable>>, sessions: &[(String, Unsendable)]) {
        let changed = {
            let mut fates = self.fates.lock().unwrap();
            let fates = fates.entry(room.to_owned()).or_default();
            let mut changed = false;
            if let Some(all) = all {
                changed |= std::mem::replace(&mut fates.all, all) != all;
            }
            for (session, why) in sessions {
                let was = fates.sessions.get(session).copied();
                if was != Some(*why) && was != Some(Unsendable::NotMarked) {
                    fates.sessions.insert(session.clone(), *why);
                    changed = true;
                }
            }
            changed
        };
        if changed {
            let _ = self.changed.send(room.to_owned());
        }
    }

    /// Requests waiting for our yes or no, as they change.
    pub fn asks(&self) -> watch::Receiver<Vec<HistoryAsk>> {
        self.asks.subscribe()
    }

    /// A message in `room` sent before we joined, `event_id` by `sender`
    /// with the Megolm session `session_id`: asked for shortly, with any
    /// others.
    pub fn locked(
        self: &Arc<Self>,
        client: &Client,
        room: &RoomId,
        event_id: Option<&EventId>,
        sender: &UserId,
        session_id: &str,
    ) {
        if let Some(event_id) = event_id {
            let mut fates = self.fates.lock().unwrap();
            let events = &mut fates.entry(room.to_owned()).or_default().events;
            if events.len() >= MOST_REMEMBERED {
                events.clear();
            }
            events.insert(event_id.to_string(), session_id.to_owned());
        }
        if self
            .last_asked
            .lock()
            .unwrap()
            .get(room)
            .is_some_and(|at| at.elapsed() < ASK_EVERY)
        {
            return;
        }
        let start = {
            let mut locked = self.locked.lock().unwrap();
            let entry = locked.entry(room.to_owned()).or_default();
            if !entry.senders.iter().any(|s| s == sender) {
                entry.senders.push(sender.to_owned());
            }
            if !entry.sessions.iter().any(|s| s == session_id) {
                entry.sessions.push(session_id.to_owned());
            }
            !std::mem::replace(&mut entry.gathering, true)
        };
        if !start {
            return;
        }
        let Ok(runtime) = tokio::runtime::Handle::try_current() else {
            self.locked.lock().unwrap().remove(room);
            return;
        };
        let (this, client, room) = (self.clone(), client.clone(), room.to_owned());
        runtime.spawn(async move {
            tokio::time::sleep(GATHER).await;
            let Some(locked) = this.locked.lock().unwrap().remove(&room) else {
                return;
            };
            let recently = this
                .last_asked
                .lock()
                .unwrap()
                .get(&room)
                .is_some_and(|at| at.elapsed() < ASK_EVERY);
            if recently {
                return debug!(%room, "asked for this room's history lately");
            }
            if let Err(e) = this.ask(&client, &room, locked).await {
                debug!(%room, "couldn't ask for the room's history: {e}");
            }
        });
    }

    async fn ask(&self, client: &Client, room_id: &RoomId, locked: Locked) -> Result<()> {
        let room = client
            .get_room(room_id)
            .ok_or_else(|| Error::UnknownRoom(room_id.to_string()))?;
        if room.state() != RoomState::Joined {
            return Ok(());
        }
        if !shares_history(&room) {
            self.learn(room_id, Some(Some(Unsendable::Closed)), &[]);
            return Ok(());
        }
        let me = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
        let mut users = Vec::new();
        for user in locked.senders.into_iter().chain(admins(&room).await) {
            if users.len() == MOST_ASKED {
                break;
            }
            if user != me && !users.contains(&user) && is_joined(&room, &user).await {
                users.push(user);
            }
        }
        if users.is_empty() {
            debug!(%room_id, "nobody who was there to ask for the history");
            self.learn(room_id, Some(Some(Unsendable::NobodyToAsk)), &[]);
            return Ok(());
        }
        self.learn(room_id, Some(None), &[]);
        let mut devices = Vec::new();
        for user in &users {
            match client.encryption().get_user_devices(user).await {
                Ok(found) => devices.extend(found.devices()),
                Err(e) => debug!(%user, "no devices to ask: {e}"),
            }
        }
        if devices.is_empty() {
            return Ok(());
        }
        let request = Request {
            request_id: random_id(),
            room_id: room_id.to_owned(),
            session_ids: locked.sessions.into_iter().take(MOST_SESSIONS).collect(),
            asked: users.clone(),
        };
        let content = Raw::new(&request)?.cast_unchecked();
        self.last_asked
            .lock()
            .unwrap()
            .insert(room_id.to_owned(), Instant::now());
        client
            .encryption()
            .encrypt_and_send_raw_to_device(devices.iter().collect(), REQUEST, content, CollectStrategy::AllDevices)
            .await?;
        info!(%room_id, people = users.len(), sessions = request.session_ids.len(), "asked for the room's earlier history");
        let mut ours = self.ours.lock().unwrap();
        ours.retain(|_, a| a.at.elapsed() < ANSWERS_FOR);
        ours.insert(
            request.request_id,
            Asked {
                room_id: room_id.to_owned(),
                users,
                at: Instant::now(),
                told: false,
            },
        );
        Ok(())
    }

    /// Our owner's yes or no to a held request.
    pub async fn answer_held(&self, client: &Client, request_id: &str, send: bool) -> Result<()> {
        let held = self.held.lock().unwrap().remove(request_id);
        self.asks.send_if_modified(|asks| {
            let before = asks.len();
            asks.retain(|a| a.request_id != request_id);
            asks.len() != before
        });
        let Some(held) = held else { return Ok(()) };
        if send { self.send(client, &held).await } else { Ok(()) }
    }

    /// Someone asks: checked, then answered, held or ignored as chosen.
    async fn asked(&self, client: &Client, request: Request, from: OwnedUserId, device: OwnedDeviceId) {
        let mode = self.privacy.get().send_history;
        if mode == SendHistory::Never {
            return debug!(room = %request.room_id, "asked for history; sending it is off");
        }
        let Some(room) = client.get_room(&request.room_id) else {
            return;
        };
        if let Err(why) = may_send(client, &room, &from, &device).await {
            return debug!(room = %request.room_id, %from, "not sending history: {why}");
        }
        let held = Held { request, from, device };
        if mode == SendHistory::AskFirst {
            let user_name = room
                .get_member_no_sync(&held.from)
                .await
                .ok()
                .flatten()
                .and_then(|m| m.display_name().map(ToOwned::to_owned));
            let ask = HistoryAsk {
                request_id: held.request.request_id.clone(),
                room_id: held.request.room_id.to_string(),
                room_name: room.cached_display_name().map(|n| n.to_string()),
                user_id: held.from.to_string(),
                user_name,
            };
            let mut all = self.held.lock().unwrap();
            if all.contains_key(&ask.request_id) {
                return;
            }
            all.insert(ask.request_id.clone(), held);
            drop(all);
            self.asks.send_modify(|asks| asks.push(ask));
            return;
        }
        // A wait at random, so whoever answers first can stop the others.
        tokio::time::sleep(Duration::from_millis(random_u64() % MOST_WAIT_MS)).await;
        if let Err(e) = self.send(client, &held).await {
            debug!(room = %held.request.room_id, "couldn't send the history: {e}");
        }
    }

    async fn send(&self, client: &Client, held: &Held) -> Result<()> {
        let request = &held.request;
        if self.is_done(&request.request_id) {
            debug!(room = %request.room_id, "someone already sent this history");
            return Ok(());
        }
        let room_id = request.room_id.clone();
        let wanted: HashSet<&str> = request.session_ids.iter().map(String::as_str).collect();
        let passphrase = random_id();
        let path = self.data_dir.join(format!("history-{}.txt", random_id()));
        let mut count = 0;
        let (mut held_ids, mut not_shared) = (HashSet::new(), Vec::new());
        let exported = client
            .encryption()
            .export_room_keys(path.clone(), &passphrase, |s| {
                if s.room_id() != room_id || !(wanted.is_empty() || wanted.contains(s.session_id())) {
                    return false;
                }
                held_ids.insert(s.session_id().to_owned());
                if !s.shared_history() {
                    not_shared.push(s.session_id().to_owned());
                    return false;
                }
                count += 1;
                true
            })
            .await;
        let missing: Vec<String> = wanted
            .iter()
            .filter(|w| !held_ids.contains(**w))
            .map(|w| (*w).to_owned())
            .collect();
        let armored = exported.map_err(Error::from).and_then(|()| Ok(std::fs::read(&path)?));
        let _ = std::fs::remove_file(&path);
        let armored = armored?;
        if count == 0 && not_shared.is_empty() && missing.is_empty() {
            debug!(room = %room_id, "none of what was asked is ours to send");
            return Ok(());
        }
        let (file, passphrase) = if count == 0 {
            (None, None)
        } else {
            (
                Some(client.upload_encrypted_file(&mut armored.as_slice()).await?),
                Some(passphrase),
            )
        };
        let keys = Keys {
            request_id: request.request_id.clone(),
            room_id: room_id.clone(),
            file,
            passphrase,
            count,
            not_shared,
            missing,
        };
        let device = client
            .encryption()
            .get_device(&held.from, &held.device)
            .await
            .ok()
            .flatten()
            .ok_or_else(|| Error::Invalid("their device is gone".into()))?;
        client
            .encryption()
            .encrypt_and_send_raw_to_device(
                vec![&device],
                KEYS,
                Raw::new(&keys)?.cast_unchecked(),
                CollectStrategy::AllDevices,
            )
            .await?;
        if keys.count == 0 {
            debug!(room = %room_id, to = %held.from, "told a newcomer what history can't be sent");
            return Ok(());
        }
        self.mark_done(&request.request_id);
        info!(room = %room_id, to = %held.from, count, "sent a newcomer the room's earlier history");
        Ok(())
    }

    /// Keys for a request of ours: taken, for its room only.
    async fn take(&self, client: &Client, keys: Keys, from: OwnedUserId, device: OwnedDeviceId) -> Result<()> {
        let fits = self
            .ours
            .lock()
            .unwrap()
            .get(&keys.request_id)
            .is_some_and(|a| a.room_id == keys.room_id && a.at.elapsed() < ANSWERS_FOR);
        if !fits {
            debug!(%from, "history keys for nothing we asked; ignored");
            return Ok(());
        }
        let room = client
            .get_room(&keys.room_id)
            .ok_or_else(|| Error::UnknownRoom(keys.room_id.to_string()))?;
        if !is_joined(&room, &from).await || !is_signed(client, &from, &device).await {
            debug!(%from, "history keys from someone not in the room, or an unsigned device; ignored");
            return Ok(());
        }
        let cant: Vec<_> = keys
            .not_shared
            .iter()
            .map(|s| (s.clone(), Unsendable::NotMarked))
            .chain(keys.missing.iter().map(|s| (s.clone(), Unsendable::NoKeys)))
            .collect();
        if !cant.is_empty() {
            self.learn(&keys.room_id, None, &cant);
        }
        let (Some(file), Some(passphrase)) = (keys.file, keys.passphrase) else {
            debug!(%from, not_shared = keys.not_shared.len(), missing = keys.missing.len(), "history that can't be sent");
            return Ok(());
        };
        let request = MediaRequestParameters {
            source: MediaSource::Encrypted(Box::new(file)),
            format: MediaFormat::File,
        };
        let armored = client.media().get_media_content(&request, false).await?;
        let exported = matrix_sdk_base::crypto::decrypt_room_key_export(armored.as_slice(), &passphrase)
            .map_err(|e| Error::Invalid(format!("history keys: {e}")))?;
        let found = exported.len();
        let ours: Vec<_> = exported
            .into_iter()
            .filter(|k| k.room_id == keys.room_id && k.shared_history)
            .collect();
        if ours.is_empty() {
            debug!(%from, found, "history keys for other rooms only; ignored");
            return Ok(());
        }
        let passphrase = random_id();
        let armored = matrix_sdk_base::crypto::encrypt_room_key_export(&ours, &passphrase, SENT_ROUNDS)
            .map_err(|e| Error::Invalid(format!("history keys: {e}")))?;
        let path = self.data_dir.join(format!("history-{}.txt", random_id()));
        std::fs::write(&path, armored)?;
        let imported = client.encryption().import_room_keys(path.clone(), &passphrase).await;
        let _ = std::fs::remove_file(&path);
        let imported = imported.map_err(|e| Error::Invalid(format!("history keys: {e}")))?;
        info!(room = %keys.room_id, %from, taken = imported.imported_count, of = found, "got the room's earlier history");
        self.tell_done(client, &keys.request_id).await;
        Ok(())
    }

    /// Tells everyone a request of ours asked that it's answered.
    async fn tell_done(&self, client: &Client, request_id: &str) {
        let users = {
            let mut ours = self.ours.lock().unwrap();
            match ours.get_mut(request_id) {
                Some(asked) if !asked.told => {
                    asked.told = true;
                    asked.users.clone()
                }
                _ => return,
            }
        };
        let mut devices = Vec::new();
        for user in &users {
            if let Ok(found) = client.encryption().get_user_devices(user).await {
                devices.extend(found.devices());
            }
        }
        let Ok(content) = Raw::new(&json!({ "request_id": request_id })) else {
            return;
        };
        if let Err(e) = client
            .encryption()
            .encrypt_and_send_raw_to_device(
                devices.iter().collect(),
                DONE,
                content.cast_unchecked(),
                CollectStrategy::AllDevices,
            )
            .await
        {
            debug!("couldn't say the history came: {e}");
        }
    }

    fn is_done(&self, request_id: &str) -> bool {
        self.done.lock().unwrap().iter().any(|d| d == request_id)
    }

    fn mark_done(&self, request_id: &str) {
        let mut done = self.done.lock().unwrap();
        if !done.iter().any(|d| d == request_id) {
            done.push_back(request_id.to_owned());
        }
        while done.len() > MOST_DONE {
            done.pop_front();
        }
    }

    /// Someone else answered a request: it's no longer ours to answer.
    fn answered(&self, request_id: &str) {
        self.mark_done(request_id);
        self.held.lock().unwrap().remove(request_id);
        self.asks.send_if_modified(|asks| {
            let before = asks.len();
            asks.retain(|a| a.request_id != request_id);
            asks.len() != before
        });
    }
}

/// Listens for requests, keys and their answers.
pub fn follow(client: &Client, share: Arc<HistoryShare>) {
    client.add_event_handler(
        move |event: Raw<AnyToDeviceEvent>, info: Option<EncryptionInfo>, client: Client| {
            let share = share.clone();
            async move {
                let Ok(Some(kind)) = event.get_field::<String>("type") else {
                    return;
                };
                if kind != REQUEST && kind != KEYS && kind != DONE {
                    return;
                }
                // Only what came Olm-encrypted, from a device we know of.
                let Some((from, device)) = info.and_then(|i| Some((i.sender, i.sender_device?))) else {
                    return debug!(%kind, "unencrypted history message; ignored");
                };
                if Some(from.as_ref()) == client.user_id() && Some(device.as_ref()) == client.device_id() {
                    return;
                }
                let Ok(Some(content)) = event.get_field::<serde_json::Value>("content") else {
                    return;
                };
                match kind.as_str() {
                    REQUEST => match serde_json::from_value::<Request>(content) {
                        Ok(request) => {
                            let client = client.clone();
                            // Answering waits, so it mustn't hold up sync.
                            tokio::spawn(async move { share.asked(&client, request, from, device).await });
                        }
                        Err(e) => debug!("a history request that doesn't parse: {e}"),
                    },
                    KEYS => match serde_json::from_value::<Keys>(content) {
                        Ok(keys) => {
                            let client = client.clone();
                            tokio::spawn(async move {
                                if let Err(e) = share.take(&client, keys, from, device).await {
                                    warn!("couldn't take the history sent: {e}");
                                }
                            });
                        }
                        Err(e) => debug!("history keys that don't parse: {e}"),
                    },
                    _ => {
                        if let Ok(done) = serde_json::from_value::<Done>(content) {
                            share.answered(&done.request_id);
                        }
                    }
                }
            }
        },
    );
}

/// Whether the room lets later members read what was said before.
fn shares_history(room: &Room) -> bool {
    matches!(
        room.history_visibility_or_default(),
        HistoryVisibility::Shared | HistoryVisibility::WorldReadable
    )
}

/// Why we mustn't send `room`'s history to `user`'s `device`, if so.
async fn may_send(
    client: &Client,
    room: &Room,
    user: &UserId,
    device: &OwnedDeviceId,
) -> std::result::Result<(), &'static str> {
    if room.state() != RoomState::Joined {
        return Err("we're not in the room");
    }
    if !room.encryption_state().is_encrypted() {
        return Err("the room isn't encrypted");
    }
    if !shares_history(room) {
        return Err("the room doesn't share history with later members");
    }
    if !is_joined(room, user).await {
        return Err("they aren't in the room");
    }
    if !is_signed(client, user, device).await {
        return Err("the device asking isn't signed by its owner");
    }
    Ok(())
}

async fn is_joined(room: &Room, user: &UserId) -> bool {
    room.get_member_no_sync(user)
        .await
        .ok()
        .flatten()
        .is_some_and(|m| *m.membership() == MembershipState::Join)
}

/// Whether `device` is `user`'s, signed by their identity.
async fn is_signed(client: &Client, user: &UserId, device: &OwnedDeviceId) -> bool {
    client
        .encryption()
        .get_device(user, device)
        .await
        .ok()
        .flatten()
        .is_some_and(|d| d.is_cross_signed_by_owner())
}

/// Those who can moderate the room, most powerful first.
async fn admins(room: &Room) -> Vec<OwnedUserId> {
    let Ok(levels) = room.power_levels().await else {
        return Vec::new();
    };
    let mut users: Vec<_> = levels
        .users
        .iter()
        .filter(|(_, level)| i64::from(**level) >= 50)
        .collect();
    users.sort_by_key(|(_, level)| std::cmp::Reverse(i64::from(**level)));
    users.into_iter().map(|(user, _)| user.clone()).collect()
}

fn random_bytes<const N: usize>() -> [u8; N] {
    let mut bytes = [0; N];
    getrandom::fill(&mut bytes).expect("the system's random numbers");
    bytes
}

fn random_id() -> String {
    B64.encode(random_bytes::<24>())
}

fn random_u64() -> u64 {
    u64::from_le_bytes(random_bytes::<8>())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn requests_read_without_their_optional_parts() {
        let request: Request = serde_json::from_value(json!({ "request_id": "r", "room_id": "!a:b.c" })).unwrap();
        assert!(request.session_ids.is_empty() && request.asked.is_empty());
    }

    #[test]
    fn ids_are_random_and_url_safe() {
        let (a, b) = (random_id(), random_id());
        assert_ne!(a, b);
        assert_eq!(a.len(), 32);
        assert!(a.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_'));
    }

    #[test]
    fn done_requests_are_remembered_a_while() {
        let dir = std::env::temp_dir();
        let share = HistoryShare::new(&dir, Arc::new(Privacy::load(&dir.join("miscord-history-share-test"))));
        for n in 0..MOST_DONE + 10 {
            share.mark_done(&n.to_string());
        }
        assert!(!share.is_done("0"));
        assert!(share.is_done(&(MOST_DONE + 9).to_string()));
    }

    #[test]
    fn why_messages_stay_locked_is_kept_by_session() {
        let dir = std::env::temp_dir();
        let share = Arc::new(HistoryShare::new(
            &dir,
            Arc::new(Privacy::load(&dir.join("miscord-history-share-test"))),
        ));
        let room: OwnedRoomId = "!a:b.c".try_into().unwrap();
        let client_less = |event: &str, session: &str| {
            let mut fates = share.fates.lock().unwrap();
            fates
                .entry(room.clone())
                .or_default()
                .events
                .insert(event.into(), session.into());
        };
        client_less("$1", "s1");
        client_less("$2", "s2");
        let mut changes = share.changes();
        assert_eq!(share.unsendable(&room, "$1"), None);
        share.learn(
            &room,
            None,
            &[("s1".into(), Unsendable::NotMarked), ("s2".into(), Unsendable::NoKeys)],
        );
        assert_eq!(changes.try_recv().unwrap(), room);
        // Someone else not having it doesn't make it shareable.
        share.learn(&room, None, &[("s1".into(), Unsendable::NoKeys)]);
        assert!(changes.try_recv().is_err());
        assert_eq!(share.unsendable(&room, "$1"), Some(Unsendable::NotMarked));
        assert_eq!(share.unsendable(&room, "$2"), Some(Unsendable::NoKeys));
        // Nobody to ask goes for the rest.
        client_less("$3", "s3");
        share.learn(&room, Some(Some(Unsendable::NobodyToAsk)), &[]);
        assert_eq!(share.unsendable(&room, "$3"), Some(Unsendable::NobodyToAsk));
        assert_eq!(share.unsendable(&room, "$2"), Some(Unsendable::NoKeys));
        share.learn(&room, Some(None), &[]);
        assert_eq!(share.unsendable(&room, "$3"), None);
    }

    #[test]
    fn answers_read_without_keys() {
        let keys: Keys =
            serde_json::from_value(json!({ "request_id": "r", "room_id": "!a:b.c", "count": 0, "missing": ["s"] }))
                .unwrap();
        assert!(keys.file.is_none() && keys.passphrase.is_none() && keys.not_shared.is_empty());
        assert_eq!(keys.missing, ["s"]);
    }

    #[test]
    fn an_answer_elsewhere_drops_a_held_request() {
        let dir = std::env::temp_dir();
        let share = HistoryShare::new(&dir, Arc::new(Privacy::load(&dir.join("miscord-history-share-test"))));
        let request = Request {
            request_id: "r".into(),
            room_id: "!a:b.c".try_into().unwrap(),
            session_ids: vec![],
            asked: vec![],
        };
        share.held.lock().unwrap().insert(
            "r".into(),
            Held {
                request,
                from: "@a:b.c".try_into().unwrap(),
                device: "D".into(),
            },
        );
        share.asks.send_modify(|a| {
            a.push(HistoryAsk {
                request_id: "r".into(),
                room_id: "!a:b.c".into(),
                room_name: None,
                user_id: "@a:b.c".into(),
                user_name: None,
            })
        });
        let watch = share.asks();
        share.answered("r");
        assert!(watch.borrow().is_empty());
        assert!(share.held.lock().unwrap().is_empty());
        assert!(share.is_done("r"));
    }
}
