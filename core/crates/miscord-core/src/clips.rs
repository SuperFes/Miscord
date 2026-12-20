//! Clips, as Discord's: the last 30 seconds of a stream we're watching,
//! made into a video on our own device, to keep or post.
//!
//! While someone's screen is watched, its frames are encoded as they come
//! (H.264, through OpenH264, at most about 720 lines and 30 a second, on a
//! thread of its own) and the last [`KEEP`] and a little are kept, with
//! the screen's sound as it's heard. A clip is what's kept from the last
//! keyframe at or before [`KEEP`] ago, written as an MP4 with the sound
//! in Opus, which every player we care about plays.
//!
//! Nothing leaves the device: the stream's already decrypted here to be
//! shown, and the clip is made from that.

use std::collections::{HashMap, VecDeque};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::mpsc::{SyncSender, sync_channel};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use openh264::encoder::{Encoder, EncoderConfig, FrameType};
use openh264::formats::YUVBuffer;
use openh264::{OpenH264API, Timestamp};

use crate::session::{Error, Result};

/// How much a clip holds.
pub const KEEP: Duration = Duration::from_secs(30);

/// How often a keyframe is forced, so a clip starts close to [`KEEP`] ago.
const KEYFRAME_EVERY: Duration = Duration::from_secs(2);

/// The most frames a second encoded.
const MOST_FPS: u32 = 30;

/// Taller frames are halved (until they're not), to keep encoding cheap.
const MOST_LINES: u32 = 800;

/// The bitrate clips are encoded at, in bits a second.
const BITRATE: u32 = 4_000_000;

/// 20 ms of sound at 48 kHz, a channel.
const OPUS_SAMPLES: usize = 960;

/// A frame waiting to be encoded: I420, planes one after the other.
struct Raw {
    at: Duration,
    width: usize,
    height: usize,
    yuv: Vec<u8>,
}

/// An encoded frame: its NAL units, each with a 4-byte length.
struct Sample {
    at: Duration,
    key: bool,
    data: Vec<u8>,
}

#[derive(Default)]
struct Kept {
    sps: Option<Vec<u8>>,
    pps: Option<Vec<u8>>,
    size: (u32, u32),
    video: VecDeque<Sample>,
    /// Stereo sound, interleaved, as it came, by when.
    sound: VecDeque<(Duration, Vec<i16>)>,
}

impl Kept {
    /// Forgets what's older than a clip needs: everything before the last
    /// keyframe at or before [`KEEP`] ago.
    fn trim(&mut self, now: Duration) {
        let Some(from) = now.checked_sub(KEEP) else { return };
        while self.video.len() > 1
            && self.video.iter().skip(1).position(|s| s.key).is_some_and(|k| self.video[k + 1].at <= from)
        {
            self.video.pop_front();
            while self.video.front().is_some_and(|s| !s.key) {
                self.video.pop_front();
            }
        }
        let start = self.video.front().map_or(from, |s| s.at.min(from));
        while self.sound.front().is_some_and(|(at, _)| *at < start) {
            self.sound.pop_front();
        }
    }
}

/// Keeps the last [`KEEP`] of one stream, for clips.
pub struct Recorder {
    started: Instant,
    /// When the last frame was taken, to take at most [`MOST_FPS`] a
    /// second however many watch the stream.
    last_frame: Mutex<Option<Duration>>,
    kept: Arc<Mutex<Kept>>,
    frames: SyncSender<Raw>,
}

