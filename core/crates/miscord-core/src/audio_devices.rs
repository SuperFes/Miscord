//! Microphones and speakers on Linux, through PulseAudio's API, which
//! PipeWire serves too: listing them, recording from one and playing to
//! one, in the 10 ms frames [`crate::audio`] works in; and turning other
//! apps down while a call is talking.

use std::cell::RefCell;
use std::collections::HashMap;
use std::ops::Deref;
use std::rc::Rc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, mpsc};
use std::thread::JoinHandle;
use std::time::Duration;

use libpulse_binding as pulse;
use libpulse_simple_binding::Simple;
use pulse::callbacks::ListResult;
use pulse::context::{Context, FlagSet, State};
use pulse::def::BufferAttr;
use pulse::mainloop::standard::{IterateResult, Mainloop};
use pulse::proplist::properties::APPLICATION_NAME;
use pulse::sample::{Format, Spec};
use pulse::stream::Direction;
use pulse::volume::{ChannelVolumes, Volume, VolumeLinear};

use crate::audio::{FRAME, RATE, STEREO, StereoFrame};
use crate::session::{Error, Result};

/// A microphone or a speaker.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Device {
    /// What to ask for it by.
    pub id: String,
    /// What to call it.
    pub name: String,
}

/// Every microphone and speaker, and which the system uses by default.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Devices {
    pub inputs: Vec<Device>,
    pub outputs: Vec<Device>,
    pub default_input: Option<String>,
    pub default_output: Option<String>,
}

fn failed(what: &str) -> Error {
    Error::Media(format!("audio: {what}"))
}

/// Connects to `server` (the user's own when `None`), once it's ready.
fn connect(server: Option<&str>) -> Result<(Mainloop, Context)> {
    let mut mainloop = Mainloop::new().ok_or_else(|| failed("no mainloop"))?;
    let mut context = Context::new(&mainloop, "Miscord").ok_or_else(|| failed("no context"))?;
    context
        .connect(server, FlagSet::NOFLAGS, None)
        .map_err(|e| failed(&format!("{e:?}")))?;
    loop {
        match mainloop.iterate(true) {
            IterateResult::Success(_) => {}
            _ => return Err(failed("the sound server went away")),
        }
        match context.get_state() {
            State::Ready => return Ok((mainloop, context)),
            State::Failed | State::Terminated => return Err(failed("no sound server")),
            _ => {}
        }
    }
}

/// Runs `mainloop` until `pending` callbacks have all answered.
fn answered(mainloop: &mut Mainloop, pending: &Rc<RefCell<usize>>) -> Result<()> {
    while *pending.borrow() > 0 {
        if !matches!(mainloop.iterate(true), IterateResult::Success(_)) {
            return Err(failed("the sound server went away"));
        }
    }
    Ok(())
}

/// Asks the sound server what there is. Monitors (what a speaker plays,
/// offered as an input) are left out.
pub fn devices() -> Result<Devices> {
    let (mut mainloop, mut context) = connect(None)?;
    let found = Rc::new(RefCell::new(Devices::default()));
    let pending = Rc::new(RefCell::new(3));
    let introspect = context.introspect();
    {
        let (found, pending) = (found.clone(), pending.clone());
        introspect.get_server_info(move |info| {
            let mut f = found.borrow_mut();
            f.default_input = info.default_source_name.as_ref().map(|s| s.to_string());
            f.default_output = info.default_sink_name.as_ref().map(|s| s.to_string());
            *pending.borrow_mut() -= 1;
        });
    }
    {
        let (found, pending) = (found.clone(), pending.clone());
        introspect.get_sink_info_list(move |item| match item {
            ListResult::Item(sink) => {
                if let (Some(id), Some(name)) = (&sink.name, &sink.description) {
                    found.borrow_mut().outputs.push(Device {
                        id: id.to_string(),
                        name: name.to_string(),
                    });
                }
            }
            ListResult::End | ListResult::Error => *pending.borrow_mut() -= 1,
        });
    }
    {
        let (found, pending) = (found.clone(), pending.clone());
        introspect.get_source_info_list(move |item| match item {
            ListResult::Item(source) => {
                if source.monitor_of_sink.is_some() {
                    return;
                }
                if let (Some(id), Some(name)) = (&source.name, &source.description) {
                    found.borrow_mut().inputs.push(Device {
                        id: id.to_string(),
                        name: name.to_string(),
                    });
                }
            }
            ListResult::End | ListResult::Error => *pending.borrow_mut() -= 1,
        });
    }
    answered(&mut mainloop, &pending)?;
    context.disconnect();
    Ok(found.borrow().deref().clone())
}

