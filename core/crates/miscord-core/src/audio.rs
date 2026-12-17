//! What happens to sound between the microphone and the call, and between
//! the call and the speakers. Calls carry 48 kHz mono in 10 ms frames,
//! which is also what RNNoise works in.
//!
//! On the way out: WebRTC's echo canceller, which hears what the speakers
//! play and takes it back out of the microphone, and its automatic gain;
//! then a high-pass filter (rumble, desk knocks, breath pops), RNNoise
//! against background noise, input volume, then a gate that only
//! lets speech through, by voice detection or a threshold, opening and
//! closing with short fades so it never clicks. On the way in: each
//! person's own volume, the output volume, and a soft limiter so loud
//! moments don't crackle. Short chimes for joining, leaving, muting and
//! deafening are mixed in over the call.

use std::collections::{HashMap, HashSet, VecDeque};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};

use livekit::webrtc::native::apm::AudioProcessingModule;
use nnnoiseless::DenoiseState;

/// Samples a second.
pub const RATE: u32 = 48_000;
/// Samples in a 10 ms frame.
pub const FRAME: usize = 480;

/// When the microphone counts as speaking.
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Sensitivity {
    /// RNNoise's voice detection decides.
    Auto,
    /// Louder than this many dBFS (−100 to 0).
    Threshold(f32),
    /// While the push-to-talk key is held: [`set_talking`].
    PushToTalk,
}

/// Samples in 10 ms of stereo, left and right in turn.
pub const STEREO: usize = FRAME * 2;

/// 10 ms of stereo, left and right in turn.
pub type StereoFrame = [i16; STEREO];

/// `frame` in both ears.
pub fn to_stereo(frame: &[i16; FRAME]) -> StereoFrame {
    std::array::from_fn(|i| frame[i / 2])
}

/// `frame` folded to one channel.
pub fn to_mono(frame: &StereoFrame) -> [i16; FRAME] {
    std::array::from_fn(|i| ((i32::from(frame[2 * i]) + i32::from(frame[2 * i + 1])) / 2) as i16)
}

/// How the microphone is treated.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct InputSettings {
    /// Input volume: 1 is as it comes, up to 2.
    pub gain: f32,
    pub noise_suppression: bool,
    pub high_pass: bool,
    pub sensitivity: Sensitivity,
    /// Takes what the speakers play back out of the microphone. On
    /// Android the phone does it.
    pub echo_cancellation: bool,
    /// Evens out a quiet or loud microphone.
    pub auto_gain: bool,
    /// Muted: nothing goes out, though the meter still moves.
    pub muted: bool,
    /// Music mode: the microphone as it is, for an instrument or a game's
    /// sound. No noise suppression, filter, echo cancellation, automatic
    /// gain or gate (push to talk still holds), and sent without pauses
    /// for silence at [`crate::call_quality::MUSIC_KBPS`] or better.
    pub music: bool,
}

/// The push-to-talk key is held: one keyboard, whichever microphone is on.
static TALKING: AtomicBool = AtomicBool::new(false);

/// The push-to-talk key went down or up.
pub fn set_talking(talking: bool) {
    TALKING.store(talking, Ordering::SeqCst);
}

impl Default for InputSettings {
    fn default() -> Self {
        Self {
            gain: 1.0,
            noise_suppression: true,
            high_pass: true,
            sensitivity: Sensitivity::Auto,
            echo_cancellation: true,
            auto_gain: false,
            muted: false,
            music: false,
        }
    }
}

/// What a frame of microphone sounded like, for the meter.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Level {
    /// Loudness after processing, in dBFS (−100 for silence).
    pub dbfs: f32,
    /// The gate let it through: it's speech, as far as we can tell.
    pub speaking: bool,
}

/// A second-order high-pass filter (RBJ biquad).
#[derive(Debug, Clone)]
struct HighPass {
    b: [f32; 3],
    a: [f32; 2],
    x: [f32; 2],
    y: [f32; 2],
}

impl HighPass {
    fn new(cutoff: f32) -> Self {
        let w = std::f32::consts::TAU * cutoff / RATE as f32;
        let alpha = w.sin() / (2.0 * std::f32::consts::FRAC_1_SQRT_2);
        let cos = w.cos();
        let a0 = 1.0 + alpha;
        Self {
            b: [(1.0 + cos) / 2.0 / a0, -(1.0 + cos) / a0, (1.0 + cos) / 2.0 / a0],
            a: [-2.0 * cos / a0, (1.0 - alpha) / a0],
            x: [0.0; 2],
            y: [0.0; 2],
        }
    }

    fn process(&mut self, samples: &mut [f32]) {
        for s in samples {
            let x = *s;
            let y = self.b[0] * x + self.b[1] * self.x[0] + self.b[2] * self.x[1]
                - self.a[0] * self.y[0]
                - self.a[1] * self.y[1];
            self.x = [x, self.x[0]];
            self.y = [y, self.y[0]];
            *s = y;
        }
    }
}

/// Loudness of `samples` (scaled to ±32768) in dBFS.
pub fn dbfs(samples: &[f32]) -> f32 {
    if samples.is_empty() {
        return -100.0;
    }
    let mean = samples.iter().map(|s| (s / 32768.0).powi(2)).sum::<f32>() / samples.len() as f32;
    if mean <= 1e-10 {
        -100.0
    } else {
        (10.0 * mean.log10()).max(-100.0)
    }
}

/// Keeps peaks under full scale smoothly instead of clipping them.
fn soft_limit(sample: f32) -> f32 {
    const KNEE: f32 = 0.8 * 32768.0;
    let magnitude = sample.abs();
    if magnitude <= KNEE {
        return sample;
    }
    let room = 32767.0 - KNEE;
    let over = (magnitude - KNEE) / room;
    sample.signum() * (KNEE + room * over.tanh())
}

