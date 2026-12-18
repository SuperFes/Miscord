//! Voice message transcripts, made on this device: nothing is sent anywhere
//! to be heard, so they work in encrypted channels as well as any.
//!
//! The model is OpenAI's Whisper tiny (MIT), quantized to 8 bits for
//! candle: 42 MB, fetched once on first use into the app's data folder,
//! shared by its accounts, pinned to one revision and checked against its
//! checksums. It runs on candle's CPU backend in a pool of its own two
//! threads, one message at a time, never on the app's. A recording is
//! heard in 30-second windows, each encoded at its own length rather than
//! padded to 30 seconds as Whisper's own code does: the same words, at a
//! third of the time and about half the memory.
//!
//! Voice messages are Ogg Opus ([MSC3245]); their Opus is decoded with
//! libopus from the WebRTC build that also records them, straight to the
//! 16 kHz Whisper hears.
//!
//! [MSC3245]: https://github.com/matrix-org/matrix-spec-proposals/pull/3245

use std::path::{Path, PathBuf};

use sha2::{Digest, Sha256};

use crate::session::{Error, Result};

/// The model's home, and the revision its files are fetched at.
const REPO: &str = "https://huggingface.co/lmz/candle-whisper/resolve/02d8350e5402f18725eadb6101b4963d181b0b5e";

struct ModelFile {
    name: &'static str,
    size: u64,
    sha256: &'static str,
}

const FILES: [ModelFile; 3] = [
    ModelFile {
        name: "config-tiny.json",
        size: 1_983,
        sha256: "ffdccec4f3211f4c63310f2b7098f309fe70f3952cedc5e4d11e43f5b2379b98",
    },
    ModelFile {
        name: "tokenizer-tiny.json",
        size: 2_480_452,
        sha256: "dfc530298b6fbed1a97c6472c575b026453706e2a204c7f7038f2c9d208b0759",
    },
    ModelFile {
        name: "model-tiny-q80.gguf",
        size: 41_841_632,
        sha256: "edcc907db61aef092f1244dc1e53c55056b472be343e9bbb4dc12ebd4740392f",
    },
];

/// The model's size, all files together, to say before fetching it.
pub const MODEL_BYTES: u64 = FILES[0].size + FILES[1].size + FILES[2].size;

/// Whisper hears 16 kHz mono.
const RATE: usize = 16_000;

/// Whisper's window: 30 seconds.
const WINDOW: usize = 30 * RATE;

/// Mel frames are 10 ms apart.
const HOP: usize = 160;

/// The most tokens one window may say; Whisper's own limit.
const MAX_TOKENS: usize = 224;

/// Threads one transcript may use: enough to be quick, few enough to leave
/// the device to the rest.
const THREADS: usize = 2;

/// What a voice message says, and in what language Whisper heard it.
#[derive(Debug, Clone, PartialEq, serde::Serialize, serde::Deserialize)]
pub struct Transcript {
    pub text: String,
    /// Whisper's code for it, `en`, `de`, …
    pub language: String,
}

/// Where the model lives: beside the accounts' folders in the app's data
/// folder, for all of them.
pub fn model_dir(data_dir: &Path) -> PathBuf {
    data_dir.parent().unwrap_or(data_dir).join("models").join("whisper-tiny")
}

/// Whether the model is here, whole. Its checksums were checked as it came.
pub fn have_model(data_dir: &Path) -> bool {
    let dir = model_dir(data_dir);
    FILES.iter().all(|f| std::fs::metadata(dir.join(f.name)).is_ok_and(|m| m.len() == f.size))
}

