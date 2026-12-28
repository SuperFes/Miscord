//! Calls in rooms: MatrixRTC, the way Element Call does them, so a voice
//! channel in Miscord is the same call Element Call shows.
//!
//! Joining takes four things. The homeserver's LiveKit focus, from its
//! well-known (`org.matrix.msc4143.rtc_foci`). A LiveKit token from the
//! focus's JWT service, which checks who we are with an OpenID token. Our
//! membership as an `org.matrix.msc3401.call.member` state event, with a
//! delayed event (MSC4140) that takes it back if we vanish. And, in
//! encrypted rooms, a key per member: ours goes to everyone in the call as
//! an encrypted to-device `io.element.call.encryption_keys`, and theirs
//! come back, for LiveKit's frame encryption. When someone leaves, we make
//! a new key, as Element Call does, so they can't follow the call after.
//! When someone's media can't be decrypted for a few seconds, their key
//! went astray: we ask their device for it again ([`KEY_REQUEST_EVENT`],
//! Miscord's own), and answer the same of ours. Element Call doesn't ask,
//! nor answer, so between the two it rests on the first sending.
//!
//! Starting a call in a DM rings the others (MSC4075's call notification,
//! in both its forms, as Element Call sends them), and their ring reaches
//! us the same way: [`Rings`].

use std::collections::{BTreeMap, HashMap, HashSet};
use std::sync::atomic::{AtomicBool, AtomicI32, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use livekit::e2ee::key_provider::{KeyProvider, KeyProviderOptions};
use livekit::e2ee::{E2eeOptions, EncryptionType};
use livekit::prelude::{ParticipantIdentity, RoomEvent, RoomOptions};
use livekit::webrtc::native::frame_cryptor::KeyDerivationAlgorithm;
use matrix_sdk::reqwest::Url;
use matrix_sdk::ruma::serde::{Base64, Raw};
use matrix_sdk::ruma::{OwnedDeviceId, OwnedUserId, UserId};
use matrix_sdk::{Client, Room};
use serde_json::{Value, json};
use tokio::sync::{broadcast, watch};
use tokio::task::JoinHandle;
use tracing::{debug, info, warn};

use crate::session::{Error, Result};

/// The state event a member's place in a call is.
pub const MEMBER_EVENT: &str = "org.matrix.msc3401.call.member";
/// The to-device event members send their media keys in.
pub const KEYS_EVENT: &str = "io.element.call.encryption_keys";
/// Asking a member for their media key again, when theirs never came or
/// can't decrypt what they send: Miscord's own, as Element Call has none.
/// Their Miscord sends its newest key back.
pub const KEY_REQUEST_EVENT: &str = "com.miscord.call.key_request";
/// Ringing the room for a call: MSC4075's newer form.
pub const RING_EVENT: &str = "org.matrix.msc4075.rtc.notification";
/// And its older one, which clients from before it still listen for.
pub const OLD_RING_EVENT: &str = "org.matrix.msc4075.call.notify";
/// Saying no to a ring (MSC4310), so the caller knows.
pub const DECLINE_EVENT: &str = "org.matrix.msc4310.rtc.decline";
/// How long a ring rings, as Element Call has it.
const RING_LIFETIME_MS: u64 = 30_000;
/// The longest a ring rings, whatever it asks for.
const MAX_RING_MS: u64 = 120_000;

/// How long after we vanish the homeserver takes our membership back.
const LEAVE_DELAY_MS: u64 = 8_000;
/// How often we tell it we're still here.
const LEAVE_RESTART: Duration = Duration::from_secs(5);
/// How long a membership lasts when the homeserver has no delayed leave
/// (matrix.org): a crashed client's lingers this long at most.
const EXPIRES: Duration = Duration::from_secs(15 * 60);
/// How often it's renewed then.
const RENEW: Duration = Duration::from_secs(5 * 60);
/// With a delayed leave the expiry only matters if that fails.
const EXPIRES_WITH_DELAY: Duration = Duration::from_secs(4 * 60 * 60);

/// How long our connection may stay lost, never back above poor, before
/// joining again: LiveKit keeps such a connection open, sending nothing
/// either way (seen on a phone whose sound stopped coming in), where a new
/// one comes straight back.
pub const STALLED_FOR: Duration = Duration::from_secs(30);
/// How often the members are checked for ones without our key.
const KEY_SHARING: Duration = Duration::from_secs(1);
/// How long a new key is shared before we encrypt with it, so the others
/// have it first: Element Call's wait.
const USE_KEY_DELAY: Duration = Duration::from_secs(5);
/// How long someone's media goes without a key we can use before we ask
/// them for it, and then between asking again.
const KEY_REQUEST_AFTER: Duration = Duration::from_secs(3);
const KEY_REQUEST_AGAIN: Duration = Duration::from_secs(10);
/// How many times we ask before leaving it.
const KEY_REQUESTS: u32 = 6;
/// Keys are numbered round a ring of this many, as in Element Call.
const KEY_RING: i32 = 256;

fn failed(what: &str) -> impl Fn(matrix_sdk::reqwest::Error) -> Error + '_ {
    move |e| Error::Timeline(format!("{what}: {e}"))
}

/// The first thing `find` finds in the homeserver's client well-known: the
/// one at the user's server name, else at the homeserver's address.
pub(crate) async fn from_well_known(client: &Client, find: impl Fn(&Value) -> Option<String>) -> Option<String> {
    let http = crate::net::http();
    let homeserver = client.homeserver();
    let base = homeserver.as_str().trim_end_matches('/');
    let server = client.user_id().map(|u| u.server_name().to_string());
    let mut candidates = vec![format!("{base}/.well-known/matrix/client")];
    if let Some(server) = server {
        candidates.insert(0, format!("https://{server}/.well-known/matrix/client"));
    }
    for url in candidates {
        let Ok(response) = http.get(&url).send().await else {
            continue;
        };
        let Ok(bytes) = response.bytes().await else { continue };
        let Ok(json) = serde_json::from_slice::<Value>(&bytes) else {
            continue;
        };
        if let Some(found) = find(&json) {
            return Some(found);
        }
    }
    None
}

/// The JWT service of the first LiveKit focus or transport in `list`.
fn livekit_service_in(list: Option<&Value>) -> Option<String> {
    list.and_then(Value::as_array).into_iter().flatten().find_map(|f| {
        let livekit = matches!(f["type"].as_str(), Some("livekit" | "m.livekit"));
        livekit.then(|| f["livekit_service_url"].as_str()).flatten().map(|u| u.trim_end_matches('/').to_owned())
    })
}

/// The JWT service of the homeserver's LiveKit focus: from MSC4143's
/// transports endpoint where the homeserver has one (Synapse 1.167 has it
/// in place of the well-known, and still names the JWT service there for
/// calls as Element Call makes them now), else from its well-known.
pub async fn livekit_service_url(client: &Client) -> Result<String> {
    if let Some(found) = from_transports(client).await {
        return Ok(found);
    }
    let found = from_well_known(client, |json| {
        livekit_service_in(json.get("org.matrix.msc4143.rtc_foci").or_else(|| json.get("m.rtc_foci")))
    })
    .await;
    found.ok_or_else(|| Error::Timeline("this homeserver has no LiveKit server for calls".into()))
}

/// [`livekit_service_url`] from `GET /_matrix/client/v1/rtc/transports`, or
/// its unstable form (whose list is `rtc_transports`).
async fn from_transports(client: &Client) -> Option<String> {
    let base = client.homeserver();
    let base = base.as_str().trim_end_matches('/');
    let http = crate::net::http();
    for (path, key) in [
        ("_matrix/client/v1/rtc/transports", "transports"),
        ("_matrix/client/unstable/org.matrix.msc4143/rtc/transports", "rtc_transports"),
    ] {
        let url = format!("{base}/{path}");
        let Ok((status, json)) = crate::net::send_authed(client, |token| http.get(&url).bearer_auth(token)).await
        else {
            continue;
        };
        if status.is_success()
            && let Some(found) = livekit_service_in(json.get(key))
        {
            return Some(found);
        }
    }
    None
}

/// A LiveKit address and token for the call in `room_id`, from the JWT
/// service, which learns who we are from an OpenID token.
async fn sfu_token(client: &Client, service_url: &str, room_id: &str) -> Result<(String, String)> {
    let device = client.device_id().ok_or(Error::NotLoggedIn)?.to_string();
    sfu_token_as(client, service_url, room_id, &device).await
}

/// [`sfu_token`] for a participant named after `device`.
async fn sfu_token_as(client: &Client, service_url: &str, room_id: &str, device: &str) -> Result<(String, String)> {
    use matrix_sdk::ruma::api::client::account::request_openid_token;
    let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
    let openid = client.send(request_openid_token::v3::Request::new(user)).await?;
    // The legacy endpoint, as Element Call uses with state-event memberships:
    // the participant it makes is `@user:server:DEVICE`.
    let body = json!({
        "room": room_id,
        "device_id": device,
        "openid_token": {
            "access_token": openid.access_token,
            "token_type": openid.token_type.to_string(),
            "matrix_server_name": openid.matrix_server_name,
            "expires_in": openid.expires_in.as_secs(),
        },
    });
    // Someone's waiting to join: a dropped request or a busy service gets
    // another go or two before the call fails.
    let http = crate::net::http();
    let body = body.to_string();
    let bytes = crate::net::retrying(&crate::net::QUICK_RETRIES, || {
        let request = http
            .post(format!("{service_url}/sfu/get"))
            .header("Content-Type", "application/json")
            .body(body.clone())
            .send();
        async move { request.await?.error_for_status()?.bytes().await }
    })
    .await
    .map_err(failed("the call's token"))?;
    let json: Value = serde_json::from_slice(&bytes)?;
    match (json["url"].as_str(), json["jwt"].as_str()) {
        (Some(url), Some(jwt)) => Ok((url.to_owned(), jwt.to_owned())),
        _ => Err(Error::Timeline("the call's token service answered oddly".into())),
    }
}

/// After our device in a [`Listener`]'s participant, so it never takes our
/// place in a call we join, and others can tell it from someone in the call.
pub const LISTENING: &str = "~listening";

/// A [`Listener`]'s participant, not someone in the call.
pub fn is_listener(identity: &str) -> bool {
    identity.ends_with(LISTENING)
}

/// After a user's ID in the participant of a stream from OBS (going live,
/// through the server's ingress): their screen, not someone more in the call.
pub const STREAM: &str = ":obs";

/// A stream from OBS: see [`STREAM`].
pub fn is_stream(identity: &str) -> bool {
    identity.starts_with('@') && identity.ends_with(STREAM)
}

/// What a track is: as it's published, but a stream's camera and microphone
/// (as LiveKit's WHIP labels everything it takes) are its streamer's screen
/// and its sound.
pub fn source_of(identity: &str, source: livekit::prelude::TrackSource) -> livekit::prelude::TrackSource {
    use livekit::prelude::TrackSource;
    match source {
        TrackSource::Camera if is_stream(identity) => TrackSource::Screenshare,
        TrackSource::Microphone if is_stream(identity) => TrackSource::ScreenshareAudio,
        source => source,
    }
}

/// Who's in the call, by person, for the chimes: one when someone comes or
/// goes, not when a device of theirs does, so a call moved from someone's
/// desktop to their phone is heard as nothing. None for a Miscord
/// listening for who speaks, as any does with the call's channel on
/// screen, since nobody joined.
#[derive(Debug, Default)]
struct Present(HashMap<String, usize>);

impl Present {
    /// `identity` connected: the chime, if they weren't here already.
    fn connected(&mut self, identity: &str) -> Option<crate::audio::Cue> {
        if is_listener(identity) {
            return None;
        }
        let devices = self.0.entry(crate::audio::user_of(identity).to_owned()).or_default();
        *devices += 1;
        (*devices == 1).then_some(crate::audio::Cue::Joined)
    }

    /// `identity` left: the chime, if that was the last of them here.
    fn disconnected(&mut self, identity: &str) -> Option<crate::audio::Cue> {
        if is_listener(identity) {
            return None;
        }
        let user = crate::audio::user_of(identity);
        match self.0.get_mut(user) {
            Some(devices) if *devices > 1 => {
                *devices -= 1;
                None
            }
            _ => {
                self.0.remove(user);
                Some(crate::audio::Cue::Left)
            }
        }
    }
}

/// Watching a call we're not in for who's speaking, as Discord's sidebar
/// shows for every call. It's connected to the call's media without a
/// membership and publishes nothing. LiveKit only gauges how loud someone
/// is for those subscribed to them, so it subscribes to each microphone
/// but turns it off, and the server sends none of it.
pub struct Listener {
    livekit: Arc<livekit::Room>,
    speaking: watch::Receiver<Vec<String>>,
    task: JoinHandle<()>,
}

impl Listener {
    pub async fn start(room: &Room) -> Result<Self> {
        let client = room.client();
        let device = format!("{}{LISTENING}", client.device_id().ok_or(Error::NotLoggedIn)?);
        let room_id = room.room_id().to_string();
        let (service_url, _) = call_focus(room, &device).await?;
        let (url, jwt) = sfu_token_as(&client, &service_url, &room_id, &device).await?;
        let mut options = RoomOptions::default();
        options.auto_subscribe = true;
        tls();
        let (livekit, mut events) = livekit::Room::connect(&url, &jwt, options)
            .await
            .map_err(|e| Error::Timeline(format!("LiveKit: {e}")))?;
        let livekit = Arc::new(livekit);
        debug!(%room_id, "listening for who's speaking");
        let (speakers, speaking) = watch::channel(Vec::new());
        let watching = livekit.clone();
        let task = tokio::spawn(async move {
            while let Some(event) = events.recv().await {
                match event {
                    RoomEvent::TrackSubscribed { publication, .. } => publication.set_enabled(false),
                    // Only those whose speaking changed come with it.
                    RoomEvent::ActiveSpeakersChanged { .. } | RoomEvent::ParticipantDisconnected(_) => {
                        let mut users: Vec<String> = watching
                            .remote_participants()
                            .values()
                            .filter(|p| p.is_speaking() && !is_listener(&p.identity().0) && !is_stream(&p.identity().0))
                            .map(|p| crate::audio::user_of(&p.identity().0).to_owned())
                            .collect();
                        users.sort();
                        users.dedup();
                        speakers.send_if_modified(|now| {
                            let changed = *now != users;
                            *now = users;
                            changed
                        });
                    }
                    _ => {}
                }
            }
        });
        Ok(Self { livekit, speaking, task })
    }

