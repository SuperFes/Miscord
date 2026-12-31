//! Piper's voices (rhasspy/piper, MIT) for reading aloud on Linux, Sailfish
//! included: better than speech-dispatcher's, and Sailfish has none of its
//! own. A voice is a VITS model of about 63 MB, fetched on asking into the
//! app's data folder (beside the transcript model), pinned to one revision
//! and checked against its checksums. Only voices whose recordings are
//! free to use are offered: CC0, public domain, CC BY, Apache.
//!
//! Text becomes sounds with our own English ([`crate::english`]), not
//! espeak-ng as Piper's own code does (it's GPL); the model runs on tract,
//! as the camera's backgrounds do, a sentence at a time on a thread of its
//! own, each played while the next is made.

use std::path::{Path, PathBuf};
use std::sync::RwLock;

use sha2::{Digest, Sha256};

/// The voices' home, and the revision their files are fetched at.
const REPO: &str = "https://huggingface.co/rhasspy/piper-voices/resolve/8d2c956a41f53fda9e69322732b123196795ab29";

/// A voice that can be fetched.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PiperVoice {
    /// Its file name, "en_US-joe-medium".
    pub key: &'static str,
    /// Who it is, to pick it by.
    pub name: &'static str,
    /// A BCP 47 tag.
    pub language: &'static str,
    /// Its recordings' licence.
    pub licence: &'static str,
    /// Its folder in the repository.
    dir: &'static str,
    model_size: u64,
    model_sha256: &'static str,
    config_size: u64,
    config_sha256: &'static str,
}

impl PiperVoice {
    /// What it takes to fetch it.
    pub fn bytes(&self) -> u64 {
        self.model_size + self.config_size
    }
}

pub const VOICES: [PiperVoice; 6] = [
    PiperVoice {
        key: "en_US-joe-medium",
        name: "Joe",
        language: "en-US",
        licence: "CC0",
        dir: "en/en_US/joe/medium",
        model_size: 63_221_984,
        model_sha256: "abf4b998e34045cbd00eaf050de2de620f81ded6eb8b85a24b022a1c2b3f08d2",
        config_size: 6_284,
        config_sha256: "9b91a652090ffa8a49e36569afa9acc8ead2b3a22a950e8e6ca11914f3e85d56",
    },
    PiperVoice {
        key: "en_US-hifi_tts_92-medium",
        name: "Hi-Fi 92",
        language: "en-US",
        licence: "CC BY 4.0",
        dir: "en/en_US/hifi_tts_92/medium",
        model_size: 63_221_984,
        model_sha256: "14d19c09e5b08c9416ef856fd669118f91813b0772714e3d989adbd70f05ff91",
        config_size: 6_409,
        config_sha256: "e593b75cb2795f02e3094831754746d1a9a5abfeb1f05f948c8d1753874e288b",
    },
    PiperVoice {
        key: "en_US-kathleen-low",
        name: "Kathleen",
        language: "en-US",
        licence: "CC0",
        dir: "en/en_US/kathleen/low",
        model_size: 63_104_526,
        model_sha256: "87adf17f5326bc0782282147a8b9788406236245f0f9b0e68dacb651bc1de8b6",
        config_size: 4_169,
        config_sha256: "39ebab88416edce0f63781754651788620cb97b9bb73ddf3c01f28e29a648feb",
    },
    PiperVoice {
        key: "en_US-mike-medium",
        name: "Mike",
        language: "en-US",
        licence: "CC0",
        dir: "en/en_US/mike/medium",
        model_size: 63_221_984,
        model_sha256: "6876866e3dfadc7f044bc5e4fbac16c47b5a1e79eaec04e3bb0c2c6e9da8a857",
        config_size: 6_282,
        config_sha256: "8c6e040667a91624501e4b30c460ef389ad3c995164788c89dd9522151ecbc4c",
    },
    PiperVoice {
        key: "en_US-reza_ibrahim-medium",
        name: "Reza",
        language: "en-US",
        licence: "CC0",
        dir: "en/en_US/reza_ibrahim/medium",
        model_size: 63_221_984,
        model_sha256: "2651a4faf8cd2ccc3c66d2bfee165a3513e7ad65aabea99773bb756aab7b51ec",
        config_size: 6_492,
        config_sha256: "51d5d94040575ca30549c1fca90f9ca890092fcc055ff274db125c17536a89c9",
    },
    PiperVoice {
        key: "en_US-sam-medium",
        name: "Sam",
        language: "en-US",
        licence: "Apache 2.0",
        dir: "en/en_US/sam/medium",
        model_size: 63_221_984,
        model_sha256: "c89f55564302e0d0e7e5baa0f45ab21d932018a334cfe6622abe46cc5713ac00",
        config_size: 6_325,
        config_sha256: "d46b4a474fbb49e74818f90c1439d453e5203e0306ef6ed6d17319bc03b89cac",
    },
];

