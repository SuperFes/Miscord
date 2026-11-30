//! Microphones and speakers on Android, through AAudio, in the 10 ms
//! frames [`crate::audio`] works in. Android picks the device itself, as
//! it does for calls (the speaker, a headset, Bluetooth), so there's
//! nothing to list or pick. Streams are opened for voice calls, which also
//! turns on the phone's own echo cancellation for the microphone.

use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc;
use std::thread::JoinHandle;
use std::time::Duration;

use ndk::audio::{
    AudioContentType, AudioDirection, AudioFormat, AudioInputPreset, AudioPerformanceMode, AudioSharingMode,
    AudioStream, AudioStreamBuilder, AudioUsage,
};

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

/// Nothing to pick from: Android routes the sound.
pub fn devices() -> Result<Devices> {
    Ok(Devices::default())
}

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

/// How long a read or write may wait before checking whether to stop.
const WAIT: Duration = Duration::from_millis(100);

/// Opens and starts a stream for a voice call.
fn open(direction: AudioDirection) -> Result<AudioStream> {
    let builder = AudioStreamBuilder::new()
        .map_err(|e| failed(&format!("{e}")))?
        .direction(direction)
        .format(AudioFormat::PCM_I16)
        .channel_count(1)
        .sample_rate(RATE as i32)
        .sharing_mode(AudioSharingMode::Shared)
        .performance_mode(AudioPerformanceMode::LowLatency)
        .usage(AudioUsage::VoiceCommunication)
        .content_type(AudioContentType::Speech)
        .input_preset(AudioInputPreset::VoiceCommunication);
    let stream = builder.open_stream().map_err(|e| match direction {
        AudioDirection::Input => failed(&format!("can't record: {e}")),
        _ => failed(&format!("can't play: {e}")),
    })?;
    if stream.sample_rate() != RATE as i32 || stream.channel_count() != 1 || stream.format() != AudioFormat::PCM_I16 {
        return Err(failed(&format!(
            "the phone offered {} Hz in {} channels",
            stream.sample_rate(),
            stream.channel_count()
        )));
    }
    if direction == AudioDirection::Output {
        // Three frames: enough to ride out a late one, little enough not
        // to hold speech back.
        let _ = stream.set_buffer_size_in_frames((FRAME * 3) as i32);
    }
    stream.request_start().map_err(|e| failed(&format!("can't start: {e}")))?;
    Ok(stream)
}

/// Runs `work` on a thread named `name` with a stream in `direction`,
/// opening it again whenever it breaks (Android does that when the sound
/// moves, such as to headphones plugged in). Fails if the first opening
/// does, as it does without the microphone permission.
fn run(
    name: &str,
    direction: AudioDirection,
    mut work: impl FnMut(&AudioStream, &AtomicBool) + Send + 'static,
) -> Result<Running> {
    let stop = Arc::new(AtomicBool::new(false));
    let stopping = stop.clone();
    let (opened_tx, opened) = mpsc::sync_channel(1);
    let thread = std::thread::Builder::new().name(name.into()).spawn(move || {
        // A stream belongs to the thread that opened it.
        let mut first = Some(opened_tx);
        while !stopping.load(Ordering::SeqCst) {
            let stream = match open(direction) {
                Ok(stream) => stream,
                Err(e) => match first.take() {
                    Some(opened) => {
                        let _ = opened.send(Err(e));
                        return;
                    }
                    None => {
                        std::thread::sleep(WAIT);
                        continue;
                    }
                },
            };
            if let Some(opened) = first.take() {
                let _ = opened.send(Ok(()));
            }
            work(&stream, &stopping);
            let _ = stream.request_stop();
        }
    })?;
    match opened.recv() {
        Ok(Ok(())) => Ok(Running {
            stop,
            thread: Some(thread),
        }),
        Ok(Err(e)) => {
            let _ = thread.join();
            Err(e)
        }
        Err(_) => {
            let _ = thread.join();
            Err(failed("the sound thread stopped"))
        }
    }
}

/// Records from the microphone Android picks, handing each 10 ms frame to
/// `on_frame`. There's no picking a device on Android: `device` is ignored.
pub fn record(_device: Option<&str>, mut on_frame: impl FnMut(&[i16; FRAME]) + Send + 'static) -> Result<Running> {
    run("miscord-mic", AudioDirection::Input, move |stream, stopping| {
        let mut frame = [0i16; FRAME];
        let mut filled = 0;
        while !stopping.load(Ordering::SeqCst) {
            let rest = &mut frame[filled..];
            // SAFETY: `rest` holds `rest.len()` mono samples.
            let read = unsafe { stream.read(rest.as_mut_ptr().cast(), rest.len() as i32, WAIT.as_nanos() as i64) };
            match read {
                Ok(n) => filled += n as usize,
                // Gone: open it again.
                Err(_) => return,
            }
            if filled == FRAME {
                on_frame(&frame);
                filled = 0;
            }
        }
    })
}

/// Plays to the speaker Android picks, asking `next_frame` for each 10 ms.
/// There's no picking a device on Android: `device` is ignored.
pub fn play(_device: Option<&str>, mut next_frame: impl FnMut() -> [i16; FRAME] + Send + 'static) -> Result<Running> {
    run("miscord-speaker", AudioDirection::Output, move |stream, stopping| {
        while !stopping.load(Ordering::SeqCst) {
            let frame = next_frame();
            let mut written = 0;
            while written < FRAME {
                if stopping.load(Ordering::SeqCst) {
                    return;
                }
                let rest = &frame[written..];
                // Blocks until there's room: the device's clock paces us.
                // SAFETY: `rest` holds `rest.len()` mono samples.
                match unsafe { stream.write(rest.as_ptr().cast(), rest.len() as i32, WAIT.as_nanos() as i64) } {
                    Ok(n) => written += n as usize,
                    Err(_) => return,
                }
            }
        }
    })
}