/// Roughly how long after the mixer hands a frame to the speakers the
/// microphone hears it: the speakers' buffer and the microphone's. The
/// echo canceller finds the exact delay itself; this is where it starts.
const ECHO_DELAY_MS: i32 = 40;

/// WebRTC's echo canceller and automatic gain. It's shared between the
/// speakers, which tell it what they play, and the microphone, whose sound
/// it cleans before the rest of [`InputProcessor`].
#[derive(Default)]
pub struct Webrtc {
    apm: Option<AudioProcessingModule>,
    /// What `apm` was made to do: echo cancellation, automatic gain.
    made_for: (bool, bool),
}

impl Webrtc {
    /// Cleans a frame from the microphone, doing what `settings` ask.
    pub fn capture(&mut self, frame: &mut [i16; FRAME], settings: &InputSettings) {
        // The phone cancels echo itself, in the voice call it records as.
        let echo = settings.echo_cancellation && !settings.music && !cfg!(target_os = "android");
        let wanted = (echo, settings.auto_gain && !settings.music);
        if wanted != self.made_for || (self.apm.is_none() && wanted != (false, false)) {
            self.apm = (wanted != (false, false)).then(|| AudioProcessingModule::new(wanted.0, wanted.1, false, false));
            self.made_for = wanted;
        }
        let Some(apm) = &mut self.apm else { return };
        let _ = apm.set_stream_delay_ms(ECHO_DELAY_MS);
        let _ = apm.process_stream(frame, RATE as i32, 1);
    }

    /// Hears a frame the speakers are about to play, to cancel it.
    pub fn render(&mut self, frame: &[i16; FRAME]) {
        if !self.made_for.0 {
            return;
        }
        if let Some(apm) = &mut self.apm {
            let mut copy = *frame;
            let _ = apm.process_reverse_stream(&mut copy, RATE as i32, 1);
        }
    }
}

/// The microphone's processing, frame by frame.
pub struct InputProcessor {
    pub settings: InputSettings,
    high_pass: HighPass,
    denoise: Box<DenoiseState<'static>>,
    /// The gate's gain now, eased towards open (1) or closed (0).
    gate: f32,
    /// Frames the gate stays open after speech stops, so word endings aren't cut.
    hold: u32,
}

/// How many frames the gate stays open after the last speech: 300 ms.
const HOLD_FRAMES: u32 = 30;
/// And after the push-to-talk key is let go: 200 ms, as in Discord, so
/// the last word isn't cut off.
const RELEASE_FRAMES: u32 = 20;
/// RNNoise's voice probability that counts as speech.
const VOICE: f32 = 0.6;

impl InputProcessor {
    pub fn new(settings: InputSettings) -> Self {
        Self {
            settings,
            high_pass: HighPass::new(80.0),
            denoise: DenoiseState::new(),
            gate: 0.0,
            hold: 0,
        }
    }

    /// Processes 10 ms of stereo in place for music mode (samples scaled to
    /// ±32768), ready to send: only the volume, the gate for muting and
    /// push to talk, and the limiter. The meter hears both sides together.
    pub fn process_stereo(&mut self, frame: &mut [f32; STEREO]) -> Level {
        for s in frame.iter_mut() {
            *s *= self.settings.gain;
        }
        let mono: [f32; FRAME] = std::array::from_fn(|i| (frame[2 * i] + frame[2 * i + 1]) / 2.0);
        let level = dbfs(&mono);
        let (loud, hold) = match self.settings.sensitivity {
            Sensitivity::PushToTalk => (TALKING.load(Ordering::SeqCst), RELEASE_FRAMES),
            _ => (true, HOLD_FRAMES),
        };
        if loud {
            self.hold = hold;
        } else {
            self.hold = self.hold.saturating_sub(1);
        }
        let open = self.hold > 0 && !self.settings.muted;
        let target = if open { 1.0 } else { 0.0 };
        let step = 1.0 / (RATE as f32 * 0.005);
        for pair in frame.chunks_mut(2) {
            self.gate += (target - self.gate).clamp(-step, step);
            for s in pair {
                *s = soft_limit(*s * self.gate);
            }
        }
        Level {
            dbfs: level,
            speaking: open,
        }
    }

    /// Processes one 10 ms frame in place (samples scaled to ±32768),
    /// ready to send.
    pub fn process(&mut self, frame: &mut [f32; FRAME]) -> Level {
        let music = self.settings.music;
        if self.settings.high_pass && !music {
            self.high_pass.process(frame);
        }
        // RNNoise also judges whether it's speech, which Auto needs.
        let mut voice = 0.0;
        if !music && (self.settings.noise_suppression || self.settings.sensitivity == Sensitivity::Auto) {
            let mut out = [0f32; FRAME];
            voice = self.denoise.process_frame(&mut out, frame);
            if self.settings.noise_suppression {
                *frame = out;
            }
        }
        for s in frame.iter_mut() {
            *s *= self.settings.gain;
        }
        let level = dbfs(frame);
        let (loud, hold) = match self.settings.sensitivity {
            // Music's quiet passages are music too.
            Sensitivity::Auto | Sensitivity::Threshold(_) if music => (true, HOLD_FRAMES),
            Sensitivity::Auto => (voice >= VOICE, HOLD_FRAMES),
            Sensitivity::Threshold(threshold) => (level >= threshold, HOLD_FRAMES),
            Sensitivity::PushToTalk => (TALKING.load(Ordering::SeqCst), RELEASE_FRAMES),
        };
        if loud {
            self.hold = hold;
        } else {
            self.hold = self.hold.saturating_sub(1);
        }
        let open = self.hold > 0 && !self.settings.muted;
        // A 5 ms fade either way: an instant change clicks.
        let target = if open { 1.0 } else { 0.0 };
        let step = 1.0 / (RATE as f32 * 0.005);
        for s in frame.iter_mut() {
            self.gate += (target - self.gate).clamp(-step, step);
            *s = soft_limit(*s * self.gate);
        }
        Level {
            dbfs: level,
            speaking: open,
        }
    }
}