/// What [`crate::speech`] calls a Piper voice: this and its key.
pub const ID_PREFIX: &str = "piper:";

/// Whether Piper's voices are offered here.
pub const SUPPORTED: bool = cfg!(target_os = "linux");

static HOME: RwLock<Option<PathBuf>> = RwLock::new(None);

/// Where voices live: beside the accounts' folders in the app's data
/// folder (`data_dir` is an account's), for all of them.
pub fn set_home(data_dir: &Path) {
    let home = data_dir.parent().unwrap_or(data_dir).join("models").join("piper");
    *HOME.write().unwrap() = Some(home);
}

fn home() -> Option<PathBuf> {
    HOME.read().unwrap().clone()
}

pub fn voice(key: &str) -> Option<&'static PiperVoice> {
    VOICES.iter().find(|v| v.key == key)
}

fn paths(home: &Path, voice: &PiperVoice) -> (PathBuf, PathBuf) {
    (home.join(format!("{}.onnx", voice.key)), home.join(format!("{}.onnx.json", voice.key)))
}

/// Whether `voice` is here, whole. Its checksums were checked as it came.
pub fn have(voice: &PiperVoice) -> bool {
    let Some(home) = home() else { return false };
    let (model, config) = paths(&home, voice);
    let size = |p: &Path| std::fs::metadata(p).map(|m| m.len()).ok();
    size(&model) == Some(voice.model_size) && size(&config) == Some(voice.config_size)
}

/// The voices here.
pub fn installed() -> Vec<&'static PiperVoice> {
    VOICES.iter().filter(|v| have(v)).collect()
}

/// Fetches `voice`, telling `progress` the bytes so far of
/// [`PiperVoice::bytes`]. Each file is checked against its checksum before
/// it's kept.
pub async fn fetch(voice: &PiperVoice, progress: impl Fn(u64, u64) + Send + Sync) -> Result<(), String> {
    let home = home().ok_or("No account's folder yet.")?;
    tokio::fs::create_dir_all(&home).await.map_err(|e| e.to_string())?;
    let (model, config) = paths(&home, voice);
    let whole = voice.bytes();
    let files = [
        (format!("{}.onnx.json", voice.key), config, voice.config_size, voice.config_sha256, 0),
        (format!("{}.onnx", voice.key), model, voice.model_size, voice.model_sha256, voice.config_size),
    ];
    for (name, path, size, sha256, before) in files {
        if std::fs::metadata(&path).is_ok_and(|m| m.len() == size) {
            progress(before + size, whole);
            continue;
        }
        let url = format!("{REPO}/{}/{name}", voice.dir);
        let data = crate::net::fetch_resuming(&crate::net::http(), &url, Default::default(), |got, _| {
            progress(before + got.min(size), whole)
        })
        .await
        .map_err(|e| format!("Couldn't fetch the voice: {e}"))?;
        if data.len() as u64 != size || hex(&Sha256::digest(&data)) != sha256 {
            return Err("The voice didn't arrive whole. Try again.".into());
        }
        // Written aside and moved, so a half-written file is never taken
        // for the voice.
        let part = home.join(format!("{name}.part"));
        tokio::fs::write(&part, &data).await.map_err(|e| e.to_string())?;
        tokio::fs::rename(&part, &path).await.map_err(|e| e.to_string())?;
    }
    Ok(())
}