    /// The users speaking now, sorted, and every change.
    pub fn speaking(&self) -> watch::Receiver<Vec<String>> {
        self.speaking.clone()
    }

    pub async fn stop(self) {
        if let Err(e) = self.livekit.close().await {
            debug!("couldn't stop listening cleanly: {e}");
        }
    }
}

impl Drop for Listener {
    fn drop(&mut self) {
        self.task.abort();
    }
}

/// [`Listener`]s on the calls whose speakers are wanted, and who's speaking
/// in each: a room is there while someone in its call is.
#[derive(Default)]
pub struct Listening {
    listeners: tokio::sync::Mutex<HashMap<String, (Listener, JoinHandle<()>)>>,
    speaking: watch::Sender<ActiveCalls>,
}

impl Listening {
    pub fn subscribe(&self) -> watch::Receiver<ActiveCalls> {
        self.speaking.subscribe()
    }

    /// Listens to the calls in `rooms` and no others. One that can't be
    /// listened to is tried again the next time it's asked for.
    pub async fn set(self: &Arc<Self>, client: &Client, rooms: &[String]) {
        let mut listeners = self.listeners.lock().await;
        let gone: Vec<String> = listeners.keys().filter(|r| !rooms.contains(r)).cloned().collect();
        for room_id in gone {
            if let Some((listener, forwarding)) = listeners.remove(&room_id) {
                forwarding.abort();
                listener.stop().await;
            }
            self.speaking.send_if_modified(|speaking| speaking.remove(&room_id).is_some());
        }
        let new = rooms.iter().filter(|r| !listeners.contains_key(*r)).filter_map(|id| {
            let room = client.get_room(<&matrix_sdk::ruma::RoomId>::try_from(id.as_str()).ok()?)?;
            Some(async move { (id.clone(), Listener::start(&room).await) })
        });
        for (room_id, started) in futures_util::future::join_all(new).await {
            let listener = match started {
                Ok(listener) => listener,
                Err(e) => {
                    debug!(%room_id, "can't listen for who's speaking: {e}");
                    continue;
                }
            };
            let mut speaking = listener.speaking();
            let (this, id) = (Arc::downgrade(self), room_id.clone());
            let forwarding = tokio::spawn(async move {
                loop {
                    let users = speaking.borrow_and_update().clone();
                    let Some(this) = this.upgrade() else { break };
                    this.speaking.send_if_modified(|all| match users.is_empty() {
                        true => all.remove(&id).is_some(),
                        false => all.insert(id.clone(), users.clone()).as_ref() != Some(&users),
                    });
                    drop(this);
                    if speaking.changed().await.is_err() {
                        break;
                    }
                }
            });
            listeners.insert(room_id, (listener, forwarding));
        }
    }
}

/// Our membership's state key, as Element Call makes it.
pub fn state_key(user: &UserId, device: &str) -> String {
    format!("_{user}_{device}_m.call")
}

/// A member's participant on the LiveKit server.
pub fn identity(user: &str, device: &str) -> String {
    format!("{user}:{device}")
}

pub(crate) fn now_ms() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_millis() as u64)
}

/// What a call's for, as MSC4310's `m.call.intent` says: talking, or
/// seeing each other too, which a DM's ring tells the others.
pub fn intent(video: bool) -> &'static str {
    if video { "video" } else { "audio" }
}

/// Our membership, as Element Call writes it: joined at `created_ts`, and
/// over `expires` after that.
fn membership(
    user: &UserId,
    device: &str,
    foci: &[String],
    created_ts: u64,
    expires: Duration,
    video: bool,
    alongside: bool,
) -> Value {
    let foci: Vec<Value> = foci.iter().map(|url| json!({ "type": "livekit", "livekit_service_url": url })).collect();
    let mut content = json!({
        "application": "m.call",
        "call_id": "",
        "scope": "m.room",
        "device_id": device,
        "membershipID": identity(user.as_str(), device),
        "created_ts": created_ts,
        "expires": expires.as_millis() as u64,
        "m.call.intent": intent(video),
        "focus_active": { "type": "livekit", "focus_selection": "oldest_membership" },
        "foci_preferred": foci,
        // We play others' soundboards from a track of their own, which
        // Element Call doesn't: theirs go in the microphone where it's here.
        BOARD_FIELD: true,
    });
    if alongside {
        content[ALONGSIDE_FIELD] = json!(true);
    }
    content
}

/// The mixer's queue for `who`'s audio track from `source`, called `name`:
/// a screen's sound and a soundboard on its own track apart from their
/// voice, under the same person.
#[cfg(voice)]
fn queue_of(who: &str, source: livekit::prelude::TrackSource, name: &str) -> String {
    use livekit::prelude::TrackSource;
    match source {
        TrackSource::ScreenshareAudio => crate::audio::screen_queue(who),
        TrackSource::Unknown if name == crate::audio::BOARD_TRACK => crate::audio::board_queue(who),
        _ => who.to_owned(),
    }
}

/// Says a member plays soundboards sent on a track of their own.
pub const BOARD_FIELD: &str = "com.miscord.soundboard_track";

/// On a membership of a device that joined a call one of our others is in
/// alongside it (a second computer to share a screen from), rather than to
/// take the call over: the other stays.
pub const ALONGSIDE_FIELD: &str = "com.miscord.alongside";

/// Whether everyone else in `room`'s call (we're `own`, by identity) plays
/// soundboards sent on their own track: then ours goes that way, for each
/// to turn off as they like.
pub(crate) async fn everyone_hears_boards(room: &Room, own: &str) -> bool {
    let now = now_ms();
    membership_events(room).await.iter().all(|json| match call_member(json, now) {
        Some(m) if identity(m.user.as_str(), m.device.as_str()) != own => json["content"][BOARD_FIELD] == true,
        _ => true,
    })
}

/// Someone's device in a call, and when it joined: the membership's
/// `created_ts`, which renewals keep, so a new one means they left and came
/// back (or the event's own time, for memberships without one).
#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub struct CallMember {
    pub user: OwnedUserId,
    pub device: OwnedDeviceId,
    pub joined: u64,
}

/// A call membership's member, unless it's a leave or has run out by `now`
/// (ms): a client that quit without leaving, on a homeserver with no
/// delayed leave, is gone once its `expires` is up.
fn call_member(json: &Value, now: u64) -> Option<CallMember> {
    let content = &json["content"];
    let device = content["device_id"].as_str()?;
    let user = OwnedUserId::try_from(json["sender"].as_str()?).ok()?;
    let joined = content["created_ts"].as_u64().or_else(|| json["origin_server_ts"].as_u64())?;
    if let Some(expires) = content["expires"].as_u64()
        && joined.saturating_add(expires) < now
    {
        return None;
    }
    Some(CallMember { user, device: OwnedDeviceId::from(device), joined })
}

/// The call memberships in `room`, as JSON.
async fn membership_events(room: &Room) -> Vec<Value> {
    let Ok(events) = room.get_state_events(MEMBER_EVENT.into()).await else {
        return Vec::new();
    };
    events
        .into_iter()
        .filter_map(|raw| match raw {
            matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState::Sync(e) => e.deserialize_as().ok(),
            _ => None,
        })
        .collect()
}

/// The current memberships of `room`'s call, by event ID, to whose they
/// are (their participant identity).
pub(crate) async fn membership_ids(room: &Room) -> std::collections::HashMap<String, String> {
    let now = now_ms();
    membership_events(room)
        .await
        .iter()
        .filter_map(|json| {
            let member = call_member(json, now)?;
            Some((json["event_id"].as_str()?.to_owned(), identity(member.user.as_str(), member.device.as_str())))
        })
        .collect()
}

/// Who's in the call in `room`, from their memberships.
pub async fn call_members(room: &Room) -> Vec<CallMember> {
    let now = now_ms();
    membership_events(room).await.iter().filter_map(|json| call_member(json, now)).collect()
}

/// Whether membership event `json` is ours from another device that joined
/// the call after we did at `joined` (ms): the call moved there, as when
/// the phone answers what the desktop is in, and this device should go.
/// A renewal of a device that was in before us keeps its `created_ts`, so
/// two devices in the call at once never send each other away; nor does
/// one that came in alongside us ([ALONGSIDE_FIELD]).
fn moved_to_another_device(json: &Value, me: &str, own_device: &str, joined: u64, now: u64) -> bool {
    json["sender"].as_str() == Some(me)
        && json["content"][ALONGSIDE_FIELD] != json!(true)
        && call_member(json, now).is_some_and(|m| m.device.as_str() != own_device && m.joined > joined)
}

/// The first LiveKit JWT service a membership prefers.
fn preferred_focus(json: &Value) -> Option<String> {
    livekit_service_in(json["content"].get("foci_preferred"))
}

/// The LiveKit JWT service of whoever has been in the call longest, other
/// than `us` (a membership of ours left from before): everyone has to be
/// on one LiveKit server to see and hear each other, and people from other
/// homeservers would otherwise each go to their own.
fn oldest_focus(events: &[Value], us: (&UserId, &str), now: u64) -> Option<String> {
    events
        .iter()
        .filter_map(|json| {
            let member = call_member(json, now)?;
            let ours = member.user == us.0 && member.device.as_str() == us.1;
            (!ours).then_some((member.joined, json))
        })
        .filter_map(|(joined, json)| Some((joined, preferred_focus(json)?)))
        .min_by_key(|(joined, _)| *joined)
        .map(|(_, focus)| focus)
}

/// The LiveKit JWT service to join `room`'s call through: the oldest
/// member's, or our homeserver's for a call nobody's in. Also our
/// homeserver's own, for our membership to offer after it.
async fn call_focus(room: &Room, device: &str) -> Result<(String, Option<String>)> {
    let client = room.client();
    let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
    let own = livekit_service_url(&client).await;
    match oldest_focus(&membership_events(room).await, (&user, device), now_ms()) {
        Some(focus) => Ok((focus, own.ok())),
        None => own.map(|own| (own, None)),
    }
}

/// Who's in the call in `room`, as (user, device).
pub async fn members(room: &Room) -> Vec<(OwnedUserId, OwnedDeviceId)> {
    call_members(room).await.into_iter().map(|m| (m.user, m.device)).collect()
}

/// Who's in the call in each room that has one: room id to users, the
/// earliest to join first.
pub type ActiveCalls = BTreeMap<String, Vec<String>>;

/// Whether `user` may be in `room`'s call, which is whether they may send
/// a membership: unset in its power levels, that's moderators only, as
/// for any state. A voice channel without it (made before Miscord set it,
/// or by another client) is opened to everyone, as Miscord makes them, by
/// whoever of us may change its permissions, when they join.
pub(crate) enum Connect {
    Allowed,
    /// Allowed once we've opened it to everyone.
    Opens,
    Denied,
}

pub(crate) fn connect(room: &Room, levels: &matrix_sdk::ruma::events::room::power_levels::RoomPowerLevels, user: &matrix_sdk::ruma::UserId) -> Connect {
    use matrix_sdk::ruma::events::{StateEventType, TimelineEventType};
    let unset = !levels.events.contains_key(&TimelineEventType::from(MEMBER_EVENT))
        || !levels.events.contains_key(&TimelineEventType::from(crate::voice_status::EVENT));
    let voice = room.room_type().is_some_and(|t| t.to_string() == crate::servers::VOICE_ROOM_TYPE);
    if unset && voice && levels.user_can_send_state(user, StateEventType::RoomPowerLevels) {
        Connect::Opens
    } else if levels.user_can_send_state(user, StateEventType::from(MEMBER_EVENT)) {
        Connect::Allowed
    } else {
        Connect::Denied
    }
}

/// Why we can't join a call, as people are told.
pub const NO_CONNECT: &str = "You don't have permission to join this call: it needs a role with Connect";

async fn may_join(room: &Room, user: &matrix_sdk::ruma::UserId) -> Result<()> {
    let Ok(levels) = room.power_levels().await else { return Ok(()) };
    match connect(room, &levels, user) {
        Connect::Allowed => Ok(()),
        Connect::Opens => {
            match open_voice_to_everyone(room).await {
                Ok(()) => info!(room_id = %room.room_id(), "opened the voice channel's call to everyone"),
                Err(e) => warn!(room_id = %room.room_id(), "couldn't open the voice channel's call to everyone: {e}"),
            }
            Ok(())
        }
        Connect::Denied => Err(Error::Invalid(NO_CONNECT.to_owned())),
    }
}