/// One participant's sound waiting to be played.
type Queue = VecDeque<i16>;

/// The longest a queue of soundboard clips gets, in samples: a few played
/// together, not a minute of them piled up.
pub const MAX_CLIPS: usize = 10 * RATE as usize;

/// Mixes `samples` into `queue` from its front, over what's there, and
/// past its end.
pub fn overlay(queue: &mut Queue, samples: &[i16]) {
    for (queued, s) in queue.iter_mut().zip(samples) {
        *queued = queued.saturating_add(*s);
    }
    let extra = samples.len().saturating_sub(queue.len());
    queue.extend(&samples[samples.len() - extra..]);
    queue.truncate(MAX_CLIPS);
}

/// Mono samples at `rate` turned into the call's [`RATE`], by drawing
/// straight lines between them: plenty for short sound effects.
pub fn resample(samples: &[i16], rate: u32) -> Vec<i16> {
    if rate == RATE || samples.is_empty() || rate == 0 {
        return samples.to_vec();
    }
    let step = rate as f64 / RATE as f64;
    let len = ((samples.len() as f64) / step) as usize;
    (0..len)
        .map(|i| {
            let at = i as f64 * step;
            let j = at as usize;
            let next = samples.get(j + 1).copied().unwrap_or(samples[j]);
            let frac = at - j as f64;
            (f64::from(samples[j]) * (1.0 - frac) + f64::from(next) * frac) as i16
        })
        .collect()
}

/// How loud one person is wanted, whichever of their devices they're on.
#[derive(Debug, Clone, Copy)]
struct Person {
    gain: f32,
    muted: bool,
    /// Their screen's sound, apart from their voice, as Discord's stream volume.
    screen_gain: f32,
    /// Their soundboard's clips aren't played to us.
    board_muted: bool,
}

impl Default for Person {
    fn default() -> Self {
        Self {
            gain: 1.0,
            muted: false,
            screen_gain: 1.0,
            board_muted: false,
        }
    }
}

/// What a screen's sound is queued under: its participant's, marked.
const SCREEN: &str = "#screen";

/// The participant whose screen's sound `queue` is, if it is one.
pub fn screen_of(queue: &str) -> Option<&str> {
    queue.strip_suffix(SCREEN)
}

/// The queue a participant's screen's sound goes in.
pub fn screen_queue(participant: &str) -> String {
    format!("{participant}{SCREEN}")
}

/// What someone's soundboard clips are queued under, when they come on a
/// track of their own: their participant's, marked.
const BOARD: &str = "#board";

/// The participant whose soundboard `queue` is, if it is one.
pub fn board_of(queue: &str) -> Option<&str> {
    queue.strip_suffix(BOARD)
}

/// The queue a participant's soundboard goes in.
pub fn board_queue(participant: &str) -> String {
    format!("{participant}{BOARD}")
}

/// What a soundboard's own track is called. Element Call plays only
/// microphones and screens' sound, so it's sent this way only when everyone
/// in the call is on Miscord, and mixed into the microphone otherwise.
pub const BOARD_TRACK: &str = "soundboard";

/// Whose screens are being watched, by participant, and by how many views:
/// their sound is only heard then, as Discord plays a stream's sound only
/// to those watching it.
#[derive(Debug, Default, Clone)]
pub struct WatchedScreens(Arc<Mutex<HashMap<String, usize>>>);

impl WatchedScreens {
    pub fn add(&self, participant: &str) {
        *self.0.lock().unwrap().entry(participant.to_owned()).or_default() += 1;
    }

    pub fn remove(&self, participant: &str) {
        let mut watched = self.0.lock().unwrap();
        if let Some(n) = watched.get_mut(participant) {
            *n -= 1;
            if *n == 0 {
                watched.remove(participant);
            }
        }
    }

    pub fn contains(&self, participant: &str) -> bool {
        self.0.lock().unwrap().contains_key(participant)
    }
}

/// At most this much of anyone is buffered: 200 ms. Beyond it the oldest
/// goes, so a hiccup doesn't leave them lagging behind.
const MAX_QUEUED: usize = FRAME * 20;

/// The person behind a participant: `@user:server:DEVICE` is `@user:server`.
/// Anything else is its own person.
pub fn user_of(participant: &str) -> &str {
    match participant.rfind(':') {
        Some(i) if participant.starts_with('@') && participant[..i].contains(':') => &participant[..i],
        _ => participant,
    }
}

/// A chime for something that happened in the call.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Cue {
    /// We, or someone else, joined.
    Joined,
    /// We, or someone else, left.
    Left,
    Muted,
    Unmuted,
    Deafened,
    Undeafened,
}