/// Deletes `voice` from this device.
pub fn forget(voice: &PiperVoice) -> std::io::Result<()> {
    let Some(home) = home() else { return Ok(()) };
    let (model, config) = paths(&home, voice);
    for path in [model, config] {
        match std::fs::remove_file(path) {
            Err(e) if e.kind() != std::io::ErrorKind::NotFound => return Err(e),
            _ => {}
        }
    }
    Ok(())
}

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

/// A voice loaded to speak with.
struct Loaded {
    key: &'static str,
    model: tract_onnx::prelude::InferenceModel,
    /// Each sound's numbers.
    ids: std::collections::HashMap<char, Vec<i64>>,
    pad: i64,
    bos: i64,
    eos: i64,
    rate: u32,
    /// noise, length, noise width.
    scales: [f32; 3],
}

#[derive(serde::Deserialize)]
struct Config {
    audio: ConfigAudio,
    inference: ConfigInference,
    phoneme_id_map: std::collections::HashMap<String, Vec<i64>>,
}

#[derive(serde::Deserialize)]
struct ConfigAudio {
    sample_rate: u32,
}

#[derive(serde::Deserialize)]
struct ConfigInference {
    noise_scale: f32,
    length_scale: f32,
    noise_w: f32,
}

impl Loaded {
    fn load(voice: &'static PiperVoice) -> Result<Self, String> {
        use tract_onnx::prelude::*;
        let home = home().ok_or("no home")?;
        let (model, config) = paths(&home, voice);
        let config: Config =
            serde_json::from_slice(&std::fs::read(config).map_err(|e| e.to_string())?).map_err(|e| e.to_string())?;
        let model = tract_onnx::onnx().model_for_path(model).map_err(|e| e.to_string())?;
        let one = |s: &str| config.phoneme_id_map.get(s).and_then(|v| v.first().copied()).ok_or("not a Piper voice");
        let (pad, bos, eos) = (one("_")?, one("^")?, one("$")?);
        let ids = config
            .phoneme_id_map
            .iter()
            .filter_map(|(k, v)| {
                let mut chars = k.chars();
                let c = chars.next()?;
                chars.next().is_none().then(|| (c, v.clone()))
            })
            .collect();
        let i = config.inference;
        Ok(Self {
            key: voice.key,
            model,
            ids,
            pad,
            bos,
            eos,
            rate: config.audio.sample_rate,
            scales: [i.noise_scale, i.length_scale, i.noise_w],
        })
    }

    /// `sounds` ([`crate::english::sentences`]'s) said at `speed` (1 the
    /// voice's own), as 16-bit samples at [`Self::rate`], as loud as they
    /// go, as Piper's own does.
    fn say(&self, sounds: &str, speed: f32) -> Result<Vec<i16>, String> {
        use tract_onnx::prelude::*;
        let mut input = vec![self.bos, self.pad];
        for c in sounds.chars() {
            if let Some(ids) = self.ids.get(&c) {
                for id in ids {
                    input.push(*id);
                    input.push(self.pad);
                }
            }
        }
        input.push(self.eos);
        let n = input.len();
        // The graph's lengths hang on what's said, which tract's typed
        // models can't follow; run as it's written instead.
        let plan = self
            .model
            .clone()
            .with_input_fact(0, i64::fact([1, n]).into())
            .and_then(|m| m.with_input_fact(1, i64::fact([1]).into()))
            .and_then(|m| m.with_input_fact(2, f32::fact([3]).into()))
            .and_then(|m| m.into_runnable())
            .map_err(|e| e.to_string())?;
        let [noise, length, width] = self.scales;
        let scales = tract_ndarray::arr1(&[noise, length / speed.clamp(0.25, 4.0), width]);
        let input = tract_ndarray::Array2::from_shape_vec((1, n), input).map_err(|e| e.to_string())?;
        let lengths = tract_ndarray::arr1(&[n as i64]);
        let out = plan
            .run(tvec!(input.into_tensor().into(), lengths.into_tensor().into(), scales.into_tensor().into()))
            .map_err(|e| e.to_string())?;
        let audio = out[0].to_plain_array_view::<f32>().map_err(|e| e.to_string())?;
        let loudest = audio.iter().fold(0.01f32, |m, s| m.max(s.abs()));
        Ok(audio.iter().map(|s| (s / loudest * 32_000.0) as i16).collect())
    }
}