/// Lets everyone send call memberships in `room`, at its default level,
/// and its status whoever may be in its call, where they're unset.
async fn open_voice_to_everyone(room: &Room) -> Result<()> {
    use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState;
    use matrix_sdk::ruma::events::StateEventType;
    let Some(RawAnySyncOrStrippedState::Sync(raw)) = room.get_state_event(StateEventType::RoomPowerLevels, "").await?
    else {
        return Ok(());
    };
    let mut event: serde_json::Value = serde_json::from_str(raw.json().get())?;
    let content = event["content"].take();
    let mut content = match content {
        serde_json::Value::Object(map) => map,
        _ => return Ok(()),
    };
    let everyone = content.get("users_default").cloned().unwrap_or(json!(0));
    let events = content.entry("events").or_insert_with(|| json!({}));
    if let Some(events) = events.as_object_mut() {
        let member = events.entry(MEMBER_EVENT).or_insert(everyone).clone();
        events.entry(crate::voice_status::EVENT).or_insert(member);
    }
    room.send_state_event_raw("m.room.power_levels", "", serde_json::Value::Object(content)).await?;
    Ok(())
}

/// How often memberships are looked at again, for ones that expired
/// without anyone saying so.
const CALLS_SWEEP: Duration = Duration::from_secs(30);

/// Leftover memberships are looked for every this many sweeps (5 minutes).
const LEFTOVERS_EVERY: u64 = 10;

/// The people in `room`'s call, each once, from memberships that haven't
/// expired.
pub fn participants(room: &Room) -> Vec<String> {
    let mut seen = HashSet::new();
    room.active_room_call_participants()
        .into_iter()
        .filter(|u| seen.insert(u.clone()))
        .map(|u| u.to_string())
        .collect()
}

/// The rooms of the calls this process is in, so sweeping up leftovers
/// never takes our own membership while it's live.
static IN_CALL: Mutex<Vec<String>> = Mutex::new(Vec::new());

fn in_call(room_id: &str) -> bool {
    IN_CALL.lock().unwrap().iter().any(|r| r == room_id)
}

fn left(room_id: &str) {
    let mut rooms = IN_CALL.lock().unwrap();
    if let Some(i) = rooms.iter().position(|r| r == room_id) {
        rooms.swap_remove(i);
    }
}

/// Takes back our memberships that nobody is behind: this device's, left
/// by a crash while no call is open here, and those of devices since signed
/// out. On a homeserver without delayed leaves they'd keep us in the call
/// until they expire.
async fn clear_leftovers(client: &Client, rooms: &[Room]) {
    let (Some(user), Some(own)) = (client.user_id(), client.device_id()) else { return };
    let mut ours = Vec::new();
    for room in rooms {
        let Ok(events) = room.get_state_events(MEMBER_EVENT.into()).await else { continue };
        for raw in events {
            let matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState::Sync(raw) = raw else { continue };
            let Ok(json) = raw.deserialize_as::<Value>() else { continue };
            let (Some(sender), Some(key), Some(device)) =
                (json["sender"].as_str(), json["state_key"].as_str(), json["content"]["device_id"].as_str())
            else {
                continue;
            };
            if sender == user.as_str() {
                ours.push((room.clone(), key.to_owned(), device.to_owned()));
            }
        }
    }
    if ours.is_empty() {
        return;
    }
    // Only asked for when there's someone else's to judge.
    let mut devices: Option<HashSet<String>> = None;
    for (room, key, device) in ours {
        let stale = if device == own.as_str() {
            !in_call(room.room_id().as_str())
        } else {
            if devices.is_none() {
                match client.devices().await {
                    Ok(list) => devices = Some(list.devices.into_iter().map(|d| d.device_id.to_string()).collect()),
                    Err(e) => {
                        debug!("couldn't list our devices: {e}");
                        return;
                    }
                }
            }
            devices.as_ref().is_some_and(|d| !d.contains(&device))
        };
        if !stale {
            continue;
        }
        let empty = Raw::new(&json!({})).map(Raw::cast_unchecked);
        if let Ok(empty) = empty
            && let Err(e) = room.send_state_event_raw(MEMBER_EVENT, &key, empty).await
        {
            debug!("couldn't take back a leftover call membership: {e}");
        }
    }
}

/// Brings `room`'s entry in `calls` up to date, and stops its ring once
/// the call's over or we're in it (on any device).
pub fn refresh(calls: &watch::Sender<ActiveCalls>, rings: &Rings, room: &Room) {
    let people = participants(room);
    let id = room.room_id().as_str();
    stop_if_over(rings, room, &people);
    calls.send_if_modified(|calls| {
        if people.is_empty() {
            calls.remove(id).is_some()
        } else if calls.get(id) != Some(&people) {
            calls.insert(id.to_owned(), people);
            true
        } else {
            false
        }
    });
}

/// Stops `room`'s ring once its call, of `people`, is over or we're in it.
fn stop_if_over(rings: &Rings, room: &Room, people: &[String]) {
    let me = room.client().user_id().map(|u| u.to_string());
    if people.is_empty() {
        rings.call_over(room.room_id().as_str());
    } else if me.is_some_and(|me| people.contains(&me)) {
        rings.stop(room.room_id().as_str());
    }
}

/// Stops a ring as soon as sync brings the call's end, or us joining it
/// on another device: [`follow`]'s part in that, for when it isn't running.
pub fn end_rings(client: &Client, rings: Arc<Rings>) -> matrix_sdk::event_handler::EventHandlerHandle {
    client.add_event_handler(move |event: Raw<matrix_sdk::ruma::events::AnySyncStateEvent>, room: Room| {
        let rings = rings.clone();
        async move {
            if event.get_field::<String>("type").ok().flatten().as_deref() == Some(MEMBER_EVENT) {
                stop_if_over(&rings, &room, &participants(&room));
            }
        }
    })
}

/// Keeps `calls` current: on every membership sync brings, and every so
/// often for the ones that ran out.
pub async fn follow(client: Client, calls: watch::Sender<ActiveCalls>, rings: Arc<Rings>) {
    let handler = {
        let (calls, rings) = (calls.clone(), rings.clone());
        client.add_event_handler(move |event: Raw<matrix_sdk::ruma::events::AnySyncStateEvent>, room: Room| {
            let (calls, rings) = (calls.clone(), rings.clone());
            async move {
                if event.get_field::<String>("type").ok().flatten().as_deref() == Some(MEMBER_EVENT) {
                    refresh(&calls, &rings, &room);
                }
            }
        })
    };
    let ring_handler = catch_rings(&client, rings.clone());
    // The handler goes when this does.
    struct Remove(Client, Option<matrix_sdk::event_handler::EventHandlerHandle>);
    impl Drop for Remove {
        fn drop(&mut self) {
            if let Some(handle) = self.1.take() {
                self.0.remove_event_handler(handle);
            }
        }
    }
    let _remove = Remove(client.clone(), Some(handler));
    let _remove_rings = Remove(client.clone(), Some(ring_handler));
    let mut sweep = 0u64;
    loop {
        let joined = client.joined_rooms();
        let ids: HashSet<String> = joined.iter().map(|r| r.room_id().to_string()).collect();
        for room in &joined {
            refresh(&calls, &rings, room);
        }
        // Leftovers come of a crash or a device signed out, so they're
        // looked for at the start and now and then, not every sweep: it
        // reads every room's call memberships from the store.
        if sweep.is_multiple_of(LEFTOVERS_EVERY) {
            clear_leftovers(&client, &joined).await;
        }
        sweep += 1;
        // Rooms we left.
        calls.send_if_modified(|calls| {
            let before = calls.len();
            calls.retain(|id, _| ids.contains(id));
            calls.len() != before
        });
        tokio::time::sleep(CALLS_SWEEP).await;
    }
}

/// Rings `rings` for the calls ringing us in what sync brings, and stops
/// one we decline on another device. The
/// handler stays until it's removed.
pub fn catch_rings(client: &Client, rings: Arc<Rings>) -> matrix_sdk::event_handler::EventHandlerHandle {
    client.add_event_handler(move |event: Raw<matrix_sdk::ruma::events::AnySyncTimelineEvent>, room: Room| {
        let rings = rings.clone();
        async move {
            let Ok(json) = event.deserialize_as::<Value>() else { return };
            if json["type"] != "m.room.encrypted" {
                caught(&rings, &room, &json);
                return;
            }
            // Here before its key, which sync brings next. Only a recent
            // one can still be ringing.
            let sent = json["origin_server_ts"].as_u64().unwrap_or(0);
            if sent + MAX_RING_MS < now_ms() {
                return;
            }
            let deciphering = Deciphering::new(&rings);
            tokio::spawn(async move {
                let _deciphering = deciphering;
                if let Some((raw, _)) = crate::notifications::decrypted(&room, &event).await
                    && let Ok(json) = raw.deserialize_as::<Value>()
                {
                    caught(&rings, &room, &json);
                }
            });
        }
    })
}

/// A ring for us in `event`, or our decline on another device.
fn caught(rings: &Arc<Rings>, room: &Room, event: &Value) {
    if event["type"] == DECLINE_EVENT && room.client().user_id().is_some_and(|me| event["sender"] == me.as_str()) {
        rings.stop(room.room_id().as_str());
    } else if let Some(ring) = ring_in(event, room) {
        rings.ring(ring);
    }
}

/// An encrypted event waiting for its key, which may be a ring, counted in
/// [`Rings::deciphering`].
struct Deciphering(Arc<Rings>);

impl Deciphering {
    fn new(rings: &Arc<Rings>) -> Self {
        rings.deciphering.send_modify(|n| *n += 1);
        Self(rings.clone())
    }
}

impl Drop for Deciphering {
    fn drop(&mut self) {
        self.0.deciphering.send_modify(|n| *n -= 1);
    }
}

/// Declines the ring `event_id` in `room`, telling the caller (MSC4310),
/// as from a notification's Decline while Miscord was closed, when this
/// process never saw the ring itself.
pub async fn decline_ring(room: &Room, rings: &Rings, event_id: &str) -> Result<()> {
    rings.stop(room.room_id().as_str());
    room.send_raw(
        DECLINE_EVENT,
        json!({ "m.relates_to": { "rel_type": "m.reference", "event_id": event_id } }),
    )
    .await?;
    Ok(())
}

/// Rings everyone in `room` for the call our membership `membership`
/// started: both forms of MSC4075, as Element Call sends them.
async fn send_ring(room: Room, membership: String, video: bool) {
    let mentions = json!({ "user_ids": [], "room": true });
    let ring = json!({
        "m.mentions": mentions,
        "notification_type": "ring",
        "m.call.intent": intent(video),
        "m.relates_to": { "rel_type": "m.reference", "event_id": membership },
        "sender_ts": now_ms(),
        "lifetime": RING_LIFETIME_MS,
    });
    let old = json!({
        "application": "m.call",
        "m.mentions": mentions,
        "notify_type": "ring",
        "call_id": "",
        "m.call.intent": intent(video),
    });
    for (kind, content) in [(RING_EVENT, ring), (OLD_RING_EVENT, old)] {
        if let Err(e) = room.send_raw(kind, content).await {
            warn!("couldn't ring the call: {e}");
        }
    }
}

/// Someone ringing us for their call.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Ring {
    pub room_id: String,
    /// Who started the call.
    pub caller: String,
    /// The ring's event, for declining; none for the older form.
    pub event_id: Option<String>,
    /// The caller's call membership it rings for, telling one call from
    /// the next; none for the older form.
    pub call: Option<String>,
    /// When it stops ringing, in ms since the epoch.
    pub until_ms: u64,
    /// A video call: the caller's camera is on, and ours would be.
    pub video: bool,
}

/// The calls ringing us now, by room.
#[derive(Debug, Default)]
pub struct Rings {
    feed: watch::Sender<BTreeMap<String, Ring>>,
    /// Rooms whose ring was answered or declined, with that ring's end
    /// and call, so the call's other form doesn't ring again until then;
    /// a new call does.
    quiet: Mutex<HashMap<String, (u64, Option<String>)>>,
    /// Encrypted events still waiting for their keys, any of which may be
    /// a ring.
    deciphering: watch::Sender<usize>,
}

impl Rings {
    /// The rings now, then every change.
    pub fn subscribe(&self) -> watch::Receiver<BTreeMap<String, Ring>> {
        self.feed.subscribe()
    }

    /// Starts ringing for `ring`, unless it's over or was answered.
    pub(crate) fn ring(self: &Arc<Self>, ring: Ring) {
        let now = now_ms();
        let same_call = |(until, call): &(u64, Option<String>)| {
            *until > now && (ring.call.is_none() || call.is_none() || ring.call == *call)
        };
        if ring.until_ms <= now || self.quiet.lock().unwrap().get(&ring.room_id).is_some_and(same_call) {
            return;
        }
        let rings = self.clone();
        let (room_id, until) = (ring.room_id.clone(), ring.until_ms);
        self.feed.send_modify(|feed| {
            // The newer form's event, for declining, wins over the older's.
            let earlier = feed.get(&ring.room_id);
            let event_id = ring.event_id.clone().or_else(|| earlier.and_then(|r| r.event_id.clone()));
            let call = ring.call.clone().or_else(|| earlier.and_then(|r| r.call.clone()));
            feed.insert(ring.room_id.clone(), Ring { event_id, call, ..ring });
        });
        tokio::spawn(async move {
            tokio::time::sleep(Duration::from_millis(until.saturating_sub(now_ms()))).await;
            rings.feed.send_if_modified(|feed| {
                if feed.get(&room_id).is_some_and(|r| r.until_ms == until) {
                    feed.remove(&room_id);
                    true
                } else {
                    false
                }
            });
        });
    }

    /// Once no event that may be a ring is waiting for its key.
    pub async fn deciphered(&self) {
        let _ = self.deciphering.subscribe().wait_for(|n| *n == 0).await;
    }

    /// Stops `room_id`'s ring, its call over: the next call there rings,
    /// however soon.
    pub fn call_over(&self, room_id: &str) {
        self.stop(room_id);
        self.quiet.lock().unwrap().remove(room_id);
    }

