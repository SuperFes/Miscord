//! Microphones and speakers on Windows, through WASAPI, and on iOS, through
//! CoreAudio (both by way of cpal), in the 10 ms frames [`crate::audio`]
//! works in: listing them, recording from one and playing to one. Devices
//! open in their own format (often 44.1 or 48 kHz, stereo, floating point),
//! so frames are mixed down or up and resampled here to the call's 48 kHz
//! mono. On iOS the app sets up the audio session first (AppDelegate.swift).
//!
//! cpal's streams can't leave the thread that made them on Windows, so each
//! runs on a thread of its own until dropped; the audio callback only moves
//! samples, and the frames go to and come from that thread.

use std::collections::VecDeque;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, mpsc};
use std::thread::JoinHandle;
use std::time::Duration;

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{Device as CpalDevice, SampleFormat, SizedSample, StreamConfig};

use crate::audio::{FRAME, RATE};
use crate::session::{Error, Result};

/// A microphone or a speaker.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Device {
    /// What to ask for it by: its name, which Windows keeps unique.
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

/// A device's name, which is also its ID here, so the device picked before
/// cpal had IDs of its own stays picked.
fn name_of(device: &CpalDevice) -> Option<String> {
    device.description().ok().map(|d| d.name().to_owned())
}

/// Asks Windows what there is.
pub fn devices() -> Result<Devices> {
    let host = cpal::default_host();
    let list = |devices: Option<Vec<CpalDevice>>| -> Vec<Device> {
        devices
            .unwrap_or_default()
            .iter()
            .filter_map(name_of)
            .map(|name| Device { id: name.clone(), name })
            .collect()
    };
    Ok(Devices {
        inputs: list(host.input_devices().ok().map(Iterator::collect)),
        outputs: list(host.output_devices().ok().map(Iterator::collect)),
        default_input: host.default_input_device().as_ref().and_then(name_of),
        default_output: host.default_output_device().as_ref().and_then(name_of),
    })
}

