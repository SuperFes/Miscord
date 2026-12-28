//! Voice for Dart: who's in each call, being in one, and the sound settings.
//!
//! One call at a time, as in Discord: joining another leaves the first.

use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, LazyLock, Mutex};
use std::time::Duration;

use flutter_rust_bridge::frb;
#[cfg(voice)]
use miscord_core::audio::Cue;
use miscord_core::audio::{InputSettings, Level, Sensitivity};
use miscord_core::calls::Call;
#[cfg(voice)]
use miscord_core::calls::CallAudio;

use miscord_core::session::Session;

use crate::api::client::{on_runtime, MiscordClient, RUNTIME};
use crate::frb_generated::StreamSink;

/// The people in one room's call.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RoomCall {
    pub room_id: String,
    /// The earliest to join first.
    pub user_ids: Vec<String>,
}

/// A voice channel's status: what it's for right now.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct VoiceStatus {
    pub room_id: String,
    pub status: String,
}

/// A soundboard sound of our own.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct OwnSound {
    pub id: String,
    pub name: String,
    pub emoji: String,
    /// Where its WAV file is, for [MiscordClient::own_sound_wav].
    pub url: String,
    pub duration_ms: u32,
}

/// Our own soundboard sounds, and the entrance sound: one of theirs by
/// `id`, or one of Miscord's by name.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct OwnSounds {
    pub sounds: Vec<OwnSound>,
    pub entrance: Option<String>,
}

/// Someone calling us, in a DM.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct IncomingCall {
    pub room_id: String,
    /// Who started the call.
    pub caller: String,
    /// The ring's event, for declining; none for the older form.
    pub event_id: Option<String>,
    /// When it stops ringing, in ms since the epoch.
    pub until_ms: i64,
    /// From a VIP, or in a VIP's conversation: it rings through quiet hours.
    pub vip: bool,
    /// A video call: the caller's camera is on.
    pub video: bool,
}

impl IncomingCall {
    /// `rings` marked as from VIPs or not, as `vips` has it.
    pub(crate) fn marked(rings: impl IntoIterator<Item = Self>, vips: &miscord_core::vip::VipSettings) -> Vec<Self> {
        rings.into_iter().map(|r| Self { vip: vips.covers(&r.room_id, &r.caller), ..r }).collect()
    }
}

impl From<&miscord_core::calls::Ring> for IncomingCall {
    fn from(r: &miscord_core::calls::Ring) -> Self {
        Self {
            room_id: r.room_id.clone(),
            caller: r.caller.clone(),
            event_id: r.event_id.clone(),
            until_ms: r.until_ms as i64,
            vip: false,
            video: r.video,
        }
    }
}

/// A microphone or a speaker.
#[derive(Debug, Clone)]
pub struct AudioDevice {
    pub id: String,
    pub name: String,
}

/// What there is to pick from, and what the system picks by default.
#[derive(Debug, Clone, Default)]
pub struct AudioDevices {
    pub inputs: Vec<AudioDevice>,
    pub outputs: Vec<AudioDevice>,
    pub default_input: Option<String>,
    pub default_output: Option<String>,
}

/// Settings → Voice & Video.
#[derive(Debug, Clone)]
pub struct VoiceSettings {
    /// None for the system's default.
    pub input_device: Option<String>,
    pub output_device: Option<String>,
    /// 0 to 2; 1 is as it comes.
    pub input_volume: f32,
    pub output_volume: f32,
    pub noise_suppression: bool,
    /// Takes out rumble and breath pops below the voice.
    pub high_pass: bool,
    /// Voice detection decides when we're speaking; otherwise [threshold].
    pub auto_sensitivity: bool,
    /// dBFS, −100 to 0.
    pub threshold: f32,
    /// Heard only while a key is held ([set_push_to_talk]), instead of by
    /// voice detection or the threshold.
    pub push_to_talk: bool,
    /// Takes what the speakers play back out of the microphone.
    pub echo_cancellation: bool,
    /// Evens out a quiet or loud microphone.
    pub auto_gain: bool,
    /// Chimes for joining, leaving, muting and deafening.
    pub sounds: bool,
    /// How far other apps are turned down while the call talks, 0 (not at
    /// all) to 1 (silent), as Discord's attenuation. Linux desktops only.
    pub attenuation: f32,
    /// Turned down while someone else in the call speaks.
    pub attenuate_others: bool,
    /// Turned down while we speak.
    pub attenuate_me: bool,
    /// Music mode: the microphone as it is, for an instrument or a game's
    /// sound, at 128 kbps or the channel's better quality.
    pub music_mode: bool,
    /// Others' soundboards are played, where they come on their own track.
    pub soundboards: bool,
    /// The last 30 seconds of streams we watch are kept, for clips.
    pub clips: bool,
}

impl VoiceSettings {
    fn input(&self, muted: bool) -> InputSettings {
        InputSettings {
            gain: self.input_volume.clamp(0.0, 2.0),
            noise_suppression: self.noise_suppression,
            high_pass: self.high_pass,
            sensitivity: if self.push_to_talk {
                Sensitivity::PushToTalk
            } else if self.auto_sensitivity {
                Sensitivity::Auto
            } else {
                Sensitivity::Threshold(self.threshold)
            },
            echo_cancellation: self.echo_cancellation,
            auto_gain: self.auto_gain,
            muted,
            music: self.music_mode,
        }
    }
}

/// How loud someone is for us.
#[derive(Debug, Clone)]
pub struct PersonVolume {
    pub user_id: String,
    /// 0 to 2.
    pub volume: f32,
    /// Muted for us alone.
    pub muted: bool,
    /// Their screen's sound, 0 to 2, heard while their screen is watched.
    pub screen_volume: f32,
    /// Their soundboard's clips aren't played to us, where they come on a
    /// track of their own (everyone in the call on Miscord).
    pub board_muted: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CallPhase {
    Connecting,
    Connected,
    /// The connection dropped; LiveKit is getting it back.
    Reconnecting,
    Ended,
    Failed,
    /// Another of our devices joined the call, as the phone answering what
    /// the desktop is in: this one left it quietly, as the others still
    /// have us.
    Moved,
}

/// Someone else in the call.
#[derive(Debug, Clone, PartialEq)]
pub struct CallParticipant {
    pub user_id: String,
    /// Their device's place in the call; someone can be in twice.
    pub participant: String,
    pub speaking: bool,
    /// Their microphone is off.
    pub muted: bool,
    /// A guest from a call link, by the name they chose: no Matrix user.
    pub guest_name: Option<String>,
}

/// Someone's raised hand in the call.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RaisedHand {
    pub user_id: String,
    /// Their device's place in the call.
    pub participant: String,
}

/// A stage channel's call: who's on stage, and whether we may change it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StageState {
    /// User ids on stage; everyone else in the call is the audience.
    pub speakers: Vec<String>,
    /// We may bring people up and send them back.
    pub moderator: bool,
}

/// A reaction someone sent to the call, while it shows (three seconds).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CallReaction {
    /// Tells one from the next of the same.
    pub id: u32,
    pub user_id: String,
    pub participant: String,
    pub emoji: String,
    /// Element Call's name for it ("clapping"), for its sound.
    pub name: String,
}