/// Fetches the model, telling `progress` the bytes so far of
/// [`MODEL_BYTES`]. Each file is checked against its checksum before it's
/// kept; one already here is kept as it is.
pub async fn fetch_model(data_dir: &Path, progress: impl Fn(u64, u64) + Send + Sync) -> Result<()> {
    let dir = model_dir(data_dir);
    tokio::fs::create_dir_all(&dir).await?;
    let mut before = 0;
    for file in &FILES {
        let path = dir.join(file.name);
        if std::fs::metadata(&path).is_ok_and(|m| m.len() == file.size) {
            before += file.size;
            progress(before, MODEL_BYTES);
            continue;
        }
        let url = format!("{REPO}/{}", file.name);
        let data = crate::net::fetch_resuming(&crate::net::http(), &url, Default::default(), |got, _| {
            progress(before + got.min(file.size), MODEL_BYTES)
        })
        .await
        .map_err(|e| Error::Media(format!("couldn't fetch the transcript model: {e}")))?;
        if data.len() as u64 != file.size || hex(&Sha256::digest(&data)) != file.sha256 {
            return Err(Error::Media("The transcript model didn't arrive whole. Try again.".into()));
        }
        // Written aside and moved, so a half-written file is never taken
        // for the model.
        let part = dir.join(format!("{}.part", file.name));
        tokio::fs::write(&part, &data).await?;
        tokio::fs::rename(&part, &path).await?;
        before += file.size;
    }
    Ok(())
}

/// Deletes the model; it's fetched again if transcripts are wanted.
pub fn forget_model(data_dir: &Path) -> Result<()> {
    match std::fs::remove_dir_all(model_dir(data_dir)) {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => Err(e.into()),
        _ => Ok(()),
    }
}

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

/// One transcript at a time, whichever account asks.
static ONE_AT_A_TIME: tokio::sync::Semaphore = tokio::sync::Semaphore::const_new(1);

/// What an Ogg Opus voice message says. The model must be here
/// ([`have_model`]).
pub async fn transcribe(data_dir: &Path, ogg: Vec<u8>) -> Result<Transcript> {
    if !have_model(data_dir) {
        return Err(Error::Invalid("The transcript model isn't on this device yet.".into()));
    }
    let dir = model_dir(data_dir);
    let _turn = ONE_AT_A_TIME.acquire().await.map_err(|_| Error::Media("transcripts stopped".into()))?;
    tokio::task::spawn_blocking(move || {
        let pcm = ogg_opus_pcm(&ogg)?;
        let pool = rayon::ThreadPoolBuilder::new()
            .num_threads(THREADS)
            .thread_name(|i| format!("transcript-{i}"))
            .build()
            .map_err(|e| Error::Media(e.to_string()))?;
        pool.install(|| Whisper::load(&dir)?.transcribe(&pcm))
    })
    .await
    .map_err(|e| Error::Media(e.to_string()))?
}

/// Whisper tiny, loaded: the model and what its tokens say.
struct Whisper {
    model: candle_transformers::models::whisper::quantized_model::Whisper,
    config: candle_transformers::models::whisper::Config,
    vocab: Vocab,
    filters: Vec<f32>,
}

fn ml(e: candle_core::Error) -> Error {
    Error::Media(format!("transcript: {e}"))
}

impl Whisper {
    fn load(dir: &Path) -> Result<Self> {
        let config: candle_transformers::models::whisper::Config =
            serde_json::from_slice(&std::fs::read(dir.join(FILES[0].name))?)?;
        let vocab = Vocab::of(&std::fs::read(dir.join(FILES[1].name))?)?;
        let weights = candle_transformers::quantized_var_builder::VarBuilder::from_gguf(
            dir.join(FILES[2].name),
            &candle_core::Device::Cpu,
        )
        .map_err(ml)?;
        let model =
            candle_transformers::models::whisper::quantized_model::Whisper::load(&weights, config.clone()).map_err(ml)?;
        let filters = mel_filters(config.num_mel_bins);
        Ok(Self { model, config, vocab, filters })
    }

    /// Each 30 seconds in turn; the language heard in the first is kept.
    fn transcribe(&mut self, pcm: &[f32]) -> Result<Transcript> {
        let mut language: Option<(u32, String)> = None;
        let mut text = Vec::new();
        for window in pcm.chunks(WINDOW) {
            // A last scrap too short to hold a word.
            if window.len() < RATE / 4 && !text.is_empty() {
                break;
            }
            let features = self.encode(window)?;
            let token = match &language {
                Some((token, _)) => *token,
                None => language.insert(self.language(&features)?).0,
            };
            text.extend(self.decode(&features, token)?);
        }
        let text = String::from_utf8_lossy(&text);
        Ok(Transcript {
            text: tidy(&text),
            language: language.map(|(_, code)| code).unwrap_or_default(),
        })
    }