/// `id`'s device, or the default when `None` or gone.
fn find(input: bool, id: Option<&str>) -> Result<CpalDevice> {
    let host = cpal::default_host();
    let named = id.and_then(|id| {
        let mut all = if input {
            host.input_devices().ok()?
        } else {
            host.output_devices().ok()?
        };
        all.find(|d| name_of(d).as_deref() == Some(id))
    });
    named
        .or_else(|| {
            if input {
                host.default_input_device()
            } else {
                host.default_output_device()
            }
        })
        .ok_or_else(|| failed(if input { "no microphone" } else { "no speakers" }))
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

/// Turns a stream of samples from one rate to another, by straight lines
/// between them: plenty for voice, and nothing at all when the rates match.
struct Resampler {
    /// How far through the input each output sample steps.
    step: f64,
    /// Where the next output sample falls, past `previous`.
    at: f64,
    previous: f32,
}

impl Resampler {
    fn new(from: u32, to: u32) -> Self {
        Self {
            step: f64::from(from) / f64::from(to),
            at: 0.0,
            previous: 0.0,
        }
    }

    fn push(&mut self, sample: f32, out: &mut impl Extend<f32>) {
        if self.step == 1.0 {
            out.extend([sample]);
            return;
        }
        while self.at <= 1.0 {
            let t = self.at as f32;
            out.extend([self.previous + (sample - self.previous) * t]);
            self.at += self.step;
        }
        self.at -= 1.0;
        self.previous = sample;
    }
}

fn to_i16(sample: f32) -> i16 {
    (sample.clamp(-1.0, 1.0) * f32::from(i16::MAX)) as i16
}

/// The device's own format, as Windows shares it.
fn config_of(device: &CpalDevice, input: bool) -> Result<(StreamConfig, SampleFormat)> {
    let supported = if input {
        device.default_input_config()
    } else {
        device.default_output_config()
    }
    .map_err(|e| failed(&format!("no format: {e}")))?;
    Ok((supported.config(), supported.sample_format()))
}

/// Records from `device` (the default when `None`), handing each 10 ms
/// frame to `on_frame`.
pub fn record(device: Option<&str>, mut on_frame: impl FnMut(&[i16; FRAME]) + Send + 'static) -> Result<Running> {
    record_as(device, false, move |samples| {
        if let Ok(frame) = samples.try_into() {
            on_frame(frame);
        }
    })
}

/// Records from `device` in stereo, as music mode does, handing each 10 ms
/// to `on_frame`, left and right in turn; a mono microphone in both.
pub fn record_stereo(
    device: Option<&str>,
    mut on_frame: impl FnMut(&crate::audio::StereoFrame) + Send + 'static,
) -> Result<Running> {
    record_as(device, true, move |samples| {
        if let Ok(frame) = samples.try_into() {
            on_frame(frame);
        }
    })
}

/// Records from `device` in mono, or stereo, handing on each 10 ms.
fn record_as(device: Option<&str>, stereo: bool, mut on_frame: impl FnMut(&[i16]) + Send + 'static) -> Result<Running> {
    let device = find(true, device)?;
    let (config, format) = config_of(&device, true)?;
    let stop = Arc::new(AtomicBool::new(false));
    let stopping = stop.clone();
    let (opened, opening) = mpsc::channel::<Result<()>>();
    let thread = std::thread::Builder::new().name("miscord-mic".into()).spawn(move || {
        let (frames, received) = mpsc::channel::<Vec<i16>>();
        let channels = usize::from(config.channels.max(1));
        let (mut left, mut right) = (Resampler::new(config.sample_rate, RATE), Resampler::new(config.sample_rate, RATE));
        let (mut lefts, mut rights): (Vec<f32>, Vec<f32>) = (Vec::with_capacity(FRAME * 2), Vec::with_capacity(FRAME * 2));
        // Each callback's samples, mixed to mono or kept as left and right,
        // at 48 kHz, in whole frames.
        let mut take = move |heard: &mut dyn Iterator<Item = Heard>| {
            for h in heard {
                if stereo {
                    left.push(h.left, &mut lefts);
                    right.push(h.right, &mut rights);
                } else {
                    left.push(h.mono, &mut lefts);
                }
            }
            while lefts.len() >= FRAME && (!stereo || rights.len() >= FRAME) {
                let frame: Vec<i16> = if stereo {
                    (0..FRAME).flat_map(|i| [to_i16(lefts[i]), to_i16(rights[i])]).collect()
                } else {
                    lefts[..FRAME].iter().map(|&s| to_i16(s)).collect()
                };
                lefts.drain(..FRAME);
                if stereo {
                    rights.drain(..FRAME);
                }
                let _ = frames.send(frame);
            }
        };
        let stream = match format {
            SampleFormat::F32 => input_stream::<f32>(&device, &config, channels, move |m| take(m)),
            SampleFormat::I16 => input_stream::<i16>(&device, &config, channels, move |m| take(m)),
            other => Err(failed(&format!("microphone sends {other:?}"))),
        };
        let stream = match stream.and_then(|s| s.play().map(|()| s).map_err(|e| failed(&e.to_string()))) {
            Ok(stream) => {
                let _ = opened.send(Ok(()));
                stream
            }
            Err(e) => {
                let _ = opened.send(Err(e));
                return;
            }
        };
        while !stopping.load(Ordering::SeqCst) {
            match received.recv_timeout(Duration::from_millis(50)) {
                Ok(frame) => on_frame(&frame),
                Err(mpsc::RecvTimeoutError::Timeout) => {}
                Err(mpsc::RecvTimeoutError::Disconnected) => break,
            }
        }
        drop(stream);
    })?;
    opening
        .recv()
        .map_err(|_| failed("the microphone's thread stopped"))??;
    Ok(Running {
        stop,
        thread: Some(thread),
    })
}

/// One moment of what a microphone heard: its first two channels, and all
/// of them mixed.
struct Heard {
    left: f32,
    right: f32,
    mono: f32,
}

fn input_stream<S: SizedSample + Into<Float>>(
    device: &CpalDevice,
    config: &StreamConfig,
    channels: usize,
    mut take: impl FnMut(&mut dyn Iterator<Item = Heard>) + Send + 'static,
) -> Result<cpal::Stream> {
    device
        .build_input_stream(
            *config,
            move |data: &[S], _| {
                let mut heard = data.chunks(channels).map(|c| {
                    let at = |i: usize| Into::<Float>::into(c[i.min(c.len() - 1)]).0;
                    Heard {
                        left: at(0),
                        right: at(1),
                        mono: c.iter().map(|&s| Into::<Float>::into(s).0).sum::<f32>() / c.len() as f32,
                    }
                });
                take(&mut heard);
            },
            |e| tracing::warn!("microphone: {e}"),
            None,
        )
        .map_err(|e| failed(&format!("can't record: {e}")))
}

/// A sample as a float from -1 to 1, whatever it came as.
struct Float(f32);

impl From<f32> for Float {
    fn from(s: f32) -> Self {
        Self(s)
    }
}

impl From<i16> for Float {
    fn from(s: i16) -> Self {
        Self(f32::from(s) / f32::from(i16::MAX))
    }
}

/// Plays to `device` (the default when `None`), asking `next_frame` for
/// each 10 ms, in stereo.
pub fn play(
    device: Option<&str>,
    mut next_frame: impl FnMut() -> crate::audio::StereoFrame + Send + 'static,
) -> Result<Running> {
    let device = find(false, device)?;
    let (config, format) = config_of(&device, false)?;
    let stop = Arc::new(AtomicBool::new(false));
    let stopping = stop.clone();
    let (opened, opening) = mpsc::channel::<Result<()>>();
    let thread = std::thread::Builder::new()
        .name("miscord-speaker".into())
        .spawn(move || {
            let channels = usize::from(config.channels.max(1));
            let rate = config.sample_rate;
            // Left and right at the device's rate, waiting to be played.
            let queue = Arc::new(Mutex::new(VecDeque::<(f32, f32)>::new()));
            let stream = match format {
                SampleFormat::F32 => output_stream(&device, &config, channels, queue.clone(), |s| s),
                SampleFormat::I16 => output_stream(&device, &config, channels, queue.clone(), to_i16),
                other => Err(failed(&format!("speakers want {other:?}"))),
            };
            let stream = match stream.and_then(|s| s.play().map(|()| s).map_err(|e| failed(&e.to_string()))) {
                Ok(stream) => {
                    let _ = opened.send(Ok(()));
                    stream
                }
                Err(e) => {
                    let _ = opened.send(Err(e));
                    return;
                }
            };
            // Kept about three frames ahead, so speech isn't held back.
            let ahead = (rate as usize / 100) * 3;
            let (mut left, mut right) = (Resampler::new(RATE, rate), Resampler::new(RATE, rate));
            let (mut lefts, mut rights) = (Vec::with_capacity(FRAME * 2), Vec::with_capacity(FRAME * 2));
            while !stopping.load(Ordering::SeqCst) {
                let waiting = queue.lock().unwrap().len();
                if waiting >= ahead {
                    std::thread::sleep(Duration::from_millis(3));
                    continue;
                }
                lefts.clear();
                rights.clear();
                for pair in next_frame().chunks(2) {
                    left.push(f32::from(pair[0]) / f32::from(i16::MAX), &mut lefts);
                    right.push(f32::from(pair[1]) / f32::from(i16::MAX), &mut rights);
                }
                queue.lock().unwrap().extend(lefts.iter().copied().zip(rights.iter().copied()));
            }
            drop(stream);
        })?;
    opening.recv().map_err(|_| failed("the speakers' thread stopped"))??;
    Ok(Running {
        stop,
        thread: Some(thread),
    })
}

fn output_stream<S: SizedSample + Send + 'static>(
    device: &CpalDevice,
    config: &StreamConfig,
    channels: usize,
    queue: Arc<Mutex<VecDeque<(f32, f32)>>>,
    convert: fn(f32) -> S,
) -> Result<cpal::Stream> {
    device
        .build_output_stream(
            *config,
            move |data: &mut [S], _| {
                let mut queue = queue.lock().unwrap();
                for frame in data.chunks_mut(channels) {
                    // Silence when the call's fallen behind, not a stutter of old sound.
                    let (left, right) = queue.pop_front().unwrap_or((0.0, 0.0));
                    match frame {
                        [only] => *only = convert((left + right) / 2.0),
                        // Front left and right; the rest (centre, surround) left quiet.
                        [l, r, rest @ ..] => {
                            *l = convert(left);
                            *r = convert(right);
                            rest.fill(convert(0.0));
                        }
                        [] => {}
                    }
                }
            },
            |e| tracing::warn!("speakers: {e}"),
            None,
        )
        .map_err(|e| failed(&format!("can't play: {e}")))
}

#[cfg(test)]
mod tests {
    use super::Resampler;

    #[test]
    fn resampling_keeps_the_length_in_proportion_and_matching_rates_alone() {
        let mut same = Resampler::new(48_000, 48_000);
        let mut out = Vec::new();
        for i in 0..480 {
            same.push(i as f32, &mut out);
        }
        assert_eq!(out.len(), 480);
        assert_eq!(out[10], 10.0);

        let mut down = Resampler::new(48_000, 44_100);
        let mut out = Vec::new();
        for _ in 0..48_000 {
            down.push(0.5, &mut out);
        }
        assert!((44_090..=44_110).contains(&out.len()), "{}", out.len());

        let mut up = Resampler::new(44_100, 48_000);
        let mut out = Vec::new();
        for _ in 0..44_100 {
            up.push(0.5, &mut out);
        }
        assert!((47_990..=48_010).contains(&out.len()), "{}", out.len());
    }
}
