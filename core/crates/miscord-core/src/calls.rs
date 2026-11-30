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
//! come back, for LiveKit's frame encryption.

use std::collections::HashSet;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use livekit::e2ee::key_provider::{KeyProvider, KeyProviderOptions};
use livekit::e2ee::{E2eeOptions, EncryptionType};
use livekit::prelude::{ParticipantIdentity, RoomEvent, RoomOptions};
use livekit::webrtc::native::frame_cryptor::KeyDerivationAlgorithm;
use matrix_sdk::reqwest::Url;
use matrix_sdk::ruma::serde::{Base64, Raw};
use matrix_sdk::ruma::{OwnedDeviceId, OwnedUserId, UserId};
use matrix_sdk::{Client, Room};
use serde_json::{Value, json};
use tokio::sync::broadcast;
use tokio::task::JoinHandle;
use tracing::{debug, warn};

use crate::session::{Error, Result};

/// The state event a member's place in a call is.
pub const MEMBER_EVENT: &str = "org.matrix.msc3401.call.member";
/// The to-device event members send their media keys in.
pub const KEYS_EVENT: &str = "io.element.call.encryption_keys";

/// How long after we vanish the homeserver takes our membership back.
const LEAVE_DELAY_MS: u64 = 8_000;
/// How often we tell it we're still here.
const LEAVE_RESTART: Duration = Duration::from_secs(5);
/// How often the members are checked for ones without our key.
const KEY_SHARING: Duration = Duration::from_secs(1);

fn failed(what: &str) -> impl Fn(matrix_sdk::reqwest::Error) -> Error + '_ {
    move |e| Error::Timeline(format!("{what}: {e}"))
}

/// The JWT service of the homeserver's LiveKit focus: from its newer
/// transports endpoint, else its well-known.
pub async fn livekit_service_url(client: &Client) -> Result<String> {
    let http = matrix_sdk::reqwest::Client::new();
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
        let foci = json
            .get("org.matrix.msc4143.rtc_foci")
            .or_else(|| json.get("m.rtc_foci"));
        let found = foci.and_then(Value::as_array).into_iter().flatten().find_map(|f| {
            let livekit = matches!(f["type"].as_str(), Some("livekit" | "m.livekit"));
            livekit.then(|| f["livekit_service_url"].as_str()).flatten()
        });
        if let Some(found) = found {
            return Ok(found.trim_end_matches('/').to_owned());
        }
    }
    Err(Error::Timeline(
        "this homeserver has no LiveKit server for calls".into(),
    ))
}

