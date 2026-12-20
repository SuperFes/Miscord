//! Voice messages ([MSC3245]): recorded from the microphone the calls use,
//! cleaned up as a call's sound is (rumble filtered, noise suppressed), and
//! sent as Ogg Opus with a waveform, as Element records and plays them.
//!
//! Opus is libopus from the WebRTC build LiveKit already links, so there's
//! no library of its own to build; Ogg's pages are written here.
//!
//! [MSC3245]: https://github.com/matrix-org/matrix-spec-proposals/pull/3245

use crate::audio::{FRAME, RATE};
use crate::session::{Error, Result};

/// The longest voice message: Element's limit too.
pub const MAX_MS: u64 = 15 * 60 * 1000;

/// Bars in a voice message's waveform.
const BARS: usize = 100;

/// Opus frames of 20 ms.
const OPUS_FRAME: usize = 960;

/// A recorded voice message, ready to send.
#[derive(Debug, Clone, PartialEq)]
pub struct VoiceClip {
    /// Ogg Opus, `audio/ogg`.
    pub data: Vec<u8>,
    pub duration_ms: u64,
    /// Loudness over time, each 0 to 1.
    pub waveform: Vec<f32>,
}

impl VoiceClip {
    /// Encodes 48 kHz mono samples.
    pub fn of(samples: &[i16]) -> Result<Self> {
        Ok(Self {
            data: ogg_opus(samples)?,
            duration_ms: samples.len() as u64 * 1000 / u64::from(RATE),
            waveform: waveform(samples, BARS),
        })
    }
}

/// Loudness in `bars` steps, each 0 to 1: each step's RMS against the
/// loudest, square-rooted so quiet speech still shows.
pub fn waveform(samples: &[i16], bars: usize) -> Vec<f32> {
    if samples.is_empty() {
        return Vec::new();
    }
    let bars = bars.min(samples.len());
    let rms: Vec<f32> = (0..bars)
        .map(|i| {
            let part = &samples[i * samples.len() / bars..(i + 1) * samples.len() / bars];
            let sum: f64 = part.iter().map(|&s| f64::from(s) * f64::from(s)).sum();
            (sum / part.len().max(1) as f64).sqrt() as f32
        })
        .collect();
    let loudest = rms.iter().copied().fold(0.0f32, f32::max);
    if loudest <= 0.0 {
        return vec![0.0; bars];
    }
    rms.iter().map(|r| (r / loudest).sqrt().clamp(0.0, 1.0)).collect()
}

#[allow(non_camel_case_types)]
enum OpusEncoder {}

unsafe extern "C" {
    fn opus_encoder_create(fs: i32, channels: i32, application: i32, error: *mut i32) -> *mut OpusEncoder;
    fn opus_encode(st: *mut OpusEncoder, pcm: *const i16, frame_size: i32, data: *mut u8, max_data_bytes: i32) -> i32;
    fn opus_encoder_ctl(st: *mut OpusEncoder, request: i32, ...) -> i32;
    fn opus_encoder_destroy(st: *mut OpusEncoder);
}

const OPUS_APPLICATION_VOIP: i32 = 2048;
const OPUS_APPLICATION_AUDIO: i32 = 2049;
const OPUS_SET_BITRATE_REQUEST: i32 = 4002;
const OPUS_GET_LOOKAHEAD_REQUEST: i32 = 4027;

/// An Opus encoder at 48 kHz: mono speech, or stereo for anything else.
pub(crate) struct Encoder(*mut OpusEncoder, i32);

// SAFETY: the encoder is only used through `&mut self`, from one thread at a time.
unsafe impl Send for Encoder {}

impl Encoder {
    fn new() -> Result<Self> {
        Self::with(1, OPUS_APPLICATION_VOIP, 32_000)
    }

    /// For a stream's sound: stereo, tuned for music and games.
    pub(crate) fn stereo() -> Result<Self> {
        Self::with(2, OPUS_APPLICATION_AUDIO, 128_000)
    }