/// A camera or screen someone shares in the call.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CallVideo {
    pub user_id: String,
    /// Their device's place in the call.
    pub participant: String,
    /// What to show it by, with [MiscordClient::show_video].
    pub track_sid: String,
    /// A screen, rather than a camera.
    pub screen: bool,
    /// Not end-to-end encrypted in a call that is: a stream from OBS, which
    /// comes in through the server.
    pub unencrypted: bool,
}

/// How big a shown video's frames are, for laying it out.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct VideoSize {
    pub width: u32,
    pub height: u32,
    /// Clockwise degrees to turn it upright: 0, 90, 180 or 270.
    pub rotation: u32,
}

/// The call we're in, as it is now.
#[derive(Debug, Clone, PartialEq)]
pub struct CallState {
    pub room_id: String,
    pub phase: CallPhase,
    /// Why it failed, or what's wrong with the sound.
    pub message: Option<String>,
    /// Media is end-to-end encrypted.
    pub encrypted: bool,
    /// Our microphone and speakers are running.
    pub audio: bool,
    pub muted: bool,
    pub deafened: bool,
    /// We're speaking, as far as the gate is concerned.
    pub speaking: bool,
    pub participants: Vec<CallParticipant>,
    /// Cameras and screens shared in the call.
    pub videos: Vec<CallVideo>,
    /// Our camera is in it.
    pub camera: bool,
    /// Our screen is shared in it.
    pub screen: bool,
    /// Hands raised, ours too, the first raised first.
    pub hands: Vec<RaisedHand>,
    /// Reactions showing now, ours too.
    pub reactions: Vec<CallReaction>,
    /// Our hand's up.
    pub hand_raised: bool,
    /// The stage, when the call's channel is a stage channel.
    pub stage: Option<StageState>,
    /// All that changed since the last state is who's speaking: only what
    /// shows that needs building again, not every list a call is in.
    pub speaking_only: bool,
}

impl CallState {
    /// Whether `other` differs from this only in who's speaking.
    fn differs_only_in_speaking(&self, other: &CallState) -> bool {
        let quiet = |s: &CallState| {
            let mut s = s.clone();
            s.speaking = false;
            s.speaking_only = false;
            for p in &mut s.participants {
                p.speaking = false;
            }
            s
        };
        quiet(self) == quiet(other)
    }
}

/// What the microphone sounds like, for a meter.
#[derive(Debug, Clone, Copy)]
pub struct MicLevel {
    pub dbfs: f32,
    pub speaking: bool,
}

impl From<Level> for MicLevel {
    fn from(l: Level) -> Self {
        Self {
            dbfs: l.dbfs,
            speaking: l.speaking,
        }
    }
}

/// How often the call's state is looked at for the UI.
const STATE_EVERY: Duration = Duration::from_millis(100);

/// The call we're in.
struct Active {
    call: Arc<Call>,
    session: Arc<Session>,
    #[cfg(voice)]
    audio: Option<CallAudio>,
    settings: VoiceSettings,
    people: HashMap<String, PersonVolume>,
    muted: bool,
    deafened: bool,
    /// Our microphone's held off: we're in a stage's audience.
    held: bool,
    /// In alongside another of our devices, which stays: so too on rejoining.
    alongside: bool,
    audio_error: Option<String>,
    sink: StreamSink<CallState>,
    pump: tokio::task::JoinHandle<()>,
    /// Turns other apps down while the call talks; started the first time
    /// it's wanted.
    #[cfg(desktop_voice)]
    attenuator: Option<miscord_core::audio_devices::Attenuator>,
    /// When the call last talked, for turning other apps back up a moment after.
    #[cfg(desktop_voice)]
    talked: Option<std::time::Instant>,
}

/// Other apps stay turned down this long after the call goes quiet, so a
/// pause between words doesn't bring them back.
#[cfg(desktop_voice)]
const ATTENUATION_HOLD: Duration = Duration::from_millis(600);

/// Turns other apps down while the call talks, as `active`'s settings ask,
/// and back up once it's quiet.
#[cfg(desktop_voice)]
fn attenuate(active: &mut Active, state: &CallState) {
    let settings = &active.settings;
    let others = settings.attenuate_others
        && !active.deafened
        && state
            .participants
            .iter()
            .any(|p| p.speaking && !active.people.get(&p.user_id).is_some_and(|v| v.muted));
    let me = settings.attenuate_me && state.speaking && !state.muted;
    let now = std::time::Instant::now();
    if settings.attenuation > 0.0 && (others || me) {
        if active.attenuator.is_none() {
            match miscord_core::audio_devices::Attenuator::start() {
                Ok(attenuator) => active.attenuator = Some(attenuator),
                Err(e) => return tracing_warn(&format!("can't turn other apps down: {e}")),
            }
        }
        if let (None, Some(attenuator)) = (active.talked, &active.attenuator) {
            attenuator.set(Some(1.0 - settings.attenuation.clamp(0.0, 1.0)));
        }
        active.talked = Some(now);
    } else if let Some(talked) = active.talked {
        let off = settings.attenuation <= 0.0 || !(settings.attenuate_others || settings.attenuate_me);
        if off || now.duration_since(talked) >= ATTENUATION_HOLD {
            if let Some(attenuator) = &active.attenuator {
                attenuator.set(None);
            }
            active.talked = None;
        }
    }
}

static ACTIVE: LazyLock<Mutex<Option<Active>>> = LazyLock::new(Default::default);

/// The call we're in, if any.
pub(crate) fn active_call() -> Option<Arc<Call>> {
    ACTIVE.lock().unwrap().as_ref().map(|active| active.call.clone())
}

/// Bumped by every join and leave, so a join that finishes after it was
/// overtaken leaves again.
static GENERATION: AtomicU64 = AtomicU64::new(0);

fn ended(sink: &StreamSink<CallState>, room_id: &str, phase: CallPhase, message: Option<String>) {
    let _ = sink.add(CallState {
        room_id: room_id.to_owned(),
        phase,
        message,
        encrypted: false,
        audio: false,
        muted: false,
        deafened: false,
        speaking: false,
        participants: Vec::new(),
        videos: Vec::new(),
        camera: false,
        screen: false,
        hands: Vec::new(),
        reactions: Vec::new(),
        hand_raised: false,
        stage: None,
        speaking_only: false,
    });
}

/// How long the goodbye chime plays, the speakers kept open for it.
#[cfg(voice)]
const GOODBYE: Duration = Duration::from_millis(350);

/// Hangs up `active`.
async fn hang_up(active: Active) {
    hang_up_as(active, CallPhase::Ended).await
}

/// Hangs up `active`, ending as `phase`: with the goodbye chime, unless the
/// call moved to another of our devices, where we're still in it.
async fn hang_up_as(active: Active, phase: CallPhase) {
    active.pump.abort();
    crate::video::hide_all();
    #[cfg(voice)]
    let goodbye = match active.audio {
        Some(audio) => {
            if phase != CallPhase::Moved {
                audio.mixer.lock().unwrap().cue(Cue::Left);
            }
            audio.stop(&active.call).await;
            Some((audio, tokio::time::Instant::now() + GOODBYE))
        }
        None => None,
    };
    let room_id = active.call.room_id();
    match Arc::try_unwrap(active.call) {
        Ok(call) => {
            if let Err(e) = call.leave().await {
                tracing_warn(&format!("couldn't leave the call cleanly: {e}"));
            }
        }
        Err(_) => tracing_warn("the call was still in use when leaving"),
    }
    ended(&active.sink, &room_id, phase, None);
    #[cfg(voice)]
    if let Some((audio, until)) = goodbye {
        tokio::time::sleep_until(until).await;
        drop(audio);
    }
}