#[cfg(target_os = "linux")]
pub use engine::{speak, stop};

/// Stops speaking with Piper, where it speaks.
pub fn stop_if_linux() {
    #[cfg(target_os = "linux")]
    stop();
}

#[cfg(target_os = "linux")]
mod engine {
    //! A thread that makes speech, a sentence at a time, and one that plays
    //! it; asking to stop drops what's waiting and cuts off what's playing.

    use std::sync::atomic::{AtomicU64, Ordering};
    use std::sync::mpsc;
    use std::sync::{Arc, LazyLock, Mutex};
    use std::time::Duration;

    use libpulse_binding as pulse;
    use libpulse_simple_binding::Simple;
    use pulse::sample::{Format, Spec};
    use pulse::stream::Direction;
    use tracing::debug;

    use super::{Loaded, PiperVoice};

    struct Job {
        round: u64,
        voice: &'static PiperVoice,
        text: String,
        speed: f32,
    }

    struct Engine {
        jobs: Mutex<mpsc::Sender<Job>>,
        /// Bumped by [`stop`]: what's of an earlier round is dropped.
        round: Arc<AtomicU64>,
    }

    /// How long the sound's kept open after the last of what was said, in
    /// case more comes.
    const LINGER: Duration = Duration::from_secs(3);

    static ENGINE: LazyLock<Engine> = LazyLock::new(|| {
        let round = Arc::new(AtomicU64::new(0));
        let (jobs, todo) = mpsc::channel::<Job>();
        // Two sentences made ahead at most.
        let (made, to_play) = mpsc::sync_channel::<(u64, u32, Vec<i16>)>(2);
        let r = round.clone();
        let _ = std::thread::Builder::new().name("piper".into()).spawn(move || make(todo, made, r));
        let r = round.clone();
        let _ = std::thread::Builder::new().name("piper-play".into()).spawn(move || play(to_play, r));
        Engine { jobs: Mutex::new(jobs), round }
    });

    /// Says `text` after what's being said, with `voice`, at `speed`.
    /// Whether it was taken.
    pub fn speak(voice: &'static PiperVoice, text: String, speed: f32) -> bool {
        if !super::have(voice) {
            return false;
        }
        let round = ENGINE.round.load(Ordering::SeqCst);
        ENGINE.jobs.lock().unwrap().send(Job { round, voice, text, speed }).is_ok()
    }

    /// Stops speaking, and forgets what was waiting.
    pub fn stop() {
        ENGINE.round.fetch_add(1, Ordering::SeqCst);
    }

