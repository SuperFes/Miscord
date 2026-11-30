//! Microphones and speakers on Android, through AAudio, in the 10 ms
//! frames [`crate::audio`] works in. Android picks the device itself, as
//! it does for calls (the speaker, a headset, Bluetooth), so there's
//! nothing to list or pick. Streams are opened for voice calls, which also
//! turns on the phone's own echo cancellation for the microphone.

use std::ptr::NonNull;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc;
use std::thread::JoinHandle;
use std::time::Duration;

// AAudio itself: the ndk crate's wrapper takes a read's or write's frame
// count for an error.
use ndk_sys as ffi;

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

#[derive(Clone, Copy, PartialEq, Eq)]
enum Direction {
    Input,
    Output,
}

fn aaudio_error(result: ffi::aaudio_result_t) -> String {
    // SAFETY: AAudio returns a static string for any result.
    let text = unsafe { std::ffi::CStr::from_ptr(ffi::AAudio_convertResultToText(result)) };
    text.to_string_lossy().into_owned()
}

/// An open AAudio stream, closed when dropped.
struct Stream(NonNull<ffi::AAudioStream>);

impl Stream {
    /// Mono samples read into `buffer`, waiting up to [`WAIT`]; an error
    /// when the stream broke.
    fn read(&self, buffer: &mut [i16]) -> std::result::Result<usize, ()> {
        // SAFETY: `buffer` holds `buffer.len()` mono 16-bit frames.
        let n = unsafe {
            ffi::AAudioStream_read(
                self.0.as_ptr(),
                buffer.as_mut_ptr().cast(),
                buffer.len() as i32,
                WAIT.as_nanos() as i64,
            )
        };
        usize::try_from(n).map_err(|_| ())
    }

    /// Mono samples written from `buffer`, waiting up to [`WAIT`] for room.
    fn write(&self, buffer: &[i16]) -> std::result::Result<usize, ()> {
        // SAFETY: `buffer` holds `buffer.len()` mono 16-bit frames.
        let n = unsafe {
            ffi::AAudioStream_write(
                self.0.as_ptr(),
                buffer.as_ptr().cast(),
                buffer.len() as i32,
                WAIT.as_nanos() as i64,
            )
        };
        usize::try_from(n).map_err(|_| ())
    }
}

impl Drop for Stream {
    fn drop(&mut self) {
        // SAFETY: ours, and not used again.
        unsafe {
            ffi::AAudioStream_requestStop(self.0.as_ptr());
            ffi::AAudioStream_close(self.0.as_ptr());
        }
    }
}

/// Opens and starts a stream for a voice call.
fn open(direction: Direction) -> Result<Stream> {
    let what = match direction {
        Direction::Input => "can't record",
        Direction::Output => "can't play",
    };
    let mut builder = std::ptr::null_mut();
    // SAFETY: the builder is set up, used once and deleted here; the
    // stream it opens is handed to `Stream`.
    unsafe {
        let result = ffi::AAudio_createStreamBuilder(&mut builder);
        if result != ffi::AAUDIO_OK as i32 {
            return Err(failed(&format!("{what}: {}", aaudio_error(result))));
        }
        ffi::AAudioStreamBuilder_setDirection(
            builder,
            match direction {
                Direction::Input => ffi::AAUDIO_DIRECTION_INPUT,
                Direction::Output => ffi::AAUDIO_DIRECTION_OUTPUT,
            } as i32,
        );
        ffi::AAudioStreamBuilder_setFormat(builder, ffi::AAUDIO_FORMAT_PCM_I16 as i32);
        ffi::AAudioStreamBuilder_setChannelCount(builder, 1);
        ffi::AAudioStreamBuilder_setSampleRate(builder, RATE as i32);
        ffi::AAudioStreamBuilder_setSharingMode(builder, ffi::AAUDIO_SHARING_MODE_SHARED as i32);
        ffi::AAudioStreamBuilder_setPerformanceMode(builder, ffi::AAUDIO_PERFORMANCE_MODE_LOW_LATENCY as i32);
        ffi::AAudioStreamBuilder_setUsage(builder, ffi::AAUDIO_USAGE_VOICE_COMMUNICATION as i32);
        ffi::AAudioStreamBuilder_setContentType(builder, ffi::AAUDIO_CONTENT_TYPE_SPEECH as i32);
        ffi::AAudioStreamBuilder_setInputPreset(builder, ffi::AAUDIO_INPUT_PRESET_VOICE_COMMUNICATION as i32);
        let mut raw = std::ptr::null_mut();
        let result = ffi::AAudioStreamBuilder_openStream(builder, &mut raw);
        ffi::AAudioStreamBuilder_delete(builder);
        if result != ffi::AAUDIO_OK as i32 {
            return Err(failed(&format!("{what}: {}", aaudio_error(result))));
        }
        let stream = Stream(NonNull::new(raw).ok_or_else(|| failed(what))?);
        let (rate, channels) = (
            ffi::AAudioStream_getSampleRate(raw),
            ffi::AAudioStream_getChannelCount(raw),
        );
        if rate != RATE as i32 || channels != 1 || ffi::AAudioStream_getFormat(raw) != ffi::AAUDIO_FORMAT_PCM_I16 as i32
        {
            return Err(failed(&format!("{what}: the phone offered {rate} Hz in {channels} channels")));
        }
        if direction == Direction::Output {
            // Three frames: enough to ride out a late one, little enough not
            // to hold speech back.
            ffi::AAudioStream_setBufferSizeInFrames(raw, (FRAME * 3) as i32);
        }
        let result = ffi::AAudioStream_requestStart(raw);
        if result != ffi::AAUDIO_OK as i32 {
            return Err(failed(&format!("{what}: {}", aaudio_error(result))));
        }
        Ok(stream)
    }
}

/// Runs `work` on a thread named `name` with a stream in `direction`,
/// opening it again whenever it breaks (Android does that when the sound
/// moves, such as to headphones plugged in). Fails if the first opening
/// does, as it does without the microphone permission.
fn run(
    name: &str,
    direction: Direction,
    mut work: impl FnMut(&Stream, &AtomicBool) + Send + 'static,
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
    run("miscord-mic", Direction::Input, move |stream, stopping| {
        let mut frame = [0i16; FRAME];
        let mut filled = 0;
        while !stopping.load(Ordering::SeqCst) {
            match stream.read(&mut frame[filled..]) {
                Ok(n) => filled += n,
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
    run("miscord-speaker", Direction::Output, move |stream, stopping| {
        while !stopping.load(Ordering::SeqCst) {
            let frame = next_frame();
            let mut written = 0;
            while written < FRAME {
                if stopping.load(Ordering::SeqCst) {
                    return;
                }
                // Blocks until there's room: the device's clock paces us.
                match stream.write(&frame[written..]) {
                    Ok(n) => written += n,
                    Err(_) => return,
                }
            }
        }
    })
}