/// Leaves the call from Android's side; Dart hears it end.
#[cfg(target_os = "android")]
pub(crate) fn hang_up_from_android() {
    GENERATION.fetch_add(1, Ordering::SeqCst);
    let active = ACTIVE.lock().unwrap().take();
    if let Some(active) = active {
        RUNTIME.spawn(hang_up(active));
    }
}

/// Mutes our microphone in the call: from Dart, or from Android's call
/// notification when Dart isn't there to.
pub(crate) fn set_muted(muted: bool) {
    // LiveKit's track muting spawns onto Tokio, and this is called from Dart's thread.
    let _runtime = RUNTIME.enter();
    if let Some(active) = ACTIVE.lock().unwrap().as_mut() {
        active.muted = muted;
        #[cfg(voice)]
        if let Some(audio) = &active.audio {
            audio.set_muted(muted || active.deafened || active.held);
            audio.mixer.lock().unwrap().cue(if muted { Cue::Muted } else { Cue::Unmuted });
        }
    }
}

/// Deafens: nobody is heard, and our microphone is off too.
pub(crate) fn set_deafened(deafened: bool) {
    // LiveKit's track muting spawns onto Tokio, and this is called from Dart's thread.
    let _runtime = RUNTIME.enter();
    if let Some(active) = ACTIVE.lock().unwrap().as_mut() {
        active.deafened = deafened;
        #[cfg(voice)]
        if let Some(audio) = &active.audio {
            let mut mixer = audio.mixer.lock().unwrap();
            mixer.deafened = deafened;
            mixer.cue(if deafened { Cue::Deafened } else { Cue::Undeafened });
            drop(mixer);
            audio.set_muted(active.muted || deafened || active.held);
        }
    }
}

fn tracing_warn(message: &str) {
    eprintln!("miscord calls: {message}");
}

/// Starts sound for `active`'s call with its settings.
#[cfg(voice)]
async fn start_audio(
    call: &Call,
    settings: &VoiceSettings,
    muted: bool,
    deafened: bool,
    people: &HashMap<String, PersonVolume>,
) -> Result<CallAudio, String> {
    let audio = call
        .start_audio(
            settings.input_device.as_deref(),
            settings.output_device.as_deref(),
            settings.input(muted || deafened),
        )
        .await
        .map_err(|e| e.to_string())?;
    audio.set_muted(muted || deafened);
    {
        let mut mixer = audio.mixer.lock().unwrap();
        mixer.volume = settings.output_volume.clamp(0.0, 2.0);
        mixer.sounds = settings.sounds;
        mixer.boards = settings.soundboards;
        mixer.deafened = deafened;
        call.set_clipping(settings.clips);
        for person in people.values() {
            mixer.set_gain(&person.user_id, person.volume);
            mixer.set_muted(&person.user_id, person.muted);
            mixer.set_screen_gain(&person.user_id, person.screen_volume);
            mixer.set_board_muted(&person.user_id, person.board_muted);
        }
    }
    Ok(audio)
}

/// What to say when `audio` runs without the microphone.
#[cfg(voice)]
fn no_microphone(audio: &CallAudio) -> Option<String> {
    audio.microphone_error.as_ref().map(|e| format!("No microphone: {e}"))
}

/// The call's state, from LiveKit and our microphone.
fn state_of(active: &Active) -> CallState {
    use miscord_core::audio::user_of;
    use miscord_core::calls::Connection;
    let phase = if active.call.moved() {
        CallPhase::Moved
    } else {
        match active.call.connection() {
            Connection::Connected => CallPhase::Connected,
            Connection::Reconnecting => CallPhase::Reconnecting,
            Connection::Disconnected => CallPhase::Ended,
        }
    };
    let participants = active
        .call
        .participants()
        .into_iter()
        .map(|p| CallParticipant {
            user_id: user_of(&p.identity).to_owned(),
            participant: p.identity,
            speaking: p.speaking,
            muted: p.muted,
            guest_name: p.name,
        })
        .collect();
    #[cfg(voice)]
    let (audio, level) = match &active.audio {
        Some(audio) => (true, *audio.level.borrow()),
        None => (
            false,
            Level {
                dbfs: -100.0,
                speaking: false,
            },
        ),
    };
    #[cfg(not(voice))]
    let (audio, level) = (
        false,
        Level {
            dbfs: -100.0,
            speaking: false,
        },
    );
    let muted = active.muted || active.deafened;
    CallState {
        room_id: active.call.room_id(),
        phase,
        message: active.audio_error.clone(),
        encrypted: active.call.encrypted(),
        audio,
        muted: active.muted,
        deafened: active.deafened,
        speaking: !muted && level.speaking,
        participants,
        videos: active
            .call
            .videos()
            .into_iter()
            .map(|v| CallVideo {
                user_id: user_of(&v.identity).to_owned(),
                participant: v.identity,
                track_sid: v.track_sid,
                screen: v.screen,
                unencrypted: v.unencrypted,
            })
            .collect(),
        camera: active.call.sending_camera(),
        screen: active.call.sharing_screen(),
        hands: active
            .call
            .hands()
            .into_iter()
            .map(|h| RaisedHand {
                user_id: user_of(&h.identity).to_owned(),
                participant: h.identity,
            })
            .collect(),
        reactions: active
            .call
            .reactions()
            .into_iter()
            .map(|r| CallReaction {
                // Wrapping is fine: it only tells one from the next.
                id: r.id as u32,
                user_id: user_of(&r.identity).to_owned(),
                participant: r.identity,
                emoji: r.emoji,
                name: r.name,
            })
            .collect(),
        hand_raised: active.call.hand_raised(),
        stage: active.call.stage().map(|s| StageState {
            speakers: s.speakers,
            moderator: s.moderator,
        }),
        speaking_only: false,
    }
}