impl Recorder {
    pub fn new() -> Arc<Self> {
        let kept = Arc::new(Mutex::new(Kept::default()));
        // One frame waits at most; more are dropped while the encoder's busy.
        let (frames, waiting) = sync_channel::<Raw>(1);
        let encoding = kept.clone();
        let spawned = std::thread::Builder::new().name("clips".into()).spawn(move || {
            let mut encoder: Option<(Encoder, (usize, usize))> = None;
            let mut last_key: Option<Duration> = None;
            while let Ok(raw) = waiting.recv() {
                if encoder.as_ref().is_none_or(|(_, size)| *size != (raw.width, raw.height)) {
                    let config = EncoderConfig::new()
                        .bitrate(openh264::encoder::BitRate::from_bps(BITRATE))
                        .max_frame_rate(openh264::encoder::FrameRate::from_hz(MOST_FPS as f32))
                        .skip_frames(false);
                    match Encoder::with_api_config(OpenH264API::from_source(), config) {
                        Ok(e) => encoder = Some((e, (raw.width, raw.height))),
                        Err(e) => {
                            tracing::warn!("clips can't encode: {e}");
                            return;
                        }
                    }
                    last_key = None;
                    let mut kept = encoding.lock().unwrap();
                    *kept = Kept { sound: std::mem::take(&mut kept.sound), ..Kept::default() };
                    kept.size = (raw.width as u32, raw.height as u32);
                }
                let (encoder, _) = encoder.as_mut().unwrap();
                if last_key.is_none_or(|k| raw.at.saturating_sub(k) >= KEYFRAME_EVERY) {
                    encoder.force_intra_frame();
                    last_key = Some(raw.at);
                }
                let yuv = YUVBuffer::from_vec(raw.yuv, raw.width, raw.height);
                let Ok(stream) = encoder.encode_at(&yuv, Timestamp::from_millis(raw.at.as_millis() as u64)) else {
                    continue;
                };
                if matches!(stream.frame_type(), FrameType::Skip | FrameType::Invalid) {
                    continue;
                }
                let mut sample = Sample { at: raw.at, key: false, data: Vec::new() };
                let mut kept = encoding.lock().unwrap();
                for l in 0..stream.num_layers() {
                    let Some(layer) = stream.layer(l) else { continue };
                    for n in 0..layer.nal_count() {
                        let Some(unit) = layer.nal_unit(n).map(strip_start_code) else { continue };
                        match unit.first().map(|b| b & 0x1f) {
                            Some(7) => kept.sps = Some(unit.to_vec()),
                            Some(8) => kept.pps = Some(unit.to_vec()),
                            Some(kind) => {
                                sample.key |= kind == 5;
                                sample.data.extend((unit.len() as u32).to_be_bytes());
                                sample.data.extend_from_slice(unit);
                            }
                            None => {}
                        }
                    }
                }
                if !sample.data.is_empty() && (sample.key || !kept.video.is_empty()) {
                    kept.video.push_back(sample);
                }
                kept.trim(raw.at);
            }
        });
        if let Err(e) = spawned {
            tracing::warn!("clips can't start: {e}");
        }
        Arc::new(Self { started: Instant::now(), last_frame: Mutex::new(None), kept, frames })
    }

    fn now(&self) -> Duration {
        self.started.elapsed()
    }

    /// A frame of the stream, I420 (`y`, `u`, `v` with their strides),
    /// `width` by `height`. Dropped while the last is still encoding, and
    /// past [`MOST_FPS`] a second.
    #[allow(clippy::too_many_arguments)]
    pub fn frame(
        &self,
        width: u32,
        height: u32,
        y: &[u8],
        y_stride: u32,
        u: &[u8],
        u_stride: u32,
        v: &[u8],
        v_stride: u32,
    ) {
        let at = self.now();
        {
            let mut last = self.last_frame.lock().unwrap();
            let gap = Duration::from_secs(1) / MOST_FPS * 9 / 10;
            if last.is_some_and(|l| at.saturating_sub(l) < gap) {
                return;
            }
            *last = Some(at);
        }
        // Halved until it's at most MOST_LINES tall; even sides, as I420 needs.
        let mut step = 1usize;
        while height as usize / step > MOST_LINES as usize {
            step *= 2;
        }
        let (w, h) = ((width as usize / step) & !1, (height as usize / step) & !1);
        if w < 16 || h < 16 {
            return;
        }
        let mut yuv = Vec::with_capacity(w * h * 3 / 2);
        for row in 0..h {
            let line = &y[row * step * y_stride as usize..];
            yuv.extend((0..w).map(|col| line.get(col * step).copied().unwrap_or(16)));
        }
        for (plane, stride) in [(u, u_stride), (v, v_stride)] {
            for row in 0..h / 2 {
                let line = &plane[(row * step * stride as usize).min(plane.len())..];
                yuv.extend((0..w / 2).map(|col| line.get(col * step).copied().unwrap_or(128)));
            }
        }
        // Full, the encoder's still busy with the last: this one's dropped.
        let _ = self.frames.try_send(Raw { at, width: w, height: h, yuv });
    }