/// The device to open for the one picked, `want`, among those there are
/// now: itself; else the same device under a new name, as when a headset
/// switches between music and calls or a USB device's profile changes
/// (`alsa_input.usb-…-00.analog-stereo` → `….mono-fallback`,
/// `bluez_output.<address>.1` → `….a2dp-sink`); else none, the system's
/// default, so the call has sound until it's plugged back in. The choice
/// stays as picked, for the next time it's there.
fn present(want: Option<&str>, there: &[Device]) -> Option<String> {
    let want = want?;
    if there.iter().any(|d| d.id == want) {
        return Some(want.to_owned());
    }
    let stem = |id: &str| id.rsplit_once('.').map_or(id, |(stem, _)| stem).to_owned();
    let wanted = stem(want);
    there.iter().find(|d| stem(&d.id) == wanted).map(|d| d.id.clone())
}

/// `want` as [`present`] finds it, listing what there is; as asked when
/// the list can't be had.
fn resolve(want: Option<&str>, input: bool) -> Option<String> {
    let want = want?;
    let Ok(all) = devices() else { return Some(want.to_owned()) };
    let found = present(Some(want), if input { &all.inputs } else { &all.outputs });
    if found.as_deref() != Some(want) {
        tracing::info!(want, ?found, "the picked device isn't there");
    }
    found
}

const SPEC: Spec = Spec {
    format: Format::S16NE,
    channels: 1,
    rate: RATE,
};

/// Apps' sound, as they play it (games and films are stereo), and the
/// call's, as a screen's sound is.
const STEREO_SPEC: Spec = Spec {
    format: Format::S16NE,
    channels: 2,
    rate: RATE,
};

/// A stream running on its own thread until dropped.
pub struct Running {
    stop: Arc<AtomicBool>,
    thread: Option<JoinHandle<()>>,
}

impl Drop for Running {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::SeqCst);
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

/// Small buffers, so speech isn't held back: two frames of `samples`.
fn buffer(samples: usize) -> BufferAttr {
    let bytes = (samples * 2 * 2) as u32;
    BufferAttr {
        maxlength: u32::MAX,
        tlength: bytes,
        prebuf: u32::MAX,
        minreq: u32::MAX,
        fragsize: bytes / 2,
    }
}

/// Records from `device` (the default when `None`), handing each 10 ms
/// frame to `on_frame`.
pub fn record(device: Option<&str>, mut on_frame: impl FnMut(&[i16; FRAME]) + Send + 'static) -> Result<Running> {
    let device = resolve(device, true);
    let simple = Simple::new(
        None,
        "Miscord",
        Direction::Record,
        device.as_deref(),
        "Voice",
        &SPEC,
        None,
        Some(&buffer(FRAME)),
    )
    .map_err(|e| failed(&format!("can't record: {e}")))?;
    let stop = Arc::new(AtomicBool::new(false));
    let stopping = stop.clone();
    let thread = std::thread::Builder::new().name("miscord-mic".into()).spawn(move || {
        let mut bytes = [0u8; FRAME * 2];
        while !stopping.load(Ordering::SeqCst) {
            if let Err(e) = simple.read(&mut bytes) {
                tracing::warn!("the microphone stopped: {e}");
                break;
            }
            let frame: [i16; FRAME] = std::array::from_fn(|i| i16::from_ne_bytes([bytes[2 * i], bytes[2 * i + 1]]));
            on_frame(&frame);
        }
    })?;
    Ok(Running {
        stop,
        thread: Some(thread),
    })
}

/// Records from `device` in stereo, as music mode does, handing each
/// 10 ms to `on_frame`, left and right in turn; a mono microphone comes in
/// both.
pub fn record_stereo(device: Option<&str>, mut on_frame: impl FnMut(&StereoFrame) + Send + 'static) -> Result<Running> {
    let device = resolve(device, true);
    let simple = Simple::new(
        None,
        "Miscord",
        Direction::Record,
        device.as_deref(),
        "Music",
        &STEREO_SPEC,
        None,
        Some(&buffer(STEREO)),
    )
    .map_err(|e| failed(&format!("can't record: {e}")))?;
    let stop = Arc::new(AtomicBool::new(false));
    let stopping = stop.clone();
    let thread = std::thread::Builder::new().name("miscord-mic".into()).spawn(move || {
        let mut bytes = [0u8; STEREO * 2];
        while !stopping.load(Ordering::SeqCst) {
            if let Err(e) = simple.read(&mut bytes) {
                tracing::warn!("the microphone stopped: {e}");
                break;
            }
            let frame: StereoFrame = std::array::from_fn(|i| i16::from_ne_bytes([bytes[2 * i], bytes[2 * i + 1]]));
            on_frame(&frame);
        }
    })?;
    Ok(Running {
        stop,
        thread: Some(thread),
    })
}

/// The output phones with Android's sound underneath (Sailfish's, through
/// libhybris) play voice calls through. In a call the phone's sound chip is
/// in its voice mode, where what's played to the others, the media
/// outputs, may go nowhere.
const VOICE_OUTPUT: &str = "sink.voip_rx";