/// Sends the call's state whenever it changes, until the call ends.
fn pump() -> tokio::task::JoinHandle<()> {
    RUNTIME.spawn(async move {
        let mut last: Option<CallState> = None;
        for tick in 0u64.. {
            tokio::time::sleep(STATE_EVERY).await;
            let (state, sink) = {
                let mut guard = ACTIVE.lock().unwrap();
                // Connected, but nothing getting through for a while: in
                // again, as when the connection drops.
                if guard.as_ref().is_some_and(|active| active.call.stalled()) {
                    if let Some(active) = guard.take() {
                        tracing::warn!(room_id = %active.call.room_id(), "our connection's stayed lost; joining again");
                        drop(RUNTIME.spawn(rejoin(active)));
                    }
                    break;
                }
                let Some(active) = guard.as_mut() else { break };
                // Roles change rarely; once a second keeps up with them.
                #[cfg(voice)]
                if let (0, Some(audio)) = (tick % 10, &active.audio) {
                    let priority = active.session.priority_speakers(&active.call.room_id());
                    audio.mixer.lock().unwrap().set_priority(priority);
                }
                #[cfg(not(voice))]
                let _ = tick;
                // Brought up on stage, or sent back to the audience.
                let held = active.call.held();
                if held != active.held {
                    active.held = held;
                    #[cfg(voice)]
                    if let Some(audio) = &active.audio {
                        audio.set_muted(active.muted || active.deafened || held);
                        if !active.muted && !active.deafened {
                            audio.mixer.lock().unwrap().cue(if held { Cue::Muted } else { Cue::Unmuted });
                        }
                    }
                }
                let state = state_of(active);
                #[cfg(desktop_voice)]
                attenuate(active, &state);
                (state, active.sink.clone())
            };
            // Answered on another of our devices: that one has it now.
            if state.phase == CallPhase::Moved {
                if let Some(active) = ACTIVE.lock().unwrap().take() {
                    GENERATION.fetch_add(1, Ordering::SeqCst);
                    RUNTIME.spawn(hang_up_as(active, CallPhase::Moved));
                }
                break;
            }
            if last.as_ref() != Some(&state) {
                // LiveKit gave up on the connection: we don't, and join
                // again, as Discord does.
                if state.phase == CallPhase::Ended {
                    let active = ACTIVE.lock().unwrap().take();
                    match active {
                        // Its own task: letting the call go stops this one.
                        Some(active) if active.call.lost() => drop(RUNTIME.spawn(rejoin(active))),
                        // We were taken out, or the call was closed.
                        Some(active) => {
                            GENERATION.fetch_add(1, Ordering::SeqCst);
                            RUNTIME.spawn(hang_up(active));
                        }
                        None => {}
                    }
                    break;
                }
                let speaking_only = last.as_ref().is_some_and(|l| l.differs_only_in_speaking(&state));
                if sink.add(CallState { speaking_only, ..state.clone() }).is_err() {
                    break;
                }
                last = Some(state);
            }
        }
    })
}

/// Joins the call in `room_id` and starts its sound, as `settings` and the
/// rest ask; its state goes to `sink`.
#[allow(clippy::too_many_arguments)]
async fn connect(
    session: Arc<Session>,
    room_id: &str,
    settings: VoiceSettings,
    muted: bool,
    deafened: bool,
    people: HashMap<String, PersonVolume>,
    sink: &StreamSink<CallState>,
    video: bool,
    alongside: bool,
) -> Result<Active, String> {
    let call = Arc::new(session.join_call_for(room_id, video, alongside).await.map_err(|e| e.to_string())?);
    #[cfg(voice)]
    // A stage's audience starts held, until it's known we're on stage.
    let held = call.held();
    let (audio, audio_error) = match start_audio(&call, &settings, muted || held, deafened, &people).await {
        Ok(audio) => {
            audio.mixer.lock().unwrap().cue(Cue::Joined);
            let error = no_microphone(&audio);
            (Some(audio), error)
        }
        Err(e) => (None, Some(format!("No sound: {e}"))),
    };
    #[cfg(not(voice))]
    let audio_error = Some("Voice isn't available on this device yet".to_owned());
    Ok(Active {
        call,
        session,
        #[cfg(voice)]
        audio,
        settings,
        people,
        muted,
        deafened,
        #[cfg(voice)]
        held,
        #[cfg(not(voice))]
        held: false,
        alongside,
        audio_error,
        sink: sink.clone(),
        pump: pump(),
        #[cfg(desktop_voice)]
        attenuator: None,
        #[cfg(desktop_voice)]
        talked: None,
    })
}

/// Makes `active` the call we're in, unless we left or joined elsewhere
/// since `generation`: then it's handed back, to hang up.
fn keep(active: Active, generation: u64) -> Option<Active> {
    // Checked under the lock, which a leave takes after moving on.
    let mut guard = ACTIVE.lock().unwrap();
    if GENERATION.load(Ordering::SeqCst) != generation {
        return Some(active);
    }
    *guard = Some(active);
    None
}

/// How long a call whose connection LiveKit gave up on is tried again
/// before it ends.
const REJOIN_FOR: Duration = Duration::from_secs(5 * 60);

/// The waits between tries to get back into a call, in seconds; the last
/// repeats.
const REJOIN_WAITS: [u64; 6] = [1, 2, 4, 8, 15, 30];

/// LiveKit gave up on `lost`'s connection: lets it go quietly and joins the
/// call again, as Reconnecting meanwhile, until it's back, we leave or join
/// elsewhere, or [REJOIN_FOR] runs out.
async fn rejoin(lost: Active) {
    let generation = GENERATION.fetch_add(1, Ordering::SeqCst) + 1;
    let room_id = lost.call.room_id();
    let session = lost.session.clone();
    let settings = lost.settings.clone();
    let people = lost.people.clone();
    let (muted, deafened, alongside) = (lost.muted, lost.deafened, lost.alongside);
    let sink = lost.sink.clone();
    tracing::warn!(%room_id, "lost the call's connection; joining it again");
    let _ = sink.add(CallState {
        room_id: room_id.clone(),
        phase: CallPhase::Reconnecting,
        message: None,
        encrypted: false,
        audio: false,
        muted,
        deafened,
        speaking: false,
        participants: Vec::new(),
        videos: Vec::new(),
        camera: false,
        screen: false,
        hands: Vec::new(),
        reactions: Vec::new(),
        hand_raised: false,
        stage: None,
        speaking_only: false,
    });
    let_go(lost).await;
    let started = tokio::time::Instant::now();
    for tries in 1usize.. {
        let wait = REJOIN_WAITS[(tries - 1).min(REJOIN_WAITS.len() - 1)];
        tokio::time::sleep(Duration::from_secs(wait)).await;
        if GENERATION.load(Ordering::SeqCst) != generation {
            return;
        }
        // Back in, not ringing anyone again, so what it's for doesn't matter.
        let tried = connect(
            session.clone(),
            &room_id,
            settings.clone(),
            muted,
            deafened,
            people.clone(),
            &sink,
            false,
            alongside,
        )
        .await;
        match tried {
            Ok(active) => {
                tracing::info!(%room_id, tries, "back in the call");
                if let Some(active) = keep(active, generation) {
                    hang_up(active).await;
                }
                return;
            }
            Err(e) => {
                tracing::warn!(%room_id, tries, "couldn't get back into the call: {e}");
                if started.elapsed() >= REJOIN_FOR {
                    break;
                }
            }
        }
    }
    if GENERATION.load(Ordering::SeqCst) == generation {
        tracing::warn!(%room_id, "gave up getting back into the call");
        ended(&sink, &room_id, CallPhase::Ended, None);
    }
}

/// How long letting go of a lost call waits to say we've left: the network
/// may be what's gone, and the next join replaces our membership anyway.
const LET_GO_FOR: Duration = Duration::from_secs(5);