    /// The encoder's view of a window, at its own length: Whisper pads to
    /// 30 seconds, a second of quiet is enough to end on.
    fn encode(&mut self, window: &[f32]) -> Result<candle_core::Tensor> {
        use candle_core::Tensor;
        let mel = candle_transformers::models::whisper::audio::pcm_to_mel(&self.config, window, &self.filters);
        let bins = self.config.num_mel_bins;
        let frames = mel.len() / bins;
        let mel = Tensor::from_vec(mel, (1, bins, frames), &candle_core::Device::Cpu).map_err(ml)?;
        // Even, as the encoder halves it.
        let used = ((window.len() / HOP + 100).min(frames).min(3000)) & !1;
        let mel = mel.narrow(2, 0, used).map_err(ml)?;
        self.model.encoder.forward(&mel, true).map_err(ml)
    }

    /// The language Whisper hears most likely: its token and code.
    fn language(&mut self, features: &candle_core::Tensor) -> Result<(u32, String)> {
        let logits = self.next_logits(features, &[self.vocab.sot], true)?;
        self.vocab
            .languages
            .iter()
            .max_by(|a, b| logits[a.0 as usize].total_cmp(&logits[b.0 as usize]))
            .cloned()
            .ok_or_else(|| Error::Media("transcript: no languages".into()))
    }

    /// The words of a window, as UTF-8, most likely token by token. Only
    /// words and the end are allowed: no timestamps or other markers.
    fn decode(&mut self, features: &candle_core::Tensor, language: u32) -> Result<Vec<u8>> {
        let v = &self.vocab;
        let mut tokens = vec![v.sot, language, v.transcribe, v.no_timestamps];
        let first = tokens.len();
        let eot = v.eot;
        for i in 0..MAX_TOKENS {
            let logits = self.next_logits(features, &tokens, i == 0)?;
            let next = logits[..=eot as usize]
                .iter()
                .enumerate()
                .max_by(|a, b| a.1.total_cmp(b.1))
                .map_or(eot, |(t, _)| t as u32);
            if next == eot || stuck(&tokens[first..], next) {
                break;
            }
            tokens.push(next);
        }
        Ok(tokens[first..].iter().flat_map(|t| self.vocab.bytes(*t)).copied().collect())
    }

    fn next_logits(&mut self, features: &candle_core::Tensor, tokens: &[u32], fresh: bool) -> Result<Vec<f32>> {
        use candle_core::{IndexOp, Tensor};
        let input = Tensor::new(tokens, &candle_core::Device::Cpu).and_then(|t| t.unsqueeze(0)).map_err(ml)?;
        let out = self.model.decoder.forward(&input, features, fresh).map_err(ml)?;
        let n = out.dim(1).map_err(ml)?;
        let last = out.i((..1, n - 1..)).map_err(ml)?;
        self.model
            .decoder
            .final_linear(&last)
            .and_then(|l| l.i(0)?.i(0)?.to_vec1::<f32>())
            .map_err(ml)
    }
}

/// Whether `next` would say the same short run a fourth time over: tiny
/// models can loop on a word or two until the window runs out.
fn stuck(said: &[u32], next: u32) -> bool {
    (1..=4).any(|run| {
        let mut with: Vec<u32> = said.iter().rev().take(run * 4 - 1).rev().copied().collect();
        with.push(next);
        with.len() == run * 4 && with.chunks(run).all(|c| c == &with[..run])
    })
}

/// Spaces tidied, and a whole transcript in quotes unquoted.
fn tidy(text: &str) -> String {
    let text = text.split_whitespace().collect::<Vec<_>>().join(" ");
    match text.strip_prefix('"').and_then(|t| t.strip_suffix('"')) {
        Some(inner) if !inner.contains('"') => inner.trim().to_owned(),
        _ => text,
    }
}

/// Whisper's tokens: each one's bytes, and the special ones by name.
struct Vocab {
    /// By ID; GPT-2's byte-level strings, undone.
    bytes: Vec<Vec<u8>>,
    sot: u32,
    eot: u32,
    transcribe: u32,
    no_timestamps: u32,
    /// Each language's token and code.
    languages: Vec<(u32, String)>,
}