    /// The stream's sound as it's heard: stereo, 48 kHz, interleaved.
    pub fn sound(&self, samples: &[i16]) {
        let at = self.now();
        let mut kept = self.kept.lock().unwrap();
        kept.sound.push_back((at, samples.to_vec()));
        // Sound with no picture (yet) is still kept to a clip's length.
        while kept.sound.front().is_some_and(|(first, _)| at.saturating_sub(*first) > KEEP + KEYFRAME_EVERY * 2) {
            kept.sound.pop_front();
        }
    }

    /// The last [`KEEP`] as an MP4; none before the first keyframe's in.
    pub fn clip(&self) -> Result<Vec<u8>> {
        let now = self.now();
        let (video, sps, pps, size, sound) = {
            let mut kept = self.kept.lock().unwrap();
            kept.trim(now);
            let (Some(sps), Some(pps)) = (kept.sps.clone(), kept.pps.clone()) else {
                return Err(Error::Invalid("There's nothing to clip yet: give the stream a moment.".into()));
            };
            let video: Vec<(Duration, bool, Vec<u8>)> =
                kept.video.iter().map(|s| (s.at, s.key, s.data.clone())).collect();
            let sound: Vec<(Duration, Vec<i16>)> = kept.sound.iter().cloned().collect();
            (video, sps, pps, kept.size, sound)
        };
        let Some(&(start, _, _)) = video.first() else {
            return Err(Error::Invalid("There's nothing to clip yet: give the stream a moment.".into()));
        };
        let mut pcm: Vec<i16> = sound.into_iter().filter(|(at, _)| *at >= start).flat_map(|(_, s)| s).collect();
        let audio = if pcm.is_empty() {
            None
        } else {
            let mut encoder = crate::voice_messages::Encoder::stereo()?;
            let pre_skip = encoder.lookahead();
            let frame = OPUS_SAMPLES * 2;
            pcm.resize(pcm.len().div_ceil(frame) * frame, 0);
            let packets = pcm.chunks(frame).map(|f| encoder.encode_pcm(f)).collect::<Result<Vec<_>>>()?;
            Some((packets, pre_skip))
        };
        Ok(mp4(size, &sps, &pps, &video, now, audio.as_ref().map(|(p, s)| (p.as_slice(), *s))))
    }
}

/// `unit` without the Annex B start code OpenH264 puts before it.
fn strip_start_code(unit: &[u8]) -> &[u8] {
    if let Some(rest) = unit.strip_prefix(&[0, 0, 0, 1]) {
        rest
    } else if let Some(rest) = unit.strip_prefix(&[0, 0, 1]) {
        rest
    } else {
        unit
    }
}

/// A watcher's hold on its stream's recorder, from when clips were last
/// turned on ([`Recorders::generation`]).
pub struct Feeding {
    recorder: Arc<Recorder>,
    generation: u64,
}

/// The recorders of the streams being watched in a call, by the
/// participant whose screen it is, so their sound finds them, with how
/// many watch each; and whether streams are kept for clips at all.
#[derive(Clone, Default)]
pub struct Recorders {
    by_participant: Arc<Mutex<HashMap<String, Watching>>>,
    on: Arc<AtomicBool>,
    /// Bumped as clips are turned off, so holds from before don't count.
    generation: Arc<AtomicU64>,
}

impl std::fmt::Debug for Recorders {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        let watched: Vec<String> = self.by_participant.lock().unwrap().keys().cloned().collect();
        f.debug_struct("Recorders").field("on", &self.on()).field("watched", &watched).finish()
    }
}

impl Recorders {
    /// Streams are kept from now on, or not; turned off, what's kept goes.
    pub fn set_on(&self, on: bool) {
        let mut all = self.by_participant.lock().unwrap();
        if !on && self.on.load(Ordering::SeqCst) {
            all.clear();
            self.generation.fetch_add(1, Ordering::SeqCst);
        }
        self.on.store(on, Ordering::SeqCst);
    }