impl Cue {
    /// Its notes: each one's pitch (Hz) and when it starts (ms).
    fn notes(self) -> &'static [(f32, u32)] {
        // Rising for coming in and turning on, falling for the opposite;
        // deafening an octave lower than muting.
        match self {
            Self::Joined => &[(659.3, 0), (987.8, 90)],
            Self::Left => &[(987.8, 0), (659.3, 90)],
            Self::Unmuted => &[(880.0, 0), (1174.7, 60)],
            Self::Muted => &[(1174.7, 0), (880.0, 60)],
            Self::Undeafened => &[(440.0, 0), (587.3, 60)],
            Self::Deafened => &[(587.3, 0), (440.0, 60)],
        }
    }

    /// The chime's samples: soft bell-like notes that start and end at
    /// silence, so they never click.
    pub fn samples(self) -> Vec<i16> {
        const LENGTH: f32 = 0.22;
        let notes = self.notes();
        let end = notes.iter().map(|&(_, ms)| ms).max().unwrap_or(0) as f32 / 1000.0 + LENGTH;
        let mut out = vec![0i16; (end * RATE as f32) as usize];
        for &(hz, ms) in notes {
            let start = (ms as f32 / 1000.0 * RATE as f32) as usize;
            for (o, n) in out[start..].iter_mut().zip(Self::note(hz, LENGTH)) {
                *o = o.saturating_add(n);
            }
        }
        out
    }

    /// One bell-like note `length` seconds long, fading to silence.
    fn note(hz: f32, length: f32) -> Vec<i16> {
        const ATTACK: f32 = 0.004;
        const LOUDNESS: f32 = 6_000.0;
        let rate = RATE as f32;
        (0..(length * rate) as usize)
            .map(|i| {
                let t = i as f32 / rate;
                let attack = (t / ATTACK).min(1.0);
                // Dies away, then fades to nothing by the note's end.
                let decay = (-t * 18.0 * 0.22 / length).exp() * (1.0 - t / length);
                let phase = std::f32::consts::TAU * hz * t;
                // A touch of the octave makes it a chime, not a beep.
                let tone = phase.sin() + 0.25 * (2.0 * phase).sin();
                (tone * attack * decay * LOUDNESS) as i16
            })
            .collect()
    }
}

/// A call ringing: a rising three-note chime, twice, then a pause, over
/// and over, frame by frame.
pub struct Ringtone {
    pattern: Vec<i16>,
    at: usize,
}

impl Default for Ringtone {
    fn default() -> Self {
        let rate = RATE as usize;
        let mut pattern = vec![0i16; rate * 3];
        // Two goes of the chime in the first second and a half.
        for start in [0, rate * 3 / 4] {
            for (i, cue) in [(659.3, 0u32), (830.6, 110), (987.8, 220)].into_iter().enumerate() {
                let note = Cue::note(cue.0, 0.35);
                let offset = start + (cue.1 as usize * rate / 1000);
                for (p, n) in pattern[offset..].iter_mut().zip(&note) {
                    *p = p.saturating_add((f32::from(*n) * if i == 2 { 1.0 } else { 0.8 }) as i16);
                }
            }
        }
        Self { pattern, at: 0 }
    }
}

impl Ringtone {
    /// The next 10 ms.
    pub fn next_frame(&mut self) -> [i16; FRAME] {
        let frame = std::array::from_fn(|i| self.pattern[(self.at + i) % self.pattern.len()]);
        self.at = (self.at + FRAME) % self.pattern.len();
        frame
    }
}

/// What everyone else is lowered to while a priority speaker talks: about
/// −12 dB, so they're still heard under them.
const DUCKED: f32 = 0.25;
/// A frame from a priority speaker louder than this (RMS, about −40 dBFS)
/// is them talking.
const TALKING_RMS: f32 = 330.0;
/// Others stay lowered this long after a priority speaker stops, so short
/// pauses between words don't bring them back up.
const DUCK_HOLD_FRAMES: u32 = 40;
/// How much the lowering moves a sample: down in about 30 ms, back up in
/// about 400 ms.
const DUCK_DOWN: f32 = (1.0 - DUCKED) / (RATE as f32 * 0.03);
const DUCK_UP: f32 = (1.0 - DUCKED) / (RATE as f32 * 0.4);

/// Mixes everyone in the call into what the speakers play.
#[derive(Debug)]
pub struct Mixer {
    queues: HashMap<String, Queue>,
    people: HashMap<String, Person>,
    /// Users who lower everyone else while they talk.
    priority: HashSet<String>,
    /// How far everyone but priority speakers is lowered now, 1 to [`DUCKED`].
    duck: f32,
    /// Frames left before they're brought back up.
    duck_hold: u32,
    /// Chimes still to play.
    cues: Queue,
    /// Soundboard clips we played, still to hear ourselves.
    clips: Queue,
    /// Chimes are played; off, [`Mixer::cue`] does nothing.
    pub sounds: bool,
    /// Output volume, 0 to 2.
    pub volume: f32,
    /// Deafened: nothing is played.
    pub deafened: bool,
    /// Whose screens are watched; others' screens' sound isn't played.
    pub screens: WatchedScreens,
    /// Others' soundboards are played, where they come on their own track.
    pub boards: bool,
}

impl Default for Mixer {
    fn default() -> Self {
        Self {
            queues: HashMap::new(),
            people: HashMap::new(),
            priority: HashSet::new(),
            duck: 1.0,
            duck_hold: 0,
            cues: Queue::new(),
            clips: Queue::new(),
            sounds: true,
            volume: 1.0,
            deafened: false,
            screens: WatchedScreens::default(),
            boards: true,
        }
    }
}

impl Mixer {
    /// Queues sound from `who` (their participant): mono for a voice, and
    /// stereo, left and right in turn, for a screen's sound ([`screen_queue`]).
    pub fn push(&mut self, who: &str, samples: &[i16]) {
        let most = if screen_of(who).is_some() { MAX_QUEUED * 2 } else { MAX_QUEUED };
        let queue = self.queues.entry(who.to_owned()).or_default();
        queue.extend(samples);
        let excess = queue.len().saturating_sub(most);
        queue.drain(..excess);
    }

    /// How loud `user` plays, 0 to 2, on every device of theirs.
    pub fn set_gain(&mut self, user: &str, gain: f32) {
        self.people.entry(user.to_owned()).or_default().gain = gain.clamp(0.0, 2.0);
    }

    /// How loud `user`'s screen's sound plays, 0 to 2, while it's watched.
    pub fn set_screen_gain(&mut self, user: &str, gain: f32) {
        self.people.entry(user.to_owned()).or_default().screen_gain = gain.clamp(0.0, 2.0);
    }