/// The phone's voice call output, when nothing's picked and it has one.
/// Sailfish makes it once the call's routed as one (the runner's
/// call_audio.h asks for that as the call starts), so there it's waited
/// for a little.
fn voice_output() -> Option<String> {
    let sailfish = std::path::Path::new("/etc/sailfish-release").exists();
    for _ in 0..if sailfish { 20 } else { 1 } {
        if let Ok(all) = devices()
            && all.outputs.iter().any(|d| d.id == VOICE_OUTPUT)
        {
            return Some(VOICE_OUTPUT.to_owned());
        }
        if sailfish {
            std::thread::sleep(Duration::from_millis(100));
        }
    }
    None
}

/// Plays to `device` (the default when `None`, or the phone's voice call
/// output when it has one), asking `next_frame` for each 10 ms, in stereo.
pub fn play(device: Option<&str>, mut next_frame: impl FnMut() -> StereoFrame + Send + 'static) -> Result<Running> {
    let device = match device {
        Some(_) => resolve(device, false),
        None => voice_output(),
    };
    tracing::debug!(?device, "playing");
    let simple = Simple::new(
        None,
        "Miscord",
        Direction::Playback,
        device.as_deref(),
        "Call",
        &STEREO_SPEC,
        None,
        Some(&buffer(STEREO)),
    )
    .map_err(|e| failed(&format!("can't play: {e}")))?;
    let stop = Arc::new(AtomicBool::new(false));
    let stopping = stop.clone();
    let thread = std::thread::Builder::new()
        .name("miscord-speaker".into())
        .spawn(move || {
            while !stopping.load(Ordering::SeqCst) {
                let frame = next_frame();
                let bytes: Vec<u8> = frame.iter().flat_map(|s| s.to_ne_bytes()).collect();
                // Blocks until there's room: the server's clock paces us.
                if let Err(e) = simple.write(&bytes) {
                    tracing::warn!("the speakers stopped: {e}");
                    break;
                }
            }
            let _ = simple.drain();
        })?;
    Ok(Running {
        stop,
        thread: Some(thread),
    })
}

/// `volume` turned down to `factor` (0 to 1) of how loud it sounds. Pulse
/// volumes are cubic, so it's multiplied in their own scale.
fn turned_down(volume: &ChannelVolumes, factor: f32) -> ChannelVolumes {
    let mut lower = *volume;
    lower.sw_multiply_scalar(Volume::from(VolumeLinear(f64::from(factor.clamp(0.0, 1.0)))));
    lower
}

/// Turns other apps down, as Discord's attenuation: every playback stream
/// but Miscord's own, put back as it was afterwards. A stream whose volume
/// was changed in the meantime is left as it was set.
pub struct Attenuator {
    commands: Option<mpsc::Sender<Option<f32>>>,
    thread: Option<JoinHandle<()>>,
}

/// Streams we turned down: their index, the volume they had and the one we gave them.
type TurnedDown = HashMap<u32, (ChannelVolumes, ChannelVolumes)>;

impl Attenuator {
    /// Connects to the user's sound server.
    pub fn start() -> Result<Self> {
        Self::start_on(None)
    }

    fn start_on(server: Option<String>) -> Result<Self> {
        let (commands, received) = mpsc::channel::<Option<f32>>();
        let (ready, connected) = mpsc::channel();
        let thread = std::thread::Builder::new().name("miscord-attenuate".into()).spawn(move || {
            let (mut mainloop, mut context) = match connect(server.as_deref()) {
                Ok(connection) => {
                    let _ = ready.send(Ok(()));
                    connection
                }
                Err(e) => return drop(ready.send(Err(e))),
            };
            let mut down = TurnedDown::new();
            loop {
                let done = match received.recv_timeout(Duration::from_millis(100)) {
                    Ok(Some(factor)) => Self::turn_down(&mut mainloop, &mut context, &mut down, factor),
                    Ok(None) => Self::put_back(&mut mainloop, &mut context, &mut down),
                    Err(mpsc::RecvTimeoutError::Timeout) => Ok(()),
                    Err(mpsc::RecvTimeoutError::Disconnected) => break,
                };
                // Keeps the connection answered between changes.
                if done.is_err() || !matches!(mainloop.iterate(false), IterateResult::Success(_)) {
                    return;
                }
            }
            let _ = Self::put_back(&mut mainloop, &mut context, &mut down);
            context.disconnect();
        })?;
        connected.recv().map_err(|_| failed("attenuation stopped"))??;
        Ok(Self {
            commands: Some(commands),
            thread: Some(thread),
        })
    }

    /// Turns other apps down to `factor` of their loudness, or with `None`
    /// puts them back.
    pub fn set(&self, factor: Option<f32>) {
        if let Some(commands) = &self.commands {
            let _ = commands.send(factor);
        }
    }