    pub fn on(&self) -> bool {
        self.on.load(Ordering::SeqCst)
    }

    /// The recorder a watcher of `participant`'s screen gives a frame to,
    /// taking a hold on it (in `held`) the first time, and again after
    /// clips were turned off and on. None while clips are off.
    pub fn feed(&self, participant: &str, held: &mut Option<Feeding>) -> Option<Arc<Recorder>> {
        let mut all = self.by_participant.lock().unwrap();
        if !self.on() {
            *held = None;
            return None;
        }
        let generation = self.generation.load(Ordering::SeqCst);
        if held.as_ref().is_none_or(|h| h.generation != generation) {
            let entry = all.entry(participant.to_owned()).or_insert_with(|| (Recorder::new(), 0));
            entry.1 += 1;
            *held = Some(Feeding { recorder: entry.0.clone(), generation });
        }
        held.as_ref().map(|h| h.recorder.clone())
    }

    /// A watcher of `participant`'s screen let go; at none, it's forgotten.
    pub fn stop(&self, participant: &str, held: Feeding) {
        let mut all = self.by_participant.lock().unwrap();
        if held.generation != self.generation.load(Ordering::SeqCst) {
            return;
        }
        if let Some(entry) = all.get_mut(participant) {
            entry.1 = entry.1.saturating_sub(1);
            if entry.1 == 0 {
                all.remove(participant);
            }
        }
    }

    pub fn get(&self, participant: &str) -> Option<Arc<Recorder>> {
        self.by_participant.lock().unwrap().get(participant).map(|e| e.0.clone())
    }
}

/// A recorder, and how many watch its stream.
type Watching = (Arc<Recorder>, usize);

// ---- MP4 ----

fn mp4_box(kind: &[u8; 4], body: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(body.len() + 8);
    out.extend(((body.len() + 8) as u32).to_be_bytes());
    out.extend(kind);
    out.extend(body);
    out
}

fn full_box(kind: &[u8; 4], version: u8, flags: u32, body: &[u8]) -> Vec<u8> {
    let mut head = vec![version];
    head.extend(&flags.to_be_bytes()[1..]);
    head.extend(body);
    mp4_box(kind, &head)
}

fn be16(v: u16) -> [u8; 2] {
    v.to_be_bytes()
}

fn be32(v: u32) -> [u8; 4] {
    v.to_be_bytes()
}

const MATRIX: [u32; 9] = [0x0001_0000, 0, 0, 0, 0x0001_0000, 0, 0, 0, 0x4000_0000];

fn matrix() -> Vec<u8> {
    MATRIX.iter().flat_map(|v| v.to_be_bytes()).collect()
}

/// A track's sample table: when each sample is (as runs of durations),
/// its keyframes (none for all), sizes, and where its one chunk starts.
fn stbl(entry: Vec<u8>, durations: &[u32], keys: Option<&[u32]>, sizes: &[u32], offset: u32) -> Vec<u8> {
    let mut runs: Vec<(u32, u32)> = Vec::new();
    for &d in durations {
        match runs.last_mut() {
            Some((count, delta)) if *delta == d => *count += 1,
            _ => runs.push((1, d)),
        }
    }
    let mut stts = be32(runs.len() as u32).to_vec();
    for (count, delta) in runs {
        stts.extend(be32(count));
        stts.extend(be32(delta));
    }
    let mut stsd = be32(1).to_vec();
    stsd.extend(entry);
    let mut stsz = be32(0).to_vec();
    stsz.extend(be32(sizes.len() as u32));
    for s in sizes {
        stsz.extend(be32(*s));
    }
    let mut stsc = be32(1).to_vec();
    stsc.extend(be32(1));
    stsc.extend(be32(sizes.len() as u32));
    stsc.extend(be32(1));
    let mut stco = be32(1).to_vec();
    stco.extend(be32(offset));
    let mut body = full_box(b"stsd", 0, 0, &stsd);
    body.extend(full_box(b"stts", 0, 0, &stts));
    if let Some(keys) = keys {
        let mut stss = be32(keys.len() as u32).to_vec();
        for k in keys {
            stss.extend(be32(*k));
        }
        body.extend(full_box(b"stss", 0, 0, &stss));
    }
    body.extend(full_box(b"stsc", 0, 0, &stsc));
    body.extend(full_box(b"stsz", 0, 0, &stsz));
    body.extend(full_box(b"stco", 0, 0, &stco));
    mp4_box(b"stbl", &body)
}