    /// Stops `room_id`'s ring: answered, declined, or the call's over.
    pub fn stop(&self, room_id: &str) -> Option<Ring> {
        let mut stopped = None;
        self.feed.send_if_modified(|feed| {
            stopped = feed.remove(room_id);
            stopped.is_some()
        });
        if let Some(ring) = &stopped {
            self.quiet.lock().unwrap().insert(room_id.to_owned(), (ring.until_ms, ring.call.clone()));
        }
        stopped
    }
}

/// Declines the call ringing us in `room`, telling the caller (MSC4310).
pub async fn decline(room: &Room, rings: &Rings) -> Result<()> {
    let Some(ring) = rings.stop(room.room_id().as_str()) else { return Ok(()) };
    let Some(event_id) = ring.event_id else { return Ok(()) };
    room.send_raw(
        DECLINE_EVENT,
        json!({ "m.relates_to": { "rel_type": "m.reference", "event_id": event_id } }),
    )
    .await?;
    Ok(())
}

/// A ring in `event`, sent to `room`, if it's for us and still ringing.
fn ring_in(event: &Value, room: &Room) -> Option<Ring> {
    let me = room.client().user_id()?.to_owned();
    let sender = event["sender"].as_str()?;
    // Ours, or we're in the call already, on this device or another; or
    // it's over already, as sync brings it.
    let people = room.active_room_call_participants();
    if sender == me.as_str() || people.contains(&me) || people.is_empty() {
        return None;
    }
    let content = &event["content"];
    let sent = event["origin_server_ts"].as_u64()?;
    let (until, event_id, call) = match event["type"].as_str()? {
        RING_EVENT if content["notification_type"] == "ring" => {
            // The sender's clock may be off: never later than the server's.
            let start = content["sender_ts"].as_u64().unwrap_or(sent).min(sent);
            let lifetime = content["lifetime"].as_u64().unwrap_or(RING_LIFETIME_MS).min(MAX_RING_MS);
            let call = content["m.relates_to"]["event_id"].as_str().map(str::to_owned);
            (start + lifetime, event["event_id"].as_str().map(str::to_owned), call)
        }
        OLD_RING_EVENT if content["notify_type"] == "ring" => (sent + RING_LIFETIME_MS, None, None),
        _ => return None,
    };
    // Rung for everyone, or us by name.
    let mentions = &content["m.mentions"];
    let for_us = mentions["room"] == true
        || mentions["user_ids"].as_array().is_some_and(|ids| ids.iter().any(|id| id == me.as_str()));
    for_us.then(|| Ring {
        room_id: room.room_id().to_string(),
        caller: sender.to_owned(),
        event_id,
        call,
        until_ms: until,
        video: content["m.call.intent"] == "video",
    })
}

/// Tells the homeserver we're still here, putting our delayed leave `id` off.
async fn restart_leave(client: &Client, id: &str) -> Result<()> {
    let path = ["_matrix", "client", "unstable", "org.matrix.msc4140", "delayed_events", id];
    delayed(client, "POST", &path, None, json!({ "action": "restart" })).await.map(|_| ())
}

/// Asks the homeserver to take our membership (`state_key`) in `room_id`'s
/// call back unless we keep telling it we're here: its id, for that.
async fn schedule_leave(client: &Client, room_id: &str, state_key: &str) -> Result<Option<String>> {
    let json = delayed(
        client,
        "PUT",
        &["_matrix", "client", "v3", "rooms", room_id, "state", MEMBER_EVENT, state_key],
        Some(("org.matrix.msc4140.delay", &LEAVE_DELAY_MS.to_string())),
        json!({}),
    )
    .await?;
    Ok(json["delay_id"].as_str().map(str::to_owned))
}

/// A homeserver request outside matrix-sdk's API: delayed events.
async fn delayed(
    client: &Client,
    method: &str,
    path: &[&str],
    query: Option<(&str, &str)>,
    body: Value,
) -> Result<Value> {
    let mut url = Url::parse(client.homeserver().as_str()).map_err(|e| Error::Timeline(e.to_string()))?;
    url.path_segments_mut()
        .map_err(|_| Error::Timeline("bad homeserver URL".into()))?
        .pop_if_empty()
        .extend(path);
    if let Some((k, v)) = query {
        url.query_pairs_mut().append_pair(k, v);
    }
    let http = crate::net::http();
    let body = body.to_string();
    let (status, json) = crate::net::send_authed(client, |token| {
        match method {
            "PUT" => http.put(url.clone()),
            _ => http.post(url.clone()),
        }
        .bearer_auth(token)
        .header("Content-Type", "application/json")
        .body(body.clone())
    })
    .await
    .map_err(|e| e.into_error(failed("delayed event")))?;
    if !status.is_success() {
        // The server's reason, which the status alone doesn't give.
        return Err(Error::Timeline(format!(
            "delayed event: {status}: {} {}",
            json["errcode"].as_str().unwrap_or(""),
            json["error"].as_str().unwrap_or("")
        )));
    }
    Ok(json)
}

/// Our connection to a call's media.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Connection {
    Connected,
    /// It dropped; LiveKit is getting it back.
    Reconnecting,
    Disconnected,
}

/// Someone else connected to the call.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Participant {
    /// `@user:server:DEVICE`, see [`identity`].
    pub identity: String,
    pub speaking: bool,
    /// Their microphone is off.
    pub muted: bool,
    /// A guest's name, from a call link (see [`crate::call_links`]): they
    /// have no Matrix profile to name them.
    pub name: Option<String>,
}

/// Logs what happens to the call's connection, so a report of a call that
/// broke up says whose connection it was: ours dropping or reconnecting,
/// and anyone's quality falling, ours at `info`, the others' at `debug`.
fn log_connection(room_id: &str, event: &RoomEvent) {
    use livekit::prelude::ConnectionQuality;
    match event {
        RoomEvent::Reconnecting => warn!(%room_id, "the call's connection dropped; reconnecting"),
        RoomEvent::Reconnected => info!(%room_id, "the call's connection is back"),
        RoomEvent::Disconnected { reason } => warn!(%room_id, ?reason, "the call's connection ended"),
        RoomEvent::ConnectionQualityChanged { quality, participant } => {
            let local = matches!(participant, livekit::prelude::Participant::Local(_));
            let who = participant.identity().0;
            match (local, quality) {
                (true, ConnectionQuality::Poor | ConnectionQuality::Lost) => {
                    warn!(%room_id, ?quality, "our connection to the call is poor")
                }
                (true, _) => info!(%room_id, ?quality, "our connection to the call"),
                (false, _) => debug!(%room_id, who, ?quality, "someone's connection to the call"),
            }
        }
        _ => {}
    }
}

/// Notes our connection's `quality` at `now`: lost starts the clock, good
/// or better stops it, and poor leaves it be, as a connection on its way
/// down or back goes through poor.
fn stall_seen(
    lost_since: &Mutex<Option<std::time::Instant>>,
    quality: livekit::prelude::ConnectionQuality,
    now: std::time::Instant,
) {
    use livekit::prelude::ConnectionQuality;
    let mut since = lost_since.lock().unwrap();
    match quality {
        ConnectionQuality::Lost => {
            since.get_or_insert(now);
        }
        ConnectionQuality::Poor => {}
        _ => *since = None,
    }
}

fn stalled_at(lost_since: &Mutex<Option<std::time::Instant>>, now: std::time::Instant) -> bool {
    lost_since.lock().unwrap().is_some_and(|since| now.duration_since(since) >= STALLED_FOR)
}

/// Chooses rustls's crypto for LiveKit's connection. With more than one
/// provider compiled in (ring, and aws-lc-rs through other crates) rustls
/// won't pick by itself and panics on the first `wss://` connection.
fn tls() {
    static ONCE: std::sync::Once = std::sync::Once::new();
    ONCE.call_once(|| {
        // Someone else already chose: theirs is fine.
        // ring, though rustls deprecates it now for lacking post-quantum key
        // exchange: aws-lc-rs, its choice, isn't built for every platform yet.
        #[allow(deprecated)]
        let _ = rustls::crypto::ring::default_provider().install_default();
    });
}

/// Shows others' video as soon as it's decoded, rather than after the
/// buffer WebRTC keeps to smooth it out, so a stream's as live as it can
/// be. For every call from then on, so it's done as Miscord starts, before
/// any; later, it's said in the log and left as it was.
pub fn watch_streams_live() {
    if let Err(e) = livekit::webrtc::enable_zero_playout_delay() {
        tracing::warn!("streams keep WebRTC's playout delay: {e}");
    }
}

/// Being in a call.
pub struct Call {
    room: Room,
    livekit: livekit::Room,
    events: broadcast::Sender<RoomEvent>,
    keys: Option<KeyProvider>,
    /// The index of the key our media is encrypted with.
    key_index: Arc<AtomicI32>,
    state_key: String,
    /// Our delayed leave's id, a new one if it had to be sent again.
    delay_id: Option<Arc<Mutex<String>>>,
    tasks: Vec<JoinHandle<()>>,
    key_handler: Option<matrix_sdk::event_handler::EventHandlerHandle>,
    /// Videos something is watching; the rest are off.
    pub(crate) watched: crate::call_video::Watched,
    /// Our camera, while it's sent.
    pub(crate) camera: crate::camera::Sent,
    /// Our screen, while it's shared.
    pub(crate) screen: crate::camera::Sent,
    /// Sound with our screen, while it's shared.
    pub(crate) screen_sound: std::sync::Mutex<Option<crate::screen::SentSound>>,
    /// Why LiveKit ended the connection, once it has.
    ended_by: Arc<Mutex<Option<livekit::DisconnectReason>>>,
    /// Since when our connection's been lost, and not back to good since.
    lost_since: Arc<Mutex<Option<std::time::Instant>>>,
    /// Another of our devices joined the call since we did: it's moved there.
    moved: Arc<AtomicBool>,
    moved_handler: Option<matrix_sdk::event_handler::EventHandlerHandle>,
    /// Hands raised and reactions, and what keeps them current.
    reactions: Arc<crate::call_reactions::Reactions>,
    /// Everyone else plays soundboards from a track of their own.
    boards_heard: Arc<AtomicBool>,
    reaction_handlers: Vec<matrix_sdk::event_handler::EventHandlerHandle>,
    /// The stage, when the call's channel is one ([`crate::stage`]).
    stage: Arc<std::sync::Mutex<Option<crate::stage::Stage>>>,
    /// The call's channel is a stage, known before its speakers are.
    stage_channel: Arc<AtomicBool>,
}

impl Call {
    /// Joins the call in `room`, starting it if nobody's in it.
    pub async fn join(room: &Room) -> Result<Self> {
        Self::join_for(room, false).await
    }

    /// Joins the call in `room` to talk, or with `video` to see each other
    /// too: what our membership says, and a DM's ring.
    pub async fn join_for(room: &Room, video: bool) -> Result<Self> {
        Self::join_with(room, video, false).await
    }