    fn turn_down(mainloop: &mut Mainloop, context: &mut Context, down: &mut TurnedDown, factor: f32) -> Result<()> {
        let found = Rc::new(RefCell::new(Vec::new()));
        let pending = Rc::new(RefCell::new(1));
        {
            let (found, pending) = (found.clone(), pending.clone());
            context.introspect().get_sink_input_info_list(move |item| match item {
                ListResult::Item(input) => {
                    let ours = input.proplist.get_str(APPLICATION_NAME).as_deref() == Some("Miscord");
                    let shared = shared_by(SHARED.lock().unwrap().as_ref(), app_of(&input.proplist).as_ref());
                    if !ours && !shared && input.has_volume && input.volume_writable {
                        found.borrow_mut().push((input.index, input.volume));
                    }
                }
                ListResult::End | ListResult::Error => *pending.borrow_mut() -= 1,
            });
        }
        answered(mainloop, &pending)?;
        let mut introspect = context.introspect();
        for (index, volume) in found.take() {
            if down.contains_key(&index) {
                continue;
            }
            let lower = turned_down(&volume, factor);
            *pending.borrow_mut() += 1;
            let pending = pending.clone();
            introspect.set_sink_input_volume(index, &lower, Some(Box::new(move |_| *pending.borrow_mut() -= 1)));
            down.insert(index, (volume, lower));
        }
        answered(mainloop, &pending)
    }

    fn put_back(mainloop: &mut Mainloop, context: &mut Context, down: &mut TurnedDown) -> Result<()> {
        let back = Rc::new(RefCell::new(Vec::new()));
        let pending = Rc::new(RefCell::new(0));
        let mut introspect = context.introspect();
        for (index, (before, lower)) in down.drain() {
            *pending.borrow_mut() += 1;
            let (back, pending) = (back.clone(), pending.clone());
            introspect.get_sink_input_info(index, move |item| match item {
                // Still as we left it; one that's gone, or was changed, stays.
                ListResult::Item(input) if input.volume == lower => back.borrow_mut().push((index, before)),
                ListResult::Item(_) => {}
                ListResult::End | ListResult::Error => *pending.borrow_mut() -= 1,
            });
        }
        answered(mainloop, &pending)?;
        for (index, before) in back.take() {
            *pending.borrow_mut() += 1;
            let pending = pending.clone();
            introspect.set_sink_input_volume(index, &before, Some(Box::new(move |_| *pending.borrow_mut() -= 1)));
        }
        answered(mainloop, &pending)
    }
}

impl Drop for Attenuator {
    /// Puts everything back before going.
    fn drop(&mut self) {
        drop(self.commands.take());
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

/// An app playing sound, whose sound can go with a shared screen.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SoundApp {
    /// What it calls itself, as `Firefox`, which is also what it's asked
    /// for by: its program, as `firefox`, when it doesn't say.
    pub name: String,
}

/// Whose sound goes with a shared screen.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum AppSound {
    /// Every app's but Miscord's own, so the call isn't sent back.
    Everything,
    /// One app's, by [SoundApp::name].
    App(String),
}

/// Ours: what [record] and [play] call themselves.
const OURS: &str = "Miscord";

/// Whose sound goes with our shared screen now. Their sound's taken after
/// their volume, so [Attenuator] leaves them as they are: turned down while
/// someone speaks, the stream would go quiet for everyone watching.
static SHARED: std::sync::Mutex<Option<AppSound>> = std::sync::Mutex::new(None);

/// Whether `app`'s sound goes with a shared screen of ours, by `sharing`.
fn shared_by(sharing: Option<&AppSound>, app: Option<&SoundApp>) -> bool {
    match (sharing, app) {
        (Some(AppSound::Everything), Some(app)) => app.name != OURS,
        (Some(AppSound::App(name)), Some(app)) => app.name == *name,
        _ => false,
    }
}

/// Says whose sound is shared while it's held.
struct Sharing;

impl Sharing {
    fn start(which: &AppSound) -> Self {
        *SHARED.lock().unwrap() = Some(which.clone());
        Self
    }
}

impl Drop for Sharing {
    fn drop(&mut self) {
        *SHARED.lock().unwrap() = None;
    }
}

/// A playback stream's app, by its name, or its program where it has none.
fn app_of(proplist: &pulse::proplist::Proplist) -> Option<SoundApp> {
    use pulse::proplist::properties::APPLICATION_PROCESS_BINARY;
    let name = proplist.get_str(APPLICATION_NAME).or_else(|| proplist.get_str(APPLICATION_PROCESS_BINARY))?;
    Some(SoundApp { name })
}

/// Apps that have sound playing, or ready to: one each, by name, not ours.
pub fn playing_apps() -> Result<Vec<SoundApp>> {
    playing_apps_on(None)
}