/// Lets go of a call whose connection was lost, without the goodbye chime
/// or telling the app it ended.
async fn let_go(active: Active) {
    crate::video::hide_all();
    #[cfg(voice)]
    if let Some(audio) = active.audio {
        audio.stop(&active.call).await;
    }
    if let Ok(call) = Arc::try_unwrap(active.call) {
        if let Ok(Err(e)) = tokio::time::timeout(LET_GO_FOR, call.leave()).await {
            tracing::debug!("couldn't leave the lost call cleanly: {e}");
        }
    }
}

impl MiscordClient {
    /// Stream who's in each room's call: everything now, then every change.
    #[frb(sync)]
    pub fn watch_calls(&self, sink: StreamSink<Vec<RoomCall>>) {
        let mut rx = self.session().calls();
        RUNTIME.spawn(async move {
            loop {
                let calls: Vec<RoomCall> = rx
                    .borrow_and_update()
                    .iter()
                    .map(|(room_id, user_ids)| RoomCall {
                        room_id: room_id.clone(),
                        user_ids: user_ids.clone(),
                    })
                    .collect();
                if sink.add(calls).is_err() || rx.changed().await.is_err() {
                    break;
                }
            }
        });
    }

    /// Stream each voice channel's status: everything now, then every
    /// change. Shown only while someone's in its call.
    #[frb(sync)]
    pub fn watch_voice_statuses(&self, sink: StreamSink<Vec<VoiceStatus>>) {
        let mut rx = self.session().voice_statuses();
        RUNTIME.spawn(async move {
            loop {
                let statuses: Vec<VoiceStatus> = rx
                    .borrow_and_update()
                    .iter()
                    .map(|(room_id, status)| VoiceStatus {
                        room_id: room_id.clone(),
                        status: status.clone(),
                    })
                    .collect();
                if sink.add(statuses).is_err() || rx.changed().await.is_err() {
                    break;
                }
            }
        });
    }