    /// Joins as [Call::join_for] does, or with `alongside` as another of our
    /// devices in the call already, which stays in rather than handing it
    /// over to this one.
    pub async fn join_with(room: &Room, video: bool, alongside: bool) -> Result<Self> {
        let client = room.client();
        let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
        let device = client.device_id().ok_or(Error::NotLoggedIn)?.to_string();
        let room_id = room.room_id().to_string();
        info!(%room_id, "joining the call");
        may_join(room, &user).await?;
        crate::voice_status::clear_if_left(room).await;
        let (service_url, own) = call_focus(room, &device)
            .await
            .inspect_err(|e| warn!(%room_id, "no LiveKit service for the call: {e}"))?;
        // The one we're on first, so whoever's left once the others have
        // gone keeps the call there; then our own, as Element Call offers.
        let foci: Vec<String> = std::iter::once(service_url.clone()).chain(own.filter(|own| *own != service_url)).collect();
        info!(%room_id, service_url, "asking for the call's token");
        let (url, jwt) = sfu_token(&client, &service_url, &room_id)
            .await
            .inspect_err(|e| warn!(%room_id, service_url, "no token for the call: {e}"))?;
        info!(%room_id, url, "got the call's token");
        let state_key = state_key(&user, &device);

        // The delayed leave first, so the membership never outlives us.
        let delay_id = match schedule_leave(&client, &room_id, &state_key).await {
            Ok(id) => id,
            Err(e) => {
                warn!("no delayed leave for the call: {e}");
                None
            }
        };
        // Encrypted rooms get encrypted calls, as in Element Call.
        let encrypted = room.latest_encryption_state().await.is_ok_and(|s| s.is_encrypted());
        let keys = encrypted.then(|| {
            KeyProvider::new(KeyProviderOptions {
                ratchet_window_size: 10,
                key_ring_size: 256,
                key_derivation_algorithm: KeyDerivationAlgorithm::HKDF,
                ..Default::default()
            })
        });
        // Listening for the others' keys before our membership tells them
        // we're here: they send theirs as soon as they see it, once, and a
        // key that came while we were still connecting to LiveKit would be
        // lost, leaving us deaf to them.
        // Members asking us for our key again, for the key sharing to answer.
        let (asked_tx, asked_rx) = tokio::sync::mpsc::unbounded_channel();
        let key_handler = keys.clone().map(|keys| receive_keys(&client, &room_id, keys, asked_tx));
        let stop_listening = |handler: &Option<matrix_sdk::event_handler::EventHandlerHandle>| {
            if let Some(handler) = handler {
                client.remove_event_handler(handler.clone());
            }
        };
        let delay_id = delay_id.map(|id| Arc::new(Mutex::new(id)));
        let created_ts = now_ms();
        let expires = if delay_id.is_some() { EXPIRES_WITH_DELAY } else { EXPIRES };
        let content = Raw::new(&membership(&user, &device, &foci, created_ts, expires, video, alongside))?.cast_unchecked();
        // A DM's call rings the others when we start it, as Discord does.
        let ring = room.is_direct().await.unwrap_or(false)
            && room.active_room_call_participants().iter().all(|u| *u == user);
        let sent = room
            .send_state_event_raw(MEMBER_EVENT, &state_key, content)
            .await
            .inspect_err(|e| {
                warn!(%room_id, "couldn't send our call membership: {e}");
                stop_listening(&key_handler);
            })?;
        debug!(%room_id, delayed_leave = delay_id.is_some(), "call membership sent");
        let reactions = Arc::new(crate::call_reactions::Reactions::default());
        reactions.set_own(sent.event_id.to_string(), identity(user.as_str(), &device));
        IN_CALL.lock().unwrap().push(room_id.to_string());
        if ring {
            tokio::spawn(send_ring(room.clone(), sent.event_id.to_string(), video));
        }
        // From here on, a failure takes the membership back: nobody would
        // otherwise, and the others would see us in a call we never reached.
        let joined: Result<Self> = async {

            let mut options = RoomOptions::default();
            options.auto_subscribe = true;
            options.encryption = keys.clone().map(|key_provider| E2eeOptions {
                encryption_type: EncryptionType::Gcm,
                key_provider,
            });
            tls();
            info!(%room_id, url, encrypted, "connecting to LiveKit");
            let (livekit, events) = livekit::Room::connect(&url, &jwt, options)
                .await
                .map_err(|e| Error::Timeline(format!("LiveKit: {e}")))?;
            info!(%room_id, "connected to LiveKit");

            let mut tasks = Vec::new();
            // Everyone interested (the app, the speakers) hears every event.
            let (sender, _) = broadcast::channel(256);
            let watched = crate::call_video::Watched::default();
            let ended_by = Arc::new(Mutex::new(None));
            let lost_since = Arc::new(Mutex::new(None));
            {
                let ended_by = ended_by.clone();
                let lost_since = lost_since.clone();
                let sender = sender.clone();
                let watched = watched.clone();
                let mut events = events;
                let room_id = room_id.clone();
                tasks.push(tokio::spawn(async move {
                    while let Some(event) = events.recv().await {
                        if let RoomEvent::TrackSubscribed { publication, .. } = &event {
                            watched.subscribed(publication);
                        }
                        log_connection(&room_id, &event);
                        if let RoomEvent::Disconnected { reason } = &event {
                            *ended_by.lock().unwrap() = Some(*reason);
                        }
                        if let RoomEvent::ConnectionQualityChanged {
                            quality,
                            participant: livekit::prelude::Participant::Local(_),
                        } = &event
                        {
                            stall_seen(&lost_since, *quality, std::time::Instant::now());
                        }
                        let _ = sender.send(event);
                    }
                }));
            }
            if let Some(id) = delay_id.clone() {
                let client = client.clone();
                let room = room.clone();
                let room_id = room_id.clone();
                let state_key = state_key.clone();
                let (user, device, foci) = (user.clone(), device.clone(), foci.clone());
                let reactions = reactions.clone();
                tasks.push(tokio::spawn(async move {
                    loop {
                        tokio::time::sleep(LEAVE_RESTART).await;
                        // Anything but the leave being gone (the network,
                        // the server busy) is tried again soon, while
                        // there's still time before it goes out.
                        let mut gone = false;
                        for attempt in 0..2 {
                            let current = id.lock().unwrap().clone();
                            match restart_leave(&client, &current).await {
                                Ok(()) => break,
                                Err(e) => {
                                    warn!("couldn't keep the call's delayed leave going: {e}");
                                    if e.to_string().contains("M_NOT_FOUND") {
                                        gone = true;
                                        break;
                                    }
                                    if attempt == 0 {
                                        tokio::time::sleep(Duration::from_secs(1)).await;
                                    }
                                }
                            }
                        }
                        if !gone {
                            continue;
                        }
                        // Gone: we were away longer than the delay (a
                        // network drop, a suspend), so the leave went out
                        // while LiveKit kept us connected. The others now
                        // see us gone and stop sharing their keys with us
                        // and ours with them: in again, as we were.
                        match schedule_leave(&client, &room_id, &state_key).await {
                            Ok(Some(new)) => *id.lock().unwrap() = new,
                            Ok(None) => {}
                            Err(e) => {
                                warn!("no delayed leave for the call: {e}");
                                continue;
                            }
                        }
                        let content = membership(&user, &device, &foci, created_ts, EXPIRES_WITH_DELAY, video, alongside);
                        let sent = match Raw::new(&content) {
                            Ok(raw) => room.send_state_event_raw(MEMBER_EVENT, &state_key, raw.cast_unchecked()).await,
                            Err(e) => Err(e.into()),
                        };
                        match sent {
                            Ok(sent) => {
                                info!(%room_id, "back in the call's members after our leave went out");
                                let raised = reactions.hand_raised();
                                reactions.set_own(sent.event_id.to_string(), identity(user.as_str(), &device));
                                if raised
                                    && let Err(e) = crate::call_reactions::set_hand(&room, &reactions, true).await
                                {
                                    warn!("couldn't keep our hand raised: {e}");
                                }
                            }
                            Err(e) => warn!(%room_id, "couldn't send our call membership again: {e}"),
                        }
                    }
                }));
            }
            // Without a delayed leave, a short expiry renewed while we're here
            // stands in for one. Renewing stretches `expires` from the same
            // `created_ts`, which also keeps the event from being identical to
            // the last (Synapse drops those).
            if delay_id.is_none() {
                let room = room.clone();
                let state_key = state_key.clone();
                let (user, device, foci) = (user.clone(), device.clone(), foci.clone());
                let reactions = reactions.clone();
                tasks.push(tokio::spawn(async move {
                    loop {
                        tokio::time::sleep(RENEW).await;
                        let expires = Duration::from_millis(now_ms().saturating_sub(created_ts)) + EXPIRES;
                        let content = membership(&user, &device, &foci, created_ts, expires, video, alongside);
                        let sent = match Raw::new(&content) {
                            Ok(raw) => room.send_state_event_raw(MEMBER_EVENT, &state_key, raw.cast_unchecked()).await,
                            Err(e) => Err(e.into()),
                        };
                        match sent {
                            // A hand is on the membership it was raised on:
                            // raised again on the new one.
                            Ok(sent) => {
                                let raised = reactions.hand_raised();
                                reactions.set_own(sent.event_id.to_string(), identity(user.as_str(), &device));
                                if raised
                                    && let Err(e) = crate::call_reactions::set_hand(&room, &reactions, true).await
                                {
                                    warn!("couldn't keep our hand raised: {e}");
                                }
                            }
                            Err(e) => warn!("couldn't renew the call membership: {e}"),
                        }
                    }
                }));
            }
            let key_index = Arc::new(AtomicI32::new(0));
            if let Some(keys) = keys.clone() {
                let own = new_key()?;
                keys.set_key(&ParticipantIdentity(identity(user.as_str(), &device)), 0, own.clone());
                let sharing = KeySharing {
                    room: room.clone(),
                    keys,
                    e2ee: livekit.e2ee_manager().clone(),
                    own_device: device.clone(),
                    key: (0, own),
                    in_use: key_index.clone(),
                    asked: asked_rx,
                };
                tasks.push(tokio::spawn(sharing.run()));
                tasks.push(tokio::spawn(ask_for_missing_keys(room.clone(), device.clone(), sender.subscribe())));
            }
            let moved = Arc::new(AtomicBool::new(false));
            let moved_handler = {
                let (moved, me, own) = (moved.clone(), user.to_string(), device.clone());
                room.add_event_handler(move |event: Raw<matrix_sdk::ruma::events::AnySyncStateEvent>| {
                    let moved = moved.clone();
                    let (me, own) = (me.clone(), own.clone());
                    async move {
                        if event.get_field::<String>("type").ok().flatten().as_deref() != Some(MEMBER_EVENT) {
                            return;
                        }
                        let Ok(json) = event.deserialize_as::<Value>() else { return };
                        if moved_to_another_device(&json, &me, &own, created_ts, now_ms()) {
                            info!("the call moved to another of our devices");
                            moved.store(true, Ordering::SeqCst);
                        }
                    }
                })
            };
            let boards_heard = Arc::new(AtomicBool::new(false));
            let (reaction_handlers, following) = crate::call_reactions::follow(
                room,
                reactions.clone(),
                boards_heard.clone(),
                identity(user.as_str(), &device),
            );
            tasks.push(following);
            let stage = Arc::new(std::sync::Mutex::new(None));
            let stage_channel = Arc::new(AtomicBool::new(crate::stage::is_stage(room).await));
            tasks.push(tokio::spawn(crate::stage::follow(
                room.clone(),
                sender.subscribe(),
                stage.clone(),
                stage_channel.clone(),
            )));
            Ok(Self {
                room: room.clone(),
                livekit,
                events: sender,
                keys,
                key_index,
                state_key: state_key.clone(),
                delay_id,
                tasks,
                key_handler: key_handler.clone(),
                watched,
                camera: Default::default(),
                screen: Default::default(),
                screen_sound: Default::default(),
                ended_by,
                lost_since,
                moved,
                moved_handler: Some(moved_handler),
                reactions,
                boards_heard,
                reaction_handlers,
                stage,
                stage_channel,
            })
        }
        .await;
        if let Err(e) = &joined {
            warn!(%room_id, "couldn't join the call: {e}");
            stop_listening(&key_handler);
            left(room_id.as_str());
            if let Ok(empty) = Raw::new(&json!({})).map(Raw::cast_unchecked)
                && let Err(e) = room.send_state_event_raw(MEMBER_EVENT, &state_key, empty).await
            {
                debug!("couldn't take back the membership of a call we didn't reach: {e}");
            }
        }
        joined
    }

    /// The LiveKit room: participants, tracks, publishing.
    pub fn livekit(&self) -> &livekit::Room {
        &self.livekit
    }

    /// The Matrix room the call is in.
    pub fn room(&self) -> &Room {
        &self.room
    }

    /// The room the call is in.
    pub fn room_id(&self) -> String {
        self.room.room_id().to_string()
    }

    /// Whether we're connected to the call's media.
    pub fn connection(&self) -> Connection {
        match self.livekit.connection_state() {
            livekit::ConnectionState::Connected => Connection::Connected,
            livekit::ConnectionState::Reconnecting => Connection::Reconnecting,
            livekit::ConnectionState::Disconnected => Connection::Disconnected,
        }
    }

    /// Whether our connection has been lost for [STALLED_FOR], never back to
    /// good since, as `now`: open, but nothing going either way.
    pub fn stalled(&self) -> bool {
        stalled_at(&self.lost_since, std::time::Instant::now())
    }

    /// Whether the connection ended by accident, as by the network or the
    /// call's server going away, so joining again makes sense; not when
    /// we're taken out of the call, or it's closed.
    pub fn lost(&self) -> bool {
        use livekit::DisconnectReason as Reason;
        self.connection() == Connection::Disconnected
            && !matches!(
                *self.ended_by.lock().unwrap(),
                Some(
                    Reason::ClientInitiated
                        | Reason::DuplicateIdentity
                        | Reason::ParticipantRemoved
                        | Reason::RoomDeleted
                        | Reason::RoomClosed
                        | Reason::UserRejected
                )
            )
    }

    /// Whether another of our devices joined the call since we did, as
    /// when the phone answers what the desktop is in: this one should
    /// leave, quietly, as the others still have us.
    pub fn moved(&self) -> bool {
        self.moved.load(Ordering::SeqCst)
    }

    /// Whether the call's media is end-to-end encrypted, as in an encrypted
    /// room.
    pub fn encrypts(&self) -> bool {
        self.keys.is_some()
    }

    /// Everyone else connected, by participant.
    pub fn participants(&self) -> Vec<Participant> {
        use livekit::prelude::TrackKind;
        let mut all: Vec<Participant> = self
            .livekit
            .remote_participants()
            .values()
            .filter(|p| !is_listener(&p.identity().0) && !is_stream(&p.identity().0))
            .map(|p| Participant {
                identity: p.identity().0,
                speaking: p.is_speaking(),
                // No microphone at all counts as muted.
                muted: p
                    .track_publications()
                    .values()
                    .find(|t| t.kind() == TrackKind::Audio)
                    .is_none_or(|t| t.is_muted()),
                name: crate::call_links::is_guest(&p.identity().0).then(|| p.name()).filter(|n| !n.is_empty()),
            })
            .collect();
        all.sort_by(|a, b| a.identity.cmp(&b.identity));
        all
    }

    /// Hands raised, the first first.
    pub fn hands(&self) -> Vec<crate::call_reactions::Hand> {
        self.reactions.hands()
    }

    /// The reactions showing now.
    pub fn reactions(&self) -> Vec<crate::call_reactions::Reaction> {
        self.reactions.shown()
    }

    pub(crate) fn stage_now(&self) -> &std::sync::Mutex<Option<crate::stage::Stage>> {
        &self.stage
    }

    /// Our microphone's held off: the call's channel is a stage and we're
    /// in its audience, or not yet known to be on stage.
    pub fn held(&self) -> bool {
        if !self.stage_channel.load(Ordering::SeqCst) {
            return false;
        }
        let me = self.room.client().user_id().map(|u| u.to_string()).unwrap_or_default();
        self.stage.lock().unwrap().as_ref().is_none_or(|s| !s.may_speak(&me))
    }

    /// Whether our hand's up.
    pub fn hand_raised(&self) -> bool {
        self.reactions.hand_raised()
    }