    fn make(todo: mpsc::Receiver<Job>, made: mpsc::SyncSender<(u64, u32, Vec<i16>)>, round: Arc<AtomicU64>) {
        let mut loaded: Option<Loaded> = None;
        for job in todo {
            if job.round != round.load(Ordering::SeqCst) {
                continue;
            }
            if loaded.as_ref().is_none_or(|l| l.key != job.voice.key) {
                loaded = None;
                match Loaded::load(job.voice) {
                    Ok(l) => loaded = Some(l),
                    Err(e) => {
                        debug!("couldn't load the voice {}: {e}", job.voice.key);
                        continue;
                    }
                }
            }
            let Some(voice) = loaded.as_ref() else { continue };
            for sentence in crate::english::sentences(&job.text) {
                if job.round != round.load(Ordering::SeqCst) {
                    break;
                }
                match voice.say(&sentence, job.speed) {
                    Ok(pcm) => {
                        if made.send((job.round, voice.rate, pcm)).is_err() {
                            return;
                        }
                    }
                    Err(e) => debug!("couldn't say a sentence: {e}"),
                }
            }
        }
    }

    fn play(to_play: mpsc::Receiver<(u64, u32, Vec<i16>)>, round: Arc<AtomicU64>) {
        let mut open: Option<(u32, Simple)> = None;
        loop {
            let (of, rate, pcm) = match to_play.recv_timeout(LINGER) {
                Ok(next) => next,
                Err(mpsc::RecvTimeoutError::Timeout) => {
                    if let Some((_, simple)) = open.take() {
                        let _ = simple.drain();
                    }
                    continue;
                }
                Err(mpsc::RecvTimeoutError::Disconnected) => return,
            };
            if of != round.load(Ordering::SeqCst) {
                continue;
            }
            if open.as_ref().is_none_or(|(r, _)| *r != rate) {
                if let Some((_, simple)) = open.take() {
                    let _ = simple.drain();
                }
                let spec = Spec { format: Format::S16le, channels: 1, rate };
                match Simple::new(None, "Miscord", Direction::Playback, None, "Read aloud", &spec, None, None) {
                    Ok(simple) => open = Some((rate, simple)),
                    Err(e) => {
                        debug!("couldn't play what's read aloud: {e}");
                        continue;
                    }
                }
            }
            let Some((_, simple)) = open.as_ref() else { continue };
            // A twentieth of a second at a time, so stopping is quick.
            let step = (rate / 20) as usize;
            let mut cut = false;
            for chunk in pcm.chunks(step) {
                if of != round.load(Ordering::SeqCst) {
                    cut = true;
                    break;
                }
                let bytes: Vec<u8> = chunk.iter().flat_map(|s| s.to_le_bytes()).collect();
                if simple.write(&bytes).is_err() {
                    cut = true;
                    break;
                }
            }
            if cut && let Some((_, simple)) = open.take() {
                let _ = simple.flush();
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn voices_are_whole_and_distinct() {
        let mut keys: Vec<_> = VOICES.iter().map(|v| v.key).collect();
        keys.sort();
        keys.dedup();
        assert_eq!(keys.len(), VOICES.len());
        for v in VOICES {
            assert_eq!(v.model_sha256.len(), 64);
            assert_eq!(v.config_sha256.len(), 64);
            assert!(v.dir.ends_with(v.key.rsplit('-').next().unwrap()), "{}", v.key);
        }
    }

    /// Says a sentence with a voice fetched by hand into a folder named by
    /// `PIPER_HOME` (its `models/piper`, as [`set_home`] makes it).
    #[test]
    fn says_a_sentence() {
        let Ok(dir) = std::env::var("PIPER_HOME") else { return };
        set_home(&Path::new(&dir).join("account"));
        let voice = installed().into_iter().next().expect("a voice in PIPER_HOME/models/piper");
        let loaded = Loaded::load(voice).unwrap();
        let sentence = &crate::english::sentences("Hello there, this is a test.")[0];
        let pcm = loaded.say(sentence, 1.0).unwrap();
        let seconds = pcm.len() as f32 / loaded.rate as f32;
        assert!((1.0..4.0).contains(&seconds), "{seconds}");
        let faster = loaded.say(sentence, 2.0).unwrap();
        assert!(faster.len() < pcm.len() * 3 / 4);
    }
}