/// A track: its id, handler (`vide` or `soun`), time scale, length in
/// milliseconds and in its own scale, picture size, media header and
/// sample table.
#[allow(clippy::too_many_arguments)]
fn trak(
    id: u32,
    handler: &[u8; 4],
    scale: u32,
    duration_ms: u32,
    media_duration: u32,
    size: (u32, u32),
    media_header: Vec<u8>,
    stbl: Vec<u8>,
) -> Vec<u8> {
    let sound = handler == b"soun";
    let mut tkhd = vec![0u8; 8];
    tkhd.extend(be32(id));
    tkhd.extend([0u8; 4]);
    tkhd.extend(be32(duration_ms));
    tkhd.extend([0u8; 8]);
    tkhd.extend(be16(0)); // layer
    tkhd.extend(be16(0)); // alternate group
    tkhd.extend(be16(if sound { 0x0100 } else { 0 }));
    tkhd.extend(be16(0));
    tkhd.extend(matrix());
    tkhd.extend(be32(size.0 << 16));
    tkhd.extend(be32(size.1 << 16));
    let mut mdhd = vec![0u8; 8];
    mdhd.extend(be32(scale));
    mdhd.extend(be32(media_duration));
    mdhd.extend(be16(0x55c4)); // "und"
    mdhd.extend(be16(0));
    let mut hdlr = vec![0u8; 4];
    hdlr.extend(handler);
    hdlr.extend([0u8; 12]);
    hdlr.extend(if sound { b"Sound\0".as_slice() } else { b"Video\0".as_slice() });
    let dref = {
        let mut d = be32(1).to_vec();
        d.extend(full_box(b"url ", 0, 1, &[]));
        mp4_box(b"dinf", &full_box(b"dref", 0, 0, &d))
    };
    let mut minf = media_header;
    minf.extend(dref);
    minf.extend(stbl);
    let mut mdia = full_box(b"mdhd", 0, 0, &mdhd);
    mdia.extend(full_box(b"hdlr", 0, 0, &hdlr));
    mdia.extend(mp4_box(b"minf", &minf));
    let mut body = full_box(b"tkhd", 0, 3, &tkhd);
    body.extend(mp4_box(b"mdia", &mdia));
    mp4_box(b"trak", &body)
}