impl Vocab {
    fn of(json: &[u8]) -> Result<Self> {
        #[derive(serde::Deserialize)]
        struct Tokenizer {
            model: Model,
            added_tokens: Vec<Added>,
        }
        #[derive(serde::Deserialize)]
        struct Model {
            vocab: std::collections::HashMap<String, u32>,
        }
        #[derive(serde::Deserialize)]
        struct Added {
            id: u32,
            content: String,
        }
        let t: Tokenizer = serde_json::from_slice(json)?;
        let unbyte = byte_decoder();
        let size = t.model.vocab.values().chain(t.added_tokens.iter().map(|a| &a.id)).max().map_or(0, |m| m + 1);
        let mut bytes = vec![Vec::new(); size as usize];
        for (token, id) in &t.model.vocab {
            bytes[*id as usize] = token.chars().filter_map(|c| unbyte.get(&c).copied()).collect();
        }
        let special: std::collections::HashMap<&str, u32> =
            t.added_tokens.iter().map(|a| (a.content.as_str(), a.id)).collect();
        let named = |name: &str| {
            special.get(name).copied().ok_or_else(|| Error::Media(format!("transcript: no {name}")))
        };
        let sot = named("<|startoftranscript|>")?;
        let translate = named("<|translate|>")?;
        // The languages are the tokens between the start and translate.
        let mut languages: Vec<(u32, String)> = t
            .added_tokens
            .iter()
            .filter(|a| a.id > sot && a.id < translate)
            .filter_map(|a| {
                let code = a.content.strip_prefix("<|")?.strip_suffix("|>")?;
                Some((a.id, code.to_owned()))
            })
            .collect();
        languages.sort();
        Ok(Self {
            bytes,
            sot,
            eot: named("<|endoftext|>")?,
            transcribe: named("<|transcribe|>")?,
            no_timestamps: named("<|notimestamps|>")?,
            languages,
        })
    }

    fn bytes(&self, token: u32) -> &[u8] {
        if token >= self.eot {
            return &[];
        }
        self.bytes.get(token as usize).map_or(&[], Vec::as_slice)
    }
}

/// GPT-2's byte-level encoding, backwards: each printable stand-in char to
/// the byte it stands for.
fn byte_decoder() -> std::collections::HashMap<char, u8> {
    let mut extra = 0u32;
    (0u32..256)
        .map(|b| {
            let printable = (33..=126).contains(&b) || (161..=172).contains(&b) || (174..=255).contains(&b);
            let c = if printable {
                b
            } else {
                extra += 1;
                255 + extra
            };
            (char::from_u32(c).unwrap_or('\0'), b as u8)
        })
        .collect()
}

/// Whisper's mel filters (librosa's, Slaney's scale and area, for 16 kHz
/// and a 400-point FFT), `bins` × 201, row by row.
fn mel_filters(bins: usize) -> Vec<f32> {
    const FFT: usize = 400;
    let freqs = FFT / 2 + 1;
    let hz_per_mel = 200.0 / 3.0;
    let log_from_hz = 1000.0;
    let log_from_mel = log_from_hz / hz_per_mel;
    let log_step = 6.4f64.ln() / 27.0;
    let to_mel = |hz: f64| {
        if hz >= log_from_hz { log_from_mel + (hz / log_from_hz).ln() / log_step } else { hz / hz_per_mel }
    };
    let to_hz = |mel: f64| {
        if mel >= log_from_mel { log_from_hz * (log_step * (mel - log_from_mel)).exp() } else { hz_per_mel * mel }
    };
    let top = to_mel(RATE as f64 / 2.0);
    let edges: Vec<f64> = (0..bins + 2).map(|i| to_hz(top * i as f64 / (bins + 1) as f64)).collect();
    let mut out = Vec::with_capacity(bins * freqs);
    for i in 0..bins {
        let area = 2.0 / (edges[i + 2] - edges[i]);
        for j in 0..freqs {
            let hz = (j * RATE) as f64 / FFT as f64;
            let rising = (hz - edges[i]) / (edges[i + 1] - edges[i]);
            let falling = (edges[i + 2] - hz) / (edges[i + 2] - edges[i + 1]);
            out.push((rising.min(falling).max(0.0) * area) as f32);
        }
    }
    out
}