    /// Whether everyone else in the call plays soundboards sent on a track
    /// of their own, so ours goes that way.
    pub fn boards_heard(&self) -> bool {
        self.boards_heard.load(Ordering::SeqCst)
    }

    /// Raises our hand, or lowers it, as Element Call does.
    pub async fn set_hand(&self, raised: bool) -> Result<()> {
        crate::call_reactions::set_hand(&self.room, &self.reactions, raised).await
    }

    /// Sends a reaction, as Element Call does; false while our last one
    /// still shows.
    pub async fn react(&self, emoji: &str, name: &str) -> Result<bool> {
        crate::call_reactions::react(&self.room, &self.reactions, emoji, name).await
    }

    /// What happens in the call from now on.
    pub fn events(&self) -> broadcast::Receiver<RoomEvent> {
        self.events.subscribe()
    }

    /// Starts sound: the microphone (`input`, or the default) through
    /// [`crate::audio::InputProcessor`] into the call, and everyone else
    /// through the [`crate::audio::Mixer`] out of `output`.
    #[cfg(voice)]
    pub async fn start_audio(
        &self,
        input: Option<&str>,
        output: Option<&str>,
        settings: crate::audio::InputSettings,
    ) -> Result<CallAudio> {
        CallAudio::start(self, input, output, settings).await
    }

    /// Whether media is end-to-end encrypted.
    pub fn encrypted(&self) -> bool {
        self.keys.is_some()
    }

    /// The index of the key our media is encrypted with: a new one each
    /// time someone leaves.
    pub fn key_index(&self) -> i32 {
        self.key_index.load(Ordering::SeqCst)
    }

    /// Leaves: takes our membership back and hangs up.
    pub async fn leave(self) -> Result<()> {
        for task in &self.tasks {
            task.abort();
        }
        left(self.room.room_id().as_str());
        let client = self.room.client();
        if let Some(handle) = self.key_handler {
            client.remove_event_handler(handle);
        }
        if let Some(handle) = self.moved_handler {
            client.remove_event_handler(handle);
        }
        for handle in self.reaction_handlers {
            client.remove_event_handler(handle);
        }
        let _ = self.livekit.close().await;
        self.room
            .send_state_event_raw(MEMBER_EVENT, &self.state_key, Raw::new(&json!({}))?.cast_unchecked())
            .await?;
        if let Some(id) = &self.delay_id {
            let id = id.lock().unwrap().clone();
            let path = [
                "_matrix",
                "client",
                "unstable",
                "org.matrix.msc4140",
                "delayed_events",
                id.as_str(),
            ];
            let _ = delayed(&client, "POST", &path, None, json!({ "action": "cancel" })).await;
        }
        Ok(())
    }
}

/// A new random media key.
fn new_key() -> Result<Vec<u8>> {
    let mut key = [0u8; 32];
    getrandom::fill(&mut key).map_err(|e| Error::Timeline(e.to_string()))?;
    Ok(key.to_vec())
}

/// Our side of a call's keys: ours goes to every member's device as they
/// join, and a new one is made whenever someone leaves.
struct KeySharing {
    room: Room,
    keys: KeyProvider,
    e2ee: livekit::e2ee::manager::E2eeManager,
    own_device: String,
    /// The newest key and its index, which every member gets.
    key: (i32, Vec<u8>),
    /// The index our media is encrypted with, which lags a new key by
    /// [`USE_KEY_DELAY`].
    in_use: Arc<AtomicI32>,
    /// Members' devices that asked for our key again.
    asked: tokio::sync::mpsc::UnboundedReceiver<(String, String)>,
}

impl KeySharing {
    async fn run(mut self) {
        let client = self.room.client();
        let Some(me) = client.user_id().map(ToOwned::to_owned) else {
            return;
        };
        let ours = ParticipantIdentity(identity(me.as_str(), &self.own_device));
        // Which key index each member's device has had from us, since it
        // joined: one that leaves and comes back (a new `created_ts`) is a
        // new member, who needs our key again even if we never saw it go.
        let mut shared: HashMap<CallMember, i32> = HashMap::new();
        let mut before: HashSet<CallMember> = HashSet::new();
        let mut switch_at: Option<tokio::time::Instant> = None;
        loop {
            let now: HashSet<CallMember> = call_members(&self.room)
                .await
                .into_iter()
                .filter(|m| !(m.user == me && m.device.as_str() == self.own_device))
                .collect();
            // Someone left (or left and came back): they had our key, so
            // the rest get a new one.
            if before.iter().any(|m| !now.contains(m)) {
                match new_key() {
                    Ok(key) => {
                        let index = (self.key.0 + 1) % KEY_RING;
                        self.keys.set_key(&ours, index, key.clone());
                        self.key = (index, key);
                        switch_at = Some(tokio::time::Instant::now() + USE_KEY_DELAY);
                        debug!(index, "someone left the call: a new key");
                    }
                    Err(e) => warn!("couldn't make a new call key: {e}"),
                }
            }
            shared.retain(|member, _| now.contains(member));
            // Asked again: sent again below, if they're in the call.
            while let Ok((user, device)) = self.asked.try_recv() {
                debug!(%user, %device, "asked for our call key again");
                shared.retain(|m, _| !(m.user.as_str() == user && m.device.as_str() == device));
            }
            for member in &now {
                if shared.get(member) == Some(&self.key.0) {
                    continue;
                }
                if self.send(&me, &member.user, &member.device).await {
                    debug!(user = %member.user, device = %member.device, index = self.key.0, "sent our call key");
                    shared.insert(member.clone(), self.key.0);
                }
            }
            before = now;
            if switch_at.is_some_and(|at| tokio::time::Instant::now() >= at) {
                self.in_use.store(self.key.0, Ordering::SeqCst);
                switch_at = None;
            }
            // Every track of ours, including ones published since (a new
            // microphone), encrypts with the key in use.
            let in_use = self.in_use.load(Ordering::SeqCst);
            for ((who, _), cryptor) in self.e2ee.frame_cryptors() {
                if who == ours && cryptor.key_index() != in_use {
                    cryptor.set_key_index(in_use);
                }
            }
            tokio::time::sleep(KEY_SHARING).await;
        }
    }

    /// Sends our newest key to `user`'s `device`; whether it went.
    async fn send(&self, me: &UserId, user: &OwnedUserId, device: &OwnedDeviceId) -> bool {
        use matrix_sdk_base::crypto::CollectStrategy;
        let client = self.room.client();
        let (index, key) = &self.key;
        let key = Base64::<matrix_sdk::ruma::serde::base64::Standard>::new(key.clone()).encode();
        let member = identity(me.as_str(), &self.own_device);
        let content = json!({
            "room_id": self.room.room_id(),
            "member_id": member,
            "media_key": { "index": index, "key": key },
            "keys": { "index": index, "key": key },
            "member": { "claimed_device_id": self.own_device, "id": member },
        });
        let Ok(content) = Raw::new(&content) else { return false };
        // Asking for the user's devices tracks them if we didn't yet.
        let target = match client.encryption().get_user_devices(user).await {
            Ok(devices) => devices.get(device),
            Err(e) => {
                debug!(%user, "no devices for the call key yet: {e}");
                None
            }
        };
        let Some(target) = target else { return false };
        match client
            .encryption()
            .encrypt_and_send_raw_to_device(vec![&target], KEYS_EVENT, content.cast_unchecked(), CollectStrategy::AllDevices)
            .await
        {
            Ok(_) => true,
            Err(e) => {
                debug!(%user, "couldn't send the call key yet: {e}");
                false
            }
        }
    }
}

/// Whose media we have no key for, and when to ask them for it: after
/// [`KEY_REQUEST_AFTER`], then every [`KEY_REQUEST_AGAIN`], [`KEY_REQUESTS`]
/// times at most. Participants by LiveKit identity.
#[derive(Debug, Default)]
struct MissingKeys {
    /// When each is next asked, and how many times they have been.
    waiting: HashMap<String, (tokio::time::Instant, u32)>,
}

impl MissingKeys {
    /// `who`'s media is now in `state`.
    fn update(&mut self, who: &str, state: livekit::webrtc::native::frame_cryptor::EncryptionState, now: tokio::time::Instant) {
        use livekit::webrtc::native::frame_cryptor::EncryptionState as S;
        match state {
            S::MissingKey | S::DecryptionFailed => {
                self.waiting.entry(who.to_owned()).or_insert((now + KEY_REQUEST_AFTER, 0));
            }
            S::Ok | S::KeyRatcheted => {
                self.waiting.remove(who);
            }
            _ => {}
        }
    }

    fn gone(&mut self, who: &str) {
        self.waiting.remove(who);
    }

    /// Who to ask now.
    fn due(&mut self, now: tokio::time::Instant) -> Vec<String> {
        let mut due = Vec::new();
        self.waiting.retain(|who, (at, asked)| {
            if *at <= now {
                due.push(who.clone());
                *asked += 1;
                *at = now + KEY_REQUEST_AGAIN;
            }
            *asked < KEY_REQUESTS
        });
        due.sort();
        due
    }
}

/// Asks members whose media we can't decrypt for their key again: theirs
/// went astray, or a new one of theirs did.
async fn ask_for_missing_keys(room: Room, own_device: String, mut events: broadcast::Receiver<RoomEvent>) {
    let mut missing = MissingKeys::default();
    let mut tick = tokio::time::interval(Duration::from_secs(1));
    loop {
        tokio::select! {
            event = events.recv() => match event {
                Ok(RoomEvent::E2eeStateChanged { participant, state }) => {
                    if let livekit::prelude::Participant::Remote(p) = participant {
                        missing.update(&p.identity().0, state, tokio::time::Instant::now());
                    }
                }
                Ok(RoomEvent::ParticipantDisconnected(p)) => missing.gone(&p.identity().0),
                Ok(_) | Err(broadcast::error::RecvError::Lagged(_)) => {}
                Err(broadcast::error::RecvError::Closed) => return,
            },
            _ = tick.tick() => {
                for who in missing.due(tokio::time::Instant::now()) {
                    ask_for_key(&room, &own_device, &who).await;
                }
            }
        }
    }
}

/// Asks the member behind LiveKit participant `who` for their key.
async fn ask_for_key(room: &Room, own_device: &str, who: &str) {
    use matrix_sdk_base::crypto::CollectStrategy;
    let client = room.client();
    let (Some(me), Some((user, device))) = (client.user_id(), who.rsplit_once(':')) else { return };
    let Ok(user) = UserId::parse(user) else { return };
    let member = identity(me.as_str(), own_device);
    let content = json!({
        "room_id": room.room_id(),
        "member": { "claimed_device_id": own_device, "id": member },
    });
    let Ok(content) = Raw::new(&content) else { return };
    let target = match client.encryption().get_user_devices(&user).await {
        Ok(devices) => devices.get(device.into()),
        Err(e) => {
            debug!(%user, "no devices to ask for a call key: {e}");
            None
        }
    };
    let Some(target) = target else { return };
    match client
        .encryption()
        .encrypt_and_send_raw_to_device(vec![&target], KEY_REQUEST_EVENT, content.cast_unchecked(), CollectStrategy::AllDevices)
        .await
    {
        Ok(_) => info!(%user, device, "asked for their call key again"),
        Err(e) => debug!(%user, "couldn't ask for a call key: {e}"),
    }
}

/// Hands the keys other members send us to LiveKit, under their participants.
fn receive_keys(
    client: &Client,
    room_id: &str,
    keys: KeyProvider,
    asked: tokio::sync::mpsc::UnboundedSender<(String, String)>,
) -> matrix_sdk::event_handler::EventHandlerHandle {
    let room_id = room_id.to_owned();
    client.add_event_handler(move |event: Raw<matrix_sdk::ruma::events::AnyToDeviceEvent>| {
        let keys = keys.clone();
        let room_id = room_id.clone();
        let asked = asked.clone();
        async move {
            let Ok(json) = event.deserialize_as::<Value>() else {
                return;
            };
            if json["content"]["room_id"] != room_id.as_str() {
                return;
            }
            if json["type"] == KEY_REQUEST_EVENT {
                if let (Some(sender), Some(device)) =
                    (json["sender"].as_str(), json["content"]["member"]["claimed_device_id"].as_str())
                {
                    let _ = asked.send((sender.to_owned(), device.to_owned()));
                }
                return;
            }
            if json["type"] != KEYS_EVENT {
                return;
            }
            let content = &json["content"];
            let media = if content["media_key"].is_object() {
                &content["media_key"]
            } else {
                &content["keys"]
            };
            let (Some(sender), Some(device), Some(key), Some(index)) = (
                json["sender"].as_str(),
                content["member"]["claimed_device_id"].as_str(),
                media["key"]
                    .as_str()
                    .and_then(|k| Base64::<matrix_sdk::ruma::serde::base64::Standard>::parse(k).ok()),
                media["index"].as_i64(),
            ) else {
                return;
            };
            let participant = ParticipantIdentity(identity(sender, device));
            keys.set_key(&participant, index as i32, key.into_inner());
            debug!(%sender, device, index, "got a call key");
        }
    })
}

/// Hands LiveKit's WebRTC the JVM and the app's context, which it needs
/// before its first call (its codecs are Java classes). From the app's
/// start-up, on a Java thread.
///
/// # Safety
/// `vm` is this process's `JavaVM*`, and `context` a live reference to the
/// application for the length of the call.
#[cfg(target_os = "android")]
pub unsafe fn init_android(vm: *mut std::ffi::c_void, context: *mut std::ffi::c_void) {
    // SAFETY: as the caller promises.
    let Ok(vm) = (unsafe { jni::JavaVM::from_raw(vm.cast()) }) else { return };
    let context = unsafe { jni::objects::JObject::from_raw(context.cast()) };
    if !livekit::webrtc::android::initialize_android_context(&vm, &context) {
        warn!("WebRTC didn't take the app's context");
    }
}