/// A LiveKit address and token for the call in `room_id`, from the JWT
/// service, which learns who we are from an OpenID token.
async fn sfu_token(client: &Client, service_url: &str, room_id: &str) -> Result<(String, String)> {
    use matrix_sdk::ruma::api::client::account::request_openid_token;
    let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
    let device = client.device_id().ok_or(Error::NotLoggedIn)?.to_owned();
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
    let response = matrix_sdk::reqwest::Client::new()
        .post(format!("{service_url}/sfu/get"))
        .header("Content-Type", "application/json")
        .body(body.to_string())
        .send()
        .await
        .map_err(failed("the call's token"))?
        .error_for_status()
        .map_err(failed("the call's token"))?;
    let json: Value = serde_json::from_slice(&response.bytes().await.map_err(failed("the call's token"))?)?;
    match (json["url"].as_str(), json["jwt"].as_str()) {
        (Some(url), Some(jwt)) => Ok((url.to_owned(), jwt.to_owned())),
        _ => Err(Error::Timeline("the call's token service answered oddly".into())),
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

/// Our membership, as Element Call writes it.
fn membership(user: &UserId, device: &str, service_url: &str) -> Value {
    json!({
        "application": "m.call",
        "call_id": "",
        "scope": "m.room",
        "device_id": device,
        "membershipID": identity(user.as_str(), device),
        // Four hours: only matters if the delayed leave fails.
        "expires": 14_400_000,
        "m.call.intent": "audio",
        "focus_active": { "type": "livekit", "focus_selection": "multi_sfu" },
        "foci_preferred": [{ "type": "livekit", "livekit_service_url": service_url }],
    })
}

/// Who's in the call in `room`, as (user, device), from their memberships.
pub async fn members(room: &Room) -> Vec<(OwnedUserId, OwnedDeviceId)> {
    let Ok(events) = room.get_state_events(MEMBER_EVENT.into()).await else {
        return Vec::new();
    };
    events
        .into_iter()
        .filter_map(|raw| {
            let json: Value = match raw {
                matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState::Sync(e) => e.deserialize_as().ok()?,
                _ => return None,
            };
            let device = json["content"]["device_id"].as_str()?;
            let sender = OwnedUserId::try_from(json["sender"].as_str()?).ok()?;
            Some((sender, OwnedDeviceId::from(device)))
        })
        .collect()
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
    let token = client.access_token().ok_or(Error::NotLoggedIn)?;
    let http = matrix_sdk::reqwest::Client::new();
    let request = match method {
        "PUT" => http.put(url),
        _ => http.post(url),
    };
    let request = request
        .bearer_auth(token)
        .header("Content-Type", "application/json")
        .body(body.to_string());
    let response = request.send().await.map_err(failed("delayed event"))?;
    let response = response.error_for_status().map_err(failed("delayed event"))?;
    let bytes = response.bytes().await.map_err(failed("delayed event"))?;
    Ok(serde_json::from_slice(&bytes).unwrap_or(Value::Null))
}

/// Being in a call.
pub struct Call {
    room: Room,
    livekit: livekit::Room,
    events: broadcast::Sender<RoomEvent>,
    keys: Option<KeyProvider>,
    state_key: String,
    delay_id: Option<String>,
    tasks: Vec<JoinHandle<()>>,
    key_handler: Option<matrix_sdk::event_handler::EventHandlerHandle>,
}

impl Call {
    /// Joins the call in `room`, starting it if nobody's in it.
    pub async fn join(room: &Room) -> Result<Self> {
        let client = room.client();
        let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
        let device = client.device_id().ok_or(Error::NotLoggedIn)?.to_string();
        let room_id = room.room_id().to_string();
        let service_url = livekit_service_url(&client).await?;
        let (url, jwt) = sfu_token(&client, &service_url, &room_id).await?;
        let state_key = state_key(&user, &device);

        // The delayed leave first, so the membership never outlives us.
        let delay_id = match delayed(
            &client,
            "PUT",
            &[
                "_matrix",
                "client",
                "v3",
                "rooms",
                &room_id,
                "state",
                MEMBER_EVENT,
                &state_key,
            ],
            Some(("org.matrix.msc4140.delay", &LEAVE_DELAY_MS.to_string())),
            json!({}),
        )
        .await
        {
            Ok(json) => json["delay_id"].as_str().map(str::to_owned),
            Err(e) => {
                warn!("no delayed leave for the call: {e}");
                None
            }
        };
        let content = Raw::new(&membership(&user, &device, &service_url))?.cast_unchecked();
        room.send_state_event_raw(MEMBER_EVENT, &state_key, content).await?;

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
        let mut options = RoomOptions::default();
        options.auto_subscribe = true;
        options.encryption = keys.clone().map(|key_provider| E2eeOptions {
            encryption_type: EncryptionType::Gcm,
            key_provider,
        });
        let (livekit, events) = livekit::Room::connect(&url, &jwt, options)
            .await
            .map_err(|e| Error::Timeline(format!("LiveKit: {e}")))?;

        let mut tasks = Vec::new();
        // Everyone interested (the app, the speakers) hears every event.
        let (sender, _) = broadcast::channel(256);
        {
            let sender = sender.clone();
            let mut events = events;
            tasks.push(tokio::spawn(async move {
                while let Some(event) = events.recv().await {
                    let _ = sender.send(event);
                }
            }));
        }
        if let Some(id) = delay_id.clone() {
            let client = client.clone();
            tasks.push(tokio::spawn(async move {
                loop {
                    tokio::time::sleep(LEAVE_RESTART).await;
                    let path = [
                        "_matrix",
                        "client",
                        "unstable",
                        "org.matrix.msc4140",
                        "delayed_events",
                        id.as_str(),
                    ];
                    if let Err(e) = delayed(&client, "POST", &path, None, json!({ "action": "restart" })).await {
                        warn!("couldn't keep the call's delayed leave going: {e}");
                    }
                }
            }));
        }
        let mut key_handler = None;
        if let Some(keys) = keys.clone() {
            let mut own = [0u8; 32];
            getrandom::fill(&mut own).map_err(|e| Error::Timeline(e.to_string()))?;
            keys.set_key(&ParticipantIdentity(identity(user.as_str(), &device)), 0, own.to_vec());
            key_handler = Some(receive_keys(&client, &room_id, keys.clone()));
            tasks.push(tokio::spawn(share_key(room.clone(), own.to_vec(), device.clone())));
        }
        Ok(Self {
            room: room.clone(),
            livekit,
            events: sender,
            keys,
            state_key,
            delay_id,
            tasks,
            key_handler,
        })
    }

    /// The LiveKit room: participants, tracks, publishing.
    pub fn livekit(&self) -> &livekit::Room {
        &self.livekit
    }

    /// What happens in the call from now on.
    pub fn events(&self) -> broadcast::Receiver<RoomEvent> {
        self.events.subscribe()
    }

    /// Starts sound: the microphone (`input`, or the default) through
    /// [`crate::audio::InputProcessor`] into the call, and everyone else
    /// through the [`crate::audio::Mixer`] out of `output`.
    #[cfg(target_os = "linux")]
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

    /// Leaves: takes our membership back and hangs up.
    pub async fn leave(self) -> Result<()> {
        for task in &self.tasks {
            task.abort();
        }
        let client = self.room.client();
        if let Some(handle) = self.key_handler {
            client.remove_event_handler(handle);
        }
        let _ = self.livekit.close().await;
        self.room
            .send_state_event_raw(MEMBER_EVENT, &self.state_key, Raw::new(&json!({}))?.cast_unchecked())
            .await?;
        if let Some(id) = &self.delay_id {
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

/// Sends our key to every member's device that hasn't had it, as they join.
async fn share_key(room: Room, key: Vec<u8>, own_device: String) {
    use matrix_sdk_base::crypto::CollectStrategy;
    let client = room.client();
    let Some(me) = client.user_id().map(ToOwned::to_owned) else {
        return;
    };
    let content = json!({
        "room_id": room.room_id(),
        "member_id": identity(me.as_str(), &own_device),
        "media_key": { "index": 0, "key": Base64::<matrix_sdk::ruma::serde::base64::Standard>::new(key.clone()).encode() },
        "keys": { "index": 0, "key": Base64::<matrix_sdk::ruma::serde::base64::Standard>::new(key).encode() },
        "member": { "claimed_device_id": own_device, "id": identity(me.as_str(), &own_device) },
    });
    let Ok(content) = Raw::new(&content) else { return };
    let content = content.cast_unchecked();
    let shared = Arc::new(Mutex::new(HashSet::new()));
    loop {
        for (user, device) in members(&room).await {
            if (user == me && device.as_str() == own_device)
                || shared.lock().unwrap().contains(&(user.clone(), device.clone()))
            {
                continue;
            }
            // Asking for the user's devices tracks them if we didn't yet.
            let found = match client.encryption().get_user_devices(&user).await {
                Ok(devices) => devices.get(&device),
                Err(e) => {
                    debug!(%user, "no devices for the call key yet: {e}");
                    None
                }
            };
            let Some(target) = found else { continue };
            match client
                .encryption()
                .encrypt_and_send_raw_to_device(vec![&target], KEYS_EVENT, content.clone(), CollectStrategy::AllDevices)
                .await
            {
                Ok(_) => {
                    shared.lock().unwrap().insert((user, device));
                }
                Err(e) => debug!(%user, "couldn't send the call key yet: {e}"),
            }
        }
        tokio::time::sleep(KEY_SHARING).await;
    }
}

/// Hands the keys other members send us to LiveKit, under their participants.
fn receive_keys(client: &Client, room_id: &str, keys: KeyProvider) -> matrix_sdk::event_handler::EventHandlerHandle {
    let room_id = room_id.to_owned();
    client.add_event_handler(move |event: Raw<matrix_sdk::ruma::events::AnyToDeviceEvent>| {
        let keys = keys.clone();
        let room_id = room_id.clone();
        async move {
            let Ok(json) = event.deserialize_as::<Value>() else {
                return;
            };
            if json["type"] != KEYS_EVENT || json["content"]["room_id"] != room_id.as_str() {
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

/// Sound in a call: the microphone going out and everyone coming in.
#[cfg(target_os = "linux")]
pub struct CallAudio {
    /// Who's heard how loud; deafening.
    pub mixer: Arc<Mutex<crate::audio::Mixer>>,
    /// How the microphone is treated: mute, sensitivity, noise suppression.
    pub input: Arc<Mutex<crate::audio::InputSettings>>,
    /// The microphone's latest level, for the meter.
    pub level: tokio::sync::watch::Receiver<crate::audio::Level>,
    _microphone: crate::audio_devices::Running,
    _speakers: crate::audio_devices::Running,
    tasks: Vec<JoinHandle<()>>,
}

#[cfg(target_os = "linux")]
impl Drop for CallAudio {
    fn drop(&mut self) {
        for task in &self.tasks {
            task.abort();
        }
    }
}

#[cfg(target_os = "linux")]
impl CallAudio {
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

        use crate::audio::{FRAME, InputProcessor, Level, Mixer, RATE};

        let mixer = Arc::new(Mutex::new(Mixer::default()));
        let input_settings = Arc::new(Mutex::new(settings));
        let (level_tx, level) = tokio::sync::watch::channel(Level {
            dbfs: -100.0,
            speaking: false,
        });
        let mut tasks = Vec::new();

        // Out: our own processing, so WebRTC's is off.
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
        let track = LocalAudioTrack::create_audio_track("microphone", RtcAudioSource::Native(source.clone()));
        let options = TrackPublishOptions {
            source: TrackSource::Microphone,
            dtx: true,
            ..Default::default()
        };
        call.livekit
            .local_participant()
            .publish_track(LocalTrack::Audio(track), options)
            .await
            .map_err(|e| Error::Media(format!("can't send the microphone: {e}")))?;
        let (frames_tx, mut frames_rx) = tokio::sync::mpsc::unbounded_channel::<[i16; FRAME]>();
        tasks.push(tokio::spawn(async move {
            while let Some(samples) = frames_rx.recv().await {
                let frame = AudioFrame {
                    data: samples.to_vec().into(),
                    sample_rate: RATE,
                    num_channels: 1,
                    samples_per_channel: FRAME as u32,
                };
                if source.capture_frame(&frame).await.is_err() {
                    break;
                }
            }
        }));
        let processing = input_settings.clone();
        let mut processor = InputProcessor::new(settings);
        let microphone = crate::audio_devices::record(input, move |raw| {
            processor.settings = *processing.lock().unwrap();
            let mut frame: [f32; FRAME] = std::array::from_fn(|i| f32::from(raw[i]));
            let level = processor.process(&mut frame);
            let _ = level_tx.send(level);
            let _ = frames_tx.send(std::array::from_fn(|i| frame[i] as i16));
        })?;

        // In: every audio track into the mixer, under its participant.
        let mut events = call.events();
        let incoming = mixer.clone();
        let listen = |track: livekit::prelude::RemoteAudioTrack, who: String, mixer: Arc<Mutex<Mixer>>| {
            tokio::spawn(async move {
                let mut stream = NativeAudioStream::new(track.rtc_track(), RATE as i32, 1);
                while let Some(frame) = stream.next().await {
                    mixer.lock().unwrap().push(&who, &frame.data);
                }
                mixer.lock().unwrap().drain(&who);
            })
        };
        // Tracks that arrived before we started listening.
        for participant in call.livekit.remote_participants().values() {
            for publication in participant.track_publications().values() {
                if let Some(RemoteTrack::Audio(track)) = publication.track() {
                    tasks.push(listen(track, participant.identity().0.clone(), mixer.clone()));
                }
            }
        }
        tasks.push(tokio::spawn(async move {
            let mut listening: Vec<JoinHandle<()>> = Vec::new();
            loop {
                match events.recv().await {
                    Ok(RoomEvent::TrackSubscribed {
                        track: RemoteTrack::Audio(track),
                        participant,
                        ..
                    }) => {
                        listening.push(listen(track, participant.identity().0.clone(), incoming.clone()));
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
        let speakers = crate::audio_devices::play(output, move || playing.lock().unwrap().mix())?;
        Ok(Self {
            mixer,
            input: input_settings,
            level,
            _microphone: microphone,
            _speakers: speakers,
            tasks,
        })
    }
}