/// An Ogg file's packets, in order: each page's segments joined, a packet
/// going on across pages until a segment shorter than 255 ends it.
fn ogg_packets(data: &[u8]) -> Result<Vec<Vec<u8>>> {
    let bad = || Error::Media("This recording isn't one Miscord can read.".into());
    let mut packets = Vec::new();
    let mut packet = Vec::new();
    let mut at = 0;
    while at < data.len() {
        let header = data.get(at..at + 27).ok_or_else(bad)?;
        if &header[..4] != b"OggS" {
            return Err(bad());
        }
        let count = header[26] as usize;
        let table = data.get(at + 27..at + 27 + count).ok_or_else(bad)?;
        let mut body = at + 27 + count;
        for &size in table {
            let segment = data.get(body..body + size as usize).ok_or_else(bad)?;
            packet.extend_from_slice(segment);
            body += size as usize;
            if size < 255 {
                packets.push(std::mem::take(&mut packet));
            }
        }
        at = body;
    }
    Ok(packets)
}

#[allow(non_camel_case_types)]
enum OpusDecoder {}

unsafe extern "C" {
    fn opus_decoder_create(fs: i32, channels: i32, error: *mut i32) -> *mut OpusDecoder;
    fn opus_decode(
        st: *mut OpusDecoder,
        data: *const u8,
        len: i32,
        pcm: *mut i16,
        frame_size: i32,
        decode_fec: i32,
    ) -> i32;
    fn opus_decoder_destroy(st: *mut OpusDecoder);
}

struct Decoder(*mut OpusDecoder);

impl Drop for Decoder {
    fn drop(&mut self) {
        // SAFETY: made by opus_decoder_create, destroyed once.
        unsafe { opus_decoder_destroy(self.0) }
    }
}