    fn with(channels: i32, application: i32, bitrate: i32) -> Result<Self> {
        let mut error = 0;
        // SAFETY: plain C constructor; a null result or non-zero error is a failure.
        let st = unsafe { opus_encoder_create(RATE as i32, channels, application, &mut error) };
        if st.is_null() || error != 0 {
            return Err(Error::Media(format!("couldn't start Opus: {error}")));
        }
        // SAFETY: `st` is a live encoder; the request takes one i32.
        unsafe { opus_encoder_ctl(st, OPUS_SET_BITRATE_REQUEST, bitrate) };
        Ok(Self(st, channels))
    }

    /// 20 ms of sound (960 samples a channel, interleaved) as one packet.
    pub(crate) fn encode_pcm(&mut self, pcm: &[i16]) -> Result<Vec<u8>> {
        let channels = self.1 as usize;
        if pcm.len() != OPUS_FRAME * channels {
            return Err(Error::Media(format!("Opus takes {} samples at a time", OPUS_FRAME * channels)));
        }
        let mut out = vec![0u8; 4000];
        // SAFETY: `pcm` holds OPUS_FRAME samples a channel and `out` its length in bytes.
        let n = unsafe { opus_encode(self.0, pcm.as_ptr(), OPUS_FRAME as i32, out.as_mut_ptr(), out.len() as i32) };
        if n < 0 {
            return Err(Error::Media(format!("Opus couldn't encode: {n}")));
        }
        out.truncate(n as usize);
        Ok(out)
    }

    /// Samples the decoder drops from the start.
    pub(crate) fn lookahead(&self) -> u16 {
        let mut lookahead = 0i32;
        // SAFETY: the request writes one i32 through the pointer.
        unsafe { opus_encoder_ctl(self.0, OPUS_GET_LOOKAHEAD_REQUEST, &mut lookahead as *mut i32) };
        u16::try_from(lookahead).unwrap_or(312)
    }

    fn encode(&mut self, frame: &[i16; OPUS_FRAME]) -> Result<Vec<u8>> {
        let mut out = vec![0u8; 1500];
        // SAFETY: `frame` holds OPUS_FRAME samples and `out` its length in bytes.
        let n = unsafe { opus_encode(self.0, frame.as_ptr(), OPUS_FRAME as i32, out.as_mut_ptr(), out.len() as i32) };
        if n < 0 {
            return Err(Error::Media(format!("Opus couldn't encode: {n}")));
        }
        out.truncate(n as usize);
        Ok(out)
    }
}

impl Drop for Encoder {
    fn drop(&mut self) {
        // SAFETY: made by opus_encoder_create, destroyed once.
        unsafe { opus_encoder_destroy(self.0) }
    }
}

/// 48 kHz mono samples as an Ogg Opus file (RFC 7845).
pub fn ogg_opus(samples: &[i16]) -> Result<Vec<u8>> {
    let mut encoder = Encoder::new()?;
    let pre_skip = encoder.lookahead();
    let mut head = b"OpusHead".to_vec();
    head.push(1); // version
    head.push(1); // channels
    head.extend(pre_skip.to_le_bytes());
    head.extend(RATE.to_le_bytes());
    head.extend(0i16.to_le_bytes()); // gain
    head.push(0); // mapping family
    let vendor = b"Miscord";
    let mut tags = b"OpusTags".to_vec();
    tags.extend((vendor.len() as u32).to_le_bytes());
    tags.extend(vendor);
    tags.extend(0u32.to_le_bytes());

    let mut ogg = Ogg::new();
    ogg.page(&[head], 0, true, false);
    ogg.page(&[tags], 0, false, false);
    let frames: Vec<&[i16]> = samples.chunks(OPUS_FRAME).collect();
    let mut packets = Vec::new();
    let mut granule = u64::from(pre_skip);
    for (i, chunk) in frames.iter().enumerate() {
        let mut frame = [0i16; OPUS_FRAME];
        frame[..chunk.len()].copy_from_slice(chunk);
        packets.push(encoder.encode(&frame)?);
        granule += chunk.len() as u64;
        let last = i + 1 == frames.len();
        // A second of audio a page.
        if packets.len() == 50 || last {
            ogg.page(&packets, granule, false, last);
            packets.clear();
        }
    }
    if frames.is_empty() {
        ogg.page(&[], granule, false, true);
    }
    Ok(ogg.bytes)
}