/// Sound in a call: the microphone going out and everyone coming in.
#[cfg(voice)]
pub struct CallAudio {
    /// Who's heard how loud; deafening.
    pub mixer: Arc<Mutex<crate::audio::Mixer>>,
    /// How the microphone is treated: mute, sensitivity, noise suppression.
    pub input: Arc<Mutex<crate::audio::InputSettings>>,
    /// The microphone's latest level, for the meter.
    pub level: tokio::sync::watch::Receiver<crate::audio::Level>,
    /// Soundboard clips still to send, mixed in after the microphone's
    /// filters so noise suppression leaves them be.
    board: Arc<Mutex<std::collections::VecDeque<i16>>>,
    /// Clips still to send on the soundboard's own track, when everyone
    /// else plays it ([`Call::boards_heard`]); none when it couldn't be sent.
    board_track: Option<Arc<Mutex<std::collections::VecDeque<i16>>>>,
    boards_heard: Arc<AtomicBool>,
    /// Why there's no microphone, such as Android's permission refused:
    /// the others are still heard.
    pub microphone_error: Option<String>,
    /// Ours in the call; none without a microphone.
    track: Option<livekit::prelude::LocalAudioTrack>,
    _microphone: Option<crate::audio_devices::Running>,
    _speakers: crate::audio_devices::Running,
    tasks: Vec<JoinHandle<()>>,
}

#[cfg(voice)]
impl Drop for CallAudio {
    fn drop(&mut self) {
        for task in &self.tasks {
            task.abort();
        }
    }
}

#[cfg(voice)]
impl CallAudio {
    /// Plays a soundboard clip, `samples` of mono sound at `rate`, to
    /// everyone in the call and to us. False when it can't be: muted, or
    /// without a microphone to send it through.
    ///
    /// `through_mute` plays it muted too (an entrance sound), on the
    /// soundboard's own track: never by opening the microphone, so muted
    /// with someone on Element Call in the call, it isn't played.
    pub fn play_clip(&self, samples: &[i16], rate: u32, through_mute: bool) -> bool {
        if self.track.is_none() {
            return false;
        }
        let muted = self.input.lock().unwrap().muted;
        let own = self.board_track.as_ref().filter(|_| self.boards_heard.load(Ordering::SeqCst));
        if muted && !(through_mute && own.is_some()) {
            return false;
        }
        let samples = crate::audio::resample(samples, rate);
        match own {
            Some(own) => crate::audio::overlay(&mut own.lock().unwrap(), &samples),
            None => crate::audio::overlay(&mut self.board.lock().unwrap(), &samples),
        }
        self.mixer.lock().unwrap().clip(&samples);
        true
    }

    /// Stops the clips playing, for everyone.
    pub fn stop_clips(&self) {
        self.board.lock().unwrap().clear();
        if let Some(own) = &self.board_track {
            own.lock().unwrap().clear();
        }
        self.mixer.lock().unwrap().stop_clips();
    }

    /// Mutes the microphone: silence goes out, and the others see it muted.
    pub fn set_muted(&self, muted: bool) {
        self.input.lock().unwrap().muted = muted;
        let Some(track) = &self.track else { return };
        if muted {
            track.mute();
        } else {
            track.unmute();
        }
    }

    /// Stops sound, taking the microphone out of the call.
    pub async fn stop(&self, call: &Call) {
        let Some(track) = &self.track else { return };
        let sid = track.sid();
        if let Err(e) = call.livekit.local_participant().unpublish_track(&sid).await {
            debug!("couldn't take the microphone out of the call: {e}");
        }
    }

    async fn start(
        call: &Call,
        input: Option<&str>,
        output: Option<&str>,
        settings: crate::audio::InputSettings,
    ) -> Result<Self> {
        use futures_util::StreamExt;
        use livekit::options::TrackPublishOptions;
        use livekit::prelude::{LocalAudioTrack, LocalTrack, RemoteTrack, TrackSource};
        use livekit::webrtc::audio_frame::AudioFrame;
        use livekit::webrtc::audio_source::native::NativeAudioSource;
        use livekit::webrtc::audio_source::{AudioSourceOptions, RtcAudioSource};
        use livekit::webrtc::audio_stream::native::NativeAudioStream;

        use crate::audio::{FRAME, InputProcessor, Level, Mixer, RATE, Webrtc};

        let mut mixer = Mixer::default();
        mixer.screens = call.watched.screens.clone();
        mixer.recorders = call.watched.clips.clone();
        let mixer = Arc::new(Mutex::new(mixer));
        // Hears the speakers to take them back out of the microphone.
        let webrtc = Arc::new(Mutex::new(Webrtc::default()));
        let input_settings = Arc::new(Mutex::new(settings));
        let (level_tx, level) = tokio::sync::watch::channel(Level {
            dbfs: -100.0,
            speaking: false,
        });
        let mut tasks = Vec::new();

        // Out: the microphone first, so a call goes on without it. Music
        // mode sends it in stereo, as it is.
        let stereo = settings.music;
        let channels: u32 = if stereo { 2 } else { 1 };
        let (frames_tx, mut frames_rx) = tokio::sync::mpsc::unbounded_channel::<Vec<i16>>();
        let board = Arc::new(Mutex::new(std::collections::VecDeque::new()));
        let sending = board.clone();
        // The soundboard's own track, fed on the microphone's clock.
        let board_out = Arc::new(Mutex::new(std::collections::VecDeque::<i16>::new()));
        let (board_tx, mut board_rx) = tokio::sync::mpsc::unbounded_channel::<Vec<i16>>();
        let board_sending = board_out.clone();
        let processing = input_settings.clone();
        let mut processor = InputProcessor::new(settings);
        let cleaning = webrtc.clone();
        // Clips go out over what the filters left, in both ears, and stop at a mute.
        // On their own track they stop as the mute starts rather than all through
        // it, so an entrance sound still goes out as someone joins muted.
        let was_muted = Arc::new(AtomicBool::new(false));
        let add_clips = move |frame: &mut [f32], muted: bool, channels: usize| {
            {
                let mut own = board_sending.lock().unwrap();
                if muted && !was_muted.swap(true, Ordering::SeqCst) {
                    own.clear();
                } else if !muted {
                    was_muted.store(false, Ordering::SeqCst);
                }
                if !own.is_empty() {
                    let take = own.len().min(FRAME);
                    let mut out: Vec<i16> = own.drain(..take).collect();
                    out.resize(FRAME, 0);
                    let _ = board_tx.send(out);
                }
            }
            let mut clips = sending.lock().unwrap();
            if muted {
                clips.clear();
            }
            let take = clips.len().min(FRAME);
            for (pair, c) in frame.chunks_mut(channels).zip(clips.drain(..take)) {
                for f in pair {
                    *f = (*f + f32::from(c)).clamp(-32768.0, 32767.0);
                }
            }
        };
        let recorded = if stereo {
            let processing = processing.clone();
            let level_tx = level_tx.clone();
            let frames_tx = frames_tx.clone();
            let mut processor = InputProcessor::new(settings);
            let add_clips = add_clips.clone();
            crate::audio_devices::record_stereo(input, move |raw| {
                processor.settings = *processing.lock().unwrap();
                let mut frame: [f32; crate::audio::STEREO] = std::array::from_fn(|i| f32::from(raw[i]));
                let _ = level_tx.send(processor.process_stereo(&mut frame));
                add_clips(&mut frame, processor.settings.muted, 2);
                let _ = frames_tx.send(frame.iter().map(|&s| s as i16).collect());
            })
        } else {
            crate::audio_devices::record(input, move |raw| {
                processor.settings = *processing.lock().unwrap();
                let mut raw = *raw;
                cleaning.lock().unwrap().capture(&mut raw, &processor.settings);
                let mut frame: [f32; FRAME] = std::array::from_fn(|i| f32::from(raw[i]));
                let level = processor.process(&mut frame);
                let _ = level_tx.send(level);
                add_clips(&mut frame, processor.settings.muted, 1);
                let _ = frames_tx.send(frame.iter().map(|&s| s as i16).collect());
            })
        };
        let (microphone, microphone_error) = match recorded {
            Ok(microphone) => {
                info!(?input, "microphone open");
                (Some(microphone), None)
            }
            Err(e) => {
                warn!(?input, "couldn't open the microphone: {e}");
                (None, Some(e.to_string()))
            }
        };
        // Our own processing, so WebRTC's is off.
        let track = if microphone.is_some() {
            let source = NativeAudioSource::new(
                AudioSourceOptions {
                    echo_cancellation: false,
                    noise_suppression: false,
                    auto_gain_control: false,
                },
                RATE,
                channels,
                0,
            );
            let track = LocalAudioTrack::create_audio_track("microphone", RtcAudioSource::Native(source.clone()));
            if settings.muted {
                track.mute();
            }
            // At the channel's quality, under its server's ceiling; with
            // redundant packets, so loss doesn't break the voice up.
            // Music mode at its own, without pauses for silence, which
            // would cut the quiet notes.
            let quality = if settings.music {
                crate::call_quality::for_music(&call.room).await
            } else {
                crate::call_quality::for_call(&call.room).await
            };
            let options = TrackPublishOptions {
                source: TrackSource::Microphone,
                dtx: !settings.music,
                stereo,
                red: true,
                audio_encoding: quality
                    .voice_bps()
                    .map(|max_bitrate| livekit::options::AudioEncoding { max_bitrate }),
                ..Default::default()
            };
            call.livekit
                .local_participant()
                .publish_track(LocalTrack::Audio(track.clone()), options)
                .await
                .map_err(|e| Error::Media(format!("can't send the microphone: {e}")))?;
            tasks.push(tokio::spawn(async move {
                while let Some(samples) = frames_rx.recv().await {
                    let frame = AudioFrame {
                        data: samples.into(),
                        sample_rate: RATE,
                        num_channels: channels,
                        samples_per_channel: FRAME as u32,
                    };
                    if source.capture_frame(&frame).await.is_err() {
                        break;
                    }
                }
            }));
            Some(track)
        } else {
            None
        };

        // The soundboard's own track, beside the microphone.
        let board_track = if track.is_some() {
            let source = NativeAudioSource::new(
                AudioSourceOptions {
                    echo_cancellation: false,
                    noise_suppression: false,
                    auto_gain_control: false,
                },
                RATE,
                1,
                0,
            );
            let own =
                LocalAudioTrack::create_audio_track(crate::audio::BOARD_TRACK, RtcAudioSource::Native(source.clone()));
            let options = TrackPublishOptions {
                source: TrackSource::Unknown,
                dtx: true,
                ..Default::default()
            };
            match call.livekit.local_participant().publish_track(LocalTrack::Audio(own), options).await {
                Ok(_) => {
                    tasks.push(tokio::spawn(async move {
                        while let Some(samples) = board_rx.recv().await {
                            let frame = AudioFrame {
                                data: samples.into(),
                                sample_rate: RATE,
                                num_channels: 1,
                                samples_per_channel: FRAME as u32,
                            };
                            if source.capture_frame(&frame).await.is_err() {
                                break;
                            }
                        }
                    }));
                    Some(board_out)
                }
                Err(e) => {
                    warn!("couldn't send the soundboard's own track; clips go with the microphone: {e}");
                    None
                }
            }
        } else {
            None
        };

        // In: every audio track into the mixer, under its participant; a
        // screen's sound apart from their voice, and a soundboard on its
        // own track, under the same person.
        let mut events = call.events();
        let incoming = mixer.clone();
        let listen = |track: livekit::prelude::RemoteAudioTrack, who: String, mixer: Arc<Mutex<Mixer>>| {
            tokio::spawn(async move {
                // A screen's sound in stereo, as it's sent; a voice in mono.
                let channels = if crate::audio::screen_of(&who).is_some() { 2 } else { 1 };
                let mut stream = NativeAudioStream::new(track.rtc_track(), RATE as i32, channels);
                while let Some(frame) = stream.next().await {
                    mixer.lock().unwrap().push(&who, &frame.data);
                }
                mixer.lock().unwrap().drain(&who);
            })
        };
        // Tracks that arrived before we started listening.
        let mut present = Present::default();
        for participant in call.livekit.remote_participants().values() {
            present.connected(&participant.identity().0);
            for publication in participant.track_publications().values() {
                if let Some(RemoteTrack::Audio(track)) = publication.track() {
                    let identity = participant.identity().0;
                    let who = queue_of(&identity, source_of(&identity, publication.source()), &publication.name());
                    tasks.push(listen(track, who, mixer.clone()));
                }
            }
        }
        tasks.push(tokio::spawn(async move {
            let mut listening: Vec<JoinHandle<()>> = Vec::new();
            loop {
                match events.recv().await {
                    Ok(RoomEvent::TrackSubscribed {
                        track: RemoteTrack::Audio(track),
                        publication,
                        participant,
                    }) => {
                        let identity = participant.identity().0;
                        let who = queue_of(&identity, source_of(&identity, publication.source()), &publication.name());
                        listening.push(listen(track, who, incoming.clone()));
                    }
                    Ok(RoomEvent::ParticipantConnected(p)) => {
                        if let Some(cue) = present.connected(&p.identity().0) {
                            incoming.lock().unwrap().cue(cue);
                        }
                    }
                    Ok(RoomEvent::ParticipantDisconnected(p)) => {
                        if let Some(cue) = present.disconnected(&p.identity().0) {
                            incoming.lock().unwrap().cue(cue);
                        }
                    }
                    Ok(_) | Err(broadcast::error::RecvError::Lagged(_)) => {}
                    Err(broadcast::error::RecvError::Closed) => break,
                }
            }
            for task in listening {
                task.abort();
            }
        }));
        let playing = mixer.clone();
        let speakers = crate::audio_devices::play(output, move || {
            let frame = playing.lock().unwrap().mix();
            webrtc.lock().unwrap().render(&crate::audio::to_mono(&frame));
            frame
        })
        .inspect_err(|e| warn!(?output, "couldn't open the speakers: {e}"))?;
        info!(?output, "speakers open");
        Ok(Self {
            mixer,
            input: input_settings,
            level,
            board,
            board_track,
            boards_heard: call.boards_heard.clone(),
            microphone_error,
            track,
            _microphone: microphone,
            _speakers: speakers,
            tasks,
        })
    }
}

