//! Microphones and speakers on Linux, through PulseAudio's API, which
//! PipeWire serves too: listing them, recording from one and playing to
//! one, in the 10 ms frames [`crate::audio`] works in.

use std::cell::RefCell;
use std::ops::Deref;
use std::rc::Rc;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread::JoinHandle;

use libpulse_binding as pulse;
use libpulse_simple_binding::Simple;
use pulse::callbacks::ListResult;
use pulse::context::{Context, FlagSet, State};
use pulse::def::BufferAttr;
use pulse::mainloop::standard::{IterateResult, Mainloop};
use pulse::sample::{Format, Spec};
use pulse::stream::Direction;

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

/// Asks the sound server what there is. Monitors (what a speaker plays,
/// offered as an input) are left out.
pub fn devices() -> Result<Devices> {
    let mut mainloop = Mainloop::new().ok_or_else(|| failed("no mainloop"))?;
    let mut context = Context::new(&mainloop, "Miscord").ok_or_else(|| failed("no context"))?;
    context
        .connect(None, FlagSet::NOFLAGS, None)
        .map_err(|e| failed(&format!("{e:?}")))?;
    loop {
        match mainloop.iterate(true) {
            IterateResult::Success(_) => {}
            _ => return Err(failed("the sound server went away")),
        }
        match context.get_state() {
            State::Ready => break,
            State::Failed | State::Terminated => return Err(failed("no sound server")),
            _ => {}
        }
    }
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
    while *pending.borrow() > 0 {
        if !matches!(mainloop.iterate(true), IterateResult::Success(_)) {
            return Err(failed("the sound server went away"));
        }
    }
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

#[cfg(test)]
mod tests {
    use super::*;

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