/// Ogg pages for one logical stream.
struct Ogg {
    bytes: Vec<u8>,
    serial: u32,
    sequence: u32,
}

impl Ogg {
    fn new() -> Self {
        let mut serial = [0u8; 4];
        let _ = getrandom::fill(&mut serial);
        Self { bytes: Vec::new(), serial: u32::from_ne_bytes(serial), sequence: 0 }
    }

    /// Writes `packets` as one page, ending at `granule`.
    fn page(&mut self, packets: &[Vec<u8>], granule: u64, first: bool, last: bool) {
        let mut lacing = Vec::new();
        for p in packets {
            lacing.extend(std::iter::repeat_n(255u8, p.len() / 255));
            lacing.push((p.len() % 255) as u8);
        }
        debug_assert!(lacing.len() <= 255, "a page holds 255 segments");
        let start = self.bytes.len();
        self.bytes.extend(b"OggS");
        self.bytes.push(0);
        self.bytes.push(if first { 2 } else { 0 } | if last { 4 } else { 0 });
        self.bytes.extend(granule.to_le_bytes());
        self.bytes.extend(self.serial.to_le_bytes());
        self.bytes.extend(self.sequence.to_le_bytes());
        self.bytes.extend([0u8; 4]); // the checksum, below
        self.bytes.push(lacing.len() as u8);
        self.bytes.extend(&lacing);
        for p in packets {
            self.bytes.extend(p);
        }
        let crc = crc32(&self.bytes[start..]);
        self.bytes[start + 22..start + 26].copy_from_slice(&crc.to_le_bytes());
        self.sequence += 1;
    }
}

/// Ogg's CRC-32: polynomial 0x04c11db7, not reflected, starting at 0.
fn crc32(data: &[u8]) -> u32 {
    let mut crc = 0u32;
    for &byte in data {
        crc ^= u32::from(byte) << 24;
        for _ in 0..8 {
            crc = if crc & 0x8000_0000 != 0 { (crc << 1) ^ 0x04c1_1db7 } else { crc << 1 };
        }
    }
    crc
}

/// Records a voice message from a microphone.
#[cfg(any(target_os = "linux", target_os = "android", windows, target_os = "ios"))]
pub struct Recorder {
    state: std::sync::Arc<std::sync::Mutex<Recording>>,
    running: Option<crate::audio_devices::Running>,
}

#[cfg(any(target_os = "linux", target_os = "android", windows, target_os = "ios"))]
struct Recording {
    samples: Vec<i16>,
    /// The latest frame's loudness, 0 to 1.
    level: f32,
}

#[cfg(any(target_os = "linux", target_os = "android", windows, target_os = "ios"))]
impl Recorder {
    /// Starts recording from `device`, the system's default when `None`.
    pub fn start(device: Option<&str>) -> Result<Self> {
        use crate::audio::{InputProcessor, InputSettings, Sensitivity};
        let state = std::sync::Arc::new(std::sync::Mutex::new(Recording { samples: Vec::new(), level: 0.0 }));
        let writing = state.clone();
        // A call's cleaning up, without its gate: pauses stay as they were.
        let mut processor = InputProcessor::new(InputSettings {
            gain: 1.0,
            noise_suppression: true,
            high_pass: true,
            sensitivity: Sensitivity::Threshold(f32::NEG_INFINITY),
            echo_cancellation: false,
            auto_gain: false,
            muted: false,
            music: false,
        });
        let max = (MAX_MS * u64::from(RATE) / 1000) as usize;
        let running = crate::audio_devices::record(device, move |frame| {
            let mut floats: [f32; FRAME] = std::array::from_fn(|i| f32::from(frame[i]));
            let level = processor.process(&mut floats);
            let Ok(mut state) = writing.lock() else { return };
            // −60 dBFS and under shows as nothing, 0 as full.
            state.level = ((level.dbfs + 60.0) / 60.0).clamp(0.0, 1.0);
            if state.samples.len() < max {
                state.samples.extend(floats.iter().map(|&s| s.clamp(-32768.0, 32767.0) as i16));
            }
        })?;
        Ok(Self { state, running: Some(running) })
    }