/// Trying the microphone outside a call: the meter, and optionally hearing
/// yourself through `output` as the others would.
#[cfg(voice)]
pub struct MicTest {
    /// Changed as the settings are, to hear the difference.
    pub input: Arc<Mutex<crate::audio::InputSettings>>,
    pub level: watch::Receiver<crate::audio::Level>,
    _microphone: crate::audio_devices::Running,
    _speakers: Option<crate::audio_devices::Running>,
}

#[cfg(voice)]
impl MicTest {
    /// Starts listening to `input`; with `loopback`, plays it back out of
    /// `output`.
    pub fn start(
        input: Option<&str>,
        output: Option<&str>,
        loopback: bool,
        settings: crate::audio::InputSettings,
    ) -> Result<Self> {
        use crate::audio::{FRAME, InputProcessor, Level, Mixer, Webrtc};
        let shared = Arc::new(Mutex::new(settings));
        let (level_tx, level) = watch::channel(Level {
            dbfs: -100.0,
            speaking: false,
        });
        let mixer = Arc::new(Mutex::new(Mixer::default()));
        let processing = shared.clone();
        let heard = mixer.clone();
        let mut processor = InputProcessor::new(settings);
        let mut webrtc = Webrtc::default();
        let microphone = crate::audio_devices::record(input, move |raw| {
            processor.settings = *processing.lock().unwrap();
            // Hearing yourself back would be cancelled as echo.
            let cleaning = crate::audio::InputSettings {
                echo_cancellation: false,
                ..processor.settings
            };
            let mut raw = *raw;
            webrtc.capture(&mut raw, &cleaning);
            let mut frame: [f32; FRAME] = std::array::from_fn(|i| f32::from(raw[i]));
            let level = processor.process(&mut frame);
            let _ = level_tx.send(level);
            if loopback {
                let samples: [i16; FRAME] = std::array::from_fn(|i| frame[i] as i16);
                heard.lock().unwrap().push("me", &samples);
            }
        })?;
        let speakers = if loopback {
            let playing = mixer.clone();
            Some(crate::audio_devices::play(output, move || playing.lock().unwrap().mix())?)
        } else {
            None
        };
        Ok(Self {
            input: shared,
            level,
            _microphone: microphone,
            _speakers: speakers,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_jwt_service_is_found_in_transports_and_well_knowns() {
        // Synapse 1.167's unstable transports, an SFU-only stable one first.
        let transports = json!({ "rtc_transports": [
            { "type": "m.livekit", "url": "wss://sfu.example.com" },
            { "type": "livekit", "livekit_service_url": "https://jwt.example.com/", "url": "wss://sfu.example.com" },
        ]});
        assert_eq!(livekit_service_in(transports.get("rtc_transports")).as_deref(), Some("https://jwt.example.com"));
        let well_known = json!({ "org.matrix.msc4143.rtc_foci": [
            { "type": "nextgen" },
            { "type": "livekit", "livekit_service_url": "https://jwt.example.org" },
        ]});
        assert_eq!(
            livekit_service_in(well_known.get("org.matrix.msc4143.rtc_foci")).as_deref(),
            Some("https://jwt.example.org")
        );
        assert_eq!(livekit_service_in(json!({ "transports": [] }).get("transports")), None);
        assert_eq!(livekit_service_in(None), None);
    }

    #[test]
    fn everyone_joins_the_oldest_members_livekit() {
        let member = |sender: &str, device: &str, joined: u64, url: &str| {
            json!({ "sender": sender, "content": {
                "device_id": device, "created_ts": joined, "expires": 900_000,
                "foci_preferred": [{ "type": "livekit", "livekit_service_url": format!("{url}/") }],
            }})
        };
        let me = UserId::parse("@aaron:miscord.me").unwrap();
        let events = [
            member("@bro:matrix.org", "B", 2000, "https://livekit-jwt.call.matrix.org"),
            member("@pal:example.org", "P", 3000, "https://rtc.example.org"),
            // Ours, left over from before we restarted: not who to follow.
            member("@aaron:miscord.me", "A", 1000, "https://rtc.miscord.me/livekit/jwt"),
        ];
        assert_eq!(oldest_focus(&events, (&me, "A"), 4000).as_deref(), Some("https://livekit-jwt.call.matrix.org"));
        // Our other device counts.
        assert_eq!(oldest_focus(&events, (&me, "OTHER"), 4000).as_deref(), Some("https://rtc.miscord.me/livekit/jwt"));
        // Run out, or nobody there: our own homeserver's.
        assert_eq!(oldest_focus(&events[..1], (&me, "A"), 1_000_000), None);
        assert_eq!(oldest_focus(&[], (&me, "A"), 4000), None);
    }

    #[test]
    fn a_member_is_their_join_and_runs_out() {
        let event = |content: Value| json!({ "sender": "@bro:example.org", "origin_server_ts": 500, "content": content });
        let joined = call_member(&event(json!({ "device_id": "D", "created_ts": 1000, "expires": 900_000 })), 2000).unwrap();
        assert_eq!((joined.user.as_str(), joined.device.as_str(), joined.joined), ("@bro:example.org", "D", 1000));
        // Renewed: the same join, so nobody needs our key again.
        let renewed = call_member(&event(json!({ "device_id": "D", "created_ts": 1000, "expires": 1_200_000 })), 2000);
        assert_eq!(renewed.as_ref(), Some(&joined));
        // Back after leaving, even unseen: a new member.
        let back = call_member(&event(json!({ "device_id": "D", "created_ts": 5000, "expires": 900_000 })), 6000).unwrap();
        assert_ne!(back, joined);
        // Quit without leaving: gone once it runs out.
        assert!(call_member(&event(json!({ "device_id": "D", "created_ts": 1000, "expires": 900_000 })), 901_001).is_none());
        // A leave, and an older client's membership timed by its event.
        assert!(call_member(&event(json!({})), 2000).is_none());
        assert_eq!(call_member(&event(json!({ "device_id": "D" })), 2000).unwrap().joined, 500);
    }

    #[test]
    fn a_stream_from_obs_is_its_streamers_screen() {
        use livekit::prelude::TrackSource;
        let obs = "@mira:example.org:obs";
        assert!(is_stream(obs));
        assert!(!is_stream("@mira:example.org:DEVICE"));
        assert!(!is_stream("ingress:obs"), "not a user's");
        assert_eq!(source_of(obs, TrackSource::Camera), TrackSource::Screenshare);
        #[cfg(voice)]
        {
            let who = "@mira:example.org:DEVICE";
            assert_eq!(queue_of(who, TrackSource::Unknown, crate::audio::BOARD_TRACK), crate::audio::board_queue(who));
            assert_eq!(queue_of(who, TrackSource::Unknown, "something else"), who);
            assert_eq!(queue_of(who, TrackSource::Microphone, "soundboard"), who);
            assert_eq!(queue_of(who, TrackSource::ScreenshareAudio, ""), crate::audio::screen_queue(who));
        }
        assert_eq!(source_of(obs, TrackSource::Microphone), TrackSource::ScreenshareAudio);
        assert_eq!(source_of("@mira:example.org:DEVICE", TrackSource::Camera), TrackSource::Camera);
        assert_eq!(crate::audio::user_of(&crate::audio::screen_queue(obs)), "@mira:example.org");
    }

    #[tokio::test]
    async fn a_stopped_ring_stays_stopped_but_a_new_call_rings() {
        let rings = Arc::new(Rings::default());
        let ring = |until_ms, call: Option<&str>| Ring {
            room_id: "!dm".into(),
            caller: "@kai:x".into(),
            event_id: call.map(|_| "$ring".into()),
            call: call.map(Into::into),
            until_ms,
            video: false,
        };
        let until = now_ms() + 30_000;
        rings.ring(ring(until, Some("$call1")));
        assert!(rings.stop("!dm").is_some(), "declined");
        rings.ring(ring(until + 500, None));
        assert!(rings.subscribe().borrow().is_empty(), "the same call's older form");
        rings.ring(ring(until + 5_000, Some("$call2")));
        assert!(rings.subscribe().borrow().contains_key("!dm"), "called again, straight after hanging up");

        assert!(rings.stop("!dm").is_some());
        rings.call_over("!dm");
        rings.ring(ring(until + 6_000, None));
        assert!(rings.subscribe().borrow().contains_key("!dm"), "an older form's new call, once that call's seen over");
    }

    #[test]
    fn a_missing_key_is_asked_for_a_few_times_until_it_comes() {
        use livekit::webrtc::native::frame_cryptor::EncryptionState as S;
        let start = tokio::time::Instant::now();
        let at = |secs: u64| start + Duration::from_secs(secs);
        let mut missing = MissingKeys::default();
        missing.update("@kai:x:PHONE", S::MissingKey, start);
        assert!(missing.due(at(1)).is_empty(), "it may yet come");
        assert_eq!(missing.due(at(3)), ["@kai:x:PHONE"]);
        assert!(missing.due(at(5)).is_empty());
        assert_eq!(missing.due(at(13)), ["@kai:x:PHONE"]);
        // It came.
        missing.update("@kai:x:PHONE", S::Ok, at(14));
        assert!(missing.due(at(30)).is_empty());

        missing.update("@mira:x:LAPTOP", S::DecryptionFailed, at(40));
        let asked = (0..200).map(|s| missing.due(at(40 + s)).len()).sum::<usize>();
        assert_eq!(asked, KEY_REQUESTS as usize, "then it's left");
    }

    #[test]
    fn tls_has_a_crypto_provider() {
        super::tls();
        // What LiveKit's websocket does first, which panicked without one.
        let _ = rustls::ClientConfig::builder();
    }

    #[test]
    fn a_miscord_listening_for_speakers_makes_no_chime() {
        use crate::audio::Cue;
        let listener = format!("@friend:x:PHONE{}", super::LISTENING);
        let mut present = super::Present::default();
        assert_eq!(present.connected(&listener), None, "a phone opening with the call on screen");
        assert_eq!(present.disconnected(&listener), None);
        assert_eq!(present.connected("@friend:x:LAPTOP"), Some(Cue::Joined));
        assert_eq!(present.disconnected("@friend:x:LAPTOP"), Some(Cue::Left));
    }

    #[test]
    fn a_call_moves_to_our_device_that_joins_after_us_never_one_already_in() {
        let ours = |device: &str, created: u64| {
            json!({ "sender": "@me:x", "content": { "device_id": device, "created_ts": created, "expires": 900_000 } })
        };
        let moved = |json: &Value| super::moved_to_another_device(json, "@me:x", "DESK", 1000, 2000);
        assert!(moved(&ours("PHONE", 1500)), "the phone answered");
        assert!(!moved(&ours("PHONE", 500)), "in already when we joined: renewing, not moving");
        assert!(!moved(&ours("DESK", 1500)), "our own");
        assert!(!moved(&json!({ "sender": "@me:x", "content": {} })), "the phone leaving");
        let theirs = json!({ "sender": "@friend:x", "content": { "device_id": "P", "created_ts": 1500 } });
        assert!(!moved(&theirs), "someone else");
        let alongside = json!({ "sender": "@me:x", "content": {
            "device_id": "LAPTOP", "created_ts": 1500, "expires": 900_000, super::ALONGSIDE_FIELD: true,
        } });
        assert!(!moved(&alongside), "come in alongside us, to share a screen");
    }

    #[test]
    fn a_connection_lost_and_never_back_to_good_for_half_a_minute_is_stalled() {
        use livekit::prelude::ConnectionQuality::{Excellent, Good, Lost, Poor};
        let start = std::time::Instant::now();
        let at = |s: u64| start + Duration::from_secs(s);
        let since = Mutex::new(None);
        super::stall_seen(&since, Poor, at(0));
        assert!(!super::stalled_at(&since, at(60)), "poor alone still talks");
        super::stall_seen(&since, Lost, at(10));
        super::stall_seen(&since, Poor, at(15));
        super::stall_seen(&since, Lost, at(20));
        assert!(!super::stalled_at(&since, at(39)));
        assert!(super::stalled_at(&since, at(40)), "lost at 10, never good since");
        super::stall_seen(&since, Good, at(41));
        assert!(!super::stalled_at(&since, at(90)), "came back");
        super::stall_seen(&since, Lost, at(100));
        super::stall_seen(&since, Excellent, at(110));
        assert!(!super::stalled_at(&since, at(200)));
    }

    #[test]
    fn a_call_moved_to_another_of_someones_devices_makes_no_chime() {
        use crate::audio::Cue;
        let mut present = super::Present::default();
        assert_eq!(present.connected("@friend:x:LAPTOP"), Some(Cue::Joined));
        assert_eq!(present.connected("@friend:x:PHONE"), None, "they're here already");
        assert_eq!(present.disconnected("@friend:x:LAPTOP"), None, "still here, on the phone");
        assert_eq!(present.disconnected("@friend:x:PHONE"), Some(Cue::Left));
        // Someone else coming is still heard.
        assert_eq!(present.connected("@other:x:D"), Some(Cue::Joined));
    }
}