    /// Sets a voice channel's status, or clears it with none or a blank one.
    pub async fn set_voice_status(&self, room_id: String, status: Option<String>) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.set_voice_status(&room_id, status.as_deref()).await }).await?)
    }

    /// Stream our own soundboard sounds: now, then every change, from any
    /// of our devices.
    #[frb(sync)]
    pub fn watch_own_sounds(&self, sink: StreamSink<OwnSounds>) {
        let mut rx = self.session().own_sounds();
        RUNTIME.spawn(async move {
            loop {
                let now = {
                    let own = rx.borrow_and_update();
                    OwnSounds {
                        sounds: own
                            .clips
                            .iter()
                            .map(|c| OwnSound {
                                id: c.id.clone(),
                                name: c.name.clone(),
                                emoji: c.emoji.clone(),
                                url: c.url.clone(),
                                duration_ms: c.duration_ms.min(u64::from(u32::MAX)) as u32,
                            })
                            .collect(),
                        entrance: own.entrance.clone(),
                    }
                };
                if sink.add(now).is_err() || rx.changed().await.is_err() {
                    break;
                }
            }
        });
    }

    /// Adds a soundboard sound of our own, made from `data`, a sound file
    /// called `filename` (MP3, Ogg Vorbis, FLAC, WAV or M4A), cut to five
    /// seconds.
    pub async fn add_own_sound(&self, name: String, emoji: String, data: Vec<u8>, filename: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.add_own_sound(&name, &emoji, data, &filename).await }).await?)
    }

    /// Takes a sound of ours away.
    pub async fn remove_own_sound(&self, id: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.remove_own_sound(&id).await }).await?)
    }

    /// Sets the sound everyone hears as we join a call: one of ours by id,
    /// one of Miscord's by name, or none.
    pub async fn set_entrance_sound(&self, entrance: Option<String>) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.set_entrance_sound(entrance.as_deref()).await }).await?)
    }

    /// One of our sounds, as the mono 16-bit WAV file it's kept as.
    pub async fn own_sound_wav(&self, url: String) -> anyhow::Result<Vec<u8>> {
        let session = self.session();
        Ok(on_runtime(async move { session.own_sound_wav(&url).await }).await?)
    }

    /// Stream the calls ringing us: now, then every change.
    #[frb(sync)]
    pub fn watch_rings(&self, sink: StreamSink<Vec<IncomingCall>>) {
        let session = self.session();
        let mut rx = session.rings();
        RUNTIME.spawn(async move {
            loop {
                let rings: Vec<IncomingCall> = rx.borrow_and_update().values().map(Into::into).collect();
                let rings = IncomingCall::marked(rings, &session.vip_settings().await);
                if sink.add(rings).is_err() || rx.changed().await.is_err() {
                    break;
                }
            }
        });
    }

    /// Says no to the call ringing in `room_id`; the caller is told.
    pub async fn decline_call(&self, room_id: String) -> anyhow::Result<()> {
        let session = self.session();
        on_runtime(async move { session.decline_call(&room_id).await }).await?;
        Ok(())
    }

    /// Rings us again for `call`, from the notification that opened
    /// Miscord, unless it's over.
    #[frb(sync)]
    pub fn restore_ring(&self, call: IncomingCall) {
        self.session().restore_ring(miscord_core::calls::Ring {
            room_id: call.room_id,
            caller: call.caller,
            event_id: call.event_id,
            call: None,
            until_ms: call.until_ms.max(0) as u64,
            video: call.video,
        });
    }

    /// Says no to the ring `event_id` in `room_id`, from a notification's
    /// Decline while Miscord was closed; the caller is told.
    pub async fn decline_ring(&self, room_id: String, event_id: String) -> anyhow::Result<()> {
        let session = self.session();
        on_runtime(async move { session.decline_ring(&room_id, &event_id).await }).await?;
        Ok(())
    }

    /// Watches who's speaking in the calls in `room_ids`, which we're not
    /// in, as Discord's sidebar shows them, and stops watching any others.
    pub async fn listen_to_calls(&self, room_ids: Vec<String>) {
        let session = self.session();
        on_runtime(async move { session.listen_to_calls(&room_ids).await }).await;
    }

    /// Stream who's speaking in the calls [MiscordClient::listen_to_calls]
    /// watches: everything now, then every change.
    #[frb(sync)]
    pub fn watch_call_speakers(&self, sink: StreamSink<Vec<RoomCall>>) {
        let mut rx = self.session().call_speakers();
        RUNTIME.spawn(async move {
            loop {
                let speakers: Vec<RoomCall> = rx
                    .borrow_and_update()
                    .iter()
                    .map(|(room_id, user_ids)| RoomCall {
                        room_id: room_id.clone(),
                        user_ids: user_ids.clone(),
                    })
                    .collect();
                if sink.add(speakers).is_err() || rx.changed().await.is_err() {
                    break;
                }
            }
        });
    }

    /// Shows the video `track_sid` of the call we're in on `view`, a video
    /// texture the platform made, replacing what it showed. `sizes` hears
    /// its frames' size whenever it changes, and ends at once when there's
    /// no such view, or no call.
    #[frb(sync)]
    pub fn show_video(&self, view: u64, track_sid: String, sizes: StreamSink<VideoSize>) {
        let _runtime = RUNTIME.enter();
        let Some(shown) = crate::video::get(view) else { return };
        let call = match ACTIVE.lock().unwrap().as_ref() {
            Some(active) => active.call.clone(),
            None => return,
        };
        // The old video goes first, so its frames don't land after the new one's.
        shown.watching.lock().unwrap().take();
        let target = Arc::downgrade(&shown);
        let mut size: Option<VideoSize> = None;
        let watching = call.watch_video(&track_sid, move |frame| {
            let now = VideoSize {
                width: frame.width,
                height: frame.height,
                rotation: frame.rotation,
            };
            if size != Some(now) {
                size = Some(now);
                let _ = sizes.add(now);
            }
            if let Some(view) = target.upgrade() {
                view.frame(frame);
            }
        });
        *shown.watching.lock().unwrap() = Some(crate::video::Shown::Call(watching));
    }

    /// `view` is shown `height` pixels tall now, so a camera on it comes
    /// at the size that's sharp there and no bigger.
    #[frb(sync)]
    pub fn video_shown_at(&self, view: u64, height: u32) {
        let _runtime = RUNTIME.enter();
        let Some(shown) = crate::video::get(view) else { return };
        let watching = shown.watching.lock().unwrap();
        if let Some(crate::video::Shown::Call(watching)) = watching.as_ref() {
            watching.show_at(height);
        }
    }

    /// Sends our camera in the call, or takes it out. It has to be filming,
    /// with [crate::api::camera::start_camera] or Android's own.
    pub async fn set_camera(&self, sending: bool) -> anyhow::Result<()> {
        let call = match ACTIVE.lock().unwrap().as_ref() {
            Some(active) => active.call.clone(),
            None => anyhow::bail!("Not in a call"),
        };
        on_runtime(async move {
            if sending {
                call.send_camera(&crate::video::CAMERA).await?;
            } else {
                call.stop_camera().await;
            }
            anyhow::Ok(())
        })
        .await
    }

    /// Shares our screen in the call, or takes it out. It has to be
    /// captured, with [crate::api::screen::capture_screen] or Android's own.
    pub async fn set_screen(&self, sharing: bool) -> anyhow::Result<()> {
        let call = match ACTIVE.lock().unwrap().as_ref() {
            Some(active) => active.call.clone(),
            None => anyhow::bail!("Not in a call"),
        };
        on_runtime(async move {
            if sharing {
                call.share_screen(&crate::video::SCREEN).await?;
            } else {
                call.stop_screen().await;
                call.stop_screen_sound().await;
            }
            anyhow::Ok(())
        })
        .await
    }

    /// Sends `sound` with our screen in the call, in place of any sent: on
    /// Linux any app's, on Android all of the phone's, which the app
    /// records itself once this is listening.
    pub async fn set_screen_sound(&self, sound: crate::api::screen::ScreenSound) -> anyhow::Result<()> {
        let call = match ACTIVE.lock().unwrap().as_ref() {
            Some(active) => active.call.clone(),
            None => anyhow::bail!("Not in a call"),
        };
        on_runtime(async move {
            #[cfg(target_os = "linux")]
            {
                use crate::api::screen::ScreenSound;
                use miscord_core::audio_devices::AppSound;
                let which = match sound {
                    ScreenSound::None => None,
                    ScreenSound::Everything => Some(AppSound::Everything),
                    ScreenSound::App { name } => Some(AppSound::App(name)),
                };
                call.share_screen_sound(which).await?;
            }
            #[cfg(target_os = "android")]
            match sound {
                crate::api::screen::ScreenSound::None => call.stop_screen_sound().await,
                crate::api::screen::ScreenSound::Everything => {
                    let (frames, listening) = crate::screen_sound::listen();
                    call.share_sound(frames, Box::new(listening)).await?;
                }
                crate::api::screen::ScreenSound::App { .. } => {
                    call.stop_screen_sound().await;
                    anyhow::bail!("Only all of the phone's sound can be shared");
                }
            }
            #[cfg(not(any(target_os = "linux", target_os = "android")))]
            {
                call.stop_screen_sound().await;
                if sound != crate::api::screen::ScreenSound::None {
                    anyhow::bail!("Sound can't be shared on this device yet");
                }
            }
            anyhow::Ok(())
        })
        .await
    }

    /// `view` stops showing its video.
    #[frb(sync)]
    pub fn hide_video(&self, view: u64) {
        let _runtime = RUNTIME.enter();
        if let Some(view) = crate::video::get(view) {
            view.watching.lock().unwrap().take();
        }
    }

    /// Joins the call in `room_id`, leaving any other first, and streams
    /// its state until it ends. `video` says we mean to see each other: a
    /// DM's ring tells the others it's a video call. `alongside` joins
    /// beside another of our devices in it, which stays, where otherwise
    /// the call moves here.
    #[frb(sync)]
    #[allow(clippy::too_many_arguments)]
    pub fn join_call(
        &self,
        room_id: String,
        settings: VoiceSettings,
        muted: bool,
        deafened: bool,
        people: Vec<PersonVolume>,
        video: bool,
        alongside: bool,
        sink: StreamSink<CallState>,
    ) {
        let session = self.session();
        let generation = GENERATION.fetch_add(1, Ordering::SeqCst) + 1;
        let previous = ACTIVE.lock().unwrap().take();
        RUNTIME.spawn(async move {
            if let Some(previous) = previous {
                hang_up(previous).await;
            }
            let _ = sink.add(CallState {
                room_id: room_id.clone(),
                phase: CallPhase::Connecting,
                message: None,
                encrypted: false,
                audio: false,
                muted,
                deafened,
                speaking: false,
                participants: Vec::new(),
                videos: Vec::new(),
                camera: false,
                screen: false,
                hands: Vec::new(),
                reactions: Vec::new(),
                hand_raised: false,
                stage: None,
                speaking_only: false,
            });
            let people = people.into_iter().map(|p| (p.user_id.clone(), p)).collect();
            let active = match connect(session, &room_id, settings, muted, deafened, people, &sink, video, alongside).await {
                Ok(active) => active,
                Err(e) => return ended(&sink, &room_id, CallPhase::Failed, Some(e)),
            };
            // Left, or joined elsewhere, while this was connecting.
            if let Some(active) = keep(active, generation) {
                hang_up(active).await;
            }
        });
    }

    /// Whether we're in the call in `room_id` on another of our devices, as
    /// when the phone took over the call while the desktop restarted.
    pub async fn in_call_elsewhere(&self, room_id: String) -> bool {
        let session = self.session();
        on_runtime(async move { session.in_call_elsewhere(&room_id).await }).await
    }

    /// Raises our hand in the call we're in, or lowers it, as Element Call
    /// does, so it shows there too.
    pub async fn set_call_hand(&self, raised: bool) -> anyhow::Result<()> {
        let Some(call) = active_call() else { return Ok(()) };
        Ok(on_runtime(async move { call.set_hand(raised).await }).await?)
    }

    /// Brings `user_id` up on the stage of the call we're in, or sends them
    /// back to the audience; moderators only. Their hand comes down on
    /// their own Miscord as they see themselves on stage.
    pub async fn set_call_speaker(&self, user_id: String, speaking: bool) -> anyhow::Result<()> {
        let Some(call) = active_call() else { return Ok(()) };
        Ok(on_runtime(async move { call.set_speaker(&user_id, speaking).await }).await?)
    }

    /// The last 30 seconds of `participant`'s screen, which we're watching,
    /// as an MP4 with its sound.
    pub async fn clip_stream(&self, participant: String) -> anyhow::Result<Vec<u8>> {
        let Some(call) = active_call() else { anyhow::bail!("not in a call") };
        Ok(on_runtime(async move { call.clip(&participant).await }).await?)
    }

    /// Sends a reaction to the call we're in, as Element Call does: an
    /// `emoji`, and its `name` there ("clapping") or "generic". False while
    /// our last one still shows.
    pub async fn call_react(&self, emoji: String, name: String) -> anyhow::Result<bool> {
        let Some(call) = active_call() else { return Ok(false) };
        Ok(on_runtime(async move { call.react(&emoji, &name).await }).await?)
    }

    /// Leaves the call we're in.
    pub async fn leave_call(&self) {
        GENERATION.fetch_add(1, Ordering::SeqCst);
        let active = ACTIVE.lock().unwrap().take();
        if let Some(active) = active {
            on_runtime(hang_up(active)).await;
        }
    }

    /// Mutes our microphone in the call.
    #[frb(sync)]
    pub fn set_call_muted(&self, muted: bool) {
        set_muted(muted);
    }

    /// Plays a soundboard clip, mono `samples` at `rate`, to everyone in
    /// the call and to us; false when it can't be (muted, deafened, no
    /// microphone, or not in a call). An `entrance` sound plays muted or
    /// deafened too, where it can without opening the microphone.
    #[frb(sync)]
    pub fn play_call_clip(&self, samples: Vec<i16>, rate: u32, entrance: bool) -> bool {
        let guard = ACTIVE.lock().unwrap();
        let Some(active) = guard.as_ref() else { return false };
        if (active.muted || active.deafened) && !entrance {
            return false;
        }
        #[cfg(voice)]
        if let Some(audio) = &active.audio {
            return audio.play_clip(&samples, rate, entrance);
        }
        let _ = (samples, rate, entrance);
        false
    }

    /// Plays a sound to us only, mono `samples` at `rate`, over the call
    /// we're in (not while deafened): a hand going up, or a reaction.
    #[frb(sync)]
    pub fn play_call_sound(&self, samples: Vec<i16>, rate: u32) {
        #[cfg(voice)]
        if let Some(audio) = ACTIVE.lock().unwrap().as_ref().and_then(|a| a.audio.as_ref()) {
            audio.mixer.lock().unwrap().clip(&miscord_core::audio::resample(&samples, rate));
        }
        #[cfg(not(voice))]
        let _ = (samples, rate);
    }

    /// Stops our soundboard clips, for everyone.
    #[frb(sync)]
    pub fn stop_call_clips(&self) {
        #[cfg(voice)]
        if let Some(audio) = ACTIVE.lock().unwrap().as_ref().and_then(|a| a.audio.as_ref()) {
            audio.stop_clips();
        }
    }

    /// Deafens: nobody is heard, and our microphone is off too.
    #[frb(sync)]
    pub fn set_call_deafened(&self, deafened: bool) {
        set_deafened(deafened);
    }

    /// How loud `person` is for us, in the call now and when they come back.
    #[frb(sync)]
    pub fn set_person_volume(&self, person: PersonVolume) {
        // LiveKit's track muting spawns onto Tokio, and this is called from Dart's thread.
        let _runtime = RUNTIME.enter();
        if let Some(active) = ACTIVE.lock().unwrap().as_mut() {
            #[cfg(voice)]
            if let Some(audio) = &active.audio {
                let mut mixer = audio.mixer.lock().unwrap();
                mixer.set_gain(&person.user_id, person.volume);
                mixer.set_muted(&person.user_id, person.muted);
                mixer.set_screen_gain(&person.user_id, person.screen_volume);
                mixer.set_board_muted(&person.user_id, person.board_muted);
            }
            active.people.insert(person.user_id.clone(), person);
        }
    }

    /// Changes the sound settings in the call; a new device restarts the sound.
    pub async fn set_call_voice_settings(&self, settings: VoiceSettings) {
        let restart = {
            let mut guard = ACTIVE.lock().unwrap();
            let Some(active) = guard.as_mut() else { return };
            // Music mode is sent differently too: republished.
            let devices_changed = active.settings.input_device != settings.input_device
                || active.settings.output_device != settings.output_device
                || active.settings.music_mode != settings.music_mode;
            #[cfg(voice)]
            if let Some(audio) = &active.audio {
                let muted = active.muted || active.deafened;
                *audio.input.lock().unwrap() = settings.input(muted);
                let mut mixer = audio.mixer.lock().unwrap();
                mixer.volume = settings.output_volume.clamp(0.0, 2.0);
                mixer.sounds = settings.sounds;
                mixer.boards = settings.soundboards;
            }
            active.call.set_clipping(settings.clips);
            active.settings = settings.clone();
            devices_changed
        };
        #[cfg(voice)]
        if restart {
            on_runtime(async move {
                let (call, old, muted, deafened, people) = {
                    let mut guard = ACTIVE.lock().unwrap();
                    let Some(active) = guard.as_mut() else { return };
                    (
                        active.call.clone(),
                        active.audio.take(),
                        active.muted || active.held,
                        active.deafened,
                        active.people.clone(),
                    )
                };
                if let Some(old) = old {
                    old.stop(&call).await;
                }
                let started = start_audio(&call, &settings, muted, deafened, &people).await;
                let mut guard = ACTIVE.lock().unwrap();
                let Some(active) = guard.as_mut() else { return };
                // Still the same call.
                if !Arc::ptr_eq(&active.call, &call) {
                    return;
                }
                match started {
                    Ok(audio) => {
                        active.audio_error = no_microphone(&audio);
                        active.audio = Some(audio);
                    }
                    Err(e) => active.audio_error = Some(format!("No sound: {e}")),
                }
            })
            .await;
        }
        #[cfg(not(voice))]
        let _ = restart;
    }
}