/// The clip as an MP4: `video` (when each frame came, whether it's a
/// keyframe, its length-prefixed NAL units) up to `end`, and Opus packets
/// of 20 ms with the encoder's pre-skip.
fn mp4(
    (width, height): (u32, u32),
    sps: &[u8],
    pps: &[u8],
    video: &[(Duration, bool, Vec<u8>)],
    end: Duration,
    audio: Option<(&[Vec<u8>], u16)>,
) -> Vec<u8> {
    const VIDEO_SCALE: u32 = 90_000;
    let ticks = |d: Duration| (d.as_micros() * u128::from(VIDEO_SCALE) / 1_000_000) as u32;
    let mut durations: Vec<u32> = video.windows(2).map(|w| ticks(w[1].0.saturating_sub(w[0].0)).max(1)).collect();
    if let Some(last) = video.last() {
        durations.push(ticks(end.saturating_sub(last.0)).clamp(1, VIDEO_SCALE / 10));
    }
    let video_ticks: u32 = durations.iter().sum();
    let keys: Vec<u32> = video.iter().enumerate().filter(|(_, v)| v.1).map(|(i, _)| i as u32 + 1).collect();
    let sizes: Vec<u32> = video.iter().map(|v| v.2.len() as u32).collect();
    let (packets, pre_skip) = audio.unwrap_or((&[], 0));
    let sound_ticks = (packets.len() * OPUS_SAMPLES) as u32;
    let duration_ms = (u64::from(video_ticks) * 1000 / u64::from(VIDEO_SCALE)) as u32;

    let ftyp = {
        let mut f = b"isom".to_vec();
        f.extend(be32(0x200));
        f.extend(b"isomiso2avc1mp41");
        mp4_box(b"ftyp", &f)
    };
    let video_bytes: usize = sizes.iter().map(|s| *s as usize).sum();
    let sound_bytes: usize = packets.iter().map(Vec::len).sum();
    let video_at = ftyp.len() as u32 + 8;
    let sound_at = video_at + video_bytes as u32;
    let mut mdat = Vec::with_capacity(video_bytes + sound_bytes);
    for v in video {
        mdat.extend(&v.2);
    }
    for p in packets {
        mdat.extend(p);
    }

    let avc1 = {
        let byte = |i: usize, or: u8| sps.get(i).copied().unwrap_or(or);
        let mut avcc = vec![1, byte(1, 66), byte(2, 0), byte(3, 31), 0xff, 0xe1];
        avcc.extend(be16(sps.len() as u16));
        avcc.extend(sps);
        avcc.push(1);
        avcc.extend(be16(pps.len() as u16));
        avcc.extend(pps);
        let mut e = vec![0u8; 6];
        e.extend(be16(1)); // data reference
        e.extend([0u8; 16]);
        e.extend(be16(width as u16));
        e.extend(be16(height as u16));
        e.extend(be32(0x0048_0000));
        e.extend(be32(0x0048_0000));
        e.extend(be32(0));
        e.extend(be16(1)); // frames a sample
        e.extend([0u8; 32]); // compressor name
        e.extend(be16(0x0018));
        e.extend(be16(0xffff));
        e.extend(mp4_box(b"avcC", &avcc));
        mp4_box(b"avc1", &e)
    };
    let vmhd = full_box(b"vmhd", 0, 1, &[0u8; 8]);
    let video_trak = trak(
        1,
        b"vide",
        VIDEO_SCALE,
        duration_ms,
        video_ticks,
        (width, height),
        vmhd,
        stbl(avc1, &durations, Some(&keys), &sizes, video_at),
    );

    let mut moov_body = {
        let mut mvhd = vec![0u8; 8];
        mvhd.extend(be32(1000));
        mvhd.extend(be32(duration_ms));
        mvhd.extend(be32(0x0001_0000));
        mvhd.extend(be16(0x0100));
        mvhd.extend([0u8; 10]);
        mvhd.extend(matrix());
        mvhd.extend([0u8; 24]);
        mvhd.extend(be32(if packets.is_empty() { 2 } else { 3 }));
        full_box(b"mvhd", 0, 0, &mvhd)
    };
    moov_body.extend(video_trak);
    if !packets.is_empty() {
        let opus = {
            let mut dops = vec![0u8, 2];
            dops.extend(be16(pre_skip));
            dops.extend(be32(48_000));
            dops.extend(be16(0));
            dops.push(0);
            let mut e = vec![0u8; 6];
            e.extend(be16(1));
            e.extend([0u8; 8]);
            e.extend(be16(2)); // channels
            e.extend(be16(16)); // sample size
            e.extend([0u8; 4]);
            e.extend(be32(48_000 << 16));
            e.extend(mp4_box(b"dOps", &dops));
            mp4_box(b"Opus", &e)
        };
        let smhd = full_box(b"smhd", 0, 0, &[0u8; 4]);
        let packet_sizes: Vec<u32> = packets.iter().map(|p| p.len() as u32).collect();
        moov_body.extend(trak(
            2,
            b"soun",
            48_000,
            ((u64::from(sound_ticks) * 1000) / 48_000) as u32,
            sound_ticks,
            (0, 0),
            smhd,
            stbl(opus, &vec![OPUS_SAMPLES as u32; packets.len()], None, &packet_sizes, sound_at),
        ));
    }
    let mut out = ftyp;
    out.extend(mp4_box(b"mdat", &mdat));
    out.extend(mp4_box(b"moov", &moov_body));
    out
}

impl crate::calls::Call {
    /// Keeps the screens we watch for clips from now on, or stops.
    pub fn set_clipping(&self, on: bool) {
        self.watched.clips.set_on(on);
    }