fn playing_apps_on(server: Option<&str>) -> Result<Vec<SoundApp>> {
    let (mut mainloop, mut context) = connect(server)?;
    let found = Rc::new(RefCell::new(Vec::<SoundApp>::new()));
    let pending = Rc::new(RefCell::new(1));
    {
        let (found, pending) = (found.clone(), pending.clone());
        context.introspect().get_sink_input_info_list(move |item| match item {
            ListResult::Item(input) => {
                let Some(app) = app_of(&input.proplist) else { return };
                let mut found = found.borrow_mut();
                if app.name != OURS && !found.contains(&app) {
                    found.push(app);
                }
            }
            ListResult::End | ListResult::Error => *pending.borrow_mut() -= 1,
        });
    }
    answered(&mut mainloop, &pending)?;
    context.disconnect();
    let mut apps = found.take();
    apps.sort_by_key(|a| a.name.to_lowercase());
    Ok(apps)
}

/// One app stream's sound as it comes, played out at the pace of our clock.
struct Heard {
    sink: u32,
    stream: pulse::stream::Stream,
    queue: std::collections::VecDeque<i16>,
    /// Enough has come to play without running dry.
    primed: bool,
}

/// Held before playing, so it doesn't run dry between deliveries: 30 ms.
const PRIMED: usize = STEREO * 3;
/// Past this, as when its clock runs ahead of ours, it's brought back to
/// [PRIMED]: 120 ms.
const BEHIND: usize = STEREO * 12;

impl Heard {
    /// Up to a frame of what came, or nothing while it's priming.
    fn take(&mut self, into: &mut [i32; STEREO]) {
        if self.queue.len() > BEHIND {
            self.queue.drain(..self.queue.len() - PRIMED);
        }
        if !self.primed {
            if self.queue.len() < PRIMED {
                return;
            }
            self.primed = true;
        }
        let take = self.queue.len().min(STEREO);
        for (sum, s) in into.iter_mut().zip(self.queue.drain(..take)) {
            *sum += i32::from(s);
        }
        // Ran dry: primes again before playing on.
        if take < STEREO {
            self.primed = false;
        }
    }

    fn read(&mut self) {
        while self.stream.readable_size().is_some_and(|n| n > 0) {
            match self.stream.peek() {
                Ok(pulse::stream::PeekResult::Data(bytes)) => {
                    self.queue.extend(bytes.as_chunks::<2>().0.iter().map(|b| i16::from_ne_bytes(*b)));
                }
                Ok(pulse::stream::PeekResult::Hole(_)) => {}
                Ok(pulse::stream::PeekResult::Empty) | Err(_) => break,
            }
            if self.stream.discard().is_err() {
                break;
            }
        }
    }
}

/// Records `which` apps' sound, each stream of theirs on its own so
/// nothing else is heard, following them as they start and stop playing,
/// mixed into 10 ms stereo frames for `on_frame`.
pub fn record_apps(which: AppSound, on_frame: impl FnMut(&StereoFrame) + Send + 'static) -> Result<Running> {
    record_apps_on(None, which, on_frame)
}