/// The ringtone playing, while a call rings us.
#[cfg(voice)]
static RINGTONE: Mutex<Option<miscord_core::audio_devices::Running>> = Mutex::new(None);

/// Plays the ringtone through the default speakers, or stops it. Phones
/// play their own.
#[frb(sync)]
pub fn play_ringtone(ringing: bool) -> anyhow::Result<()> {
    #[cfg(voice)]
    {
        let mut playing = RINGTONE.lock().unwrap();
        if !ringing {
            playing.take();
        } else if playing.is_none() {
            let mut ringtone = miscord_core::audio::Ringtone::default();
            *playing = Some(miscord_core::audio_devices::play(None, move || {
                miscord_core::audio::to_stereo(&ringtone.next_frame())
            })?);
        }
    }
    #[cfg(not(voice))]
    let _ = ringing;
    Ok(())
}

/// Plays Miscord's sounds in `scheme` (`classic`, `soft`, `crisp`, `retro`
/// or `silent`) from now on.
#[frb(sync)]
pub fn set_sound_scheme(scheme: String) {
    miscord_core::sound_schemes::set_scheme(miscord_core::sound_schemes::Scheme::from_name(&scheme));
}

/// Plays `wav` (one of [`own_sound_file`]'s) for `sound` (`message`,
/// `mention`, `ringing`, `joined`, `left`, `muted`, `unmuted`, `deafened` or
/// `undeafened`) whatever the scheme, or the scheme's again with None.
#[frb(sync)]
pub fn set_own_sound(sound: String, wav: Option<Vec<u8>>) -> anyhow::Result<()> {
    use miscord_core::sound_schemes::{Sound, set_own};
    let sound = Sound::from_name(&sound).ok_or_else(|| anyhow::anyhow!("no sound called {sound}"))?;
    let samples = match wav {
        Some(wav) => Some(miscord_core::own_sounds::decode(wav, Some("wav"))?),
        None => None,
    };
    set_own(sound, samples);
    Ok(())
}