    /// Turns `user`'s soundboard off for us alone, or back on.
    pub fn set_board_muted(&mut self, user: &str, muted: bool) {
        self.people.entry(user.to_owned()).or_default().board_muted = muted;
    }

    /// Mutes `user` for us alone.
    pub fn set_muted(&mut self, user: &str, muted: bool) {
        self.people.entry(user.to_owned()).or_default().muted = muted;
    }

    /// Who the priority speakers are, as Discord's permission: while one
    /// talks, everyone else is lowered.
    pub fn set_priority(&mut self, users: impl IntoIterator<Item = String>) {
        self.priority = users.into_iter().collect();
    }

    /// Plays `cue` over the call, even deafened, as Discord does.
    pub fn cue(&mut self, cue: Cue) {
        if !self.sounds {
            return;
        }
        // Over whatever chime is still playing, not after it.
        overlay(&mut self.cues, &cue.samples());
    }

    /// Plays a soundboard clip of ours, as the others hear it: at the
    /// output volume, and not while deafened.
    pub fn clip(&mut self, samples: &[i16]) {
        overlay(&mut self.clips, samples);
    }

    /// Stops our clips playing.
    pub fn stop_clips(&mut self) {
        self.clips.clear();
    }

    /// A participant left: forgets what they had queued.
    pub fn drain(&mut self, who: &str) {
        self.queues.remove(who);
    }

    /// How far everyone but priority speakers is lowered over the next
    /// frame, sample by sample, from whether one is talking in it.
    fn ducking(&mut self) -> [f32; FRAME] {
        let talking = self.queues.iter().any(|(who, queue)| {
            if screen_of(who).is_some() || board_of(who).is_some() {
                return false;
            }
            let user = user_of(who);
            let heard = self.people.get(user).is_none_or(|p| !p.muted && p.gain > 0.0);
            self.priority.contains(user) && heard && {
                let take = queue.len().min(FRAME);
                let power: f32 = queue.iter().take(take).map(|&s| f32::from(s).powi(2)).sum();
                take > 0 && (power / take as f32).sqrt() > TALKING_RMS
            }
        });
        if talking {
            self.duck_hold = DUCK_HOLD_FRAMES;
        } else {
            self.duck_hold = self.duck_hold.saturating_sub(1);
        }
        let target = if self.duck_hold > 0 { DUCKED } else { 1.0 };
        std::array::from_fn(|_| {
            self.duck = if self.duck > target {
                (self.duck - DUCK_DOWN).max(target)
            } else {
                (self.duck + DUCK_UP).min(target)
            };
            self.duck
        })
    }