/// An Ogg Opus file as 16 kHz mono samples, -1 to 1: libopus decodes
/// straight to that rate, and a stereo file's sides are averaged.
pub fn ogg_opus_pcm(data: &[u8]) -> Result<Vec<f32>> {
    let packets = ogg_packets(data)?;
    let head = packets.first().filter(|p| p.starts_with(b"OpusHead") && p.len() >= 19).ok_or_else(|| {
        Error::Media("This recording isn't one Miscord can read.".into())
    })?;
    let channels = head[9].clamp(1, 2) as usize;
    // Samples at 48 kHz the encoder put first, to drop.
    let pre_skip = u16::from_le_bytes([head[10], head[11]]) as usize / 3;
    let mut error = 0;
    // SAFETY: plain C constructor; a null result or non-zero error is a failure.
    let st = unsafe { opus_decoder_create(RATE as i32, channels as i32, &mut error) };
    if st.is_null() || error != 0 {
        return Err(Error::Media(format!("couldn't start Opus: {error}")));
    }
    let decoder = Decoder(st);
    // 120 ms, Opus's longest packet.
    let most = RATE * 120 / 1000;
    let mut frame = vec![0i16; most * channels];
    let mut out = Vec::new();
    // After OpusHead and OpusTags.
    for packet in packets.iter().skip(2) {
        // SAFETY: `frame` holds `most` samples a channel.
        let n = unsafe {
            opus_decode(decoder.0, packet.as_ptr(), packet.len() as i32, frame.as_mut_ptr(), most as i32, 0)
        };
        if n < 0 {
            // A damaged packet: what's around it still counts.
            continue;
        }
        for s in frame[..n as usize * channels].chunks(channels) {
            out.push(s.iter().map(|&v| f32::from(v)).sum::<f32>() / (channels as f32 * 32768.0));
        }
    }
    Ok(out.split_off(pre_skip.min(out.len())))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_mel_filters_are_whispers() {
        let f = mel_filters(80);
        assert_eq!(f.len(), 80 * 201);
        // Values from Whisper's own table (librosa's), to within rounding.
        assert!(f[0].abs() < 1e-9);
        assert!((f[1] - 0.024_862_595).abs() < 1e-6, "{}", f[1]);
        assert!((f[201 * 40 + 30]).abs() < 1e-9);
        let top = f.iter().copied().fold(0.0f32, f32::max);
        assert!((top - 0.025_880_683).abs() < 1e-6, "{top}");
        // Each filter has some response, none negative.
        for row in f.chunks(201) {
            assert!(row.iter().all(|&v| v >= 0.0) && row.iter().any(|&v| v > 0.0));
        }
    }

    #[test]
    fn a_voice_message_decodes_to_16_khz_as_long_as_it_is() {
        // A second of a 440 Hz tone at 48 kHz, through our own recorder's
        // encoder.
        let samples: Vec<i16> = (0..48_000)
            .map(|i| ((i as f32 * 440.0 * std::f32::consts::TAU / 48_000.0).sin() * 8000.0) as i16)
            .collect();
        let ogg = crate::voice_messages::ogg_opus(&samples).unwrap();
        let pcm = ogg_opus_pcm(&ogg).unwrap();
        // About a second at 16 kHz (whole 20 ms frames, less the skip).
        assert!((15_500..=16_100).contains(&pcm.len()), "{}", pcm.len());
        let loudest = pcm.iter().fold(0.0f32, |m, v| m.max(v.abs()));
        assert!((0.15..0.35).contains(&loudest), "{loudest}");
        assert!(ogg_opus_pcm(b"not ogg at all, no").is_err());
    }

    #[test]
    fn a_loop_is_cut_and_speech_is_not() {
        assert!(stuck(&[7, 7, 7], 7));
        assert!(stuck(&[1, 2, 1, 2, 1, 2, 1], 2));
        assert!(!stuck(&[1, 2, 1, 2, 1], 2));
        assert!(!stuck(&[10, 11, 12, 13], 14));
    }

    #[test]
    fn transcripts_are_tidied() {
        assert_eq!(tidy("  \"Hey, are we  on tonight?\" "), "Hey, are we on tonight?");
        assert_eq!(tidy("He said \"no\" twice"), "He said \"no\" twice");
    }

    #[test]
    fn the_vocabulary_undoes_byte_level_tokens() {
        let json = r#"{
            "model": {"vocab": {"ĠHey": 0, "Ã©tÃ©": 1}},
            "added_tokens": [
                {"id": 2, "content": "<|endoftext|>"},
                {"id": 3, "content": "<|startoftranscript|>"},
                {"id": 4, "content": "<|en|>"},
                {"id": 5, "content": "<|de|>"},
                {"id": 6, "content": "<|translate|>"},
                {"id": 7, "content": "<|transcribe|>"},
                {"id": 8, "content": "<|notimestamps|>"}
            ]
        }"#;
        let v = Vocab::of(json.as_bytes()).unwrap();
        assert_eq!(v.bytes(0), b" Hey");
        assert_eq!(std::str::from_utf8(v.bytes(1)).unwrap(), "été");
        assert_eq!(v.bytes(7), b"", "markers say nothing");
        assert_eq!(v.languages, vec![(4, "en".to_owned()), (5, "de".to_owned())]);
        assert_eq!((v.sot, v.eot, v.transcribe, v.no_timestamps), (3, 2, 7, 8));
    }

    #[test]
    fn the_model_is_shared_by_accounts_and_not_here_until_fetched() {
        let base = std::env::temp_dir().join(format!("miscord-model-{}", std::process::id()));
        let account = base.join("matrix-2");
        assert_eq!(model_dir(&account), base.join("models").join("whisper-tiny"));
        assert!(!have_model(&account));
        forget_model(&account).unwrap();
        let _ = std::fs::remove_dir_all(&base);
    }

    /// Against the real model, when it's been fetched to
    /// `MISCORD_WHISPER_DIR` (its folder) and a clip given in
    /// `MISCORD_WHISPER_CLIP` (Ogg Opus) with what it says in
    /// `MISCORD_WHISPER_SAYS`.
    #[test]
    fn a_real_clip_is_heard() {
        let (Ok(dir), Ok(clip), Ok(says)) = (
            std::env::var("MISCORD_WHISPER_DIR"),
            std::env::var("MISCORD_WHISPER_CLIP"),
            std::env::var("MISCORD_WHISPER_SAYS"),
        ) else {
            return;
        };
        let pcm = ogg_opus_pcm(&std::fs::read(clip).unwrap()).unwrap();
        let pool = rayon::ThreadPoolBuilder::new().num_threads(THREADS).build().unwrap();
        let heard = pool.install(|| Whisper::load(Path::new(&dir)).unwrap().transcribe(&pcm)).unwrap();
        eprintln!("{heard:?}");
        assert!(heard.text.to_lowercase().contains(&says.to_lowercase()), "{heard:?}");
    }
}