/// `data`, a sound file of the user's (MP3, Ogg, FLAC, WAV or M4A), as a
/// short WAV for [`set_own_sound`], cut to five seconds.
pub async fn own_sound_file(data: Vec<u8>, filename: String) -> anyhow::Result<Vec<u8>> {
    tokio::task::spawn_blocking(move || {
        let extension = filename.rsplit_once('.').map(|(_, e)| e.to_ascii_lowercase());
        let samples = miscord_core::own_sounds::decode(data, extension.as_deref())?;
        anyhow::ensure!(!samples.is_empty(), "no sound in that file");
        Ok(miscord_core::own_sounds::wav(&samples))
    })
    .await?
}

/// `sound` as a WAV: as it plays now, or as `scheme` makes it. Empty where
/// it's silent.
#[frb(sync)]
pub fn sound_wav(sound: String, scheme: Option<String>) -> Vec<u8> {
    use miscord_core::sound_schemes::{Scheme, Sound, made, samples};
    let Some(sound) = Sound::from_name(&sound) else {
        return Vec::new();
    };
    let samples = match scheme {
        Some(scheme) => made(Scheme::from_name(&scheme), sound),
        None => samples(sound),
    };
    if samples.is_empty() { Vec::new() } else { miscord_core::own_sounds::wav(&samples) }
}

/// The preview playing, and which one it is, so an older one's timer
/// leaves a newer one be.
#[cfg(voice)]
static PREVIEW: Mutex<(u64, Option<miscord_core::audio_devices::Running>)> = Mutex::new((0, None));

/// Plays `sound` through the default speakers once, as it plays now or as
/// `scheme` makes it, over any preview still playing.
#[frb(sync)]
pub fn preview_sound(sound: String, scheme: Option<String>) -> anyhow::Result<()> {
    #[cfg(voice)]
    {
        use miscord_core::sound_schemes::{Scheme, Sound, made, samples};
        let sound = Sound::from_name(&sound).ok_or_else(|| anyhow::anyhow!("no sound called {sound}"))?;
        let samples = match scheme {
            Some(scheme) => made(Scheme::from_name(&scheme), sound),
            None => samples(sound),
        };
        let mut preview = PREVIEW.lock().unwrap();
        preview.1.take();
        if samples.is_empty() {
            return Ok(());
        }
        let length = Duration::from_millis(samples.len() as u64 * 1000 / u64::from(miscord_core::audio::RATE));
        let mut at = 0;
        let running = miscord_core::audio_devices::play(None, move || {
            let frame: [i16; miscord_core::audio::FRAME] =
                std::array::from_fn(|i| samples.get(at + i).copied().unwrap_or(0));
            at += miscord_core::audio::FRAME;
            miscord_core::audio::to_stereo(&frame)
        })?;
        preview.0 += 1;
        let which = preview.0;
        preview.1 = Some(running);
        std::thread::spawn(move || {
            std::thread::sleep(length + Duration::from_millis(300));
            let mut preview = PREVIEW.lock().unwrap();
            if preview.0 == which {
                preview.1.take();
            }
        });
    }
    #[cfg(not(voice))]
    let _ = (sound, scheme);
    Ok(())
}

/// The push-to-talk key went down or up, in a call or the mic test.
#[frb(sync)]
pub fn set_push_to_talk(talking: bool) {
    miscord_core::audio::set_talking(talking);
}

/// The microphones and speakers there are.
pub async fn audio_devices() -> anyhow::Result<AudioDevices> {
    #[cfg(voice)]
    {
        let found = tokio::task::spawn_blocking(miscord_core::audio_devices::devices).await??;
        let convert = |d: Vec<miscord_core::audio_devices::Device>| {
            d.into_iter().map(|d| AudioDevice { id: d.id, name: d.name }).collect()
        };
        Ok(AudioDevices {
            inputs: convert(found.inputs),
            outputs: convert(found.outputs),
            default_input: found.default_input,
            default_output: found.default_output,
        })
    }
    #[cfg(not(voice))]
    Ok(AudioDevices::default())
}

/// Trying the microphone in the settings.
#[frb(opaque)]
pub struct MicTest {
    #[cfg(voice)]
    inner: Mutex<Option<miscord_core::calls::MicTest>>,
}

impl MicTest {
    /// Starts listening with `settings`; with `loopback`, you hear
    /// yourself as the others would.
    #[frb(sync)]
    pub fn start(settings: VoiceSettings, loopback: bool) -> anyhow::Result<MicTest> {
        #[cfg(voice)]
        {
            let test = miscord_core::calls::MicTest::start(
                settings.input_device.as_deref(),
                settings.output_device.as_deref(),
                loopback,
                settings.input(false),
            )?;
            Ok(MicTest {
                inner: Mutex::new(Some(test)),
            })
        }
        #[cfg(not(voice))]
        {
            let _ = (settings, loopback);
            anyhow::bail!("Voice isn't available on this device yet")
        }
    }

    /// Stream the microphone's level, twenty times a second, until it stops.
    #[frb(sync)]
    pub fn levels(&self, sink: StreamSink<MicLevel>) {
        #[cfg(voice)]
        if let Some(test) = self.inner.lock().unwrap().as_ref() {
            let mut level = test.level.clone();
            RUNTIME.spawn(async move {
                let mut tick = tokio::time::interval(Duration::from_millis(50));
                let mut sent: Option<(f32, bool)> = None;
                loop {
                    tick.tick().await;
                    if level.has_changed().is_err() {
                        break;
                    }
                    let mut now: MicLevel = (*level.borrow_and_update()).into();
                    // Whole decibels, and only when they've moved: the meter
                    // shows no more, and the settings don't hear of silence.
                    now.dbfs = now.dbfs.round();
                    if sent == Some((now.dbfs, now.speaking)) {
                        continue;
                    }
                    sent = Some((now.dbfs, now.speaking));
                    if sink.add(now).is_err() {
                        break;
                    }
                }
            });
        }
        #[cfg(not(voice))]
        let _ = sink;
    }

    /// Hear the difference as settings change.
    #[frb(sync)]
    pub fn set_settings(&self, settings: VoiceSettings) {
        #[cfg(voice)]
        if let Some(test) = self.inner.lock().unwrap().as_ref() {
            *test.input.lock().unwrap() = settings.input(false);
        }
        #[cfg(not(voice))]
        let _ = settings;
    }

    /// Stops listening.
    #[frb(sync)]
    pub fn stop(&self) {
        #[cfg(voice)]
        self.inner.lock().unwrap().take();
    }
}