fn record_apps_on(
    server: Option<String>,
    which: AppSound,
    mut on_frame: impl FnMut(&StereoFrame) + Send + 'static,
) -> Result<Running> {
    use pulse::context::subscribe::InterestMaskSet;
    use pulse::stream::{FlagSet as StreamFlagSet, Stream};

    let stop = Arc::new(AtomicBool::new(false));
    let stopping = stop.clone();
    let (ready, connected) = mpsc::channel();
    let thread = std::thread::Builder::new().name("miscord-app-sound".into()).spawn(move || {
        let _sharing = Sharing::start(&which);
        let (mut mainloop, mut context) = match connect(server.as_deref()) {
            Ok(connection) => {
                let _ = ready.send(Ok(()));
                connection
            }
            Err(e) => return drop(ready.send(Err(e))),
        };
        let changed = Rc::new(std::cell::Cell::new(true));
        {
            let changed = changed.clone();
            context.set_subscribe_callback(Some(Box::new(move |_, _, _| changed.set(true))));
        }
        context.subscribe(InterestMaskSet::SINK_INPUT | InterestMaskSet::SINK, |_| {});
        let wanted = |app: Option<SoundApp>| match (&which, app) {
            (_, None) => false,
            (AppSound::Everything, Some(app)) => app.name != OURS,
            (AppSound::App(name), Some(app)) => app.name == *name,
        };
        let mut heard: HashMap<u32, Heard> = HashMap::new();
        let tick = Duration::from_millis(10);
        let mut next = std::time::Instant::now() + tick;
        while !stopping.load(Ordering::SeqCst) {
            if changed.replace(false) {
                // Which streams are theirs now, and their sinks' monitors.
                let inputs = Rc::new(RefCell::new(Vec::new()));
                let monitors = Rc::new(RefCell::new(HashMap::new()));
                let pending = Rc::new(RefCell::new(2));
                let introspect = context.introspect();
                {
                    let (inputs, pending) = (inputs.clone(), pending.clone());
                    introspect.get_sink_input_info_list(move |item| match item {
                        ListResult::Item(input) => {
                            inputs.borrow_mut().push((input.index, input.sink, app_of(&input.proplist)));
                        }
                        ListResult::End | ListResult::Error => *pending.borrow_mut() -= 1,
                    });
                }
                {
                    let (monitors, pending) = (monitors.clone(), pending.clone());
                    introspect.get_sink_info_list(move |item| match item {
                        ListResult::Item(sink) => {
                            if let Some(monitor) = &sink.monitor_source_name {
                                monitors.borrow_mut().insert(sink.index, monitor.to_string());
                            }
                        }
                        ListResult::End | ListResult::Error => *pending.borrow_mut() -= 1,
                    });
                }
                if answered(&mut mainloop, &pending).is_err() {
                    return;
                }
                let inputs: Vec<(u32, u32)> = inputs
                    .take()
                    .into_iter()
                    .filter_map(|(index, sink, app)| wanted(app).then_some((index, sink)))
                    .collect();
                let monitors = monitors.take();
                // Gone, or moved to another sink: let go of.
                heard.retain(|index, h| {
                    let keep = inputs.contains(&(*index, h.sink));
                    if !keep {
                        let _ = h.stream.disconnect();
                    }
                    keep
                });
                for (index, sink) in inputs {
                    let Some(monitor) = monitors.get(&sink) else { continue };
                    if heard.contains_key(&index) {
                        continue;
                    }
                    let Some(mut stream) = Stream::new(&mut context, "Screen sound", &STEREO_SPEC, None) else {
                        continue;
                    };
                    let bytes = (STEREO * 2) as u32;
                    let attr = BufferAttr {
                        maxlength: u32::MAX,
                        tlength: u32::MAX,
                        prebuf: u32::MAX,
                        minreq: u32::MAX,
                        fragsize: bytes,
                    };
                    if stream.set_monitor_stream(index).is_err()
                        || stream
                            .connect_record(
                                Some(monitor),
                                Some(&attr),
                                StreamFlagSet::DONT_MOVE | StreamFlagSet::ADJUST_LATENCY,
                            )
                            .is_err()
                    {
                        continue;
                    }
                    heard.insert(index, Heard { sink, stream, queue: Default::default(), primed: false });
                }
            }
            // What's come, until it's time for the next frame.
            loop {
                // Everything that's waiting, not one at a time.
                loop {
                    match mainloop.iterate(false) {
                        IterateResult::Success(0) => break,
                        IterateResult::Success(_) => {}
                        _ => return,
                    }
                }
                for h in heard.values_mut() {
                    h.read();
                }
                let now = std::time::Instant::now();
                if now >= next {
                    // Behind: no catching up.
                    next = (next + tick).max(now);
                    break;
                }
                std::thread::sleep((next - now).min(Duration::from_millis(2)));
            }
            let mut sum = [0i32; STEREO];
            for h in heard.values_mut() {
                h.take(&mut sum);
            }
            on_frame(&std::array::from_fn(|i| sum[i].clamp(i16::MIN.into(), i16::MAX.into()) as i16));
        }
        for h in heard.values_mut() {
            let _ = h.stream.disconnect();
        }
        context.disconnect();
    })?;
    connected.recv().map_err(|_| failed("app sound stopped"))??;
    Ok(Running {
        stop,
        thread: Some(thread),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_picked_device_thats_gone_or_renamed_is_found_or_left_for_the_default() {
        let there = |ids: &[&str]| -> Vec<Device> {
            ids.iter().map(|id| Device { id: id.to_string(), name: id.to_string() }).collect()
        };
        let usb = "alsa_input.usb-Blue_Yeti_REV8-00.analog-stereo";
        let list = there(&["alsa_input.pci-0000_00_1f.3.analog-stereo", usb]);
        assert_eq!(present(Some(usb), &list).as_deref(), Some(usb));
        assert_eq!(present(None, &list), None);
        // Its profile changed: the same device, named for the new one.
        let mono = there(&["alsa_input.usb-Blue_Yeti_REV8-00.mono-fallback"]);
        assert_eq!(present(Some(usb), &mono).as_deref(), Some("alsa_input.usb-Blue_Yeti_REV8-00.mono-fallback"));
        let headset = there(&["bluez_output.AA_BB_CC_DD_EE_FF.a2dp-sink"]);
        assert_eq!(
            present(Some("bluez_output.AA_BB_CC_DD_EE_FF.1"), &headset).as_deref(),
            Some("bluez_output.AA_BB_CC_DD_EE_FF.a2dp-sink")
        );
        // Unplugged: the default for now.
        assert_eq!(present(Some(usb), &there(&["alsa_input.pci-0000_00_1f.3.analog-stereo"])), None);
        assert_eq!(present(Some("bluez_output.AA_BB_CC_DD_EE_FF.1"), &there(&["bluez_output.11_22_33_44_55_66.1"])), None);
    }

    #[test]
    fn the_apps_whose_sound_is_shared_are_not_turned_down() {
        let game = SoundApp { name: "Factorio".into() };
        let ours = SoundApp { name: OURS.into() };
        let game_only = AppSound::App("Factorio".into());
        assert!(shared_by(Some(&game_only), Some(&game)));
        assert!(!shared_by(Some(&game_only), Some(&SoundApp { name: "Firefox".into() })));
        assert!(shared_by(Some(&AppSound::Everything), Some(&game)));
        assert!(!shared_by(Some(&AppSound::Everything), Some(&ours)));
        assert!(!shared_by(None, Some(&game)));
        assert!(!shared_by(Some(&AppSound::Everything), None));
        {
            let _sharing = Sharing::start(&game_only);
            assert_eq!(SHARED.lock().unwrap().as_ref(), Some(&game_only));
        }
        assert_eq!(SHARED.lock().unwrap().as_ref(), None, "not once it's over");
    }

    #[test]
    fn turning_down_is_by_loudness_and_keeps_the_balance() {
        let mut volume = ChannelVolumes::default();
        volume.set_len(2);
        volume.get_mut()[0] = Volume::NORMAL;
        volume.get_mut()[1] = Volume(Volume::NORMAL.0 / 2);
        let lower = turned_down(&volume, 0.25);
        let linear = |v: Volume| VolumeLinear::from(v).0;
        assert!((linear(lower.get()[0]) - 0.25).abs() < 0.01, "{}", linear(lower.get()[0]));
        let balance = linear(lower.get()[1]) / linear(lower.get()[0]);
        let before = linear(volume.get()[1]) / linear(volume.get()[0]);
        assert!((balance - before).abs() < 0.01);
        assert_eq!(turned_down(&volume, 1.0), volume);
    }

    /// Against a PulseAudio of its own (`MISCORD_TEST_PULSE`, such as
    /// `tcp:localhost:4713`), never the desktop's: another app's stream goes
    /// down and comes back, and one changed meanwhile stays changed.
    #[test]
    fn other_apps_are_turned_down_and_put_back() {
        let Ok(server) = std::env::var("MISCORD_TEST_PULSE") else {
            return println!("MISCORD_TEST_PULSE isn't set");
        };
        let other = |name: &str| {
            let simple = Simple::new(Some(&server), name, Direction::Playback, None, "Music", &SPEC, None, None).unwrap();
            simple.write(&[0u8; FRAME * 4]).unwrap();
            simple
        };
        let (_music, _miscord) = (other("Music player"), other("Miscord"));
        let volumes = || {
            let (mut mainloop, context) = connect(Some(&server)).unwrap();
            let found = Rc::new(RefCell::new(Vec::new()));
            let pending = Rc::new(RefCell::new(1));
            let (f, p) = (found.clone(), pending.clone());
            context.introspect().get_sink_input_info_list(move |item| match item {
                ListResult::Item(input) => f.borrow_mut().push((
                    input.proplist.get_str(APPLICATION_NAME).unwrap_or_default(),
                    input.index,
                    VolumeLinear::from(input.volume.max()).0,
                )),
                _ => *p.borrow_mut() -= 1,
            });
            answered(&mut mainloop, &pending).unwrap();
            found.take()
        };
        let loudness = |name: &str| volumes().into_iter().find(|v| v.0 == name).unwrap().2;
        let settle = || std::thread::sleep(Duration::from_millis(300));

        let attenuator = Attenuator::start_on(Some(server.clone())).unwrap();
        attenuator.set(Some(0.2));
        settle();
        assert!((loudness("Music player") - 0.2).abs() < 0.01, "{:?}", volumes());
        assert!((loudness("Miscord") - 1.0).abs() < 0.01, "ours is left alone");
        attenuator.set(None);
        settle();
        assert!((loudness("Music player") - 1.0).abs() < 0.01, "put back: {:?}", volumes());

        // Changed while turned down: left as it was changed to.
        attenuator.set(Some(0.2));
        settle();
        let index = volumes().into_iter().find(|v| v.0 == "Music player").unwrap().1;
        let (mut mainloop, context) = connect(Some(&server)).unwrap();
        let mut half = ChannelVolumes::default();
        half.set(1, Volume::from(VolumeLinear(0.5)));
        let pending = Rc::new(RefCell::new(1));
        let p = pending.clone();
        context.introspect().set_sink_input_volume(index, &half, Some(Box::new(move |_| *p.borrow_mut() -= 1)));
        answered(&mut mainloop, &pending).unwrap();
        drop(attenuator);
        assert!((loudness("Music player") - 0.5).abs() < 0.01, "{:?}", volumes());
    }

    /// How strong `hz` is in `samples`, 0 to about 1 for a full-scale tone.
    fn strength(samples: &[i16], hz: f32) -> f32 {
        let (mut re, mut im) = (0f32, 0f32);
        for (i, s) in samples.iter().enumerate() {
            let phase = std::f32::consts::TAU * hz * i as f32 / RATE as f32;
            re += f32::from(*s) * phase.cos();
            im += f32::from(*s) * phase.sin();
        }
        2.0 * (re * re + im * im).sqrt() / samples.len() as f32 / f32::from(i16::MAX)
    }

    /// Against its own PulseAudio, as above: an app's sound is heard alone,
    /// with others playing; everything is all but ours; and apps that start
    /// playing after are heard too.
    #[test]
    fn apps_sound_is_recorded_on_its_own() {
        let Ok(server) = std::env::var("MISCORD_TEST_PULSE") else {
            return println!("MISCORD_TEST_PULSE isn't set");
        };
        // An app playing a tone of its own until told to stop.
        let playing = Arc::new(AtomicBool::new(true));
        let app = |name: &'static str, hz: f32| {
            let (server, playing) = (server.clone(), playing.clone());
            std::thread::spawn(move || {
                let simple = Simple::new(Some(&server), name, Direction::Playback, None, "Music", &SPEC, None, None).unwrap();
                let mut at = 0usize;
                while playing.load(Ordering::SeqCst) {
                    let bytes: Vec<u8> = (0..FRAME)
                        .flat_map(|i| {
                            let t = (at + i) as f32 / RATE as f32;
                            (((std::f32::consts::TAU * hz * t).sin() * 8000.0) as i16).to_ne_bytes()
                        })
                        .collect();
                    at += FRAME;
                    simple.write(&bytes).unwrap();

                }
            })
        };
        let record = |which: AppSound| {
            let heard = Arc::new(std::sync::Mutex::new(Vec::<i16>::new()));
            let into = heard.clone();
            // The left: the apps play mono, which is in both.
            let running = record_apps_on(Some(server.clone()), which, move |frame| {
                into.lock().unwrap().extend(frame.iter().step_by(2))
            })
            .unwrap();
            (running, heard)
        };
        // The last half second.
        let last = |heard: &Arc<std::sync::Mutex<Vec<i16>>>| {
            let heard = heard.lock().unwrap();
            heard[heard.len().saturating_sub(RATE as usize / 2)..].to_vec()
        };

        let apps = [app("Music player", 440.0), app("Game", 1000.0), app("Miscord", 700.0)];
        std::thread::sleep(Duration::from_millis(300));
        let listed = playing_apps_on(Some(&server)).unwrap();
        let names: Vec<&str> = listed.iter().map(|a| a.name.as_str()).collect();
        assert_eq!(names, ["Game", "Music player"], "ours isn't offered");

        let (music, heard) = record(AppSound::App("Music player".into()));
        let (everything, all) = record(AppSound::Everything);
        std::thread::sleep(Duration::from_millis(1500));
        let one = last(&heard);
        assert!(strength(&one, 440.0) > 0.15, "the music: {}", strength(&one, 440.0));
        assert!(strength(&one, 1000.0) < 0.02, "not the game: {}", strength(&one, 1000.0));
        assert!(strength(&one, 700.0) < 0.02, "not ours: {}", strength(&one, 700.0));
        let both = last(&all);
        assert!(strength(&both, 440.0) > 0.15, "everything: {}", strength(&both, 440.0));
        assert!(strength(&both, 1000.0) > 0.15, "everything: {}", strength(&both, 1000.0));
        assert!(strength(&both, 700.0) < 0.02, "but ours: {}", strength(&both, 700.0));

        // One that starts playing after.
        let later = app("Video", 1500.0);
        std::thread::sleep(Duration::from_millis(1500));
        assert!(strength(&last(&all), 1500.0) > 0.15, "one started after");
        assert!(strength(&last(&heard), 1500.0) < 0.02, "and only in everything");

        drop((music, everything));
        playing.store(false, Ordering::SeqCst);
        for app in apps.into_iter().chain([later]) {
            app.join().unwrap();
        }
    }

    /// Reads only: lists what the sound server has, without changing it.
    #[test]
    fn devices_are_listed_when_there_is_a_sound_server() {
        match devices() {
            Ok(found) => {
                println!("{found:#?}");
                assert!(found.inputs.iter().all(|d| !d.id.ends_with(".monitor")));
            }
            // No sound server (a build machine): nothing to list.
            Err(e) => println!("no sound server: {e}"),
        }
    }
}