    /// The next 10 ms to play, in stereo: voices in the middle, a
    /// screen's sound as it was sent.
    pub fn mix(&mut self) -> StereoFrame {
        let ducks = self.ducking();
        let mut sum = [0f32; FRAME];
        let mut sides = [0f32; STEREO];
        for (who, queue) in &mut self.queues {
            let user = user_of(who);
            let person = self.people.get(user).copied().unwrap_or_default();
            // Their screen's sound is its own, and goes, unheard, while nobody watches it.
            let gain = match screen_of(who) {
                Some(participant) if self.screens.contains(participant) => person.screen_gain,
                Some(_) => 0.0,
                None if person.muted => 0.0,
                // Their clips, on their own: as loud as they are, unless
                // we've turned soundboards, or theirs, off.
                None if board_of(who).is_some() && (!self.boards || person.board_muted) => 0.0,
                None => person.gain,
            };
            let ducked = !self.priority.contains(user);
            let duck = |i: usize| if ducked { ducks[i] } else { 1.0 };
            if screen_of(who).is_some() {
                let take = queue.len().min(STEREO) & !1;
                for (i, s) in queue.drain(..take).enumerate() {
                    sides[i] += f32::from(s) * gain * duck(i / 2);
                }
            } else {
                let take = queue.len().min(FRAME);
                for (i, s) in queue.drain(..take).enumerate() {
                    sum[i] += f32::from(s) * gain * duck(i);
                }
            }
        }
        let volume = if self.deafened { 0.0 } else { self.volume };
        let take = self.cues.len().min(FRAME);
        let mut cues = [0f32; FRAME];
        for (c, s) in cues.iter_mut().zip(self.cues.drain(..take)) {
            *c = f32::from(s);
        }
        let take = self.clips.len().min(FRAME);
        for (i, s) in self.clips.drain(..take).enumerate() {
            sum[i] += f32::from(s);
        }
        // Chimes follow the output volume, deafened or not.
        std::array::from_fn(|i| soft_limit((sum[i / 2] + sides[i]) * volume + cues[i / 2] * self.volume) as i16)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_soundboard_on_its_own_track_can_be_turned_off_for_everyone_or_one() {
        let heard = |mixer: &mut Mixer, who: &str| {
            mixer.push(who, &[1000; FRAME]);
            mixer.mix()[0]
        };
        let mut mixer = Mixer::default();
        assert!(heard(&mut mixer, &board_queue("@a:x:A")) > 0);
        mixer.set_board_muted("@a:x", true);
        assert_eq!(heard(&mut mixer, &board_queue("@a:x:A")), 0);
        assert!(heard(&mut mixer, &board_queue("@b:x:B")) > 0, "only theirs");
        assert!(heard(&mut mixer, "@a:x:A") > 0, "their voice still is");
        mixer.boards = false;
        assert_eq!(heard(&mut mixer, &board_queue("@b:x:B")), 0);
        assert_eq!(board_of(&board_queue("@b:x:B")), Some("@b:x:B"));
    }

    #[test]
    fn clips_are_resampled_to_the_call_and_overlaid() {
        let up = resample(&[0, 1000, 2000], 24_000);
        assert_eq!(up.len(), 6);
        assert_eq!(&up[..4], &[0, 500, 1000, 1500]);
        assert_eq!(resample(&[5, 6], RATE), [5, 6]);

        let mut queue = Queue::from(vec![100, 100]);
        overlay(&mut queue, &[1, 2, 3]);
        assert_eq!(Vec::from(queue.clone()), [101, 102, 3], "over what's there, then past it");
        overlay(&mut queue, &vec![1; MAX_CLIPS * 2]);
        assert_eq!(queue.len(), MAX_CLIPS, "never more than ten seconds");
    }

    #[test]
    fn our_clips_are_heard_at_the_output_volume_but_not_deafened() {
        let mut mixer = Mixer {
            volume: 0.5,
            ..Default::default()
        };
        mixer.clip(&[2_000; FRAME]);
        assert_eq!(mixer.mix()[0], 1_000);
        mixer.deafened = true;
        mixer.clip(&[2_000; FRAME]);
        assert_eq!(mixer.mix()[0], 0);
        mixer.deafened = false;
        mixer.clip(&[2_000; FRAME * 3]);
        mixer.stop_clips();
        assert_eq!(mixer.mix()[0], 0);
    }

    fn tone(hz: f32, amplitude: f32, frames: usize) -> Vec<[f32; FRAME]> {
        let mut phase = 0f32;
        (0..frames)
            .map(|_| {
                std::array::from_fn(|_| {
                    phase += hz * std::f32::consts::TAU / RATE as f32;
                    phase.sin() * amplitude
                })
            })
            .collect()
    }

    fn noise(amplitude: f32, frames: usize) -> Vec<[f32; FRAME]> {
        // A tiny LCG: deterministic, good enough for hiss.
        let mut state = 0x1234_5678u32;
        (0..frames)
            .map(|_| {
                std::array::from_fn(|_| {
                    state = state.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
                    ((state >> 16) as f32 / 32768.0 - 1.0) * amplitude
                })
            })
            .collect()
    }

    #[test]
    fn the_high_pass_takes_out_rumble_but_keeps_the_voice() {
        let mut low = HighPass::new(80.0);
        let mut voice = HighPass::new(80.0);
        let mut rumble = tone(30.0, 10_000.0, 50);
        let mut speech = tone(300.0, 10_000.0, 50);
        rumble.iter_mut().for_each(|f| low.process(f));
        speech.iter_mut().for_each(|f| voice.process(f));
        assert!(
            dbfs(&rumble[49]) < dbfs(&tone(30.0, 10_000.0, 1)[0]) - 12.0,
            "rumble down by 12 dB or more"
        );
        assert!(
            dbfs(&speech[49]) > dbfs(&tone(300.0, 10_000.0, 1)[0]) - 1.0,
            "speech within a dB"
        );
    }

    #[test]
    fn noise_suppression_quiets_hiss() {
        let mut processor = InputProcessor::new(InputSettings {
            sensitivity: Sensitivity::Threshold(-100.0),
            high_pass: false,
            ..Default::default()
        });
        // About −35 dBFS: a fan or a busy room behind someone.
        let frames = noise(1_000.0, 300);
        let before = dbfs(&frames[299]);
        let mut after = -100.0;
        for mut frame in frames {
            after = processor.process(&mut frame).dbfs;
        }
        assert!(after < before - 20.0, "hiss from {before:.1} to {after:.1} dBFS");
    }

    #[test]
    fn the_gate_closes_on_quiet_and_never_jumps() {
        let mut processor = InputProcessor::new(InputSettings {
            noise_suppression: false,
            high_pass: false,
            sensitivity: Sensitivity::Threshold(-30.0),
            ..Default::default()
        });
        let mut loud = tone(440.0, 10_000.0, 20);
        let mut quiet = tone(440.0, 50.0, 60);
        let mut previous = 0f32;
        let mut biggest_jump = 0f32;
        let mut levels = Vec::new();
        for frame in loud.iter_mut().chain(quiet.iter_mut()) {
            levels.push(processor.process(frame).speaking);
            for &s in frame.iter() {
                biggest_jump = biggest_jump.max((s - previous).abs());
                previous = s;
            }
        }
        assert!(levels[5], "open while loud");
        assert!(levels[20 + HOLD_FRAMES as usize - 2], "held open after");
        assert!(!levels[79], "closed in the quiet");
        // A 440 Hz tone at 10000 moves at most ~575 a sample; a click would be thousands.
        assert!(biggest_jump < 1_000.0, "no clicks, biggest step {biggest_jump}");
    }

    #[test]
    fn music_mode_sends_the_quiet_and_the_hiss_as_they_are() {
        let mut processor = InputProcessor::new(InputSettings {
            music: true,
            ..Default::default()
        });
        // A quiet passage with the room behind it: noise suppression and
        // the gate would both take it out.
        let frames = noise(1_000.0, 100);
        let before = dbfs(&frames[99]);
        let mut level = Level {
            dbfs: -100.0,
            speaking: false,
        };
        let mut last = [0f32; FRAME];
        for mut frame in frames {
            level = processor.process(&mut frame);
            last = frame;
        }
        assert!(level.speaking, "the gate stays open");
        assert!((dbfs(&last) - before).abs() < 1.0, "as loud as it came in");
        // And a low note keeps its bottom end.
        let mut low = tone(40.0, 10_000.0, 50);
        low.iter_mut().for_each(|f| {
            processor.process(f);
        });
        assert!(dbfs(&low[49]) > dbfs(&tone(40.0, 10_000.0, 1)[0]) - 1.0);
    }

    #[test]
    fn music_mode_in_stereo_keeps_its_sides_and_mutes() {
        let mut processor = InputProcessor::new(InputSettings {
            music: true,
            gain: 0.5,
            ..Default::default()
        });
        let left_only: [f32; STEREO] = std::array::from_fn(|i| if i % 2 == 0 { 8_000.0 } else { 0.0 });
        let mut frame = left_only;
        for _ in 0..5 {
            frame = left_only;
            assert!(processor.process_stereo(&mut frame).speaking);
        }
        assert_eq!((frame[0], frame[1]), (4_000.0, 0.0), "at its volume, on its side");
        processor.settings.muted = true;
        for _ in 0..5 {
            frame = left_only;
            processor.process_stereo(&mut frame);
        }
        assert!(frame.iter().all(|s| s.abs() < 1.0), "muted: silence");
    }

    #[test]
    fn push_to_talk_opens_only_while_held() {
        let mut processor = InputProcessor::new(InputSettings {
            noise_suppression: false,
            sensitivity: Sensitivity::PushToTalk,
            ..Default::default()
        });
        let mut speaking = Vec::new();
        for (n, mut frame) in tone(440.0, 10_000.0, 60).into_iter().enumerate() {
            set_talking((10..30).contains(&n));
            speaking.push(processor.process(&mut frame).speaking);
        }
        assert!(!speaking[5], "loud, but the key isn't held");
        assert!(speaking[15]);
        assert!(speaking[30 + RELEASE_FRAMES as usize - 2], "the last word isn't cut");
        assert!(!speaking[59]);
    }

    #[test]
    fn muting_sends_silence_but_the_meter_still_moves() {
        let mut processor = InputProcessor::new(InputSettings {
            noise_suppression: false,
            sensitivity: Sensitivity::Threshold(-60.0),
            muted: true,
            ..Default::default()
        });
        let mut frames = tone(440.0, 10_000.0, 10);
        let mut level = Level {
            dbfs: -100.0,
            speaking: true,
        };
        for frame in &mut frames {
            level = processor.process(frame);
        }
        assert!(!level.speaking && level.dbfs > -20.0);
        assert!(frames[9].iter().all(|s| s.abs() < 1.0));
    }

    #[test]
    fn the_mixer_sums_people_at_their_own_volumes() {
        let mut mixer = Mixer::default();
        mixer.push("@a:x:D", &[1_000; FRAME]);
        mixer.push("@b:x:D", &[2_000; FRAME]);
        mixer.set_gain("@b:x", 0.5);
        assert_eq!(mixer.mix()[0], 2_000);
        mixer.push("@a:x:D", &[1_000; FRAME]);
        mixer.set_muted("@a:x", true);
        assert_eq!(mixer.mix()[0], 0, "muted, and b had nothing more");
        mixer.deafened = true;
        mixer.push("@b:x:D", &[2_000; FRAME]);
        assert_eq!(mixer.mix()[0], 0);
    }

    #[test]
    fn a_screens_sound_is_heard_only_while_watched_at_its_own_volume() {
        let mut mixer = Mixer::default();
        let frame = |mixer: &mut Mixer| {
            mixer.push("@a:x:D", &[1_000; FRAME]);
            mixer.push(&screen_queue("@a:x:D"), &[2_000; STEREO]);
            mixer.mix()[0]
        };
        assert_eq!(frame(&mut mixer), 1_000, "not watched: their voice alone");
        mixer.screens.add("@a:x:D");
        assert_eq!(frame(&mut mixer), 3_000);
        mixer.set_screen_gain("@a:x", 0.5);
        mixer.set_gain("@a:x", 2.0);
        assert_eq!(frame(&mut mixer), 3_000, "each at its own volume");
        mixer.set_muted("@a:x", true);
        assert_eq!(frame(&mut mixer), 1_000, "muting their voice leaves their screen");
        mixer.screens.add("@a:x:D");
        mixer.screens.remove("@a:x:D");
        assert_eq!(frame(&mut mixer), 1_000, "still watched in another view");
        mixer.screens.remove("@a:x:D");
        assert_eq!(frame(&mut mixer), 0);
        assert!(mixer.queues[&screen_queue("@a:x:D")].is_empty(), "unwatched, it doesn't pile up");
    }

    #[test]
    fn a_screens_sound_keeps_its_sides_and_voices_are_in_the_middle() {
        let mut mixer = Mixer::default();
        mixer.screens.add("@a:x:D");
        mixer.push("@b:x:D", &[1_000; FRAME]);
        // Their game's sound: on the left only.
        let left_only: Vec<i16> = (0..STEREO).map(|i| if i % 2 == 0 { 4_000 } else { 0 }).collect();
        mixer.push(&screen_queue("@a:x:D"), &left_only);
        let out = mixer.mix();
        assert_eq!((out[0], out[1]), (5_000, 1_000), "the game on the left, the voice in both");
        assert_eq!((out[STEREO - 2], out[STEREO - 1]), (5_000, 1_000), "a whole frame of each");
        assert_eq!(to_mono(&out)[0], 3_000);
        assert_eq!(to_stereo(&[7; FRAME]), [7; STEREO]);
    }

    #[test]
    fn a_priority_speaker_lowers_everyone_else_smoothly() {
        let mut mixer = Mixer::default();
        mixer.set_priority(["@boss:x".to_string()]);
        let frame = |mixer: &mut Mixer, boss: i16| {
            mixer.push("@a:x:D", &[2_000; FRAME]);
            mixer.push("@boss:x:D", &[boss; FRAME]);
            mixer.mix()
        };
        assert_eq!(frame(&mut mixer, 0)[FRAME - 1], 2_000, "nobody lowered while they're quiet");

        let mut heard = Vec::new();
        for _ in 0..10 {
            heard.extend(frame(&mut mixer, 1_000));
        }
        let lowered = 2_000.0 * DUCKED + 1_000.0;
        assert_eq!(heard.last().copied(), Some(lowered as i16), "the others go down under them");
        let steepest = heard.windows(2).map(|w| (w[0] - w[1]).abs()).max().unwrap();
        assert!(steepest < 10, "lowered gradually, steepest step {steepest}");

        // A short pause between words: still lowered.
        for _ in 0..20 {
            frame(&mut mixer, 0);
        }
        assert_eq!(frame(&mut mixer, 0)[0], (2_000.0 * DUCKED) as i16);
        // Done talking: back up, slowly.
        let after: Vec<i16> = (0..80).flat_map(|_| frame(&mut mixer, 0)).collect();
        assert_eq!(after.last().copied(), Some(2_000));
        assert!(after[FRAME * 25] < 2_000, "not back up at once");

        // Muted for us, they don't lower anyone.
        mixer.set_muted("@boss:x", true);
        for _ in 0..10 {
            frame(&mut mixer, 1_000);
        }
        assert_eq!(frame(&mut mixer, 1_000)[0], 2_000);
    }

    #[test]
    fn loud_mixes_are_limited_not_wrapped() {
        let mut mixer = Mixer::default();
        for who in ["a", "b", "c"] {
            mixer.push(who, &[30_000; FRAME]);
        }
        let out = mixer.mix();
        assert!(out[0] > 26_000, "{}", out[0]);
    }

    #[test]
    fn a_late_listener_doesnt_fall_behind() {
        let mut mixer = Mixer::default();
        for _ in 0..100 {
            mixer.push("a", &[1; FRAME]);
        }
        assert_eq!(mixer.queues["a"].len(), MAX_QUEUED);
    }

    #[test]
    fn chimes_start_and_end_at_silence() {
        for cue in [Cue::Joined, Cue::Left, Cue::Muted, Cue::Unmuted, Cue::Deafened, Cue::Undeafened] {
            let samples = cue.samples();
            assert!(samples.len() > FRAME * 20, "{cue:?} is too short to hear");
            assert!(samples[0].abs() < 100 && samples.last().unwrap().abs() < 100, "{cue:?} clicks");
            let loudest = samples.iter().map(|s| s.unsigned_abs()).max().unwrap();
            assert!((3_000..20_000).contains(&loudest), "{cue:?} peaks at {loudest}");
        }
        assert_ne!(Cue::Joined.samples(), Cue::Left.samples());
    }

    #[test]
    fn chimes_play_over_the_call_even_deafened() {
        let mut mixer = Mixer {
            deafened: true,
            ..Default::default()
        };
        mixer.push("@a:x:D", &[2_000; FRAME]);
        mixer.cue(Cue::Deafened);
        let heard: Vec<i16> = (0..30).flat_map(|_| mixer.mix()).collect();
        assert!(heard.iter().any(|&s| s.abs() > 1_000));
        assert_eq!(mixer.mix(), [0; STEREO], "the chime is over");

        mixer.sounds = false;
        mixer.cue(Cue::Joined);
        assert_eq!(mixer.mix(), [0; STEREO]);
    }

    #[test]
    fn the_echo_canceller_takes_the_speakers_out_of_the_microphone() {
        let settings = InputSettings::default();
        let mut webrtc = Webrtc::default();
        // The far end: a tone, played, and heard back by the microphone a
        // few frames later at half its loudness, as from laptop speakers.
        let played: Vec<[i16; FRAME]> = tone(440.0, 8_000.0, 600)
            .into_iter()
            .map(|f| std::array::from_fn(|i| f[i] as i16))
            .collect();
        let mut last_second = Vec::new();
        for (n, frame) in played.iter().enumerate() {
            webrtc.render(frame);
            let mut heard: [i16; FRAME] = match n.checked_sub(4) {
                Some(earlier) => std::array::from_fn(|i| played[earlier][i] / 2),
                None => [0; FRAME],
            };
            webrtc.capture(&mut heard, &settings);
            if n >= 500 {
                last_second.extend(heard.iter().map(|&s| f32::from(s)));
            }
        }
        let left = dbfs(&last_second);
        assert!(left < -40.0, "the echo is still {left} dBFS");

        // Speaking over it: our voice still goes out.
        let voice: Vec<[i16; FRAME]> = tone(1_000.0, 6_000.0, 100)
            .into_iter()
            .map(|f| std::array::from_fn(|i| f[i] as i16))
            .collect();
        let mut spoken = Vec::new();
        for (n, ours) in voice.iter().enumerate() {
            let frame = &played[n % 100];
            webrtc.render(frame);
            let echo = played[(n + 96) % 100];
            let mut heard: [i16; FRAME] = std::array::from_fn(|i| echo[i] / 2 + ours[i]);
            webrtc.capture(&mut heard, &settings);
            if n >= 50 {
                spoken.extend(heard.iter().map(|&s| f32::from(s)));
            }
        }
        let kept = dbfs(&spoken);
        assert!(kept > -30.0, "our voice went down to {kept} dBFS");
    }

    #[test]
    fn the_ringtone_rings_then_pauses_and_repeats() {
        let mut ringtone = Ringtone::default();
        let frames: Vec<[i16; FRAME]> = (0..600).map(|_| ringtone.next_frame()).collect();
        let loud = |f: &[i16; FRAME]| f.iter().any(|s| s.unsigned_abs() > 1_000);
        assert!(loud(&frames[2]), "rings straight away");
        assert!(frames[200..300].iter().all(|f| !loud(f)), "a pause");
        assert_eq!(frames[0], frames[300], "and again");
    }

    #[test]
    fn a_participant_is_its_person() {
        assert_eq!(user_of("@a:example.org:DEVICE"), "@a:example.org");
        assert_eq!(user_of("@a:example.org:8448:DEVICE"), "@a:example.org:8448");
        assert_eq!(user_of("@a:example.org"), "@a:example.org");
        assert_eq!(user_of("someone"), "someone");
    }
}