    /// How loud it is now, 0 to 1.
    pub fn level(&self) -> f32 {
        self.state.lock().map_or(0.0, |s| s.level)
    }

    /// How long it's been recording.
    pub fn elapsed_ms(&self) -> u64 {
        self.state.lock().map_or(0, |s| s.samples.len() as u64 * 1000 / u64::from(RATE))
    }

    /// Stops and encodes what was recorded.
    pub fn finish(mut self) -> Result<VoiceClip> {
        drop(self.running.take());
        let samples = std::mem::take(&mut self.state.lock().map_err(|_| Error::Media("recording lost".into()))?.samples);
        if samples.len() < RATE as usize / 2 {
            return Err(Error::Invalid("Too short: hold to record.".into()));
        }
        VoiceClip::of(&samples)
    }
}

/// Whether voice messages can be recorded here.
pub fn can_record() -> bool {
    cfg!(any(target_os = "linux", target_os = "android", windows, target_os = "ios"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ogg_opus_is_well_formed() {
        // A second of a 440 Hz tone and half a frame over.
        let samples: Vec<i16> = (0..RATE as usize + 480)
            .map(|i| ((i as f32 * 440.0 * std::f32::consts::TAU / RATE as f32).sin() * 8000.0) as i16)
            .collect();
        let clip = VoiceClip::of(&samples).unwrap();
        assert_eq!(clip.duration_ms, 1010);
        assert_eq!(clip.waveform.len(), BARS);
        let data = &clip.data;
        assert_eq!(&data[..4], b"OggS");
        assert_eq!(data[5], 2, "the first page begins the stream");
        assert_eq!(&data[28..36], b"OpusHead");
        // Walk the pages: each checksum holds, the last ends the stream at
        // the samples given plus the pre-skip.
        let pre_skip = u64::from(u16::from_le_bytes([data[38], data[39]]));
        let (mut at, mut pages, mut last) = (0, 0, (0u8, 0u64));
        while at < data.len() {
            assert_eq!(&data[at..at + 4], b"OggS");
            let segments = data[at + 26] as usize;
            let body: usize = data[at + 27..at + 27 + segments].iter().map(|&s| s as usize).sum();
            let end = at + 27 + segments + body;
            let mut page = data[at..end].to_vec();
            let crc = u32::from_le_bytes(page[22..26].try_into().unwrap());
            page[22..26].fill(0);
            assert_eq!(crc32(&page), crc, "page {pages}'s checksum");
            last = (data[at + 5], u64::from_le_bytes(data[at + 6..at + 14].try_into().unwrap()));
            at = end;
            pages += 1;
        }
        assert_eq!(pages, 2 + 2, "head, tags, and a page a second");
        assert_eq!(last, (4, pre_skip + samples.len() as u64));
    }

    #[test]
    fn waveform_follows_loudness() {
        let mut samples = vec![0i16; 1000];
        samples.extend(vec![10_000i16; 1000]);
        let w = waveform(&samples, 4);
        assert_eq!(w, [0.0, 0.0, 1.0, 1.0]);
        assert!(waveform(&[], 4).is_empty());
        assert_eq!(waveform(&[0; 10], 4), [0.0; 4]);
    }
}

#[cfg(test)]
#[test]
#[ignore = "writes a file to check with a real decoder: VOICE_OUT=path"]
fn write_sample() {
    let samples: Vec<i16> = (0..RATE as usize * 2)
        .map(|i| ((i as f32 * 440.0 * std::f32::consts::TAU / RATE as f32).sin() * 8000.0) as i16)
        .collect();
    std::fs::write(std::env::var("VOICE_OUT").unwrap(), VoiceClip::of(&samples).unwrap().data).unwrap();
}
