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

use crate::audio::{FRAME, RATE};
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

const SPEC: Spec = Spec {
    format: Format::S16NE,
    channels: 1,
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

/// Small buffers, so speech isn't held back: two frames.
fn buffer() -> BufferAttr {
    let bytes = (FRAME * 2 * 2) as u32;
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
    let simple = Simple::new(
        None,
        "Miscord",
        Direction::Record,
        device,
        "Voice",
        &SPEC,
        None,
        Some(&buffer()),
    )
    .map_err(|e| failed(&format!("can't record: {e}")))?;
    let stop = Arc::new(AtomicBool::new(false));
    let stopping = stop.clone();
    let thread = std::thread::Builder::new().name("miscord-mic".into()).spawn(move || {
        let mut bytes = [0u8; FRAME * 2];
        while !stopping.load(Ordering::SeqCst) {
            if simple.read(&mut bytes).is_err() {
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

/// Plays to `device` (the default when `None`), asking `next_frame` for
/// each 10 ms.
pub fn play(device: Option<&str>, mut next_frame: impl FnMut() -> [i16; FRAME] + Send + 'static) -> Result<Running> {
    let simple = Simple::new(
        None,
        "Miscord",
        Direction::Playback,
        device,
        "Call",
        &SPEC,
        None,
        Some(&buffer()),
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
                if simple.write(&bytes).is_err() {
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
                    if !ours && input.has_volume && input.volume_writable {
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

#[cfg(test)]
mod tests {
    use super::*;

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