    /// The last [`KEEP`] of `participant`'s screen, as an MP4.
    pub async fn clip(&self, participant: &str) -> Result<Vec<u8>> {
        let recorder = self.watched.clips.get(participant).ok_or_else(|| {
            Error::Invalid("That stream isn't kept for clips: watch it, with clips on in the call's settings.".into())
        })?;
        tokio::task::spawn_blocking(move || recorder.clip())
            .await
            .map_err(|e| Error::Media(format!("making the clip: {e}")))?
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A frame of one colour, I420.
    fn frame(recorder: &Recorder, (w, h): (u32, u32), (y, u, v): (u8, u8, u8)) {
        let (cw, ch) = (w / 2, h / 2);
        recorder.frame(
            w,
            h,
            &vec![y; (w * h) as usize],
            w,
            &vec![u; (cw * ch) as usize],
            cw,
            &vec![v; (cw * ch) as usize],
            cw,
        );
    }

    #[test]
    fn a_clip_is_an_mp4_whose_picture_and_sound_play_back() {
        let recorder = Recorder::new();
        assert!(recorder.clip().is_err(), "nothing yet");
        // Pure red-ish frames, with a second of sound, over about a second.
        for _ in 0..30 {
            frame(&recorder, (1920, 1080), (81, 90, 240));
            recorder.sound(&vec![1000i16; 480 * 2]);
            std::thread::sleep(Duration::from_millis(34));
        }
        std::thread::sleep(Duration::from_millis(200));
        let clip = recorder.clip().unwrap();
        let (width, height, length) = crate::videos::mp4_details(&clip).expect("an MP4 with a video track");
        assert_eq!((width, height), (960, 540), "halved till it's at most 800 lines");
        assert!((700..2000).contains(&length), "about a second: {length} ms");
        let picture = crate::video_frames::first_frame(&clip).expect("its first frame decodes").to_rgb8();
        let [r, g, b] = picture.get_pixel(100, 100).0;
        assert!(r > 200 && g < 60 && b < 60, "red: {r} {g} {b}");
        let moov = crate::videos::boxes(&clip).find(|(k, _)| k == b"moov").unwrap().1;
        let tracks = crate::videos::boxes(moov).filter(|(k, _)| k == b"trak").count();
        assert_eq!(tracks, 2, "picture and sound");
        assert!(clip.windows(4).any(|w| w == b"dOps"), "the sound is Opus");
    }

    #[test]
    fn watchers_share_a_recorder_kept_till_the_last_lets_go_or_clips_go_off() {
        let recorders = Recorders::default();
        let (mut a, mut b) = (None, None);
        assert!(recorders.feed("p", &mut a).is_none(), "off by default");
        recorders.set_on(true);
        let first = recorders.feed("p", &mut a).unwrap();
        assert!(Arc::ptr_eq(&first, &recorders.feed("p", &mut b).unwrap()), "one recorder for both");
        recorders.stop("p", a.take().unwrap());
        assert!(recorders.get("p").is_some(), "still watched");
        recorders.set_on(false);
        assert!(recorders.get("p").is_none(), "off, what's kept goes");
        recorders.set_on(true);
        let again = recorders.feed("p", &mut b).unwrap();
        assert!(!Arc::ptr_eq(&first, &again), "a fresh one after turning clips back on");
        recorders.stop("p", b.take().unwrap());
        assert!(recorders.get("p").is_none(), "nobody watches");
    }

    #[test]
    fn only_the_last_thirty_seconds_and_a_keyframe_are_kept() {
        let mut kept = Kept::default();
        for second in 0..40u64 {
            for tenth in 0..10u64 {
                let at = Duration::from_millis(second * 1000 + tenth * 100);
                kept.video.push_back(Sample { at, key: tenth == 0 && second % 2 == 0, data: vec![0] });
            }
            kept.sound.push_back((Duration::from_secs(second), vec![0; 4]));
        }
        kept.trim(Duration::from_secs(40));
        let first = kept.video.front().unwrap();
        assert!(first.key);
        assert_eq!(first.at, Duration::from_secs(10), "the last keyframe at or before 30 s ago");
        assert_eq!(kept.sound.front().unwrap().0, Duration::from_secs(10));
    }
}
